local support = require("spec.support.tracker")
local ledgerSupport = require("spec.support.ledger")

local SILK = support.itemLink(4306, "Silk Cloth")
local MOUNT, RECIPE = 5655, 5774

local function newTracker()
  local clock = support.fakeClock(0)
  local tracker = support.newTracker({
    clock = clock,
    itemFacts = support.fakeItemFacts({ [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 } }),
    priceSource = support.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } }),
  })
  return tracker, clock
end

local function purchaseOf(detail, itemID)
  for _, purchase in ipairs(detail.purchases) do
    if purchase.itemID == itemID then
      return purchase
    end
  end
  return nil
end

describe("a session's purchases", function()
  it("are kept one by one, the largest first, beside the spending they are in", function()
    local tracker, clock = newTracker()
    tracker:start("Westfall")
    clock.set(60)
    tracker:spent("merchant", 5000, nil, RECIPE)
    tracker:spent("merchant", 800000, nil, MOUNT)
    tracker:spent("merchant", 20, nil, 159)
    tracker:spent("repair", 3000)

    local detail = tracker:currentDetail()
    assert.are.equal(808020, detail.spent)
    assert.are.same({
      { copper = 800000, itemID = MOUNT, at = 60 },
      { copper = 5000, itemID = RECIPE, at = 60 },
    }, detail.purchases)
  end)

  it("add up when more of one item is bought", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 500, nil, RECIPE)
    tracker:spent("merchant", 700, nil, RECIPE)
    tracker:spent("merchant", 900)
    tracker:spent("merchant", 900)

    local purchases = tracker:currentDetail().purchases
    assert.are.equal(3, #purchases)
    assert.are.equal(1200, purchases[1].copper)
  end)

  it("keep the largest only, and those left out besides", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 100, nil, 1)
    tracker:leaveOutPurchase(nil, tracker:currentDetail().purchases[1], true)
    for itemID = 2, 12 do
      tracker:spent("merchant", itemID * 100, nil, itemID)
    end

    local detail = tracker:currentDetail()
    assert.are.equal(9, #detail.purchases)
    assert.are.equal(500, detail.purchases[8].copper)
    assert.is_true(purchaseOf(detail, 1).leftOut)
  end)

  it("can be left out of the running session's costs, and put back", function()
    local tracker, clock = newTracker()
    tracker:start("Westfall")
    clock.set(1800)
    tracker:chatLine("loot", "You receive loot: " .. SILK .. ".")
    tracker:spent("merchant", 800000, nil, MOUNT)
    tracker:spent("merchant", 1000, nil, RECIPE)
    clock.set(3600)
    local mount = tracker:currentDetail().purchases[1]

    assert.is_true(tracker:leaveOutPurchase(nil, mount, true))
    assert.are.equal(1000, tracker:frameFigures().spent)
    assert.are.equal(-1000 + tracker:frameFigures().total, tracker:frameFigures().net)
    assert.are.same({ { category = "merchant", copper = 1000 } }, tracker:currentDetail().spending)
    assert.is_true(purchaseOf(tracker:currentDetail(), MOUNT).leftOut)
    for _, point in ipairs(tracker:sessionChart().points) do
      assert.is_true(point.gph > -100000)
    end

    assert.is_true(tracker:leaveOutPurchase(nil, mount, false))
    assert.are.equal(801000, tracker:frameFigures().spent)
  end)

  it("leave the chart of the times they were made at when one item's are left out", function()
    local tracker, clock = newTracker()
    tracker:start("Westfall")
    clock.set(300)
    tracker:spent("merchant", 100000, nil, MOUNT)
    clock.set(3000)
    tracker:spent("merchant", 100000, nil, MOUNT)
    clock.set(3600)

    tracker:leaveOutPurchase(nil, tracker:currentDetail().purchases[1], true)

    assert.are.equal(0, tracker:frameFigures().net)
    for _, point in ipairs(tracker:sessionChart().points) do
      assert.are.equal(0, point.gph)
    end
  end)

  it("are told apart by their cost when their item is unknown", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 5000)
    tracker:spent("merchant", 200)

    tracker:leaveOutPurchase(nil, tracker:currentDetail().purchases[2], true)

    assert.are.equal(5000, tracker:frameFigures().spent)
  end)

  it("can be left out of a stopped session, whose net figures and records follow", function()
    local tracker, clock = newTracker()
    tracker:start("Westfall")
    clock.set(1800)
    tracker:lootSources("none", {})
    for _ = 1, 20 do
      tracker:chatLine("loot", "You receive loot: " .. SILK .. ".")
    end
    tracker:spent("merchant", 800000, nil, MOUNT)
    clock.set(3600)
    local key = tracker:stop().key
    assert.are.equal(20 * 1000 - 800000, tracker:sessionDetail(key).net)

    assert.is_true(tracker:leaveOutPurchase(key, tracker:sessionDetail(key).purchases[1], true))
    local detail = tracker:sessionDetail(key)
    assert.are.equal(0, detail.spent)
    assert.are.equal(20 * 1000, detail.net)
    assert.are.equal(20 * 1000, detail.netGph)
    assert.are.same({}, detail.spending)

    assert.is_true(tracker:leaveOutPurchase(key, detail.purchases[1], false))
    assert.are.equal(20 * 1000 - 800000, tracker:sessionDetail(key).net)
  end)

  it("say of units used that a purchase of them was left out, as they still count 0", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 5000, nil, 4306)
    tracker:bought(SILK, 5)
    tracker:consumed(SILK, 2)
    assert.is_nil(tracker:currentDetail().consumed[1].purchaseLeftOut)

    tracker:leaveOutPurchase(nil, tracker:currentDetail().purchases[1], true)

    local detail = tracker:currentDetail()
    assert.is_true(detail.consumed[1].purchaseLeftOut)
    assert.are.same({ 2, 0 }, { detail.consumed[1].fromPurchase, detail.net })
    local stopped = tracker:stop()
    assert.is_true(stopped.consumed[1].purchaseLeftOut)
    tracker:leaveOutPurchase(stopped.key, stopped.purchases[1], false)
    assert.is_nil(tracker:sessionDetail(stopped.key).consumed[1].purchaseLeftOut)
  end)

  it("are left out of the dungeon run they were made in", function()
    local tracker = newTracker()
    tracker:start("Deadmines")
    tracker:placeSeen("party", 36, "Deadmines", 1)
    tracker:spent("merchant", 5000, nil, RECIPE)

    tracker:leaveOutPurchase(nil, tracker:currentDetail().purchases[1], true)

    local detail = tracker:currentDetail()
    assert.are.equal(0, detail.runs.list[1].spent)
    assert.are.equal(0, detail.spent)
  end)

  it("say when the purchase or the session is gone", function()
    local tracker = newTracker()
    local listed = { itemID = MOUNT, at = 0, copper = 5 }
    assert.are.same({ nil, "That session is not there any more." }, { tracker:leaveOutPurchase(nil, listed, true) })
    tracker:start("Westfall")
    local did, reason = tracker:leaveOutPurchase(nil, listed, true)
    assert.is_nil(did)
    assert.are.equal("That purchase is not there any more.", reason)
  end)

  it("have none in a session stored before they were kept", function()
    local tracker, clock = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 5000, nil, RECIPE)
    clock.set(3600)
    local key = tracker:stop().key
    for _, stored in ipairs(tracker.saved.history) do
      stored.purchases = nil
    end

    assert.are.same({}, tracker:sessionDetail(key).purchases)
    assert.are.equal(5000, tracker:sessionDetail(key).spent)
  end)
end)

describe("a purchase given back to the merchant", function()
  it("comes off the spending it was in", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 5000, nil, RECIPE)
    tracker:spent("merchant", 300, nil, 159)

    tracker:refunded(RECIPE, 5000)

    assert.are.equal(300, tracker:frameFigures().spent)
    assert.are.equal(1, #tracker:currentDetail().purchases)
  end)

  it("is the one that counts when another of the item was left out", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 5000, nil, RECIPE)
    tracker:leaveOutPurchase(nil, tracker:currentDetail().purchases[1], true)
    tracker:spent("merchant", 5000, nil, RECIPE)

    tracker:refunded(RECIPE, 5000)

    assert.are.equal(0, tracker:frameFigures().spent)
    assert.is_true(tracker:currentDetail().purchases[1].leftOut)
  end)

  it("changes nothing when the session didn't buy it", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:spent("merchant", 5000, nil, 159)

    tracker:refunded(RECIPE, 5000)
    tracker:refunded(nil, 5000)

    assert.are.equal(5000, tracker:frameFigures().spent)
  end)
end)

describe("money a merchant's click moved", function()
  local function merchantOpen()
    local context, clock = ledgerSupport.newMoneyContext()
    context:opened("merchant")
    return context, clock
  end

  it("is a purchase of the item clicked, at its price", function()
    local context = merchantOpen()
    context:buying(RECIPE, 5000)

    assert.are.same({ { category = "merchant", delta = -5000, itemID = RECIPE } }, context:categories(-5000))
  end)

  it("is no purchase of it at another price", function()
    local context = merchantOpen()
    context:buying(RECIPE, 5000)

    assert.are.same({ { category = "merchant", delta = -4000 } }, context:categories(-4000))
    assert.are.equal(RECIPE, context:categories(-5000)[1].itemID)
  end)

  it("is told apart when several purchases come as one change", function()
    local context = merchantOpen()
    context:buying(RECIPE, 5000)
    context:buying(159, 100)

    assert.are.same({
      { category = "merchant", delta = -5000, itemID = RECIPE },
      { category = "merchant", delta = -100, itemID = 159 },
    }, context:categories(-5100))
  end)

  it("takes back the sale of an item bought back, and the purchase of one given back", function()
    local context = merchantOpen()
    context:buyingBack(700)
    context:refunding(RECIPE, 5000)

    assert.are.same({ { category = "merchant", delta = -700, isBack = true } }, context:categories(-700))
    local back = context:categories(5000)
    assert.are.same({ { category = "merchant", delta = 5000, isBack = true, itemID = RECIPE } }, back)
  end)

  it("lapses, so that a click that bought nothing names no later purchase", function()
    local context, clock = merchantOpen()
    context:buying(RECIPE, 5000)
    clock.set(clock.now() + 3)

    assert.is_nil(context:categories(-5000)[1].itemID)
  end)
end)

describe("the ledger", function()
  local ME, TODAY = "Grimble-Stormreaver", "2026-12-10"

  it("lets a sale and its buyback cancel out", function()
    local ledger = ledgerSupport.newLedger()
    ledger:record(ME, "merchant", 700, TODAY)
    ledger:record(ME, "merchant", -700, TODAY, true)

    assert.are.same({ gained = 0, spent = 0, net = 0 }, ledgerSupport.byCategory(ledger:summary({})).merchant)
  end)

  it("lets a purchase and its refund cancel out", function()
    local ledger = ledgerSupport.newLedger()
    ledger:record(ME, "merchant", -5000, TODAY)
    ledger:record(ME, "merchant", 5000, TODAY, true)

    assert.are.same({ gained = 0, spent = 0, net = 0 }, ledgerSupport.byCategory(ledger:summary({})).merchant)
  end)

  it("counts what the day has no sale for, as when it was sold the day before", function()
    local ledger = ledgerSupport.newLedger()
    ledger:record(ME, "merchant", 200, TODAY)
    ledger:record(ME, "merchant", -700, TODAY, true)

    assert.are.same({ gained = 0, spent = 500, net = -500 }, ledgerSupport.byCategory(ledger:summary({})).merchant)
  end)
end)
