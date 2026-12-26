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
-- rounded: its units' value over its units; nil when the session doesn't
-- hold it or its values at stop are unknown. links, optional: the session's
-- links of it (Core/LootIndex.lua).
function PriceHistory.unitValue(stored, itemID, links)
  if not ns.StoredSession.stopValuesKnown(stored) then
    return nil
  end
  local atStop = stored.stopValues and stored.stopValues[itemID]
  local sum, quantity, isHeld = 0, 0, false
  links = links or ns.LootIndex.linksIn(stored, itemID)
  for index = 1, ns.LootIndex.linkCount(links) do
    local entry = stored.items and stored.items[ns.LootIndex.linkAt(links, index)]
    if entry then
      sum, quantity, isHeld = sum + entry.quantity * entry.itemValue, quantity + entry.quantity, true
    end
  end
  if isHeld and atStop and atStop.quantity and atStop.quantity > 0 then
    return math.floor(atStop.value / atStop.quantity + 0.5)
  end
  return quantity > 0 and math.floor(sum / quantity + 0.5) or nil
end

-- Whether the item's value at stop in a stored session was one to check
-- (Core/PriceDoubt.lua), which the player hasn't accepted.
function PriceHistory.isToCheck(stored, itemID)
  if stored.stopValues then
    return stored.stopValues[itemID] ~= nil and stored.stopValues[itemID].doubtful == true
  end
  for link, entry in pairs(stored.doubtful and stored.items or {}) do
    if entry.doubt and ns.HistoryIndex.itemID(link) == itemID then
      return true
    end
  end
  return false
end

-- The item's price history from `known`, its entry of the loot index
-- (Core/LootIndex.lua), nil when no session knows it: its value per unit at
-- stop in the latest PriceHistory.LIMIT sessions that have one, oldest stop
-- first, { stoppedAt, value, character, startZone } each. Sessions stopped in
-- the same second keep the order the history keeps them in. One whose values
-- at stop are unknown gives none, nor does a value to check
-- (PriceHistory.isToCheck). Every character's sessions are in it: item values
-- are account-wide.
function PriceHistory.of(known, itemID)
  local values = {}
  for index = known and known.count or 0, 1, -1 do
    local stored = known.sessions[index]
    -- A clock set back stopped one before the others, so all are looked at,
    -- but only one late enough is valued.
    if #values < PriceHistory.LIMIT or stored.stoppedAt > values[1].stoppedAt then
      local value = PriceHistory.unitValue(stored, itemID, known.links[index])
      if value and not PriceHistory.isToCheck(stored, itemID) then
        local place = 1
        while values[place] and values[place].stoppedAt < stored.stoppedAt do
          place = place + 1
        end
        table.insert(values, place, {
          stoppedAt = stored.stoppedAt, value = value, character = stored.character, startZone = stored.startZone,
        })
        if #values > PriceHistory.LIMIT then
          table.remove(values, 1)
        end
      end
    end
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
