-- The session chart (Core/SessionChart.lua): net GPH over a session's active
-- time, for the frame's Live layout.

local support = require("spec.support.tracker")

local REALS = 3469
local SILK = support.itemLink(4306, "Silk Cloth")
local CLAM = support.itemLink(5523, "Small Barnacled Clam")
local CLOAK = support.itemLink(15234, "Bandit Cloak", "ff1eff00")
local BLADE = support.itemLink(2244, "Krol Blade", "ffa335ee")
local POTION = support.itemLink(929, "Healing Potion")

-- A session started at 0 by a tracker with every item's info and price, and
-- 0 Reals. game.at(seconds) moves the clock.
local function newGame(savedState, clock)
  local reals = 0
  local game = { clock = clock or support.fakeClock(0), saved = savedState or {} }
  game.itemFacts = support.fakeItemFacts({
    [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    [CLAM] = { itemID = 5523, quality = 1, soulbound = false, vendorValue = 5 },
    [CLOAK] = { itemID = 15234, quality = 2, soulbound = false, vendorValue = 900 },
    [BLADE] = { itemID = 2244, quality = 4, soulbound = false, vendorValue = 30000 },
    [POTION] = { itemID = 929, quality = 1, soulbound = false, vendorValue = 100 },
  })
  game.prices = support.fakePriceSource({
    [SILK] = { copper = 1000, ageDays = 0 }, [CLAM] = { copper = 500, ageDays = 0 },
    [CLOAK] = { copper = 4000, ageDays = 0 }, [BLADE] = { copper = 400000, ageDays = 0 },
    [POTION] = { copper = 300, ageDays = 0 },
  })
  game.tracker = support.newTracker({
    clock = game.clock, itemFacts = game.itemFacts, priceSource = game.prices, savedState = game.saved,
    currencies = { quantity = function(id) return id == REALS and reals or nil end },
  })
  game.at = game.clock.set
  function game.coin(copper)
    game.tracker:chatLine("coin", ("You loot %d Copper"):format(copper))
  end
  function game.loot(link)
    game.tracker:chatLine("loot", "You receive loot: " .. link)
  end
  function game.reals(quantity)
    reals = quantity
    game.tracker:readCurrencies()
  end
  function game.last()
    local points = game.tracker:sessionChart().points
    return points[#points]
  end
  return game
end

describe("the session chart", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:start("Felwood")
  end)

  it("has nothing with no session, nor in the first three minutes", function()
    assert.is_nil(newGame().tracker:sessionChart())
    game.at(10)
    game.coin(100)
    game.at(179)
    assert.is_nil(game.tracker:sessionChart())
    game.at(180)
    assert.is_not_nil(game.tracker:sessionChart())
  end)

  it("starts level at the average of its first minutes, then has a point a minute and one now", function()
    game.at(30)
    game.coin(300)
    game.at(270)
    local chart = game.tracker:sessionChart()
    assert.are.same({ 0, 270 }, { chart.from, chart.to })
    assert.are.same({
      { at = 0, gph = 6000 }, { at = 180, gph = 6000 }, { at = 240, gph = 4500 }, { at = 270, gph = 4000 },
    }, chart.points)
  end)

  it("looks back 10 minutes, so that what came before no longer counts", function()
    game.at(30)
    game.coin(1000)
    game.at(599)
    assert.are.equal(6010, game.last().gph)
    game.at(700)
    assert.are.equal(0, game.last().gph)
  end)

  it("has one point at the second a new minute begins, with what comes in it", function()
    game.at(240)
    game.coin(100)
    local points = game.tracker:sessionChart().points
    assert.are.same({ { at = 0, gph = 0 }, { at = 180, gph = 0 }, { at = 240, gph = 1500 } }, points)
  end)

  it("takes costs off and counts Reals, as net GPH does", function()
    game.at(60)
    game.coin(5000)
    game.loot(SILK)
    game.tracker:spent("repair", 700)
    game.tracker:spent("training", 90000)
    game.tracker:consumed(POTION, 2)
    game.tracker:setRealPrice(200)
    game.reals(3)
    game.at(360)
    game.tracker:refresh()
    local figures = game.tracker:frameFigures()
    assert.are.equal(5000 + 1000 - 700 - 600 + 600, figures.net)
    assert.are.equal(figures.netGph, game.last().gph)
  end)

  it("doesn't pay twice for consumables bought during the session", function()
    game.at(60)
    game.tracker:spent("merchant", 200)
    game.tracker:bought(POTION, 2)
    game.tracker:consumed(POTION, 3)
    game.at(360)
    assert.are.equal(game.tracker:frameFigures().netGph, game.last().gph)
    assert.are.equal(-5000, game.last().gph)
  end)

  it("agrees with net GPH for as long as the whole session is in the window", function()
    for minute = 0, 8 do
      game.at(minute * 60 + 20)
      game.coin(37 * (minute + 1))
      game.loot(minute % 2 == 0 and SILK or CLOAK)
      if minute >= 3 then
        assert.are.equal(game.tracker:frameFigures().netGph, game.last().gph)
      end
    end
  end)

  it("values items as the session does now, and forgets one opened", function()
    game.at(60)
    game.loot(SILK)
    game.loot(CLAM)
    game.loot(CLAM)
    game.at(360)
    assert.are.equal(20000, game.last().gph)
    game.prices.set(SILK, 2000, 0)
    game.tracker:refresh()
    assert.are.equal(30000, game.last().gph)
    game.tracker:lootWindowOpened(5523, CLAM)
    assert.are.equal(25000, game.last().gph)
  end)

  it("counts active time alone", function()
    game.at(200)
    game.coin(100)
    game.tracker:pause()
    game.at(9000)
    assert.are.equal(200, game.tracker:sessionChart().to)
    game.tracker:resume()
    game.at(9100)
    assert.are.same({ at = 300, gph = 1200 }, game.last())
  end)

  it("carries on after a reload, and isn't kept in the history", function()
    game.at(200)
    game.coin(100)
    game.tracker:gameUnloading()
    local later = newGame(game.saved, game.clock)
    later.tracker:gameLoaded("reload")
    later.at(300)
    assert.are.same({ at = 300, gph = 1200 }, later.last())
    later.tracker:stop()
    assert.is_nil(game.saved.history[1].chart)
  end)

  it("begins at the active time now for a session stored before it was kept", function()
    game.at(1000)
    game.coin(100)
    game.tracker:pause()
    game.tracker:currentSession().chart = nil
    local later = newGame(game.saved, game.clock)
    assert.is_nil(later.tracker:sessionChart())
    later.tracker:gameLoaded("reload")
    later.tracker:resume()
    later.at(1090)
    later.coin(500)
    later.at(1179)
    assert.is_nil(later.tracker:sessionChart())
    later.at(1200)
    local chart = later.tracker:sessionChart()
    assert.are.equal(1000, chart.from)
    assert.are.same({ { at = 1000, gph = 9000 }, { at = 1200, gph = 9000 } }, chart.points)
  end)

  it("goes with a session set aside, and is the current one's", function()
    game.at(200)
    game.coin(100)
    game.tracker:aside()
    assert.is_nil(game.tracker:sessionChart())
    game.at(5000)
    game.tracker:back()
    game.at(5100)
    assert.are.same({ at = 300, gph = 1200 }, game.last())
  end)

  it("keeps a bounded size, and all that came, however long the session runs", function()
    local minutes = 13 * 60
    for minute = 0, minutes - 1 do
      game.at(minute * 60 + 30)
      game.coin(100)
      if minute % 5 == 0 then
        game.loot(SILK)
      end
    end
    game.at(minutes * 60)
    local chart, coin, silk, slices = game.tracker:currentSession().chart, 0, 0, 0
    for _, slice in pairs(chart.slices) do
      slices = slices + 1
      coin = coin + slice.coin
      silk = silk + (slice.items[SILK] or 0)
    end
    assert.are.equal(480, chart.step)
    assert.is_true(slices <= 120)
    assert.are.same({ minutes * 100, minutes / 5 }, { coin, silk })
    local read = game.tracker:sessionChart()
    assert.is_true(#read.points <= 122)
    for index = 2, #read.points do
      assert.is_true(read.points[index].at > read.points[index - 1].at)
    end
  end)

  it("looks back over a twelfth of a session of more than 2 hours, in whole minutes", function()
    game.at(2 * 3600)
    assert.are.equal(600, game.tracker:sessionChart().window)
    game.at(4 * 3600)
    assert.are.equal(1200, game.tracker:sessionChart().window)
    game.coin(1000)
    game.at(4 * 3600 + 1080)
    assert.is_true(game.last().gph > 0)
    game.at(4 * 3600 + 1500)
    assert.are.equal(0, game.last().gph)
  end)
end)

describe("the session chart's marks", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:start("Felwood")
  end)

  it("are the best uncommon or better item of each minute, on the line", function()
    game.at(30)
    game.loot(CLOAK)
    game.at(200)
    game.loot(SILK)
    game.at(250)
    game.loot(CLOAK)
    game.loot(BLADE)
    game.at(400)
    local chart = game.tracker:sessionChart()
    assert.are.equal(2, #chart.marks)
    local cloak, blade = chart.marks[1], chart.marks[2]
    assert.are.same({ CLOAK, 60, 2, 1, 4000 }, { cloak.link, cloak.at, cloak.quality, cloak.quantity, cloak.value })
    assert.are.same({ BLADE, 300, 4, 1, 400000 },
      { blade.link, blade.at, blade.quality, blade.quantity, blade.value })
    assert.are.equal(chart.points[1].gph, cloak.gph)
    assert.are.equal((4000 * 2 + 1000 + 400000) * 12, blade.gph)
  end)

  it("leave out an item whose info hasn't loaded", function()
    local unknown = support.itemLink(777, "Unknown Sword", "ff0070dd")
    game.at(30)
    game.loot(unknown)
    game.at(400)
    assert.are.same({}, game.tracker:sessionChart().marks)
    game.itemFacts.load(unknown, { itemID = 777, quality = 3, soulbound = false, vendorValue = 10 })
    assert.are.equal(1, #game.tracker:sessionChart().marks)
  end)

  it("keep the better of two too close together", function()
    local ns = support.loadCore()
    local function mark(at, quality, value)
      return { at = at, quality = quality, value = value }
    end
    local a, b, c, d = mark(60, 2, 10), mark(120, 3, 5), mark(180, 2, 900), mark(400, 2, 1)
    assert.are.same({ b, d }, ns.SessionChart.spaced({ a, b, c, d }, 100))
    assert.are.same({ a, b, c, d }, ns.SessionChart.spaced({ a, b, c, d }, 60))
  end)

  it("are at most 8, the best by quality and then value, without any no better than one left out", function()
    local ns = support.loadCore()
    local marks = {}
    for index = 1, 8 do
      marks[index] = { at = index * 60, quality = 2, value = 100 }
    end
    assert.are.equal(marks, ns.SessionChart.notable(marks))

    marks[9] = { at = 540, quality = 2, value = 900 }
    marks[10] = { at = 600, quality = 4, value = 1 }
    marks[3].value = 101
    local at = {}
    for index, mark in ipairs(ns.SessionChart.notable(marks)) do
      at[index] = mark.at / 60
    end
    assert.are.same({ 3, 9, 10 }, at)
  end)
end)

describe("the session chart's line as drawn", function()
  it("has a peak past the top on the top, and a loss on the foot, and what is between them follows", function()
    local ns = support.loadCore()
    local points = { { at = 0, gph = 100 }, { at = 100, gph = 900 }, { at = 200, gph = -300 } }
    local drawn = ns.SessionChart.drawn(points, 300)
    assert.are.same({ { at = 0, gph = 100 }, { at = 100, gph = 300 }, { at = 200, gph = 0 } }, drawn)
    assert.are.equal(200, ns.SessionChart.gphAt(drawn, 50))
    assert.are.equal(150, ns.SessionChart.gphAt(drawn, 150))
    assert.are.equal(900, points[2].gph)
  end)
end)

describe("the session chart's top", function()
  local ns = support.loadCore()
  local function chart(...)
    local points = {}
    for index, gph in ipairs({ ... }) do
      points[index] = { at = index * 60, gph = gph }
    end
    return { points = points }
  end

  it("is its highest point, or your usual when that is higher", function()
    assert.are.same({ 300, false }, { ns.SessionChart.top(chart(100, 300, 200)) })
    assert.are.same({ 500, false }, { ns.SessionChart.top(chart(100, 300, 200), 500) })
  end)

  it("cuts a great drop's peak so that the rest can be read", function()
    assert.are.same({ 400, true }, { ns.SessionChart.top(chart(100, 90, 9000, 100, 80)) })
  end)

  it("is never 0, and shows a session whose only income was one drop", function()
    assert.are.same({ 1, false }, { ns.SessionChart.top(chart(0, 0)) })
    assert.are.same({ 1, false }, { ns.SessionChart.top(chart(-50, -20)) })
    assert.are.same({ 900, false }, { ns.SessionChart.top(chart(0, 0, 900, 0)) })
  end)
end)
