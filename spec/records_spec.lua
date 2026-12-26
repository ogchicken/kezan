local support = require("spec.support.tracker")

local MAIN = "Grimble-Stormreaver"
local ALT = "Fizzle-Stormreaver"
local GOLD = 10000
local MINUTE = 60
local HOUR = 3600
local DAY = 86400

local GHOUL = 8531
local WOLF = 1131
local LOTUS = support.itemLink(13468, "Black Lotus", "ff1eff00")
local TOOTH = support.itemLink(1133, "Wolf Tooth")

local function goldText(copper)
  return ("%dg"):format(copper / GOLD)
end

local function mobName(npcID)
  return ({ [GHOUL] = "Ghoul", [WOLF] = "Wolf" })[npcID] or ("NPC " .. npcID)
end

-- A stopped session as the history keeps it. `fields` gives its figures;
-- by default MAIN's, in Felwood, an hour long, started at `at` and
-- stopped an hour later.
local function stored(at, fields)
  local session = {
    character = MAIN, startZone = "Felwood", startedAt = at, stoppedAt = at + HOUR, activeTime = HOUR,
    gph = 0, netGph = 0, total = 0, net = 0, kills = 0, items = {}, mobs = {}, objects = {},
  }
  for key, value in pairs(fields or {}) do
    session[key] = value
  end
  return session
end

-- The records of `history` by id, and the namespace.
local function recordsOf(history, character, goals)
  local ns = support.loadCore()
  local byID = {}
  local list = ns.Records.list(history, character, goals)
  for _, record in ipairs(list) do
    byID[record.id] = record
  end
  return byID, list, ns
end

local function ids(list)
  local result = {}
  for index, record in ipairs(list) do
    result[index] = record.id
  end
  return result
end

-- Personal records (#78).
describe("personal records", function()
  describe("overall", function()
    it("keeps the best GPH, net GPH, kills, top drop and longest session, each with its session", function()
      local first = stored(1000, {
        gph = 50 * GOLD, netGph = 40 * GOLD, kills = 120, activeTime = 2 * HOUR,
        items = { [LOTUS] = { quantity = 1, itemValue = 80 * GOLD } },
      })
      local second = stored(10000, {
        gph = 70 * GOLD, netGph = 30 * GOLD, kills = 90, startZone = "Winterspring",
        items = { [TOOTH] = { quantity = 30, itemValue = GOLD } },
      })
      local records, _, ns = recordsOf({ first, second })

      assert.are.equal(70 * GOLD, records.gph.value)
      assert.are.equal(ns.StoredSession.key(second), records.gph.key)
      assert.are.equal("Winterspring", records.gph.startZone)
      assert.are.equal(10000, records.gph.startedAt)
      assert.are.equal(40 * GOLD, records.netGph.value)
      assert.are.equal(ns.StoredSession.key(first), records.netGph.key)
      assert.are.equal(120, records.kills.value)
      assert.are.equal(80 * GOLD, records.topDrop.value)
      assert.are.equal(LOTUS, records.topDrop.link)
      assert.are.equal(2 * HOUR, records.longest.value)
    end)

    it("lists the overall records first, then each zone's A to Z", function()
      local _, list = recordsOf({
        stored(1000, { gph = 50 * GOLD, kills = 10, startZone = "Winterspring" }),
        stored(10000, { gph = 70 * GOLD, startZone = "Felwood" }),
      })

      assert.are.same({
        "gph", "netGph", "kills", "longest",
        "zoneGph|Felwood", "zoneNetGph|Felwood", "zoneGph|Winterspring", "zoneNetGph|Winterspring",
      }, ids(list))
    end)

    it("leaves the first session the record on a tie", function()
      local first = stored(1000, { gph = 50 * GOLD })
      local records, _, ns = recordsOf({ first, stored(10000, { gph = 50 * GOLD }) })

      assert.are.equal(ns.StoredSession.key(first), records.gph.key)
    end)

    it("never counts a session under 15 minutes of active time", function()
      local records = recordsOf({
        stored(1000, { gph = 500 * GOLD, activeTime = 15 * MINUTE - 1, kills = 400 }),
        stored(10000, { gph = 50 * GOLD, activeTime = 15 * MINUTE }),
      })

      assert.are.equal(50 * GOLD, records.gph.value)
      assert.is_nil(records.kills)
    end)

    it("counts this character's sessions, or every character's", function()
      local history = {
        stored(1000, { gph = 50 * GOLD }),
        stored(10000, { gph = 90 * GOLD, character = ALT }),
      }

      assert.are.equal(50 * GOLD, recordsOf(history, MAIN).gph.value)
      assert.are.equal(90 * GOLD, recordsOf(history, nil).gph.value)
    end)

    it("reads sessions stored before net gold and kills were counted", function()
      local old = stored(1000, { gph = 30 * GOLD })
      old.netGph, old.net, old.kills, old.mobs, old.objects = nil, nil, nil, nil, nil
      local records, list = recordsOf({ old })

      assert.are.same({ "gph", "longest", "zoneGph|Felwood" }, ids(list))
      assert.are.equal(30 * GOLD, records["zoneGph|Felwood"].value)
    end)

    it("reads a session with no start zone, or edited into nonsense, without an error", function()
      local _, list = recordsOf({
        stored(1000, { gph = 30 * GOLD, startZone = false }),
        "junk",
        { character = MAIN },
      })

      assert.are.same({ "gph", "netGph", "longest" }, ids(list))
    end)

    it("is empty with no sessions", function()
      local _, list = recordsOf({})

      assert.are.same({}, list)
    end)
  end)

  describe("per zone", function()
    it("keeps each start zone's best GPH and best net GPH apart", function()
      local records = recordsOf({
        stored(1000, { gph = 50 * GOLD, netGph = 45 * GOLD, startZone = "Felwood" }),
        stored(10000, { gph = 40 * GOLD, netGph = 38 * GOLD, startZone = "Felwood" }),
        stored(20000, { gph = 30 * GOLD, netGph = 12 * GOLD, startZone = "Tanaris" }),
      })

      assert.are.equal(50 * GOLD, records["zoneGph|Felwood"].value)
      assert.are.equal(45 * GOLD, records["zoneNetGph|Felwood"].value)
      assert.are.equal(30 * GOLD, records["zoneGph|Tanaris"].value)
      assert.are.equal("Tanaris", records["zoneGph|Tanaris"].zone)
      assert.are.equal(12 * GOLD, records["zoneNetGph|Tanaris"].value)
    end)
  end)

  describe("per mob", function()
    -- A session's tally of `kills` kills of a mob that dropped `teeth`
    -- Wolf Teeth worth 1 gold each.
    local function withMob(at, npcID, kills, teeth)
      return stored(at, {
        kills = kills,
        items = { [TOOTH] = { quantity = teeth, itemValue = GOLD } },
        mobs = { [npcID] = { kills = kills, coin = 0, items = { [TOOTH] = teeth } } },
      })
    end

    it("keeps the best value per kill of a mob over sessions with at least 20 kills of it", function()
      local records = recordsOf({
        withMob(1000, WOLF, 19, 190),
        withMob(10000, WOLF, 20, 60),
        withMob(20000, WOLF, 40, 80),
      })

      assert.are.equal(3 * GOLD, records["mob|" .. WOLF].value)
      assert.are.equal(20, records["mob|" .. WOLF].kills)
      assert.are.equal(79, records["mob|" .. WOLF].totalKills)
    end)

    it("has no record for a mob never killed 20 times in one session", function()
      local records = recordsOf({ withMob(1000, WOLF, 19, 190), withMob(10000, WOLF, 19, 190) })

      assert.is_nil(records["mob|" .. WOLF])
    end)

    it("lists the 10 mobs killed most, most kills first", function()
      local history = {}
      for npcID = 1, 12 do
        table.insert(history, withMob(npcID * 10000, npcID, 20 + npcID, 20))
      end
      local _, list = recordsOf(history)

      local mobs = {}
      for _, record in ipairs(list) do
        if record.kind == "mob" then
          table.insert(mobs, record.npcID)
        end
      end
      assert.are.same({ 12, 11, 10, 9, 8, 7, 6, 5, 4, 3 }, mobs)
    end)
  end)

  describe("goals reached", function()
    local function goal(fields)
      local entry = { id = 1, name = "Epic riding", target = 1000 * GOLD, character = MAIN, addedAt = 0 }
      for key, value in pairs(fields) do
        entry[key] = value
      end
      return entry
    end

    it("says how long a goal took and the active time farmed meanwhile", function()
      local history = {
        stored(-DAY, { activeTime = 5 * HOUR }),
        stored(DAY, { activeTime = 20 * HOUR }),
        stored(2 * DAY, { activeTime = 3 * HOUR }),
        stored(3 * DAY, { activeTime = 7 * HOUR, kind = "raid" }),
        stored(4 * DAY, { activeTime = 9 * HOUR, character = ALT }),
        stored(12 * DAY, { activeTime = 4 * HOUR }),
      }
      local records, _, ns = recordsOf(history, MAIN, { goal({ reachedAt = 11 * DAY + 5 * HOUR }) })

      local record = records["goal|1"]
      assert.are.equal(11 * DAY + 5 * HOUR, record.value)
      assert.are.equal(23 * HOUR, record.farmedSeconds)
      assert.are.equal(2, record.sessions)
      assert.are.equal("Epic riding reached in 11 days, 23h farmed", ns.Records.goalText(record))
    end)

    it("counts every character's sessions for a goal of all characters", function()
      local history = {
        stored(DAY, { activeTime = 2 * HOUR }),
        stored(2 * DAY, { activeTime = 3 * HOUR, character = ALT }),
      }
      local allCharacters = goal({ reachedAt = 3 * DAY })
      allCharacters.character = nil
      local records = recordsOf(history, nil, { allCharacters })

      assert.are.equal(5 * HOUR, records["goal|1"].farmedSeconds)
    end)

    it("lists goals reached, in the order reached, after the sessions' records, and leaves out the others", function()
      local _, list, ns = recordsOf({}, MAIN, {
        goal({ id = 1, reachedAt = 5 * DAY }),
        goal({ id = 2, reachedAt = 2 * HOUR, name = "Recipe" }),
        goal({ id = 3 }),
        goal({ id = 4, reachedAt = DAY, character = ALT }),
        -- Reached as it was added: its gold was there already.
        goal({ id = 5, addedAt = 3 * DAY, reachedAt = 3 * DAY }),
        "junk",
      })

      assert.are.same({ "goal|2", "goal|1" }, ids(list))
      assert.are.equal("Recipe reached in 2h, nothing farmed", ns.Records.goalText(list[1]))
    end)

    it("counts goals with tracker:records, from the saved goals", function()
      local clock = support.fakeClock(0)
      local tracker = support.newTracker({
        clock = clock,
        character = MAIN,
        savedState = { goals = { list = { goal({ reachedAt = DAY }) }, nextID = 2 } },
      })

      local list = tracker:records(MAIN)

      assert.are.equal("goal|1", list[1].id)
    end)
  end)

  describe("the line at stop", function()
    local function beaten(history, key)
      local ns = support.loadCore()
      return ns.Records.beaten(history, key or ns.StoredSession.key(history[#history])), ns
    end

    it("names a record the session beat, with the value it beat", function()
      local list, ns = beaten({
        stored(1000, { gph = 60 * GOLD, netGph = 61 * GOLD }),
        stored(10000, { gph = 50 * GOLD, netGph = 74 * GOLD }),
      })

      assert.are.same({ "netGph" }, ids(list))
      assert.are.equal(61 * GOLD, list[1].previous)
      assert.are.equal("New record: best net GPH, 74g/h (was 61g/h)",
        ns.Records.beatenText(list[1], goldText, mobName))
    end)

    it("says a zone's record when the overall one stands, GPH and net GPH in one line", function()
      local list, ns = beaten({
        stored(1000, { gph = 90 * GOLD, netGph = 90 * GOLD, startZone = "Tanaris" }),
        stored(5000, { gph = 65 * GOLD, netGph = 61 * GOLD }),
        stored(10000, { gph = 80 * GOLD, netGph = 74 * GOLD }),
      })

      assert.are.same({ "zoneGph|Felwood" }, ids(list))
      assert.are.equal("New record: best GPH in Felwood, 80g/h (was 65g/h), and net GPH, 74g/h (was 61g/h)",
        ns.Records.beatenText(list[1], goldText, mobName))
    end)

    it("says nothing for a gain under 1%", function()
      assert.are.same({}, beaten({
        stored(1000, { gph = 1000, netGph = -1000, activeTime = 200 * MINUTE }),
        stored(100000, { gph = 1009, netGph = -991, activeTime = 201 * MINUTE }),
      }))
      assert.are.same({ "gph" }, ids((beaten({
        stored(1000, { gph = 1000, netGph = -1000 }),
        stored(100000, { gph = 1010, netGph = -990 }),
      }))))
    end)

    it("says nothing for a record set for the first time, nor for one only equalled", function()
      local list = beaten({
        stored(1000, { gph = 60 * GOLD, netGph = 50 * GOLD }),
        stored(10000, { gph = 60 * GOLD, netGph = 50 * GOLD, startZone = "Tanaris" }),
      })

      assert.are.same({}, list)
    end)

    it("says nothing for the first session of all", function()
      assert.are.same({}, beaten({ stored(1000, { gph = 60 * GOLD, kills = 50 }) }))
    end)

    it("says nothing for a session under 15 minutes, nor counts one as the record to beat", function()
      assert.are.same({}, beaten({
        stored(1000, { gph = 60 * GOLD }),
        stored(10000, { gph = 90 * GOLD, activeTime = 14 * MINUTE }),
      }))
      assert.are.same({}, beaten({
        stored(1000, { gph = 90 * GOLD, activeTime = 14 * MINUTE }),
        stored(10000, { gph = 60 * GOLD }),
      }))
    end)

    it("says three lines at most", function()
      local list = beaten({
        stored(1000, {
          gph = 10 * GOLD, netGph = 10 * GOLD, kills = 10, items = { [TOOTH] = { quantity = 9, itemValue = GOLD } },
        }),
        stored(10000, {
          gph = 20 * GOLD, netGph = 20 * GOLD, kills = 20, activeTime = 2 * HOUR,
          items = { [TOOTH] = { quantity = 1, itemValue = 2 * GOLD } },
        }),
      })

      assert.are.same({ "gph", "kills", "topDrop" }, ids(list))
    end)

    it("compares with its own character's records alone", function()
      local list = beaten({
        stored(1000, { gph = 90 * GOLD, character = ALT }),
        stored(5000, { gph = 40 * GOLD }),
        stored(10000, { gph = 60 * GOLD }),
      })

      assert.are.same({ "gph" }, ids(list))
      assert.are.equal(40 * GOLD, list[1].previous)
    end)

    it("compares with the sessions stopped before it, not after", function()
      local history = {
        stored(1000, { gph = 40 * GOLD }),
        stored(5000, { gph = 60 * GOLD }),
        stored(10000, { gph = 90 * GOLD }),
      }
      local ns = support.loadCore()

      local list = ns.Records.beaten(history, ns.StoredSession.key(history[2]))

      assert.are.same({ "gph" }, ids(list))
    end)

    it("names a mob's record and the kills and time records", function()
      local list, ns = beaten({
        stored(1000, {
          kills = 30, activeTime = HOUR, items = { [TOOTH] = { quantity = 30, itemValue = GOLD } },
          mobs = { [GHOUL] = { kills = 30, coin = 0, items = { [TOOTH] = 30 } } },
        }),
        stored(10000, {
          kills = 40, activeTime = 2 * HOUR, items = { [TOOTH] = { quantity = 80, itemValue = 2 * GOLD } },
          mobs = { [GHOUL] = { kills = 40, coin = 0, items = { [TOOTH] = 80 } } },
        }),
      })

      assert.are.same({ "kills", "topDrop", "longest" }, ids(list))
      assert.are.equal("New record: most kills in a session, 40 kills (was 30 kills)",
        ns.Records.beatenText(list[1], goldText, mobName))
      assert.are.equal("New record: longest session, 2h (was 1h)", ns.Records.beatenText(list[3], goldText, mobName))
      local mob = ns.Records.list({ stored(10000, {
        kills = 40, items = { [TOOTH] = { quantity = 80, itemValue = GOLD } },
        mobs = { [GHOUL] = { kills = 40, coin = 0, items = { [TOOTH] = 80 } } },
      }) })[8]
      assert.are.equal("mob|" .. GHOUL, mob.id)
      mob.previous = GOLD
      assert.are.equal("New record: best value per kill: Ghoul, 2g (was 1g)",
        ns.Records.beatenText(mob, goldText, mobName))
    end)

    it("is empty for a key no session has", function()
      assert.are.same({}, beaten({ stored(1000, { gph = GOLD }) }, "nobody|1|2"))
    end)

    it("reads the sessions a tracker stopped", function()
      local clock = support.fakeClock(0)
      local tracker = support.newTracker({ clock = clock, character = MAIN })
      for _, coin in ipairs({ "You loot 10 Gold", "You loot 20 Gold" }) do
        tracker:start("Felwood")
        tracker:chatLine("coin", coin)
        clock.set(clock.now() + HOUR)
        tracker:stop()
        clock.set(clock.now() + HOUR)
      end

      local key = tracker:history()[1].key
      local list = tracker:recordsBeaten(key)

      assert.are.same({ "gph" }, ids(list))
      assert.are.equal(10 * GOLD, list[1].previous)
      assert.are.equal(10 * GOLD, list[1].net.previous)
      assert.are.equal(20 * GOLD, tracker:records(MAIN)[1].value)
    end)
  end)

  describe("of a re-priced session", function()
    it("take its figures as re-priced, top drop and GPH alike", function()
      local clock = support.fakeClock(0)
      local prices = support.fakePriceSource({ [LOTUS] = { copper = 100 * GOLD, ageDays = 0 } })
      local itemFacts = support.fakeItemFacts({
        [LOTUS] = { itemID = 13468, quality = 2, soulbound = false, vendorValue = 0 },
      })
      local tracker = support.newTracker({ clock = clock, character = MAIN, priceSource = prices,
        itemFacts = itemFacts })
      tracker:start("Felwood")
      tracker:chatLine("loot", "You receive loot: " .. LOTUS)
      clock.set(HOUR)
      local key = tracker:stop().key
      prices.set(LOTUS, 40 * GOLD, 0)

      tracker:reprice(key)

      local byID = {}
      for _, record in ipairs(tracker:records(MAIN)) do
        byID[record.id] = record
      end
      assert.are.equal(40 * GOLD, byID.gph.value)
      assert.are.equal(40 * GOLD, byID.topDrop.value)
    end)
  end)

  describe("as read", function()
    it("say one kill in the singular", function()
      local ns = support.loadCore()

      assert.are.equal("1 kill", ns.Records.valueText({ kind = ns.Records.KILLS, value = 1 }, goldText))
      assert.are.equal("212 kills", ns.Records.valueText({ kind = ns.Records.KILLS, value = 212 }, goldText))
    end)
  end)
end)
