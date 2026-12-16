-- Session core (ADR 0003): the player's own price history of an item
-- (#75), from the item values the stopped sessions kept at stop: what
-- Kezan valued a unit of it at, session after session. Read, never saved.
-- Internal to the session core; only the tracker calls it.
--
-- A session's value at stop is its `stopValues` entry once it was
-- re-priced, else its stored item value, still the one from stop (see
-- Core/Repricing.lua). A session re-priced before `stopValues` were kept
-- has none to give and is left out (StoredSession.stopValuesKnown).

local _, ns = ...

local PriceHistory = {}

-- How many values the history of one item gives: the latest.
PriceHistory.LIMIT = 10

-- The item's value per unit at stop in one stored session, whole copper,
-- rounded: its units' value over its units. Nil when the session holds
-- none of it.
local function unitValueAtStop(stored, itemID)
  local atStop = stored.stopValues and stored.stopValues[itemID]
  if atStop and atStop.quantity and atStop.quantity > 0 then
    return math.floor(atStop.value / atStop.quantity + 0.5)
  end
  local value, quantity = 0, 0
  for link, entry in pairs(stored.items or {}) do
    if ns.ItemLinks.itemID(link) == itemID then
      value = value + entry.quantity * entry.itemValue
      quantity = quantity + entry.quantity
    end
  end
  if quantity == 0 then
    return nil
  end
  return math.floor(value / quantity + 0.5)
end

-- Every item ID a stored session holds, once each.
local function itemIDs(stored)
  local ids = {}
  for link in pairs(stored.items or {}) do
    local itemID = ns.ItemLinks.itemID(link)
    if itemID then
      ids[itemID] = true
    end
  end
  return ids
end

-- Oldest stop first; sessions stopped in the same second keep the order
-- the history keeps them in.
local function byStop(a, b)
  if a.stoppedAt ~= b.stoppedAt then
    return a.stoppedAt < b.stoppedAt
  end
  return a.position < b.position
end

-- An index of `history` (KezanDB's history, see Core/StoredSession.lua)
-- by item ID: { [itemID] = { { stoppedAt, value, character, startZone,
-- position }, ... } }, oldest stop first, value being the item's value per
-- unit at stop (see unitValueAtStop) and position the session's in the
-- history, sessions whose values at stop are unknown left out. Every
-- character's sessions are in it: item values are
-- account-wide. Built in one pass, so that a tooltip can ask about any
-- item at once.
function PriceHistory.index(history)
  local byItem = {}
  for position, stored in ipairs(history) do
    local ids = ns.StoredSession.stopValuesKnown(stored) and itemIDs(stored) or {}
    for itemID in pairs(ids) do
      local value = unitValueAtStop(stored, itemID)
      if value then
        byItem[itemID] = byItem[itemID] or {}
        table.insert(byItem[itemID], {
          stoppedAt = stored.stoppedAt,
          value = value,
          character = stored.character,
          startZone = stored.startZone,
          position = position,
        })
      end
    end
  end
  for _, list in pairs(byItem) do
    table.sort(list, byStop)
  end
  return byItem
end

-- What an index is built from, so that a kept index can tell it is out of
-- date: the history's length and its newest session's key. A session
-- only joins the history at the end, and one deleted shortens it, so
-- either changes whenever the sessions in it do; a re-price keeps the
-- values at stop.
function PriceHistory.indexKey(history)
  local newest = history[#history]
  return ("%d|%s"):format(#history, newest and ns.StoredSession.key(newest) or "")
end

-- The item's price history from an index: its latest PriceHistory.LIMIT
-- values at stop, oldest first, { stoppedAt, value, character, startZone }
-- each, new tables. Empty when no session holds it.
function PriceHistory.of(index, itemID)
  local list = index[itemID] or {}
  local values = {}
  for position = math.max(1, #list - PriceHistory.LIMIT + 1), #list do
    local entry = list[position]
    table.insert(values, {
      stoppedAt = entry.stoppedAt,
      value = entry.value,
      character = entry.character,
      startZone = entry.startZone,
    })
  end
  return values
end

-- The tooltip's line on a price history: "Your values at stop (9
-- sessions): 18g to 14g (-22%)", from the first value to the last, the
-- percent left out when the first was 0. Nil with fewer than 2 values.
-- moneyText(copper): money as the line shows it.
function PriceHistory.line(values, moneyText)
  if #values < 2 then
    return nil
  end
  local first, last = values[1].value, values[#values].value
  local text = ("Your values at stop (%d sessions): %s to %s"):format(#values, moneyText(first), moneyText(last))
  if first > 0 then
    text = ("%s (%s)"):format(text, ns.TodayValues.percentText((last - first) / first))
  end
  return text
end

ns.PriceHistory = PriceHistory
