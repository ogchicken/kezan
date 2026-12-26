local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local LINEN = support.itemLink(2589, "Linen Cloth")
local POTION = support.itemLink(929, "Healing Potion")
local ARROW = support.itemLink(2512, "Rough Arrow")

local SILK_FACTS = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }
local LINEN_FACTS = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 }
local POTION_FACTS = { itemID = 929, quality = 1, soulbound = false, vendorValue = 30 }
local ARROW_FACTS = { itemID = 2512, quality = 1, soulbound = false, vendorValue = 1 }

-- A tracker whose clock starts at 0, with Silk Cloth at 1000 copper and a
-- Healing Potion at 200 copper on the AH, and Linen Cloth and Rough Arrows
-- at their vendor values. Returns it and its ports.
local function newTracker(options)
  options = options or {}
  return support.newTracker({
    clock = options.clock or support.fakeClock(0),
    itemFacts = support.fakeItemFacts({
      [SILK] = SILK_FACTS, [LINEN] = LINEN_FACTS, [POTION] = POTION_FACTS, [ARROW] = ARROW_FACTS,
    }),
    priceSource = support.fakePriceSource({
      [SILK] = { copper = 1000, ageDays = 0 },
      [POTION] = { copper = 200, ageDays = 0 },
    }),
    savedState = options.savedState,
  })
end

-- Spending (spec #37): purchases, repairs and flights paid while a
-- session runs.
describe("spending", function()
  it("adds up each category while the session runs", function()
    local tracker = newTracker()
    tracker:start()
    tracker:spent("merchant", 500)
    tracker:spent("repair", 1200)
    tracker:spent("repair", 300)
    tracker:spent("flight", 250)

    assert.are.equal(2250, tracker:frameFigures().spent)
    assert.are.same({
      { category = "repair", copper = 1500 },
      { category = "merchant", copper = 500 },
      { category = "flight", copper = 250 },
    }, tracker:stop().spending)
  end)

  it("is ignored with no session or a paused one", function()
    local tracker = newTracker()
    tracker:spent("repair", 1000)
    tracker:start()
    tracker:pause()
    tracker:spent("repair", 1000)
    tracker:resume()
    tracker:spent("repair", 10)

    assert.are.equal(10, tracker:frameFigures().spent)
  end)

  it("ignores every other money category, and amounts that aren't a positive whole number", function()
    local tracker = newTracker()
    tracker:start()
    for _, category in ipairs({ "loot", "auction", "mail", "quest", "trade", "training", "other", "bogus" }) do
      tracker:spent(category, 100)
    end
    for _, copper in ipairs({ 0, -100, 2.5, "100" }) do
      tracker:spent("merchant", copper)
    end

    assert.are.equal(0, tracker:frameFigures().spent)
    assert.are.same({}, tracker:stop().spending)
  end)

  it("is 0 with no session", function()
    local figures = newTracker():frameFigures()

    assert.are.equal(0, figures.spent)
    assert.are.equal(0, figures.consumedValue)
    assert.are.equal(0, figures.net)
    assert.are.equal(0, figures.netGph)
    assert.are.equal(0, figures.topDropValue)
    assert.are.equal(0, figures.gphWithoutTop)
  end)
end)

-- Consumables used (spec #37): valued like loot, kept per item.
describe("consumables used", function()
  it("are valued at their buying price and kept per item", function()
    local tracker = newTracker()
    tracker:start()
    tracker:consumed(POTION, 1)
    tracker:consumed(POTION, 2)
    tracker:consumed(ARROW, 200)

    assert.are.equal(800, tracker:frameFigures().consumedValue)
    local consumed = tracker:stop().consumed
    assert.are.same({ link = ARROW, quantity = 200, itemValue = 1, value = 200, pricing = "vendor" }, consumed[2])
    assert.are.same({
      link = POTION, quantity = 3, itemValue = 200, value = 600, pricing = "ah", source = "auctionator", ageDays = 0,
      buyingPrice = true,
    }, consumed[1])
  end)

  it("are valued by the item rules, and re-valued when a rule changes", function()
    local tracker = newTracker()
    tracker:setItemRule(929, { kind = "fixed", copper = 50 })
    tracker:start()
    tracker:consumed(POTION, 2)
    assert.are.equal(100, tracker:frameFigures().consumedValue)

    tracker:setItemRule(929, { kind = "ignore" })

    assert.are.equal(0, tracker:frameFigures().consumedValue)
    local potion = tracker:stop().consumed[1]
    assert.are.equal("ignored", potion.pricing)
    assert.are.equal(2, potion.quantity)
  end)

  it("are ignored with no session or a paused one", function()
    local tracker = newTracker()
    tracker:consumed(POTION, 1)
    tracker:start()
    tracker:pause()
    tracker:consumed(POTION, 1)

    assert.are.equal(0, tracker:frameFigures().consumedValue)
    assert.are.same({}, tracker:stop().consumed)
  end)

  it("never count as looted items", function()
    local tracker = newTracker()
    tracker:start()
    tracker:consumed(POTION, 1)

    local detail = tracker:stop()

    assert.are.equal(0, detail.lootedItemValue)
    assert.are.same({}, detail.items)
  end)
end)

-- Consumables bought from a merchant during the session: their cost is
-- spending, so using them is not counted again.
describe("consumables bought during the session", function()
  it("are not counted twice: 1000 arrows bought at 1c and shot cost 1000 copper, not 2000", function()
    local tracker = newTracker()
    tracker:start()
    tracker:spent("merchant", 1000)
    tracker:bought(ARROW, 1000)
    tracker:consumed(ARROW, 1000)

    local figures = tracker:frameFigures()
    assert.are.equal(1000, figures.spent)
    assert.are.equal(0, figures.consumedValue)
    assert.are.equal(-1000, figures.net)
  end)

  it("are used first, and only units beyond them are valued", function()
    local tracker = newTracker()
    tracker:start()
    tracker:bought(POTION, 2)
    tracker:consumed(POTION, 1)
    tracker:consumed(POTION, 3)
    tracker:consumed(POTION, 1)

    -- 2 of the 5 used were bought; 3 count at 200 copper.
    assert.are.equal(600, tracker:frameFigures().consumedValue)
  end)

  it("are still listed among the consumables used, with how many were bought", function()
    local tracker = newTracker()
    tracker:start()
    tracker:bought(ARROW, 150)
    tracker:consumed(ARROW, 200)

    local arrow = tracker:stop().consumed[1]

    assert.are.same({
      link = ARROW, quantity = 200, itemValue = 1, value = 50, pricing = "vendor", fromPurchase = 150,
    }, arrow)
  end)

  it("are kept per item ID, so a purchase of one item never covers another", function()
    local tracker = newTracker()
    tracker:start()
    tracker:bought(ARROW, 100)
    tracker:consumed(POTION, 1)

    assert.are.equal(200, tracker:frameFigures().consumedValue)
  end)

  it("are ignored with no session or a paused one, like spending", function()
    local tracker = newTracker()
    tracker:bought(POTION, 5)
    tracker:start()
    tracker:pause()
    tracker:bought(POTION, 5)
    tracker:resume()
    tracker:consumed(POTION, 1)

    assert.are.equal(200, tracker:frameFigures().consumedValue)
  end)

  it("ignore a quantity that isn't a positive whole number, or a link with no item ID", function()
    local tracker = newTracker()
    tracker:start()
    for _, quantity in ipairs({ 0, -3, 1.5, "3" }) do
      tracker:bought(POTION, quantity)
    end
    tracker:bought("not a link", 3)
    tracker:consumed(POTION, 1)

    assert.are.equal(200, tracker:frameFigures().consumedValue)
  end)

  it("last through a reload, kept with the session in saved state", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    tracker:bought(POTION, 1)

    local later = newTracker({ savedState = savedState })
    later:consumed(POTION, 2)

    assert.are.equal(200, later:frameFigures().consumedValue)
  end)

  it("are frozen at stop with the consumables used", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    tracker:bought(POTION, 1)
    tracker:consumed(POTION, 3)
    tracker:stop()

    local stored = savedState.history[1]
    assert.are.equal(1, stored.consumed[POTION].fromPurchase)
    assert.are.equal(400, stored.consumedValue)
    local detail = tracker:sessionDetail(tracker:history()[1].key)
    assert.are.equal(400, detail.consumed[1].value)
    assert.are.equal(1, detail.consumed[1].fromPurchase)
  end)
end)

-- Net gold and net GPH (spec #37).
describe("net gold", function()
  it("is the total less spending and consumables used, and net GPH is it per hour", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("coin", "You loot 50 Silver")
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    tracker:spent("repair", 1000)
    tracker:consumed(POTION, 1)
    clock.set(1800)

    local figures = tracker:frameFigures()

    assert.are.equal(7000, figures.total)
    assert.are.equal(1000, figures.spent)
    assert.are.equal(200, figures.consumedValue)
    assert.are.equal(5800, figures.net)
    assert.are.equal(14000, figures.gph)
    assert.are.equal(11600, figures.netGph)
  end)

  it("goes below 0 when a session costs more than it earns", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:spent("flight", 900)
    clock.set(3600)

    local figures = tracker:frameFigures()

    assert.are.equal(-900, figures.net)
    assert.are.equal(-900, figures.netGph)
  end)
end)

-- The top drop and GPH without it (spec #37).
describe("the top drop", function()
  it("is the most valuable single drop, whatever a pile of cheaper ones adds up to", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("coin", "You loot 1 Silver")
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    -- 100 Linen Cloth are worth more than the one Silk Cloth.
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x100")
    clock.set(1800)

    local figures = tracker:frameFigures()

    assert.are.equal(1000, figures.topDropValue)
    assert.are.equal(2400 * 2, figures.gph)
    assert.are.equal(1400 * 2, figures.gphWithoutTop)
    assert.are.equal(SILK, tracker:currentDetail().topDropLink)
  end)

  it("is one unit of an item that dropped more than once", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x3")
    clock.set(3600)

    local figures = tracker:frameFigures()

    assert.are.equal(1000, figures.topDropValue)
    assert.are.equal(2000, figures.gphWithoutTop)
  end)

  it("is 0 in a session with no items, and GPH without it is GPH", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("coin", "You loot 10 Silver")
    clock.set(3600)

    local figures = tracker:frameFigures()

    assert.are.equal(0, figures.topDropValue)
    assert.are.equal(1000, figures.gphWithoutTop)
    assert.are.equal(figures.gph, figures.gphWithoutTop)
  end)
end)

-- At stop the new figures, the spending and the consumables used are
-- frozen in the history like the rest.
describe("a stopped session's spending", function()
  it("is frozen at stop with its figures", function()
    local clock = support.fakeClock(0)
    local savedState = {}
    local tracker, ports = newTracker({ clock = clock, savedState = savedState })
    tracker:start("Tanaris")
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:spent("merchant", 100)
    tracker:consumed(POTION, 2)
    clock.set(3600)
    tracker:stop()

    ports.priceSources.auctionator.set(POTION, 999, 0)
    tracker:setItemRule(4306, { kind = "ignore" })
    local stored = savedState.history[1]
    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.are.same({ merchant = 100 }, stored.spending)
    assert.are.same({
      [POTION] = {
        quantity = 2, itemValue = 200, pricing = "ah", source = "auctionator", ageDays = 0, buyingPrice = true,
      },
    }, stored.consumed)
    for key, value in pairs({
      total = 1000, spent = 100, consumedValue = 400, net = 500, netGph = 500, topDropValue = 1000, gphWithoutTop = 0,
    }) do
      assert.are.equal(value, stored[key], key)
      assert.are.equal(value, detail[key], key)
    end
    assert.are.same({ { category = "merchant", copper = 100 } }, detail.spending)
    assert.are.equal(200, detail.consumed[1].itemValue)
    assert.are.equal(500, tracker:history()[1].netGph)
  end)
end)

-- Sessions stored before spec #37 have none of the new fields. Their
-- detail still reads: what can be worked out from what was kept is, and
-- what can't is nil, which the in-game layer shows as "—".
describe("a session stored before spending was counted", function()
  local OLD = {
    character = "Farmer-Realm",
    startZone = "Westfall",
    startedAt = 0,
    stoppedAt = 1800,
    activeTime = 1800,
    rawGold = 100,
    lootedItemValue = 1300,
    total = 1400,
    gph = 2800,
    unreadableLines = 0,
    items = {
      [SILK] = { quantity = 1, itemValue = 1000, pricing = "ah" },
      [LINEN] = { quantity = 30, itemValue = 10, pricing = "vendor" },
    },
  }

  local function oldTracker()
    return newTracker({ savedState = { history = { OLD } } })
  end

  it("gives no spending, consumables used, net or net GPH", function()
    local tracker = oldTracker()

    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.is_nil(detail.spent)
    assert.is_nil(detail.consumedValue)
    assert.is_nil(detail.net)
    assert.is_nil(detail.netGph)
    assert.are.same({}, detail.spending)
    assert.are.same({}, detail.consumed)
    assert.is_nil(tracker:history()[1].netGph)
  end)

  it("works out the top drop and GPH without it from its items", function()
    local tracker = oldTracker()

    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.are.equal(1000, detail.topDropValue)
    assert.are.equal(800, detail.gphWithoutTop)
  end)

  it("works them out again where the session kept a whole pile as its top drop", function()
    local kept = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600, rawGold = 100,
      lootedItemValue = 3000, total = 3100, gph = 3100, unreadableLines = 0, topDropValue = 3000, gphWithoutTop = 100,
      items = { [SILK] = { quantity = 3, itemValue = 1000, pricing = "ah" } },
    }
    local tracker = newTracker({ savedState = { history = { kept } } })

    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.are.same({ 1000, 2100 }, { detail.topDropValue, detail.gphWithoutTop })
  end)

  it("keeps the figures of a session whose items are gone", function()
    local kept = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600, rawGold = 100,
      lootedItemValue = 3000, total = 3100, gph = 3100, unreadableLines = 0, topDropValue = 3000, gphWithoutTop = 100,
      items = {},
    }
    local tracker = newTracker({ savedState = { history = { kept } } })

    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.are.same({ 3000, 100 }, { detail.topDropValue, detail.gphWithoutTop })
    assert.is_nil(detail.topDropLink)
  end)

  it("is left unchanged", function()
    local savedState = { history = { OLD } }
    local tracker = newTracker({ savedState = savedState })

    tracker:sessionDetail(tracker:history()[1].key)
    tracker:history()

    assert.is_nil(savedState.history[1].spending)
    assert.is_nil(savedState.history[1].topDropValue)
  end)
end)
