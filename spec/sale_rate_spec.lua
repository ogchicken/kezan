local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local LINEN = support.itemLink(2589, "Linen Cloth")
local BROKEN_FANG = support.itemLink(3300, "Broken Fang", "ff9d9d9d")
local BOUND_RING = support.itemLink(7000, "Bound Ring", "ff1eff00")
local CURIO = support.itemLink(7001, "Odd Curio")

local SILK_FACTS = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }

-- A tracker with Silk Cloth worth 1000 copper on the AH (fresh) and 37 at
-- a vendor, Linen Cloth unscanned, a grey, a soulbound ring and a curio
-- with no vendor value, each with the sales given (by link), looting
-- nothing yet. options: saleRates (another port, or false for none),
-- savedState, silkPrice.
local function salesTracker(sales, options)
  options = options or {}
  local saleRates = options.saleRates
  if saleRates == nil then
    saleRates = support.fakeSaleRates(sales)
  end
  return support.newTracker({
    itemFacts = support.fakeItemFacts({
      [SILK] = SILK_FACTS,
      [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 },
      [BROKEN_FANG] = { itemID = 3300, quality = 0, soulbound = false, vendorValue = 21 },
      [BOUND_RING] = { itemID = 7000, quality = 2, soulbound = true, vendorValue = 500 },
      [CURIO] = { itemID = 7001, quality = 1, soulbound = false, vendorValue = 0 },
    }),
    priceSource = support.fakePriceSource({
      [SILK] = options.silkPrice or { copper = 1000, ageDays = 0 },
      [CURIO] = { copper = 800, ageDays = 0 },
      [BOUND_RING] = { copper = 9000, ageDays = 0 },
    }),
    saleRates = saleRates or nil,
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

-- Loots one of each link and stops: the session detail.
local function lootAndStop(tracker, links)
  tracker:start()
  for _, link in ipairs(links) do
    tracker:chatLine("loot", "You receive loot: " .. link)
  end
  return tracker:stop()
end

-- Sale rates in the price detail (#52): how fast an item sells, whatever
-- its pricing, when the sale-rate port knows.
describe("an item's sales in its price detail", function()
  it("carries the sale rate and sales per day, kept with the stopped session", function()
    local tracker = salesTracker({
      [SILK] = { saleRate = 0.12, soldPerDay = 3.2 },
      [LINEN] = { saleRate = 0.917, soldPerDay = 11959.514 },
    })

    local detail = lootAndStop(tracker, { SILK, LINEN })
    local silk, linen = detailItem(detail, SILK), detailItem(detail, LINEN)

    assert.are.equal("ah", silk.pricing)
    assert.are.equal(0.12, silk.saleRate)
    assert.are.equal(3.2, silk.soldPerDay)
    assert.is_nil(silk.slowSeller)
    assert.are.equal("vendor", linen.pricing)
    assert.are.equal(0.917, linen.saleRate)
    assert.are.equal(11959.514, linen.soldPerDay)
    local again = detailItem(tracker:sessionDetail(detail.key), SILK)
    assert.are.equal(0.12, again.saleRate)
    assert.are.equal(3.2, again.soldPerDay)
  end)

  it("gives them for an item value asked outside a session, as the item tooltip does", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.4, soldPerDay = 25 } })

    local copper, pricing, detail = tracker:itemValue(SILK)

    assert.are.equal(1000, copper)
    assert.are.equal("ah", pricing)
    assert.are.same({ source = "auctionator", ageDays = 0, saleRate = 0.4, soldPerDay = 25 }, detail)
  end)

  it("are not looked up for a value alone, as net worth asks, unless the slow-seller rule needs them", function()
    local saleRates = support.fakeSaleRates({ [SILK] = { saleRate = 0.01, soldPerDay = 1 } })
    local lookups = 0
    local counted = {
      lookup = function(link)
        lookups = lookups + 1
        return saleRates.lookup(link)
      end,
    }
    local tracker = salesTracker(nil, { saleRates = counted })

    local copper, _, detail = tracker:itemValue(SILK, nil, true)
    assert.are.equal(1000, copper)
    assert.is_nil(detail.saleRate)
    assert.are.equal(0, lookups)

    tracker:setSlowSellers(true)
    copper = tracker:itemValue(SILK, nil, true)
    assert.are.equal(37, copper)
    assert.are.equal(1, lookups)
  end)

  it("gives them for greys and for items with an item rule, but not for soulbound items", function()
    local tracker = salesTracker({
      [BROKEN_FANG] = { saleRate = 0.01, soldPerDay = 2 },
      [SILK] = { saleRate = 0.3, soldPerDay = 8 },
      [BOUND_RING] = { saleRate = 0.5, soldPerDay = 1 },
    })
    tracker:setItemRule(4306, { kind = "fixed", copper = 5000 })

    local _, _, grey = tracker:itemValue(BROKEN_FANG)
    local _, _, ruled = tracker:itemValue(SILK)
    local _, _, bound = tracker:itemValue(BOUND_RING)
    local _, _, equipped = tracker:itemValue(SILK, true)

    assert.are.same({ saleRate = 0.01, soldPerDay = 2 }, grey)
    assert.are.same({ rule = "fixed", saleRate = 0.3, soldPerDay = 8 }, ruled)
    assert.are.same({}, bound)
    assert.are.same({ rule = "fixed" }, equipped)
  end)

  it("keeps whichever of the two is known", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.25 }, [LINEN] = { soldPerDay = 4 } })

    local _, _, silk = tracker:itemValue(SILK)
    local _, _, linen = tracker:itemValue(LINEN)

    assert.are.equal(0.25, silk.saleRate)
    assert.is_nil(silk.soldPerDay)
    assert.is_nil(linen.saleRate)
    assert.are.equal(4, linen.soldPerDay)
  end)

  it("follows the port while the session runs, and freezes at stop", function()
    local saleRates = support.fakeSaleRates({ [SILK] = { saleRate = 0.2, soldPerDay = 5 } })
    local tracker = salesTracker(nil, { saleRates = saleRates })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    saleRates.set(SILK, 0.3, 6)
    tracker:refresh()

    local detail = tracker:stop()
    saleRates.set(SILK, 0.9, 99)

    assert.are.equal(0.3, detailItem(detail, SILK).saleRate)
    assert.are.equal(0.3, detailItem(tracker:sessionDetail(detail.key), SILK).saleRate)
  end)

  it("are unknown with no sale-rate port, and the item is valued as before", function()
    local tracker = salesTracker(nil, { saleRates = false })
    tracker:setSlowSellers(true)

    local copper, pricing, detail = tracker:itemValue(SILK)

    assert.are.equal(1000, copper)
    assert.are.equal("ah", pricing)
    assert.are.same({ source = "auctionator", ageDays = 0 }, detail)
  end)

  it("are unknown when the port raises an error, and the item is valued as before", function()
    local failing = {
      lookup = function()
        error("TSM changed shape")
      end,
    }
    local tracker = salesTracker(nil, { saleRates = failing })
    tracker:setSlowSellers(true)

    local detail = lootAndStop(tracker, { SILK })
    local silk = detailItem(detail, SILK)

    assert.are.equal(1000, silk.itemValue)
    assert.are.equal("ah", silk.pricing)
    assert.is_nil(silk.saleRate)
    assert.is_nil(silk.soldPerDay)
  end)

  it("are unknown when the port answers with no rate or no count", function()
    local answers = {
      [SILK] = { saleRate = "0.5", soldPerDay = -1 },
      [LINEN] = { saleRate = 917, soldPerDay = 0 / 0 },
      [CURIO] = { saleRate = -0.1, soldPerDay = math.huge },
    }
    local tracker = salesTracker(answers)

    for _, link in ipairs({ SILK, LINEN, CURIO }) do
      local _, _, detail = tracker:itemValue(link)
      assert.is_nil(detail.saleRate)
      assert.is_nil(detail.soldPerDay)
    end
  end)

  it("takes a sale rate of 0 and no sales as known", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0, soldPerDay = 0 } })

    local _, _, detail = tracker:itemValue(SILK)

    assert.are.equal(0, detail.saleRate)
    assert.are.equal(0, detail.soldPerDay)
  end)

  it("reads as unknown for a session stored before sale rates", function()
    local savedState = {
      history = {
        {
          character = "Farmer-Realm", startedAt = 0, stoppedAt = 60, activeTime = 60,
          rawGold = 0, lootedItemValue = 37, total = 37, gph = 2220, unreadableLines = 0,
          items = { [SILK] = { quantity = 1, itemValue = 37, pricing = "vendor" } },
        },
      },
    }
    local tracker = salesTracker(nil, { savedState = savedState })

    local silk = tracker:latestDetail().items[1]

    assert.are.equal("vendor", silk.pricing)
    assert.is_nil(silk.slowSeller)
    assert.is_nil(silk.saleRate)
    assert.is_nil(silk.soldPerDay)
  end)
end)

-- The slow-seller rule (#52): an opt-in setting under which a tradable
-- item that rarely sells takes its vendor value.
describe("the slow-seller rule", function()
  it("is off until turned on, with a threshold of 5%", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.01, soldPerDay = 0.2 } })

    local on, threshold = tracker:slowSellers()
    local copper, pricing = tracker:itemValue(SILK)

    assert.is_false(on)
    assert.are.equal(5, threshold)
    assert.are.equal(1000, copper)
    assert.are.equal("ah", pricing)
  end)

  it("values an item whose sale rate is below the threshold at its vendor value, marked slow seller", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.049, soldPerDay = 0.2 } })
    tracker:setSlowSellers(true)

    local detail = lootAndStop(tracker, { SILK })
    local silk = detailItem(detail, SILK)

    assert.are.equal(37, silk.itemValue)
    assert.are.equal("vendor", silk.pricing)
    assert.is_true(silk.slowSeller)
    assert.are.equal(0.049, silk.saleRate)
    assert.are.equal(0.2, silk.soldPerDay)
    assert.is_nil(silk.source)
    assert.are.equal(37, detail.lootedItemValue)
  end)

  it("leaves an item at or above the threshold at its AH value", function()
    local tracker = salesTracker({
      [SILK] = { saleRate = 0.05 },
      [CURIO] = { saleRate = 0.5 },
    })
    tracker:setSlowSellers(true)

    local silkCopper, silkPricing, silkDetail = tracker:itemValue(SILK)
    local _, _, curioDetail = tracker:itemValue(CURIO)

    assert.are.equal(1000, silkCopper)
    assert.are.equal("ah", silkPricing)
    assert.is_nil(silkDetail.slowSeller)
    assert.is_nil(curioDetail.slowSeller)
  end)

  it("follows the threshold the player sets", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.12 } })
    tracker:setSlowSellers(true)
    assert.are.equal(1000, (tracker:itemValue(SILK)))

    assert.is_true(tracker:setSlowSellers(true, 20))

    local copper, pricing, detail = tracker:itemValue(SILK)
    assert.are.equal(37, copper)
    assert.are.equal("vendor", pricing)
    assert.is_true(detail.slowSeller)
  end)

  it("changes nothing for an item of unknown sale rate, even with its sales per day known", function()
    local tracker = salesTracker({ [SILK] = { soldPerDay = 0.1 } })
    tracker:setSlowSellers(true, 99)

    local copper, pricing = tracker:itemValue(SILK)

    assert.are.equal(1000, copper)
    assert.are.equal("ah", pricing)
  end)

  it("lets an item rule win", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.01 } })
    tracker:setSlowSellers(true)
    tracker:setItemRule(4306, { kind = "fixed", copper = 5000 })

    local copper, pricing, detail = tracker:itemValue(SILK)

    assert.are.equal(5000, copper)
    assert.are.equal("fixed", pricing)
    assert.is_nil(detail.slowSeller)
    assert.are.equal(0.01, detail.saleRate)
  end)

  it("gives way to a stale AH value too", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.02 } }, { silkPrice = { copper = 1000, ageDays = 9 } })
    tracker:setSlowSellers(true)

    local copper, pricing, detail = tracker:itemValue(SILK)

    assert.are.equal(37, copper)
    assert.are.equal("vendor", pricing)
    assert.is_true(detail.slowSeller)
  end)

  it("keeps the AH value of a slow seller with no vendor value, as for stale prices", function()
    local tracker = salesTracker({ [CURIO] = { saleRate = 0.01 } })
    tracker:setSlowSellers(true)

    local copper, pricing, detail = tracker:itemValue(CURIO)

    assert.are.equal(800, copper)
    assert.are.equal("ah", pricing)
    assert.is_nil(detail.slowSeller)
  end)

  it("marks nothing for an item with no AH value, which takes its vendor value anyway", function()
    local tracker = salesTracker({ [LINEN] = { saleRate = 0.01 } })
    tracker:setSlowSellers(true)

    local copper, pricing, detail = tracker:itemValue(LINEN)

    assert.are.equal(13, copper)
    assert.are.equal("vendor", pricing)
    assert.is_nil(detail.slowSeller)
  end)

  it("re-values the current session at once when turned on or off", function()
    local tracker = salesTracker({ [SILK] = { saleRate = 0.01 } })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    assert.are.equal(2000, tracker:frameFigures().lootedItemValue)

    tracker:setSlowSellers(true)
    assert.are.equal(74, tracker:frameFigures().lootedItemValue)

    tracker:setSlowSellers(false)
    assert.are.equal(2000, tracker:frameFigures().lootedItemValue)
  end)

  it("keeps its threshold when turned off and on again", function()
    local tracker = salesTracker()
    tracker:setSlowSellers(true, 10)
    tracker:setSlowSellers(false)
    tracker:setSlowSellers(true)

    local on, threshold = tracker:slowSellers()

    assert.is_true(on)
    assert.are.equal(10, threshold)
  end)

  it("is kept in saved state", function()
    local savedState = {}
    salesTracker(nil, { savedState = savedState }):setSlowSellers(true, 2)

    local on, threshold = support.newTracker({ savedState = savedState }):slowSellers()

    assert.is_true(on)
    assert.are.equal(2, threshold)
  end)

  it("refuses a threshold that isn't a whole percent from 1 to 99", function()
    local tracker = salesTracker()
    for _, threshold in ipairs({ 0, 100, 2.5, "5", -1 }) do
      local ok, reason = tracker:setSlowSellers(true, threshold)
      assert.is_nil(ok)
      assert.is_string(reason)
    end
    local on, threshold = tracker:slowSellers()
    assert.is_false(on)
    assert.are.equal(5, threshold)
  end)
end)

-- How fast an item sells, as text (UI/Text.lua's ns.salesText calls it), and
-- a slow seller in the Priced column.
describe("sales as text", function()
  local SessionText = support.loadCore().SessionText

  it("reads sales per day and the sale rate", function()
    assert.are.equal("Sells 3.2/day · sale rate 12%", SessionText.salesText({ saleRate = 0.12, soldPerDay = 3.2 }))
    assert.are.equal("Sells 11960/day · sale rate 92%",
      SessionText.salesText({ saleRate = 0.917, soldPerDay = 11959.514 }))
  end)

  it("reads either alone when only it is known, and nil when neither is", function()
    assert.are.equal("Sells 0.4/day", SessionText.salesText({ soldPerDay = 0.4 }))
    assert.are.equal("Sale rate 5%", SessionText.salesText({ saleRate = 0.05 }))
    assert.is_nil(SessionText.salesText({}))
  end)

  it("reads very slow sales as less than the smallest step, and none as 0", function()
    assert.are.equal("Sells <0.1/day · sale rate <1%", SessionText.salesText({ saleRate = 0.004, soldPerDay = 0.02 }))
    assert.are.equal("Sells 0/day · sale rate 0%", SessionText.salesText({ saleRate = 0, soldPerDay = 0 }))
  end)

  it("names a slow seller in the Priced column", function()
    assert.are.equal("Slow seller", SessionText.pricedText("vendor", { slowSeller = true }, tostring))
    assert.are.equal("Vendor", SessionText.pricedText("vendor", { saleRate = 0.5 }, tostring))
  end)
end)
