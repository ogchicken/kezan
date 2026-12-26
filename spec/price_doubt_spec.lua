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
    return game.prices[link], 0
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
