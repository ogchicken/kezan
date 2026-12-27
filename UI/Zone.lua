-- In-game layer: /kz zone corrects the start zone of a session (GLOSSARY.md),
-- as when it began in the city on the way to the farm (Tracker:setZone). It
-- is about the session on screen in the main window, else the current one,
-- else the one stopped last, and says which.

local _, ns = ...

-- The session the command is about, a stopped session's detail or the
-- current session, and what it is called; or nil and a reason.
local function target()
  local shown, current = ns.shownStoredSession(), ns.tracker:currentSession()
  if current and not shown then
    return current, "Your current session"
  end
  local detail, reason = shown, nil
  if not detail then
    detail, reason = ns.tracker:latestDetail()
  end
  if not detail then
    return nil, reason
  end
  return detail, ("Your session of %s"):format(ns.timestampText(detail.startedAt))
end

ns.addCommand("zone", "show the session's zone; /kz zone Winterspring corrects it", function(rest)
  local session, name = target()
  if not session then
    ns.print(name)
    return
  end
  if rest == "" then
    ns.print(("%s counts for %s. /kz zone and a name corrects it."):format(name, session.startZone or "no zone"))
    return
  end
  local ok, kept, isKnown = ns.tracker:setZone(rest, session.key, ns.currentZone())
  if not ok then
    ns.print(kept)
  elseif isKnown then
    ns.print(("%s counts for %s now."):format(name, kept))
  else
    ns.print(("%s counts for %s now, which no other session has: check the spelling."):format(name, kept))
  end
end)
