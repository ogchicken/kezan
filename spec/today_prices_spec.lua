local support = require("spec.support.tracker")

local CRYSTAL = support.itemLink(12363, "Arcane Crystal", "ff1eff00")
local ROSECAP = support.itemLink(13467, "Mountain Silversage")
local SILK = support.itemLink(4306, "Silk Cloth")

local FACTS = {
  [CRYSTAL] = { itemID = 12363, quality = 2, soulbound = false, vendorValue = 0 },
  [ROSECAP] = { itemID = 13467, quality = 1, soulbound = false, vendorValue = 50 },
  [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
}

-- A tracker with the three items priced on the AH, seen today: Arcane
-- Crystal at 10000, Mountain Silversage at 1000, Silk Cloth at 100.
local function newTracker(options)
  options = options or {}
  local clock = support.fakeClock(0)
  local prices = support.fakePriceSource({
    [CRYSTAL] = { copper = 10000, ageDays = 0 },
    [ROSECAP] = { copper = 1000, ageDays = 0 },
    [SILK] = { copper = 100, ageDays = 0 },
  })
  local itemFacts = support.fakeItemFacts(options.facts or FACTS)
  local tracker = support.newTracker({
    clock = clock, priceSource = prices, itemFacts = itemFacts, savedState = options.savedState,
    character = options.character,
  })
  return tracker, clock, prices, itemFacts
end

-- Farms one hour in `zone` from `startedAt`, looting `coin` copper as one
-- line ("You loot 1 Gold") and each { link, quantity } of `loot`, and
-- stops. Returns the stopped session's key.
local function farm(tracker, clock, zone, startedAt, loot, coinLine)
  clock.set(startedAt)
  tracker:start(zone)
  if coinLine then
    tracker:chatLine("coin", coinLine)
  end
  for _, drop in ipairs(loot) do
    tracker:chatLine("loot", ("You receive loot: %sx%d"):format(drop[1], drop[2]))
  end
  clock.set(startedAt + 3600)
  return tracker:stop().key
end

-- A farm at today's prices (#75, idea 2): a stopped session's loot at
-- today's item values beside its values at stop.
describe("a stopped session at today's prices", function()
  it("values its items now beside their values at stop, raw gold the same", function()
    local tracker, clock, prices = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 2 }, { SILK, 10 } }, "You loot 1 Gold")
    prices.set(CRYSTAL, 5000, 0)

    local today = tracker:todayValues(key)

    -- Then: 10000 coin + 20000 + 1000; now: 10000 + 10000 + 1000.
    assert.are.equal(31000, today.thenTotal)
    assert.are.equal(21000, today.nowTotal)
    assert.are.equal(31000, today.thenGph)
    assert.are.equal(21000, today.nowGph)
    assert.are.equal(-10000 / 31000, today.change)
    assert.are.same({ link = CRYSTAL, thenValue = 20000, nowValue = 10000, change = -0.5 }, today.faller)
    assert.is_nil(today.riser)
    assert.are.equal(0, today.unknown)
  end)

  it("takes the values from stop of a re-priced session, not its values now", function()
    local tracker, clock, prices = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 2 } })
    prices.set(CRYSTAL, 8000, 0)
    tracker:reprice(key)
    prices.set(CRYSTAL, 6000, 0)

    local today = tracker:todayValues(key)

    assert.are.equal(20000, today.thenTotal)
    assert.are.equal(12000, today.nowTotal)
    assert.are.equal(-0.4, today.change)
  end)

  it("follows an item rule set since the session stopped", function()
    local tracker, clock = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 }, { SILK, 10 } })
    tracker:setItemRule(12363, { kind = "ignore" })

    local today = tracker:todayValues(key)

    assert.are.equal(1000, today.nowTotal)
    assert.are.same({ link = CRYSTAL, thenValue = 10000, nowValue = 0, change = -1 }, today.faller)
  end)

  it("follows a realised rule set since", function()
    local tracker, clock = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 } })
    tracker:setItemRule(12363, { kind = "realised", percent = 80 })

    assert.are.equal(8000, tracker:todayValues(key).nowTotal)
  end)

  it("values an item with no AH price now at its vendor value, or 0 without one", function()
    local tracker, clock, prices = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 }, { ROSECAP, 2 } })
    prices.set(CRYSTAL, nil)
    prices.set(ROSECAP, nil)

    local today = tracker:todayValues(key)

    -- Arcane Crystal has no vendor value: 0; Mountain Silversage 2 x 50.
    assert.are.equal(100, today.nowTotal)
    assert.are.equal(0, today.unknown)
  end)

  it("keeps an item whose facts are not loaded now at its value from stop, counted as unknown", function()
    local tracker, clock, _, itemFacts = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 }, { SILK, 10 } })
    itemFacts.load(CRYSTAL, nil)

    local today = tracker:todayValues(key)

    assert.are.equal(11000, today.nowTotal)
    assert.are.equal(0, today.change)
    assert.are.equal(1, today.unknown)
    assert.is_nil(today.faller)
  end)

  it("names as biggest faller the item that lost the session most, not the one that fell most in share", function()
    local tracker, clock, prices = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 }, { SILK, 10 }, { ROSECAP, 1 } })
    prices.set(CRYSTAL, 7000, 0) -- loses 3000, -30%
    prices.set(SILK, 10, 0) -- loses 900, -90%
    prices.set(ROSECAP, 1500, 0) -- gains 500

    local today = tracker:todayValues(key)

    assert.are.equal(CRYSTAL, today.faller.link)
    assert.are.equal(-0.3, today.faller.change)
    assert.are.same({ link = ROSECAP, thenValue = 1000, nowValue = 1500, change = 0.5 }, today.riser)
  end)

  it("has no change for a session that was worth nothing then", function()
    local tracker, clock = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, {})

    local today = tracker:todayValues(key)

    assert.are.equal(0, today.thenTotal)
    assert.is_nil(today.change)
  end)

  it("refuses a key no session has", function()
    local tracker = newTracker()
    local today, reason = tracker:todayValues("nobody|1|2")

    assert.is_nil(today)
    assert.is_string(reason)
  end)
end)

describe("the today line", function()
  local TodayValues = support.loadCore().TodayValues
  local function money(copper)
    return ("%dg"):format(math.floor(copper / 10000))
  end

  it("gives today's GPH, its change and the biggest faller", function()
    local line = TodayValues.line({
      nowGph = 380000, change = -0.38,
      faller = { link = CRYSTAL, thenValue = 1000, nowValue = 470, change = -0.53 },
    }, money)

    assert.are.equal("38g/h (-38%) · biggest faller: Arcane Crystal -53%", line)
  end)

  it("names the biggest riser when the total rose", function()
    local line = TodayValues.line({
      nowGph = 120000, change = 0.2,
      faller = { link = SILK, change = -0.1 },
      riser = { link = ROSECAP, change = 0.5 },
    }, money)

    assert.are.equal("12g/h (+20%) · biggest riser: Mountain Silversage +50%", line)
  end)

  it("names an item worth nothing then without a percent", function()
    local line = TodayValues.line({ nowGph = 10000, change = 0.5, riser = { link = SILK } }, money)

    assert.are.equal("1g/h (+50%) · biggest riser: Silk Cloth", line)
  end)

  it("is hidden when the total changed less than 1%, or was nothing then", function()
    assert.is_nil(TodayValues.line({ nowGph = 1, change = 0.009 }, money))
    assert.is_nil(TodayValues.line({ nowGph = 1, change = -0.0099 }, money))
    assert.is_nil(TodayValues.line({ nowGph = 1 }, money))
    assert.is_not_nil(TodayValues.line({ nowGph = 1, change = -0.01 }, money))
  end)
end)

describe("the zones at today's prices", function()
  it("give each zone's GPH at today's values, over its active time", function()
    local tracker, clock, prices = newTracker()
    farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 2 } })
    farm(tracker, clock, "Felwood", 10000, { { SILK, 10 } }, "You loot 1 Gold")
    farm(tracker, clock, "Winterspring", 20000, { { ROSECAP, 3 } })
    prices.set(CRYSTAL, 5000, 0)
    prices.set(ROSECAP, 2000, 0)

    local zones = tracker:zoneTodayValues()

    -- Felwood: 2 x 5000 + 10 x 100 + 10000 coin over 2 hours.
    assert.are.equal(21000, zones.Felwood.nowTotal)
    assert.are.equal(10500, zones.Felwood.todayGph)
    assert.are.same({ link = CRYSTAL, thenValue = 20000, nowValue = 10000, change = -0.5 }, zones.Felwood.faller)
    assert.is_nil(zones.Felwood.riser)
    assert.are.equal(6000, zones.Winterspring.todayGph)
    assert.are.same({ link = ROSECAP, thenValue = 3000, nowValue = 6000, change = 1 }, zones.Winterspring.riser)
  end)

  it("count a session's Reals at their value at stop while the value of a Real is unknown", function()
    local tracker, clock, prices = newTracker()
    local key = farm(tracker, clock, "Scholomance", 100, { { CRYSTAL, 1 } })
    -- Reals worth 3000 copper, kept with the session as at stop
    -- (Core/Currency.lua).
    local stored = tracker.saved.history[1]
    stored.realsValue = 3000
    stored.total = stored.total + 3000
    prices.set(CRYSTAL, 5000, 0)

    local today = tracker:todayValues(key)
    local zones = tracker:zoneTodayValues()

    assert.are.equal(13000, today.thenTotal)
    assert.are.equal(8000, today.nowTotal)
    assert.are.equal(8000, zones.Scholomance.nowTotal)
  end)

  it("count an item that has not loaded now at its values from stop", function()
    local tracker, clock, prices, itemFacts = newTracker()
    farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 }, { SILK, 10 } })
    prices.set(CRYSTAL, 12000, 0)
    farm(tracker, clock, "Felwood", 10000, { { CRYSTAL, 2 } })
    itemFacts.load(CRYSTAL, nil)
    prices.set(SILK, 50, 0)

    -- 10000 and 2 x 12000 as at stop, and 10 x 50.
    local zone = tracker:zoneTodayValues().Felwood
    assert.are.equal(34500, zone.nowTotal)
    assert.are.equal(SILK, zone.faller.link)
    assert.is_nil(zone.riser)
  end)

  it("add up an item over the zone's sessions for its faller and riser", function()
    local tracker, clock, prices = newTracker()
    farm(tracker, clock, "Felwood", 100, { { SILK, 50 } })
    farm(tracker, clock, "Felwood", 10000, { { SILK, 50 }, { CRYSTAL, 1 } })
    prices.set(SILK, 20, 0) -- 100 units lose 8000 together
    prices.set(CRYSTAL, 5000, 0) -- 1 unit loses 5000

    assert.are.equal(SILK, tracker:zoneTodayValues().Felwood.faller.link)
  end)

  it("count one character's sessions, or every character's, and key an unknown zone by false", function()
    local savedState = {}
    local tracker, clock = newTracker({ savedState = savedState })
    farm(tracker, clock, nil, 100, { { SILK, 36 } })
    local alt, altClock = newTracker({ savedState = savedState, character = "Alt-Realm" })
    farm(alt, altClock, "Felwood", 10000, { { SILK, 1 } })

    assert.are.equal(3600, tracker:zoneTodayValues("Farmer-Realm")[false].todayGph)
    assert.is_nil(tracker:zoneTodayValues("Farmer-Realm").Felwood)
    assert.are.equal(100, tracker:zoneTodayValues().Felwood.todayGph)
  end)

  it("are empty with no history", function()
    assert.are.same({}, newTracker():zoneTodayValues())
  end)
end)

describe("today's values valuer", function()
  local ns = support.loadCore()

  it("values each item once, whatever link of it is asked about", function()
    local asked = 0
    local valueNow = ns.TodayValues.valuer({
      itemFacts = support.fakeItemFacts(FACTS),
      priceSource = {
        ahValue = function()
          asked = asked + 1
          return 300, 0
        end,
      },
      priceSourceId = "auctionator",
    })

    assert.are.equal(300, valueNow(SILK))
    assert.are.equal(300, valueNow(support.itemLink(4306, "Silk Cloth", nil, 42)))
    assert.are.equal(1, asked)
  end)

  it("asks no sale rate unless the slow-seller rule needs it", function()
    local valueNow = ns.TodayValues.valuer({
      itemFacts = support.fakeItemFacts(FACTS),
      saleRates = { lookup = function() error("asked") end },
    })

    assert.are.equal(37, valueNow(SILK))
  end)
end)

-- Safe versus AH share (#75, idea 10).
describe("a session's haul", function()
  local ns = support.loadCore()
  local Haul = ns.Haul

  local function item(link, value, pricing, extra)
    local entry = { link = link, quantity = 1, value = value, pricing = pricing }
    for key, field in pairs(extra or {}) do
      entry[key] = field
    end
    return entry
  end

  it("is safe for coin and vendor values, and needs the AH for the rest", function()
    local haul = Haul.of({
      rawGold = 1000,
      items = {
        item(support.itemLink(1, "Vendor"), 10, "vendor"),
        item(support.itemLink(2, "Slow seller"), 20, "vendor", { slowSeller = true }),
        item(support.itemLink(3, "Ruled"), 40, "vendor", { rule = "vendor" }),
        item(support.itemLink(4, "AH"), 100, "ah"),
        item(support.itemLink(5, "Stale"), 200, "stale"),
        item(support.itemLink(6, "Fixed"), 400, "fixed", { rule = "fixed" }),
        item(support.itemLink(7, "Disenchant"), 800, "disenchant"),
        item(support.itemLink(8, "Ignored"), 0, "ignored"),
        item(support.itemLink(9, "Unpriced"), 0, "unpriced"),
        item(support.itemLink(10, "Realised"), 1600, "ah", { rule = "realised", rulePercent = 80 }),
        item(support.itemLink(11, "Realised grey"), 3200, "vendor", { rule = "realised", rulePercent = 50 }),
      },
    })

    assert.are.same({ haul = 7370, safe = 4270, ah = 3100 }, haul)
  end)

  it("gives the days to sell its slowest AH item at region rates, and names it", function()
    local haul = Haul.of({
      rawGold = 0,
      items = {
        item(SILK, 2000, "ah", { quantity = 20, soldPerDay = 40 }),
        item(CRYSTAL, 5000, "ah", { quantity = 6, soldPerDay = 2 }),
        item(ROSECAP, 50, "fixed", { quantity = 5, soldPerDay = 2.5 }),
      },
    })

    assert.are.equal(3, haul.days)
    assert.are.equal(CRYSTAL, haul.slowest)
  end)

  it("adds up an item's links for its days, and leaves out vendor values, disenchant values and no sales", function()
    local haul = Haul.of({
      rawGold = 0,
      items = {
        item(SILK, 1000, "ah", { quantity = 10, soldPerDay = 10 }),
        item(support.itemLink(4306, "Silk Cloth", nil, 30), 1000, "ah", { quantity = 10, soldPerDay = 10 }),
        item(ROSECAP, 50, "vendor", { quantity = 500, soldPerDay = 1 }),
        item(CRYSTAL, 5000, "disenchant", { soldPerDay = 0.01 }),
        item(support.itemLink(5, "Never sells"), 10, "ah", { soldPerDay = 0 }),
        item(support.itemLink(6, "Unknown"), 10, "stale"),
      },
    })

    assert.are.equal(2, haul.days)
    assert.are.equal(SILK, haul.slowest)
  end)

  it("gives no days without sale rates", function()
    local haul = Haul.of({ rawGold = 5, items = { item(SILK, 1000, "ah", { quantity = 10 }) } })

    assert.is_nil(haul.days)
    assert.is_nil(haul.slowest)
  end)

  it("reads as one line, the days only when known", function()
    local money = function(copper)
      return ("%dg"):format(copper)
    end

    assert.are.equal("Haul 120g: 46g safe (coin and vendor) · 74g needs the AH · about 3 days to sell at region"
      .. " rates (slowest: Runecloth)", Haul.line({ haul = 120, safe = 46, ah = 74, days = 2.6,
        slowest = support.itemLink(14047, "Runecloth") }, money))
    assert.is_nil(Haul.line({ haul = 0, safe = 0, ah = 0 }, money))
  end)

  it("leaves out the AH part of a haul that needs none of it", function()
    local money = function(copper)
      return ("%dg"):format(copper)
    end

    assert.are.equal("Haul 5g: 5g safe (coin and vendor)", Haul.line({ haul = 5, safe = 5, ah = 0 }, money))
  end)

  it("says days as whole days, and less than a day", function()
    assert.are.equal("less than a day", Haul.daysText(0.4))
    assert.are.equal("about 1 day", Haul.daysText(0.5))
    assert.are.equal("about 1 day", Haul.daysText(1.4))
    assert.are.equal("about 12 days", Haul.daysText(12))
  end)

  it("is worked out from a tracker's session detail, stopped or current, with TSM's sales", function()
    local saleRates = support.fakeSaleRates({ [SILK] = { saleRate = 0.5, soldPerDay = 4 } })
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts(FACTS),
      priceSource = support.fakePriceSource({ [SILK] = { copper = 100, ageDays = 0 } }),
      saleRates = saleRates,
    })
    tracker:start("Felwood")
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x10")

    local current = Haul.of(tracker:currentDetail())
    assert.are.same({ haul = 11000, safe = 10000, ah = 1000, days = 2.5, slowest = SILK }, current)
    assert.are.same(current, Haul.of(tracker:stop()))
  end)

  it("goes in the copied text, before the price settings", function()
    local text = ns.SessionText.of({
      character = "Farmer-Realm", startedAt = 0, activeTime = 3600, rawGold = 10000, lootedItemValue = 1000,
      total = 11000, gph = 11000, gphWithoutTop = 10000, unreadableLines = 0,
      items = { { link = SILK, quantity = 10, itemValue = 100, value = 1000, pricing = "ah", soldPerDay = 4 } },
      consumed = {}, spending = {},
    }, { priceSource = "none", sourceLabel = tostring, ahCut = 0, stalePrices = "use", timestamp = tostring })

    assert.truthy(text:find("\nHaul 1g 10s: 1g safe (coin and vendor) · 10s needs the AH · about 3 days to sell at"
      .. " region rates (slowest: Silk Cloth)\nPrice settings now:", 1, true))
  end)
end)

-- Your own price history (#75, idea 11).
describe("an item's price history", function()
  it("gives its value per unit at stop in each session that holds it, oldest first", function()
    local tracker, clock, prices = newTracker()
    farm(tracker, clock, "Felwood", 100, { { SILK, 10 } })
    prices.set(SILK, 80, 0)
    farm(tracker, clock, "Felwood", 10000, { { CRYSTAL, 1 } })
    farm(tracker, clock, "Felwood", 20000, { { SILK, 5 } })

    assert.are.same({
      { stoppedAt = 3700, value = 100, character = "Farmer-Realm", startZone = "Felwood" },
      { stoppedAt = 23600, value = 80, character = "Farmer-Realm", startZone = "Felwood" },
    }, tracker:priceHistory(4306))
    assert.are.same({}, tracker:priceHistory(13467))
  end)

  it("gives the latest 10", function()
    local tracker, clock, prices = newTracker()
    for n = 1, 12 do
      prices.set(SILK, n * 100, 0)
      farm(tracker, clock, "Felwood", n * 10000, { { SILK, 1 } })
    end

    local history = tracker:priceHistory(4306)
    assert.are.equal(10, #history)
    assert.are.equal(300, history[1].value)
    assert.are.equal(1200, history[10].value)
  end)

  it("keeps sessions stopped in the same second in the history's order", function()
    local tracker, clock, prices = newTracker()
    for n = 1, 4 do
      prices.set(SILK, n * 100, 0)
      farm(tracker, clock, "Felwood", 100, { { SILK, 1 } })
    end

    local values = {}
    for index, stop in ipairs(tracker:priceHistory(4306)) do
      values[index] = stop.value
    end
    assert.are.same({ 100, 200, 300, 400 }, values)
  end)

  it("takes a re-priced session's value at stop, and every character's sessions", function()
    local savedState = {}
    local tracker, clock, prices = newTracker({ savedState = savedState })
    local key = farm(tracker, clock, "Felwood", 100, { { SILK, 4 } })
    prices.set(SILK, 50, 0)
    tracker:reprice(key)
    local alt, altClock = newTracker({ savedState = savedState, character = "Alt-Realm" })
    farm(alt, altClock, "Felwood", 10000, { { SILK, 1 } })

    local history = tracker:priceHistory(4306)
    assert.are.same({ 100, 100 }, { history[1].value, history[2].value })
    assert.are.equal("Alt-Realm", history[2].character)
  end)

  it("follows the history as sessions stop and are deleted", function()
    local tracker, clock = newTracker()
    local first = farm(tracker, clock, "Felwood", 100, { { SILK, 1 } })
    assert.are.equal(1, #tracker:priceHistory(4306))

    farm(tracker, clock, "Felwood", 10000, { { SILK, 1 } })
    assert.are.equal(2, #tracker:priceHistory(4306))

    tracker:deleteSession(first)
    assert.are.equal(1, #tracker:priceHistory(4306))
  end)

  it("rounds a value per unit to the nearest copper", function()
    local tracker, clock, prices = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { SILK, 3 } })
    prices.set(SILK, 101, 0)
    tracker:reprice(key)
    -- stopValues hold 300 for 3: 100 a unit.
    farm(tracker, clock, "Felwood", 10000, { { SILK, 3 } })

    assert.are.same({ 100, 101 }, { tracker:priceHistory(4306)[1].value, tracker:priceHistory(4306)[2].value })
  end)

  it("averages a session's links of one item by their units, with its value at stop first", function()
    local ns = support.loadCore()
    local function link(itemID, bonus)
      return ("|cff1eff00|Hitem:%d::::::::60::::%s|h[Item]|h|r"):format(itemID, bonus)
    end
    local history = {
      { stoppedAt = 10, character = "A-R", startZone = "Z", items = {
        [link(4306, "1")] = { quantity = 1, itemValue = 100 },
        [link(4306, "2")] = { quantity = 3, itemValue = 200 },
        [link(14047, "")] = { quantity = 2, itemValue = 7 },
      } },
      { stoppedAt = 20, character = "A-R", startZone = "Z", repricedAt = 30,
        stopValues = { [4306] = { value = 90, quantity = 3 } },
        items = { [link(4306, "")] = { quantity = 3, itemValue = 500 } } },
    }

    local index = ns.LootIndex.new()
    for _, stored in ipairs(history) do
      ns.LootIndex.add(index, stored)
    end
    local values = ns.PriceHistory.of(index.byItem[4306], 4306)
    assert.are.same({ 175, 30 }, { values[1].value, values[2].value })
    values = ns.PriceHistory.of(index.byItem[14047], 14047)
    assert.are.same({ 7 }, { values[1].value, values[2] })
  end)

  it("reads as one line from its first value to its last, with 2 values or more", function()
    local ns = support.loadCore()
    local money = function(copper)
      return ("%dg"):format(copper)
    end

    assert.are.equal("Your values at stop (3 sessions): 18g to 14g (-22%)",
      ns.PriceHistory.line({ { value = 18 }, { value = 20 }, { value = 14 } }, money))
    assert.are.equal("Your values at stop (2 sessions): 0g to 14g",
      ns.PriceHistory.line({ { value = 0 }, { value = 14 } }, money))
    assert.is_nil(ns.PriceHistory.line({ { value = 18 } }, money))
    assert.is_nil(ns.PriceHistory.line({}, money))
  end)
end)

-- Sessions stored before #75 have none of its fields, and before earlier
-- milestones fewer still: they read all the same.
describe("today's prices, the haul and the price history of old sessions", function()
  local OLD = {
    character = "Farmer-Realm", startZone = "Felwood", startedAt = 100, stoppedAt = 3700, activeTime = 3600,
    rawGold = 500, lootedItemValue = 1000, total = 1500, gph = 1500, unreadableLines = 0,
    items = { [SILK] = { quantity = 10, itemValue = 100, pricing = "ah" } },
  }

  local function oldTracker()
    local stored = {}
    for key, value in pairs(OLD) do
      stored[key] = value
    end
    return newTracker({ savedState = { history = { stored } } })
  end

  it("read without stopValues, rulePercent, spending, kills or sales", function()
    local tracker, _, prices = oldTracker()
    prices.set(SILK, 50, 0)
    local key = tracker:history()[1].key

    local today = tracker:todayValues(key)
    assert.are.equal(1500, today.thenTotal)
    assert.are.equal(1000, today.nowTotal)
    assert.are.equal(1000, tracker:zoneTodayValues().Felwood.todayGph)
    assert.are.same({ { stoppedAt = 3700, value = 100, character = "Farmer-Realm", startZone = "Felwood" } },
      tracker:priceHistory(4306))
    assert.are.same({ haul = 1500, safe = 500, ah = 1000 }, support.loadCore().Haul.of(tracker:sessionDetail(key)))
  end)
end)

-- Re-pricing an item the client has not loaded: its facts are unknown, so
-- its value is too. It keeps the value it had, and the player is told.
describe("re-pricing items that have not loaded", function()
  it("keeps their stored values and pricing, and counts them", function()
    local tracker, clock, prices, itemFacts = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { CRYSTAL, 1 }, { SILK, 10 } })
    itemFacts.load(CRYSTAL, nil)
    prices.set(SILK, 200, 0)

    local detail, stillLoading = tracker:reprice(key)

    local items = support.itemsByLink(detail)
    assert.are.same({ quantity = 1, itemValue = 10000, pricing = "ah" }, items[CRYSTAL])
    assert.are.equal(200, items[SILK].itemValue)
    assert.are.equal(12000, detail.lootedItemValue)
    assert.are.equal(1, stillLoading)
  end)

  it("counts none when every item has loaded", function()
    local tracker, clock = newTracker()
    local key = farm(tracker, clock, "Felwood", 100, { { SILK, 10 } })

    local _, stillLoading = tracker:reprice(key)

    assert.are.equal(0, stillLoading)
  end)
end)

-- Milestone 3's re-pricing kept no values at stop (`stopValues`): a
-- session it re-priced has `repricedAt` and no `stopValues`, so its item
-- values are from its re-pricing, and its values at stop are unknown.
describe("a session re-priced before values at stop were kept", function()
  -- Farms a session and marks it re-priced as milestone 3 left it.
  local function repricedWithoutStopValues(tracker, clock, zone, startedAt, loot, coinLine)
    local key = farm(tracker, clock, zone, startedAt, loot, coinLine)
    for _, stored in ipairs(tracker.saved.history) do
      if stored.startedAt == startedAt then
        stored.repricedAt = startedAt + 7200
        stored.stopValues = nil
      end
    end
    return key
  end

  it("has no values then, and no today's-prices line", function()
    local tracker, clock, prices = newTracker()
    local key = repricedWithoutStopValues(tracker, clock, "Felwood", 100, { { CRYSTAL, 2 } })
    prices.set(CRYSTAL, 5000, 0)

    local today = tracker:todayValues(key)

    assert.is_nil(today.thenTotal)
    assert.is_nil(today.thenGph)
    assert.is_nil(today.change)
    assert.is_nil(today.faller)
    assert.is_nil(today.riser)
    assert.are.equal(10000, today.nowTotal)
    assert.is_nil(support.loadCore().TodayValues.line(today, tostring))
  end)

  it("counts in a zone's Today, so that it covers the sessions GPH does, but names no faller or riser", function()
    local tracker, clock, prices = newTracker()
    repricedWithoutStopValues(tracker, clock, "Felwood", 100, { { CRYSTAL, 2 } })
    farm(tracker, clock, "Felwood", 10000, { { SILK, 10 } })
    repricedWithoutStopValues(tracker, clock, "Winterspring", 20000, { { ROSECAP, 1 } })
    prices.set(CRYSTAL, 5000, 0)

    local zones = tracker:zoneTodayValues()

    -- The Crystals at 5000 each now, and the Silk's 1000, over two hours.
    assert.are.equal(11000, zones.Felwood.nowTotal)
    assert.are.equal(5500, zones.Felwood.todayGph)
    assert.is_nil(zones.Felwood.faller)
    assert.is_nil(zones.Felwood.riser)
    assert.is_not_nil(zones.Winterspring)
    assert.is_nil(zones.Winterspring.faller)
    assert.is_nil(zones.Winterspring.riser)
  end)

  it("is left out of the price history", function()
    local tracker, clock, prices = newTracker()
    repricedWithoutStopValues(tracker, clock, "Felwood", 100, { { SILK, 10 } })
    prices.set(SILK, 80, 0)
    farm(tracker, clock, "Felwood", 10000, { { SILK, 5 } })

    assert.are.same({ { stoppedAt = 13600, value = 80, character = "Farmer-Realm", startZone = "Felwood" } },
      tracker:priceHistory(4306))
  end)

  it("keeps no values at stop when re-priced again", function()
    local tracker, clock, prices = newTracker()
    local key = repricedWithoutStopValues(tracker, clock, "Felwood", 100, { { SILK, 10 } })
    prices.set(SILK, 80, 0)

    local detail = tracker:reprice(key)

    assert.is_nil(detail.stopValues)
    assert.is_nil(tracker:todayValues(key).thenTotal)
    assert.are.same({}, tracker:priceHistory(4306))
  end)
end)

describe("an item looted under several links at today's prices", function()
  it("keeps at its value from stop only the link that can't be valued now", function()
    local tracker, clock, prices, itemFacts = newTracker()
    -- Enchanted: another item key, the same item ID.
    local otherSilk = SILK:gsub("Hitem:4306:", "Hitem:4306:1:")
    clock.set(100)
    tracker:start("Felwood")
    tracker:chatLine("loot", ("You receive loot: %sx%d"):format(SILK, 10))
    -- Stored apart, as two entries of one item ID.
    clock.set(3700)
    local key = tracker:stop().key
    local stored = tracker.saved.history[1]
    stored.items[otherSilk] = { quantity = 5, itemValue = 100, pricing = "ah" }
    itemFacts.load(otherSilk, nil)
    prices.set(SILK, 300, 0)

    local today = tracker:todayValues(key)

    -- Then: 15 x 100; now: 10 x 300 + 5 x 100, the unloaded link kept.
    assert.are.equal(1500, today.thenTotal)
    assert.are.equal(3500, today.nowTotal)
    assert.are.equal(1, today.unknown)
  end)
end)
