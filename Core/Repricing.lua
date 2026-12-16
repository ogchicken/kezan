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
-- kills. The value per kill follows the items (Core/Kills.lua). The session
-- keeps when it was re-priced, `repricedAt`, which its detail shows, and,
-- from the first re-pricing on, its looted items' values at stop,
-- `stopValues`, which estimated versus sold compares its sales with
-- (Sales.lootValues, ADR 0007).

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

-- Re-values `stored`, a stored session, in `context` (see
-- Valuation.itemValue), as of `now`: its looted items in `context`, its
-- consumables used in `consumedContext`, as the player now has them
-- valued (buying or selling price; `context` when nil), and its Reals at
-- `realValue`, the value of a Real (nil when unknown). Its raid night
-- pulls follow, as they take their consumables' values from it. The figures follow as the tracker
-- works them out for a running session (Core/Tracker.lua, figuresOf). A
-- session stored before spending was counted has no spending, consumables
-- used, net gold or net GPH, and still has none after: they can't be
-- known.
function Repricing.reprice(stored, context, now, consumedContext, realValue)
  stored.stopValues = stored.stopValues or lootValues(stored.items)
  ns.Items.refresh(stored.items, context)
  ns.Items.refresh(stored.consumed, consumedContext or context)
  ns.Currency.revalue(stored, realValue)
  local seconds = stored.activeTime
  stored.lootedItemValue = ns.Items.value(stored.items)
  stored.total = stored.rawGold + stored.lootedItemValue + (stored.realsValue or 0)
  stored.gph = ns.Money.perHour(stored.total, seconds)
  stored.topDropValue = ns.Items.topValue(stored.items)
  stored.gphWithoutTop = ns.Money.perHour(stored.total - stored.topDropValue, seconds)
  if stored.spent ~= nil then
    stored.consumedValue = ns.Items.value(stored.consumed)
    stored.net = stored.total - stored.spent - stored.consumedValue
    stored.netGph = ns.Money.perHour(stored.net, seconds)
  end
  ns.Kills.revalue(stored)
  stored.repricedAt = now
end

ns.Repricing = Repricing
