-- Session core (ADR 0003, ADR 0008): which character is which. Everything
-- Kezan keeps of a character is saved under its key. A key was made of the
-- first name and the realm, "Name-Realm", and Forever's realm is empty,
-- so two characters of one first name shared "Name-". A key is therefore
-- only an id: this file says which one a character has, and how the
-- player reads it. Plain Lua 5.1 that reads no WoW global; Kezan.lua tells
-- it who is logged in.
--
-- Its state is KezanDB.characterKeys, an optional table made on first
-- use, so it needs no schema change:
-- {
--   names = { [fullName] = key },   "Name Surname", with "-Realm" after it
--                                    where the realm isn't empty
--   guids = { [guid] = key },       the game's own id of a character, which
--                                    tells it when the surname is missing
--                                    and when its name has changed
--   classes = { [key] = class },    its class token, which never changes;
--                                    optional
--   former = { [key] = true },      a key that is nobody's any more: its
--                                    full name went to another character,
--                                    and its GUID was never seen; optional
-- }
-- Nothing saved is ever moved to another key.
--
-- A character is told by what the game can say at the time: its GUID, its
-- full name and its class, any of them missing at times. What is known
-- decides (Characters.resolve), and what can only be guessed is never
-- kept, so that a wrong guess lasts one load.

local _, ns = ...

local Characters = {}

-- Text, or nil for anything else and for "".
local function text(value)
  return type(value) == "string" and value ~= "" and value or nil
end

-- The first name and the surname. The client gives them apart, or both in
-- the first with a space between.
local function splitName(name, surname)
  name, surname = text(name), text(surname)
  if not name then
    return nil, nil
  end
  local first, rest = name:match("^(%S+)%s+(.+)$")
  if first then
    return first, rest
  end
  return name, surname
end

local function savedKeys(savedState)
  local saved = savedState.characterKeys or {}
  return saved.names or {}, saved.guids or {}
end

-- What is known of each key that is a character's, and of those that are
-- nobody's any more: { [key] = { fullName, guid, former } }.
local function claims(savedState)
  local names, guids = savedKeys(savedState)
  local claimed = {}
  local function claim(key)
    claimed[key] = claimed[key] or {}
    return claimed[key]
  end
  for fullName, key in pairs(names) do
    claim(key).fullName = fullName
  end
  for guid, key in pairs(guids) do
    claim(key).guid = guid
  end
  for key in pairs(savedState.characterKeys and savedState.characterKeys.former or {}) do
    claim(key).former = true
  end
  return claimed
end

local function recordOf(savedState, key)
  local characters = savedState.ledger and savedState.ledger.characters
  return characters and characters[key]
end

-- The class of a key's character, or nil: what was kept of it, and for a
-- key that is no character's yet the class the ledger last saw there. A
-- claimed key's ledger isn't asked, since a guess may have written to it.
local function classOf(savedState, key, claimed)
  local classes = savedState.characterKeys and savedState.characterKeys.classes
  if classes and classes[key] then
    return classes[key]
  end
  local record = not claimed[key] and recordOf(savedState, key)
  return record and record.class or nil
end

-- Whether nothing known says that the character `who` isn't the key's.
local function fitsClass(savedState, key, who, claimed)
  local class = classOf(savedState, key, claimed)
  return not class or not who.class or class == who.class
end

-- characterKeys[field], made on first use.
local function savedMap(savedState, field)
  local saved = savedState.characterKeys or {}
  savedState.characterKeys = saved
  saved[field] = saved[field] or {}
  return saved[field]
end

-- Keeps that `key` is the character's, by what is known of it. A key has
-- one full name, and a full name one key: a renamed character's old name
-- is dropped, and a key whose name went to another character is, without a
-- GUID, nobody's any more.
local function keep(savedState, key, who, claimed)
  if not who.fullName and not who.guid then
    return
  end
  local names, guids = savedMap(savedState, "names"), savedMap(savedState, "guids")
  if who.fullName then
    local before = names[who.fullName]
    if before and before ~= key and not claimed[before].guid then
      savedMap(savedState, "former")[before] = true
    end
    for fullName, itsKey in pairs(names) do
      if itsKey == key then
        names[fullName] = nil
      end
    end
    names[who.fullName] = key
  end
  if who.guid then
    guids[who.guid] = key
  end
  if who.class then
    savedMap(savedState, "classes")[key] = who.class
  end
end

-- "Name (Mage)": what a character is called until its surname is known,
-- when another of its first name has the plain name. `class`: its token.
function Characters.nameWithClass(firstName, class)
  return ("%s (%s%s)"):format(firstName, class:sub(1, 1):upper(), class:sub(2):lower())
end

-- The known character that `who` could be, though nothing says so: one of
-- its first name and realm that differs from it in nothing known. Of
-- several, the first by key: nothing tells them apart. Nil for none, and
-- for a character whose GUID and full name are both told: those of a known
-- one would have been found.
local function couldBe(savedState, who, claimed)
  if who.guid and who.fullName then
    return nil
  end
  local fitting
  local realm = "-" .. who.realm -- how its key ends, as every key does
  for key, known in pairs(claimed) do
    local firstName = known.fullName and known.fullName:match("^(%S+)") or key:match("^([^%s-]+)")
    if not known.former and firstName == who.firstName and key:sub(-#realm) == realm
      and not (who.guid and known.guid) and not (who.fullName and known.fullName)
      and fitsClass(savedState, key, who, claimed) and (not fitting or key < fitting) then
      fitting = key
    end
  end
  return fitting
end

-- The key of a character no known one is told to be, and whether to keep
-- it as the character's.
local function keyOfUnknown(savedState, who, claimed)
  local function keyFor(name)
    return name .. "-" .. who.realm
  end
  local function isFree(key)
    return not claimed[key] and fitsClass(savedState, key, who, claimed)
  end
  local guess = couldBe(savedState, who, claimed)
  if guess then
    return guess, false
  end
  local withClass = who.class and Characters.nameWithClass(who.firstName, who.class)
  if who.fullName then
    -- What was saved under its own name, or while its surname was missing.
    for _, name in ipairs({ who.ownName, withClass or who.ownName }) do
      if isFree(keyFor(name)) and recordOf(savedState, keyFor(name)) then
        return keyFor(name), true
      end
    end
  end
  -- The plain "Name-Realm" goes, with all its history, to the first
  -- character seen of its first name, unless the class says that the
  -- history is another's. A class not told leaves it open.
  local plain = keyFor(who.firstName)
  if isFree(plain) then
    return plain, who.class ~= nil or classOf(savedState, plain, claimed) == nil
  end
  local name, number = who.ownName or withClass or who.firstName, 1
  local key = keyFor(name)
  while not isFree(key) do
    number = number + 1
    key = keyFor(name .. " " .. number)
  end
  return key, true
end

-- Adds to `seen` what the game tells of the character logged in now, and
-- returns it. A name or GUID told once in a load counts for the rest of
-- it, though the game may not tell it again. `who`: as Characters.resolve
-- takes it.
function Characters.learn(seen, who)
  local firstName, surname = splitName(who.name, who.surname)
  seen.name, seen.surname = firstName or seen.name, surname or seen.surname
  for _, field in ipairs({ "realm", "class", "guid" }) do
    seen[field] = text(who[field]) or seen[field]
  end
  return seen
end

-- The key of the character logged in. who = { name, surname, realm, class,
-- guid }: its first name; its surname, nil when the game gives none; the
-- realm's name, "" on Forever; its class token and its GUID, nil when
-- they can't be read.
--
-- Its GUID decides first, whatever its name is now; then its full name,
-- unless that key's GUID or class is another: the name was free and went
-- to a new character. An unknown one gets a key of its own
-- (keyOfUnknown). A known character keeps its key for good. `mayWait`
-- true keeps nothing, as when the client can still tell more later in the
-- load and this is called again.
function Characters.resolve(savedState, who, mayWait)
  local firstName, surname = splitName(who.name, who.surname)
  local names, guids = savedKeys(savedState)
  local claimed = claims(savedState)
  local seen = { firstName = firstName, realm = text(who.realm) or "", class = text(who.class), guid = text(who.guid) }
  if surname then
    seen.ownName = firstName .. " " .. surname
    seen.fullName = seen.ownName .. (seen.realm ~= "" and "-" .. seen.realm or "")
  end
  local key, isSure = seen.guid and guids[seen.guid], true
  if not key and seen.fullName then
    local named = names[seen.fullName]
    if named and not (seen.guid and claimed[named].guid) and fitsClass(savedState, named, seen, claimed) then
      key = named
    end
  end
  if not key then
    if not firstName then
      return "Unknown-" .. seen.realm
    end
    key, isSure = keyOfUnknown(savedState, seen, claimed)
  end
  if not mayWait then
    if isSure then
      keep(savedState, key, seen, claimed)
    elseif not claimed[key] then
      -- The class of the history's owner, before a guess writes its own.
      savedMap(savedState, "classes")[key] = classOf(savedState, key, claimed)
    end
  end
  return key
end

-- A character as the player reads it, from its key: its first name, and
-- its full name where another character shares the first. A realm shows
-- after it, "Name-Realm"; Forever's is empty and shows nothing. A
-- character whose full name isn't known reads as its key.
function Characters.displayName(savedState, key)
  local fullName
  local names = savedKeys(savedState)
  for name, itsKey in pairs(names) do
    if itsKey == key then
      fullName = name
    end
  end
  if fullName then
    local firstName = fullName:match("^(%S+)")
    local isShared = key:match("^([^-]*)") ~= firstName
    for name, itsKey in pairs(names) do
      isShared = isShared or (itsKey ~= key and name:match("^(%S+)") == firstName)
    end
    if isShared then
      return fullName
    end
  end
  return (key:gsub("%-$", ""))
end

-- The full names known, as { [fullName] = key }. Read only.
function Characters.fullNames(savedState)
  return (savedKeys(savedState))
end

-- The key of the player's own character of this full name, as typed on a
-- mail: any case, with spaces around it or not. Nil when none has it; a
-- first name alone tells no character from another, so it has none.
function Characters.byFullName(savedState, name)
  if type(name) ~= "string" then
    return nil
  end
  local names = savedKeys(savedState)
  local wanted = name:match("^%s*(.-)%s*$")
  if names[wanted] then
    return names[wanted]
  end
  wanted = ns.Letters.lower(wanted)
  for fullName, key in pairs(names) do
    if ns.Letters.lower(fullName) == wanted then
      return key
    end
  end
  return nil
end

ns.Characters = Characters
