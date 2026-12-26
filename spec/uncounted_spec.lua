local support = require("spec.support.tracker")

local core = support.loadCore()
local LINEN = support.itemLink(2589, "Linen Cloth")
local START = 100000

local WAYS_ON = "/kz resume goes on with it; /kz stop, then /kz start, begins a new one."

describe("loot that counts nowhere", function()
  local at, clock, saved, tracker, corpses

  local function build()
    tracker = support.newTracker({ core = core, clock = clock, savedState = saved })
  end
  local function wait(seconds)
    at = at + seconds
    clock.set(at)
  end
  local function load(kind)
    tracker:gameUnloading()
    wait(10)
    build()
    tracker:gameLoaded(kind)
  end
  local function guid(kind)
    corpses = corpses + 1
    return ("%s-0-1-1-1-116-%010X"):format(kind or "Creature", corpses)
  end
  local function loot(source, how)
    return tracker:lootSources(how, { { guid = source or guid(), link = LINEN, quantity = 1 } })
  end
  -- What the first, second and so on of `count` new corpses gave.
  local function lootMany(count)
    local said = {}
    for index = 1, count do
      said[index] = loot() or false
    end
    return said
  end

  before_each(function()
    at, corpses, saved = START, 0, {}
    clock = support.fakeClock(at)
    build()
    tracker:gameLoaded("login")
  end)

  it("is said at the third corpse of a pause, once", function()
    tracker:start("Winterspring")
    assert.are.same({ false, false, false, false }, lootMany(4))
    tracker:pause()
    wait(12 * 60)
    assert.are.same({ false, false, "paused", false, false, false, false }, lootMany(7))
    assert.are.equal("Your Winterspring session has been paused for 12m, so this loot doesn't count. " .. WAYS_ON,
      tracker:uncountedText())
  end)

  it("is said again of the next pause, with nothing left over from the last", function()
    tracker:start("Winterspring")
    tracker:pause()
    lootMany(2)
    tracker:resume()
    assert.is_nil(tracker:currentSession().pausedAt)
    tracker:pause()
    assert.are.same({ false, false, "paused" }, lootMany(3))
    assert.are.equal("Your Winterspring session is paused, so this loot doesn't count. " .. WAYS_ON,
      tracker:uncountedText())
    tracker:resume()
    tracker:pause()
    assert.are.same({ false, false, "paused" }, lootMany(3))
  end)

  it("counts a corpse opened twice once, a node like a corpse, and no pocket picked", function()
    tracker:start("Winterspring")
    tracker:pause()
    local corpse = guid()
    for _ = 1, 4 do
      assert.is_nil(loot(corpse))
    end
    assert.is_nil(loot(guid(), core.Kills.PICK_POCKET))
    assert.is_nil(loot("Item-1-0-000001"))
    assert.is_nil(loot(guid("GameObject"), core.Kills.HERBALISM))
    assert.are.equal("paused", loot(guid("GameObject")))
  end)

  it("counts a window whose sources the game hid as a corpse", function()
    tracker:start("Winterspring")
    assert.is_nil(tracker:hiddenLootWindow())
    tracker:pause()
    assert.is_nil(tracker:hiddenLootWindow())
    assert.is_nil(tracker:hiddenLootWindow())
    assert.are.equal("paused", tracker:hiddenLootWindow())
  end)

  it("is said once a login with no session, and names the one set aside", function()
    assert.are.same({ false, false, "none", false, false, false }, lootMany(6))
    assert.are.equal("No session is running, so this loot doesn't count. /kz start begins one. \"Remind me when loot"
      .. " isn't counted\" in the settings turns this line off.", tracker:uncountedText())
    load("reload")
    assert.are.same({ false, false, false, false }, lootMany(4))
    load("login")
    tracker:start("Felwood")
    tracker:aside()
    assert.are.same({ false, false, "none" }, lootMany(3))
    assert.are.equal("No session is running, so this loot doesn't count. /kz start begins one; /kz back returns to"
      .. " your Felwood session. \"Remind me when loot isn't counted\" in the settings turns this line off.",
      tracker:uncountedText())
    tracker:start()
    tracker:stop()
    assert.are.same({ false, false, false }, lootMany(3))
  end)

  it("isn't repeated after a /reload, and is after a login, with the pause since the logout", function()
    tracker:start("Winterspring")
    tracker:pause()
    lootMany(3)
    load("reload")
    assert.are.same({ false, false, false }, lootMany(3))
    tracker:resume()
    load("login")
    wait(170) -- 3 minutes since the game was left
    assert.are.same({ false, false, "paused" }, lootMany(3))
    assert.matches("has been paused for 3m,", tracker:uncountedText())
  end)

  it("isn't said of a pause the line on entering a dungeon or a raid spoke of", function()
    tracker:start("Winterspring")
    tracker:placeSeen("none")
    tracker:pause()
    assert.are.equal("uncounted", tracker:placeSeen("party", 209, "Zul'Farrak", 1))
    assert.are.same({ false, false, false }, lootMany(3))

    tracker:placeSeen("none")
    tracker:instanceEntered("none")
    tracker:resume()
    tracker:pause()
    assert.are.equal("uncounted", tracker:instanceEntered("raid", "Molten Core"))
    assert.are.same({ false, false, false }, lootMany(3))
  end)

  it("isn't said while the player has it turned off", function()
    assert.is_true(tracker:uncountedReminder())
    tracker:setUncountedReminder(false)
    assert.is_false(tracker:uncountedReminder())
    assert.are.same({ false, false, false, false }, lootMany(4))
    tracker:start()
    tracker:pause()
    assert.are.same({ false, false, false, false }, lootMany(4))
    tracker:setUncountedReminder(true)
    assert.is_nil(saved.uncountedReminder)
    assert.are.same({ false, false, "paused" }, lootMany(3))
  end)

  it("is said without the time of a session paused by a version that didn't keep it", function()
    tracker:start("Winterspring")
    tracker:pause()
    tracker:currentSession().pausedAt = nil
    load("reload")
    assert.are.same({ false, false, "paused" }, lootMany(3))
    assert.are.equal("Your Winterspring session is paused, so this loot doesn't count. " .. WAYS_ON,
      tracker:uncountedText())
  end)

  it("leaves nothing of itself in the history", function()
    tracker:start("Winterspring")
    loot()
    wait(60)
    tracker:pause()
    lootMany(3)
    tracker:stop()
    assert.is_nil(saved.history[1].pausedAt)
    assert.is_nil(saved.history[1].uncountedSaid)
  end)
end)
