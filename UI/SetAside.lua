-- In-game layer: a session set aside, as the player sees it (#82,
-- Core/SetAside.lua, ADR 0011). /kz aside puts the current session aside, so
-- that another can start, and /kz back brings it back, stopping the
-- current one, which is kept in the history. Raid auto-start (UI/Raid.lua)
-- and the dungeon setting set one aside by themselves.
--
-- A session set aside is never forgotten: the GPH frame has a row for it in
-- both layouts (UI/Frame.lua), the Session section a line
-- (UI/Sections/Session.lua), the minimap button's tooltip one, and the line
-- at login names it (Game/Lifecycle.lua).
--
-- For other modules:
--   ns.setSessionAside() and ns.bringSessionBack() are the commands; each
--     returns true, or prints the tracker's reason and returns nil.
--   ns.confirmBringBack() brings it back, asking first when that stops the
--     current session: what a click does, as it is easier to miss.
--   ns.canSetAside() is whether there is a session to set aside and room
--     for it.
--   ns.addSetAsideMenu(rootDescription) adds both to a menu, as they apply.
--   ns.setAsideLabel(), ns.setAsideText() and ns.addSetAsideLines(tooltip)
--     are the frame row's.
--   ns.asideStaysText() is " Your Felwood session stays set aside.", or "".
--   ns.offerSetAside() says after a stop that one is still set aside.
--   ns.saySessionStopped(stopped) says that Kezan stopped a session, or that
--     going back stopped it, given its detail.
--   ns.sayDungeonSession(did, stopped) says what entering or leaving a
--     dungeon did (tracker:placeSeen, tracker:outsideDungeon).
--   ns.watchDungeonSession() stops the dungeon's session once it has waited
--     its hour.
--   ns.isDungeonAsideOn() and ns.setDungeonAside(on), for the settings.

local _, ns = ...

local SetAside = ns.SetAside

-- "42m, 18g": a session's active time and net gold, or "42m · 18g".
local function figuresText(figures, separator)
  return ns.durationText(figures.activeTime) .. (separator or ", ") .. ns.wholeMoneyText(figures.net)
end

-- Redraws what shows the current session and the one set aside; the frame
-- redraws itself every second.
local function refresh()
  ns.refreshSessionSection()
  ns.refreshRaids()
  ns.refreshDungeons()
end

function ns.canSetAside()
  local aside = ns.tracker:sessionAside()
  return ns.tracker:currentSession() ~= nil and (aside == nil or SetAside.isWaiting(aside))
end

function ns.saySessionStopped(stopped)
  ns.refreshHistory()
  ns.refreshZones()
  ns.print(("Your %s is stopped and in the history: %s net."):format(SetAside.name(stopped), figuresText(stopped)))
  ns.printRecordsBeaten(stopped.key)
end

function ns.setSessionAside()
  local ok, stopped = ns.tracker:aside()
  if not ok then
    ns.print(stopped)
    return nil
  end
  if stopped then
    ns.saySessionStopped(stopped)
  end
  local figures = ns.tracker:asideFigures()
  ns.print(("Your %s is set aside at %s net. /kz start starts another; /kz back returns to it."):format(
    SetAside.name(figures), figuresText(figures)))
  refresh()
  return true
end

function ns.bringSessionBack()
  local ok, stopped = ns.tracker:back()
  if not ok then
    ns.print(stopped)
    return nil
  end
  if stopped then
    ns.saySessionStopped(stopped)
    ns.sayAhCutOnce(stopped)
  end
  local figures = ns.tracker:frameFigures()
  local text = "Back to your %s at %s net. It is running."
  if figures.state == "paused" then
    text = "Back to your %s at %s net. It is paused, as it was; /kz resume continues it."
  end
  ns.print(text:format(SetAside.name(ns.tracker:currentSession()), figuresText(figures)))
  refresh()
  return true
end

StaticPopupDialogs.KEZAN_BACK_TO_SESSION = {
  text = "Stop your %s and go back to your %s? The one you stop is kept in the history.",
  button1 = "Go back",
  button2 = "Cancel",
  -- starts: when the two sessions the question named were started.
  OnAccept = function(_, starts)
    local current, aside = ns.tracker:currentSession(), ns.tracker:sessionAside()
    if not current or not aside or current.startedAt ~= starts.current or aside.startedAt ~= starts.aside then
      ns.print("Your sessions have changed since, so nothing was stopped.")
      return
    end
    ns.bringSessionBack()
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

function ns.confirmBringBack()
  local current, aside = ns.tracker:currentSession(), ns.tracker:sessionAside()
  if not current or not aside then
    ns.bringSessionBack()
    return
  end
  StaticPopup_Show("KEZAN_BACK_TO_SESSION", SetAside.name(current), SetAside.otherName(aside, current),
    { current = current.startedAt, aside = aside.startedAt })
end

ns.sessionCommands.aside = ns.setSessionAside
ns.sessionCommands.back = ns.bringSessionBack
ns.addCommand("aside", "set the session aside, so that another can start", ns.setSessionAside)
ns.addCommand("back", "go back to the session set aside; the one running stops and is kept", ns.bringSessionBack)

function ns.addSetAsideMenu(rootDescription)
  if ns.canSetAside() then
    rootDescription:CreateButton("Set the session aside", function()
      ns.setSessionAside()
    end)
  end
  local aside = ns.tracker:sessionAside()
  if aside then
    rootDescription:CreateButton(("Go back to your %s"):format(SetAside.name(aside)), function()
      ns.confirmBringBack()
    end)
  end
end

-- The frame's row, as "Set aside: Felwood" and "42m · 18g". Without a start
-- zone, "Set aside".
function ns.setAsideLabel()
  local aside = ns.tracker and ns.tracker:sessionAside()
  local place = aside and (ns.Raid.isRaidNight(aside) and aside.instance or aside.startZone)
  return place and "Set aside: " .. place or "Set aside"
end

function ns.setAsideText()
  local figures = ns.tracker and ns.tracker:asideFigures()
  return figures and figuresText(figures, " · ") or ""
end

function ns.addSetAsideLines(tooltip)
  local figures = ns.tracker:asideFigures()
  if not figures then
    return
  end
  tooltip:AddDoubleLine("Active time", ns.activeTimeText(figures.activeTime), 1, 0.82, 0, 1, 1, 1)
  tooltip:AddDoubleLine("Net", ns.signedMoneyText(figures.net), 1, 0.82, 0, 1, 1, 1)
  local text = "It counts nothing while it is set aside, and was running."
  if figures.isWaiting then
    text = "It waits for your next run. An hour after you left the dungeon it stops and is kept in the history."
  elseif figures.returnsOnLeaving then
    text = "It comes back when you leave the dungeon."
  elseif figures.state == "paused" then
    text = "It counts nothing while it is set aside, and was paused."
  end
  tooltip:AddLine(text, 1, 1, 1, true)
  tooltip:AddLine(ns.tracker:currentSession() and "/kz back stops the current session and returns to this one."
    or "/kz back returns to it.", 0.6, 0.6, 0.6, true)
end

function ns.asideStaysText()
  local aside = ns.tracker:sessionAside()
  return aside and (" Your %s stays set aside."):format(SetAside.name(aside)) or ""
end

function ns.offerSetAside()
  local figures = ns.tracker:asideFigures()
  if not figures then
    return
  end
  local text = "Your %s is still set aside at %s net. /kz back returns to it."
  if figures.returnsOnLeaving then
    text = "Your %s is still set aside at %s net. It comes back when you leave the dungeon, or now with /kz back."
  end
  ns.print(text:format(SetAside.name(figures), figuresText(figures)))
end

-- The dungeon setting.

-- The session set aside that kept a dungeon from getting its own, by its
-- start, once said: a farm enters again and again.
local saidTaken

local function sayTaken(current, aside)
  if saidTaken == aside.startedAt then
    return
  end
  saidTaken = aside.startedAt
  ns.print(("This dungeon counts in your %s, as your %s is set aside already and only one can be."):format(
    SetAside.name(current), SetAside.otherName(aside, current)))
end

function ns.sayDungeonSession(did, stopped)
  if stopped then
    ns.saySessionStopped(stopped)
  end
  if not did then
    return
  end
  local current, aside = ns.tracker:currentSession(), ns.tracker:sessionAside()
  if did == "taken" then
    sayTaken(current, aside)
  elseif did == "aside" or did == "continued" then
    local text = "Your %s goes on."
    if did == "aside" then
      text = "Your %s started."
    elseif current.state == "paused" then
      text = "Back to your %s, paused as it was; /kz resume continues it."
    end
    text = text:format(SetAside.name(current))
    if aside then
      text = ("%s Your %s is set aside until you leave."):format(text, SetAside.name(aside))
    end
    ns.print(text)
  else
    local text = ("Back to your %s."):format(SetAside.name(current))
    if current.state == "paused" then
      text = ("Back to your %s, paused as it was."):format(SetAside.name(current))
    end
    if aside then
      text = ("%s Your %s waits an hour for your next run."):format(text, SetAside.name(aside))
    end
    ns.print(text)
  end
  ns.watchDungeonSession()
  refresh()
end

-- Stops the dungeon's session once its hour is over, and says so.
local function finishDungeonSession()
  local stopped = ns.tracker and ns.tracker:finishDungeonSession()
  if stopped then
    ns.saySessionStopped(stopped)
    refresh()
  end
end

function ns.watchDungeonSession()
  local aside = ns.tracker:sessionAside()
  if aside and SetAside.isWaiting(aside) then
    -- Just past the hour. One that came back meanwhile and waits again has
    -- a later timer of its own, and this one finds it not over.
    C_Timer.After(math.max(1, aside.aside.at + SetAside.WAIT_SECONDS + 2 - time()), finishDungeonSession)
  end
end

-- Whether a dungeon gets a session of its own. Call it after ADDON_LOADED.
function ns.isDungeonAsideOn()
  return ns.tracker:dungeonAside()
end

-- Turns that on or off, for the settings. The choice is saved. Call it after
-- ADDON_LOADED.
function ns.setDungeonAside(on)
  ns.tracker:setDungeonAside(on)
end
