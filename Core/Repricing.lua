-- Session core (ADR 0003): re-pricing a stopped session, at the player's
-- request, at today's item values. Internal to the session core; only the
-- tracker calls it.
--
-- A stopped session's items keep the item values they had at stop (see
-- Core/StoredSession.lua). Re-pricing gives its looted items and its
-- consumables used their item values now, in the valuation context the
-- tracker gives (the price source, the item rules, the AH cut and the
-- stale price and gear value policies of today), and works out again
-- every figure that follows from them, and values its Reals at today's
-- value of a Real (Core/Currency.lua). What was counted, not valued,
-- never changes: raw gold, spending, quantities, Reals, active time,
-- kills. The value per kill follows the items (Core/Kills.lua). An item
-- whose value can't be known now, as one the client has not loaded since
-- login or gear whose disenchant value reads a material not loaded yet,
-- keeps the priced value it had (Items.refreshLoaded), and so do the
-- Reals when today's value of a Real is unknown: re-pricing never writes
-- a value of 0 for good because the client was slow. The session keeps
-- when it was re-priced, `repricedAt`, which its detail shows, and, from
-- the first re-pricing on, its looted items' values at stop, `stopValues`,
-- which estimated versus sold compares its sales with (Sales.lootValues,
-- ADR 0007), and its Reals' value at stop, `stopRealsValue`, which today's
-- prices compare with (Core/TodayValues.lua). A session re-priced before `stopValues` were kept has item
-- values from that re-pricing, not from stop, so it is given none: its
-- values at stop stay unknown (StoredSession.stopValuesKnown).

local _, ns = ...

local Repricing = {}

-- A stored session's looted item values by item ID, as Sales.lootValues
-- gives them.
local function lootValues(items)
  local list = {}
  for link, entry in pairs(items or {}) do
    table.insert(list, { link = link, quantity = entry.quantity, itemValue = entry.itemValue })
  end
  return ns.Sales.lootValues(list)
end

-- A stored session's values at stop, its items still having them: one whose
-- price was to be checked then stays known as such (PriceHistory.isToCheck).
local function valuesAtStop(stored)
  local values = lootValues(stored.items)
  for link, entry in pairs(stored.doubtful and stored.items or {}) do
    local value = entry.doubt and values[ns.ItemLinks.itemID(link)]
    if value then
      value.doubtful = true
    end
  end
  return values
end

-- Works out again the net figures of a stored session whose costs are known,
-- and its kill figures.
local function costsChanged(stored)
  if stored.spent ~= nil then
    stored.net = stored.total - stored.spent - stored.consumedValue
    stored.netGph = ns.Money.perHour(stored.net, stored.activeTime)
  end
  ns.Kills.revalue(stored)
end

-- Re-values `stored`, a stored session, in `context` (see
-- Valuation.itemValue), as of `now`: its looted items in `context`, its
-- consumables used in `consumedContext`, as the player now has them
-- valued (buying or selling price; `context` when nil), and its Reals at
-- `realValue`, the value of a Real (nil when unknown). Its raid night
-- pulls follow, as they take their consumables' values from it. The figures follow as the tracker
-- works them out for a running session (Core/Tracker.lua, figuresOf). A
-- session stored before spending was counted has no spending, consumables
-- used, net gold or net GPH, and still has none after: they can't be
-- known. Returns how many items, looted and consumables used, kept their
-- values because they have not loaded, so that the player can be told.
function Repricing.reprice(stored, context, now, consumedContext, realValue)
  if ns.StoredSession.stopValuesKnown(stored) then
    stored.stopValues = stored.stopValues or valuesAtStop(stored)
  end
  if stored.repricedAt == nil and stored.stopRealsValue == nil then
    stored.stopRealsValue = stored.realsValue
  end
  local left = ns.Items.refreshLoaded(stored.items, context)
    + ns.Items.refreshLoaded(stored.consumed, consumedContext or context)
  ns.Currency.revalue(stored, realValue)
  local seconds = stored.activeTime
  stored.lootedItemValue = ns.Items.value(stored.items)
  stored.total = stored.rawGold + stored.lootedItemValue + (stored.realsValue or 0)
  stored.gph = ns.Money.perHour(stored.total, seconds)
  stored.topDropValue = ns.Items.topDrop(stored.items)
  stored.gphWithoutTop = ns.Money.perHour(stored.total - stored.topDropValue, seconds)
  if stored.spent ~= nil then
    stored.consumedValue = ns.Items.value(stored.consumed)
  end
  costsChanged(stored)
  ns.PriceDoubt.mark(stored)
  stored.repricedAt = now
  return left
end

-- Works out again what a stored session spent, and what follows from it,
-- once a purchase was left out of its costs or put back.
function Repricing.respend(stored)
  stored.spent = 0
  for _, copper in pairs(stored.spending) do
    stored.spent = stored.spent + copper
  end
  costsChanged(stored)
end

ns.Repricing = Repricing
