local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local MAGEWEAVE = support.itemLink(4338, "Mageweave Cloth")
local LINEN = support.itemLink(2589, "Linen Cloth")
local MYSTERY = support.itemLink(9999, "Mystery Item")

-- A white item worth `vendorValue` copper at a vendor and nothing on the AH.
local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

-- The session detail of the newest stopped session, opened the way the
-- History list opens it: by the key of its row.
local function newestDetail(tracker)
  return tracker:sessionDetail(tracker:history()[1].key)
end

-- tracker:sessionDetail(key), what the History section shows of one
-- stopped session (spec #21, "Tracker interface").
describe("the session detail", function()
  it("lists every item by value, most valuable first, equal values ordered by link", function()
    local itemFacts = support.fakeItemFacts()
    local tracker = support.newTracker({ itemFacts = itemFacts })
    tracker:start()
    -- Twelve items: item n is worth n * 10 copper a unit, looted once,
    -- except item 3, looted 5 times (150 copper in all), and item 13,
    -- worth 50 copper like item 5.
    for n = 1, 13 do
      local link = support.itemLink(1000 + n, "Item " .. n)
      itemFacts.load(link, vendorItem(1000 + n, n == 13 and 50 or n * 10))
      tracker:chatLine("loot", "You receive loot: " .. link .. (n == 3 and "x5" or ""))
    end
    tracker:stop()

    local detail = newestDetail(tracker)

    local names = {}
    for index, item in ipairs(detail.items) do
      names[index] = item.link:match("%[(.-)%]")
    end
    assert.are.same({
      "Item 3", "Item 12", "Item 11", "Item 10", "Item 9", "Item 8", "Item 7",
      "Item 6", "Item 5", "Item 13", "Item 4", "Item 2", "Item 1",
    }, names)
    assert.are.same({
      link = support.itemLink(1003, "Item 3"),
      quantity = 5,
      itemValue = 30,
      value = 150,
      pricing = "vendor", noPrice = true,
    }, detail.items[1])
  end)

  it("marks how each item was priced", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = vendorItem(4306, 37),
        [MAGEWEAVE] = vendorItem(4338, 50),
        [LINEN] = vendorItem(2589, 13),
      }),
      priceSource = support.fakePriceSource({
        [SILK] = { copper = 400, ageDays = 1 },
        [MAGEWEAVE] = { copper = 300, ageDays = 9 },
      }),
    })
    tracker:start()
    for _, link in ipairs({ SILK, MAGEWEAVE, LINEN, MYSTERY }) do
      tracker:chatLine("loot", "You receive loot: " .. link)
    end
    tracker:stop()

    local pricing = {}
    for _, item in ipairs(newestDetail(tracker).items) do
      pricing[item.link] = item.pricing
    end

    assert.are.same({
      [SILK] = "ah",
      [MAGEWEAVE] = "stale",
      [LINEN] = "vendor",
      [MYSTERY] = "unpriced",
    }, pricing)
  end)

  it("gives the session's key, character, start zone, start and stop times and figures", function()
    local clock = support.fakeClock(1764230400)
    local tracker = support.newTracker({
      clock = clock,
      itemFacts = support.fakeItemFacts({ [LINEN] = vendorItem(2589, 13) }),
      character = "Grimble-Stormreaver",
    })
    tracker:start("The Deadmines")
    tracker:chatLine("coin", "You loot 2 Silver")
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x5")
    tracker:unreadableLine()
    tracker:unreadableLine()
    clock.set(1764230400 + 900)
    tracker:stop()
    local key = tracker:history()[1].key

    local detail = tracker:sessionDetail(key)

    assert.are.same({
      key = key,
      id = 1764230400,
      character = "Grimble-Stormreaver",
      startZone = "The Deadmines",
      startedAt = 1764230400,
      stoppedAt = 1764230400 + 900,
      activeTime = 900,
      rawGold = 200,
      lootedItemValue = 65,
      total = 265,
      gph = 1060,
      unreadableLines = 2,
      spent = 0,
      consumedValue = 0,
      net = 265,
      netGph = 1060,
      topDropValue = 13,
      topDropLink = LINEN,
      gphWithoutTop = 1008,
      items = {
        { link = LINEN, quantity = 5, itemValue = 13, value = 65, pricing = "vendor", noPrice = true },
      },
      consumed = {},
      spending = {},
      purchases = {},
      withoutPrice = 1,
      withPrice = 0,
      kills = 0,
      killsPerHour = 0,
      deaths = 0,
      nodes = 0,
      hiddenLootWindows = 0,
      mobs = {},
      objects = {},
      -- Coin and Linen from no window: no source was credited them.
      sources = {
        {
          kind = "other", value = 265, coin = 200, itemValue = 65, share = 1,
          items = { { link = LINEN, quantity = 5, value = 65 } },
        },
      },
      -- Stopped on the quarter hour: one bucket, all of its 900 seconds.
      overTime = {
        {
          index = 1, label = "0–15 min", activeTime = 900, kills = 0, coin = 200, value = 265, gph = 1060,
          corpses = 0,
        },
      },
    }, detail)
  end)

  it("keeps item values as they were at stop, whatever prices do later", function()
    local savedState = {}
    local priceSource = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } })
    local itemFacts = support.fakeItemFacts({ [SILK] = vendorItem(4306, 37) })
    local tracker = support.newTracker({
      savedState = savedState, itemFacts = itemFacts, priceSource = priceSource,
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    tracker:stop()

    priceSource.set(SILK, 900, 0)
    tracker:start()
    tracker:refresh()
    local later = support.newTracker({
      savedState = savedState, itemFacts = itemFacts, priceSource = priceSource,
    })
    later:refresh()
    local detail = newestDetail(later)

    assert.are.same(
      { {
        link = SILK, quantity = 2, itemValue = 250, value = 500,
        pricing = "ah", source = "auctionator", ageDays = 0,
      } },
      detail.items)
    assert.are.equal(500, detail.lootedItemValue)
  end)

  it("is refused for a key no session has, with a reason", function()
    local tracker = support.newTracker({ character = "Grimble-Stormreaver" })
    tracker:start()
    tracker:stop()

    local detail, reason = tracker:sessionDetail("Grimble-Stormreaver|1|2")

    assert.is_nil(detail)
    assert.are.equal("That session is not in the history.", reason)
  end)

  it("opens a session stored in today's shape without a migration", function()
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
      items = {
        [LINEN] = { quantity = 2, itemValue = 13, pricing = "vendor" },
        [SILK] = { quantity = 3, itemValue = 324, pricing = "stale" },
      },
    }
    local savedState = { schemaVersion = 1, currentSessions = {}, history = { stored } }
    local tracker = support.newTracker({ savedState = savedState })
    local key = tracker:history()[1].key

    local detail = tracker:sessionDetail(key)

    assert.are.same({
      key = key,
      id = 1000,
      character = "Grimble-",
      startedAt = 1000,
      stoppedAt = 4600,
      activeTime = 3000,
      rawGold = 5000,
      lootedItemValue = 1000,
      total = 6000,
      gph = 7200,
      unreadableLines = 2,
      topDropValue = 324,
      topDropLink = SILK,
      gphWithoutTop = 6811,
      items = {
        { link = SILK, quantity = 3, itemValue = 324, value = 972, pricing = "stale" },
        { link = LINEN, quantity = 2, itemValue = 13, value = 26, pricing = "vendor" },
      },
      consumed = {},
      spending = {},
      purchases = {},
      mobs = {},
      objects = {},
    }, detail)
    assert.are.equal(1, savedState.schemaVersion)
    assert.are.same({ quantity = 2, itemValue = 13, pricing = "vendor" }, stored.items[LINEN])
  end)
end)

describe("stopping a session", function()
  it("returns the stopped session's detail, with its state at stop", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({
      clock = clock,
      itemFacts = support.fakeItemFacts({ [LINEN] = vendorItem(2589, 13) }),
    })
    tracker:start("Elwynn Forest")
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x2")
    clock.set(1600)

    local stopped = tracker:stop()

    assert.are.equal("running", stopped.state)
    assert.are.equal(1600, stopped.stoppedAt)
    assert.are.equal(26, stopped.lootedItemValue)
    stopped.state = nil
    assert.are.same(tracker:sessionDetail(stopped.key), stopped)
  end)

  it("says the session was paused when it was stopped paused", function()
    local tracker = support.newTracker()
    tracker:start()
    tracker:pause()

    assert.are.equal("paused", tracker:stop().state)
  end)
end)

-- tracker:latestDetail(), what /kz last opens.
describe("the latest session detail", function()
  it("is this character's last stopped session, ignoring other characters, after a reload too", function()
    local savedState = {}
    local clock = support.fakeClock(0)
    local itemFacts = support.fakeItemFacts({ [LINEN] = vendorItem(2589, 13) })
    local main = support.newTracker({
      clock = clock, itemFacts = itemFacts, savedState = savedState, character = "Grimble-Stormreaver",
    })
    local alt = support.newTracker({ clock = clock, savedState = savedState, character = "Fizzle-Stormreaver" })
    main:start("Elwynn Forest")
    clock.set(60)
    main:stop()
    main:start("Westfall")
    main:chatLine("loot", "You receive loot: " .. LINEN .. "x2")
    clock.set(660)
    local stopped = main:stop()
    stopped.state = nil
    alt:start("Duskwood")
    clock.set(900)
    alt:stop()

    local reloaded = support.newTracker({
      clock = clock, savedState = savedState, character = "Grimble-Stormreaver",
    })

    assert.are.same(stopped, reloaded:latestDetail())
    assert.are.equal("Westfall", reloaded:latestDetail().startZone)
    assert.are.equal("Duskwood", alt:latestDetail().startZone)
  end)

  it("gives a reason when this character has stopped no session", function()
    local savedState = {}
    local main = support.newTracker({ savedState = savedState, character = "Grimble-Stormreaver" })
    main:start("Elwynn Forest")
    main:stop()
    local alt = support.newTracker({ savedState = savedState, character = "Fizzle-Stormreaver" })

    local detail, reason = alt:latestDetail()

    assert.is_nil(detail)
    assert.are.equal("No session has been stopped on this character yet.", reason)
  end)
end)
