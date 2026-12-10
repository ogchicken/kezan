local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local BROKEN_FANG = support.itemLink(3300, "Broken Fang", "ff9d9d9d")
local SCOUTING_BELT = support.itemLink(6587, "Scouting Belt", "ff1eff00")

describe("item values with Auctionator as price source", function()
  it("values a tradable item at its AH value", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({
      clock = clock,
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 1 } }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x4")
    clock.set(1800)

    local figures = tracker:frameFigures()

    assert.are.equal(1000, figures.lootedItemValue)
    assert.are.equal(2000, figures.gph)
    assert.are.same({ quantity = 4, itemValue = 250, pricing = "ah" }, support.itemsByLink(tracker:stop())[SILK])
  end)

  it("values a grey at its vendor value even with an AH value", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [BROKEN_FANG] = { itemID = 3300, quality = 0, soulbound = false, vendorValue = 21 },
      }),
      priceSource = support.fakePriceSource({ [BROKEN_FANG] = { copper = 900, ageDays = 0 } }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. BROKEN_FANG .. "x2")

    local stopped = tracker:stop()

    assert.are.equal(42, stopped.lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 21, pricing = "vendor" }, support.itemsByLink(stopped)[BROKEN_FANG])
  end)

  it("values a soulbound item at its vendor value even with an AH value", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SCOUTING_BELT] = { itemID = 6587, quality = 2, soulbound = true, vendorValue = 180 },
      }),
      priceSource = support.fakePriceSource({ [SCOUTING_BELT] = { copper = 5000, ageDays = 0 } }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SCOUTING_BELT)

    local stopped = tracker:stop()

    assert.are.equal(180, stopped.lootedItemValue)
    assert.are.same({ quantity = 1, itemValue = 180, pricing = "vendor" }, support.itemsByLink(stopped)[SCOUTING_BELT])
  end)

  it("values a tradable item with no AH value at its vendor value", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = support.fakePriceSource(),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x3")

    local stopped = tracker:stop()

    assert.are.equal(111, stopped.lootedItemValue)
    assert.are.same({ quantity = 3, itemValue = 37, pricing = "vendor" }, support.itemsByLink(stopped)[SILK])
  end)
end)

describe("stale AH values", function()
  local function stoppedSilk(price)
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = support.fakePriceSource({ [SILK] = price }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    return tracker:stop()
  end

  it("marks an AH value last seen 4 days ago stale, and still uses it", function()
    local stopped = stoppedSilk({ copper = 250, ageDays = 4 })

    assert.are.equal(500, stopped.lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 250, pricing = "stale" }, support.itemsByLink(stopped)[SILK])
  end)

  it("keeps an AH value last seen 3 days ago fresh", function()
    local stopped = stoppedSilk({ copper = 250, ageDays = 3 })

    assert.are.same({ quantity = 2, itemValue = 250, pricing = "ah" }, support.itemsByLink(stopped)[SILK])
  end)

  it("marks an AH value of unknown age stale, and still uses it", function()
    local stopped = stoppedSilk({ copper = 250 })

    assert.are.equal(500, stopped.lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 250, pricing = "stale" }, support.itemsByLink(stopped)[SILK])
  end)

  it("marks nothing stale when the price source can't tell ages", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = support.fakePriceSource({ [SILK] = { copper = 250 } }, { withoutAges = true }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    local stopped = tracker:stop()

    assert.are.equal(500, stopped.lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 250, pricing = "ah" }, support.itemsByLink(stopped)[SILK])
  end)
end)

describe("AH values while the session runs", function()
  it("follow a price change, such as a fresh scan, at the next refresh", function()
    local priceSource = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 6 } })
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = priceSource,
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    assert.are.equal(500, tracker:frameFigures().lootedItemValue)

    priceSource.set(SILK, 310, 0)
    assert.are.equal(500, tracker:frameFigures().lootedItemValue)
    tracker:refresh()

    assert.are.equal(620, tracker:frameFigures().lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 310, pricing = "ah" }, support.itemsByLink(tracker:stop())[SILK])
  end)
end)

describe("the price source choice", function()
  local function silkFacts()
    return support.fakeItemFacts({
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    })
  end

  it("is Auctionator by default when Auctionator is loaded", function()
    local tracker = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = { auctionator = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } }) },
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    assert.are.same({ "auctionator" }, { tracker:priceSource() })
    assert.are.equal(250, tracker:stop().lootedItemValue)
  end)

  it("is None, with the reason, when no price addon is loaded, and items take vendor values", function()
    local tracker = support.newTracker({ itemFacts = silkFacts(), priceSources = {} })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    assert.are.same({ "none", "No price addon is loaded." }, { tracker:priceSource() })
    assert.are.same({ quantity = 2, itemValue = 37, pricing = "vendor" }, support.itemsByLink(tracker:stop())[SILK])
  end)

  it("can be None with Auctionator loaded, kept in saved state for a later load", function()
    local savedState = {}
    local auctionator = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } })
    local first = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = { auctionator = auctionator },
      savedState = savedState,
    })
    first:start()
    first:chatLine("loot", "You receive loot: " .. SILK)

    first:setPriceSource("none")
    assert.are.equal(37, first:frameFigures().lootedItemValue)

    local later = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = { auctionator = auctionator },
      savedState = savedState,
    })
    assert.are.same({ "none" }, { later:priceSource() })
    later:setPriceSource("auctionator")
    assert.are.equal(250, later:frameFigures().lootedItemValue)
  end)
end)

describe("the price source the settings panel shows", function()
  local function silkFacts()
    return support.fakeItemFacts({
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    })
  end

  it("is None with the reason when no price addon is loaded, even after None was chosen", function()
    local savedState = { priceSource = "none" }
    local tracker = support.newTracker({ itemFacts = silkFacts(), priceSources = {}, savedState = savedState })

    assert.are.same({ "none", "No price addon is loaded." }, { tracker:priceSource() })
  end)

  it("gives vendor values at once when None is chosen with Auctionator loaded", function()
    local tracker = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = { auctionator = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } }) },
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    assert.are.equal(500, tracker:frameFigures().lootedItemValue)

    tracker:setPriceSource("none")

    assert.are.same({ "none" }, { tracker:priceSource() })
    assert.are.equal(74, tracker:frameFigures().lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 37, pricing = "vendor" }, support.itemsByLink(tracker:stop())[SILK])
  end)

  it("gives vendor values to loot that arrives after None is chosen", function()
    local tracker = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = { auctionator = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } }) },
    })
    tracker:setPriceSource("none")
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    assert.are.same({ quantity = 1, itemValue = 37, pricing = "vendor" }, support.itemsByLink(tracker:stop())[SILK])
  end)
end)

describe("several price sources", function()
  local function silkFacts()
    return support.fakeItemFacts({
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    })
  end

  local function loadable(prices, loaded)
    local port = support.fakePriceSource(prices)
    port.loaded = loaded
    function port.isLoaded()
      return port.loaded
    end
    return port
  end

  it("is the first loaded source in order of preference when none was chosen", function()
    local tracker = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = {
        auctionator = loadable({ [SILK] = { copper = 250, ageDays = 0 } }, false),
        tsm = loadable({ [SILK] = { copper = 300, ageDays = 0 } }, true),
      },
      priceSourceOrder = { "auctionator", "tsm" },
    })

    assert.are.same({ "tsm" }, tracker:loadedPriceSources())
    assert.are.same({ "tsm" }, { tracker:priceSource() })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    assert.are.equal(300, tracker:frameFigures().lootedItemValue)
  end)

  it("keeps the source chosen, and falls back while it is not loaded", function()
    local auctionator = loadable({ [SILK] = { copper = 250, ageDays = 0 } }, true)
    local tracker = support.newTracker({
      itemFacts = silkFacts(),
      priceSources = { auctionator = auctionator, tsm = loadable({ [SILK] = { copper = 300, ageDays = 0 } }, true) },
      priceSourceOrder = { "auctionator", "tsm" },
    })
    tracker:setPriceSource("tsm")
    assert.are.same({ "tsm" }, { tracker:priceSource() })

    local sources = tracker.priceSources
    sources.tsm.loaded = false
    assert.are.same({ "auctionator" }, { tracker:priceSource() })

    sources.tsm.loaded = true
    assert.are.same({ "tsm" }, { tracker:priceSource() })
  end)

  it("picks up a source that loads after the tracker was built", function()
    local late = loadable({ [SILK] = { copper = 410, ageDays = 0 } }, false)
    local tracker = support.newTracker({ itemFacts = silkFacts(), priceSources = { goldwright = late } })
    assert.are.same({ "none", "No price addon is loaded." }, { tracker:priceSource() })

    late.loaded = true

    assert.are.same({ "goldwright" }, { tracker:priceSource() })
  end)

  it("orders sources alphabetically when no order is given", function()
    local tracker = support.newTracker({
      priceSources = { tsm = support.fakePriceSource(), auctionator = support.fakePriceSource() },
    })

    assert.are.same({ "auctionator", "tsm" }, tracker:loadedPriceSources())
  end)
end)

describe("what a price addon answers", function()
  local function stoppedSilk(copper)
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = support.fakePriceSource({ [SILK] = { copper = copper, ageDays = 0 } }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    return tracker:stop()
  end

  it("is rounded to whole copper, as a weighted average may not be", function()
    local stopped = stoppedSilk(250.6)

    assert.are.equal(502, stopped.lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 251, pricing = "ah" }, support.itemsByLink(stopped)[SILK])
  end)

  for _, case in ipairs({
    { "zero", 0 },
    { "a negative number", -5 },
    { "not a number", "250" },
    { "not a number at all (NaN)", 0 / 0 },
    { "infinite", math.huge },
  }) do
    it("is no AH value when it is " .. case[1] .. ", so the item takes its vendor value", function()
      local stopped = stoppedSilk(case[2])

      assert.are.same({ quantity = 2, itemValue = 37, pricing = "vendor" }, support.itemsByLink(stopped)[SILK])
    end)
  end
end)

describe("clearing the price source choice", function()
  it("goes back to the first loaded source in order of preference", function()
    local tracker = support.newTracker({
      priceSources = { auctionator = support.fakePriceSource(), tsm = support.fakePriceSource() },
      priceSourceOrder = { "auctionator", "tsm" },
    })
    tracker:setPriceSource("tsm")
    assert.are.same({ "tsm" }, { tracker:priceSource() })

    assert.are.equal("tsm", tracker:priceSourceChoice())

    tracker:setPriceSource(nil)

    assert.are.same({ "auctionator" }, { tracker:priceSource() })
    assert.is_nil(tracker:priceSourceChoice())
  end)
end)
