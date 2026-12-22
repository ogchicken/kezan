-- Which character is which (Core/Characters.lua, ADR 0008): keys stay as
-- saved, and two characters who share a first name get one each.

local support = require("spec.support.tracker")

local function load()
  return support.loadCore().Characters
end

-- The ledger's note of a character, as saved.
local function known(class)
  return { money = 100, class = class, seenAt = 1 }
end

-- Saved data from before 0.6.0: one character, a warrior, under "Grim-".
local function oldState()
  return { ledger = { totals = {}, characters = { ["Grim-"] = known("WARRIOR") } } }
end

local function who(surname, class, guid, name)
  return { name = name or "Grim", surname = surname, realm = "", class = class, guid = guid }
end

-- Logs a character in as the game does: a first look that may still wait
-- for the surname, then the last one.
local function login(state, early, late)
  local Characters = load()
  Characters.resolve(state, early, true)
  return Characters.resolve(state, late or early, false)
end

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local copied = {}
  for key, inner in pairs(value) do
    copied[key] = copy(inner)
  end
  return copied
end

describe("character keys", function()
  it("gives a new character its first name's key", function()
    local state = {}
    assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
    assert.are.same({
      names = { ["Grim Stone"] = "Grim-" }, guids = { G1 = "Grim-" }, classes = { ["Grim-"] = "WARRIOR" },
    }, state.characterKeys)
  end)

  it("leaves a character's saved data under its key, and moves nothing", function()
    local state = oldState()
    local before = copy(state)
    assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
    state.characterKeys = nil
    assert.are.same(before, state)
  end)

  it("gives a second character of the first name a key of its own holding the surname", function()
    local state = oldState()
    login(state, who("Stone", "WARRIOR", "G1"))
    assert.are.equal("Grim Vale-", login(state, who("Vale", "WARRIOR", "G2")))
    assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
    assert.are.equal("Grim Vale-", login(state, who("Vale", "WARRIOR", "G2")))
  end)

  it("keeps a character of another class off the history, whichever logs in first", function()
    local state = oldState()
    assert.are.equal("Grim Vale-", login(state, who("Vale", "MAGE", "G2")))
    assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
  end)

  it("makes the history nobody's while the class of a character that may not own it can't be read", function()
    local state = oldState()
    assert.are.equal("Grim-", login(state, who("Vale", nil, "G2")))
    assert.is_nil(state.characterKeys.names)
    -- The ledger notes the class once it can be read, under the key guessed.
    state.ledger.characters["Grim-"] = known("MAGE")
    assert.are.equal("Grim Vale-", login(state, who("Vale", "MAGE", "G2")))
    assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
  end)

  it("reads both names from the first value, and an empty surname as none", function()
    local state = {}
    assert.are.equal("Grim-", login(state, who(nil, "MAGE", "G1", "Grim Stone")))
    assert.are.equal("Grim-", state.characterKeys.names["Grim Stone"])
    assert.are.equal("Zap-", login({}, who("", "MAGE", "G1", "Zap")))
  end)

  it("goes on with data saved under both names", function()
    local state = { ledger = { characters = { ["Grim Stone-"] = known("MAGE") } } }
    assert.are.equal("Grim Stone-", login(state, who("Stone", "MAGE", "G1")))
  end)

  it("keeps the realm in the key where there is one", function()
    local Characters, state = load(), {}
    local grim = { name = "Grim", surname = "Stone", realm = "Zed", class = "MAGE", guid = "G1" }
    assert.are.equal("Grim-Zed", Characters.resolve(state, grim))
    grim.realm, grim.guid = "Old", "G2"
    assert.are.equal("Grim-Old", Characters.resolve(state, grim))
  end)

  describe("without a surname", function()
    it("keeps characters apart on a client that never gives one", function()
      local state = oldState()
      -- The first login after the update can be the other character's.
      assert.are.equal("Grim (Mage)-", login(state, who(nil, "MAGE", "G2")))
      assert.are.equal("Grim-", login(state, who(nil, "WARRIOR", "G1")))
      assert.are.equal("Grim (Warrior)-", login(state, who(nil, "WARRIOR", "G3")))
      assert.are.equal("Grim-", login(state, who(nil, nil, "G1")))
    end)

    it("takes the history of its class without a GUID, and keeps nothing", function()
      local state = oldState()
      assert.are.equal("Grim-", login(state, who(nil, "WARRIOR")))
      assert.are.equal("Grim (Mage)-", login(state, who(nil, "MAGE")))
      assert.is_nil(state.characterKeys)
    end)

    it("settles a character whose surname comes later in the load", function()
      local state = oldState()
      login(state, who("Stone", "WARRIOR", "G1"))
      local before = copy(state)

      -- The first look alone keeps nothing, whoever it is.
      load().resolve(state, who(nil, "MAGE", "G2"), true)
      assert.are.same(before, state)
      assert.are.equal("Grim Vale-", login(state, who(nil, "MAGE", "G2"), who("Vale", "MAGE", "G2")))
    end)

    it("knows a character by its GUID", function()
      local state = oldState()
      login(state, who("Stone", "WARRIOR", "G1"))
      login(state, who("Vale", "WARRIOR", "G2"))
      assert.are.equal("Grim-", login(state, who(nil, "WARRIOR", "G1")))
      assert.are.equal("Grim Vale-", login(state, who(nil, "WARRIOR", "G2")))
      assert.are.equal("Grim Vale-", login(state, who(nil, nil, "G2")))
    end)

    it("never gives a new character another's key, and keeps the new key once the surname comes", function()
      local state = oldState()
      login(state, who("Stone", "WARRIOR", "G1"))
      assert.are.equal("Grim (Mage)-", login(state, who(nil, "MAGE", "G2")))
      assert.are.equal("Grim (Mage)-", login(state, who("Vale", "MAGE", "G2")))
      assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
      -- One of the same class, told apart by its GUID alone.
      local third = login(state, who(nil, "WARRIOR", "G3"))
      assert.are.equal("Grim (Warrior)-", third)
      assert.are.equal(third, login(state, who("Reed", "WARRIOR", "G3")))
    end)

    it("knows a character by its class when it was never seen with a GUID", function()
      local state = oldState()
      login(state, who("Stone", "WARRIOR"))
      login(state, who("Vale", "MAGE"))
      state.ledger.characters["Grim Vale-"] = known("MAGE")
      assert.are.equal("Grim-", login(state, who(nil, "WARRIOR", "G1")))
      assert.are.equal("Grim Vale-", login(state, who(nil, "MAGE")))
      -- Known to be neither: what it saves is its own once it has a name.
      assert.are.equal("Grim (Rogue)-", login(state, who(nil, "ROGUE")))
      state.ledger.characters["Grim (Rogue)-"] = known("ROGUE")
      assert.are.equal("Grim (Rogue)-", login(state, who("Reed", "ROGUE")))
    end)

    it("makes no new character of one that may be either of two it knows", function()
      local state = oldState()
      login(state, who("Stone", "WARRIOR"))
      login(state, who("Vale", "WARRIOR"))
      local before = copy(state)
      assert.are.equal("Grim Vale-", login(state, who(nil, "WARRIOR", "G1")))
      assert.are.same(before, state)
    end)

    it("claims old history of its class", function()
      local state = oldState()
      login(state, who("Reed", "MAGE", "G9", "Zap"))
      assert.are.equal("Grim-", login(state, who(nil, "WARRIOR", "G1")))
      assert.are.equal("Grim-", login(state, who("Stone", "WARRIOR", "G1")))
      assert.are.equal("Grim Vale-", login(state, who("Vale", "WARRIOR", "G2")))
    end)
  end)

  it("follows a renamed character, whose old name is free for another", function()
    local state = oldState()
    login(state, who("Stone", "WARRIOR", "G1"))
    assert.are.equal("Grim-", login(state, who("Reed", "WARRIOR", "G1", "Bolt")))
    assert.are.equal("Grim Stone-", login(state, who("Stone", "WARRIOR", "G5")))
  end)

  it("knows a character by its GUID though its name was another's", function()
    local state = {}
    login(state, who("Stone", "WARRIOR", "G1"))
    login(state, who("Vale", "WARRIOR", "G2"))
    -- The first was renamed, and the second took its name before the first
    -- was played again.
    assert.are.equal("Grim Vale-", login(state, who("Stone", "WARRIOR", "G2")))
    assert.are.equal("Grim-", login(state, who(nil, "WARRIOR", "G1")))
    assert.are.equal("Grim-", login(state, who("Reed", "WARRIOR", "G1")))
    -- One made with a name that a character still had when last played.
    assert.are.equal("Grim Reed-", login(state, who("Reed", "WARRIOR", "G3")))
    assert.are.equal("Grim-", login(state, who("Dale", "WARRIOR", "G1")))
  end)

  it("tells a new character of a deleted one's name by its class", function()
    local state = {}
    login(state, who("Stone", "WARRIOR"))
    assert.are.equal("Grim Stone-", login(state, who("Stone", "MAGE")))
    assert.are.equal("Grim Stone-", login(state, who("Stone", "MAGE", "G2")))
    -- The deleted one's key is nobody's: no other character gets into it.
    assert.are.equal("Grim (Warrior)-", login(state, who(nil, "WARRIOR", "G3")))
  end)

  it("finds a character known by its GUID alone when only the name is told", function()
    local state = oldState()
    login(state, who("Stone", "WARRIOR", "G1"))
    assert.are.equal("Grim (Mage)-", login(state, who(nil, "MAGE", "G2")))
    assert.are.equal("Grim (Mage)-", login(state, who("Vale", "MAGE")))
    assert.is_nil(state.characterKeys.names["Grim Vale"])
    assert.are.equal("Grim (Mage)-", login(state, who("Vale", "MAGE", "G2")))
    assert.are.equal("Grim (Mage)-", login(state, who("Vale", "MAGE")))
  end)

  it("never mixes characters of two realms", function()
    local Characters, state = load(), {}
    Characters.resolve(state, { name = "Grim", realm = "Zed", class = "MAGE", guid = "G1" })
    assert.are.equal("Grim-Old", Characters.resolve(state, { name = "Grim", realm = "Old", class = "MAGE" }))
  end)

  it("counts what the game told earlier in the load", function()
    local Characters, state = load(), oldState()
    login(state, who("Stone", "WARRIOR", "G1"))
    login(state, who("Vale", "WARRIOR", "G2"))
    local seen = Characters.learn({}, { name = "Grim Vale", realm = "", guid = "G2" })
    Characters.learn(seen, { name = "Grim", realm = "", class = "WARRIOR" })
    assert.are.same({ name = "Grim", surname = "Vale", realm = "", class = "WARRIOR", guid = "G2" },
      { name = seen.name, surname = seen.surname, realm = seen.realm or "", class = seen.class, guid = seen.guid })
    assert.are.equal("Grim Vale-", Characters.resolve(state, seen))
  end)

  it("gives a key when the game gives no name at all", function()
    local Characters = load()
    local state = {}
    assert.are.equal("Unknown-", Characters.resolve(state, { realm = "" }))
    assert.is_nil(state.characterKeys)
    login(state, who("Stone", "WARRIOR", "G1"))
    assert.are.equal("Grim-", Characters.resolve(state, { guid = "G1" }))
  end)
end)

-- Many made-up accounts, each played for some logins in which the game tells
-- of a character in any order and may leave anything out. Whatever is
-- told, what is kept of a character is never another's.
describe("character keys, whatever the game tells and when", function()
  local FIRST, LAST = { "Grim", "Zap" }, { "Stone", "Vale", "Reed", "Dale", "Moss", "Holt" }
  local CLASSES = { "WARRIOR", "MAGE" }
  local ACCOUNTS, LOGINS = 400, 25
  local Characters = load()

  -- A generator of its own, the same on every machine.
  local function newRandom(seed)
    return function(count)
      seed = (seed * 16807) % 2147483647
      return seed % count + 1
    end
  end

  -- Plays an account. `rules`: told = the fact the game has always told by
  -- the time the character enters the world ("guid", "surname" or nil), and
  -- renames = whether characters are renamed, their names going to others.
  local function play(seed, rules)
    local random = newRandom(seed)
    local state, realm = {}, random(4) == 1 and "Zed" or ""
    local story = {} -- the logins so far, for a failure's message
    if random(2) == 1 then
      state.ledger = { characters = { ["Grim-" .. realm] = known(CLASSES[random(2)]) } }
    else
      state.ledger = { characters = {} }
    end
    local characters, owners = {}, {} -- owners: a full name's character
    local function nameIt(character)
      repeat
        character.name, character.surname = FIRST[random(2)], LAST[random(#LAST)]
        character.fullName = character.name .. " " .. character.surname
      until not owners[character.fullName]
      owners[character.fullName] = character
    end
    for index = 1, 4 do
      characters[index] = { guid = "G" .. index, class = CLASSES[random(2)] }
      nameIt(characters[index])
    end

    local function fail(message)
      error(("account %d: %s\n%s"):format(seed, message, table.concat(story, "\n")), 0)
    end
    -- What the game tells of the character at one moment.
    local function look(character, isLast)
      local always = isLast and rules.told
      return {
        name = character.name, realm = realm,
        surname = (always == "surname" or random(2) == 1) and character.surname or nil,
        class = random(3) > 1 and character.class or nil,
        guid = (always == "guid" or random(2) == 1) and character.guid or nil,
      }
    end

    for _ = 1, LOGINS do
      local character = characters[random(#characters)]
      if rules.renames and random(4) == 1 then
        owners[character.fullName] = nil
        nameIt(character)
      end
      local seen, told = {}, {}
      for _ = 1, random(3) - 1 do
        local early = look(character)
        Characters.learn(seen, early)
        local before = copy(state)
        Characters.resolve(state, seen, true)
        assert.are.same(before, state)
      end
      Characters.learn(seen, look(character, true))
      for _, fact in ipairs({ "name", "surname", "class", "guid" }) do
        table.insert(told, seen[fact] or "?")
      end
      local key = Characters.resolve(state, seen, false)
      table.insert(story, table.concat(told, " ") .. " -> " .. key)

      -- What Kezan saves then, with a class that may be read only now.
      local record = state.ledger.characters[key] or known()
      state.ledger.characters[key] = record
      record.class = random(2) == 1 and character.class or record.class

      -- Whose each key is, by all that was kept.
      local kept, owner = state.characterKeys or {}, {}
      local function isOf(itsKey, its)
        if its and owner[itsKey] and owner[itsKey] ~= its then
          fail("two characters have " .. itsKey)
        end
        owner[itsKey] = its or owner[itsKey]
      end
      for guid, itsKey in pairs(kept.guids or {}) do
        isOf(itsKey, characters[tonumber(guid:sub(2))])
      end
      for fullName, itsKey in pairs(kept.names or {}) do
        -- A name given up since is still kept for the one last seen with it.
        if not rules.renames then
          isOf(itsKey, owners[fullName])
        end
      end
      for itsKey, class in pairs(kept.classes or {}) do
        if owner[itsKey] and owner[itsKey].class ~= class then
          fail("another's class is kept for " .. itsKey)
        end
      end
      local keyOf = {}
      for itsKey, its in pairs(owner) do
        if keyOf[its] then
          fail(its.guid .. " has two keys")
        end
        keyOf[its] = itsKey
      end
      if character.key and keyOf[character] ~= character.key then
        fail(character.guid .. " lost its key " .. character.key)
      end
      character.key = keyOf[character]

      -- A character told for certain plays under its own key, and one known
      -- to be another's is never played under.
      if (rules.told or seen.guid and seen.surname) and character.key and key ~= character.key then
        fail(character.guid .. " doesn't play under its own key " .. character.key)
      end
      local other = owner[key]
      if other and other ~= character and (rules.told or seen.guid and seen.surname
        or seen.class and kept.classes and kept.classes[key] and kept.classes[key] ~= seen.class) then
        fail(character.guid .. " plays under " .. other.guid .. "'s key")
      end
    end
  end

  it("knows every character by its GUID, renamed or not", function()
    for seed = 1, ACCOUNTS do
      play(seed, { told = "guid", renames = true })
    end
  end)

  it("knows every character by its full name", function()
    for seed = 1, ACCOUNTS do
      play(seed, { told = "surname" })
    end
  end)

  it("keeps characters apart whatever is missing", function()
    for seed = 1, ACCOUNTS do
      play(seed, {})
    end
  end)
end)

describe("a character's name as the player reads it", function()
  it("is its first name alone, unless another shares it", function()
    local Characters, state = load(), oldState()
    assert.are.equal("Grim", Characters.displayName(state, "Grim-"))
    login(state, who("Stone", "WARRIOR", "G1"))
    assert.are.equal("Grim", Characters.displayName(state, "Grim-"))
    login(state, who("Vale", "MAGE", "G2"))
    assert.are.equal("Grim Stone", Characters.displayName(state, "Grim-"))
    assert.are.equal("Grim Vale", Characters.displayName(state, "Grim Vale-"))
  end)

  it("is the new name of a renamed character", function()
    local Characters, state = load(), oldState()
    login(state, who("Stone", "WARRIOR", "G1"))
    login(state, who("Reed", "WARRIOR", "G1", "Bolt"))
    assert.are.equal("Bolt Reed", Characters.displayName(state, "Grim-"))
  end)

  it("shows a realm, and a key it knows nothing of, as they are", function()
    local Characters = load()
    assert.are.equal("Grim-Zed", Characters.displayName({}, "Grim-Zed"))
    assert.are.equal("Grim (Mage)", Characters.displayName({}, "Grim (Mage)-"))
  end)
end)
