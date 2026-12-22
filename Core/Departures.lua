-- Session core (ADR 0003): the departures watch. It finds which items
-- really left the bags, and how, for the record of what became of the loot
-- (Core/Outcomes.lua). Plain Lua 5.1 that reads no WoW global:
-- Game/Outcomes.lua says what the player did, and passes the counts of
-- every item in the bags after each bag update.
--
-- What the player did is only a hint: a merchant can refuse an item, a
-- trade can be cancelled, a mail can fail. So nothing counts until the bags
-- hold that many fewer, and the last thing done counts first: a hint that
-- never came true can still wait when the item leaves another way. A fall
-- no hint explains is told of nobody: a move
-- to the bank, an auction posted (the sales know it), an item worn, crafted
-- with or handed in.
--
-- A hint is { kind, itemID, units, slot, ... }:
-- - kind: "vendored", "traded", "mailed", "sent", "destroyed", "opened" or
--   "disenchanted", which wait for a fall, or "boughtBack", which waits
--   for a rise;
-- - units: how many leave, which a fall must reach; nil when unknown, then
--   the whole fall is it;
-- - slot: optional, what it was said of, such as a bag slot: a second hint
--   of the same kind and slot replaces the first;
-- - group: optional, which of several it was said with, such as one mail's
--   items, to forget them alone;
-- - anything else is kept and handed back with the departure.

local _, ns = ...

local Departures = {}
Departures.__index = Departures

-- How long, in seconds, a closed window's hints still wait, since the bags
-- update after the server answers.
local GRACE = 10

-- What each kind of hint needs: the window it is said at, and how long it
-- waits. Items mailed or traded wait as long as their window is open: the
-- game can ask before it sends a mail.
local KINDS = {
  vendored = { window = "merchant", seconds = 30 },
  boughtBack = { window = "merchant", seconds = 30, rise = true },
  traded = { window = "trade" },
  mailed = { window = "mail" },
  sent = { window = "mail" },
  destroyed = { seconds = 10 },
  opened = { seconds = 60, noWindow = true },
  disenchanted = { seconds = 60 },
}

-- The windows items leave the bags at. While one is open a right click
-- moves an item rather than opening it.
local MOVES_ITEMS = {
  merchant = true,
  mail = true,
  auction = true,
  trade = true,
  bank = true,
  guildBank = true,
  quest = true,
}

-- ports: clock, whose now() gives seconds, fractions allowed (GetTime() in
-- game).
function Departures.new(ports)
  return setmetatable({
    clock = ports.clock,
    windows = {}, -- by window: true while open, or the time it closed
    hints = {}, -- oldest first
    explained = {}, -- by item ID: units already told of, for the next count
    last = nil, -- the last count, as bagsCounted takes it
  }, Departures)
end

-- A window opened. What was said before can't explain what leaves at it.
function Departures:opened(window)
  if not MOVES_ITEMS[window] then
    return
  end
  if self.windows[window] ~= true then
    self.windows[window] = true
    self.hints = {}
  end
end

-- A window closed.
function Departures:closed(window)
  if self.windows[window] == true then
    self.windows[window] = self.clock.now()
  end
end

function Departures:isOpen(window)
  return self.windows[window] == true
end

local function anyOpen(self)
  for _, state in pairs(self.windows) do
    if state == true then
      return true
    end
  end
  return false
end

-- Whether a hint can still come true.
local function waits(self, hint)
  local needs, now = KINDS[hint.kind], self.clock.now()
  if needs.seconds and now - hint.at > needs.seconds then
    return false
  end
  local state = needs.window and self.windows[needs.window]
  return needs.window == nil or state == true or (state ~= nil and now - state <= GRACE)
end

-- The player did something that makes an item leave the bags, or come
-- back. False when it can't: its window isn't open, or an item said to be
-- opened is moved instead.
function Departures:expect(hint)
  local needs = KINDS[hint.kind]
  if not needs or (needs.window and not self:isOpen(needs.window)) or (needs.noWindow and anyOpen(self)) then
    return false
  end
  if hint.slot then
    for index = #self.hints, 1, -1 do
      if self.hints[index].kind == hint.kind and self.hints[index].slot == hint.slot then
        table.remove(self.hints, index)
      end
    end
  end
  local kept = {}
  for field, value in pairs(hint) do
    kept[field] = value
  end
  kept.at = self.clock.now()
  table.insert(self.hints, kept)
  return true
end

-- Drops every hint of a kind, or those of `group` when it is given: a
-- trade's items were read anew, a trade was cancelled, a mail failed.
function Departures:forget(kind, group)
  for index = #self.hints, 1, -1 do
    local hint = self.hints[index]
    if hint.kind == kind and (group == nil or hint.group == group) then
      table.remove(self.hints, index)
    end
  end
end

-- Drops the item's newest hint of being opened or disenchanted: the unit
-- was told of another way. True when there was one still waiting.
function Departures:takenOff(itemID)
  for index = #self.hints, 1, -1 do
    local hint = self.hints[index]
    if hint.itemID == itemID and (hint.kind == "opened" or hint.kind == "disenchanted") then
      table.remove(self.hints, index)
      return waits(self, hint)
    end
  end
  return false
end

-- `units` of the item are told of already, such as arrows used: the next
-- count's fall is that much smaller.
function Departures:explain(itemID, units)
  self.explained[itemID] = (self.explained[itemID] or 0) + units
end

-- Gives `change` units of an item, all fallen or all risen, to its hints,
-- the newest first: one of known units only when it fits whole, one of
-- unknown units takes all that is left. Adds { hint, units } each to
-- `list`.
local function match(self, itemID, change, rise, list)
  for index = #self.hints, 1, -1 do
    local hint = self.hints[index]
    if change > 0 and hint.itemID == itemID and (KINDS[hint.kind].rise or false) == rise
      and (hint.units or 1) <= change then
      local units = hint.units or change
      change = change - units
      table.remove(self.hints, index)
      table.insert(list, { hint = hint, units = units })
    end
  end
end

-- Takes a new count of everything in the bags, { [itemID] = <units> }, and
-- returns what left them, or came back, the way a hint said: { hint, units }
-- each. The first count only sets the base. heldItemID, optional: an item
-- on the cursor, part of whose stack may have left its slot; it keeps its
-- last count until it is put down or gone (as Consumption:bagsCounted).
function Departures:bagsCounted(counts, heldItemID)
  local last, explained = self.last, self.explained
  local now = {}
  for itemID, units in pairs(counts) do
    now[itemID] = units
  end
  if last and heldItemID then
    now[heldItemID] = last[heldItemID] or now[heldItemID]
  end
  self.last, self.explained = now, {}
  for index = #self.hints, 1, -1 do
    if not waits(self, self.hints[index]) then
      table.remove(self.hints, index)
    end
  end
  local list = {}
  if not last or #self.hints == 0 then
    return list
  end
  -- Only an item a hint names can match, so nothing else is compared.
  local seen = {}
  for _, hint in ipairs(self.hints) do
    seen[hint.itemID] = true
  end
  for itemID in pairs(seen) do
    local change = (now[itemID] or 0) - (last[itemID] or 0)
    if change < 0 then
      match(self, itemID, -change - (explained[itemID] or 0), false, list)
    elseif change > 0 then
      match(self, itemID, change, true, list)
    end
  end
  return list
end

ns.Departures = Departures
