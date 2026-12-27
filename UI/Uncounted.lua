-- In-game layer: says that loot doesn't count while the session is paused or
-- none runs (Core/Uncounted.lua decides when, Game/LootSources.lua reads the
-- loot windows). The setting under Sessions turns it off, and with it the
-- lines on entering a dungeon or a raid with a paused session
-- (UI/SetAside.lua).
--
-- For other modules:
--   ns.sayLootUncounted() says it.
--   ns.isUncountedReminderOn() and ns.setUncountedReminder(on), for the
--     settings.

local _, ns = ...

function ns.sayLootUncounted()
  ns.print(ns.tracker:uncountedText())
end

-- Call both after ADDON_LOADED. The choice is saved.
function ns.isUncountedReminderOn()
  return ns.tracker:uncountedReminder()
end

function ns.setUncountedReminder(on)
  ns.tracker:setUncountedReminder(on)
end
