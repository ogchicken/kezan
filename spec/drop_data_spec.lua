local support = require("spec.support.tracker")

-- Drop data (#73): the corpse counter, income by source, drop tables per
-- mob and node yields.

local LINEN = support.itemLink(2589, "Linen Cloth")
local LEATHER = support.itemLink(2318, "Light Leather")
local COPPER_ORE = support.itemLink(2770, "Copper Ore")
local PEACEBLOOM = support.itemLink(2447, "Peacebloom")
local POTION = support.itemLink(118, "Minor Healing Potion")
local FISH = support.itemLink(6291, "Raw Brilliant Smallfish")
local PATTERN = support.itemLink(14468, "Pattern: Runecloth Bag", "ff1eff00")

-- Defias Bandit (NPC 116), Kobold Vermin (NPC 6), a Copper Vein (object
-- 1731), Peacebloom (object 1618) and a Battered Chest (object 2843).
local BANDIT = 116
local KOBOLD = 6
local VEIN = 1731
local HERB = 1618
local CHEST = 2843

local function creature(npcID, spawn)
  return ("Creature-0-5250-0-1429-%d-%s"):format(npcID, spawn)
end

local function gameObject(objectID, spawn)
  return ("GameObject-0-5250-0-1429-%d-%s"):format(objectID, spawn)
end

local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

-- Linen at 10 copper, Light Leather 25, Copper Ore 50, Peacebloom 5, the
-- potion 20, the fish 2 and the pattern 1000, all at a vendor.
local function newTracker(ports)
  ports = ports or {}
  ports.itemFacts = ports.itemFacts or support.fakeItemFacts({
    [LINEN] = vendorItem(2589, 10),
    [LEATHER] = vendorItem(2318, 25),
    [COPPER_ORE] = vendorItem(2770, 50),
    [PEACEBLOOM] = vendorItem(2447, 5),
    [POTION] = vendorItem(118, 20),
    [FISH] = vendorItem(6291, 2),
    [PATTERN] = vendorItem(14468, 1000),
  })
  return support.newTracker(ports)
end

local function item(guid, link, quantity)
  return { guid = guid, link = link, quantity = quantity }
end

local function coin(guid, copper)
  return { guid = guid, coin = true, quantity = copper }
end

local function loot(tracker, link, quantity)
  tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and quantity > 1 and "x" .. quantity or ""))
end

-- The current session as saved.
local function currentOf(savedState)
  return savedState.currentSessions["Farmer-Realm"]
end

-- A session detail's sources by kind: { value, coin, itemValue } each.
local function sourcesOf(detail)
  local sources = {}
  for _, source in ipairs(detail.sources) do
    sources[source.kind] = { value = source.value, coin = source.coin, itemValue = source.itemValue }
  end
  return sources
end

local function kindsOf(detail)
  local kinds = {}
  for _, source in ipairs(detail.sources) do
    table.insert(kinds, source.kind)
  end
  return kinds
end

describe("the corpse counter", function()
  it("counts one drop for a corpse that gives one item in two slots", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    local corpse = creature(BANDIT, "A1")

    tracker:lootSources(nil, { item(corpse, LINEN, 1), item(corpse, LINEN, 2) })
    loot(tracker, LINEN)
    loot(tracker, LINEN, 2)

    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(3, tally.items[LINEN])
    assert.are.equal(1, tally.drops[LINEN])
  end)

  it("counts two drops for two corpses", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()

    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 2), item(creature(BANDIT, "A2"), LINEN, 1) })
    loot(tracker, LINEN, 3)

    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(3, tally.items[LINEN])
    assert.are.equal(2, tally.drops[LINEN])
  end)

  it("counts one drop for a corpse opened again after all its item arrived", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    local corpse = creature(BANDIT, "A1")

    tracker:lootSources(nil, { item(corpse, LINEN, nil) })
    loot(tracker, LINEN)
    tracker:lootWindowClosed()
    tracker:lootSources(nil, { item(corpse, LINEN, 1) })
    loot(tracker, LINEN)

    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(2, tally.items[LINEN])
    assert.are.equal(1, tally.drops[LINEN])
  end)

  it("counts one drop for a corpse looted again after its record expired", function()
    local savedState = {}
    local clock = support.fakeClock(100)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    local corpse = creature(BANDIT, "A1")

    -- One Linen of two arrives (bags full); the rest is looted later.
    tracker:lootSources(nil, { item(corpse, LINEN, 2) })
    clock.set(101)
    loot(tracker, LINEN)
    tracker:lootWindowClosed()
    clock.set(131)
    tracker:lootSources(nil, { item(corpse, LINEN, 1) })
    loot(tracker, LINEN)

    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(2, tally.items[LINEN])
    assert.are.equal(1, tally.drops[LINEN])
    assert.is_nil(tracker:stop().gaveItems)
    assert.is_nil(savedState.history[1].gaveItems)
  end)

  it("counts a corpse's drop of an item its pockets gave before", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    local picked, other = creature(BANDIT, "A1"), creature(BANDIT, "A2")

    tracker:lootSources("pickpocket", { item(picked, LINEN, 1) })
    loot(tracker, LINEN)
    tracker:lootSources(nil, { item(picked, LINEN, 1) })
    loot(tracker, LINEN)
    tracker:lootSources(nil, { item(other, LINEN, 1) })
    loot(tracker, LINEN)

    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(2, tally.kills)
    assert.are.equal(2, tally.items[LINEN])
    assert.are.equal(2, tally.drops[LINEN])
  end)

  it("adds a skinning drop to the mob only for a counted kill", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    local killed, skinnedOnly = creature(BANDIT, "A1"), creature(BANDIT, "A2")
    tracker:lootSources(nil, { item(killed, LINEN, 1) })
    loot(tracker, LINEN)

    tracker:lootSources("skinning", { item(killed, LEATHER, 2) })
    loot(tracker, LEATHER, 2)
    tracker:lootSources("skinning", { item(skinnedOnly, LEATHER, 1) })
    loot(tracker, LEATHER)

    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(1, tally.kills)
    assert.are.equal(2, tally.items[LEATHER])
    assert.are.equal(1, tally.drops[LEATHER])
  end)

  it("counts nodes that gave an item once each", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()

    tracker:lootSources("mining", { item(gameObject(VEIN, "V1"), COPPER_ORE, 2) })
    loot(tracker, COPPER_ORE, 2)
    tracker:lootSources("mining", { item(gameObject(VEIN, "V2"), COPPER_ORE, 3) })
    loot(tracker, COPPER_ORE, 3)

    local tally = currentOf(savedState).objects[VEIN]
    assert.are.equal(5, tally.items[COPPER_ORE])
    assert.are.equal(2, tally.drops[COPPER_ORE])
  end)

  it("keeps the corpses that gave an item when it is opened: its units leave the value only", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 1), item(creature(BANDIT, "A2"), POTION, 1) })
    loot(tracker, POTION, 2)
    local tally = currentOf(savedState).mobs[BANDIT]
    assert.are.equal(2, tally.drops[POTION])

    tracker:lootWindowOpened(118)
    assert.are.equal(1, tally.items[POTION])
    assert.are.equal(1, tally.opened[POTION])
    assert.are.equal(2, tally.drops[POTION])

    tracker:lootWindowOpened(118)
    assert.is_nil(tally.items[POTION])
    assert.are.equal(2, tally.opened[POTION])
    assert.are.equal(2, tally.drops[POTION])
  end)

  it("adds no drops to a tally made before the corpse counter", function()
    local session = {
      state = "running", startedAt = 0, runStartedAt = 0, accumulatedSeconds = 0,
      rawGold = 0, unreadableLines = 0, items = {}, spending = {}, consumed = {},
      kills = 1, mobs = { [BANDIT] = { kills = 1, coin = 0, items = {} } },
    }
    local tracker = newTracker({
      savedState = { currentSessions = { ["Farmer-Realm"] = session }, history = {} },
    })

    tracker:lootSources(nil, { item(creature(BANDIT, "A2"), LINEN, 1) })
    loot(tracker, LINEN)

    assert.are.equal(1, session.mobs[BANDIT].items[LINEN])
    assert.is_nil(session.mobs[BANDIT].drops)
  end)
end)

describe("income by source", function()
  it("credits mob loot, skinning, pick pocket, herbalism, mining, a chest, fishing and other", function()
    local tracker = newTracker()
    tracker:start()
    local bandit = creature(BANDIT, "A1")

    tracker:lootSources("pickpocket", { item(creature(BANDIT, "A1"), POTION, 1), coin(bandit, 7) })
    loot(tracker, POTION)
    tracker:chatLine("coin", "You loot 7 Copper")
    tracker:lootSources(nil, { item(bandit, LINEN, 2), coin(bandit, 30) })
    loot(tracker, LINEN, 2)
    tracker:chatLine("coin", "You loot 30 Copper")
    tracker:lootSources("skinning", { item(bandit, LEATHER, 1) })
    loot(tracker, LEATHER)
    -- A corpse someone else killed: skinning, though no mob's.
    tracker:lootSources("skinning", { item(creature(KOBOLD, "K1"), LEATHER, 1) })
    loot(tracker, LEATHER)
    tracker:lootSources("herbalism", { item(gameObject(HERB, "H1"), PEACEBLOOM, 3) })
    loot(tracker, PEACEBLOOM, 3)
    tracker:lootSources("mining", { item(gameObject(VEIN, "V1"), COPPER_ORE, 1) })
    loot(tracker, COPPER_ORE)
    tracker:lootSources(nil, { item(gameObject(CHEST, "C1"), POTION, 1), coin(gameObject(CHEST, "C1"), 40) })
    loot(tracker, POTION)
    tracker:chatLine("coin", "You loot 40 Copper")
    -- A fishing window: the bobber is no node, and its slot may name no source.
    tracker:lootSources("fishing", { item(gameObject(35591, "B1"), FISH, 2), { link = FISH } })
    loot(tracker, FISH, 2)
    -- A won roll, from no window.
    loot(tracker, LINEN)

    local detail = tracker:currentDetail()
    assert.are.same({
      mobs = { value = 50, coin = 30, itemValue = 20 },
      skinning = { value = 50, coin = 0, itemValue = 50 },
      pickpocket = { value = 27, coin = 7, itemValue = 20 },
      herbalism = { value = 15, coin = 0, itemValue = 15 },
      mining = { value = 50, coin = 0, itemValue = 50 },
      nodes = { value = 60, coin = 40, itemValue = 20 },
      fishing = { value = 4, coin = 0, itemValue = 4 },
      other = { value = 10, coin = 0, itemValue = 10 },
    }, sourcesOf(detail))
    assert.are.same({ "nodes", "mobs", "skinning", "mining", "pickpocket", "herbalism", "fishing", "other" },
      kindsOf(detail))
    assert.are.equal(1, detail.kills)
    assert.are.equal(3, detail.nodes)
  end)

  it("credits loot whose source the game hid to the cast that opened its window", function()
    local tracker = newTracker()
    tracker:start()

    tracker:lootSources("pickpocket", { { link = POTION, quantity = 1 }, { coin = true, quantity = 7 } })
    loot(tracker, POTION)
    tracker:chatLine("coin", "You loot 7 Copper")
    tracker:lootSources("skinning", { { link = LEATHER, quantity = 1 } })
    loot(tracker, LEATHER)
    -- A corpse the game hid: no cast tells its source.
    tracker:lootSources(nil, { { link = LINEN, quantity = 1 } })
    loot(tracker, LINEN)

    local detail = tracker:currentDetail()
    assert.are.same({
      pickpocket = { value = 27, coin = 7, itemValue = 20 },
      skinning = { value = 25, coin = 0, itemValue = 25 },
      other = { value = 10, coin = 0, itemValue = 10 },
    }, sourcesOf(detail))
    assert.are.equal(0, detail.kills)
  end)

  it("keeps other last, and gives each source its share of the total", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    loot(tracker, LINEN)
    tracker:hiddenLootWindow()
    loot(tracker, COPPER_ORE)

    local sources = tracker:currentDetail().sources

    assert.are.equal("mobs", sources[1].kind)
    assert.are.equal(10 / 60, sources[1].share)
    assert.are.equal("other", sources[2].kind)
    assert.are.equal(50 / 60, sources[2].share)
    assert.are.same({ { link = COPPER_ORE, quantity = 1, value = 50 } }, sources[2].items)
  end)

  it("takes an opened item off its source", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(gameObject(CHEST, "C1"), POTION, 2) })
    loot(tracker, POTION, 2)

    tracker:lootWindowOpened(118)

    assert.are.same({ nodes = { value = 20, coin = 0, itemValue = 20 } }, sourcesOf(tracker:currentDetail()))
  end)

  it("takes an opened item off the source that gave it last", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 1) })
    loot(tracker, POTION)
    tracker:lootSources("pickpocket", { item(creature(KOBOLD, "K1"), POTION, 1) })
    loot(tracker, POTION)

    tracker:lootWindowOpened(118)

    assert.are.same({ mobs = { value = 20, coin = 0, itemValue = 20 } }, sourcesOf(tracker:currentDetail()))
  end)

  it("follows the item values on refresh, is frozen at stop and follows re-pricing", function()
    local priceSource = support.fakePriceSource({ [LINEN] = { copper = 100, ageDays = 0 } })
    local tracker = newTracker({ priceSource = priceSource })
    tracker:start()
    tracker:lootSources("skinning", { item(creature(BANDIT, "A1"), LINEN, 2) })
    loot(tracker, LINEN, 2)
    assert.are.equal(200, sourcesOf(tracker:currentDetail()).skinning.value)

    priceSource.set(LINEN, 150, 0)
    tracker:refresh()
    assert.are.equal(300, sourcesOf(tracker:currentDetail()).skinning.value)

    tracker:stop()
    local key = tracker:history()[1].key
    priceSource.set(LINEN, 200, 0)
    assert.are.equal(300, sourcesOf(tracker:sessionDetail(key)).skinning.value)
    assert.are.equal(400, sourcesOf(tracker:reprice(key)).skinning.value)
  end)

  it("keeps a stopped session's sources in the history", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    tracker:lootSources("herbalism", { item(gameObject(HERB, "H1"), PEACEBLOOM, 2) })
    loot(tracker, PEACEBLOOM, 2)
    tracker:stop()

    assert.are.same({ herbalism = { coin = 0, items = { [PEACEBLOOM] = 2 } } }, savedState.history[1].sources)
  end)

  it("has none for a session stored before sources were kept", function()
    local stored = {
      character = "Grimble-", startedAt = 1000, stoppedAt = 4600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 26, total = 26, gph = 26, unreadableLines = 0,
      items = { [LINEN] = { quantity = 2, itemValue = 13, pricing = "vendor" } },
    }
    local tracker = newTracker({ savedState = { schemaVersion = 1, currentSessions = {}, history = { stored } } })

    assert.is_nil(tracker:sessionDetail(tracker:history()[1].key).sources)
  end)

  it("puts everything in other for a session started before sources were kept", function()
    local session = {
      state = "running", startedAt = 0, runStartedAt = 0, accumulatedSeconds = 0,
      rawGold = 100, unreadableLines = 0, items = {}, spending = {}, consumed = {},
    }
    local tracker = newTracker({
      savedState = { currentSessions = { ["Farmer-Realm"] = session }, history = {} },
    })
    assert.is_nil(tracker:currentDetail().sources)

    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    loot(tracker, LINEN)

    assert.are.same({
      other = { value = 100, coin = 100, itemValue = 0 },
      mobs = { value = 10, coin = 0, itemValue = 10 },
    }, sourcesOf(tracker:currentDetail()))
  end)

  it("reads as one line of the copied text, most first, other last", function()
    local ns = support.loadCore()
    local detail = {
      sources = {
        { kind = "mobs", value = 412345 },
        { kind = "herbalism", value = 230000 },
        { kind = "pickpocket", value = 80500 },
        { kind = "fishing", value = 0 },
        { kind = "other", value = 3550 },
      },
    }

    assert.are.equal("Sources: mobs 41g · herbalism 23g · pick pocket 8g · other 35s",
      ns.SessionText.sourcesLine(detail))
    assert.is_nil(ns.SessionText.sourcesLine({}))
    assert.is_nil(ns.SessionText.sourcesLine({ sources = { { kind = "other", value = 0 } } }))
  end)
end)

describe("a mob's drop table", function()
  -- One session of `character`, `seconds` long: each corpse in `corpses`
  -- is a list of { link, quantity } it gave.
  local function farm(tracker, clock, corpses, seconds)
    tracker:start("Westfall")
    for index, corpse in ipairs(corpses) do
      local guid = creature(BANDIT, tostring(clock.now()) .. "-" .. index)
      local sources = {}
      for _, drop in ipairs(corpse) do
        table.insert(sources, item(guid, drop[1], drop[2]))
      end
      tracker:lootSources(nil, sources)
      for _, drop in ipairs(corpse) do
        loot(tracker, drop[1], drop[2])
      end
    end
    clock.set(clock.now() + (seconds or 3600))
    tracker:stop()
  end

  local function corpses(count, drops)
    local list = {}
    for index = 1, count do
      list[index] = drops
    end
    return list
  end

  it("gives each item its units per kill, its chance per kill and a mark", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    local list = corpses(36, { { LINEN, 2 } })
    for index = 37, 40 do
      list[index] = { { POTION, 1 } }
    end
    list[41] = { { PATTERN, 1 }, { LINEN, 1 } }
    farm(tracker, clock, list)

    local mob = tracker:mobDropTable(BANDIT)

    assert.are.equal(BANDIT, mob.npcID)
    assert.are.equal(41, mob.kills)
    assert.are.equal(1, mob.sessions)
    assert.are.equal(73 * 10 + 4 * 20 + 1000, mob.value)
    assert.are.equal(math.floor(mob.value / 41), mob.valuePerKill)
    local pattern, linen, potion = mob.drops[1], mob.drops[2], mob.drops[3]
    assert.are.same({
      itemID = 14468, link = PATTERN, units = 1, drops = 1, value = 1000,
      unitsEach = 1 / 41, valueEach = 24, chance = 41, mark = "Rough",
    }, pattern)
    assert.are.equal(LINEN, linen.link)
    assert.are.equal(73, linen.units)
    assert.are.equal(37, linen.drops)
    assert.are.equal(41 / 37, linen.chance)
    assert.are.equal("Solid", linen.mark)
    assert.are.equal(4, potion.drops)
    assert.are.equal("Rough", potion.mark)
    assert.are.equal("1 in 41", support.loadCore().DropTables.chanceText(pattern))
  end)

  it("reads chances as 1 in N and marks them by the corpses behind them", function()
    local DropTables = support.loadCore().DropTables
    assert.are.equal("1 in 413", DropTables.chanceText({ chance = 413.2 }))
    assert.are.equal("1 in 2.5", DropTables.chanceText({ chance = 2.5 }))
    assert.are.equal("1 in 1", DropTables.chanceText({ chance = 1 }))
    -- 25 corpses of 26: not a sure drop.
    assert.are.equal("1 in 1.04", DropTables.chanceText({ chance = 26 / 25 }))
    assert.are.equal("1 in 1.1", DropTables.chanceText({ chance = 1.1 }))
    assert.are.equal("~1 in 38", DropTables.chanceText({ chance = 38, estimated = true }))
    assert.is_nil(DropTables.chanceText({}))
    assert.are.equal("Rough", DropTables.mark(4))
    assert.are.equal("Fair", DropTables.mark(5))
    assert.are.equal("Fair", DropTables.mark(19))
    assert.are.equal("Solid", DropTables.mark(20))
  end)

  it("adds up the sessions, per character or for all, by item ID", function()
    local savedState, clock = {}, support.fakeClock(0)
    local main = newTracker({ savedState = savedState, clock = clock, character = "Grimble-" })
    local alt = newTracker({ savedState = savedState, clock = clock, character = "Fizzle-" })
    farm(main, clock, corpses(3, { { LINEN, 1 } }))
    -- The same item at another player level: another link, the same item.
    farm(alt, clock, corpses(2, { { support.itemLink(2589, "Linen Cloth", nil, 12), 2 } }))

    local all = main:mobDropTable(BANDIT)
    local mine = main:mobDropTable(BANDIT, "Grimble-")

    assert.are.equal(5, all.kills)
    assert.are.equal(2, all.sessions)
    assert.are.equal(1, #all.drops)
    assert.are.equal(LINEN, all.drops[1].link)
    assert.are.equal(2589, all.drops[1].itemID)
    assert.are.equal(7, all.drops[1].units)
    assert.are.equal(5, all.drops[1].drops)
    assert.are.equal(3, mine.kills)
    assert.is_nil(main:mobDropTable(BANDIT, "Nobody-"))
    assert.is_nil(main:mobDropTable(KOBOLD))
  end)

  it("counts the current sessions too", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    farm(tracker, clock, corpses(2, { { LINEN, 1 } }))
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "Z1"), PATTERN, 1) })
    loot(tracker, PATTERN)

    local mob = tracker:mobDropTable(BANDIT)

    assert.are.equal(3, mob.kills)
    assert.are.equal(2, mob.sessions)
    assert.are.equal(PATTERN, mob.drops[1].link)
    assert.are.equal(3, mob.drops[1].chance)
  end)

  it("still lists an item opened since, by the units looted and the corpses that gave it, at the value kept",
    function()
      local clock = support.fakeClock(0)
      local tracker = newTracker({ clock = clock })
      tracker:start("Westfall")
      for spawn = 1, 4 do
        tracker:lootSources(nil, { item(creature(BANDIT, "O" .. spawn), POTION, 1) })
        loot(tracker, POTION)
      end
      tracker:lootSources(nil, { item(creature(BANDIT, "O5"), LINEN, 1) })
      loot(tracker, LINEN)
      for _ = 1, 3 do
        tracker:lootWindowOpened(118)
        tracker:lootWindowClosed()
      end

      local function potionRow()
        local mob = tracker:mobDropTable(BANDIT)
        for _, row in ipairs(mob.drops) do
          if row.link == POTION then
            return row, mob
          end
        end
      end

      local potion, mob = potionRow()
      assert.are.equal(5, mob.kills)
      assert.are.equal(4, potion.units)
      assert.are.equal(4 / 5, potion.unitsEach)
      assert.are.equal(4, potion.drops)
      assert.are.equal(5 / 4, potion.chance)
      assert.are.equal(20, potion.value)
      assert.are.equal(4, potion.valueEach)
      assert.are.equal(30, mob.value)

      tracker:lootWindowOpened(118)
      tracker:lootWindowClosed()
      clock.set(3600)
      tracker:stop()

      potion = potionRow()
      assert.are.equal(4, potion.units)
      assert.are.equal(4, potion.drops)
      assert.are.equal(5 / 4, potion.chance)
      assert.are.equal(0, potion.value)
    end)

  it("falls back to units, marked as estimated, for a session stored before the corpse counter", function()
    local stored = {
      character = "Grimble-", startedAt = 1000, stoppedAt = 4600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 0, total = 0, gph = 0, unreadableLines = 0,
      items = {
        [LINEN] = { quantity = 30, itemValue = 10, pricing = "vendor" },
        [PATTERN] = { quantity = 1, itemValue = 1000, pricing = "vendor" },
      },
      kills = 20, mobs = { [BANDIT] = { kills = 20, coin = 0, items = { [LINEN] = 30, [PATTERN] = 1 } } },
    }
    local tracker = newTracker({ savedState = { schemaVersion = 1, currentSessions = {}, history = { stored } } })

    local mob = tracker:mobDropTable(BANDIT)
    local DropTables = support.loadCore().DropTables

    assert.are.equal(PATTERN, mob.drops[1].link)
    assert.is_true(mob.drops[1].estimated)
    assert.are.equal("~1 in 20", DropTables.chanceText(mob.drops[1]))
    -- Units can't be more corpses than kills.
    assert.are.equal(20, mob.drops[2].drops)
    assert.are.equal("~1 in 1", DropTables.chanceText(mob.drops[2]))
    assert.are.equal("Solid", mob.drops[2].mark)
  end)

  it("names its first three drops in the mob tooltip, most valuable per kill first", function()
    local DropTables = support.loadCore().DropTables
    local mob = {
      drops = {
        { link = support.itemLink(14047, "Runecloth"), unitsEach = 0.82, chance = 1.6 },
        { link = PATTERN, unitsEach = 1 / 413, chance = 413 },
        { link = LINEN, unitsEach = 0.1, chance = 10 },
        { link = POTION, unitsEach = 0.5, chance = 2 },
      },
    }

    assert.are.equal("Runecloth 0.82/kill · Pattern: Runecloth Bag 1 in 413 · Linen Cloth 0.10/kill",
      DropTables.tooltipText(mob))
    assert.is_nil(DropTables.tooltipText({ drops = {} }))
  end)
end)

describe("node yields", function()
  it("gives each kind of node its yield per node and nodes per hour", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start("Elwynn Forest")
    for spawn = 1, 4 do
      tracker:lootSources("mining", { item(gameObject(VEIN, "V" .. spawn), COPPER_ORE, 2) })
      loot(tracker, COPPER_ORE, 2)
    end
    tracker:lootSources("herbalism", { item(gameObject(HERB, "H1"), PEACEBLOOM, 3) })
    loot(tracker, PEACEBLOOM, 3)
    clock.set(1800)
    tracker:stop()

    local rows = tracker:nodeStats()

    assert.are.equal(2, #rows)
    local vein = rows[1]
    assert.are.equal(VEIN, vein.objectID)
    assert.are.equal(4, vein.opened)
    assert.are.equal(1, vein.sessions)
    assert.are.equal(400, vein.value)
    assert.are.equal(100, vein.valuePerNode)
    assert.are.equal(1800, vein.activeTime)
    assert.are.equal(450, vein.secondsPerNode)
    assert.are.equal(8, vein.nodesPerHour)
    assert.are.equal(COPPER_ORE, vein.topLink)
    assert.are.equal(2, vein.drops[1].unitsEach)
    assert.are.equal(1, vein.drops[1].chance)
    assert.are.equal("Rough", vein.drops[1].mark)
    assert.are.equal(HERB, rows[2].objectID)
    assert.are.equal(PEACEBLOOM, rows[2].topLink)
  end)

  it("gives a node's chance of a rarer item", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    for spawn = 1, 5 do
      local sources = { item(gameObject(VEIN, "V" .. spawn), COPPER_ORE, 1) }
      if spawn == 5 then
        table.insert(sources, item(gameObject(VEIN, "V" .. spawn), POTION, 1))
      end
      tracker:lootSources("mining", sources)
      loot(tracker, COPPER_ORE)
      if spawn == 5 then
        loot(tracker, POTION)
      end
    end

    local node = tracker:nodeDropTable(VEIN)

    assert.are.equal(5, node.opened)
    assert.are.equal(POTION, node.drops[2].link)
    assert.are.equal(5, node.drops[2].chance)
    assert.are.equal(0.2, node.drops[2].unitsEach)
    assert.is_nil(tracker:nodeDropTable(HERB))
  end)

  it("counts the current sessions, at their active time now, per character or for all", function()
    local savedState, clock = {}, support.fakeClock(0)
    local main = newTracker({ savedState = savedState, clock = clock, character = "Grimble-" })
    local alt = newTracker({ savedState = savedState, clock = clock, character = "Fizzle-" })
    main:start()
    main:lootSources("mining", { item(gameObject(VEIN, "V1"), COPPER_ORE, 1) })
    loot(main, COPPER_ORE)
    clock.set(600)
    main:stop()
    alt:start()
    alt:lootSources("mining", { item(gameObject(VEIN, "V2"), COPPER_ORE, 1) })
    loot(alt, COPPER_ORE)
    alt:lootSources("mining", { item(gameObject(VEIN, "V3"), COPPER_ORE, 1) })
    loot(alt, COPPER_ORE)
    clock.set(1200)
    alt:gameUnloading()

    local all = main:nodeStats()[1]
    local alts = main:nodeStats("Fizzle-")[1]

    assert.are.equal(3, all.opened)
    assert.are.equal(2, all.sessions)
    assert.are.equal(1200, all.activeTime)
    assert.are.equal(400, all.secondsPerNode)
    assert.are.equal(9, all.nodesPerHour)
    assert.are.equal(2, alts.opened)
    assert.are.equal(600, alts.activeTime)
    assert.are.same({}, main:nodeStats("Nobody-"))
  end)

  it("ends another character's running session at its last save, not now", function()
    local savedState, clock = {}, support.fakeClock(0)
    local alt = newTracker({ savedState = savedState, clock = clock, character = "Fizzle-" })
    alt:start()
    alt:lootSources("mining", { item(gameObject(VEIN, "V1"), COPPER_ORE, 1) })
    loot(alt, COPPER_ORE)
    -- The alt logs out an hour in, its session still running.
    clock.set(3600)
    alt:gameUnloading()
    -- Two days later the main looks at the node yields.
    clock.set(3600 + 48 * 3600)
    local main = newTracker({ savedState = savedState, clock = clock, character = "Grimble-" })
    main:gameLoaded("login")

    local row = main:nodeStats()[1]

    assert.are.equal(3600, row.activeTime)
    assert.are.equal(1, row.nodesPerHour)
  end)

  it("gives another character's running session with no last save no time since its run started", function()
    local savedState, clock = {}, support.fakeClock(0)
    local alt = newTracker({ savedState = savedState, clock = clock, character = "Fizzle-" })
    alt:start()
    clock.set(600)
    alt:pause()
    clock.set(700)
    alt:resume()
    alt:lootSources("mining", { item(gameObject(VEIN, "V1"), COPPER_ORE, 1) })
    loot(alt, COPPER_ORE)
    clock.set(100000)
    local main = newTracker({ savedState = savedState, clock = clock, character = "Grimble-" })

    assert.are.equal(600, main:nodeStats()[1].activeTime)
  end)

  it("has no rate without active time", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(gameObject(CHEST, "C1"), POTION, 1) })
    loot(tracker, POTION)

    local row = tracker:nodeStats()[1]

    assert.are.equal(CHEST, row.objectID)
    assert.are.equal(0, row.activeTime)
    assert.is_nil(row.secondsPerNode)
    assert.is_nil(row.nodesPerHour)
  end)
end)
