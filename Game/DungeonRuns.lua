-- In-game layer: where dungeon runs begin and end (#82, ADR 0010). It
-- tells the tracker what the game says, and shows nothing itself:
-- - where the player is, at each loading screen (PLAYER_ENTERING_WORLD)
--   and again a moment later, as the first reading can still be of the
--   place before (tracker:placeSeen). Game/Lifecycle.lua handles the event
--   first, so a session found after a login is already paused;
--   With the dungeon setting on, entering one can set the session aside
--   (Core/SetAside.lua), and the second reading outside brings it back:
--   by then the last loot lines have come. Not for a ghost, who may be on
--   the way back in: it is read again when the player comes back to life
--   (PLAYER_UNGHOST). UI/SetAside.lua says what it did;
-- - the game's line that a dungeon was reset (CHAT_MSG_SYSTEM), and its
--   refusal of an entry when too many were entered this hour, looked for
--   among the system lines and the red errors (UI_ERROR_MESSAGE), as
--   Blizzard doesn't say which it is (tracker:systemLine). The tracker
--   reads the coin of an opened item from those lines too, should the
--   game tell it there (Core/OpenedLoot.lua).
-- Blizzard's generated API documentation for the Forever build
-- (1.60.1.71542) says a system line can be secret while chat is locked
-- down, so every value is checked first; one that is secret is unknown.
--
-- For other modules:
--   ns.isGhost() is whether the player is a ghost, true too when the game
--     doesn't say, as what waits for a living player can wait longer.

local _, ns = ...

local isSecret = ns.isSecret

local READ_AGAIN_SECONDS = 1
-- How long after coming back to life the place is read: a ghost that enters
-- a dungeon does so at its loading screen.
local UNGHOST_SECONDS = 2

-- A value from the game, or nil when it arrived secret or is no `kind`.
local function readable(value, kind)
  if isSecret(value) or type(value) ~= kind then
    return nil
  end
  return value
end

function ns.isGhost()
  local isGhost = UnitIsGhost("player")
  return isSecret(isGhost) or isGhost == true
end

local function readPlace()
  if not ns.tracker then
    return
  end
  local _, instanceType = IsInInstance()
  instanceType = readable(instanceType, "string")
  if instanceType ~= ns.Runs.DUNGEON_INSTANCE then
    ns.tracker:placeSeen(instanceType)
    return
  end
  local name, _, difficultyID, _, _, _, _, instanceID = GetInstanceInfo()
  name = readable(name, "string")
  ns.sayDungeonSession(ns.tracker:placeSeen(instanceType, readable(instanceID, "number"),
    name ~= "" and name or nil, readable(difficultyID, "number")))
end

-- Reads the place once it is settled, and says what leaving a dungeon did.
local function readSettledPlace()
  if not ns.tracker then
    return
  end
  readPlace()
  ns.sayDungeonSession(ns.tracker:outsideDungeon(ns.isGhost()))
end

ns.on("PLAYER_ENTERING_WORLD", function()
  readPlace()
  C_Timer.After(READ_AGAIN_SECONDS, readSettledPlace)
end)

local function readLine(text)
  text = readable(text, "string")
  if text and ns.tracker and ns.tracker:systemLine(text) == "coin" then
    ns.changed("farm")
  end
end

ns.on("CHAT_MSG_SYSTEM", readLine)

ns.on("UI_ERROR_MESSAGE", function(_, message)
  readLine(message)
end)

ns.on("PLAYER_UNGHOST", function()
  C_Timer.After(UNGHOST_SECONDS, readSettledPlace)
end)
