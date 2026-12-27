-- Session core (ADR 0003): a session set aside (#82, ADR 0011). A
-- character has one current session. It can set that one aside, so that
-- another can start, and bring it back later in the state it was in. One
-- slot, no more. Only the tracker and Core/Raid.lua call it.
--
-- A session set aside is a paused one kept in another place: it counts
-- nothing, and is in the history only once it is back and stops. What
-- arrives meanwhile belongs to the session that runs, or to none.
--
-- Kept in KezanDB, an optional table made when first needed, which a
-- version before it doesn't see:
--   setAside = { ["Name-Realm"] = <session> }
-- and on the session, only while it is there:
--   aside = { from = "running" | "paused", the state it goes back to,
--     at = <s, when it was set aside>,
--     by = "raid" | "dungeon" | nil when the player did it }.
--
-- Two things set a session aside by themselves, each only while its
-- setting is on: entering a raid with raid auto-start (Core/Raid.lua), and
-- entering a five-player dungeon with the dungeon setting, below.
--
-- Dungeons (KezanDB.dungeonAside, off until turned on). Entering one with
-- a current session sets that session aside and starts one for the
-- dungeon, which has dungeonID = <the instance ID> until the player sets
-- it aside, brings it back or resumes it outside by hand, or it goes on
-- outside as there is none to swap it with. Leaving swaps the two: the first goes
-- on, and the dungeon's waits in the slot for WAIT_SECONDS. Going back in
-- swaps them again, so runs of one dungeon stay in one session. After
-- that, or when the slot is needed, the dungeon's stops and is in the
-- history. With no current session, entering starts none.

local _, ns = ...

local SetAside = {}

SetAside.RAID = "raid"
SetAside.DUNGEON = "dungeon"

-- How long a dungeon's session waits for the player to go back in: as long
-- as a run continues (Core/Runs.lua).
SetAside.WAIT_SECONDS = 60 * 60

-- What a session is called in a sentence: "Felwood session", "Molten Core
-- raid night", or "session" when its start zone isn't known. session: a
-- current one, a stored one or Tracker:asideFigures.
function SetAside.name(session)
  local isRaidNight = ns.Raid.isRaidNight(session)
  local noun = isRaidNight and "raid night" or "session"
  local place = isRaidNight and session.instance or session.startZone
  return place and ("%s %s"):format(place, noun) or noun
end

-- What the session set aside is called beside the current one: "other
-- Felwood session" when both have the one name.
function SetAside.otherName(aside, current)
  local name = SetAside.name(aside)
  return SetAside.name(current) == name and "other " .. name or name
end

-- The two ways on from a paused session, as every line that finds one says
-- them.
function SetAside.waysOn()
  return "/kz resume goes on with it; /kz stop, then /kz start, begins a new one."
end

-- Why no session starts while `current` is there. hasRoom: whether it could
-- be set aside.
function SetAside.startRefusal(current, hasRoom)
  local name = SetAside.name(current)
  if current.state == "paused" then
    return ("Your %s is already paused. %s"):format(name, SetAside.waysOn())
  end
  return ("Your %s is already running. /kz stop ends it%s, so that another can start."):format(name,
    hasRoom and ", and /kz aside sets it aside" or "")
end

-- Whether the session set aside is a dungeon's that waits for the player to
-- go back in. Kezan started it, so Kezan may stop it; one the player set
-- aside, or a raid did, is never stopped for its place.
function SetAside.isWaiting(session)
  return session.dungeonID ~= nil and session.aside ~= nil and session.aside.by == SetAside.DUNGEON
end

-- Whether it has waited longer than it may at `now`.
function SetAside.isOver(session, now)
  return SetAside.isWaiting(session) and now - session.aside.at > SetAside.WAIT_SECONDS
end

-- Whether going into `dungeon` at `now` goes on with the session set aside.
local function goesOnWith(session, dungeon, now)
  return SetAside.isWaiting(session) and session.dungeonID == dungeon.instanceID
    and not SetAside.isOver(session, now)
end

-- The player entered `dungeon`, { instanceID, name }, from outside it, at
-- `now`. Called before the current session's runs hear of it, so that a
-- session set aside keeps no run of a dungeon it wasn't in. Returns what
-- it did:
-- - "aside": the current session is set aside and one started;
-- - "continued": the dungeon's own session, set aside, is current again;
-- - "taken": nothing, as the player has a session set aside already;
-- - nil: nothing, as there is no session, or it is one of this dungeon.
-- Then the detail of a dungeon's session it stopped to make room, or nil.
-- Where a paused session stays the current one, nothing counts, and
-- Tracker:placeSeen says "uncounted" instead of the last two.
function SetAside.dungeonEntered(tracker, dungeon, now)
  if not tracker:dungeonAside() then
    return nil
  end
  local current, waiting = tracker:currentSession(), tracker:sessionAside()
  if waiting and goesOnWith(waiting, dungeon, now) then
    tracker:runPlaceSeen()
    tracker:swapAside(SetAside.DUNGEON)
    return "continued"
  elseif not current or current.dungeonID == dungeon.instanceID
    or ns.Runs.wasIn(current, dungeon.instanceID, now) then
    return nil
  end
  local isWaiting = waiting ~= nil and SetAside.isWaiting(waiting)
  if waiting and not isWaiting and not current.dungeonID then
    return "taken"
  end
  -- A run of the dungeon the player comes from, if any, is left first.
  tracker:runPlaceSeen()
  local stopped
  if waiting and not isWaiting then
    -- Straight from one dungeon into another: the first one's is over, and
    -- the player's own stays set aside.
    stopped = tracker:stop()
  else
    stopped = isWaiting and tracker:stopAside() or nil
    -- A dungeon's the player comes straight from, with none to swap it with,
    -- comes back on leaving like any other.
    current.dungeonID = nil
    tracker:putAside(SetAside.DUNGEON)
  end
  tracker:start(dungeon.name)
  tracker:currentSession().dungeonID = dungeon.instanceID
  return "aside", stopped
end

-- Whether the session set aside comes back by itself when the player leaves
-- the dungeon they are in (SetAside.dungeonLeft).
function SetAside.returnsOnLeaving(tracker)
  local current, waiting = tracker:currentSession(), tracker:sessionAside()
  if not tracker:dungeonAside() or not waiting or SetAside.isWaiting(waiting) then
    return false
  elseif current then
    return current.dungeonID ~= nil
  end
  return waiting.aside.by == SetAside.DUNGEON
end

-- The player has left a dungeon and is alive outside. Returns
-- "left" when the dungeon's session was swapped for the one set aside for
-- it, "returned" when the dungeon's had stopped already and only the one
-- set aside comes back, "stays" when the dungeon's runs on outside, as none
-- comes back: the farm it was swapped with has stopped, or the setting is
-- off by now. It is a session like any other from then on, so that is
-- returned once. Else nil, also when that session is paused.
function SetAside.dungeonLeft(tracker)
  if not SetAside.returnsOnLeaving(tracker) then
    local current = tracker:currentSession()
    if current and current.dungeonID then
      current.dungeonID = nil
      return current.state == "running" and "stays" or nil
    end
    return nil
  end
  local isDungeonCurrent = tracker:currentSession() ~= nil
  tracker:swapAside(SetAside.DUNGEON)
  return isDungeonCurrent and "left" or "returned"
end

-- The player is found outside every dungeon after a login or reload, with no
-- leaving to tell (dungeonLeft). A dungeon's session that has none to swap
-- with is one like any other from then on.
function SetAside.foundOutside(tracker)
  local current = tracker:currentSession()
  if current and current.dungeonID and not SetAside.returnsOnLeaving(tracker) then
    current.dungeonID = nil
  end
end

-- The one line at login, or nil when nothing needs the player. paused:
-- the current session, when logging out paused it, or nil; aside: the session set
-- aside, or nil; stopped: a dungeon's session whose hour passed while logged
-- out, now in the history unless it held nothing (`notKept`), or nil.
function SetAside.loginText(paused, aside, stopped)
  local parts = {}
  if paused then
    table.insert(parts, ("Your %s is paused, as you logged out. %s"):format(SetAside.name(paused), SetAside.waysOn()))
  end
  if aside then
    table.insert(parts, ("Your %s is set aside: /kz back %s."):format(SetAside.name(aside),
      paused and "stops the other and returns to it" or "returns to it"))
  end
  if stopped then
    table.insert(parts, ("Your %s is stopped and %s, as you left the dungeon over an hour ago."):format(
      SetAside.name(stopped), stopped.notKept and "not kept, with nothing in it" or "in the history"))
  end
  return parts[1] and table.concat(parts, " ") or nil
end

ns.SetAside = SetAside
