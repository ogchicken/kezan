-- In-game layer: the session commands of /kz. Each calls the tracker and
-- prints the result, or the reason the tracker refused it. The frame's
-- buttons run the same commands through ns.sessionCommands, and the
-- Session section's through those and ns.confirmDiscardSession.

local _, ns = ...

-- ns.sessionCommands[name](), name as in the tracker's frame figures
-- (`commands`): runs the command, prints what happened and returns true,
-- or prints the tracker's reason and returns nil.
ns.sessionCommands = {}

local function sessionCommand(name, help, run)
  ns.sessionCommands[name] = run
  ns.addCommand(name, help, run)
end

-- A session started in a raid is a raid night (UI/Raid.lua), and so is one
-- started with /kz start raid.
sessionCommand("start", "start a session (/kz start raid: a raid night)", function(rest)
  local kind = (rest or ""):lower()
  if kind ~= "" and kind ~= "raid" then
    ns.print("/kz start starts a session; /kz start raid starts a raid night.")
    return nil
  end
  local instance = ns.raidInstance()
  local isRaidNight = instance ~= nil or kind == "raid"
  local ok, reason = ns.tracker:start(ns.currentZone(), isRaidNight and "raid" or nil, instance)
  ns.print(ok and (isRaidNight and "Raid night started." or "Session started.") .. ns.asideStaysText() or reason)
  return ok
end)

sessionCommand("pause", "pause it; loot doesn't count while it is paused", function()
  local ok, reason = ns.tracker:pause()
  ns.print(ok and "Session paused." or reason)
  return ok
end)

sessionCommand("resume", "go on with it", function()
  local ok, reason = ns.tracker:resume()
  ns.print(ok and "Session resumed." or reason)
  return ok
end)

-- One figure of a stopped session's chat summary: an indented line with
-- its label in the game's label yellow, so each figure reads at a glance.
local STOP_FIGURE = "  |cffffd100%s:|r %s"

-- Prints what a stopped session earned, how that stands against your usual
-- there (UI/SessionFigures.lua) and each record it beat
-- (UI/Sections/Records.lua), and offers the session set aside, if any
-- (UI/SetAside.lua). isLate: it was held a moment, so that another session
-- may have started or stopped since, and this one says which it is.
-- isLeaving: the game unloads, so what is said once only waits for a stop
-- the player can read it at.
local function saySummary(stopped, isLate, isLeaving)
  local name = isLate and "Your " .. ns.SetAside.name(stopped) or "Session"
  ns.print(("%s stopped after %s of active time."):format(name, ns.activeTimeText(stopped.activeTime)))
  local figures = {
    { "Raw gold", ns.signedMoneyText(stopped.rawGold) },
    { "Looted item value", ns.signedMoneyText(stopped.lootedItemValue) },
    { "Total", ns.signedMoneyText(stopped.total) },
    { "GPH", ns.signedMoneyText(stopped.gph) },
    { "Net GPH", ns.signedMoneyText(stopped.netGph) },
  }
  -- Reals (UI/Reals.lua) are in the total, so they show before it.
  if ns.Currency.hasReals(stopped) then
    table.insert(figures, 3, { "Reals", ns.realsText(stopped) })
  end
  local otherGold = ns.otherGoldText(stopped)
  if otherGold then
    table.insert(figures, { "Other gold", otherGold })
  end
  for _, figure in ipairs(figures) do
    print(STOP_FIGURE:format(figure[1], figure[2]))
  end
  -- How it stands against the earlier sessions there (UI/SessionFigures.lua).
  local usual = ns.usualHereText(stopped)
  if usual then
    print("  " .. usual)
  end
  ns.sayPriceChecks(stopped)
  ns.printRecordsBeaten(stopped.key)
  if not isLeaving then
    ns.sayAhCutOnce(stopped)
  end
  ns.offerSetAside()
end

-- Stops the session, says what it earned (saySummary), a moment later when
-- the category of some of its money isn't known yet, and opens the main
-- window on its detail (UI/Sections/History.lua). Returns true, or prints
-- the tracker's reason and returns nil. A session with nothing in it isn't
-- kept, and it says that instead. /kz stop runs it, and so does a
-- confirmed Stop, with the id of the session it asked about
-- (tracker:currentId): it stops no other.
function ns.stopSessionAndShowDetail(id)
  local stopped, reason = ns.tracker:stop(id)
  if not stopped then
    ns.print(reason)
    return nil
  end
  ns.whenMoneySettled(stopped.id, function(isLate, isLeaving)
    -- Read again for what was settled; as it stopped, if deleted since.
    local detail = isLate and ns.tracker:sessionDetail(stopped.key) or stopped
    if detail.notKept then
      ns.print(ns.notKeptText(isLate and ("Your %s is"):format(ns.SetAside.name(detail)) or "Session"))
      ns.offerSetAside()
      return
    end
    saySummary(detail, isLate, isLeaving)
    -- Late money put it in the history after all.
    if stopped.notKept and not isLeaving then
      ns.openSessionDetail(detail)
    end
  end)
  if not stopped.notKept then
    ns.openSessionDetail(stopped)
  end
  return true
end

sessionCommand("stop", "stop it and show what it earned", function()
  return ns.stopSessionAndShowDetail()
end)

-- Asks whether to discard the current session, in a dialog, and discards
-- it if the player confirms: /kz discard and the Session section's
-- Discard. With no session it says so instead.
function ns.confirmDiscardSession()
  if not ns.tracker:currentSession() then
    -- With none to discard, this gives the reason alone.
    local _, reason = ns.tracker:discard()
    ns.print(reason)
    return
  end
  local id = ns.tracker:currentId()
  ns.ask({
    id = "discardSession", accept = "Discard",
    title = "Discard the current session?",
    text = "Its loot and costs won't be kept in the history.",
    run = function()
      local ok, reason = ns.tracker:discard(id)
      ns.print(ok and "Session discarded. It isn't in the history." or reason)
      if ok then
        ns.offerSetAside()
      end
    end,
  })
end

ns.addCommand("discard", "end the session without keeping it in the history, after asking", function()
  ns.confirmDiscardSession()
end)

-- /kz note alone only shows the note, so that a look at it loses nothing.
ns.addCommand("note", "show its note; /kz note Herbs with Ann sets one, /kz note clear clears it", function(rest)
  local current = ns.tracker:currentSession()
  if rest == "" and current then
    ns.print(current.note and ("The session's note: %s"):format(current.note)
      or "The session has no note. /kz note and a text gives it one.")
    return
  end
  local ok, note = ns.tracker:setNote(rest:lower() ~= "clear" and rest or nil)
  if not ok then
    ns.print(note)
  elseif note then
    ns.print(("Note set: %s"):format(note))
  else
    ns.print("Note cleared.")
  end
end)

ns.addCommand("last", "show your last session again", function()
  local detail, reason = ns.tracker:latestDetail()
  if detail then
    ns.openSessionDetail(detail)
  else
    ns.print(reason)
  end
end)
