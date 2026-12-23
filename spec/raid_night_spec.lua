local support = require("spec.support.tracker")

local FLASK = support.itemLink(13510, "Flask of the Titans")
local POTION = support.itemLink(13446, "Major Healing Potion")
local ARROW = support.itemLink(2512, "Rough Arrow")
local CORE = support.itemLink(17010, "Fiery Core")

local FLASK_FACTS = { itemID = 13510, quality = 1, soulbound = false, vendorValue = 1500 }
local POTION_FACTS = { itemID = 13446, quality = 1, soulbound = false, vendorValue = 1000 }
local ARROW_FACTS = { itemID = 2512, quality = 1, soulbound = false, vendorValue = 1 }
local CORE_FACTS = { itemID = 17010, quality = 2, soulbound = false, vendorValue = 2000 }

local HOUR = 3600
local DAY = 24 * HOUR

-- Lucifron and Magmadar, as ENCOUNTER_START gives them: ID, name,
-- difficulty ID and group size.
local LUCIFRON = { 663, "Lucifron", 9, 40 }
local MAGMADAR = { 664, "Magmadar", 9, 40 }

-- A tracker whose clock starts at 0, with a flask at 30g, a potion at 2g
-- and a Fiery Core at 10g on the AH, arrows at their vendor value.
local function newTracker(options)
  options = options or {}
  local clock = options.clock or support.fakeClock(0)
  local tracker, ports = support.newTracker({
    clock = clock,
    itemFacts = support.fakeItemFacts({
      [FLASK] = FLASK_FACTS, [POTION] = POTION_FACTS, [ARROW] = ARROW_FACTS, [CORE] = CORE_FACTS,
    }),
    priceSource = support.fakePriceSource({
      [FLASK] = { copper = 300000, ageDays = 0 },
      [POTION] = { copper = 20000, ageDays = 0 },
      [CORE] = { copper = 100000, ageDays = 0 },
    }),
    saleRates = options.saleRates,
    savedState = options.savedState,
    character = options.character,
  })
  return tracker, ports, clock
end

local function pull(tracker, encounter)
  tracker:encounterStarted(encounter[1], encounter[2], encounter[3], encounter[4])
end

local function endPull(tracker, encounter, success)
  tracker:encounterEnded(encounter[1], encounter[2], encounter[3], encounter[4], success)
end

-- A raid night started at 0 in Molten Core.
local function raidNight(options)
  local tracker, ports, clock = newTracker(options)
  tracker:start("Molten Core", "raid", "Molten Core")
  return tracker, ports, clock
end

-- Raid nights (#49): pulls, deaths and where the costs went.
describe("a raid night", function()
  it("is a session started with the raid kind, which still counts loot", function()
    local tracker = raidNight()
    tracker:chatLine("loot", "You receive loot: " .. CORE)

    local detail = tracker:currentDetail()

    assert.are.equal("raid", detail.kind)
    assert.are.equal("Molten Core", detail.raid.instance)
    assert.are.equal(1, detail.items[1].quantity)
    assert.are.equal(100000, detail.lootedItemValue)
  end)

  it("is any session marked as one, and not one once unmarked", function()
    local tracker = newTracker()
    assert.is_nil(tracker:markRaidNight(true))
    tracker:start("Blackrock Mountain")

    assert.is_nil(tracker:currentDetail().raid)
    assert.is_true(tracker:markRaidNight(true))
    assert.are.equal("raid", tracker:currentDetail().kind)
    assert.is_nil(tracker:currentDetail().raid.instance)
    tracker:markRaidNight(false)
    assert.is_nil(tracker:currentDetail().kind)
    assert.is_nil(tracker:currentDetail().raid)
  end)

  it("takes the name of the first raid it enters when it doesn't know its instance", function()
    local tracker = newTracker()
    tracker:start("Blackrock Mountain", "raid")

    tracker:instanceEntered("raid", "Molten Core")
    tracker:instanceEntered("raid", "Onyxia's Lair")

    assert.are.equal("Molten Core", tracker:currentDetail().raid.instance)
  end)

  it("keeps its kind, instance, pulls and deaths at stop", function()
    local tracker, _, clock = raidNight()
    pull(tracker, LUCIFRON)
    tracker:died()
    clock.set(90)
    endPull(tracker, LUCIFRON, true)
    clock.set(HOUR)

    local stopped = tracker:stop()
    local detail = tracker:sessionDetail(tracker:history()[1].key)

    for _, shown in ipairs({ stopped, detail }) do
      assert.are.equal("raid", shown.kind)
      assert.are.equal(1, shown.deaths)
      assert.are.equal("Molten Core", shown.raid.instance)
      assert.are.equal(1, shown.raid.pulls)
      assert.are.equal(1, shown.raid.bossKills)
    end
  end)

  it("counts no deaths as 0, not unknown, live, at stop and in its week", function()
    local tracker, _, clock = raidNight()
    assert.are.equal(0, tracker:currentDetail().raid.deaths)
    pull(tracker, LUCIFRON)
    clock.set(90)
    endPull(tracker, LUCIFRON, true)
    clock.set(HOUR)

    local stopped = tracker:stop()

    assert.are.equal(0, stopped.deaths)
    assert.are.equal(0, stopped.raid.deaths)
    assert.are.equal(0, stopped.raid.betweenPulls.deaths)
    assert.are.equal(0, tracker:raidWeeks(nil, 7 * DAY)[1].deaths)
  end)

  it("reads no deaths stored on a night with pulls, stored before deaths started at 0, as 0", function()
    local savedState = {}
    local tracker, _, clock = raidNight({ savedState = savedState })
    pull(tracker, LUCIFRON)
    clock.set(90)
    endPull(tracker, LUCIFRON, true)
    clock.set(HOUR)
    tracker:stop()
    savedState.history[1].deaths = nil

    local later = newTracker({ savedState = savedState })

    assert.are.equal(0, later:sessionDetail(later:history()[1].key).raid.deaths)
  end)
end)

describe("pulls", function()
  it("keep each encounter, its start, duration and result: kill or wipe", function()
    local tracker, _, clock = raidNight()
    clock.set(100)
    pull(tracker, LUCIFRON)
    clock.set(250)
    endPull(tracker, LUCIFRON, false)
    clock.set(400)
    pull(tracker, LUCIFRON)
    clock.set(520)
    endPull(tracker, LUCIFRON, true)

    local raid = tracker:currentDetail().raid

    assert.are.equal(2, raid.pulls)
    assert.are.equal(1, raid.bossKills)
    assert.are.equal(1, raid.wipes)
    local first, second = raid.pullList[1], raid.pullList[2]
    assert.are.same({ 1, 663, "Lucifron", 9, 40, 100, 150, "wipe" }, {
      first.number, first.encounterID, first.name, first.difficultyID, first.groupSize, first.startedAt,
      first.duration, first.result,
    })
    assert.are.same({ 400, 120, "kill" }, { second.startedAt, second.duration, second.result })
  end)

  it("are recorded in any running session, so that one marked later keeps them", function()
    local tracker = newTracker()
    tracker:start("Molten Core")
    pull(tracker, LUCIFRON)
    endPull(tracker, LUCIFRON, true)

    tracker:markRaidNight(true, "Molten Core")

    assert.are.equal(1, tracker:currentDetail().raid.bossKills)
    tracker:stop()
    assert.are.equal(1, #tracker:history())
    assert.are.equal(1, tracker:sessionDetail(tracker:history()[1].key).raid.bossKills)
  end)

  it("are dropped at stop from a session that is not a raid night", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start("Blackrock Depths")
    pull(tracker, LUCIFRON)
    endPull(tracker, LUCIFRON, true)
    tracker:died()

    tracker:stop()

    assert.is_nil(savedState.history[1].pulls)
    assert.are.equal(1, savedState.history[1].deaths)
  end)

  it("treat what the game kept secret as unknown, and fill it in from the end", function()
    local tracker = raidNight()
    tracker:encounterStarted(nil, nil, nil, nil)
    tracker:encounterEnded(663, "Lucifron", 9, 40, nil)

    local pulled = tracker:currentDetail().raid.pullList[1]

    assert.are.same({ 663, "Lucifron", 9, 40 },
      { pulled.encounterID, pulled.name, pulled.difficultyID, pulled.groupSize })
    assert.is_nil(pulled.result)
  end)

  it("ignore fields that aren't what the game documents", function()
    local tracker = raidNight()
    tracker:encounterStarted("663", 12, {}, "40")

    local pulled = tracker:currentDetail().raid.pullList[1]

    assert.is_nil(pulled.encounterID)
    assert.is_nil(pulled.name)
    assert.is_nil(pulled.difficultyID)
    assert.is_nil(pulled.groupSize)
  end)

  it("show the pull running as running, with no duration yet", function()
    local tracker = raidNight()
    pull(tracker, LUCIFRON)

    local pulled = tracker:currentDetail().raid.pullList[1]

    assert.is_true(pulled.running)
    assert.is_nil(pulled.duration)
  end)

  it("end a pull whose end was never seen when the next starts, its result unknown", function()
    local tracker, _, clock = raidNight()
    pull(tracker, LUCIFRON)
    clock.set(60)
    pull(tracker, MAGMADAR)
    clock.set(200)
    endPull(tracker, MAGMADAR, true)

    local raid = tracker:currentDetail().raid

    assert.are.equal(2, raid.pulls)
    assert.are.same({ 60, nil }, { raid.pullList[1].duration, raid.pullList[1].result })
    assert.are.equal("kill", raid.pullList[2].result)
    assert.are.equal(1, raid.bossKills)
    assert.are.equal(0, raid.wipes)
  end)

  it("keep nothing for an end with no pull running, as when the session started mid-fight", function()
    local tracker = raidNight()
    endPull(tracker, LUCIFRON, true)

    assert.are.equal(0, tracker:currentDetail().raid.pulls)
  end)

  it("don't start while the session is paused, or with no session", function()
    local tracker = newTracker()
    pull(tracker, LUCIFRON)
    tracker:start("Molten Core", "raid")
    tracker:pause()
    pull(tracker, LUCIFRON)

    assert.are.equal(0, tracker:currentDetail().raid.pulls)
  end)

  it("end even while the session is paused", function()
    local tracker = raidNight()
    pull(tracker, LUCIFRON)
    tracker:pause()
    endPull(tracker, LUCIFRON, true)

    assert.are.equal(1, tracker:currentDetail().raid.bossKills)
  end)

  it("end at stop when still running, their result unknown", function()
    local tracker, _, clock = raidNight()
    pull(tracker, LUCIFRON)
    clock.set(30)

    local pulled = tracker:stop().raid.pullList[1]

    assert.are.same({ 30, nil }, { pulled.duration, pulled.result })
    assert.is_nil(pulled.running)
  end)

  it("end at the last save on a login, and carry on through a reload", function()
    local savedState = {}
    local tracker, _, clock = raidNight({ savedState = savedState })
    pull(tracker, LUCIFRON)
    clock.set(50)
    tracker:gameUnloading()
    clock.set(60)
    tracker:gameLoaded("reload")
    clock.set(100)
    endPull(tracker, LUCIFRON, true)
    assert.are.same({ 100, "kill" }, {
      tracker:currentDetail().raid.pullList[1].duration, tracker:currentDetail().raid.pullList[1].result,
    })

    pull(tracker, MAGMADAR)
    clock.set(150)
    tracker:gameUnloading()
    clock.set(5000)
    local later = support.newTracker({ clock = clock, savedState = savedState })
    later:gameLoaded("login")
    local pulled = later:currentDetail().raid.pullList[2]
    assert.are.same({ 50, nil }, { pulled.duration, pulled.result })
  end)

  it("add up per encounter, in the order first pulled", function()
    local tracker, _, clock = raidNight()
    pull(tracker, LUCIFRON)
    clock.set(100)
    endPull(tracker, LUCIFRON, false)
    pull(tracker, MAGMADAR)
    clock.set(200)
    endPull(tracker, MAGMADAR, true)
    pull(tracker, LUCIFRON)
    clock.set(260)
    endPull(tracker, LUCIFRON, true)

    local encounters = tracker:currentDetail().raid.encounters

    assert.are.equal(2, #encounters)
    assert.are.same({ "Lucifron", 2, 1, 1, 160 }, {
      encounters[1].name, encounters[1].pulls, encounters[1].kills, encounters[1].wipes, encounters[1].duration,
    })
    assert.are.same({ "Magmadar", 1, 1, 0 }, {
      encounters[2].name, encounters[2].pulls, encounters[2].kills, encounters[2].wipes,
    })
  end)

  it("are one encounter's by its name where the game left its ID out, and one group where it told nothing", function()
    for missing = 1, 2 do
      local tracker = raidNight()
      for number = 1, 2 do
        local encounter = { number ~= missing and LUCIFRON[1] or nil, LUCIFRON[2] }
        pull(tracker, encounter)
        endPull(tracker, encounter, number == 2)
        pull(tracker, {})
        endPull(tracker, {}, false)
      end
      local encounters = tracker:currentDetail().raid.encounters
      assert.are.equal(2, #encounters)
      assert.are.same({ LUCIFRON[1], "Lucifron", 2, 1, 1 }, {
        encounters[1].encounterID, encounters[1].name, encounters[1].pulls, encounters[1].kills, encounters[1].wipes,
      })
      assert.are.same({ nil, nil, 2 }, { encounters[2].encounterID, encounters[2].name, encounters[2].pulls })
    end
  end)
end)

describe("deaths", function()
  it("count under the pull running, or between pulls", function()
    local tracker = raidNight()
    tracker:died()
    pull(tracker, LUCIFRON)
    tracker:died()
    tracker:died()
    endPull(tracker, LUCIFRON, false)
    tracker:died()

    local raid = tracker:currentDetail().raid

    assert.are.equal(4, raid.deaths)
    assert.are.equal(2, raid.pullList[1].deaths)
    assert.are.equal(2, raid.encounters[1].deaths)
    assert.are.equal(2, raid.betweenPulls.deaths)
  end)

  it("count only while the session runs", function()
    local tracker = newTracker()
    tracker:died()
    tracker:start("Molten Core", "raid")
    tracker:pause()
    tracker:died()
    tracker:resume()
    tracker:died()

    assert.are.equal(1, tracker:currentDetail().deaths)
  end)
end)

describe("a raid night's costs", function()
  it("fall under the pull running when they happen, or between pulls", function()
    local tracker = raidNight()
    tracker:consumed(FLASK, 1)
    tracker:spent("merchant", 500)
    pull(tracker, LUCIFRON)
    tracker:consumed(POTION, 2)
    tracker:consumed(ARROW, 100)
    endPull(tracker, LUCIFRON, false)
    pull(tracker, LUCIFRON)
    tracker:consumed(POTION, 1)
    endPull(tracker, LUCIFRON, true)
    tracker:spent("repair", 7000)

    local detail = tracker:currentDetail()
    local raid = detail.raid

    assert.are.same({ 0, 2 * 20000 + 100, 2 * 20000 + 100 },
      { raid.pullList[1].spent, raid.pullList[1].consumedValue, raid.pullList[1].cost })
    assert.are.same({ 20000, 20000 }, { raid.pullList[2].consumedValue, raid.pullList[2].cost })
    assert.are.same({ POTION, 2, 40000 }, {
      raid.pullList[1].consumed[1].link, raid.pullList[1].consumed[1].quantity, raid.pullList[1].consumed[1].value,
    })
    assert.are.equal(60100, raid.encounters[1].cost)
    assert.are.same({ 7500, 7000, 300000, 307500 }, {
      raid.betweenPulls.spent, raid.betweenPulls.repairs, raid.betweenPulls.consumedValue, raid.betweenPulls.cost,
    })
    assert.are.equal(detail.spent + detail.consumedValue, raid.cost)
    assert.are.equal(raid.cost, raid.encounters[1].cost + raid.betweenPulls.cost)
  end)

  it("give a cost per boss over the bosses killed, and none with no kill", function()
    local tracker = raidNight()
    pull(tracker, LUCIFRON)
    tracker:consumed(POTION, 3)
    endPull(tracker, LUCIFRON, false)
    assert.is_nil(tracker:currentDetail().raid.costPerBoss)

    pull(tracker, LUCIFRON)
    endPull(tracker, LUCIFRON, true)
    pull(tracker, MAGMADAR)
    endPull(tracker, MAGMADAR, true)

    assert.are.equal(30000, tracker:currentDetail().raid.costPerBoss)
  end)

  it("count consumables bought during the session at 0 in the pull too", function()
    local tracker = raidNight()
    tracker:bought(POTION, 2)
    pull(tracker, LUCIFRON)
    tracker:consumed(POTION, 3)
    endPull(tracker, LUCIFRON, true)

    local pulled = tracker:currentDetail().raid.pullList[1]

    assert.are.equal(20000, pulled.consumedValue)
    assert.are.equal(2, pulled.consumed[1].fromPurchase)
  end)

  it("follow the session's item values, and stay frozen at stop", function()
    local tracker, ports = raidNight()
    pull(tracker, LUCIFRON)
    tracker:consumed(POTION, 1)
    endPull(tracker, LUCIFRON, true)
    ports.priceSources.auctionator.set(POTION, 30000, 0)
    tracker:refresh()
    assert.are.equal(30000, tracker:currentDetail().raid.pullList[1].consumedValue)

    tracker:stop()
    ports.priceSources.auctionator.set(POTION, 50000, 0)
    local key = tracker:history()[1].key
    assert.are.equal(30000, tracker:sessionDetail(key).raid.pullList[1].consumedValue)
    assert.are.equal(50000, tracker:reprice(key).raid.pullList[1].consumedValue)
  end)
end)

-- The buying price: what a consumable used costs to replace.
describe("consumables used", function()
  local function usedOnePotion(setup)
    local tracker, ports = newTracker({ saleRates = support.fakeSaleRates({ [POTION] = { saleRate = 0.01 } }) })
    if setup then
      setup(tracker, ports)
    end
    tracker:start()
    tracker:consumed(POTION, 1)
    return tracker, ports
  end

  it("are valued at their buying price by default: the AH value with no AH cut", function()
    local tracker = usedOnePotion(function(t)
      t:setAhCut(5)
    end)

    local used = tracker:currentDetail().consumed[1]

    assert.are.equal("buying", tracker:consumableValue())
    assert.are.same({ 20000, "ah", true }, { used.itemValue, used.pricing, used.buyingPrice })
  end)

  it("are valued at their selling price, net of the AH cut, as the player chooses", function()
    local tracker = usedOnePotion(function(t)
      t:setAhCut(5)
      t:setConsumableValue("selling")
    end)

    local used = tracker:currentDetail().consumed[1]

    assert.are.same({ 19000, "ah" }, { used.itemValue, used.pricing })
    assert.is_nil(used.buyingPrice)
  end)

  it("change value at once when the choice changes, and looted items keep the selling price", function()
    local tracker = usedOnePotion(function(t)
      t:setAhCut(5)
    end)
    tracker:chatLine("loot", "You receive loot: " .. POTION)
    assert.are.equal(20000, tracker:frameFigures().consumedValue)
    assert.are.equal(19000, tracker:frameFigures().lootedItemValue)

    assert.is_true(tracker:setConsumableValue("selling"))

    assert.are.equal(19000, tracker:frameFigures().consumedValue)
    assert.is_nil(tracker:setConsumableValue("cheapest"))
    assert.are.equal("selling", tracker:consumableValue())
  end)

  it("are never slow sellers at the buying price, and can be at the selling price", function()
    local tracker = usedOnePotion(function(t)
      t:setSlowSellers(true, 5)
    end)
    assert.are.same({ 20000, "ah" }, { tracker:currentDetail().consumed[1].itemValue,
      tracker:currentDetail().consumed[1].pricing })
    assert.are.equal(0.01, tracker:currentDetail().consumed[1].saleRate)

    tracker:setConsumableValue("selling")

    local used = tracker:currentDetail().consumed[1]
    assert.are.same({ 1000, "vendor", true }, { used.itemValue, used.pricing, used.slowSeller })
  end)

  it("take their item rule first at either price", function()
    local tracker = usedOnePotion(function(t)
      t:setItemRule(13446, { kind = "fixed", copper = 1234 })
    end)
    assert.are.same({ 1234, "fixed" }, { tracker:currentDetail().consumed[1].itemValue,
      tracker:currentDetail().consumed[1].pricing })

    tracker:setItemRule(13446, { kind = "vendor" })
    tracker:setConsumableValue("selling")
    assert.are.same({ 1000, "vendor" }, { tracker:currentDetail().consumed[1].itemValue,
      tracker:currentDetail().consumed[1].pricing })
  end)

  it("fall back to the vendor value at the buying price when there is no AH value", function()
    local tracker = newTracker()
    tracker:start()
    tracker:consumed(ARROW, 10)

    local used = tracker:currentDetail().consumed[1]
    assert.are.same({ 1, "vendor" }, { used.itemValue, used.pricing })
    assert.is_nil(used.buyingPrice)
  end)

  it("keep the values they had at stop when the choice changes, until re-priced", function()
    local tracker = usedOnePotion(function(t)
      t:setAhCut(15)
    end)
    tracker:stop()
    local key = tracker:history()[1].key

    tracker:setConsumableValue("selling")

    assert.are.equal(20000, tracker:sessionDetail(key).consumedValue)
    assert.are.equal(17000, tracker:reprice(key).consumedValue)
  end)
end)

-- The farming rate a raid night's cost is put in hours of.
describe("hours of farming", function()
  -- Stores a session of `character` that ran `hours` hours, stopping at
  -- `stoppedAt`, with `net` copper of net gold (raw gold, nothing spent),
  -- as a raid night when `kind` is "raid".
  local function store(savedState, character, stoppedAt, hours, net, kind)
    local clock = support.fakeClock(stoppedAt - hours * HOUR)
    local tracker = support.newTracker({ clock = clock, savedState = savedState, character = character })
    tracker:start("Somewhere", kind)
    tracker:chatLine("coin", ("You loot %d Copper"):format(net))
    clock.set(stoppedAt)
    tracker:stop()
  end

  it("is the character's net GPH over its other sessions of the last 30 days", function()
    local savedState = {}
    local now = 100 * DAY
    store(savedState, "Farmer-Realm", now - DAY, 2, 1000000)
    store(savedState, "Farmer-Realm", now - 10 * DAY, 3, 1900000)
    store(savedState, "Farmer-Realm", now - 31 * DAY, 1, 9900000) -- too old
    store(savedState, "Farmer-Realm", now - 2 * DAY, 1, 9900000, "raid") -- a raid night
    store(savedState, "Alt-Realm", now - DAY, 1, 9900000) -- another character
    local tracker = support.newTracker({ savedState = savedState })

    local rate = tracker:farmingRate("Farmer-Realm", now)

    assert.are.equal(580000, rate)
    assert.are.equal(1.5, support.loadCore().Raid.farmingHours(870000, rate))
  end)

  it("is nil with no farming in those 30 days, or none that made gold", function()
    local savedState = {}
    local tracker = support.newTracker({ savedState = savedState })
    assert.is_nil(tracker:farmingRate("Farmer-Realm", 100 * DAY))

    store(savedState, "Farmer-Realm", 90 * DAY, 1, 0)
    assert.is_nil(tracker:farmingRate("Farmer-Realm", 100 * DAY))
  end)

  it("leaves out sessions stored before spending was counted", function()
    local savedState = { history = { {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 50000, lootedItemValue = 0, total = 50000, gph = 50000, unreadableLines = 0, items = {},
    } } }
    local tracker = support.newTracker({ savedState = savedState })

    assert.is_nil(tracker:farmingRate("Farmer-Realm", 2 * HOUR))
  end)

  it("reads as hours and minutes", function()
    local ns = support.loadCore()

    assert.are.equal(4.2, math.floor(ns.Raid.farmingHours(4200000, 1000000) * 10 + 0.5) / 10)
    assert.are.equal("4h 12m", ns.Raid.hoursText(4.2))
    assert.are.equal("1m", ns.Raid.hoursText(0.01))
    assert.is_nil(ns.Raid.farmingHours(0, 1000000))
    assert.is_nil(ns.Raid.farmingHours(100, nil))
  end)
end)

describe("raid weeks", function()
  -- The weekly reset: Tuesday 15:00 UTC, 2026-12-15, as the game tells it.
  local NEXT_RESET = 1797346800

  local function storeNight(savedState, startedAt, options)
    options = options or {}
    local clock = support.fakeClock(startedAt)
    local tracker = support.newTracker({
      clock = clock, savedState = savedState, character = options.character,
      itemFacts = support.fakeItemFacts({ [POTION] = POTION_FACTS }),
      priceSource = support.fakePriceSource({ [POTION] = { copper = 20000, ageDays = 0 } }),
    })
    tracker:start("Molten Core", not options.ordinary and "raid" or nil, "Molten Core")
    tracker:consumed(POTION, options.potions or 1)
    tracker:spent("repair", options.repairs or 0)
    tracker:spent("merchant", options.bought or 0)
    tracker:encounterStarted(663, "Lucifron", 9, 40)
    tracker:died()
    tracker:encounterEnded(663, "Lucifron", 9, 40, true)
    clock.set(startedAt + 3 * HOUR)
    tracker:stop()
  end

  it("start at the weekly reset", function()
    local ns = support.loadCore()

    assert.are.equal(NEXT_RESET - 7 * DAY, ns.Raid.weekStart(NEXT_RESET - 1, NEXT_RESET))
    assert.are.equal(NEXT_RESET - 7 * DAY, ns.Raid.weekStart(NEXT_RESET - 7 * DAY, NEXT_RESET))
    assert.are.equal(NEXT_RESET - 14 * DAY, ns.Raid.weekStart(NEXT_RESET - 7 * DAY - 1, NEXT_RESET))
    assert.are.equal(NEXT_RESET, ns.Raid.weekStart(NEXT_RESET + 5, NEXT_RESET))
  end)

  it("group raid nights by the week they started in, across a reset, newest first", function()
    local savedState = {}
    local thisWeek = NEXT_RESET - 7 * DAY
    storeNight(savedState, thisWeek - HOUR, { potions = 1, repairs = 5000 }) -- the hour before the reset
    storeNight(savedState, thisWeek + HOUR, { potions = 2, repairs = 1000, bought = 300 })
    storeNight(savedState, thisWeek + 2 * DAY, { potions = 3 })
    storeNight(savedState, thisWeek + 3 * DAY, { ordinary = true }) -- not a raid night
    local tracker = support.newTracker({ savedState = savedState })

    local weeks = tracker:raidWeeks(nil, NEXT_RESET)

    assert.are.equal(2, #weeks)
    local week = weeks[1]
    assert.are.same({ thisWeek, 2, 2, 2, 0, 2 }, {
      week.weekStart, week.nights, week.pulls, week.bossKills, week.wipes, week.deaths,
    })
    assert.are.same({ 100000, 1000, 300, 101300 }, { week.consumedValue, week.repairs, week.otherSpending, week.cost })
    assert.are.same({ thisWeek + 2 * DAY, thisWeek + HOUR },
      { week.nightList[1].startedAt, week.nightList[2].startedAt })
    assert.are.same({ "Molten Core", 1, 1, 0, 60000 }, {
      week.nightList[1].instance, week.nightList[1].pulls, week.nightList[1].bossKills, week.nightList[1].wipes,
      week.nightList[1].cost,
    })
    assert.are.equal(week.nightList[1].key, tracker:history()[2].key)
    assert.are.same({ thisWeek - 7 * DAY, 1, 25000 }, { weeks[2].weekStart, weeks[2].nights, weeks[2].cost })
  end)

  it("are of one character, or of every character", function()
    local savedState = {}
    storeNight(savedState, NEXT_RESET - DAY)
    storeNight(savedState, NEXT_RESET - DAY + HOUR, { character = "Alt-Realm" })
    local tracker = support.newTracker({ savedState = savedState })

    assert.are.equal(1, tracker:raidWeeks("Alt-Realm", NEXT_RESET)[1].nights)
    assert.are.equal(2, tracker:raidWeeks(nil, NEXT_RESET)[1].nights)
    assert.are.same({}, tracker:raidWeeks("Nobody-Realm", NEXT_RESET))
  end)
end)

-- Enters the raid `name` from outside one, after a loading screen
-- elsewhere. Returns what auto-start did on entering.
local function enterRaid(tracker, name)
  tracker:instanceEntered("none", "Burning Steppes")
  return tracker:instanceEntered("raid", name or "Molten Core")
end

-- The opt-in auto-start: "Start a raid night when I enter a raid".
describe("auto-start", function()
  it("is off until turned on, and then starts a raid night on entering a raid", function()
    local tracker = newTracker()
    assert.is_false(tracker:raidAutoStart())
    assert.is_nil(tracker:instanceEntered("raid", "Molten Core"))
    assert.is_nil(tracker:currentSession())

    tracker:setRaidAutoStart(true)
    assert.are.equal("started", enterRaid(tracker))

    local detail = tracker:currentDetail()
    assert.are.same({ "running", "raid", "Molten Core", "Molten Core" },
      { detail.state, detail.kind, detail.startZone, detail.raid.instance })
  end)

  it("pauses the raid night on leaving the raid, and resumes it on coming back", function()
    local tracker, _, clock = newTracker()
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    clock.set(100)

    assert.are.equal("paused", tracker:instanceEntered("none", "Burning Steppes"))
    assert.are.equal("paused", tracker:currentSession().state)
    clock.set(400)
    assert.is_nil(tracker:instanceEntered("none", "Searing Gorge"))
    assert.are.equal("resumed", tracker:instanceEntered("raid", "Molten Core"))
    clock.set(500)

    assert.are.equal("running", tracker:currentSession().state)
    assert.are.equal(200, tracker:frameFigures().activeTime)
  end)

  it("does nothing where the instance can't be read, and pauses nothing after it, but ends a pull", function()
    local tracker, _, clock = newTracker()
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    clock.set(100)
    tracker:encounterStarted(663, "Lucifron", 9, 40)

    clock.set(200)
    assert.is_nil(tracker:instanceEntered(nil, nil))
    assert.are.equal("running", tracker:currentSession().state)
    -- Where the player was is unknown, so leaving pauses nothing; the
    -- pull still open ends there.
    clock.set(300)
    assert.is_nil(tracker:instanceEntered("none", "Burning Steppes"))
    assert.are.equal("running", tracker:currentSession().state)
    assert.are.equal(300, tracker:currentSession().pulls[1].endedAt)
  end)

  it("keeps a pull open through a reload outside a raid, its end still to come", function()
    local tracker, ports, clock = newTracker()
    tracker:start("Blackrock Depths", "raid")
    clock.set(100)
    tracker:encounterStarted(227, "High Interrogator Gerstahn", 1, 5)
    clock.set(150)
    tracker:gameUnloading()

    local later = newTracker({ clock = clock, savedState = ports.savedState })
    later:gameLoaded("reload")
    later:instanceEntered("party", "Blackrock Depths")
    clock.set(200)
    later:encounterEnded(227, "High Interrogator Gerstahn", 1, 5, true)

    local ended = later:currentSession().pulls[1]
    assert.are.same({ 200, "kill" }, { ended.endedAt, ended.result })
  end)

  it("never resumes a raid night the player paused, and says that nothing counts", function()
    local tracker = newTracker()
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    tracker:instanceEntered("none", "Burning Steppes")
    tracker:resume()
    tracker:pause()

    assert.are.equal("uncounted", tracker:instanceEntered("raid", "Molten Core"))
    assert.are.equal("paused", tracker:currentSession().state)
  end)

  it("leaves an ordinary session alone, and says so, when another is set aside already", function()
    local tracker = newTracker()
    tracker:setRaidAutoStart(true)
    tracker:start("Felwood")
    tracker:aside()
    tracker:start("Burning Steppes")

    assert.are.equal("busy", enterRaid(tracker))
    assert.is_nil(tracker:instanceEntered("none", "Burning Steppes"))
    assert.are.same({ "running" }, { tracker:currentSession().state })
    assert.is_nil(tracker:currentDetail().kind)
  end)

  it("doesn't pause on a reload outside a raid, where it can't tell the player left one", function()
    local tracker = newTracker()
    tracker:setRaidAutoStart(true)
    tracker:start("Molten Core", "raid", "Molten Core")

    assert.is_nil(tracker:instanceEntered("none", "Burning Steppes"))
    assert.are.equal("running", tracker:currentSession().state)
  end)

  it("starts nothing on the first loading screen after a login or reload, even inside a raid", function()
    local tracker = newTracker()
    tracker:setRaidAutoStart(true)

    assert.is_nil(tracker:instanceEntered("raid", "Molten Core"))
    assert.is_nil(tracker:currentSession())
  end)

  it("doesn't start again in the raid where the player stopped or discarded one, until they leave it", function()
    local savedState = {}
    local tracker, _, clock = newTracker({ savedState = savedState })
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    clock.set(100)
    tracker:stop()

    assert.is_nil(tracker:instanceEntered("raid", "Molten Core"))
    local reloaded = newTracker({ savedState = savedState, clock = clock })
    assert.is_nil(reloaded:instanceEntered("raid", "Molten Core"))
    assert.is_nil(reloaded:currentSession())
    assert.are.equal("started", enterRaid(reloaded))
    reloaded:discard()
    assert.is_nil(reloaded:instanceEntered("raid", "Molten Core"))
    assert.is_nil(reloaded:currentSession())
  end)

  it("stops a night paused more than 12 hours ago and starts a new one", function()
    local tracker, _, clock = newTracker()
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    clock.set(HOUR)
    tracker:instanceEntered("none", "Burning Steppes")
    clock.set(HOUR + 12 * HOUR + 1)

    local did, stopped = tracker:instanceEntered("raid", "Molten Core")
    assert.are.equal("restarted", did)

    assert.are.equal(1, #tracker:history())
    -- The stopped night, so that the records it beat can be said.
    assert.are.equal(tracker:history()[1].key, stopped.key)
    assert.are.equal("raid", tracker:sessionDetail(tracker:history()[1].key).kind)
    assert.are.equal(HOUR, tracker:history()[1].activeTime)
    local current = tracker:currentSession()
    assert.are.same({ "running", "raid", HOUR + 12 * HOUR + 1 }, { current.state, current.kind, current.startedAt })
  end)

  it("resumes a night paused within 12 hours only in the same raid week", function()
    local nextReset = 10 * DAY
    local tracker, _, clock = newTracker({ clock = support.fakeClock(nextReset - 2 * HOUR) })
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    clock.set(nextReset - HOUR)
    tracker:instanceEntered("none", "Burning Steppes", nextReset)
    clock.set(nextReset + HOUR)

    assert.are.equal("restarted", tracker:instanceEntered("raid", "Molten Core", nextReset + 7 * DAY))
    assert.are.equal(1, #tracker:history())
  end)

  it("resumes a night paused within 12 hours only in the same raid", function()
    local tracker, _, clock = newTracker()
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    clock.set(HOUR)
    tracker:instanceEntered("none", "Burning Steppes")
    clock.set(2 * HOUR)

    assert.are.equal("restarted", tracker:instanceEntered("raid", "Onyxia's Lair"))
    assert.are.equal("Onyxia's Lair", tracker:currentDetail().raid.instance)
    assert.are.equal("Molten Core", tracker:sessionDetail(tracker:history()[1].key).raid.instance)
  end)

  it("ends the pull running on leaving the raid, its result unknown, auto-start on or off", function()
    for _, on in ipairs({ true, false }) do
      local tracker, _, clock = newTracker()
      tracker:setRaidAutoStart(on)
      tracker:instanceEntered("none", "Burning Steppes")
      tracker:start("Molten Core", "raid", "Molten Core")
      tracker:instanceEntered("raid", "Molten Core")
      pull(tracker, LUCIFRON)
      clock.set(60)

      tracker:instanceEntered("none", "Burning Steppes")
      clock.set(120)

      local pulled = tracker:currentDetail().raid.pullList[1]
      assert.are.same({ 60, 60 }, { pulled.endedAt, pulled.duration })
      assert.is_nil(pulled.result)
      assert.is_nil(pulled.running)
    end
  end)

  it("counts spending while the night is paused on leaving the raid, between pulls, for 12 hours", function()
    local tracker, _, clock = newTracker()
    tracker:setRaidAutoStart(true)
    enterRaid(tracker)
    pull(tracker, LUCIFRON)
    clock.set(HOUR)
    tracker:instanceEntered("none", "Burning Steppes")

    tracker:spent("repair", 5000)
    tracker:bought(POTION, 2)
    tracker:spent("merchant", 4000)
    clock.set(HOUR + 12 * HOUR + 1)
    tracker:spent("repair", 9000)

    local detail = tracker:currentDetail()
    assert.are.same({ 9000, 9000, 5000 }, { detail.spent, detail.raid.betweenPulls.spent,
      detail.raid.betweenPulls.repairs })
    assert.are.equal(0, detail.raid.pullList[1].spent)
    assert.are.same({ [13446] = 2 }, tracker:currentSession().bought)
  end)

  it("counts no spending while the player paused the night", function()
    local tracker = raidNight()
    tracker:pause()

    tracker:spent("repair", 5000)

    assert.are.equal(0, tracker:currentDetail().spent)
  end)

  it("is kept in saved state", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:setRaidAutoStart(true)

    assert.is_true(newTracker({ savedState = savedState }):raidAutoStart())
    tracker:setRaidAutoStart(false)
    assert.is_nil(savedState.raidAutoStart)
  end)
end)

-- Sessions stored before raid nights have none of their fields.
describe("a session stored before raid nights", function()
  local function oldHistory()
    return { history = { {
      character = "Farmer-Realm", startZone = "Molten Core", startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 50000, lootedItemValue = 0, total = 50000, gph = 50000, unreadableLines = 0, items = {},
      spent = 1000, consumedValue = 20000, net = 29000, netGph = 29000, topDropValue = 0, gphWithoutTop = 50000,
      consumed = { [POTION] = { quantity = 1, itemValue = 20000, pricing = "ah" } },
      spending = { repair = 1000 },
    } } }
  end

  it("is an ordinary session, out of the raid weeks", function()
    local tracker = newTracker({ savedState = oldHistory() })
    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.is_nil(detail.kind)
    assert.is_nil(detail.deaths)
    assert.is_nil(detail.raid)
    assert.are.same({}, tracker:raidWeeks(nil, 7 * DAY))
    assert.are.equal(29000, tracker:farmingRate("Farmer-Realm", 2 * HOUR))
  end)

  it("can be marked as a raid night, all its costs between pulls", function()
    local tracker = newTracker({ savedState = oldHistory() })
    local key = tracker:history()[1].key

    assert.is_true(tracker:markStoredRaidNight(key, true))

    local raid = tracker:sessionDetail(key).raid
    -- Its deaths were never counted: unknown, not 0.
    assert.are.same({ 0, "Molten Core" }, { raid.pulls, tracker:raidWeeks(nil, 7 * DAY)[1].nightList[1].instance })
    assert.is_nil(raid.deaths)
    assert.is_nil(raid.betweenPulls.deaths)
    assert.is_nil(tracker:raidWeeks(nil, 7 * DAY)[1].deaths)
    assert.are.same({ 1000, 1000, 20000, 21000 }, {
      raid.betweenPulls.spent, raid.betweenPulls.repairs, raid.betweenPulls.consumedValue, raid.cost,
    })
    assert.are.equal(key, tracker:history()[1].key)
    assert.is_nil(tracker:markStoredRaidNight("nope", true))
    tracker:markStoredRaidNight(key, false)
    assert.is_nil(tracker:sessionDetail(key).raid)
  end)

  it("has its costs unknown when marked, if stored before spending was counted", function()
    local savedState = oldHistory()
    local stored = savedState.history[1]
    stored.spent, stored.consumedValue, stored.net, stored.netGph, stored.spending = nil, nil, nil, nil, nil
    stored.consumed = nil
    local tracker = newTracker({ savedState = savedState })
    local key = tracker:history()[1].key
    tracker:markStoredRaidNight(key, true)

    local raid = tracker:sessionDetail(key).raid
    local week = tracker:raidWeeks(nil, 7 * DAY)[1]

    assert.is_nil(raid.cost)
    assert.is_nil(raid.betweenPulls.cost)
    assert.are.same({ 1, 0 }, { week.nights, week.pulls })
    assert.is_nil(week.cost)
    assert.is_nil(week.nightList[1].repairs)
    local text = support.loadCore().SessionText.of(tracker:sessionDetail(key), {
      priceSource = "none", sourceLabel = tostring, ahCut = 0, stalePrices = "use", timestamp = tostring,
    })
    assert.truthy(text:find("deaths unknown\n", 1, true))
    assert.truthy(text:find("Between pulls: cost unknown\n", 1, true))
  end)

  it("re-prices, its consumables used at the buying price", function()
    local tracker = newTracker({ savedState = oldHistory() })
    tracker:setAhCut(5)

    local repriced = tracker:reprice(tracker:history()[1].key)

    assert.are.equal(20000, repriced.consumedValue)
    assert.is_true(repriced.consumed[1].buyingPrice)
  end)
end)
