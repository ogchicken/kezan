-- Session core (ADR 0003): the consumption watch. It finds consumables
-- used from the counts of consumables in the bags: Spending.lua counts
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

-- Whether a window that moves items is open, or closed a moment ago.
function Consumption:itemsMoving()
  local now = self.clock.now()
  for _, state in pairs(self.windows) do
    if state == true or now - state <= GRACE then
      return true
    end
  end
  return false
end

function Consumption:isLeaving(itemID)
  local at = self.leavingAt[itemID]
  return at ~= nil and self.clock.now() - at <= GRACE
end

-- Takes a new count of the consumables in the bags, { [itemID] = { count,
-- link } }: every consumable there, by item ID, with how many units the
-- bags hold and the link of one of them. Returns the consumables used
-- since the last count, as a list of { link, quantity }; the first count
-- only sets the base. An item gone from the bags keeps the link it was
-- last counted with.
function Consumption:bagsCounted(counts)
  local last = self.last
  self.last = counts
  local used = {}
  if not last or self:itemsMoving() then
    return used
  end
  for itemID, before in pairs(last) do
    local now = counts[itemID] and counts[itemID].count or 0
    if now < before.count and not self:isLeaving(itemID) then
      table.insert(used, { link = before.link, quantity = before.count - now })
    end
  end
  return used
end

ns.Consumption = Consumption
