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
-- - farm: what the running session counts: loot, coin, a kill, a node, a
--   boss, a death, Reals, spending, a consumable used, or a looted item
--   opened. The tracker's calls are hooked, but for its chat lines
--   (Game/Chat.lua), as most of those are other players'. Counted loot
--   valued once its item info arrived is this too (Kezan.lua);
-- - sales: a posting, a cancel, a sale or a return, or an auction whose time is up
--   (Game/Sales.lua);
-- - outcomes: loot left the bags another way, or the player turned
--   following it on or off (Game/Outcomes.lua);
-- - holdings: what a character holds (Game/Inventory.lua);
-- - sessions: which session is current, set aside or in the history, or
--   anything but what is counted of one: whether it runs, its note, its
--   zone, its runs, a re-price, a raid mark, money told after it stopped
--   (Game/Money.lua). The tracker's own calls are hooked here too, so that
--   a session Kezan swaps, stops or starts by itself is told like one the
--   player did;
-- - goals: a gold goal was reached (UI/Sections/Goals.lua);
-- - info: item info Kezan asked the client for and didn't have has
--   arrived, a disenchant material's too (Game/ItemFacts.lua);
-- - names: the name of a mob was learned (Game/LootSources.lua).
-- The prices a price addon has are no change of these kinds: those are
-- read again when a page is.
--
-- For other modules:
--   ns.changed(kind) says so.
--   ns.onChange(handler) calls handler(changes) a moment later, once for
--     all that changed since: changes[kind] is true. What the player just
--     chose and what became of a session is told a frame later, the rest
--     within GATHER_SECONDS, but for the kinds of PACE, which come for as
--     long as the player farms or a page loads. The handler sees to it
--     that nothing is worked out for a page not on screen.

local addonName, ns = ...

-- How long changes that come in bursts, as loot and bag updates do, are
-- gathered.
local GATHER_SECONDS = 0.5
local AT_ONCE = { values = true, kept = true, sessions = true, goals = true }

-- The kinds told `first` seconds after the first of a burst, and then no
-- oftener than every `every` seconds: the pages that follow them are put
-- together whole each time. With a history so long that it takes a while, the wait is
-- REST times as long as the last telling of the kind took, so that
-- following a farm takes about a hundredth of the game's time, but
-- MAX_REST_SECONDS at most.
local PACE = {
  farm = { first = 1, every = 5 },
  info = { first = GATHER_SECONDS, every = 2 },
}
local REST = 100
local MAX_REST_SECONDS = 30

-- The tracker's calls that change what an item is worth, or a Real.
local VALUE_SETTERS = {
  "setItemRule", "setPriceSource", "setAhCut", "setStalePrices", "setGearValue", "setSlowSellers",
  "setConsumableValue", "setRealPrice", "resetCrateRate", "acceptPrice",
}

-- Those that count something of the running session.
local FARM_CALLS = {
  "lootSources", "hiddenLootWindow", "lootWindowOpened", "spent", "refunded", "consumed", "encounterEnded", "died",
  "realsCounted",
}

-- Those that change which session is where, or what is kept of one. Every
-- start, stop, discard and swap goes through the first two.
local SESSION_CALLS = {
  "setCurrentSession", "setSessionAside", "pause", "resume", "setNote", "setStoredNote", "setZone",
  "markRaidNight", "markStoredRaidNight", "placeSeen", "dungeonReset", "startNewRun", "joinRun", "splitRun", "reprice",
  "deleteSession", "deleteSessions", "leaveOutPurchase", "acceptPrice",
}

local handlers = {}
-- When each kind that changed since is due, by GetTime.
local due = {}
-- When each kind of PACE may be told again.
local restsUntil = {}
-- The one timer to come, and when it runs; nil when none does.
local timer, wakesAt

function ns.onChange(handler)
  table.insert(handlers, handler)
end

local tell -- defined below

local function wakeAt(at)
  if not wakesAt or at < wakesAt then
    if timer then
      timer:Cancel()
    end
    wakesAt = at
    timer = C_Timer.NewTimer(math.max(0, at - GetTime()), tell)
  end
end

-- Tells what is due. All but the kinds of PACE is, whichever of them the
-- timer was for, so that a page is filled once for all of it.
function tell()
  local now = GetTime()
  timer, wakesAt = nil, nil
  local changes = {}
  for kind, at in pairs(due) do
    if not PACE[kind] or at <= now then
      changes[kind] = true
    end
  end
  for kind in pairs(changes) do
    due[kind] = nil
  end
  for _, at in pairs(due) do
    wakeAt(at)
  end
  if next(changes) == nil then
    return
  end
  local began = GetTimePreciseSec()
  ns.callEach(handlers, changes)
  local took = GetTimePreciseSec() - began
  for kind in pairs(changes) do
    if PACE[kind] then
      restsUntil[kind] = now + math.max(PACE[kind].every, math.min(MAX_REST_SECONDS, REST * took))
    end
  end
end

function ns.changed(kind)
  if due[kind] then
    return
  end
  local now, pace = GetTime(), PACE[kind]
  if pace then
    due[kind] = math.max(now + pace.first, restsUntil[kind] or 0)
  else
    due[kind] = now + (AT_ONCE[kind] and 0 or GATHER_SECONDS)
  end
  wakeAt(due[kind])
end

-- Kezan.lua builds the tracker in a handler registered before this one.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  for kind, names in pairs({ values = VALUE_SETTERS, farm = FARM_CALLS, sessions = SESSION_CALLS }) do
    for _, name in ipairs(names) do
      hooksecurefunc(ns.tracker, name, function()
        ns.changed(kind)
      end)
    end
  end
end)
