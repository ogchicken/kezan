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

-- Each item's value per unit at stop in one stored session, whole
-- copper, rounded: its units' value over its units, { [itemID] = value }
-- for every item the session holds. One pass over the session's items,
-- so that an index of a long history stays quick to build.
local function unitValuesAtStop(stored)
  local sums = {}
  for link, entry in pairs(stored.items or {}) do
    local itemID = ns.HistoryIndex.itemID(link)
    if itemID then
      local sum = sums[itemID] or { value = 0, quantity = 0 }
      sums[itemID] = sum
      sum.value = sum.value + entry.quantity * entry.itemValue
      sum.quantity = sum.quantity + entry.quantity
    end
  end
  local values = {}
  for itemID, sum in pairs(sums) do
    local atStop = stored.stopValues and stored.stopValues[itemID]
    if atStop and atStop.quantity and atStop.quantity > 0 then
      values[itemID] = math.floor(atStop.value / atStop.quantity + 0.5)
    elseif sum.quantity > 0 then
      values[itemID] = math.floor(sum.value / sum.quantity + 0.5)
    end
  end
  return values
end

-- The item's value per unit at stop in one stored session, as the index
-- has it; nil when the session doesn't hold it or its values at stop are
-- unknown.
function PriceHistory.unitValue(stored, itemID)
  return ns.StoredSession.stopValuesKnown(stored) and unitValuesAtStop(stored)[itemID] or nil
end

-- Adds a stored session's values to `index`, an index of a history by item
-- ID (Core/HistoryIndex.lua): { [itemID] = { { stoppedAt, value, character,
-- startZone }, ... } }, the latest PriceHistory.LIMIT, oldest stop first,
-- value being the item's value per unit at stop (see unitValuesAtStop);
-- sessions stopped in the same second keep the order the history keeps them
-- in. One whose values at stop are unknown adds none. Every character's
-- sessions are in it: item values are account-wide.
function PriceHistory.add(index, stored)
  if not ns.StoredSession.stopValuesKnown(stored) then
    return
  end
  for itemID, value in pairs(unitValuesAtStop(stored)) do
    local list = index[itemID] or {}
    index[itemID] = list
    -- As a rule at the end; a clock set back stopped one before the others.
    local place = #list + 1
    while place > 1 and list[place - 1].stoppedAt > stored.stoppedAt do
      place = place - 1
    end
    table.insert(list, place, {
      stoppedAt = stored.stoppedAt, value = value, character = stored.character, startZone = stored.startZone,
    })
    if #list > PriceHistory.LIMIT then
      table.remove(list, 1)
    end
  end
end

-- The item's price history from an index: its latest values at stop, oldest
-- first, { stoppedAt, value, character, startZone } each, new tables. Empty
-- when no session holds it.
function PriceHistory.of(index, itemID)
  local values = {}
  for position, entry in ipairs(index[itemID] or {}) do
    values[position] = {
      stoppedAt = entry.stoppedAt, value = entry.value, character = entry.character, startZone = entry.startZone,
    }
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
