-- In-game layer: a session set aside, as the player sees it (#82,
-- Core/SetAside.lua, ADR 0011). /kz aside puts the current session aside, so
-- that another can start, and /kz back brings it back, stopping the
-- current one, which is kept in the history. Raid auto-start (UI/Raid.lua)
-- and the dungeon setting set one aside by themselves.
--
-- A session set aside is never forgotten: the GPH frame has a row for it in
-- every layout (UI/Frame.lua), the Session section a line
-- (UI/Sections/Session.lua), the minimap button's tooltip one, and the line
-- at login names it (Game/Lifecycle.lua).
--
-- For other modules:
--   ns.setSessionAside(id) and ns.bringSessionBack(asked) are the commands;
--     each returns true, or prints the tracker's reason and returns nil.
--     id and asked name the sessions the player was asked about
--     (tracker:aside, tracker:back); nil means those of now.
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
--   ns.lateSessionName(stopped) is what a session stopped a moment ago is
--     called now, "Your other Felwood session" beside another Felwood one.
--   ns.notKeptText(name) says that a session stopped with nothing
--     in it (`notKept`) isn't in the history, `name` starting the sentence.
--   ns.sayDungeonSession(did, stopped) says what entering or leaving a
--     dungeon did (tracker:placeSeen, tracker:outsideDungeon).
--   ns.sayRaidUncounted() says that nothing counts in the raid just entered,
--     as the current session is paused (tracker:instanceEntered).
--   ns.watchDungeonSession() stops the dungeon's session once it has waited
--     its hour.
--   ns.isDungeonAsideOn() and ns.setDungeonAside(on), for the settings.

local _, ns = ...

local SetAside = ns.SetAside

-- "42m, 18g": a session's active time and net gold, or "42m · 18g".
local function figuresText(figures, separator)
  return ns.durationText(figures.activeTime) .. (separator or ", ") .. ns.wholeMoneyText(figures.net)
end

function ns.canSetAside()
  local aside = ns.tracker:sessionAside()
  return ns.tracker:currentSession() ~= nil and (aside == nil or SetAside.isWaiting(aside))
end

function ns.notKeptText(name)
  return ("%s stopped. It lasted under a minute with nothing looted, spent or killed, so it isn't kept in the"
    .. " history."):format(name)
end

function ns.lateSessionName(stopped)
  local current = ns.tracker:currentSession()
  return "Your " .. (current and SetAside.otherName(stopped, current) or SetAside.name(stopped))
end

-- isLate: said a moment later, when another session may be the current one.
local function saySessionStopped(stopped, isLate)
  local name = isLate and ns.lateSessionName(stopped) or "Your " .. SetAside.name(stopped)
  if stopped.notKept then
    -- Money still to come may put it in the history after all.
    ns.whenMoneySettled(stopped.id, function(isNowLate)
      local kept = ns.tracker:sessionDetail(stopped.key)
      if kept then
        saySessionStopped(kept, isNowLate)
      else
        ns.print(ns.notKeptText((isNowLate and ns.lateSessionName(stopped) or name) .. " is"))
      end
    end)
    return
  end
  ns.print(("%s is stopped and in the history: %s net."):format(name, figuresText(stopped)))
  ns.sayPriceChecks(stopped)
  ns.printRecordsBeaten(stopped.key)
end

function ns.saySessionStopped(stopped)
  saySessionStopped(stopped, false)
end

function ns.setSessionAside(id)
  local ok, stopped = ns.tracker:aside(id)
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
  return true
end

function ns.bringSessionBack(asked)
  local ok, stopped = ns.tracker:back(asked)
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
  return true
end

function ns.confirmBringBack()
  local current, aside = ns.tracker:currentSession(), ns.tracker:sessionAside()
  if not current or not aside then
    ns.bringSessionBack()
    return
  end
  -- The ids of the two sessions the question names.
  local asked = { current = ns.tracker:currentId(), aside = ns.tracker:asideId() }
  ns.ask({
    id = "backToSession", accept = "Go back",
    title = ("Go back to your %s?"):format(SetAside.otherName(aside, current)),
    text = ("Your %s stops, and is kept in the history."):format(SetAside.name(current)),
    run = function()
      ns.bringSessionBack(asked)
    end,
  })
end

-- A command is for the sessions of now, whatever was typed after it.
local function asideCommand()
  return ns.setSessionAside()
end

local function backCommand()
  return ns.bringSessionBack()
end

ns.sessionCommands.aside = asideCommand
ns.sessionCommands.back = backCommand
ns.addCommand("aside", "set the session aside, so that another can start", asideCommand)
ns.addCommand("back", "go back to the session set aside; the one running stops and is kept", backCommand)

function ns.addSetAsideMenu(rootDescription)
  local currentId, asideId = ns.tracker:currentId(), ns.tracker:asideId()
  if ns.canSetAside() then
    rootDescription:CreateButton("Set the session aside", function()
      ns.setSessionAside(currentId)
    end)
  end
  local aside = ns.tracker:sessionAside()
  if aside then
    rootDescription:CreateButton(("Go back to your %s"):format(SetAside.name(aside)), function()
      if ns.tracker:asideId() == asideId then
        -- The question names the session it would stop now.
        ns.confirmBringBack()
      else
        ns.bringSessionBack({ current = currentId, aside = asideId })
      end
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
-- id, once said: a farm enters again and again.
local saidTaken

local function sayTaken(current, aside)
  if saidTaken == ns.tracker:asideId() then
    return
  end
  saidTaken = ns.tracker:asideId()
  ns.print(("This dungeon counts in your %s, as your %s is set aside already and only one can be. /kz stop, then"
    .. " /kz start, gives it a session of its own."):format(SetAside.name(current), SetAside.otherName(aside, current)))
end

-- The current session is paused and stays current, so the dungeon counts
-- nowhere until the player does something.
local function sayPaused(current, aside)
  local reason = ""
  if ns.isDungeonAsideOn() and not ns.canSetAside() then
    reason = (", and your %s is set aside already"):format(SetAside.otherName(aside, current))
  end
  ns.print(("Nothing counts in this dungeon: your %s is paused%s. /kz resume counts it in that one; %s, then"
    .. " /kz start, gives it a session of its own."):format(SetAside.name(current), reason,
    ns.canSetAside() and "/kz aside" or "/kz stop"))
end

function ns.sayRaidUncounted()
  if not ns.isUncountedReminderOn() then
    return
  end
  ns.print(("Nothing counts in this raid: your %s is paused. /kz resume counts it in that one; %s, then /kz start,"
    .. " starts a new raid night."):format(SetAside.name(ns.tracker:currentSession()),
    ns.canSetAside() and "/kz aside" or "/kz stop"))
end

-- The dungeon's session runs on outside, with none to go back to by itself.
local function sayStays(current, aside)
  local text = ("Your %s goes on outside the dungeon. "):format(SetAside.name(current))
  if aside then
    text = text .. ("/kz back stops it and returns to your %s."):format(SetAside.otherName(aside, current))
  else
    text = text .. "/kz stop stops it and keeps it in the history."
  end
  ns.print(text)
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
  elseif did == "uncounted" then
    if ns.isUncountedReminderOn() then
      sayPaused(current, aside)
    end
  elseif did == "stays" then
    sayStays(current, aside)
  elseif did == "aside" or did == "continued" then
    local text = "Your %s goes on."
    if did == "aside" then
      text = "Your %s started."
    elseif current.state == "paused" then
      text = "Back to your %s, paused as it was, so nothing counts until /kz resume."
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
end

-- Stops the dungeon's session once its hour is over, and says so.
local function finishDungeonSession()
  local stopped = ns.tracker and ns.tracker:finishDungeonSession()
  if stopped then
    ns.saySessionStopped(stopped)
  end
end

function ns.watchDungeonSession()
  local aside = ns.tracker:sessionAside()
  if aside and SetAside.isWaiting(aside) then
    -- Just past the hour. One that came back meanwhile and waits again has
    -- a later timer of its own, and this one finds it not over.
    C_Timer.After(math.max(1, aside.aside.at + SetAside.WAIT_SECONDS + 2 - ns.now()), finishDungeonSession)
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
