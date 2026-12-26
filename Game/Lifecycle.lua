-- In-game layer: game-loaded and game-unloading adapters. They tell the
-- tracker when the client loads (a UI reload or an initial login) and when
-- it is about to write the saved variables
-- (research/2026-11-27-opened-items-reload-and-zone.md, section 3). It also
-- says the one chat line Kezan has at login, whatever there is to say.
--
-- For other modules:
--   ns.addLoginText(text) adds to that line, after the session's own part.
--     text() is called once, a few seconds after a login, never at a
--     reload, and returns a sentence, or nil when it has nothing to say.
--   ns.isLoginLineToCome() is whether that line is still to be said, from a
--     login until then: what would be said by itself can wait to be in it.

local _, ns = ...

local isSecret = ns.isSecret

-- How long after the login the line is said, in seconds, so that it comes
-- after the game's own.
local LOGIN_DELAY = 5

local loginTexts = {}
local isLineToCome = false

function ns.isLoginLineToCome()
  return isLineToCome
end

function ns.addLoginText(text)
  table.insert(loginTexts, text)
end

-- Says what there is to say at login, in one line. pausedId: the id of the
-- session logging out paused, or nil; stopped: the dungeon's
-- session that stopped meanwhile, or nil.
local function sayAtLogin(pausedId, stopped)
  isLineToCome = false
  local current = ns.tracker:currentSession()
  -- The player may have been quicker than the line.
  local isPaused = current ~= nil and ns.tracker:currentId() == pausedId and current.state == "paused"
  local parts = { ns.SetAside.loginText(isPaused and current or nil, ns.tracker:sessionAside(), stopped) }
  for _, text in ipairs(loginTexts) do
    table.insert(parts, (text()))
  end
  if #parts > 0 then
    ns.print(table.concat(parts, " "))
  end
end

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
  -- aside. A reload changes neither, so it says nothing but that a
  -- dungeon's session has waited its hour.
  local after = tracker:currentSession()
  local isPaused = wasRunning and after ~= nil and after.state == "paused"
  local stopped = tracker:finishDungeonSession()
  if not isReload then
    local pausedId = tracker:currentId()
    isLineToCome = true
    C_Timer.After(LOGIN_DELAY, function()
      sayAtLogin(isPaused and pausedId or nil, stopped)
    end)
  elseif stopped then
    ns.print(ns.SetAside.loginText(nil, nil, stopped))
  end
  ns.watchDungeonSession()
  -- Behind the loading screen, not at the first loot or tooltip.
  tracker:readHistory()
end)

-- The last event before the client writes the saved variables, on logout,
-- disconnect, quit and /reload.
ns.on("PLAYER_LOGOUT", function()
  if ns.tracker then
    ns.tracker:gameUnloading()
  end
end)
