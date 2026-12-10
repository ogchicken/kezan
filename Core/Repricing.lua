-- Session core (ADR 0003): re-pricing a stopped session, at the player's
-- request, at today's item values. Internal to the session core; only the
-- tracker calls it.
--
-- A stopped session's items keep the item values they had at stop (see
-- Core/StoredSession.lua). Re-pricing gives its looted items and its
-- consumables used their item values now, in the valuation context the
-- tracker gives (the price source, the item rules, the AH cut and the
-- stale price and gear value policies of today), and works out again
-- every figure that follows from them. What was counted, not valued,
-- never changes: raw gold, spending, quantities, active time, kills. The
-- value per kill follows the items (Core/Kills.lua). The session
-- keeps when it was re-priced, `repricedAt`, which its detail shows.

local _, ns = ...

local Repricing = {}

-- Re-values `stored`, a stored session, in `context` (see
-- Valuation.itemValue), as of `now`: its looted items in `context`, its
-- consumables used in `consumedContext`, as the player now has them
-- valued (buying or selling price; `context` when nil). Its raid night
-- pulls follow, as they take their consumables' values from it. The figures follow as the tracker
-- works them out for a running session (Core/Tracker.lua, figuresOf). A
-- session stored before spending was counted has no spending, consumables
-- used, net gold or net GPH, and still has none after: they can't be
-- known.
function Repricing.reprice(stored, context, now, consumedContext)
  ns.Items.refresh(stored.items, context)
  ns.Items.refresh(stored.consumed, consumedContext or context)
  local seconds = stored.activeTime
  stored.lootedItemValue = ns.Items.value(stored.items)
  stored.total = stored.rawGold + stored.lootedItemValue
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
