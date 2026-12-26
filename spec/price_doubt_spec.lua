local support = require("spec.support.tracker")

local CLOTH = support.itemLink(2589, "Linen Cloth")
local LOTUS = support.itemLink(13468, "Black Lotus")
local ORE = support.itemLink(2770, "Copper Ore")
local EGG = support.itemLink(8485, "Cat Carrier")

local FACTS = {
  [CLOTH] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 },
  [LOTUS] = { itemID = 13468, quality = 2, soulbound = false, vendorValue = 1000 },
  [ORE] = { itemID = 2770, quality = 1, soulbound = false, vendorValue = 5 },
  [EGG] = { itemID = 8485, quality = 1, soulbound = false },
}
local GOLD = 10000

-- A tracker on Westfall's prices, and a game that farms with it.
local function newGame(prices, savedState)
  local at = 0
  local clock = support.fakeClock(0)
  local game = { prices = prices }
  local source = { ahValue = function(link)
    return game.prices[link], game.age or 0
  end, label = "Auctionator" }
  local ports
  game.tracker, ports = support.newTracker({
    clock = clock, itemFacts = support.fakeItemFacts(FACTS), priceSource = source, savedState = savedState,
  })
  game.saved = ports.savedState
  function game.farm(zone, loot, seconds)
    game.tracker:start(zone or "Westfall")
    for link, quantity in pairs(loot) do
      game.tracker:chatLine("loot", "You receive loot: " .. link .. "x" .. quantity)
    end
    at = at + (seconds or 3600)
    clock.set(at)
  end
  function game.pass(seconds)
    at = at + seconds
    clock.set(at)
  end
  function game.stop()
    return game.tracker:stop()
  end
  function game.session(zone, loot, seconds)
    game.farm(zone, loot, seconds)
    return game.stop()
  end
  return game
end

-- The plain function: whether an AH value is doubtful, and why.
describe("an AH value", function()
  local PriceDoubt = support.loadCore().PriceDoubt

  it("is doubtful far above every value the item had in earlier sessions", function()
    local earlier = { highest = 2 * GOLD, count = 2 }
    assert.are.equal("earlier", PriceDoubt.reason(20 * GOLD + 1, 13, earlier))
    assert.is_nil(PriceDoubt.reason(20 * GOLD, 13, earlier))
  end)

  it("is not judged by one earlier value alone, nor for a few silver", function()
    assert.is_nil(PriceDoubt.reason(9 * GOLD, 13, { highest = 100, count = 1 }))
    assert.is_nil(PriceDoubt.reason(9999, 13, { highest = 10, count = 5 }))
  end)

  it("is doubtful at thousands of times the vendor value, with nothing else to go by", function()
    assert.are.equal("vendor", PriceDoubt.reason(1000 * GOLD, 13, nil))
    assert.is_nil(PriceDoubt.reason(9 * GOLD, 1, nil))
  end)

  it("is true of things that are rare: a Black Lotus, a recipe, a pet, an item no merchant buys", function()
    assert.is_nil(PriceDoubt.reason(120 * GOLD, 1000, nil))
    assert.is_nil(PriceDoubt.reason(50 * GOLD, 500, nil))
    assert.is_nil(PriceDoubt.reason(400 * GOLD, 1000, nil))
    assert.is_nil(PriceDoubt.reason(5000 * GOLD, nil, nil))
    assert.is_nil(PriceDoubt.reason(5000 * GOLD, 0, {}))
  end)

  it("goes by a price the player accepted, whatever the vendor value", function()
    assert.is_nil(PriceDoubt.reason(1000 * GOLD, 13, { accepted = 1000 * GOLD }))
    assert.are.equal("earlier", PriceDoubt.reason(1000 * GOLD, 13, { accepted = 50 * GOLD, highest = 9, count = 9 }))
  end)
end)

describe("a session with a doubtful price", function()
  it("keeps the value, and names the item to check", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD, [LOTUS] = 100 * GOLD })
    game.farm("Westfall", { [CLOTH] = 1, [LOTUS] = 1 })

    local detail = game.tracker:currentDetail()
    assert.are.equal(1100 * GOLD, detail.total)
    assert.are.equal(1, #detail.doubtfulItems)
    assert.are.equal(CLOTH, detail.doubtfulItems[1].link)
    assert.are.equal("vendor", detail.items[1].doubt)
    assert.is_nil(detail.items[2].doubt)
    assert.is_true(game.tracker:isDoubtful())
    assert.are.equal(1, (select(2, game.tracker:pricingCounts())))
    assert.are.equal("vendor", (game.tracker:priceDoubt(CLOTH)))
  end)

  it("marks what a kill was worth in the Live view, when it counts such a price", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD, [LOTUS] = 100 * GOLD })
    game.farm("Westfall", {})
    for index, link in ipairs({ CLOTH, LOTUS }) do
      local guid = ("Creature-0-5250-0-1429-%d-1"):format(index)
      game.tracker:lootSources(nil, { { guid = guid, link = link, quantity = 1 } })
      game.tracker:chatLine("loot", "You receive loot: " .. link)
    end
    local rows = game.tracker:farmList()
    assert.are.same({ 1, true, 2, false }, { rows[1].id, rows[1].isWorthToCheck, rows[2].id, rows[2].isWorthToCheck })

    -- Of a session little of which rests on it, nothing is asked.
    game.prices[CLOTH] = 20 * GOLD
    game.tracker:refresh()
    assert.is_false(game.tracker:farmList()[1].isWorthToCheck)
  end)

  it("is not asked about when little of it rests on the item", function()
    local game = newGame({ [CLOTH] = 20 * GOLD, [LOTUS] = 100 * GOLD })
    game.farm("Westfall", { [CLOTH] = 1, [LOTUS] = 1 })

    local detail = game.stop()
    assert.is_nil(detail.doubtfulItems)
    for _, item in ipairs(detail.items) do
      assert.is_nil(item.doubt)
    end
    assert.is_true(#game.tracker:records() > 0)
  end)

  it("is doubted by the item's own values in earlier sessions", function()
    local game = newGame({ [ORE] = 1000 })
    game.session("Westfall", { [ORE] = 10 })
    game.session("Westfall", { [ORE] = 10 })
    game.prices = { [ORE] = 4 * GOLD }

    local detail = game.session("Westfall", { [ORE] = 10 })

    assert.are.equal("earlier", detail.doubtfulItems[1].doubt)
    -- A doubtful value is none to go by later.
    detail = game.session("Westfall", { [ORE] = 10 })
    assert.are.equal("earlier", detail.doubtfulItems[1].doubt)
  end)

  it("sets no record, is no best GPH, and no usual, farming rate or zone rate rests on it", function()
    local game = newGame({ [LOTUS] = 100 * GOLD })
    for _ = 1, 3 do
      game.session("Westfall", { [LOTUS] = 1 })
    end
    game.prices[CLOTH] = 1000 * GOLD
    local stopped = game.session("Westfall", { [CLOTH] = 1 })

    assert.are.same({}, game.tracker:recordsBeaten(stopped.key))
    assert.are.equal(100 * GOLD, game.tracker:records()[1].value)
    local zone = game.tracker:zoneStats()[1]
    assert.are.equal(100 * GOLD, zone.gph)
    assert.are.equal(100 * GOLD, zone.netGph)
    assert.are.equal(100 * GOLD, zone.bestGph)
    assert.are.equal(1, zone.toCheck)
    assert.are.equal(100 * GOLD, game.tracker:zoneTodayValues().Westfall.todayGph)
    assert.are.equal(1300 * GOLD, zone.total)
    assert.is_false(zone.isUnranked)
    assert.are.equal(100 * GOLD, game.tracker:farmingRate(game.tracker.character, 1000000))
    game.prices[CLOTH] = nil
    assert.are.equal(3, game.tracker:usualHere(game.session("Westfall", { [LOTUS] = 1 })).sessions)
  end)

  it("leaves a zone short whose other sessions are, and is no history of its item's values", function()
    local game = newGame({ [LOTUS] = 100 * GOLD })
    game.session("Felwood", { [LOTUS] = 1 })
    game.session("Westfall", { [LOTUS] = 1, [ORE] = 1 }, 70)
    game.prices[CLOTH] = 1000 * GOLD
    local doubtful = game.session("Westfall", { [CLOTH] = 1, [LOTUS] = 1 })

    local zones = game.tracker:zoneStats()
    assert.are.same({ "Felwood", "Westfall" }, { zones[1].zone, zones[2].zone })
    assert.is_true(zones[2].isShort)
    assert.are.same({ 0, 3 }, { #game.tracker:priceHistory(2589), #game.tracker:priceHistory(13468) })
    assert.is_true(game.tracker:itemPage(2589, nil, 5).sessions.rows[1].isToCheck)
    assert.is_nil(game.tracker:itemPage(13468, nil, 5).sessions.rows[1].isToCheck)
    assert.is_truthy(support.loadCore().SessionText.reportLine(game.tracker:sessionDetail(doubtful.key))
      :find(", 1 price to check", 1, true))
    assert.are.same({ 1000 * GOLD, 1000 * GOLD, true }, { game.tracker:searchValue({ versions = {}, link = CLOTH }) })

    game.tracker:acceptPrice(2589, 1000 * GOLD)

    assert.are.equal(1, #game.tracker:priceHistory(2589))
    assert.are.equal("Westfall", game.tracker:zoneStats()[1].zone)
  end)

  it("keeps its absurd value out of the item's history once re-priced, until it is accepted", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD })
    local key = game.session("Westfall", { [CLOTH] = 1 }).key
    game.prices[CLOTH] = 100

    assert.is_nil(game.tracker:reprice(key).doubtfulItems)
    assert.are.equal(0, #game.tracker:priceHistory(2589))
    assert.is_true(game.tracker:itemPage(2589, nil, 5).sessions.rows[1].isToCheck)
    assert.is_nil(game.tracker:zoneTodayValues().Westfall.faller)

    game.tracker:acceptPrice(2589, 1000 * GOLD)
    assert.are.equal(CLOTH, game.tracker:zoneTodayValues().Westfall.faller.link)
    assert.are.equal(1000 * GOLD, game.tracker:priceHistory(2589)[1].value)
  end)

  -- Two versions of one item, whose values count together: the dear one is far
  -- over what the sessions said before, whichever is re-priced first.
  it("is judged by the values from before its re-pricing, not by what that just wrote", function()
    for suffix = 1, 20 do
      local function version(id, name)
        return ("|cff1eff00|Hitem:15210:::::::%d::60:::::::::|h[Raider Shortsword %s]|h|r"):format(id, name)
      end
      local owl, bear = version(suffix, "of the Owl"), version(suffix + 40, "of the Bear")
      local facts = { itemID = 15210, quality = 2, soulbound = false, vendorValue = 500 }
      local clock = support.fakeClock(0)
      local prices = support.fakePriceSource({
        [owl] = { copper = 1 * GOLD, ageDays = 0 }, [bear] = { copper = 1 * GOLD, ageDays = 0 },
      })
      local tracker = support.newTracker({
        clock = clock, priceSource = prices, itemFacts = support.fakeItemFacts({ [owl] = facts, [bear] = facts }),
      })
      local key
      for session = 1, 2 do
        tracker:start("Westfall")
        tracker:chatLine("loot", "You receive loot: " .. owl)
        tracker:chatLine("loot", "You receive loot: " .. bear)
        clock.set(session * 3600)
        key = tracker:stop().key
      end
      prices.set(owl, 9 * GOLD, 0)
      prices.set(bear, 80 * GOLD, 0)

      local doubts = {}
      for _, item in ipairs(tracker:reprice(key).items) do
        doubts[item.link] = item.doubt
      end
      assert.are.same({ [bear] = "earlier" }, doubts)
      -- From now on the owl's counts.
      assert.are.same({ highest = 9 * GOLD, count = 2 }, tracker:earlierValues(15210))
    end
  end)

  it("ranks its zone after the others while it has no other session", function()
    local game = newGame({ [LOTUS] = 1 * GOLD, [CLOTH] = 1000 * GOLD })
    game.session("Westfall", { [CLOTH] = 1 })
    game.session("Felwood", { [LOTUS] = 1 })

    local zones = game.tracker:zoneStats()
    assert.are.equal("Felwood", zones[1].zone)
    assert.is_true(zones[2].isUnranked)
    assert.are.equal(1000 * GOLD, zones[2].gph)
  end)

  it("is no longer doubtful once the player accepts the price", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD })
    local key = game.session("Westfall", { [CLOTH] = 1 }).key
    assert.are.equal(0, #game.tracker:records())
    game.farm("Westfall", { [CLOTH] = 1 })

    game.tracker:acceptPrice(2589, 1000 * GOLD)

    assert.is_nil(game.tracker:sessionDetail(key).doubtfulItems)
    assert.are.equal(1000 * GOLD, game.tracker:records()[1].value)
    assert.is_nil(game.tracker:currentDetail().doubtfulItems)
    assert.is_nil((game.tracker:priceDoubt(CLOTH)))
    -- A price far above the one accepted is a question again.
    game.prices[CLOTH] = 20000 * GOLD
    assert.are.equal("earlier", (game.tracker:priceDoubt(CLOTH)))
  end)

  it("is no longer doubtful once the price is accepted under a percent rule, however low its percent", function()
    for _, percent in ipairs({ 1, 9, 60 }) do
      local game = newGame({ [CLOTH] = 1000 * GOLD })
      local PriceDoubt = support.loadCore().PriceDoubt
      game.tracker:setItemRule(2589, { kind = "realised", percent = percent })
      local detail = game.session("Westfall", { [CLOTH] = 1 })
      game.farm("Westfall", { [CLOTH] = 1 })
      local item = game.tracker:currentDetail().doubtfulItems[1]
      assert.are.equal(10 * GOLD * percent, item.itemValue)
      assert.are.equal(1000 * GOLD, PriceDoubt.price(item))
      assert.are.same({ "vendor", 1000 * GOLD }, { game.tracker:priceDoubt(CLOTH) })

      game.tracker:acceptPrice(2589, PriceDoubt.price(item))

      assert.is_nil(game.tracker:currentDetail().doubtfulItems)
      assert.is_nil(game.tracker:sessionDetail(detail.key).doubtfulItems)
      assert.is_nil((game.tracker:priceDoubt(CLOTH)))
      assert.are.equal(1000 * GOLD, game.saved.acceptedPrices[2589])
    end
  end)

  it("has a price to accept wherever the bag plan asks about it, unless a rule values the item without it", function()
    local game = newGame({})
    game.age = 9
    game.prices[CLOTH] = 1000 * GOLD
    game.tracker:setStalePrices("vendor")
    assert.are.equal("vendor", select(2, game.tracker:itemValue(CLOTH)))
    assert.are.same({ "vendor", 1000 * GOLD }, { game.tracker:priceDoubt(CLOTH) })
    game.tracker:setItemRule(2589, { kind = "fixed", copper = 100 })
    assert.is_nil((game.tracker:priceDoubt(CLOTH)))
  end)

  it("is no longer doubtful once re-priced with a rule for the item", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD })
    local key = game.session("Westfall", { [CLOTH] = 1 }).key

    game.tracker:setItemRule(2589, { kind = "vendor" })
    assert.are.equal(1, #game.tracker:sessionDetail(key).doubtfulItems)
    game.tracker:reprice(key)

    assert.is_nil(game.tracker:sessionDetail(key).doubtfulItems)
    assert.are.equal(13, game.tracker:records()[1].value)
  end)

  it("keeps the values from stop in today's prices while today's price is the odd one", function()
    local game = newGame({ [CLOTH] = 100 })
    local key = game.session("Westfall", { [CLOTH] = 10 }).key
    game.prices[CLOTH] = 1000 * GOLD

    assert.are.equal(1000, game.tracker:todayValues(key).nowTotal)
  end)

  it("asks nothing about a session stored before prices were checked", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD })
    local key = game.session("Westfall", { [CLOTH] = 1 }).key
    for _, stored in ipairs(game.saved.history) do
      stored.doubtful = nil
      for _, entry in pairs(stored.items) do
        entry.doubt = nil
      end
    end

    assert.is_nil(game.tracker:sessionDetail(key).doubtfulItems)
    assert.are.equal(1000 * GOLD, game.tracker:records()[1].value)
  end)

  it("gives the bag plan the same answer for its auction route", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD, [LOTUS] = 100 * GOLD })
    local Valuation = support.loadCore().Valuation

    assert.are.equal("vendor", Valuation.routes(CLOTH, game.tracker:planContext()).auction.doubt)
    assert.is_nil(Valuation.routes(LOTUS, game.tracker:planContext()).auction.doubt)
  end)

  it("never doubts what a consumable used costs to replace", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD })
    game.tracker:start("Westfall")
    game.tracker:consumed(CLOTH, 1)

    assert.is_nil(game.tracker:currentDetail().consumed[1].doubt)
  end)
end)

-- Mobs, nodes and dungeon runs over several sessions, some of which rest on an
-- absurd listing.
describe("figures made of several sessions", function()
  local BANDIT, VEIN, ZF = 116, 1731, 209
  local game, spawn

  local function open(kind, id, how, link)
    spawn = spawn + 1
    game.tracker:lootSources(how, {
      { guid = ("%s-0-5250-0-1429-%d-%d"):format(kind, id, spawn), link = link, quantity = 1 },
    })
    game.tracker:chatLine("loot", "You receive loot: " .. link)
  end

  -- A run of Zul'Farrak: a bandit, a vein and a boss that give `link`.
  local function run(link)
    game.farm("Westfall", {}, 60)
    game.tracker:placeSeen("party", ZF, "Zul'Farrak", 1)
    open("Creature", BANDIT, nil, link)
    open("GameObject", VEIN, "mining", link)
    game.tracker:encounterEnded(594, "Gahz'rilla", 1, 5, true)
    game.tracker:chatLine("loot", "You receive loot: " .. link)
    game.pass(600)
    game.tracker:placeSeen("none")
    game.tracker:systemLine("Zul'Farrak has been reset.")
    return game.stop()
  end

  -- What a kill, a node, a boss and a run are worth, wherever it is said, and
  -- how many sessions rest on a price to check.
  local function assertWorth(copper, toCheck, sessions)
    local tracker = game.tracker
    local mob, node = tracker:mobStats()[1], tracker:nodeStats()[1]
    assert.are.same({ copper, copper, copper }, { mob.valuePerKill, mob.netPerKill, mob.bestValuePerKill })
    assert.are.equal(copper, node.valuePerNode)
    assert.are.same({ toCheck, toCheck, sessions, sessions },
      { mob.toCheck, node.toCheck, mob.sessions, node.sessions })
    local total, isAll = tracker:mobTotal(BANDIT), toCheck == sessions
    assert.are.same({ copper, isAll, sessions }, { total.valuePerKill, total.isToCheck, total.kills })
    local mobTable, nodeTable = tracker:mobDropTable(BANDIT), tracker:nodeDropTable(VEIN)
    assert.are.same({ copper, toCheck }, { mobTable.valuePerKill, mobTable.toCheck })
    assert.are.same({ copper, toCheck }, { nodeTable.valuePerNode, nodeTable.toCheck })
    local page = tracker:zonePage("Westfall")
    assert.are.same({ copper, copper }, { page.mobs[1].valuePerKill, page.nodes[1].valuePerNode })
    local dungeon = tracker:dungeonDetail(tracker:dungeonStats()[1].key)
    assert.are.equal(toCheck, dungeon.toCheck)
    assert.are.same({ copper, toCheck }, { dungeon.bosses[1].valuePerKill, dungeon.bosses[1].toCheck })
    return mobTable, dungeon
  end

  before_each(function()
    game, spawn = newGame({ [LOTUS] = 100 * GOLD, [CLOTH] = 1000 * GOLD }), 0
    game.tracker:placeSeen("none")
  end)

  it("puts what brought most without them first on a zone's page", function()
    local function kill(npcID, link)
      open("Creature", npcID, nil, link)
    end
    game.farm("Westfall", {}, 60)
    for _ = 1, 3 do
      kill(BANDIT, LOTUS)
    end
    kill(1, LOTUS)
    game.stop()
    game.farm("Westfall", {}, 60)
    kill(1, CLOTH)
    game.stop()

    local mobs = game.tracker:zonePage("Westfall").mobs
    assert.are.same({ BANDIT, 1 }, { mobs[1].npcID, mobs[2].npcID })
    assert.are.equal(1100 * GOLD, mobs[2].value)
  end)

  it("leave out those with a price to check, and count them once it is accepted", function()
    for _ = 1, 3 do
      run(LOTUS)
    end
    assertWorth(100 * GOLD, 0, 3)
    run(CLOTH)

    local mobTable, dungeon = assertWorth(100 * GOLD, 1, 4)
    assert.are.equal(1300 * GOLD, mobTable.value)
    assert.are.same({ 4, 300 * GOLD, 300 * GOLD }, { dungeon.complete, dungeon.medianNet, dungeon.best.net })
    -- An item only they have has no worth a kill that can be told.
    assert.are.same({ LOTUS, 100 * GOLD }, { mobTable.drops[1].link, mobTable.drops[1].valueEach })
    assert.are.equal(CLOTH, mobTable.drops[2].link)
    assert.is_nil(mobTable.drops[2].valueEach)
    assert.are.equal(1000 * GOLD, mobTable.drops[2].value)
    assert.are.equal(4, mobTable.drops[2].chance)
    local cloth = game.tracker:itemPage(2589, nil, 5).drops
    assert.is_nil(cloth.mobs[1].valueEach)
    assert.is_false(cloth.mobs[1].isToCheck)

    game.tracker:acceptPrice(2589, 1000 * GOLD)

    mobTable, dungeon = assertWorth(325 * GOLD, 0, 4)
    assert.are.equal(3000 * GOLD, dungeon.best.net)
    assert.are.equal(250 * GOLD, mobTable.drops[1].valueEach)
    assert.are.equal(250 * GOLD, game.tracker:itemPage(2589, nil, 5).drops.mobs[1].valueEach)
  end)

  it("count them, and say so, while there are no others", function()
    run(CLOTH)
    run(CLOTH)

    local mobTable = assertWorth(1000 * GOLD, 2, 2)
    assert.are.equal(1000 * GOLD, mobTable.drops[1].valueEach)
    assert.is_true(game.tracker:itemPage(2589, nil, 5).drops.mobs[1].isToCheck)
  end)

  it("leave out the session that hasn't stopped too, while it has one", function()
    run(LOTUS)
    game.tracker:start("Westfall")
    open("Creature", BANDIT, nil, CLOTH)

    local mob = game.tracker:mobStats()[1]
    assert.are.same({ 100 * GOLD, 1, 2 }, { mob.valuePerKill, mob.toCheck, mob.kills })
    assert.are.equal(100 * GOLD, game.tracker:mobTotal(BANDIT).valuePerKill)
    local row = game.tracker:farmList()[1]
    assert.are.same({ 1000 * GOLD, 100 * GOLD, 2, false }, { row.worth, row.allWorth, row.allCount, row.isToCheck })
    game.tracker:acceptPrice(2589, 1000 * GOLD)
    assert.are.equal(550 * GOLD, game.tracker:mobStats()[1].valuePerKill)
    assert.are.equal(550 * GOLD, game.tracker:farmList()[1].allWorth)
  end)

  it("rank no mob by what only a price to check says", function()
    game.farm("Westfall", {}, 60)
    for _ = 1, 10 do
      open("Creature", BANDIT, nil, CLOTH)
    end
    local row = game.tracker:farmList()[1]
    assert.are.same({ true, 0 }, { row.isToCheck, row.ranked })
    assert.is_nil(row.place)
    game.tracker:acceptPrice(2589, 1000 * GOLD)
    assert.are.equal(1, game.tracker:farmList()[1].place)
  end)
end)

describe("a value that is learned or held", function()
  it("teaches the crate rate nothing while a price in the crate is to be checked", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD, [LOTUS] = 100 * GOLD })
    local crate = 226405
    game.tracker:start("Westfall")
    game.tracker:lootWindowOpened(crate)
    game.tracker:chatLine("loot", "You receive loot: " .. LOTUS)
    game.tracker:chatLine("loot", "You receive loot: " .. CLOTH)
    game.tracker:chatLine("coin", "You loot 50 Silver")
    game.tracker:lootWindowClosed()
    assert.is_nil(game.saved.realRate)

    game.tracker:acceptPrice(2589, 1000 * GOLD)
    game.tracker:lootWindowOpened(crate)
    game.tracker:chatLine("loot", "You receive loot: " .. CLOTH)
    game.tracker:lootWindowClosed()
    assert.are.same({ crates = 1, value = 1000 * GOLD }, game.saved.realRate)
  end)

  it("counts at its vendor value in net worth until the price is accepted, and says so", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD, [LOTUS] = 100 * GOLD })
    assert.are.same({ 13, "vendor" }, { game.tracker:heldValue(CLOTH) })
    assert.are.same({ 100 * GOLD }, { game.tracker:heldValue(LOTUS) })
    assert.is_nil(game.tracker:heldValue(support.itemLink(1, "Unknown")))
    -- An item no merchant buys, known from earlier sessions.
    game.prices[EGG] = 1 * GOLD
    game.session("Westfall", { [EGG] = 1 })
    game.session("Westfall", { [EGG] = 1 })
    game.prices[EGG] = 500 * GOLD
    assert.are.same({ 0, "earlier" }, { game.tracker:heldValue(EGG) })

    game.tracker:acceptPrice(2589, 1000 * GOLD)
    assert.are.same({ 1000 * GOLD }, { game.tracker:heldValue(CLOTH) })
  end)

  it("is reported with the drop the alert is about", function()
    local game = newGame({ [CLOTH] = 1000 * GOLD, [LOTUS] = 100 * GOLD })
    game.tracker:start("Westfall")
    assert.are.equal("vendor", game.tracker:chatLine("loot", "You receive loot: " .. CLOTH).doubt)
    assert.is_nil(game.tracker:chatLine("loot", "You receive loot: " .. LOTUS).doubt)
    assert.are.equal("vendor", select(4, game.tracker:itemValueKnown(CLOTH)))
  end)
end)

describe("items the price source has no price for", function()
  it("are counted, but for what can't be sold at auction or has a rule", function()
    local game = newGame({ [LOTUS] = 100 * GOLD })
    game.farm("Westfall", { [CLOTH] = 2, [EGG] = 1, [LOTUS] = 1, [ORE] = 1 })
    game.tracker:setItemRule(2770, { kind = "vendor" })

    local detail = game.tracker:currentDetail()
    assert.are.equal(2, detail.withoutPrice)
    assert.are.equal(1, detail.withPrice)
    assert.are.equal(2, (game.tracker:pricingCounts()).noPrice)
    assert.are.equal(2, game.stop().withoutPrice)
  end)

  it("are none without a price source", function()
    local game = newGame({})
    game.farm("Westfall", { [CLOTH] = 2 })
    game.tracker:setPriceSource("none")
    game.tracker:refresh()

    assert.is_nil(game.tracker:currentDetail().withoutPrice)
  end)
end)
