local support = require("spec.support.tracker")

local ns = support.loadCore()

local GREY, WHITE, GREEN = 0, 1, 2
local ARMOR, TRADE_GOODS = 4, 7

local CLOTH = support.itemLink(2589, "Linen Cloth")
local TUSK = support.itemLink(884, "Broken Tusk", "ff9d9d9d")
local GOWN = support.itemLink(50001, "Gown", "ff1eff00")
local STRANGE_DUST = "item:10940"

local function facts(itemID, quality, classID, vendorValue, extra)
  local built = { itemID = itemID, quality = quality, soulbound = false, vendorValue = vendorValue, classID = classID }
  for field, value in pairs(extra or {}) do
    built[field] = value
  end
  return built
end

-- A tracker that knows the three items, and materials when asked to.
-- options: savedState, ages (by link), sources (false for no price addon),
-- soulbound (the gown is).
local function newTracker(options)
  options = options or {}
  local ages = options.ages or {}
  local itemFacts = {
    [CLOTH] = facts(2589, WHITE, TRADE_GOODS, 13),
    [TUSK] = facts(884, GREY, 15, 25),
    [GOWN] = facts(50001, GREEN, ARMOR, 300, { itemLevel = 20, soulbound = options.soulbound or false }),
    [STRANGE_DUST] = facts(10940, WHITE, TRADE_GOODS, 0),
    ["item:10939"] = facts(10939, GREEN, TRADE_GOODS, 0),
    ["item:10978"] = facts(10978, 3, TRADE_GOODS, 0),
  }
  local prices = {}
  for link, copper in pairs({ [CLOTH] = 100, [TUSK] = 5000, [GOWN] = 2000, [STRANGE_DUST] = 1000 }) do
    prices[link] = { copper = copper, ageDays = ages[link] or 0 }
  end
  return support.newTracker({
    itemFacts = support.fakeItemFacts(itemFacts),
    priceSource = support.fakePriceSource(prices),
    priceSources = options.sources == false and {} or nil,
    saleRates = support.fakeSaleRates({ [CLOTH] = { saleRate = 0.2, soldPerDay = 40 } }),
    savedState = options.savedState,
  })
end

local function routesOf(link, options, bound)
  local context = newTracker(options):planContext()
  context.bound = bound
  return ns.Valuation.routes(link, context)
end

describe("an item's ways to be parted with", function()
  it("are its vendor value and its AH value after a 5% cut, with the price's age and its sales", function()
    local routes = routesOf(CLOTH, { ages = { [CLOTH] = 2 } })

    assert.are.equal(13, routes.vendor)
    assert.are.same({ copper = 95, price = 100, pricing = "ah", source = "auctionator", ageDays = 2 },
      routes.auction)
    assert.is_nil(routes.disenchant)
    assert.are.same({ 0.2, 40 }, { routes.saleRate, routes.soldPerDay })
    assert.are.equal(2589, routes.facts.itemID)
  end)

  it("take the player's own AH cut when one is chosen, 0 included", function()
    assert.are.equal(85, routesOf(CLOTH, { savedState = { ahCut = 15 } }).auction.copper)
    assert.are.equal(100, routesOf(CLOTH, { savedState = { ahCut = 0 } }).auction.copper)
  end)

  it("give a grey's AH value, which its item value never takes", function()
    assert.are.equal(4750, routesOf(TUSK).auction.copper)
    assert.are.same({ 25, "vendor", {} }, { newTracker():itemValue(TUSK) })
  end)

  it("mark a stale AH value and give it all the same, whatever the stale-price choice", function()
    for _, choice in ipairs({ "use", "vendor" }) do
      local routes = routesOf(CLOTH, { ages = { [CLOTH] = 4 }, savedState = { stalePrices = choice } })
      assert.are.same({ 95, "stale", 4 }, { routes.auction.copper, routes.auction.pricing, routes.auction.ageDays })
    end
  end)

  it("give gear's disenchant value beside its AH value, whatever the gear value policy", function()
    for _, policy in ipairs({ "ah", "disenchant", "best", "vendor" }) do
      local routes = routesOf(GOWN, { savedState = { gearValue = policy } })
      assert.are.same({ 300, 1900 }, { routes.vendor, routes.auction.copper })
      assert.is_true(routes.disenchant.copper > 0)
      assert.falsy(routes.disenchant.materialsUnknown)
    end
  end)

  it("have no auction for a bound item, but still a disenchant value", function()
    for _, routes in ipairs({ routesOf(GOWN, nil, true), routesOf(GOWN, { soulbound = true }) }) do
      assert.is_nil(routes.auction)
      assert.are.equal(300, routes.vendor)
      assert.is_true(routes.disenchant.copper > 0)
    end
    assert.is_nil(routesOf(CLOTH, nil, true).saleRate)
  end)

  it("have no auction without a price addon, unless the player fixed a price", function()
    assert.is_nil(routesOf(CLOTH, { sources = false }).auction)
    local fixed = { itemRules = { [2589] = { kind = "fixed", copper = 70 } } }
    local routes = routesOf(CLOTH, { sources = false, savedState = fixed })
    assert.are.same({ copper = 70, pricing = "fixed" }, routes.auction)
    assert.are.equal("fixed", routes.rule)
  end)

  it("name an ignore or vendor rule and leave every figure as it is", function()
    for _, kind in ipairs({ "ignore", "vendor" }) do
      local routes = routesOf(CLOTH, { savedState = { itemRules = { [2589] = { kind = kind } } } })
      assert.are.same({ kind, 13, 95 }, { routes.rule, routes.vendor, routes.auction.copper })
    end
  end)

  it("are nil until the client has loaded the item", function()
    assert.is_nil(routesOf(support.itemLink(1, "Unknown")))
  end)

  it("change no item value and no choice of the player's", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    local function values()
      local list = {}
      for _, link in ipairs({ CLOTH, TUSK, GOWN }) do
        table.insert(list, { tracker:itemValue(link) })
      end
      return list
    end
    local before = values()

    for _, link in ipairs({ CLOTH, TUSK, GOWN }) do
      ns.Valuation.routes(link, tracker:planContext())
    end

    assert.are.same(before, values())
    -- No cut was chosen, so item values take none, unlike the plan.
    assert.are.same({ 100, "ah" }, { before[1][1], before[1][2] })
    assert.is_nil(savedState.ahCut)
  end)

  it("tell how old the materials' prices are, and leave gear's value in a session as it was, to the copper", function()
    -- { age, told no age, failed to be told, pricing for advice }; the 75%
    -- of 2 to 3 dust at 1000c is 1875c, and the other materials have no price.
    local cases = { { 0 }, { 3 }, { 4, nil, nil, "stale" }, { nil, nil, nil, "stale" }, { nil, true },
      { nil, true, true, "stale" } }
    for index = 1, 6 do
      local age, untold, failed, pricing = unpack(cases[index], 1, 4)
      for _, stalePrices in ipairs({ "use", "vendor" }) do
        local tracker = newTracker({ savedState = { gearValue = "best", stalePrices = stalePrices } })
        local context = tracker:planContext()
        context.ahCut = 0
        context.priceSource = { ahValue = function(link)
          return link == STRANGE_DUST and 1000 or nil, age, untold, failed
        end }

        local disenchant = ns.Valuation.routes(GOWN, context).disenchant

        assert.are.same({ 1875, pricing or "ah", true }, { disenchant.copper, disenchant.pricing, disenchant.unpriced })
        assert.are.equal(age, disenchant.ageDays)
        assert.are.same({ 1875, "disenchant", {} }, { ns.Valuation.itemValue(GOWN, context) })
      end
    end
  end)
end)
