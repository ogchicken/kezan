-- Session core (ADR 0003): the departures watch. It finds which items
-- really left the bags, and how, for the record of what became of the loot
-- (Core/Outcomes.lua). Plain Lua 5.1 that reads no WoW global:
-- Game/Outcomes.lua says what the player did, and passes the counts of
-- every item in the bags after each bag update.
--
-- What the player did is only a hint: a merchant can refuse an item, a
-- trade can be cancelled, a mail can fail. So nothing counts until the bags
-- hold that many fewer. A fall no hint explains is told of nobody: a move
-- to the bank, an auction posted (the sales know it), an item worn, crafted
-- with or handed in.
--
-- The server answers in the order things were done, but one bag update can
-- tell of several answers, and nothing says which were refused. So a fall is
-- given to hints whose units add up to it (choose):
-- - of several kinds, what can't be refused first, as a deletion, then the
--   last thing done: a hint that never came true can still wait when the
--   item leaves another way;
-- - of one kind, those done first: whatever was refused, and however the
--   answers were gathered, those still to come then keep their hints.
--
-- A hint is { kind, itemID, units, slot, ... }:
-- - kind: "vendored", "traded", "mailed", "sent", "destroyed", "opened" or
--   "disenchanted", which wait for a fall, or "boughtBack", which waits
--   for a rise;
-- - units: how many leave, which a fall must reach; nil when unknown, then
--   whatever is left of the fall is it. Those bought back are always known;
-- - slot: optional, what it was said of, such as a bag slot: the same said
--   again of one slot replaces the first;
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
-- waits. sure: it is said once it happened, or can't be refused. Items
-- mailed or traded wait as long as their window is open: the game can ask
-- before it sends a mail.
local KINDS = {
  vendored = { window = "merchant", seconds = 30 },
  boughtBack = { window = "merchant", seconds = 30, rise = true },
  traded = { window = "trade" },
  mailed = { window = "mail" },
  sent = { window = "mail" },
  destroyed = { seconds = 10, sure = true },
  opened = { seconds = 60, noWindow = true },
  disenchanted = { seconds = 60, sure = true },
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
  if not needs or (needs.rise and not hint.units) or (needs.window and not self:isOpen(needs.window))
    or (needs.noWindow and anyOpen(self)) then
    return false
  end
  if hint.slot then
    for index = #self.hints, 1, -1 do
      local other = self.hints[index]
      -- With another item or other units in it, the slot's first was
      -- answered, though the bags may not have been counted since.
      if other.kind == hint.kind and other.slot == hint.slot and other.itemID == hint.itemID
        and other.units == hint.units then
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

-- The sums, up to `limit`, that some of these hints' units add up to:
-- { [sum] = <index of the last hint it needs> }, with the lowest such index.
-- Taking that hint off a sum leaves one that needs only hints before it.
local function sumsOf(hints, limit)
  local sums = { [0] = 0 }
  for index, hint in ipairs(hints) do
    for sum = limit, hint.units, -1 do
      if not sums[sum] and sums[sum - hint.units] then
        sums[sum] = index
      end
    end
  end
  return sums
end

-- The hints that add up to `sum`, which must be one of their sums, added to
-- `chosen`: those said first, so that no later one is taken in the place of
-- one before it.
local function takeSum(hints, sums, sum, chosen)
  while sum > 0 do
    local hint = hints[sums[sum]]
    chosen[hint] = hint.units
    sum = sum - hint.units
  end
end

-- What the hints of `kinds`, a list of hint lists, can add up to, up to
-- `limit`: { kinds, sums, rest }, sums each kind's (sumsOf), and rest[at]
-- the sums of that kind and those after it together.
local function added(kinds, limit)
  local all = { kinds = kinds, sums = {}, rest = { [#kinds + 1] = { [0] = true } } }
  for at = #kinds, 1, -1 do
    all.sums[at], all.rest[at] = sumsOf(kinds[at], limit), {}
    for sum in pairs(all.sums[at]) do
      for other in pairs(all.rest[at + 1]) do
        if sum + other <= limit then
          all.rest[at][sum + other] = true
        end
      end
    end
  end
  return all
end

-- The hints that add up to `sum`, one of all.rest[1], added to `chosen` as
-- { [hint] = <units> }: as many units as can be of the first kind, then of
-- the next.
local function choose(all, sum, chosen)
  local left = sum
  for at, hints in ipairs(all.kinds) do
    local own = left
    while not (all.sums[at][own] and all.rest[at + 1][left - own]) do
      own = own - 1
    end
    takeSum(hints, all.sums[at], own, chosen)
    left = left - own
  end
end

-- The item's hints that wait for a rise, or those that wait for a fall, as
-- `added` takes them, the sure kinds first, then the kind done last, and all
-- their units. With one of unknown units among them, the last such is
-- returned too, and only the kinds done after it and its own.
local function byKind(self, itemID, rise)
  local kinds, byName, total, unknown, sure = {}, {}, 0, nil, 0
  for index = #self.hints, 1, -1 do
    local hint = self.hints[index]
    if hint.itemID == itemID and (KINDS[hint.kind].rise or false) == rise then
      local isOpen = not unknown or unknown.kind == hint.kind or byName[hint.kind]
      if not hint.units then
        unknown = unknown or hint
      elseif isOpen then
        if not byName[hint.kind] then
          byName[hint.kind] = {}
          sure = sure + (KINDS[hint.kind].sure and 1 or 0)
          table.insert(kinds, KINDS[hint.kind].sure and sure or #kinds + 1, byName[hint.kind])
        end
        table.insert(byName[hint.kind], 1, hint)
        total = total + hint.units
      end
    end
  end
  return kinds, total, unknown
end

-- Which of the item's hints explain a change of its count by `units`, all
-- fallen or, with `rise`, all risen: { [hint] = <units> }. An update can
-- tell of both a sale and a buyback, so when none of the one add up to it
-- exactly, the others are reckoned against them, as few as will do. Failing
-- that, those that explain the most of it.
local function explanation(self, itemID, units, rise)
  local chosen = {}
  local kinds, _, unknown = byKind(self, itemID, rise)
  local others, most = byKind(self, itemID, not rise)
  if #kinds == 0 and not unknown then
    return chosen
  end
  local all = added(kinds, units + most)
  local sum = units
  if not all.rest[1][sum] and not unknown then
    local undone = added(others, most)
    for against = 1, most do
      if undone.rest[1][against] and all.rest[1][units + against] then
        choose(undone, against, chosen)
        sum = units + against
        break
      end
    end
  end
  while not all.rest[1][sum] do
    sum = sum - 1
  end
  choose(all, sum, chosen)
  if unknown and sum < units then
    chosen[unknown] = units - sum
  end
  return chosen
end

-- Takes a new count of everything in the bags, { [itemID] = <units> }, and
-- returns what left them, or came back, the way a hint said: { hint, units }
-- each, in the order it was said. The first count only sets the base.
-- heldItemID, optional: an item on the cursor, part of whose stack may have
-- left its slot; it keeps its last count until it is put down or gone (as
-- Consumption:bagsCounted).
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
  local chosen, seen = {}, {}
  for _, hint in ipairs(self.hints) do
    local itemID = hint.itemID
    if not seen[itemID] then
      seen[itemID] = true
      local fall = (last[itemID] or 0) - (now[itemID] or 0) - (explained[itemID] or 0)
      if fall ~= 0 then
        for each, units in pairs(explanation(self, itemID, math.abs(fall), fall < 0)) do
          chosen[each] = units
        end
      end
    end
  end
  local waiting = {}
  for _, hint in ipairs(self.hints) do
    if chosen[hint] then
      table.insert(list, { hint = hint, units = chosen[hint] })
    else
      table.insert(waiting, hint)
    end
  end
  self.hints = waiting
  return list
end

ns.Departures = Departures
