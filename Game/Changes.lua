-- In-game layer: the one way to say that something the pages show has
-- changed, and to hear of it. A page that shows a value, a sale or what is
-- held listens here and looks at itself again, if it is on screen; whoever
-- changes one says so once, whatever pages there are.
--
-- The kinds of change:
-- - values: what items are worth to Kezan: an item rule, the price source,
--   TradeSkillMaster's price string or any other choice under Item values,
--   wherever it was made. The tracker's own calls are hooked, so none of
--   those that change a value has to say it;
-- - kept: the keep list;
-- - loot: the running session looted an item, or had an opened one taken
--   off;
-- - sales: a posting, a sale or a return (Game/Sales.lua);
-- - outcomes: loot left the bags another way, or the player turned
--   following it on or off (Game/Outcomes.lua);
-- - holdings: what a character holds (Game/Inventory.lua).
-- A session that starts, stops or is deleted is no change of this kind:
-- see ns.refreshZones and ns.refreshHistory. Nor are the prices a price
-- addon has: those are read again when a page is.
--
-- For other modules:
--   ns.changed(kind, itemID) says so; itemID, for loot, when it is known.
--   ns.onChange(handler) calls handler(changes) a moment later, once for
--     all that changed since: changes[kind] is true, or, for loot whose
--     items are all known, a set of their item IDs. What the player just chose is told a frame later, the
--     rest within GATHER_SECONDS. The handler sees to it that nothing is
--     worked out for a page not on screen.

local addonName, ns = ...

-- How long changes that come in bursts, as loot and bag updates do, are
-- gathered.
local GATHER_SECONDS = 0.5
local AT_ONCE = { values = true, kept = true }

-- The tracker's calls that change what an item is worth, or a Real.
local VALUE_SETTERS = {
  "setItemRule", "setPriceSource", "setAhCut", "setStalePrices", "setGearValue", "setSlowSellers",
  "setConsumableValue", "setRealPrice",
}

local handlers = {}
local gathered = {}
-- The delay of the earliest telling to come, nil when none is.
local waiting

function ns.onChange(handler)
  table.insert(handlers, handler)
end

local function tell()
  waiting = nil
  if next(gathered) ~= nil then
    local changes = gathered
    gathered = {}
    ns.callEach(handlers, changes)
  end
end

function ns.changed(kind, itemID)
  if itemID == nil then
    gathered[kind] = true
  elseif gathered[kind] ~= true then
    gathered[kind] = gathered[kind] or {}
    gathered[kind][itemID] = true
  end
  local delay = AT_ONCE[kind] and 0 or GATHER_SECONDS
  if not waiting or delay < waiting then
    waiting = delay
    C_Timer.After(delay, tell)
  end
end

-- Kezan.lua builds the tracker in a handler registered before this one.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  for _, name in ipairs(VALUE_SETTERS) do
    hooksecurefunc(ns.tracker, name, function()
      ns.changed("values")
    end)
  end
end)
