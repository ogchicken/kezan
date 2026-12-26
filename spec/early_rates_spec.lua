local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")

local RATES = { "gph", "netGph", "gphWithoutTop", "killsPerHour" }

-- A session's rates per hour (Core/Money.lua, Money.withoutEarlyRates): one
-- drop in the first seconds is no rate, so there is none for a minute.
describe("a rate per hour", function()
  local clock, savedState, tracker
  before_each(function()
    clock, savedState = support.fakeClock(0), {}
    tracker = support.newTracker({
      clock = clock, savedState = savedState,
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      }),
      priceSource = support.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } }),
    })
    tracker:start("Felwood")
    clock.set(5)
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x5")
  end)

  local function assertNone(figures)
    for _, name in ipairs(RATES) do
      assert.is_nil(figures[name], name)
    end
    assert.are.equal(5000, figures.total)
  end

  it("is none under a minute, while the totals show at once", function()
    clock.set(59)
    assertNone(tracker:frameFigures())
    assert.is_nil(tracker:frameFigures().recentGph)
    assertNone(tracker:currentDetail())
  end)

  it("shows from a minute on", function()
    clock.set(60)
    local figures = tracker:frameFigures()
    assert.are.equal(300000, figures.gph)
    assert.are.equal(300000, figures.recentGph)
    assert.are.equal(300000, tracker:currentDetail().netGph)
    assert.are.equal(0, tracker:currentDetail().killsPerHour)
  end)

  it("counts active time, not a pause", function()
    tracker:pause()
    clock.set(5000)
    assert.is_nil(tracker:frameFigures().gph)
  end)

  it("is none for a session stopped under a minute, which the history keeps as it always did", function()
    clock.set(30)
    assertNone(tracker:stop())
    local row = tracker:history()[1]
    assert.are.same({ 5000 }, { row.total, row.gph, row.netGph })
    assertNone(tracker:sessionDetail(row.key))
    assert.are.equal(600000, savedState.history[1].gph)
  end)

  it("is none for a quarter hour that has just begun", function()
    clock.set(910)
    local rows = tracker:currentDetail().overTime
    assert.are.equal(20000, rows[1].gph)
    assert.is_nil(rows[2].gph)
  end)

  it("reads as none in the line for chat", function()
    clock.set(30)
    local line = support.loadCore().SessionText.reportLine(tracker:currentDetail())
    assert.are.equal("Kezan: Felwood, 1m active so far, total 50s, net GPH —, top drop [Silk Cloth] x5 50s", line)
  end)
end)
