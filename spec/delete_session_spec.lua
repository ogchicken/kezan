local support = require("spec.support.tracker")

-- Stops one session for `tracker`, started in `zone` at the clock's time
-- and running `seconds`.
local function farm(tracker, clock, zone, seconds)
  tracker:start(zone)
  clock.set(clock.now() + seconds)
  tracker:stop()
end

-- The start zone of each history row, newest first.
local function zones(rows)
  local list = {}
  for _, row in ipairs(rows) do
    table.insert(list, row.startZone)
  end
  return list
end

-- tracker:deleteSession(key), the History section's Delete (spec #21,
-- "Tracker interface").
describe("deleting a session", function()
  it("removes only that session from the history", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Elwynn Forest", 600)
    farm(tracker, clock, "Westfall", 600)
    farm(tracker, clock, "Duskwood", 600)

    assert.is_true(tracker:deleteSession(tracker:history()[2].key))

    assert.are.same({ "Duskwood", "Elwynn Forest" }, zones(tracker:history()))
  end)

  it("leaves the other sessions' keys and details as they were", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Elwynn Forest", 600)
    farm(tracker, clock, "Westfall", 600)
    farm(tracker, clock, "Duskwood", 600)
    local rows = tracker:history()
    local newest = tracker:sessionDetail(rows[1].key)
    local oldest = tracker:sessionDetail(rows[3].key)

    tracker:deleteSession(rows[2].key)

    assert.are.same(newest, tracker:sessionDetail(rows[1].key))
    assert.are.same(oldest, tracker:sessionDetail(rows[3].key))
    local after = tracker:history()
    assert.are.same({ rows[1].key, rows[3].key }, { after[1].key, after[2].key })
  end)

  it("keeps the deletion in saved state", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock, savedState = savedState })
    farm(tracker, clock, "Elwynn Forest", 600)
    farm(tracker, clock, "Westfall", 600)

    tracker:deleteSession(tracker:history()[1].key)
    local later = support.newTracker({ clock = clock, savedState = savedState })

    assert.are.same({ "Elwynn Forest" }, zones(later:history()))
  end)

  it("makes the latest detail the previous session when the latest is deleted", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local main = support.newTracker({ clock = clock, savedState = savedState, character = "Grimble-Stormreaver" })
    local alt = support.newTracker({ clock = clock, savedState = savedState, character = "Fizzle-Stormreaver" })
    farm(main, clock, "Elwynn Forest", 600)
    farm(alt, clock, "Westfall", 600)
    farm(main, clock, "Duskwood", 600)

    main:deleteSession(main:latestDetail().key)

    assert.are.equal("Elwynn Forest", main:latestDetail().startZone)
  end)

  it("refuses a key no session has, including one already deleted", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Elwynn Forest", 600)
    farm(tracker, clock, "Westfall", 600)
    local key = tracker:history()[1].key
    tracker:deleteSession(key)

    local deletedAgain, againReason = tracker:deleteSession(key)
    local unknown, unknownReason = tracker:deleteSession("no such session")

    assert.is_nil(deletedAgain)
    assert.are.equal("That session is not in the history.", againReason)
    assert.is_nil(unknown)
    assert.are.equal("That session is not in the history.", unknownReason)
    assert.are.same({ "Elwynn Forest" }, zones(tracker:history()))
  end)

  it("leaves the current session as it is", function()
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Elwynn Forest", 600)
    tracker:start("Westfall")
    tracker:chatLine("coin", "You loot 2 Silver")
    clock.set(clock.now() + 300)
    local before = tracker:frameFigures()

    tracker:deleteSession(tracker:history()[1].key)

    assert.are.same(before, tracker:frameFigures())
    assert.are.same({}, tracker:history())
    clock.set(clock.now() + 300)
    tracker:stop()
    assert.are.same({ "Westfall" }, zones(tracker:history()))
  end)
end)

-- tracker:deleteSessions(keys), "Delete old..." of the History section.
describe("deleting several sessions at once", function()
  it("removes only those named, and says how many it removed", function()
    local savedState = {}
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock, savedState = savedState })
    for _, zone in ipairs({ "Elwynn Forest", "Westfall", "Duskwood", "Redridge" }) do
      farm(tracker, clock, zone, 600)
    end
    local rows = tracker:history()
    local newest = tracker:sessionDetail(rows[1].key)

    assert.are.equal(2, tracker:deleteSessions({ rows[4].key, rows[2].key, "no such session" }))

    assert.are.same({ "Redridge", "Westfall" }, zones(tracker:history()))
    assert.are.same(newest, tracker:sessionDetail(rows[1].key))
    assert.are.same({ "Redridge", "Westfall" },
      zones(support.newTracker({ clock = clock, savedState = savedState }):history()))
    assert.are.equal(0, tracker:deleteSessions({ rows[2].key }))
    assert.are.equal(0, tracker:deleteSessions({}))
  end)

  it("leaves the current session, the sales and the ledger as they are", function()
    local savedState = { sales = { postings = { { id = 1 } } }, ledger = { totals = {} } }
    local clock = support.fakeClock(1000)
    local tracker = support.newTracker({ clock = clock, savedState = savedState })
    farm(tracker, clock, "Elwynn Forest", 600)
    local key = tracker:history()[1].key
    tracker:start("Westfall")
    tracker:chatLine("coin", "You loot 2 Silver")
    local before = tracker:frameFigures()

    assert.are.equal(1, tracker:deleteSessions({ key }))

    assert.are.same({}, tracker:history())
    assert.are.same(before, tracker:frameFigures())
    assert.are.same({ postings = { { id = 1 } } }, savedState.sales)
    assert.are.same({ totals = {} }, savedState.ledger)
  end)
end)
