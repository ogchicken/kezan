-- Other gold (Core/OtherGold.lua): what quests and trades brought while a
-- session ran, beside its figures and in none of them.

local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")

local FIGURES = {
  "rawGold", "lootedItemValue", "total", "gph", "spent", "consumedValue", "net", "netGph", "topDropValue",
  "gphWithoutTop",
}

-- A tracker on a clock at 0, silk selling for 10 silver.
local function newTracker(savedState)
  return support.newTracker({
    clock = support.fakeClock(0),
    savedState = savedState,
    itemFacts = support.fakeItemFacts({
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    }),
    priceSources = { auctionator = support.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } }) },
  })
end

local function text(detail)
  local ns = support.loadCore()
  return ns.OtherGold.text(detail.otherGold, ns.Money.text)
end

-- An hour's session that loots, buys and, with `other`, gets money from
-- quests and trades.
local function play(other)
  local tracker, ports = newTracker()
  tracker:start("Elwynn Forest")
  tracker:chatLine("coin", "You loot 5 Silver")
  tracker:chatLine("loot", "You receive loot: " .. SILK)
  tracker:spent("merchant", 200)
  if other then
    tracker:otherMoney("quest", 32000)
    tracker:otherMoney("trade", 200000)
    tracker:otherMoney("trade", -50000)
  end
  ports.clock.set(3600)
  return tracker
end

describe("other gold", function()
  it("tallies quest money, and trades received less given, in no figure", function()
    local plain, other = play(false):stop(), play(true):stop()

    assert.are.equal("quests 3g 20s · trades 15g (not in GPH)", text(other))
    assert.is_nil(text(plain))
    assert.are.same({ 1500, 1000, 200 }, { plain.total, plain.lootedItemValue, plain.spent })
    for _, figure in ipairs(FIGURES) do
      assert.are.equal(plain[figure], other[figure], figure)
    end
  end)

  it("shows on the current session, the history's detail and the copied text", function()
    local tracker = play(true)
    assert.are.equal("quests 3g 20s · trades 15g (not in GPH)", text(tracker:currentDetail()))
    local stopped = tracker:stop()
    local detail = tracker:sessionDetail(stopped.key)
    assert.are.same({ quest = 32000, trade = 150000 }, detail.otherGold)

    local copied = support.loadCore().SessionText.of(detail, {
      priceSource = "none", ahCut = 0, stalePrices = "use", timestamp = tostring, sourceLabel = tostring,
    })
    assert.matches("\nNet GPH: [^\n]+\nOther gold: quests 3g 20s · trades 15g %(not in GPH%)\n", copied)
  end)

  it("shows a loss with a minus sign, and nothing when it came to nothing", function()
    local tracker = newTracker()
    tracker:start()
    tracker:otherMoney("trade", 500)
    tracker:otherMoney("trade", -500)
    assert.is_nil(text(tracker:currentDetail()))
    tracker:otherMoney("trade", -20000)
    assert.are.equal("trades -2g (not in GPH)", text(tracker:currentDetail()))
  end)

  it("counts only quests and trades, and only while a session runs", function()
    local tracker = newTracker()
    tracker:otherMoney("quest", 100)
    tracker:start()
    for _, category in ipairs({ "loot", "merchant", "auction", "mail", "other" }) do
      tracker:otherMoney(category, 100)
    end
    tracker:otherMoney("quest", nil)
    tracker:otherMoney("quest", 0.5)
    tracker:pause()
    tracker:otherMoney("quest", 100)
    assert.is_nil(tracker:currentDetail().otherGold)
    tracker:resume()
    tracker:otherMoney("quest", 100)
    assert.are.same({ quest = 100 }, tracker:stop().otherGold)
  end)

  it("goes on after a reload", function()
    local tracker, ports = newTracker({})
    tracker:start()
    tracker:otherMoney("quest", 100)
    tracker:gameUnloading()

    local later = support.newTracker(ports)
    later:gameLoaded("reload")
    later:otherMoney("quest", 50)
    assert.are.same({ quest = 150 }, later:stop().otherGold)
  end)

  it("stays through a re-pricing, and is none on a session stored before it was counted", function()
    local tracker = play(true)
    local key = tracker:stop().key
    tracker:reprice(key)
    assert.are.same({ quest = 32000, trade = 150000 }, tracker:sessionDetail(key).otherGold)

    tracker.saved.history[1].otherGold = nil
    assert.is_nil(tracker:sessionDetail(key).otherGold)
    assert.is_nil(text(tracker:sessionDetail(key)))
  end)

  it("can't be changed through a detail", function()
    local tracker = play(true)
    local stopped = tracker:stop()
    stopped.otherGold.quest = 1
    assert.are.equal(32000, tracker:sessionDetail(stopped.key).otherGold.quest)
  end)
end)

-- The in-game layer learns a moment after the money that it came from a
-- quest (Game/Money.lua).
describe("money whose category is known late", function()
  local tracker, owner
  before_each(function()
    tracker = newTracker()
    tracker:start("Felwood")
    owner = tracker:moneyOwner()
  end)

  local function quest()
    tracker:otherMoney("quest", 500, owner)
  end

  it("is the session's that ran when it came, paused or set aside since", function()
    tracker:pause()
    quest()
    assert.are.equal(500, tracker:currentDetail().otherGold.quest)
    tracker:aside()
    tracker:start("Tanaris")
    quest()
    tracker:spent("merchant", 30, owner)
    assert.are.same({ nil, 0 }, { tracker:currentDetail().otherGold, tracker:currentDetail().spent })
    tracker:back()
    assert.are.same({ 1000, 30 }, { tracker:currentDetail().otherGold.quest, tracker:currentDetail().spent })
  end)

  it("is a stopped session's too, whose figures stay as they are", function()
    tracker:chatLine("coin", "You loot 1 Copper")
    local stopped = tracker:stop()
    tracker:start("Tanaris")
    quest()
    tracker:spent("merchant", 30, owner)
    assert.is_nil(tracker:currentDetail().otherGold)
    assert.are.equal(0, tracker:currentDetail().spent)
    local detail = tracker:sessionDetail(stopped.key)
    assert.are.same({ 500, 0 }, { detail.otherGold.quest, detail.spent })
  end)

  it("is nobody's when none ran, or when that one is gone", function()
    tracker:discard()
    tracker:start("Tanaris")
    quest()
    assert.is_nil(tracker:currentDetail().otherGold)
    tracker:stop()
    owner = tracker:moneyOwner()
    tracker:start("Winterspring")
    quest()
    tracker:spent("merchant", 30, owner)
    assert.are.same({ nil, 0 }, { tracker:currentDetail().otherGold, tracker:currentDetail().spent })
  end)
end)
