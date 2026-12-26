local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local LINEN = support.itemLink(2589, "Linen Cloth")
local BROKEN_FANG = support.itemLink(3300, "Broken Fang", "ff9d9d9d")

local SILK_FACTS = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }

-- A tracker with Silk Cloth priced as given, looting nothing yet.
local function silkTracker(price, options)
  options = options or {}
  return support.newTracker({
    itemFacts = support.fakeItemFacts({ [SILK] = options.facts or SILK_FACTS }),
    priceSource = support.fakePriceSource({ [SILK] = price }),
    savedState = options.savedState,
  })
end

-- The session detail's item for `link`, every field of it.
local function detailItem(detail, link)
  for _, item in ipairs(detail.items) do
    if item.link == link then
      return item
    end
  end
  return nil
end

-- The AH cut (spec #34): AH values are taken net of the auction house's
-- cut, a whole percent.
describe("the AH cut", function()
  local function silkValue(cut, price)
    local tracker = silkTracker(price)
    assert.is_true(tracker:setAhCut(cut))
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    return support.itemsByLink(tracker:stop())[SILK]
  end

  it("is 0 until set", function()
    local tracker = silkTracker({ copper = 1001, ageDays = 0 })

    assert.are.equal(0, tracker:ahCut())
    assert.are.equal(1001, (tracker:itemValue(SILK)))
  end)

  it("counts 5% in the advice on an item until one is set, and what is set from then on, 0 too", function()
    local tracker = silkTracker()
    assert.are.same({ 0, 5 }, { tracker:ahCut(), tracker:planCut() })
    tracker:setAhCut(0)
    assert.are.same({ 0, 0 }, { tracker:ahCut(), tracker:planCut() })
    tracker:setAhCut(15)
    assert.are.same({ 15, 15 }, { tracker:ahCut(), tracker:planCut() })
  end)

  it("takes 5% or 15% off a fresh AH value, rounded down to whole copper", function()
    assert.are.same({ quantity = 1, itemValue = 1001, pricing = "ah" }, silkValue(0, { copper = 1001, ageDays = 0 }))
    assert.are.same({ quantity = 1, itemValue = 950, pricing = "ah" }, silkValue(5, { copper = 1001, ageDays = 0 }))
    assert.are.same({ quantity = 1, itemValue = 850, pricing = "ah" }, silkValue(15, { copper = 1001, ageDays = 0 }))
  end)

  it("takes 5% or 15% off a stale AH value", function()
    assert.are.same({ quantity = 1, itemValue = 1001, pricing = "stale" }, silkValue(0, { copper = 1001, ageDays = 9 }))
    assert.are.same({ quantity = 1, itemValue = 950, pricing = "stale" }, silkValue(5, { copper = 1001, ageDays = 9 }))
    assert.are.same({ quantity = 1, itemValue = 850, pricing = "stale" }, silkValue(15, { copper = 1001 }))
  end)

  it("leaves an AH value for the vendor value when the cut takes it below that, and says so", function()
    local tracker = silkTracker({ copper = 38, ageDays = 0 })
    assert.are.equal(38, (tracker:itemValue(SILK)))

    tracker:setAhCut(5)
    local copper, pricing, priceDetail = tracker:itemValue(SILK)
    assert.are.same({ 37, "vendor", { belowVendor = true } }, { copper, pricing, priceDetail })

    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    local item = tracker:sessionDetail(tracker:stop().key).items[1]
    assert.are.same({ 74, "vendor", true }, { item.value, item.pricing, item.belowVendor })
  end)

  it("keeps an AH value as good as the vendor value", function()
    assert.are.equal("ah", silkValue(0, { copper = 37, ageDays = 0 }).pricing)
  end)

  it("keeps an AH value below the vendor value at the buying price, for a percent rule and a fixed price", function()
    local tracker = silkTracker({ copper = 20, ageDays = 0 })
    local core = support.loadCore()
    assert.are.equal(20, (core.Valuation.itemValue(SILK, tracker:consumedContext())))

    tracker:setItemRule(4306, { kind = "realised", percent = 50 })
    local copper, pricing = tracker:itemValue(SILK)
    assert.are.same({ 10, "ah" }, { copper, pricing })
    assert.are.equal(20, (tracker:baseItemValue(SILK)))

    tracker:setItemRule(4306, { kind = "fixed", copper = 5 })
    assert.are.equal(5, (tracker:itemValue(SILK)))
  end)

  it("never counts more than a character can hold", function()
    assert.are.equal(2147483647, (silkTracker({ copper = 9e15, ageDays = 0 }):itemValue(SILK)))
  end)

  it("leaves vendor values, fixed prices and unpriced items alone", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [BROKEN_FANG] = { itemID = 3300, quality = 0, soulbound = false, vendorValue = 21 },
        [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 },
        [SILK] = SILK_FACTS,
      }),
      priceSource = support.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } }),
    })
    tracker:setAhCut(15)
    tracker:setItemRule(4306, { kind = "fixed", copper = 1000 })
    local unknown = support.itemLink(9999, "Mystery Item")
    tracker:start()
    for _, link in ipairs({ BROKEN_FANG, LINEN, SILK, unknown }) do
      tracker:chatLine("loot", "You receive loot: " .. link)
    end

    local items = support.itemsByLink(tracker:stop())

    assert.are.same({ quantity = 1, itemValue = 21, pricing = "vendor" }, items[BROKEN_FANG])
    assert.are.same({ quantity = 1, itemValue = 13, pricing = "vendor" }, items[LINEN])
    assert.are.same({ quantity = 1, itemValue = 1000, pricing = "fixed" }, items[SILK])
    assert.are.same({ quantity = 1, itemValue = 0, pricing = "unpriced" }, items[unknown])
  end)

  it("re-values the current session at once when set", function()
    local tracker = silkTracker({ copper = 1000, ageDays = 0 })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    assert.are.equal(2000, tracker:frameFigures().lootedItemValue)

    tracker:setAhCut(15)

    assert.are.equal(15, tracker:ahCut())
    assert.are.equal(1700, tracker:frameFigures().lootedItemValue)
  end)

  it("is kept in saved state", function()
    local savedState = {}
    silkTracker(nil, { savedState = savedState }):setAhCut(5)

    assert.are.equal(5, savedState.ahCut)
    assert.are.equal(5, support.newTracker({ savedState = savedState }):ahCut())
  end)

  it("refuses a cut that isn't a whole percent below 100", function()
    local tracker = silkTracker()
    for _, cut in ipairs({ -5, 2.5, 100, "5" }) do
      local ok, reason = tracker:setAhCut(cut)
      assert.is_nil(ok)
      assert.is_string(reason)
    end
    assert.are.equal(0, tracker:ahCut())
  end)
end)

-- Stale prices (spec #34): a stale AH value is used, or gives way to the
-- vendor value.
describe("the stale price policy", function()
  it("uses stale AH values until set", function()
    local tracker = silkTracker({ copper = 250, ageDays = 9 })

    assert.are.equal("use", tracker:stalePrices())
    assert.are.same({ 250, "stale", { source = "auctionator", ageDays = 9 } }, { tracker:itemValue(SILK) })
  end)

  it("with vendor, values an item with a stale AH value at its vendor value", function()
    local tracker = silkTracker({ copper = 250, ageDays = 9 })
    assert.is_true(tracker:setStalePrices("vendor"))
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    local item = detailItem(tracker:stop(), SILK)

    assert.are.equal(37, item.itemValue)
    assert.are.equal("vendor", item.pricing)
    assert.is_nil(item.source)
    assert.is_nil(item.ageDays)
  end)

  it("with vendor, keeps a stale AH value, net of the AH cut, when the item has no vendor value", function()
    local tracker = silkTracker({ copper = 1000, ageDays = 9 },
      { facts = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 0 } })
    tracker:setStalePrices("vendor")
    tracker:setAhCut(5)

    assert.are.same({ 950, "stale", { source = "auctionator", ageDays = 9 } }, { tracker:itemValue(SILK) })
  end)

  it("with vendor, keeps fresh AH values", function()
    local tracker = silkTracker({ copper = 250, ageDays = 1 })
    tracker:setStalePrices("vendor")

    assert.are.same({ 250, "ah", { source = "auctionator", ageDays = 1 } }, { tracker:itemValue(SILK) })
  end)

  it("re-values the current session at once when set, and is kept in saved state", function()
    local savedState = {}
    local tracker = silkTracker({ copper = 250, ageDays = 9 }, { savedState = savedState })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    assert.are.equal(500, tracker:frameFigures().lootedItemValue)

    tracker:setStalePrices("vendor")

    assert.are.equal(74, tracker:frameFigures().lootedItemValue)
    assert.are.equal("vendor", savedState.stalePrices)
  end)

  it("refuses a policy other than use or vendor", function()
    local tracker = silkTracker()
    local ok, reason = tracker:setStalePrices("drop")

    assert.is_nil(ok)
    assert.is_string(reason)
    assert.are.equal("use", tracker:stalePrices())
  end)
end)

-- Price detail (spec #34): beside pricing, the source an AH value came
-- from and its age, and the rule applied.
describe("price detail", function()
  it("keeps the price source and age of an AH value, frozen at stop", function()
    local priceSource = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 2 } })
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({ [SILK] = SILK_FACTS }),
      priceSource = priceSource,
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    tracker:stop()

    priceSource.set(SILK, 900, 0)
    tracker:refresh()

    assert.are.same({
      link = SILK, quantity = 2, itemValue = 250, value = 500,
      pricing = "ah", source = "auctionator", ageDays = 2,
    }, tracker:sessionDetail(tracker:history()[1].key).items[1])
  end)

  it("names the price source chosen", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({ [SILK] = SILK_FACTS }),
      priceSources = {
        auctionator = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 2 } }),
        tsm = support.fakePriceSource({ [SILK] = { copper = 300, ageDays = 0 } }),
      },
    })
    tracker:setPriceSource("tsm")
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    local item = detailItem(tracker:stop(), SILK)

    assert.are.equal("tsm", item.source)
    assert.are.equal(0, item.ageDays)
  end)

  it("keeps a stale AH value's source with no age when the age is unknown", function()
    local tracker = silkTracker({ copper = 250 })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    local item = detailItem(tracker:stop(), SILK)

    assert.are.equal("stale", item.pricing)
    assert.are.equal("auctionator", item.source)
    assert.is_nil(item.ageDays)
  end)

  it("takes an age that is no finite number as none, so that the session can be read at the next login", function()
    for _, age in ipairs({ math.huge, -math.huge, 0 / 0, "3", {} }) do
      local savedState = {}
      local tracker = silkTracker({ copper = 1000, ageDays = age }, { savedState = savedState })
      tracker:start()
      tracker:chatLine("loot", "You receive loot: " .. SILK)
      local item = detailItem(tracker:currentDetail(), SILK)
      assert.are.same({ 1000, "stale" }, { item.itemValue, item.pricing })
      assert.is_nil(item.ageDays)
      tracker:stop()
      assert.are.equal(0, support.loadCore().SavedData.setAside(savedState))
      assert.are.equal(1, #savedState.history)
    end
  end)

  it("keeps the rule applied", function()
    local tracker = silkTracker({ copper = 250, ageDays = 0 })
    tracker:setItemRule(4306, { kind = "vendor" })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    assert.are.same({
      link = SILK, quantity = 1, itemValue = 37, value = 37, pricing = "vendor", rule = "vendor",
    }, detailItem(tracker:stop(), SILK))
  end)

  it("has neither source nor age for a vendor value", function()
    local tracker = silkTracker(nil)
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    assert.are.same({
      link = SILK, quantity = 1, itemValue = 37, value = 37, pricing = "vendor", noPrice = true,
    }, detailItem(tracker:stop(), SILK))
  end)

  it("still gives a detail for a session stored before price detail existed", function()
    local stored = {
      character = "Farmer-Realm", startZone = "Tanaris",
      startedAt = 100, stoppedAt = 3700, activeTime = 3600,
      rawGold = 0, lootedItemValue = 500, total = 500, gph = 500, unreadableLines = 0,
      items = { [SILK] = { quantity = 2, itemValue = 250, pricing = "stale" } },
    }
    local tracker = support.newTracker({ savedState = { history = { stored } } })

    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.are.same({
      link = SILK, quantity = 2, itemValue = 250, value = 500, pricing = "stale",
    }, detail.items[1])
  end)
end)

-- tracker:itemValue(link) (spec #34): one item's value as a session would
-- give it, for the tooltip.
describe("one item's value", function()
  it("is given with no session running: copper, pricing and detail", function()
    local tracker = silkTracker({ copper = 250, ageDays = 2 })
    tracker:setAhCut(5)

    local copper, pricing, detail = tracker:itemValue(SILK)

    assert.is_nil(tracker:currentSession())
    assert.are.equal(237, copper)
    assert.are.equal("ah", pricing)
    assert.are.same({ source = "auctionator", ageDays = 2 }, detail)
  end)

  it("follows the item's rule", function()
    local tracker = silkTracker({ copper = 250, ageDays = 2 })
    tracker:setItemRule(4306, { kind = "fixed", copper = 12000 })

    assert.are.same({ 12000, "fixed", { rule = "fixed" } }, { tracker:itemValue(SILK) })
  end)

  it("is the vendor value of a bound item, as an equipped bind-on-equip item, unless a rule says otherwise", function()
    local tracker = silkTracker({ copper = 250, ageDays = 2 })

    assert.are.same({ 37, "vendor", {} }, { tracker:itemValue(SILK, true) })
    assert.are.same({ 250, "ah", { source = "auctionator", ageDays = 2 } }, { tracker:itemValue(SILK, false) })

    tracker:setItemRule(4306, { kind = "fixed", copper = 12000 })
    assert.are.same({ 12000, "fixed", { rule = "fixed" } }, { tracker:itemValue(SILK, true) })
  end)

  it("is unpriced while the item's facts have not loaded", function()
    local tracker = support.newTracker()

    assert.are.same({ 0, "unpriced", {} }, { tracker:itemValue(SILK) })
  end)

  it("changes nothing in saved state", function()
    local savedState = {}
    local tracker = silkTracker({ copper = 250, ageDays = 2 }, { savedState = savedState })

    tracker:itemValue(SILK)

    assert.are.same({ currentSessions = {}, history = {} }, savedState)
  end)
end)

describe("the word about the AH cut", function()
  -- Stops a session that looted silk at `value` on the AH, nil for none.
  local function stopWith(savedState, value)
    local tracker = silkTracker(value and { copper = value, ageDays = 0 }, { savedState = savedState })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    return tracker, tracker:stop()
  end

  it("is due once, after a session with an item at its AH value", function()
    local savedState = {}
    local tracker, stopped = stopWith(savedState, nil)
    assert.is_false(tracker:ahCutHintDue(stopped))
    tracker, stopped = stopWith(savedState, 1000)
    assert.is_true(tracker:ahCutHintDue(stopped))
    assert.is_false(tracker:ahCutHintDue(stopped))
    tracker, stopped = stopWith(savedState, 1000)
    assert.is_false(tracker:ahCutHintDue(stopped))
  end)

  it("is never due to a player who chose a cut, 0 included", function()
    for _, cut in ipairs({ 0, 5 }) do
      local tracker, stopped = stopWith({ ahCut = cut }, 1000)
      assert.is_false(tracker:ahCutHintDue(stopped))
    end
  end)
end)
