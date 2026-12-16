local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local BROKEN_FANG = support.itemLink(3300, "Broken Fang", "ff9d9d9d")

local SILK_FACTS = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }
local FANG_FACTS = { itemID = 3300, quality = 0, soulbound = false, vendorValue = 21 }

-- A running session with Silk Cloth at 1000 copper on the AH, seen today.
local function silkTracker(ports)
  ports = ports or {}
  local tracker, built = support.newTracker({
    itemFacts = support.fakeItemFacts({ [SILK] = SILK_FACTS, [BROKEN_FANG] = FANG_FACTS }),
    priceSource = support.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } }),
    saleRates = ports.saleRates,
    savedState = ports.savedState,
  })
  tracker:start()
  return tracker, built
end

-- The realised rule (#75): an item valued at the share of its estimate it
-- really sells for.
describe("a realised rule", function()
  it("values an item at its usual value times the percent, rounded down", function()
    local tracker = silkTracker()
    assert.is_true(tracker:setItemRule(4306, { kind = "realised", percent = 83 }))
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    local item = tracker:stop().items[1]
    assert.are.equal(830, item.itemValue)
    assert.are.equal(1660, item.value)
  end)

  it("keeps the pricing of the value it took its share of, and marks the rule and percent", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "realised", percent = 83 })
    tracker:setItemRule(3300, { kind = "realised", percent = 50 })
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:chatLine("loot", "You receive loot: " .. BROKEN_FANG)

    local items = {}
    for _, item in ipairs(tracker:stop().items) do
      items[item.link] = item
    end
    assert.are.equal("ah", items[SILK].pricing)
    assert.are.equal("auctionator", items[SILK].source)
    assert.are.equal("realised", items[SILK].rule)
    assert.are.equal(83, items[SILK].rulePercent)
    assert.are.equal("vendor", items[BROKEN_FANG].pricing)
    assert.are.equal(10, items[BROKEN_FANG].itemValue)
    assert.are.equal(50, items[BROKEN_FANG].rulePercent)
  end)

  it("leaves the buying price alone: it says what the item sells for, not what it costs", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "realised", percent = 50 })
    local context = tracker:consumedContext()

    assert.is_true(context.buyingPrice)
    assert.are.equal(1000, (support.loadCore().Valuation.itemValue(SILK, context)))
    assert.are.equal(500, (tracker:itemValue(SILK)))
  end)

  it("follows the AH cut and other settings, as the value without a rule does", function()
    local tracker = silkTracker()
    tracker:setAhCut(5)
    tracker:setItemRule(4306, { kind = "realised", percent = 80 })

    -- 1000 less 5% is 950; 80% of that is 760.
    assert.are.equal(760, (tracker:itemValue(SILK)))
  end)

  it("keeps the item's sales in its detail", function()
    local tracker = silkTracker({ saleRates = support.fakeSaleRates({ [SILK] = { saleRate = 0.4, soldPerDay = 12 } }) })
    tracker:setItemRule(4306, { kind = "realised", percent = 90 })

    local _, _, detail = tracker:itemValue(SILK)
    assert.are.same({ source = "auctionator", ageDays = 0, rule = "realised", rulePercent = 90, saleRate = 0.4,
      soldPerDay = 12 }, detail)
  end)

  it("leaves an item with no value unpriced at 0", function()
    local tracker = silkTracker()
    local unknown = support.itemLink(9999, "Unknown")
    tracker:setItemRule(9999, { kind = "realised", percent = 83 })

    local copper, pricing = tracker:itemValue(unknown)
    assert.are.equal(0, copper)
    assert.are.equal("unpriced", pricing)
  end)

  it("keeps a stopped session's rule percent, and re-values the running session at once", function()
    local tracker = silkTracker()
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    assert.are.equal(1000, tracker:frameFigures().lootedItemValue)

    tracker:setItemRule(4306, { kind = "realised", percent = 75 })
    assert.are.equal(750, tracker:frameFigures().lootedItemValue)
    local detail = tracker:stop()
    assert.are.equal(75, tracker:sessionDetail(detail.key).items[1].rulePercent)
  end)

  it("is listed with its percent, and kept in saved state", function()
    local savedState = {}
    local tracker = silkTracker({ savedState = savedState })
    tracker:setItemRule(4306, { kind = "realised", percent = 83, copper = 5 })

    assert.are.same({ { itemID = 4306, kind = "realised", percent = 83 } }, tracker:itemRules())
    assert.are.same({ kind = "realised", percent = 83 }, tracker:itemRule(4306))
    assert.are.same({ [4306] = { kind = "realised", percent = 83 } }, savedState.itemRules)
  end)
end)

describe("a realised rule's percent", function()
  local ItemRules = support.loadCore().ItemRules

  it("is normalized to its kind and percent alone", function()
    assert.are.same({ kind = "realised", percent = 1 }, ItemRules.normalize({ kind = "realised", percent = 1 }))
    assert.are.same({ kind = "realised", percent = 100 },
      ItemRules.normalize({ kind = "realised", percent = 100, copper = 7 }))
  end)

  it("is refused below 1, above 100, when not whole or missing", function()
    for _, percent in ipairs({ 0, 101, 82.5, -3 }) do
      local rule, reason = ItemRules.normalize({ kind = "realised", percent = percent })
      assert.is_nil(rule)
      assert.matches("from 1 to 100", reason, nil, true)
    end
    assert.is_nil(ItemRules.normalize({ kind = "realised" }))
  end)

  it("is read from /kz value as a number with a percent sign", function()
    assert.are.same({ 4306, { kind = "realised", percent = 83 } }, { ItemRules.parseCommand("4306 83%") })
    assert.are.same({ 4306, { kind = "realised", percent = 83 } }, { ItemRules.parseCommand(SILK .. " 83 %") })

    local itemID, reason = ItemRules.parseCommand("4306 120%")
    assert.is_nil(itemID)
    assert.matches("from 1 to 100", reason, nil, true)
  end)

  it("is offered from an item's sales once 3 units sold below their estimate", function()
    assert.are.equal(83, ItemRules.realisedPercent({ sold = 3, realisedUnit = 830, estimateUnit = 1000 }))
    assert.are.equal(83, ItemRules.realisedPercent({ sold = 10, realisedUnit = 8251, estimateUnit = 10000 }))
    assert.is_nil(ItemRules.realisedPercent({ sold = 2, realisedUnit = 830, estimateUnit = 1000 }))
    assert.is_nil(ItemRules.realisedPercent({ sold = 5, realisedUnit = 1000, estimateUnit = 1000 }))
    assert.is_nil(ItemRules.realisedPercent({ sold = 5, realisedUnit = 1200, estimateUnit = 1000 }))
    assert.is_nil(ItemRules.realisedPercent({ sold = 5, realisedUnit = 830 }))
    assert.is_nil(ItemRules.realisedPercent({ sold = 5, realisedUnit = 1, estimateUnit = 1000 }))
  end)

  it("is taken of the estimate with no item rule, so a rule set since doesn't skew it", function()
    assert.are.equal(83, ItemRules.realisedPercent({
      sold = 6, realisedUnit = 830, estimateUnit = 915, baseEstimateUnit = 1000,
    }))
  end)

  it("gives the value with no item rule as the base estimate a posting keeps", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "realised", percent = 83 })

    assert.are.equal(830, (tracker:itemValue(SILK)))
    assert.are.equal(1000, (tracker:baseItemValue(SILK)))
  end)
end)

describe("a realised rule's Priced label", function()
  local SessionText = support.loadCore().SessionText

  it("reads Rule and its percent, whatever the value was priced at", function()
    assert.are.equal("Rule 83%", SessionText.pricedText("ah", { rule = "realised", rulePercent = 83,
      source = "tsm" }, tostring))
    assert.are.equal("Rule 50%", SessionText.pricedText("vendor", { rule = "realised", rulePercent = 50 }, tostring))
    assert.are.equal("Vendor", SessionText.pricedText("vendor", { rule = "vendor" }, tostring))
  end)
end)
