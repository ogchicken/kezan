local support = require("spec.support.tracker")

-- Dry streaks and luck (#74): watched items count the kills since they
-- last dropped, and say how often a streak that long happens.

local LINEN = support.itemLink(2589, "Linen Cloth")
local LEATHER = support.itemLink(2318, "Light Leather")
local PATTERN = support.itemLink(14468, "Pattern: Runecloth Bag", "ff1eff00")
local BLADE = support.itemLink(1935, "Assassin's Blade", "ff0070dd")

-- Defias Bandit (NPC 116), Kobold Vermin (NPC 6), and Edwin VanCleef's
-- encounter (ID 639).
local BANDIT = 116
local KOBOLD = 6
local VANCLEEF = 639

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
    [PATTERN] = vendorItem(14468, 1000),
    [BLADE] = vendorItem(1935, 5000),
  })
  return support.newTracker(ports)
end

local function item(guid, link, quantity)
  return { guid = guid, link = link, quantity = quantity }
end

local function loot(tracker, link, quantity)
  return tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and quantity > 1 and "x" .. quantity or ""))
end

-- Kills `count` mobs of `npcID`, each giving one Linen; spawns are named
-- from `prefix`.
local function kill(tracker, npcID, count, prefix)
  for spawn = 1, count do
    tracker:lootSources(nil, { item(creature(npcID, (prefix or "K") .. spawn), LINEN, 1) })
    loot(tracker, LINEN)
  end
end

-- A kill whose corpse gives the pattern.
local function killWithPattern(tracker, npcID, spawn)
  tracker:lootSources(nil, { item(creature(npcID, spawn), PATTERN, 1) })
  return loot(tracker, PATTERN)
end

-- A kill whose corpse gives the blade.
local function killWithBlade(tracker, npcID, spawn)
  tracker:lootSources(nil, { item(creature(npcID, spawn), BLADE, 1) })
  return loot(tracker, BLADE)
end

-- A stopped session in which `kills` bandits died, `withPattern` of them
-- giving the pattern.
local function farmBandits(tracker, kills, withPattern, prefix)
  tracker:start("Westfall")
  for spawn = 1, kills do
    local guid = creature(BANDIT, (prefix or "H") .. spawn)
    if spawn <= withPattern then
      tracker:lootSources(nil, { item(guid, PATTERN, 1) })
      loot(tracker, PATTERN)
    else
      tracker:lootSources(nil, { item(guid, LINEN, 1) })
      loot(tracker, LINEN)
    end
  end
  tracker:stop()
end

describe("a watched item's dry streak", function()
  it("rises per kill of a source mob, only while the session runs", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    farmBandits(tracker, 38, 1)
    local watched = tracker:watch(PATTERN)
    assert.are.same({ BANDIT }, watched.mobs)
    assert.are.equal("history", watched.from)

    tracker:start("Westfall")
    kill(tracker, BANDIT, 3, "A")
    kill(tracker, KOBOLD, 2, "B")
    tracker:pause()
    kill(tracker, BANDIT, 4, "C")

    assert.are.equal(3, tracker:dryKills(14468))
    assert.are.equal(3, savedState.watched[14468].killsSince)
  end)

  it("counts no kill with no session", function()
    local tracker = newTracker()
    farmBandits(tracker, 5, 1)
    tracker:watch(PATTERN)
    kill(tracker, BANDIT, 3)
    assert.are.equal(0, tracker:dryKills(14468))
  end)

  it("ends on the item's drop, kept in the streaks and the longest", function()
    local savedState, clock = {}, support.fakeClock(1000)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    farmBandits(tracker, 38, 1)
    tracker:watch(PATTERN)
    tracker:start("Westfall")
    kill(tracker, BANDIT, 60, "A")
    clock.set(2000)

    local drop = killWithPattern(tracker, BANDIT, "A61")

    local watch = savedState.watched[14468]
    assert.are.same({ 61 }, watch.streaks)
    assert.are.equal(61, watch.longest)
    assert.are.equal(0, watch.killsSince)
    assert.are.equal(2000, watch.lastDropAt)
    assert.are.equal(61, drop.watch.kills)
    assert.is_nil(drop.watch.newSource)
    -- 99 kills over 2 corpses that gave it.
    assert.are.equal(49.5, drop.watch.rate)
    assert.is_true(drop.watch.isRough)
    assert.are.equal("Pattern: Runecloth Bag dropped after 61 kills (your rate 1 in 50)."
      , support.loadCore().Watch.dropText({ link = "Pattern: Runecloth Bag", kills = 61, rate = 49.5 }))
  end)

  it("records a new source: the mob the drop was credited to", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    farmBandits(tracker, 10, 1)
    tracker:watch(PATTERN)
    tracker:start()
    kill(tracker, BANDIT, 4)

    local drop = killWithPattern(tracker, KOBOLD, "Z1")

    assert.are.same({ kind = "mob", id = KOBOLD }, drop.watch.newSource)
    assert.is_true(savedState.watched[14468].sources.mobs[KOBOLD])
    assert.are.same({ 4 }, savedState.watched[14468].streaks)
    kill(tracker, KOBOLD, 2, "Y")
    assert.are.equal(2, tracker:dryKills(14468))
  end)

  it("keeps no streak of 0, as a second drop from the same corpse", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    farmBandits(tracker, 10, 1)
    tracker:watch(PATTERN)
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), PATTERN, 1), item(creature(BANDIT, "A1"), PATTERN, 1) })
    loot(tracker, PATTERN)
    loot(tracker, PATTERN)

    assert.are.same({ 1 }, savedState.watched[14468].streaks)
  end)

  it("keeps the last 50 streaks", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    farmBandits(tracker, 2, 1)
    tracker:watch(PATTERN)
    tracker:start()
    for streak = 1, 55 do
      kill(tracker, BANDIT, 1, "S" .. streak .. "-")
      killWithPattern(tracker, BANDIT, "D" .. streak)
    end

    local streaks = savedState.watched[14468].streaks
    assert.are.equal(50, #streaks)
    for _, kills in ipairs(streaks) do
      assert.are.equal(2, kills)
    end
  end)

  it("lasts across a reload: the watch is account-wide saved state", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    farmBandits(tracker, 5, 1)
    tracker:watch(PATTERN)
    tracker:start()
    kill(tracker, BANDIT, 3)
    tracker:gameUnloading()

    local later = newTracker({ savedState = savedState, character = "Fizzle-Realm" })
    later:gameLoaded("reload")
    later:start()
    kill(later, BANDIT, 2, "F")

    assert.are.equal(5, later:dryKills(14468))
  end)
end)

describe("watching an item", function()
  it("starts from the last mob the current session killed when the history has no drop of it", function()
    local tracker = newTracker()
    tracker:start()
    kill(tracker, KOBOLD, 1)
    kill(tracker, BANDIT, 1, "B")

    local watched = tracker:watch(PATTERN)

    assert.are.equal("lastKill", watched.from)
    assert.are.same({ BANDIT }, watched.mobs)
    kill(tracker, BANDIT, 2, "C")
    assert.are.equal(2, tracker:dryKills(14468))
  end)

  it("starts from the last boss when it died after the last mob", function()
    local clock = support.fakeClock(100)
    local tracker = newTracker({ clock = clock })
    tracker:start("The Deadmines")
    kill(tracker, KOBOLD, 1)
    clock.set(200)
    tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)

    local watched = tracker:watch(BLADE)

    assert.are.equal("lastKill", watched.from)
    assert.are.same({ encounterID = VANCLEEF, name = "Edwin VanCleef" }, watched.encounter)
  end)

  it("waits for its first drop with no kill to go by, then takes its source", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    local watched = tracker:watch(PATTERN)
    assert.is_nil(watched.from)
    assert.is_true(tracker:watchStatus(14468).waiting)

    tracker:start()
    kill(tracker, BANDIT, 3)
    assert.are.equal(0, tracker:dryKills(14468))
    local drop = killWithPattern(tracker, BANDIT, "P1")

    assert.are.same({ kind = "mob", id = BANDIT }, drop.watch.newSource)
    assert.are.same({}, savedState.watched[14468].streaks)
    assert.is_nil(tracker:watchStatus(14468).waiting)
  end)

  it("from a mob's drop table counts that mob alone", function()
    local tracker = newTracker()
    farmBandits(tracker, 5, 1)
    local watched = tracker:watch(PATTERN, nil, KOBOLD)
    assert.are.equal("mob", watched.from)
    tracker:start()
    kill(tracker, BANDIT, 2)
    kill(tracker, KOBOLD, 1, "K")
    assert.are.equal(1, tracker:dryKills(14468))
  end)

  it("keeps the streak of an item watched again, taking a typed rate or a mob", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    farmBandits(tracker, 5, 1)
    tracker:watch(PATTERN)
    tracker:start()
    kill(tracker, BANDIT, 3)

    local again = tracker:watch(PATTERN, 400, KOBOLD)

    assert.is_true(again.already)
    assert.are.equal(3, tracker:dryKills(14468))
    assert.are.equal(400, savedState.watched[14468].rate)
    assert.is_true(savedState.watched[14468].sources.mobs[KOBOLD])
  end)

  it("stops with unwatch", function()
    local tracker = newTracker()
    tracker:watch(PATTERN)
    assert.is_true(tracker:isWatched(14468))
    assert.is_true(tracker:unwatch(14468))
    assert.is_false(tracker:isWatched(14468))
    assert.is_nil(tracker:dryKills(14468))
    local ok, reason = tracker:unwatch(14468)
    assert.is_nil(ok)
    assert.are.equal("That item is not watched.", reason)
    assert.are.same({}, tracker:watchedItems())
  end)

  it("refuses a link that holds no item, and a rate of 1 in 1 or less", function()
    local ok, reason = newTracker():watch("no link")
    assert.is_nil(ok)
    assert.are.equal("That is not an item link.", reason)
    ok, reason = newTracker():watch(PATTERN, 1)
    assert.is_nil(ok)
    assert.are.equal("A rate of 1 in N needs N above 1.", reason)
  end)

  it("lists the first watched first, which the frame shows", function()
    local clock = support.fakeClock(100)
    local tracker = newTracker({ clock = clock })
    assert.is_false(tracker:hasWatched())
    assert.is_nil(tracker:firstWatchStatus())
    tracker:watch(PATTERN)
    clock.set(50)
    tracker:watch(BLADE)
    local items = tracker:watchedItems()
    assert.is_true(tracker:hasWatched())
    assert.are.equal(1935, items[1].itemID)
    assert.are.equal(14468, items[2].itemID)
    assert.are.equal(1935, tracker:firstWatchStatus().itemID)
    assert.are.equal("Assassin's Blade", tracker:firstWatchStatus().name)
  end)
end)

describe("a watched boss drop", function()
  local function deadmines(clock)
    local savedState = {}
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start("The Deadmines")
    tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    tracker:watch(BLADE)
    return tracker, savedState
  end

  it("rises with each boss kill while the session runs, not wipes nor paused kills", function()
    local clock = support.fakeClock(100)
    local tracker, savedState = deadmines(clock)
    for _ = 1, 3 do
      tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
      tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    end
    tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, false)
    tracker:pause()
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)

    assert.are.equal(3, tracker:dryKills(1935))
    assert.are.equal(3, savedState.watched[1935].encounterKills)
  end)

  it("counts a kill whose encounter ID the game left out by its name, and a drop from it", function()
    local clock = support.fakeClock(100)
    local tracker, savedState = deadmines(clock)
    tracker:encounterEnded(nil, "Edwin VanCleef", 1, 5, true)
    tracker:encounterEnded(nil, "Mr. Smite", 1, 5, true)
    tracker:encounterEnded(nil, nil, 1, 5, true)
    assert.are.equal(1, tracker:dryKills(1935))
    tracker:encounterEnded(nil, "Edwin VanCleef", 1, 5, true)
    tracker:hiddenLootWindow()
    assert.is_nil(loot(tracker, BLADE).watch.newSource)
    local watch = savedState.watched[1935]
    assert.are.same({ { 2 }, 2, 1 }, { watch.streaks, watch.encounterKills, watch.encounterDrops })
    -- One known by no ID is no new source.
    tracker:encounterEnded(nil, "Mr. Smite", 1, 5, true)
    tracker:hiddenLootWindow()
    assert.is_nil(loot(tracker, BLADE).watch.newSource)
    assert.are.same({ [VANCLEEF] = "Edwin VanCleef" }, watch.sources.encounters)
    assert.are.equal(1, watch.encounterDrops)
  end)

  it("ends with a drop from a hidden window within 180 seconds of the kill", function()
    local clock = support.fakeClock(100)
    local tracker, savedState = deadmines(clock)
    clock.set(300)
    tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(480)
    tracker:hiddenLootWindow()

    local drop = loot(tracker, BLADE)

    local watch = savedState.watched[1935]
    assert.are.same({ 1 }, watch.streaks)
    assert.are.equal(1, watch.encounterDrops)
    assert.are.equal(1, watch.encounterKills)
    assert.is_nil(drop.watch.newSource)
    assert.are.equal(1, drop.watch.rate)
  end)

  it("takes the encounter as a new source when the item had none from it", function()
    local clock = support.fakeClock(100)
    local savedState = {}
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:watch(BLADE)
    tracker:start("The Deadmines")
    tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(150)
    tracker:hiddenLootWindow()

    local drop = loot(tracker, BLADE)

    assert.are.same({ kind = "encounter", id = VANCLEEF, name = "Edwin VanCleef" }, drop.watch.newSource)
    assert.are.equal("Edwin VanCleef", savedState.watched[1935].sources.encounters[VANCLEEF])
    -- The kill that gave it counts: 1 in 1 so far.
    assert.are.equal(1, savedState.watched[1935].encounterKills)
  end)

  it("counts a boss once when it drops from its readable corpse after it was watched by its encounter", function()
    local clock = support.fakeClock(100)
    local tracker = deadmines(clock)
    -- The next run: VanCleef dies, his corpse is readable and the blade
    -- drops from it.
    clock.set(2000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(2010)
    local drop = killWithBlade(tracker, VANCLEEF, "V1")
    assert.are.equal(1, drop.watch.kills)
    assert.are.same({ kind = "mob", id = VANCLEEF }, drop.watch.newSource)
    -- One more run, one more kill, no blade.
    clock.set(4000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(4010)
    tracker:lootSources(nil, { item(creature(VANCLEEF, "V2"), LINEN, 1) })
    loot(tracker, LINEN)

    assert.are.equal(1, tracker:dryKills(1935))
    -- 2 kills, 1 drop.
    assert.are.equal(2, tracker:watchStatus(1935).rate)
  end)

  it("counts a boss once when its encounter joins its sources after it was watched by its corpse", function()
    local clock = support.fakeClock(1000)
    local tracker = newTracker({ clock = clock })
    tracker:start("The Deadmines")
    tracker:watch(BLADE, nil, VANCLEEF)
    -- The boss dies, its corpse is readable, no blade.
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(1010)
    tracker:lootSources(nil, { item(creature(VANCLEEF, "V1"), LINEN, 1) })
    loot(tracker, LINEN)
    -- The next run its window is hidden, and the blade drops.
    clock.set(5000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(5010)
    tracker:hiddenLootWindow()
    local drop = loot(tracker, BLADE)
    assert.are.equal("encounter", drop.watch.newSource.kind)
    -- One more run, a readable corpse, no blade.
    clock.set(9000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(9010)
    tracker:lootSources(nil, { item(creature(VANCLEEF, "V2"), LINEN, 1) })
    loot(tracker, LINEN)

    assert.are.equal(1, tracker:dryKills(1935))
    -- 3 kills, 1 drop.
    assert.are.equal(3, tracker:watchStatus(1935).rate)
  end)

  it("takes only the first corpse looted after a boss kill as the boss's", function()
    local clock = support.fakeClock(100)
    local tracker = deadmines(clock)
    tracker:watch(BLADE, nil, BANDIT)
    clock.set(2000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(2010)
    tracker:lootSources(nil, { item(creature(VANCLEEF, "V1"), LINEN, 1) })
    loot(tracker, LINEN)
    kill(tracker, BANDIT, 1, "B")
    assert.are.equal(2, tracker:dryKills(1935))

    -- A hidden window first: the boss's corpse can't be told.
    clock.set(4000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(4010)
    tracker:hiddenLootWindow()
    kill(tracker, BANDIT, 1, "C")
    assert.are.equal(4, tracker:dryKills(1935))

    -- A corpse looted more than 180 seconds after the kill is no boss's.
    clock.set(6000)
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(6181)
    kill(tracker, BANDIT, 1, "D")
    assert.are.equal(6, tracker:dryKills(1935))
  end)

  it("gives no source to a drop more than 180 seconds after the kill", function()
    local clock = support.fakeClock(100)
    local savedState = {}
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:watch(BLADE)
    tracker:start("The Deadmines")
    tracker:encounterStarted(VANCLEEF, "Edwin VanCleef")
    tracker:encounterEnded(VANCLEEF, "Edwin VanCleef", 1, 5, true)
    clock.set(281)

    local drop = loot(tracker, BLADE)

    assert.is_nil(drop.watch.newSource)
    assert.are.same({}, savedState.watched[1935].sources.encounters)
    assert.are.equal(281, savedState.watched[1935].lastDropAt)
  end)
end)

describe("a watched item's rate", function()
  it("is the typed one when the player gave one", function()
    local tracker = newTracker()
    farmBandits(tracker, 10, 1)
    tracker:watch(PATTERN, 400)
    local status = tracker:watchStatus(14468)
    assert.are.equal(400, status.rate)
    assert.is_true(status.typed)
  end)

  it("is the player's own from the drop table: kills of its mobs over corpses that gave it", function()
    local tracker = newTracker()
    farmBandits(tracker, 50, 1, "A")
    farmBandits(tracker, 26, 1, "B")
    tracker:watch(PATTERN)
    tracker:start()
    kill(tracker, BANDIT, 38, "C")

    local status = tracker:watchStatus(14468)
    -- 114 kills, 2 corpses gave it.
    assert.are.equal(57, status.rate)
    assert.is_false(status.typed)
    assert.are.equal(38, status.killsSince)
  end)

  it("counts units for sessions stored before the corpse counter", function()
    local stored = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 0, total = 0, gph = 0, unreadableLines = 0, items = {},
      kills = 40, mobs = { [BANDIT] = { kills = 40, coin = 0, items = { [PATTERN] = 2 } } },
    }
    local tracker = newTracker({ savedState = { history = { stored } } })
    tracker:watch(PATTERN)
    assert.are.equal(20, tracker:watchStatus(14468).rate)
  end)

  it("keeps the corpses that gave it when it is opened since", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:watch(PATTERN, nil, BANDIT)
    for spawn = 1, 4 do
      killWithPattern(tracker, BANDIT, "O" .. spawn)
    end
    kill(tracker, BANDIT, 4, "D")
    for _ = 1, 4 do
      tracker:lootWindowOpened(14468)
      tracker:lootWindowClosed()
    end

    assert.are.equal(2, tracker:watchStatus(14468).rate)
    tracker:stop()
    assert.are.equal(2, tracker:watchStatus(14468).rate)
  end)

  it("starts from the mob that gave it when every unit was opened since", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    killWithPattern(tracker, BANDIT, "O1")
    kill(tracker, BANDIT, 3, "D")
    tracker:lootWindowOpened(14468)
    tracker:lootWindowClosed()
    tracker:stop()

    local watched = tracker:watch(PATTERN)

    assert.are.same({ BANDIT }, watched.mobs)
    assert.are.equal(4, tracker:watchStatus(14468).rate)
  end)

  it("is unknown until it has dropped", function()
    local tracker = newTracker()
    tracker:start()
    kill(tracker, BANDIT, 5)
    tracker:watch(PATTERN)
    assert.is_nil(tracker:watchStatus(14468).rate)
  end)

  it("reads a typed rate as 1/400 or 1 in 400", function()
    local ns = support.loadCore()
    assert.are.equal(400, ns.Watch.parseRate("1/400"))
    assert.are.equal(400, ns.Watch.parseRate(" 1 in 400 "))
    assert.are.equal(2.5, ns.Watch.parseRate("1 IN 2.5"))
    assert.is_nil(ns.Watch.parseRate("400"))
    local ok, reason = ns.Watch.parseRate("1/1")
    assert.is_nil(ok)
    assert.are.equal("A rate of 1 in N needs N above 1.", reason)
  end)

  it("reads /kz watch's arguments: a link, an item ID or a name, then an optional rate", function()
    local ns = support.loadCore()
    local function read(text)
      return { ns.Watch.parseCommand(text) }
    end
    assert.are.same({ { itemID = 14468, link = PATTERN }, 400 }, read(PATTERN .. " 1 in 400"))
    assert.are.same({ { itemID = 14468, link = PATTERN } }, read("  " .. PATTERN .. "  "))
    assert.are.same({ { itemID = 14468 } }, read("14468"))
    assert.are.same({ { itemID = 14468 }, 400 }, read("14468 1/400"))
    assert.are.same({ { name = "Black Lotus" } }, read(" Black Lotus "))
    assert.are.same({ { name = "Black Lotus" }, 400 }, read("[Black Lotus] 1 In 400"))
    assert.are.same({ { name = "15 Pound Mudfish" } }, read("15 Pound Mudfish"))
    assert.matches("is not a rate", read(PATTERN .. " often")[2])
    assert.matches("N above 1", read("Black Lotus 1/1")[2])
    assert.matches("Shift%-click an item", read("  ")[2])
    assert.are.equal("That link is not an item's.", read("|cffffffff|Hspell:2018|h[Smith]|h|r")[2])
  end)
end)

describe("a streak's luck", function()
  local ns = support.loadCore()
  local Watch = ns.Watch

  local function status(kills, rate, typed)
    return { killsSince = kills, rate = rate, typed = typed, luck = Watch.luck(kills, rate), name = "Pattern X" }
  end

  it("is under the average below 1 / p kills", function()
    assert.are.same({ under = true }, Watch.luck(10, 38))
    assert.are.equal("under your average of 38", Watch.luckText(status(10, 38)))
    assert.are.equal("under the average of 400", Watch.luckText(status(10, 400, true)))
  end)

  it("says how often a streak that long happens at and above the average", function()
    -- (37/38)^38 = 0.363: about 1 in 3.
    assert.are.same({ oneIn = 3 }, Watch.luck(38, 38))
    -- (37/38)^61 = 0.197: about 1 in 5.
    assert.are.equal("about 1 streak in 5 lasts this long", Watch.luckText(status(61, 38)))
    -- (37/38)^100 = 0.069: about 1 in 14.
    assert.are.same({ oneIn = 14 }, Watch.luck(100, 38))
  end)

  it("caps a streak rarer than 1 in a million", function()
    assert.are.equal("under 1 streak in a million lasts this long", Watch.luckText(status(400, 5)))
  end)

  it("is unknown with no rate", function()
    assert.is_nil(Watch.luck(10, nil))
    assert.is_nil(Watch.luck(10, 1))
  end)

  it("reads in the item tooltip, the frame and /kz watch", function()
    assert.are.equal("Kezan: dry for 61 kills · your rate 1 in 38 · about 1 streak in 5 lasts this long",
      Watch.tooltipText(status(61, 38)))
    assert.are.equal("Kezan: dry for 1 kill · no rate until it drops", Watch.tooltipText(status(1, nil)))
    assert.are.equal("Kezan: watched, its kills count from its first drop",
      Watch.tooltipText({ waiting = true, killsSince = 0 }))
    assert.are.equal("Pattern X: dry 61 · avg 38", Watch.frameText(status(61, 38)))
    assert.are.equal("Pattern X: dry 12 · avg 38", Watch.frameText(status(12, 38)))
    assert.are.equal("Pattern X: dry 12", Watch.frameText(status(12, nil)))
    local long = status(61, 38)
    long.name = "Pattern: Runecloth Bag"
    assert.are.equal("Pattern: Runeclot…: dry 61 · avg 38", Watch.frameText(long))
    -- A name of letters of several bytes is cut by characters, not bytes.
    long.name = "Patron : sac en étoffe runique"
    assert.are.equal("Patron : sac en é…: dry 61 · avg 38", Watch.frameText(long))
    long.name = "Выкройка: сумка из рунической ткани"
    assert.are.equal("Выкройка: сумка и…: dry 61 · avg 38", Watch.frameText(long))
    long.name = "Выкройка: сумка"
    assert.are.equal("Выкройка: сумка: dry 61 · avg 38", Watch.frameText(long))
    long.name = "Pattern: Runecloth Bag"
    long.longest = 140
    assert.are.equal("[P]: dry for 61 kills, longest 140 · your rate 1 in 38 · about 1 streak in 5 lasts this long",
      Watch.listText(long, "[P]"))
  end)

  it("reads in the drop's chat line", function()
    assert.are.equal("[P] dropped after 61 kills (your rate 1 in 38).",
      Watch.dropText({ link = "[P]", kills = 61, rate = 38 }))
    assert.are.equal("[P] dropped after 1 kill (your rough rate 1 in 1).",
      Watch.dropText({ link = "[P]", kills = 1, rate = 1, isRough = true }))
    assert.are.equal("[P] dropped after 1 kill (rate 1 in 400).",
      Watch.dropText({ link = "[P]", kills = 1, rate = 400, typed = true }))
    assert.are.equal("[P] dropped.", Watch.dropText({ link = "[P]", kills = 0 }))
  end)
end)
