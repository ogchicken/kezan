-- In-game layer: where dungeon runs begin and end (#82, ADR 0010). It
-- tells the tracker what the game says, and shows nothing itself:
-- - where the player is, at each loading screen (PLAYER_ENTERING_WORLD)
--   and again a moment later, as the first reading can still be of the
--   place before (tracker:placeSeen). Game/Lifecycle.lua handles the event
--   first, so a session found after a login is already paused;
-- - the game's line that a dungeon was reset (CHAT_MSG_SYSTEM), and its
--   refusal of an entry when too many were entered this hour, looked for
--   among the system lines and the red errors (UI_ERROR_MESSAGE), as
--   Blizzard doesn't say which it is (tracker:systemLine).
-- Blizzard's generated API documentation for the Forever build
-- (1.60.1.71542) says a system line can be secret while chat is locked
-- down, so every value is checked first; one that is secret is unknown.

local _, ns = ...

local isSecret = ns.isSecret

local READ_AGAIN_SECONDS = 1

-- A value from the game, or nil when it arrived secret or is no `kind`.
local function readable(value, kind)
  if isSecret(value) or type(value) ~= kind then
    return nil
  end
  return value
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
  ns.tracker:placeSeen(instanceType, readable(instanceID, "number"), name ~= "" and name or nil,
    readable(difficultyID, "number"))
end

ns.on("PLAYER_ENTERING_WORLD", function()
  readPlace()
  C_Timer.After(READ_AGAIN_SECONDS, readPlace)
end)

local function readLine(text)
  text = readable(text, "string")
  if text and ns.tracker then
    ns.tracker:systemLine(text)
  end
end

ns.on("CHAT_MSG_SYSTEM", readLine)

ns.on("UI_ERROR_MESSAGE", function(_, message)
  readLine(message)
end)
