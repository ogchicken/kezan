-- Session core (ADR 0003): the consumption watch. It finds consumables
-- used from the counts of consumables in the bags: Game/Spending.lua counts
-- them after every bag update and passes the counts here, and each fall in
-- a count is a consumable used, unless the item left the bags some other
-- way. Plain Lua 5.1 that reads no WoW global.
--
-- Items leave the bags without being used when:
-- - a window that moves items is open: a merchant (sales), the mailbox
--   (mail sent), the auction house (auctions posted), a trade, the bank,
--   the guild bank, or a quest's reward page (items handed in). Like the
--   money context's windows (Core/MoneyContext.lua), a window still counts
--   for a moment after it closes, since the bags update after the server
--   answers;
-- - the item is opened, disenchanted or deleted: the in-game layer says so
--   with `leaving`, and a fall of that item is ignored for a moment.
-- Other windows, such as a flight master or a loot window, move no items
-- out of the bags, so falls while they are open still count.
--
-- A rise in a count while a merchant window is open, or closed a moment
-- ago, is a purchase: the watch reports it as bought, so that the tracker
-- does not value those units again when they are used (their cost is
-- already spending). Every other rise, such as loot, is ignored.

local _, ns = ...

local Consumption = {}
Consumption.__index = Consumption

-- How long, in seconds, a closed window or an item leaving still counts.
local GRACE = 2

-- The windows that move items out of the bags.
local MOVES_ITEMS = {
  merchant = true,
  mail = true,
  auction = true,
  trade = true,
  bank = true,
  guildBank = true,
  quest = true,
}

-- ports: clock, whose now() gives seconds, fractions allowed (GetTime()
-- in game).
function Consumption.new(ports)
  local watch = setmetatable({}, Consumption)
  watch.clock = ports.clock
  -- By window: true while open, or the time it closed.
  watch.windows = {}
  -- By item ID: the time the item was said to be leaving.
  watch.leavingAt = {}
  -- By item ID: the time the item was bought back from a merchant.
  watch.backAt = {}
  -- The last count, as bagsCounted takes it; nil until the first.
  watch.last = nil
  return watch
end

-- A window opened. Windows that move no items are ignored.
function Consumption:opened(window)
  if MOVES_ITEMS[window] then
    self.windows[window] = true
  end
end

-- A window closed.
function Consumption:closed(window)
  if self.windows[window] == true then
    self.windows[window] = self.clock.now()
  end
end

-- The item with this item ID is leaving the bags other than by use: it is
-- being opened, disenchanted or deleted.
function Consumption:leaving(itemID)
  self.leavingAt[itemID] = self.clock.now()
end

-- The player buys back units of the item with this item ID that they had
-- sold: they come back as what they were, not as a purchase whose cost is
-- spending.
function Consumption:boughtBack(itemID)
  self.backAt[itemID] = self.clock.now()
end

-- Whether this window is open, or closed a moment ago.
function Consumption:isOpen(window)
  local state = self.windows[window]
  return state == true or (state ~= nil and self.clock.now() - state <= GRACE)
end

-- Whether a window that moves items is open, or closed a moment ago.
function Consumption:itemsMoving()
  for window in pairs(self.windows) do
    if self:isOpen(window) then
      return true
    end
  end
  return false
end

function Consumption:isLeaving(itemID)
  local at = self.leavingAt[itemID]
  return at ~= nil and self.clock.now() - at <= GRACE
end

-- The rises in each count since `last` while a merchant window is open:
-- purchases, as a list of { link, quantity }. An item bought back a moment
-- ago is none.
function Consumption:purchases(last, counts)
  local bought, now = {}, self.clock.now()
  for itemID, held in pairs(counts) do
    local before = last[itemID] and last[itemID].count or 0
    local backAt = self.backAt[itemID]
    if held.count > before and not (backAt and now - backAt <= GRACE) then
      table.insert(bought, { link = held.link, quantity = held.count - before })
    end
  end
  return bought
end

-- Takes a new count of the consumables in the bags, { [itemID] = { count,
-- link } }: every consumable there, by item ID, with how many units the
-- bags hold and the link of one of them. Returns the consumables used
-- since the last count, then those bought, each a list of { link,
-- quantity }; the first count only sets the base. An item gone from the
-- bags keeps the link it was last counted with. heldItemID, optional: a
-- consumable on the cursor, part of whose stack may have left its slot
-- unused; it keeps its last count until it is put down or deleted, and
-- every other item is counted as usual. The size of the part held isn't
-- known, so the whole item waits: more of it bought or sold while it is
-- held is judged when it is put down, by the windows open then. A held
-- item not counted before is counted as read.
function Consumption:bagsCounted(counts, heldItemID)
  local last = self.last
  if last and heldItemID and last[heldItemID] then
    counts[heldItemID] = { count = last[heldItemID].count, link = last[heldItemID].link }
  end
  self.last = counts
  local used, bought = {}, {}
  if not last then
    return used, bought
  end
  if self:isOpen("merchant") then
    bought = self:purchases(last, counts)
  end
  if self:itemsMoving() then
    return used, bought
  end
  for itemID, before in pairs(last) do
    local now = counts[itemID] and counts[itemID].count or 0
    if now < before.count and not self:isLeaving(itemID) then
      table.insert(used, { link = before.link, quantity = before.count - now })
    end
  end
  return used, bought
end

ns.Consumption = Consumption
