local support = require("spec.support.tracker")

-- Drops across session time (#74): a session's quarter hours of active
-- time, and each mob's, kept in the history.

local LINEN = support.itemLink(2589, "Linen Cloth")
local LEATHER = support.itemLink(2318, "Light Leather")
local POTION = support.itemLink(118, "Minor Healing Potion")
local CLAM = support.itemLink(5523, "Small Barnacled Clam")

local BANDIT = 116
local KOBOLD = 6

local function creature(npcID, spawn)
  return ("Creature-0-5250-0-1429-%d-%s"):format(npcID, spawn)
end

local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

local function newTracker(ports)
  ports = ports or {}
  ports.itemFacts = ports.itemFacts or support.fakeItemFacts({
    [LINEN] = vendorItem(2589, 10),
    [LEATHER] = vendorItem(2318, 25),
    [POTION] = vendorItem(118, 20),
    [CLAM] = vendorItem(5523, 3),
  })
  return support.newTracker(ports)
end

local function item(guid, link, quantity)
  return { guid = guid, link = link, quantity = quantity }
end

local function loot(tracker, link, quantity)
  tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and quantity > 1 and "x" .. quantity or ""))
end

-- A bandit killed whose corpse gives one Linen.
local function killBandit(tracker, spawn)
  tracker:lootSources(nil, { item(creature(BANDIT, spawn), LINEN, 1) })
  loot(tracker, LINEN)
end

local function currentOf(savedState)
  return savedState.currentSessions["Farmer-Realm"]
end

describe("a session's quarter hours", function()
  it("files a corpse in its kill's quarter hour, though its chat line comes in the next", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    clock.set(899)
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    clock.set(901)
    loot(tracker, LINEN)

    local buckets = currentOf(savedState).mobs[BANDIT].timeBuckets
    assert.are.same({ kills = 1, corpses = 1 }, { kills = buckets[1].kills, corpses = buckets[1].corpses })
    assert.is_nil(buckets[2])
  end)

  it("keeps kills, coin, drops and corpses by active time, across a pause and a reload", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    clock.set(100)
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 2), { guid = creature(BANDIT, "A1"), coin = true,
      quantity = 50 } })
    loot(tracker, LINEN, 2)
    tracker:chatLine("coin", "You loot 50 Copper")
    clock.set(800)
    tracker:pause()
    clock.set(5000)
    tracker:resume()
    -- Active time 1000: the second quarter hour.
    clock.set(5200)
    killBandit(tracker, "A2")
    clock.set(5300)
    tracker:gameUnloading()
    clock.set(9000)
    local later = newTracker({ savedState = savedState, clock = clock })
    later:gameLoaded("reload")
    -- Active time 1100 + 800 = 1900: the third.
    clock.set(9800)
    killBandit(later, "A3")

    assert.are.same({
      [1] = { kills = 1, coin = 50, items = { [LINEN] = 2 }, corpses = 1 },
      [2] = { kills = 1, coin = 0, items = { [LINEN] = 1 }, corpses = 1 },
      [3] = { kills = 1, coin = 0, items = { [LINEN] = 1 }, corpses = 1 },
    }, currentOf(savedState).timeBuckets)
    assert.are.same({
      [1] = { kills = 1, drops = { [LINEN] = 1 }, corpses = 1 },
      [2] = { kills = 1, drops = { [LINEN] = 1 }, corpses = 1 },
      [3] = { kills = 1, drops = { [LINEN] = 1 }, corpses = 1 },
    }, currentOf(savedState).mobs[BANDIT].timeBuckets)
  end)

  it("counts nothing while paused", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    tracker:pause()
    killBandit(tracker, "A1")
    tracker:chatLine("coin", "You loot 5 Copper")
    assert.is_nil(currentOf(savedState).timeBuckets)
  end)

  it("counts a corpse once however many items it gave, and skinning or Pick Pocket as no drop", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    local guid = creature(BANDIT, "A1")
    tracker:lootSources(nil, { item(guid, LINEN, 1), item(guid, POTION, 1) })
    loot(tracker, LINEN)
    loot(tracker, POTION)
    tracker:lootSources("skinning", { item(guid, LEATHER, 1) })
    loot(tracker, LEATHER)
    -- A corpse that gave nothing but its skin.
    local skinned = creature(BANDIT, "A2")
    tracker:lootSources(nil, { { guid = skinned, coin = true, quantity = 5 } })
    tracker:chatLine("coin", "You loot 5 Copper")
    tracker:lootSources("skinning", { item(skinned, LEATHER, 1) })
    loot(tracker, LEATHER)
    tracker:lootSources("pickpocket", { item(creature(KOBOLD, "B1"), POTION, 1) })
    loot(tracker, POTION)

    local session = currentOf(savedState)
    assert.are.same({
      [1] = { kills = 2, coin = 5, items = { [LINEN] = 1, [POTION] = 2, [LEATHER] = 2 }, corpses = 1 },
    }, session.timeBuckets)
    assert.are.same({ [1] = { kills = 2, drops = { [LINEN] = 1, [POTION] = 1 }, corpses = 1 } },
      session.mobs[BANDIT].timeBuckets)
    assert.is_nil(session.mobs[KOBOLD])
  end)

  it("takes an opened item out of the newest quarter hour that holds it", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    loot(tracker, CLAM, 2)
    clock.set(1000)
    loot(tracker, CLAM)
    clock.set(1100)
    tracker:lootWindowOpened(5523)
    tracker:lootWindowClosed()
    tracker:lootWindowOpened(5523)
    tracker:lootWindowClosed()

    local buckets = currentOf(savedState).timeBuckets
    assert.are.same({}, buckets[2].items)
    assert.are.same({ [CLAM] = 1 }, buckets[1].items)
  end)

  it("keeps the last quarter hours together: the mob's from 60 minutes, the session's from 705", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    clock.set(4 * 3600)
    killBandit(tracker, "A1")
    clock.set(13 * 3600)
    killBandit(tracker, "A2")

    local session = currentOf(savedState)
    assert.are.same({ 5 }, (function()
      local keys = {}
      for index in pairs(session.mobs[BANDIT].timeBuckets) do
        table.insert(keys, index)
      end
      return keys
    end)())
    assert.are.equal(2, session.mobs[BANDIT].timeBuckets[5].kills)
    assert.are.equal(1, session.timeBuckets[17].kills)
    assert.are.equal(1, session.timeBuckets[48].kills)
    assert.are.equal("705+ min", support.loadCore().SessionTime.label(48))
  end)

  it("is kept at stop, and the detail gives one row per quarter hour at the session's item values", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    for spawn = 1, 4 do
      killBandit(tracker, "A" .. spawn)
    end
    tracker:lootSources(nil, { { guid = creature(BANDIT, "A5"), coin = true, quantity = 30 } })
    tracker:chatLine("coin", "You loot 30 Copper")
    -- Nothing in the second quarter hour; the third has 300 seconds.
    clock.set(2100)
    killBandit(tracker, "A6")
    tracker:stop()

    local stored = savedState.history[1]
    assert.are.equal(1, stored.timeBuckets[3].kills)
    local detail = tracker:latestDetail()
    assert.are.same({
      {
        index = 1, label = "0–15 min", activeTime = 900, kills = 5, coin = 30, value = 70, gph = 280,
        corpses = 4, corpsesPer100 = 80,
      },
      {
        index = 2, label = "15–30 min", activeTime = 900, kills = 0, coin = 0, value = 0, gph = 0, corpses = 0,
      },
      {
        index = 3, label = "30–45 min", activeTime = 300, kills = 1, coin = 0, value = 10, gph = 120,
        corpses = 1, corpsesPer100 = 100,
      },
    }, detail.overTime)
  end)

  it("gives the current session's rows too", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    killBandit(tracker, "A1")
    clock.set(600)
    local rows = tracker:currentDetail().overTime
    assert.are.equal(1, #rows)
    assert.are.equal(600, rows[1].activeTime)
    assert.are.equal(60, rows[1].gph)
  end)

  it("starts the rows of a session running before quarter hours were kept where they began", function()
    local savedState, clock = {}, support.fakeClock(10000)
    -- Paused at 40 minutes of active time, saved before quarter hours.
    savedState.currentSessions = { ["Farmer-Realm"] = {
      state = "paused", startedAt = 0, runStartedAt = 0, accumulatedSeconds = 2400,
      rawGold = 0, unreadableLines = 0, items = {}, spending = {}, consumed = {},
    } }
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:gameLoaded("login")
    tracker:resume()
    clock.set(10100)
    killBandit(tracker, "A1")
    clock.set(10600)
    tracker:stop()

    local rows = tracker:latestDetail().overTime
    assert.are.equal(2, #rows)
    assert.are.equal("30–45 min", rows[1].label)
    assert.are.equal(300, rows[1].activeTime)
    assert.are.equal(1, rows[1].kills)
    assert.are.equal(120, rows[1].gph)
    assert.are.equal("45–60 min", rows[2].label)
    assert.are.equal(300, rows[2].activeTime)
  end)

  it("keeps all of a session's rows from the start when it began with them", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    clock.set(2400)
    tracker:gameUnloading()
    local later = newTracker({ savedState = savedState, clock = clock })
    later:gameLoaded("reload")
    clock.set(2500)
    killBandit(later, "A1")
    later:stop()

    local rows = later:latestDetail().overTime
    assert.are.equal(3, #rows)
    assert.are.equal("0–15 min", rows[1].label)
    assert.are.equal(900, rows[1].activeTime)
  end)

  it("values an item opened since at 0", function()
    local ns = support.loadCore()
    local rows = ns.SessionTime.rows({
      activeTime = 900, items = {},
      timeBuckets = { [1] = { kills = 0, coin = 0, items = { [CLAM] = 1 }, corpses = 0 } },
    })
    assert.are.equal(0, rows[1].value)
  end)

  it("gives no rows for a session stored before quarter hours were kept", function()
    local stored = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 0, total = 0, gph = 0, unreadableLines = 0, items = {},
      kills = 3, mobs = { [BANDIT] = { kills = 3, coin = 0, items = {} } },
    }
    local tracker = newTracker({ savedState = { history = { stored } } })
    assert.is_nil(tracker:latestDetail().overTime)
    assert.is_nil(tracker:mobOverTime(BANDIT))
  end)
end)

describe("a mob over session time", function()
  local ns = support.loadCore()
  local SessionTime = ns.SessionTime

  it("says too few kills to tell under 50 kills in either band", function()
    assert.are.equal(SessionTime.TOO_FEW,
      SessionTime.test({ kills = 49, corpses = 20 }, { kills = 100, corpses = 50 }))
    assert.are.equal(SessionTime.TOO_FEW, SessionTime.test({ kills = 100, corpses = 20 }, nil))
  end)

  it("says no sign of a change when |z| is under 2", function()
    local verdict, z = SessionTime.test({ kills = 100, corpses = 50 }, { kills = 100, corpses = 45 })
    assert.are.equal(SessionTime.NO_CHANGE, verdict)
    assert.is_true(math.abs(z + 0.708) < 0.001)
    assert.are.equal(SessionTime.NO_CHANGE,
      SessionTime.test({ kills = 60, corpses = 60 }, { kills = 60, corpses = 60 }))
  end)

  it("counts no band's corpses past its kills, as an older session's can be", function()
    assert.are.equal(SessionTime.NO_CHANGE,
      SessionTime.test({ kills = 60, corpses = 55 }, { kills = 50, corpses = 51 }))
    assert.are.equal(SessionTime.FEWER_LATE,
      SessionTime.test({ kills = 51, corpses = 52 }, { kills = 500, corpses = 400 }))
  end)

  it("lets the exact test decide when either band expects under 5 corpses with, or without, a drop", function()
    -- Fisher's two-sided p is 0.117 for both: no change, though |z| > 2.
    assert.are.equal(SessionTime.NO_CHANGE,
      SessionTime.test({ kills = 50, corpses = 4 }, { kills = 50, corpses = 0 }))
    assert.are.equal(SessionTime.NO_CHANGE,
      SessionTime.test({ kills = 50, corpses = 50 }, { kills = 50, corpses = 46 }))
    -- Lopsided bands: 99% of 2000 against 90% of 100 (p 5e-7) and 80% of 50.
    assert.are.equal(SessionTime.FEWER_LATE,
      SessionTime.test({ kills = 2000, corpses = 1980 }, { kills = 100, corpses = 90 }))
    assert.are.equal(SessionTime.FEWER_LATE,
      SessionTime.test({ kills = 2000, corpses = 1980 }, { kills = 50, corpses = 40 }))
    assert.are.equal(SessionTime.FEWER_LATE,
      SessionTime.test({ kills = 500, corpses = 495 }, { kills = 500, corpses = 400 }))
  end)

  it("compares its limits in whole numbers, so that corpses with a drop and without count alike", function()
    -- Exactly 5 expected and |z| exactly 2, in both.
    assert.are.equal(SessionTime.FEWER_LATE,
      SessionTime.test({ kills = 50, corpses = 8 }, { kills = 50, corpses = 2 }))
    assert.are.equal(SessionTime.MORE_LATE,
      SessionTime.test({ kills = 50, corpses = 42 }, { kills = 50, corpses = 48 }))
    for first = 0, 60 do
      for last = 0, 90 do
        local verdict = SessionTime.test({ kills = 60, corpses = first }, { kills = 90, corpses = last })
        local mirrored = SessionTime.test({ kills = 60, corpses = 60 - first }, { kills = 90, corpses = 90 - last })
        assert.are.equal(verdict == SessionTime.NO_CHANGE, mirrored == SessionTime.NO_CHANGE,
          ("%d of 60 and %d of 90"):format(first, last))
      end
    end
  end)

  it("says fewer or more drops late in sessions when |z| is 2 or more", function()
    local verdict, z = SessionTime.test({ kills = 100, corpses = 50 }, { kills = 100, corpses = 20 })
    assert.are.equal(SessionTime.FEWER_LATE, verdict)
    assert.is_true(math.abs(z + 4.447) < 0.001)
    assert.are.equal(SessionTime.MORE_LATE,
      SessionTime.test({ kills = 100, corpses = 20 }, { kills = 100, corpses = 50 }))
    assert.are.equal("fewer drops late in sessions", SessionTime.verdictText(SessionTime.FEWER_LATE))
    assert.are.equal("too few kills to tell", SessionTime.verdictText(SessionTime.TOO_FEW))
  end)

  local function stored(character, buckets)
    return {
      character = character, startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 0, total = 0, gph = 0, unreadableLines = 0, items = {},
      kills = 1, mobs = { [BANDIT] = { kills = 1, coin = 0, items = {}, timeBuckets = buckets } },
    }
  end

  it("gathers the history into four bands and compares the first with the last that has kills", function()
    local history = {
      stored("Farmer-Realm", {
        [1] = { kills = 60, drops = {}, corpses = 30 },
        [3] = { kills = 10, drops = {}, corpses = 5 },
        [4] = { kills = 10, drops = {}, corpses = 4 },
      }),
      stored("Farmer-Realm", {
        [1] = { kills = 40, drops = {}, corpses = 20 },
        [5] = { kills = 100, drops = {}, corpses = 20 },
      }),
      stored("Alt-Realm", { [2] = { kills = 8, drops = {}, corpses = 2 } }),
      -- A session from before quarter hours were kept counts in none.
      { character = "Farmer-Realm", startedAt = 0, stoppedAt = 1, activeTime = 1, items = {},
        mobs = { [BANDIT] = { kills = 500, coin = 0, items = {} } } },
    }
    local tracker = newTracker({ savedState = { history = history } })

    local overTime = tracker:mobOverTime(BANDIT)

    assert.are.same({
      { label = "0–15 min", kills = 100, corpses = 50, per100 = 50 },
      { label = "15–30 min", kills = 8, corpses = 2, per100 = 25 },
      { label = "30–60 min", kills = 20, corpses = 9, per100 = 45 },
      { label = "60+ min", kills = 100, corpses = 20, per100 = 20 },
    }, overTime.bands)
    assert.are.equal(SessionTime.FEWER_LATE, overTime.verdict)
    assert.are.equal(4, overTime.compared)
    assert.are.equal(2, tracker:mobOverTime(BANDIT, "Alt-Realm").compared)
    assert.are.equal(SessionTime.TOO_FEW, tracker:mobOverTime(BANDIT, "Alt-Realm").verdict)
    assert.is_nil(tracker:mobOverTime(KOBOLD))
  end)

  it("comes with the mob's drop table, over the same sessions", function()
    local tracker = newTracker()
    tracker:start()
    killBandit(tracker, "A1")
    killBandit(tracker, "A2")
    local overTime = tracker:mobDropTable(BANDIT).overTime
    assert.are.equal(2, overTime.bands[1].kills)
    assert.are.equal(100, overTime.bands[1].per100)
    assert.are.equal(SessionTime.TOO_FEW, overTime.verdict)
    assert.is_nil(tracker:mobDropTable(BANDIT, "Nobody-Realm"))
  end)

  it("compares with the last band of 50 kills or more, not a short stint after it", function()
    local history = {
      stored("Farmer-Realm", {
        [1] = { kills = 500, drops = {}, corpses = 495 },
        [3] = { kills = 500, drops = {}, corpses = 400 },
        [5] = { kills = 3, drops = {}, corpses = 3 },
      }),
    }
    local overTime = newTracker({ savedState = { history = history } }):mobOverTime(BANDIT)
    assert.are.equal(3, overTime.compared)
    assert.are.equal(SessionTime.FEWER_LATE, overTime.verdict)
  end)

  it("compares with an earlier band when no later one has kills", function()
    local history = {
      stored("Farmer-Realm", {
        [1] = { kills = 100, drops = {}, corpses = 50 },
        [2] = { kills = 100, drops = {}, corpses = 48 },
      }),
    }
    local overTime = newTracker({ savedState = { history = history } }):mobOverTime(BANDIT)
    assert.are.equal(2, overTime.compared)
    assert.are.equal(SessionTime.NO_CHANGE, overTime.verdict)
    assert.is_nil(overTime.bands[3].per100)
  end)
end)
