-- In-game layer: game-loaded and game-unloading adapters. They tell the
-- tracker when the client loads (a UI reload or an initial login) and when
-- it is about to write the saved variables
-- (research/2026-11-27-opened-items-reload-and-zone.md, section 3).

local _, ns = ...

local isSecret = ns.isSecret

-- PLAYER_ENTERING_WORLD also fires on every loading screen between zones;
-- that is not a game load. The first of a load is one, whatever its flags
-- say, so that the tracker always learns the game loaded (its currency
-- reads wait for it; Tracker:readCurrencies), and no later one is. It is a
-- reload when its flags say so, else a login, as when a flag can't be
-- read, so that time logged out can never count.
local loaded = false

ns.on("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReloadingUi)
  local tracker = ns.tracker
  if not tracker then
    return
  end
  -- The Lua state starts afresh with every load, so only the first is a
  -- load. Set first, so that an error in gameLoaded can't make a later
  -- loading screen one.
  if loaded then
    return
  end
  loaded = true
  local secret = isSecret(isInitialLogin) or isSecret(isReloadingUi)
  local before = tracker:currentSession()
  local wasRunning = before ~= nil and before.state == "running"
  local isReload = not secret and not isInitialLogin and isReloadingUi
  tracker:gameLoaded(isReload and "reload" or "login")
  -- A login pauses a running session, so that the time logged out
  -- doesn't count; say so, as the frame may be hidden, and name the one set
  -- aside, in one line. A reload changes neither, so it says nothing but
  -- that a dungeon's session has waited its hour.
  local after = tracker:currentSession()
  local isPaused = wasRunning and after ~= nil and after.state == "paused"
  local stopped = tracker:finishDungeonSession()
  local text = ns.SetAside.loginText(isPaused, not isReload and tracker:sessionAside() or nil, stopped)
  if text then
    ns.print(text)
  end
  ns.watchDungeonSession()
end)

-- The last event before the client writes the saved variables, on logout,
-- disconnect, quit and /reload.
ns.on("PLAYER_LOGOUT", function()
  if ns.tracker then
    ns.tracker:gameUnloading()
  end
end)
