-- Session core (ADR 0003): the loot of opened items that comes at an odd
-- moment or on an odd line (ADR 0004, opened items). Internal to the session
-- core; only the tracker calls it.
--
-- Which lines an opened item's window gives is not known for certain, so
-- both ways are read and nothing is counted twice or by mistake:
-- - its item and coin lines may come after the window has closed, as with
--   auto-loot. What a window from old stock was seen to hold is kept, and a
--   line of just that, within LATE_SECONDS of the closing, still doesn't
--   count. Anything else counts as usual;
-- - its coin may come as the game's line of money received, which quests
--   use too. That line counts only for a window seen to hold coin, whose
--   coin no loot line has told, while it is open or within LATE_SECONDS of
--   its closing; a loot line of the same coin after it is then that coin
--   again.
--
-- One is kept by the tracker, never saved: a reload closes every window.

local _, ns = ...

local OpenedLoot = {}
OpenedLoot.__index = OpenedLoot

-- How long after a window closed its lines may still come.
OpenedLoot.LATE_SECONDS = 2

function OpenedLoot.new()
  -- stock: what windows from old stock held and no line has told yet, {
  -- itemID or coin = true, closedAt (nil while open) } each. window: the
  -- last opened item's whose contents count, { hasCoin, told, closedAt }.
  return setmetatable({ stock = {} }, OpenedLoot)
end

-- A window opened from an item Kezan knows; isOld: whether it was in the bags
-- before the session. Every window before it has closed (OpenedLoot:closed).
function OpenedLoot:opened(isOld)
  self.isOldOpen = isOld
  self.window = not isOld and {} or nil
end

-- The open window was read: sources as Tracker:lootSources's. Reading it
-- again takes the place of what was read before.
function OpenedLoot:read(sources)
  if self.isOldOpen then
    for index = #self.stock, 1, -1 do
      if not self.stock[index].closedAt then
        table.remove(self.stock, index)
      end
    end
    for _, source in ipairs(sources) do
      if source.coin then
        table.insert(self.stock, { coin = true })
      elseif source.link then
        table.insert(self.stock, { itemID = ns.ItemLinks.itemID(source.link) })
      end
    end
  elseif self.window and not self.window.closedAt then
    for _, source in ipairs(sources) do
      self.window.hasCoin = self.window.hasCoin or source.coin
    end
  end
end

function OpenedLoot:closed(now)
  self.isOldOpen = nil
  for _, held in ipairs(self.stock) do
    held.closedAt = held.closedAt or now
  end
  if self.window then
    self.window.closedAt = self.window.closedAt or now
  end
end

local function isLate(closedAt, now)
  return closedAt ~= nil and now - closedAt > OpenedLoot.LATE_SECONDS
end

-- Whether a line of the player's own loot tells what a window from old stock
-- held, and so doesn't count: link, the item, or nil for coin. The first
-- line of each thing held takes it off.
function OpenedLoot:isOldStock(link, now)
  local itemID = link and ns.ItemLinks.itemID(link)
  for index = #self.stock, 1, -1 do
    if isLate(self.stock[index].closedAt, now) then
      table.remove(self.stock, index)
    end
  end
  for index, held in ipairs(self.stock) do
    if itemID and held.itemID == itemID or not link and held.coin then
      table.remove(self.stock, index)
      return true
    end
  end
  return false
end

-- The window whose coin a line arriving now can tell, or nil.
local function windowWithCoin(self, now)
  local window = self.window
  return window and not isLate(window.closedAt, now) and window or nil
end

-- A loot line of the player's own coin, `copper`, no share: whether it is
-- the coin a line of money received has told already.
function OpenedLoot:isToldAgain(copper, now)
  local window = windowWithCoin(self, now)
  if not window then
    return false
  end
  local isAgain = window.received == copper
  window.told, window.received = true, nil
  return isAgain
end

-- A line of money received, `copper`: whether it is the opened item's coin,
-- and so counts.
function OpenedLoot:isReceived(copper, now)
  local window = windowWithCoin(self, now)
  if not window or not window.hasCoin or window.told then
    return false
  end
  window.told, window.received = true, copper
  return true
end

ns.OpenedLoot = OpenedLoot
