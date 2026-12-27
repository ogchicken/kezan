local support = require("spec.support.tracker")

local LINEN = support.itemLink(2589, "Linen Cloth")
local FACTS = { [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 } }
local HOUR = 3600

describe("correcting a session's start zone", function()
  local clock, tracker, at

  local function farm(zone, gold)
    tracker:start(zone)
    tracker:chatLine("coin", ("You loot %d Gold"):format(gold))
    tracker:chatLine("loot", "You receive loot: " .. LINEN)
    at = at + HOUR
    clock.set(at)
    return tracker:stop()
  end

  before_each(function()
    at = 100000
    clock = support.fakeClock(at)
    tracker = support.newTracker({ clock = clock, itemFacts = support.fakeItemFacts(FACTS) })
  end)

  local function zones()
    local found = {}
    for _, row in ipairs(tracker:zoneStats()) do
      found[row.zone or "Unknown"] = row.sessions
    end
    return found
  end

  it("renames the current session's, in the capitals Kezan knows", function()
    farm("Winterspring", 3)
    tracker:start("Everlook")
    assert.are.same({ true, "Winterspring", true }, { tracker:setZone(" winterspring ") })
    assert.are.equal("Winterspring", tracker:currentDetail().startZone)
    assert.are.equal("Winterspring", tracker:stop().startZone)
  end)

  it("has the history, the zones, the usual and the price history follow", function()
    local first = farm("Winterspring", 2)
    farm("Winterspring", 2)
    farm("Winterspring", 3)
    local last = farm("Everlook", 4)
    assert.is_nil(tracker:usualHere(tracker:sessionDetail(last.key)))
    assert.are.equal("Everlook", tracker:priceHistory(2589)[4].startZone)

    assert.are.same({ true, "Winterspring", true }, { tracker:setZone("WINTERSPRING", last.key) })

    assert.are.same({ Winterspring = 4 }, zones())
    assert.are.equal("Winterspring", tracker:history()[1].startZone)
    assert.are.equal("Winterspring", tracker:priceHistory(2589)[4].startZone)
    assert.is_truthy(tracker:usualHere(tracker:sessionDetail(last.key)))
    assert.is_nil(tracker:zonePage("Everlook"))
    -- The other session, and what was counted, are as they were.
    assert.are.equal("Winterspring", tracker:sessionDetail(first.key).startZone)
    assert.are.equal(last.total, tracker:sessionDetail(last.key).total)
  end)

  it("takes a name no session has, and says that it is new", function()
    local stopped = farm("Everlook", 4)
    assert.are.same({ true, "Tyr's Hand", false }, { tracker:setZone("Tyr's  Hand", stopped.key) })
    -- Its own zone is no other session's.
    assert.are.same({ true, "tyr's hand", false }, { tracker:setZone("tyr's hand", stopped.key) })
    assert.are.same({ true, "Зимние Ключи", true }, { tracker:setZone("зимние ключи", stopped.key, "Зимние Ключи") })
  end)

  it("refuses with no session, no name, no such session, and for a raid night", function()
    local function reason(ok, text)
      assert.is_nil(ok)
      return text
    end
    assert.are.equal("There is no session to give a zone.", reason(tracker:setZone("Felwood")))
    assert.are.equal("That session is not in the history.", reason(tracker:setZone("Felwood", "none")))
    tracker:start("Burning Steppes")
    assert.are.equal("Give the zone's name after /kz zone.", reason(tracker:setZone("  ")))
    tracker:markRaidNight(true, "Molten Core")
    assert.are.equal("A raid night goes by its raid, not by a zone.", reason(tracker:setZone("Felwood")))
    assert.are.equal("Burning Steppes", tracker:currentSession().startZone)
  end)
end)
