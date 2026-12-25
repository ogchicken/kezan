local support = require("spec.support.tracker")

local LINEN = support.itemLink(2589, "Linen Cloth")
local LINEN_FACTS = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 }

-- The (start time, character) of each row, in order, to check the order of
-- the list without restating every field.
local function startsAndCharacters(rows)
  local list = {}
  for _, row in ipairs(rows) do
    table.insert(list, { row.startedAt, row.character })
  end
  return list
end

-- tracker:history(), what the main window's History section lists (spec
-- #21, "Tracker interface").
describe("the history list", function()
  it("lists every character's stopped sessions, newest first", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local main = support.newTracker({ clock = clock, savedState = savedState, character = "Grimble-Stormreaver" })
    local alt = support.newTracker({ clock = clock, savedState = savedState, character = "Fizzle-Stormreaver" })

    main:start("Elwynn Forest")
    clock.set(1600)
    main:stop()
    alt:start("Westfall")
    clock.set(1900)
    alt:stop()
    main:start("Duskwood")
    clock.set(2000)
    main:stop()

    assert.are.same({
      { 1900, "Grimble-Stormreaver" },
      { 1600, "Fizzle-Stormreaver" },
      { 1000, "Grimble-Stormreaver" },
    }, startsAndCharacters(alt:history()))
  end)

  it("gives each row its key, character, start zone, start time, active time, total, GPH and net GPH", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({
      clock = clock,
      itemFacts = support.fakeItemFacts({ [LINEN] = LINEN_FACTS }),
      character = "Grimble-Stormreaver",
    })
    tracker:start("Elwynn Forest")
    tracker:chatLine("coin", "You loot 2 Silver")
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x5")
    clock.set(1600)
    tracker:stop()
    tracker:start()
    clock.set(1700)
    tracker:stop()

    local rows = tracker:history()
    local keys = {}
    for index, row in ipairs(rows) do
      assert.are.equal("string", type(row.key))
      keys[index] = row.key
      row.key = nil
    end

    assert.are.same({
      {
        character = "Grimble-Stormreaver",
        startedAt = 1600,
        activeTime = 100,
        total = 0,
        gph = 0,
        net = 0,
        netGph = 0,
      },
      {
        character = "Grimble-Stormreaver",
        startZone = "Elwynn Forest",
        startedAt = 1000,
        activeTime = 600,
        total = 265,
        gph = 1590,
        net = 265,
        netGph = 1590,
      },
    }, rows)
    assert.are_not.equal(keys[1], keys[2])
  end)

  it("says a raid night is one, and gives its net gold after spending", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock })
    tracker:start("Molten Core", "raid", "Molten Core")
    tracker:chatLine("coin", "You loot 2 Silver")
    tracker:spent("repair", 50)
    clock.set(1600)
    tracker:stop()
    local row = tracker:history()[1]
    assert.are.equal("raid", row.kind)
    assert.are.equal(150, row.net)
  end)

  it("knows the item each session earned most by, and none for one without", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({
      clock = clock,
      itemFacts = support.fakeItemFacts({ [LINEN] = LINEN_FACTS }),
    })
    tracker:start("Elwynn Forest")
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x5")
    clock.set(1600)
    tracker:stop()
    tracker:start("Duskwood")
    clock.set(1700)
    tracker:stop()
    local rows = tracker:history()
    assert.is_nil(tracker:topItem(rows[1].key))
    assert.are.equal(LINEN, tracker:topItem(rows[2].key))
    assert.is_nil(tracker:topItem("gone"))
  end)

  it("is empty when no session has been stopped", function()
    assert.are.same({}, support.newTracker():history())
  end)

  it("leaves out the current session, running or paused", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local main = support.newTracker({ clock = clock, savedState = savedState, character = "Grimble-Stormreaver" })
    local alt = support.newTracker({ clock = clock, savedState = savedState, character = "Fizzle-Stormreaver" })
    main:start()
    clock.set(1100)
    main:stop()
    main:start()
    alt:start()
    alt:pause()
    clock.set(1200)

    assert.are.same({ { 1000, "Grimble-Stormreaver" } }, startsAndCharacters(main:history()))
    assert.are.same({ { 1000, "Grimble-Stormreaver" } }, startsAndCharacters(alt:history()))
  end)

  it("is listed the same, keys and all, by a tracker built later on the same saved state", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local first = support.newTracker({ clock = clock, savedState = savedState, character = "Grimble-Stormreaver" })
    first:start("Elwynn Forest")
    first:chatLine("coin", "You loot 1 Gold")
    clock.set(1600)
    first:stop()
    first:start()
    clock.set(1900)
    first:stop()

    local later = support.newTracker({ savedState = savedState, character = "Fizzle-Stormreaver" })

    assert.are.same(first:history(), later:history())
    assert.are.equal(2, #later:history())
  end)

  it("lists a session stored in today's shape without a migration", function()
    local stored = {
      character = "Grimble-",
      startedAt = 1000,
      stoppedAt = 4600,
      activeTime = 3000,
      rawGold = 5000,
      lootedItemValue = 1000,
      total = 6000,
      gph = 7200,
      unreadableLines = 2,
      items = { [LINEN] = { quantity = 2, itemValue = 13, pricing = "vendor" } },
    }
    local savedState = {
      schemaVersion = 1,
      currentSessions = {},
      history = { stored },
    }

    local rows = support.newTracker({ savedState = savedState }):history()

    assert.are.equal("string", type(rows[1].key))
    rows[1].key = nil
    assert.are.same({
      { character = "Grimble-", startedAt = 1000, activeTime = 3000, total = 6000, gph = 7200 },
    }, rows)
    assert.are.equal(1, savedState.schemaVersion)
    assert.are.equal(stored, savedState.history[1])
    assert.are.equal(1, #savedState.history)
  end)
end)
