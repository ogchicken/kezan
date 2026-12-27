local support = require("spec.support.tracker")

-- Your usual here (Core/Compare.lua): a session's net GPH against the
-- median of the player's earlier sessions in the same start zone.

local GOLD = 10000

local function moneyText(copper)
  return ("%dg"):format(copper / GOLD)
end

local nextStart

-- A stored session of an hour in Westfall that made `gold` net.
local function session(gold, fields)
  nextStart = nextStart + 10000
  local stored = {
    character = "Farmer-Realm", startZone = "Westfall", startedAt = nextStart, stoppedAt = nextStart + 3600,
    activeTime = 3600, netGph = gold and gold * GOLD,
  }
  for field, value in pairs(fields or {}) do
    stored[field] = value
  end
  return stored
end

describe("your usual here", function()
  local Compare = support.loadCore().Compare

  before_each(function()
    nextStart = 1000000
  end)

  local function lineOf(history, now)
    local usual = Compare.usual(history, now)
    return usual and Compare.line(usual, moneyText)
  end

  it("says how a session stands against the median of the earlier ones", function()
    local history = { session(40), session(50), session(400) }
    assert.are.equal("+12% on your usual 50g here (3 sessions)", lineOf(history, session(56)))
    assert.are.equal("-50% on your usual 50g here (3 sessions)", lineOf(history, session(25)))
    assert.are.equal("0% on your usual 50g here (3 sessions)", lineOf(history, session(50)))
  end)

  it("takes the middle of the two for an even count", function()
    local history = { session(50), session(10), session(40), session(90) }
    assert.are.equal(45 * GOLD, Compare.usual(history, session(1)).median)
  end)

  it("needs 3 earlier sessions", function()
    assert.is_nil(Compare.usual({}, session(50)))
    assert.is_nil(Compare.usual({ session(50), session(50) }, session(50)))
  end)

  it("counts every character's, but no other zone, raid night, short or older session", function()
    local history = {
      session(50), session(50, { character = "Alt-Realm" }), session(50, { activeTime = 600 }),
      session(900, { startZone = "Duskwood" }), session(900, { startZone = false }),
      session(900, { kind = "raid" }), session(900, { activeTime = 599 }), session(nil),
    }
    local usual = Compare.usual(history, session(50))
    assert.are.equal(3, usual.sessions)
    assert.are.equal(50 * GOLD, usual.median)
  end)

  it("measures a stopped session against the ones that started before it only", function()
    local history = { session(50), session(50), session(50), session(70), session(900), session(900) }
    assert.are.equal("+40% on your usual 50g here (3 sessions)", lineOf(history, history[4]))
    assert.is_nil(Compare.usual(history, history[3]))
  end)

  it("says nothing for a raid night, an unknown zone or a session with no net GPH", function()
    local history = { session(50), session(50), session(50) }
    assert.is_nil(Compare.usual(history, session(50, { kind = "raid" })))
    assert.is_nil(Compare.usual(history, session(nil)))
    local lost = session(50)
    lost.startZone = nil
    assert.is_nil(Compare.usual(history, lost))
  end)

  it("gives no percent when the usual is nothing or a loss", function()
    local losses = { session(-2), session(-2), session(-2) }
    assert.are.equal("Better than your usual -2g here (3 sessions)", lineOf(losses, session(5)))
    assert.are.equal("Worse than your usual -2g here (3 sessions)", lineOf(losses, session(-5)))
    assert.are.equal("The same as your usual -2g here (3 sessions)", lineOf(losses, session(-2)))
    assert.are.equal("Better than your usual 0g here (3 sessions)",
      lineOf({ session(0), session(0), session(0) }, session(5)))
  end)

  it("gives no huge percent on a small usual", function()
    local history = { session(1), session(1), session(1) }
    assert.are.equal("Over 10 times your usual 1g here (3 sessions)", lineOf(history, session(54)))
    assert.are.equal("+900% on your usual 1g here (3 sessions)", lineOf(history, session(10)))
  end)

  it("doesn't compare a session under 10 minutes", function()
    local history = { session(50), session(50), session(50), session(50), session(50) }
    local usual = Compare.usual(history, session(500, { activeTime = 599 }))
    assert.are.equal("Your usual here: 50g/h (5 sessions)", Compare.line(usual, moneyText))
    assert.is_nil(usual.tone)
  end)

  it("doesn't compare a session with a price to check", function()
    local history = { session(50), session(50), session(50), session(50), session(50) }
    for _, doubtful in ipairs({ { doubtful = true }, { doubtfulItems = { {} } } }) do
      local usual = Compare.usual(history, session(5000, doubtful))
      assert.are.equal("Your usual here: 50g/h (5 sessions)", Compare.line(usual, moneyText))
      assert.is_true(usual.toCheck)
      assert.is_nil(usual.tone)
    end
  end)

  it("says what is usual from the first second, when a session has no rate yet", function()
    local history = { session(50), session(50), session(50) }
    local usual = Compare.usual(history, session(nil, { activeTime = 4 }))
    assert.is_true(usual.tooShort)
    assert.are.equal("Your usual here: 50g/h (3 sessions)", Compare.line(usual, moneyText))
  end)

  it("has a tone from 5 sessions on, and none for no difference", function()
    local history = { session(50), session(50), session(50), session(50) }
    assert.is_nil(Compare.usual(history, session(60)).tone)
    table.insert(history, session(50))
    assert.are.equal("better", Compare.usual(history, session(60)).tone)
    assert.are.equal("worse", Compare.usual(history, session(40)).tone)
    assert.is_nil(Compare.usual(history, session(50.1)).tone)
  end)

  it("reads the same live and stopped through the tracker", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    for index = 1, 4 do
      clock.set(index * 10000)
      tracker:start("Westfall")
      tracker:chatLine("coin", index == 4 and "You loot 2 Gold" or "You loot 1 Gold")
      clock.set(index * 10000 + 3600)
      if index < 4 then
        tracker:stop()
      end
    end
    local live = tracker:usualHere(tracker:currentDetail())
    assert.are.equal(1, live.change)
    assert.are.equal(3, live.sessions)
    local detail = tracker:stop()
    assert.are.same(live, tracker:usualHere(detail))
    assert.are.same(live, tracker:usualHere(tracker:sessionDetail(detail.key)))
  end)
end)
