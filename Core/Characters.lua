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
-- }
-- Nothing saved is ever moved to another key.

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

-- Keeps that `key` is the character's, by its full name and its GUID,
-- those that are known. A key has one full name: a renamed character's
-- old one is dropped.
local function keep(savedState, key, fullName, guid)
  if not fullName and not guid then
    return
  end
  local saved = savedState.characterKeys or {}
  savedState.characterKeys = saved
  saved.names, saved.guids = saved.names or {}, saved.guids or {}
  if fullName then
    for other, otherKey in pairs(saved.names) do
      if otherKey == key and other ~= fullName then
        saved.names[other] = nil
      end
    end
    saved.names[fullName] = key
  end
  if guid then
    saved.guids[guid] = key
  end
end

-- The class the ledger last saw under a key, or nil.
local function classOf(savedState, key)
  local known = savedState.ledger and savedState.ledger.characters and savedState.ledger.characters[key]
  return known and known.class
end

local function hasRecord(savedState, key)
  local characters = savedState.ledger and savedState.ledger.characters
  return characters ~= nil and characters[key] ~= nil
end

-- `key`, or the first of "key 2", "key 3"... no character has.
local function unused(taken, name, realm)
  local key, number = name .. "-" .. realm, 1
  while taken[key] do
    number = number + 1
    key = ("%s %d-%s"):format(name, number, realm)
  end
  return key
end

-- The key of a character whose surname the game didn't give and whose
-- GUID isn't known, and whether to keep it as the character's.
local function keyWithoutSurname(savedState, who, firstName, taken)
  local names, guids = savedKeys(savedState)
  local plain = firstName .. "-" .. who.realm
  -- A client that never gave a surname has none to give: names are unique
  -- there, and the first name is the key, as it always was.
  if next(names) == nil then
    return plain, false
  end
  local class, plainClass = text(who.class), classOf(savedState, plain)
  if not taken[plain] and (not plainClass or not class or plainClass == class) then
    return plain, not plainClass or class ~= nil
  end
  -- The surname is missing for the moment. The character may be one known
  -- by its full name alone, told by its class.
  local hasGuid = {}
  for _, key in pairs(guids) do
    hasGuid[key] = true
  end
  local fitting
  for fullName, key in pairs(names) do
    local keyClass = classOf(savedState, key)
    if fullName:match("^(%S+)") == firstName and not (who.guid and hasGuid[key])
      and (not class or not keyClass or keyClass == class) then
      -- Of several, the first by key: nothing tells them apart.
      if not fitting or key < fitting then
        fitting = key
      end
    end
  end
  if fitting then
    return fitting, false
  elseif not class and not who.guid then
    return plain, false
  end
  -- A character Kezan doesn't know: its first name's key is another's.
  local name = class and Characters.nameWithClass(firstName, class) or firstName
  return unused(taken, name, who.realm), true
end

-- "Name (Mage)": what a character is called until its surname is known,
-- when another of its first name has the plain name. `class`: its token.
function Characters.nameWithClass(firstName, class)
  return ("%s (%s%s)"):format(firstName, class:sub(1, 1):upper(), class:sub(2):lower())
end

-- The key of a character seen for the first time with its full name, and
-- whether to keep it. The first full name seen for a plain "Name-Realm"
-- takes it over with all its history, unless its class says that the
-- history is another character's; any other gets a key of its own holding
-- the surname.
local function keyOfNewName(savedState, who, firstName, surname, taken)
  local ownName = firstName .. " " .. surname
  local own, plain = ownName .. "-" .. who.realm, firstName .. "-" .. who.realm
  if not taken[own] and hasRecord(savedState, own) then
    return own, true
  end
  local class = text(who.class)
  if class then
    -- What was saved while its surname was missing (keyWithoutSurname).
    local byClass = Characters.nameWithClass(firstName, class) .. "-" .. who.realm
    if not taken[byClass] and hasRecord(savedState, byClass) then
      return byClass, true
    end
  end
  if not taken[plain] then
    local plainClass = classOf(savedState, plain)
    if not plainClass or plainClass == class then
      return plain, true
    elseif not class then
      -- Can't tell yet whose history it is: asked again at the next load.
      return plain, false
    end
  end
  return unused(taken, ownName, who.realm), true
end

-- The key of the character logged in. who = { name, surname, realm, class,
-- guid }: its first name; its surname, nil when the game gives none; the
-- realm's name, "" on Forever; its class token and its GUID, nil when
-- they can't be read. A character known by its full name, else by its
-- GUID, keeps its key for good. `mayWait` true keeps nothing of a
-- character whose surname is missing, as when the client can still give
-- it later in the load and this is called again.
function Characters.resolve(savedState, who, mayWait)
  local firstName, surname = splitName(who.name, who.surname)
  local realm, guid = text(who.realm) or "", text(who.guid)
  local names, guids = savedKeys(savedState)
  local fullName
  if surname then
    fullName = firstName .. " " .. surname .. (realm ~= "" and "-" .. realm or "")
  end
  local key = fullName and names[fullName] or guid and guids[guid]
  if key then
    keep(savedState, key, fullName, guid)
    return key
  end
  if not firstName then
    return "Unknown-" .. realm
  end
  local taken = {}
  for _, claimed in ipairs({ names, guids }) do
    for _, other in pairs(claimed) do
      taken[other] = true
    end
  end
  local seen = { realm = realm, class = who.class, guid = guid }
  local isSure
  if fullName then
    key, isSure = keyOfNewName(savedState, seen, firstName, surname, taken)
  else
    key, isSure = keyWithoutSurname(savedState, seen, firstName, taken)
    isSure = isSure and not mayWait
  end
  if isSure then
    keep(savedState, key, fullName, guid)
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
  wanted = wanted:lower()
  for fullName, key in pairs(names) do
    if fullName:lower() == wanted then
      return key
    end
  end
  return nil
end

ns.Characters = Characters
