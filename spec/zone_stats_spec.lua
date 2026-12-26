local support = require("spec.support.tracker")

-- Stops a session of `tracker` that started in `zone` at `startedAt`, ran
-- for `seconds` of active time and looted `coinLine`, when given (a
-- YOU_LOOT_MONEY line such as "You loot 1 Gold").
local function farm(tracker, clock, zone, startedAt, seconds, coinLine)
  clock.set(startedAt)
  tracker:start(zone)
  if coinLine then
    tracker:chatLine("coin", coinLine)
  end
  clock.set(startedAt + seconds)
  tracker:stop()
end

-- The zone of each row, in order, "?" standing for an unknown zone.
local function zones(rows)
  local list = {}
  for index, row in ipairs(rows) do
    list[index] = row.zone or "?"
  end
  return list
end

-- tracker:zoneStats(character), what the main window's Zones section
-- shows (#36): the history grouped by start zone.
describe("the per-zone comparison", function()
  it("groups the stopped sessions by start zone, one row per zone", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Elwynn Forest", 1000, 600, "You loot 1 Gold")
    farm(tracker, clock, "Westfall", 2000, 1200, "You loot 50 Silver")
    farm(tracker, clock, "Elwynn Forest", 5000, 3000)

    assert.are.same({
      {
        zone = "Westfall",
        sessions = 1,
        activeTime = 1200,
        total = 5000,
        gph = 15000,
        bestGph = 15000,
        lastPlayedAt = 2000,
        netGph = 15000,
        deaths = 0,
        isShort = false,
        isUnranked = false,
        toCheck = 0,
      },
      {
        zone = "Elwynn Forest",
        sessions = 2,
        activeTime = 3600,
        total = 10000,
        gph = 10000,
        bestGph = 0,
        lastPlayedAt = 5000,
        netGph = 10000,
        deaths = 0,
        isShort = false,
        isUnranked = false,
        toCheck = 0,
      },
    }, tracker:zoneStats())
  end)

  it("takes a zone's GPH over its total active time, not as the mean of its sessions' GPH", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    -- 60000 per hour for 10 minutes, then nothing for 50 minutes: 1 gold
    -- in an hour, where the mean of the two would be 30000.
    farm(tracker, clock, "Stranglethorn Vale", 1000, 600, "You loot 1 Gold")
    farm(tracker, clock, "Stranglethorn Vale", 2000, 3000)

    local row = tracker:zoneStats()[1]

    assert.are.equal(10000, row.gph)
  end)

  it("rounds a zone's GPH down to whole copper, as a session's", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Duskwood", 1000, 7, "You loot 1 Copper")

    local row = tracker:zoneStats()[1]

    assert.are.equal(514, row.gph)
  end)

  it("gives each zone the GPH of its best single session", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Tanaris", 1000, 3600, "You loot 2 Gold")
    farm(tracker, clock, "Tanaris", 5000, 2400, "You loot 1 Gold")
    farm(tracker, clock, "Tanaris", 8000, 900, "You loot 10 Silver")

    local row = tracker:zoneStats()[1]

    assert.are.equal(20000, row.bestGph)
  end)

  it("gives no best GPH to a session too short to set a record", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Tanaris", 1000, 899, "You loot 1 Gold")
    assert.is_nil(tracker:zoneStats()[1].bestGph)

    farm(tracker, clock, "Tanaris", 5000, 900, "You loot 1 Silver")
    assert.are.equal(400, tracker:zoneStats()[1].bestGph)
  end)

  it("lists the zones played under 15 minutes in all after the others, and marks them", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Azshara", 1000, 60, "You loot 9 Gold")
    farm(tracker, clock, "Silithus", 2000, 60, "You loot 20 Gold")
    farm(tracker, clock, "Westfall", 3000, 450, "You loot 1 Copper")
    farm(tracker, clock, "Westfall", 4000, 450)

    local rows = tracker:zoneStats()

    assert.are.same({ "Westfall", "Silithus", "Azshara" }, zones(rows))
    assert.are.same({ false, true, true }, { rows[1].isShort, rows[2].isShort, rows[3].isShort })
  end)

  it("gives a zone whose sessions all lost gold the GPH of the one that lost least", function()
    local ZoneStats = support.loadCore().ZoneStats
    local function lost(gph, startedAt)
      return { character = "Farmer-Realm", startZone = "Tanaris", startedAt = startedAt, activeTime = 3600,
        total = gph, gph = gph }
    end

    local row = ZoneStats.rows({ lost(-20000, 1000), lost(-5000, 5000), lost(-9000, 9000) })[1]

    assert.are.equal(-5000, row.bestGph)
  end)

  it("lists the zones with the highest GPH first", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Westfall", 1000, 3600, "You loot 1 Gold")
    farm(tracker, clock, "Winterspring", 5000, 3600, "You loot 9 Gold")
    farm(tracker, clock, "Burning Steppes", 9000, 3600, "You loot 4 Gold")

    assert.are.same({ "Winterspring", "Burning Steppes", "Westfall" }, zones(tracker:zoneStats()))
  end)

  it("orders zones of equal GPH by name, with an unknown zone last", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Westfall", 1000, 600)
    farm(tracker, clock, nil, 2000, 600)
    farm(tracker, clock, "Duskwood", 3000, 600)

    assert.are.same({ "Duskwood", "Westfall", "?" }, zones(tracker:zoneStats()))
  end)

  it("groups every session whose start zone is unknown into one row, its zone nil", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, nil, 1000, 600, "You loot 1 Gold")
    farm(tracker, clock, nil, 2000, 600)

    assert.are.same({
      {
        sessions = 2,
        activeTime = 1200,
        total = 10000,
        gph = 30000,
        lastPlayedAt = 2000,
        netGph = 30000,
        deaths = 0,
        isShort = false,
        isUnranked = false,
        toCheck = 0,
      },
    }, tracker:zoneStats())
  end)

  it("covers every character when no character is given, and only that character's sessions when one is", function()
    local savedState = {}
    local clock = support.fakeClock(0)
    local main = support.newTracker({ clock = clock, savedState = savedState, character = "Grimble-Stormreaver" })
    local alt = support.newTracker({ clock = clock, savedState = savedState, character = "Fizzle-Stormreaver" })
    farm(main, clock, "Elwynn Forest", 1000, 600, "You loot 1 Gold")
    farm(alt, clock, "Elwynn Forest", 2000, 600)
    farm(alt, clock, "Westfall", 3000, 600)

    local all = main:zoneStats()
    local mine = main:zoneStats("Grimble-Stormreaver")
    local alts = main:zoneStats("Fizzle-Stormreaver")

    assert.are.same({ "Elwynn Forest", "Westfall" }, zones(all))
    assert.are.equal(2, all[1].sessions)
    assert.are.same({
      {
        zone = "Elwynn Forest",
        sessions = 1,
        activeTime = 600,
        total = 10000,
        gph = 60000,
        lastPlayedAt = 1000,
        netGph = 60000,
        deaths = 0,
        isShort = true,
        isUnranked = true,
        toCheck = 0,
      },
    }, mine)
    assert.are.same({ "Elwynn Forest", "Westfall" }, zones(alts))
    assert.are.equal(1, alts[1].sessions)
    assert.are.same({}, main:zoneStats("Nobody-Stormreaver"))
  end)

  it("is empty when no session has been stopped", function()
    assert.are.same({}, support.newTracker():zoneStats())
  end)

  it("leaves out the current session, running or paused", function()
    local savedState = {}
    local clock = support.fakeClock(0)
    local main = support.newTracker({ clock = clock, savedState = savedState, character = "Grimble-Stormreaver" })
    local alt = support.newTracker({ clock = clock, savedState = savedState, character = "Fizzle-Stormreaver" })
    farm(main, clock, "Elwynn Forest", 1000, 600)
    main:start("Westfall")
    alt:start("Duskwood")
    alt:pause()
    clock.set(2000)

    assert.are.same({ "Elwynn Forest" }, zones(main:zoneStats()))
  end)

  it("gives a zone whose sessions add up to no active time a GPH of 0", function()
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock })
    farm(tracker, clock, "Silithus", 1000, 0, "You loot 3 Gold")

    assert.are.same({
      {
        zone = "Silithus",
        sessions = 1,
        activeTime = 0,
        total = 30000,
        gph = 0,
        lastPlayedAt = 1000,
        netGph = 0,
        deaths = 0,
        isShort = true,
        isUnranked = true,
        toCheck = 0,
      },
    }, tracker:zoneStats())
  end)

  it("leaves the history as it was", function()
    local savedState = {}
    local clock = support.fakeClock(0)
    local tracker = support.newTracker({ clock = clock, savedState = savedState })
    farm(tracker, clock, "Elwynn Forest", 1000, 600, "You loot 1 Gold")
    local before = tracker:history()

    tracker:zoneStats()

    assert.are.same(before, tracker:history())
    assert.are.equal(1, #savedState.history)
  end)
end)
