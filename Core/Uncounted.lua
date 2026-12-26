-- Session core (ADR 0003): loot that counts nowhere, because the session is
-- paused or none runs. Internal to the session core, but for its two texts,
-- which UI/Uncounted.lua says.
--
-- Pausing and forgetting it costs an evening's figures without a word, so
-- Kezan says so at the third corpse or node looted, by when the player is
-- farming and not picking up one last thing:
-- - with a session paused, once a pause. A login says it anew, as the player
--   may have forgotten by then, and so does the next pause;
-- - with no session, once a login, for the player who farms without one on
--   purpose.
-- It is not said of a pause that the lines on entering a dungeon or a raid
-- have already spoken of (Tracker:placeSeen, instanceEntered), nor while the
-- player has it turned off (KezanDB.uncountedReminder = false; no value
-- means on).
--
-- Kept, all optional, so that a /reload repeats nothing:
--   KezanDB.uncountedSaid = true: said with no session, since the login
-- and on a current session:
--   pausedAt = <s, when it was paused; at a login, when the game was left>,
--     missing on one paused by a version before this
--   uncountedSaid = true: said of this pause.
-- The corpses themselves are counted afresh after a /reload.

local _, ns = ...

local Uncounted = {}

-- How many corpses and nodes are looted before it is said.
Uncounted.LOOTED = 3

local SECONDS_PER_MINUTE = 60

-- Whether it is still to be said, of `session`, the current one, or of none.
local function isToSay(saved, session)
  if saved.uncountedReminder == false then
    return false
  end
  return not (session or saved).uncountedSaid
end

-- A loot window opened while no session runs, or one read again: sources as
-- Tracker:lootSources's, nil when the game hid them, which then counts as
-- one corpse. `looted`: what was counted so far, { count, guids }, kept by the
-- tracker until the session is paused, resumed or another. Returns "paused"
-- or "none" when it is to be said now, once, else nil.
function Uncounted.windowRead(saved, session, looted, how, sources)
  if not isToSay(saved, session) or how == ns.Kills.PICK_POCKET then
    return nil
  end
  if not sources then
    looted.count = looted.count + 1
  end
  for _, source in ipairs(sources or {}) do
    if source.guid and not looted.guids[source.guid] and ns.Kills.source(source.guid) then
      looted.guids[source.guid] = true
      looted.count = looted.count + 1
    end
  end
  if looted.count < Uncounted.LOOTED then
    return nil
  end
  (session or saved).uncountedSaid = true
  return session and "paused" or "none"
end

function Uncounted.none()
  return { count = 0, guids = {} }
end

function Uncounted.paused(session, at)
  session.pausedAt, session.uncountedSaid = at, nil
end

function Uncounted.resumed(session)
  session.pausedAt, session.uncountedSaid = nil, nil
end

-- What to say of the paused session at `now`: which it is, since when, and
-- both ways on.
function Uncounted.pausedText(session, now)
  local name, since = ns.SetAside.name(session), "is paused"
  local seconds = session.pausedAt and now - session.pausedAt or 0
  if seconds >= SECONDS_PER_MINUTE then
    since = ("has been paused for %s"):format(ns.SessionText.duration(seconds))
  end
  return ("Your %s %s, so this loot doesn't count. %s"):format(name, since, ns.SetAside.waysOn())
end

-- What to say with no session, `aside` being the one set aside, or nil.
function Uncounted.noneText(aside)
  local back = aside and ("; /kz back returns to your %s"):format(ns.SetAside.name(aside)) or ""
  return ("No session is running, so this loot doesn't count. /kz start begins one%s. \"Remind me when loot isn't"
    .. " counted\" in the settings turns this line off."):format(back)
end

ns.Uncounted = Uncounted
