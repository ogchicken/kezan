-- Session core (ADR 0003): a session note, the short text the player gives
-- a session to say what it was, such as "Felwood, herbs and mining". The
-- tracker keeps it on the current session and on a stopped one; the
-- history list shows it and its filter searches it.

local _, ns = ...

local SessionNote = {}

-- The longest note kept, in characters.
SessionNote.MAX_CHARACTERS = 60

-- One UTF-8 character: a lead byte and its continuation bytes, so that a
-- note is cut between characters, never inside one.
local CHARACTER = "[%z\1-\127\194-\244][\128-\191]*"

-- `text` cut to its first `count` characters. Gold goal names are cut
-- the same way (Core/Goals.lua).
function SessionNote.firstCharacters(text, count)
  local kept = {}
  for character in text:gmatch(CHARACTER) do
    if #kept == count then
      break
    end
    table.insert(kept, character)
  end
  return table.concat(kept)
end

local function trimmed(text)
  return (text:match("^%s*(.-)%s*$"))
end

-- A note as the tracker keeps it, from what the player typed, or nil for
-- no note: a link reads as its name ("[Black Lotus]"), colour codes,
-- textures and any other UI escape sequence are dropped, so that the note
-- shows as typed wherever it goes, runs of white space become one space,
-- and the note is trimmed and cut to MAX_CHARACTERS. Nil, a non-string,
-- or text that leaves nothing is no note.
function SessionNote.normalize(text)
  if type(text) ~= "string" then
    return nil
  end
  text = text:gsub("||", "")
  text = text:gsub("|H.-|h(.-)|h", "%1")
  text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("|", "")
  text = trimmed(text:gsub("%s+", " "))
  text = trimmed(SessionNote.firstCharacters(text, SessionNote.MAX_CHARACTERS))
  if text == "" then
    return nil
  end
  return text
end

local function contains(text, query)
  return text ~= nil and text:lower():find(query, 1, true) ~= nil
end

-- Whether a history row (see Core/StoredSession.lua) matches the history
-- list's filter: its note, start zone or character contains `query`,
-- ignoring case and the white space around it. An empty or nil query
-- matches every row.
function SessionNote.matches(row, query)
  query = trimmed(query or ""):lower()
  if query == "" then
    return true
  end
  return contains(row.note, query) or contains(row.startZone, query) or contains(row.character, query)
end

ns.SessionNote = SessionNote
