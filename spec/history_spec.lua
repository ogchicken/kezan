local support = require("spec.support.tracker")

local LINEN = support.itemLink(2589, "Linen Cloth")
local SILK = support.itemLink(4306, "Silk Cloth")
local NEVER_LOADED = support.itemLink(9999, "Never Loaded")

local LINEN_FACTS = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 }
local SILK_FACTS = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }

-- KezanDB.history: every stopped session, oldest first (plan section 5).
describe("the history of stopped sessions", function()
  it("keeps every session of every character, totalled per item", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local itemFacts = support.fakeItemFacts({ [LINEN] = LINEN_FACTS })
    local main = support.newTracker({
      clock = clock, itemFacts = itemFacts, savedState = savedState, character = "Grimble-Stormreaver",
    })
    local alt = support.newTracker({
      clock = clock, itemFacts = itemFacts, savedState = savedState, character = "Fizzle-Stormreaver",
    })

    main:start("Elwynn Forest")
    main:chatLine("coin", "You loot 2 Silver")
    main:chatLine("loot", "You receive loot: " .. LINEN .. "x2")
    main:chatLine("loot", "You receive loot: " .. LINEN .. "x3")
    clock.set(1600)
    main:stop()
    alt:start("Westfall")
    clock.set(1900)
    alt:stop()
    main:start("Duskwood")
    clock.set(2000)
    main:stop()

    assert.are.same({
      {
        character = "Grimble-Stormreaver",
        startZone = "Elwynn Forest",
        id = 1000,
        startedAt = 1000,
        stoppedAt = 1600,
        activeTime = 600,
        rawGold = 200,
        lootedItemValue = 65,
        total = 265,
        gph = 1590,
        unreadableLines = 0,
        spent = 0,
        consumedValue = 0,
        net = 265,
        netGph = 1590,
        topDropValue = 13,
        gphWithoutTop = 1512,
        items = { [LINEN] = { quantity = 5, itemValue = 13, pricing = "vendor", noPrice = true } },
        consumed = {},
        spending = {},
        kills = 0,
        killsPerHour = 0,
        deaths = 0,
        nodes = 0,
        hiddenLootWindows = 0,
        mobs = {},
        objects = {},
        sources = {},
        timeBuckets = { [1] = { kills = 0, coin = 200, items = { [LINEN] = 5 }, corpses = 0 } },
      },
      {
        character = "Fizzle-Stormreaver",
        startZone = "Westfall",
        id = 1600,
        startedAt = 1600,
        stoppedAt = 1900,
        activeTime = 300,
        rawGold = 0,
        lootedItemValue = 0,
        total = 0,
        gph = 0,
        unreadableLines = 0,
        spent = 0,
        consumedValue = 0,
        net = 0,
        netGph = 0,
        topDropValue = 0,
        gphWithoutTop = 0,
        items = {},
        consumed = {},
        spending = {},
        kills = 0,
        killsPerHour = 0,
        deaths = 0,
        nodes = 0,
        hiddenLootWindows = 0,
        mobs = {},
        objects = {},
        sources = {},
      },
      {
        character = "Grimble-Stormreaver",
        startZone = "Duskwood",
        id = 1900,
        startedAt = 1900,
        stoppedAt = 2000,
        activeTime = 100,
        rawGold = 0,
        lootedItemValue = 0,
        total = 0,
        gph = 0,
        unreadableLines = 0,
        spent = 0,
        consumedValue = 0,
        net = 0,
        netGph = 0,
        topDropValue = 0,
        gphWithoutTop = 0,
        items = {},
        consumed = {},
        spending = {},
        kills = 0,
        killsPerHour = 0,
        deaths = 0,
        nodes = 0,
        hiddenLootWindows = 0,
        mobs = {},
        objects = {},
        sources = {},
      },
    }, savedState.history)
  end)

  it("keeps item values as they were at stop, whatever prices do later", function()
    local savedState = {}
    local priceSource = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } })
    local itemFacts = support.fakeItemFacts({ [SILK] = SILK_FACTS })
    local tracker = support.newTracker({
      savedState = savedState, itemFacts = itemFacts, priceSource = priceSource,
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    tracker:stop()

    priceSource.set(SILK, 900, 0)
    tracker:refresh()
    tracker:start()
    tracker:refresh()
    local later = support.newTracker({
      savedState = savedState, itemFacts = itemFacts, priceSource = priceSource,
    })
    later:refresh()

    assert.are.same(
      { quantity = 2, itemValue = 250, pricing = "ah", source = "auctionator", ageDays = 0 },
      savedState.history[1].items[SILK])
    assert.are.equal(500, savedState.history[1].lootedItemValue)
    assert.are.equal(250, later:latestDetail().items[1].itemValue)
  end)

  it("leaves out a session with nothing in it that lasted under a minute, and its detail says so", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ savedState = savedState, clock = clock })
    tracker:start("Westfall")
    clock.set(1059)
    local detail = tracker:stop()
    assert.is_true(detail.notKept)
    assert.are.equal(59, detail.activeTime)
    assert.are.same({}, savedState.history)
    assert.are.equal("none", tracker:frameFigures().state)

    tracker:start("Westfall")
    clock.set(1059 + 60)
    assert.is_nil(tracker:stop().notKept)
    assert.are.equal(1, #savedState.history)
  end)

  it("keeps a session under a minute after all when the money of a quest in it is told late", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ savedState = savedState, clock = clock })
    tracker:start("Westfall")
    local owner = tracker:moneyOwner()
    local detail = tracker:stop()
    assert.is_true(detail.notKept)
    tracker:start("Felwood")
    clock.set(1060)
    tracker:stop()
    assert.are.equal(1, #savedState.history)

    -- Money no session keeps changes nothing.
    tracker:otherMoney("mail", 50, owner)
    assert.are.equal(1, #savedState.history)

    tracker:otherMoney("quest", 50, owner)
    assert.are.equal(2, #savedState.history)
    assert.are.equal("Westfall", savedState.history[1].startZone)
    assert.are.equal(50, tracker:sessionDetail(detail.key).otherGold.quest)

    tracker:otherMoney("quest", 7, owner)
    assert.are.equal(2, #savedState.history)
    assert.are.equal(57, tracker:sessionDetail(detail.key).otherGold.quest)
  end)

  it("keeps two such sessions in the order they stopped, whichever is told first", function()
    for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
      local savedState, owners = {}, {}
      local clock = support.fakeClock(1000)
      local tracker = support.newTracker({ savedState = savedState, clock = clock })
      for index, zone in ipairs({ "Westfall", "Felwood" }) do
        tracker:start(zone)
        owners[index] = tracker:moneyOwner()
        tracker:stop()
      end
      for _, index in ipairs(order) do
        tracker:otherMoney("quest", 50, owners[index])
      end
      assert.are.same({ "Westfall", "Felwood" },
        { savedState.history[1].startZone, savedState.history[2].startZone })
    end
  end)

  it("keeps a short session with anything in it", function()
    local saw = {
      coin = function(tracker) tracker:chatLine("coin", "You loot 1 Copper") end,
      item = function(tracker) tracker:chatLine("loot", "You receive loot: " .. NEVER_LOADED) end,
      unreadable = function(tracker) tracker:unreadableLine() end,
      cost = function(tracker) tracker:spent("repair", 5) end,
      quest = function(tracker) tracker:otherMoney("quest", 5) end,
      note = function(tracker) tracker:setNote("herbs") end,
      hidden = function(tracker) tracker:hiddenLootWindow() end,
      kill = function(tracker)
        tracker:lootSources(nil, { { guid = "Creature-0-1-1-1-8531-0000000001", coin = 0, quantity = 0 } })
      end,
    }
    for name, act in pairs(saw) do
      local tracker = support.newTracker()
      tracker:start()
      act(tracker)
      assert.is_nil(tracker:stop().notKept, name)
      assert.are.equal(1, #tracker:history(), name)
    end
  end)

  it("stores an item whose facts never loaded as unpriced, even once they load", function()
    local savedState = {}
    local itemFacts = support.fakeItemFacts()
    local tracker = support.newTracker({ savedState = savedState, itemFacts = itemFacts })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. NEVER_LOADED .. "x4")
    tracker:stop()

    itemFacts.load(NEVER_LOADED, { itemID = 9999, quality = 1, soulbound = false, vendorValue = 75 })
    tracker:refresh()

    assert.are.same(
      { quantity = 4, itemValue = 0, pricing = "unpriced" },
      savedState.history[1].items[NEVER_LOADED])
    assert.are.equal(0, savedState.history[1].lootedItemValue)
  end)
end)
