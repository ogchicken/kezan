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
    assert.are.same({ names = { ["Grim Stone"] = "Grim-" }, guids = { G1 = "Grim-" } }, state.characterKeys)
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

  it("keeps nothing while the class of a character that may not own the history can't be read", function()
    local state = oldState()
    assert.are.equal("Grim-", login(state, who("Vale", nil, "G2")))
    assert.is_nil(state.characterKeys)
    assert.are.equal("Grim Vale-", login(state, who("Vale", "MAGE", "G2")))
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
    it("is the first name's key on a client that never gives one, and keeps nothing", function()
      local state = oldState()
      assert.are.equal("Grim-", login(state, who(nil, "WARRIOR", "G1")))
      assert.are.equal("Grim-", login(state, who(nil, "MAGE", "G2")))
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

    it("claims old history of its class once the client is known to give surnames", function()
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

  it("gives a key when the game gives no name at all", function()
    local Characters = load()
    local state = {}
    assert.are.equal("Unknown-", Characters.resolve(state, { realm = "" }))
    assert.is_nil(state.characterKeys)
    login(state, who("Stone", "WARRIOR", "G1"))
    assert.are.equal("Grim-", Characters.resolve(state, { guid = "G1" }))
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
