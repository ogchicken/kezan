local support = require("spec.support.tracker")

local LINEN = support.itemLink(2589, "Linen Cloth")
local LEATHER = support.itemLink(2318, "Light Leather")
local COPPER_ORE = support.itemLink(2770, "Copper Ore")
local POTION = support.itemLink(118, "Minor Healing Potion")

-- Defias Bandit (NPC 116) and Kobold Vermin (NPC 6), and a Copper Vein
-- (object 1731), as the game's GUIDs name them.
local BANDIT = 116
local KOBOLD = 6
local VEIN = 1731

local function creature(npcID, spawn)
  return ("Creature-0-5250-0-1429-%d-%s"):format(npcID, spawn)
end

local function gameObject(objectID, spawn)
  return ("GameObject-0-5250-0-1429-%d-%s"):format(objectID, spawn)
end

local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

-- Linen at 10 copper, Light Leather at 25, Copper Ore at 50 and the
-- potion at 20, all at a vendor.
local function newTracker(ports)
  ports = ports or {}
  ports.itemFacts = ports.itemFacts or support.fakeItemFacts({
    [LINEN] = vendorItem(2589, 10),
    [LEATHER] = vendorItem(2318, 25),
    [COPPER_ORE] = vendorItem(2770, 50),
    [POTION] = vendorItem(118, 20),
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

-- The current session's mobs by NPC ID: { kills, value } each.
local function mobsOf(detail)
  local mobs = {}
  for _, mob in ipairs(detail.mobs) do
    mobs[mob.npcID] = { kills = mob.kills, value = mob.value }
  end
  return mobs
end

describe("a GUID's source", function()
  local cases = {
    { "Creature-0-5250-0-1429-116-0000123ABC", "mob", 116 },
    { "Vehicle-0-5250-0-1429-28670-0000123ABC", "mob", 28670 },
    { "GameObject-0-5250-0-1429-1731-0000123ABC", "node", 1731 },
    { "Pet-0-5250-0-1429-299-0100123ABC", nil, nil },
    { "Player-5250-0A1B2C3D", nil, nil },
    { "Item-5250-0-400000001234ABCD", nil, nil },
    { "not a guid", nil, nil },
  }
  for _, case in ipairs(cases) do
    it(("reads %q"):format(case[1]), function()
      local ns = support.loadCore()
      local kind, id = ns.Kills.source(case[1])
      assert.are.equal(case[2], kind)
      assert.are.equal(case[3], id)
    end)
  end

  it("reads nothing from nil", function()
    assert.is_nil(support.loadCore().Kills.source(nil))
  end)
end)

describe("kills counted from loot windows", function()
  it("counts a corpse once, however often it is opened", function()
    local tracker = newTracker()
    tracker:start()
    local corpse = creature(BANDIT, "A1")

    tracker:lootSources(nil, { item(corpse, LINEN, 2), item(corpse, POTION, 1) })
    loot(tracker, LINEN, 2)
    tracker:lootWindowClosed()
    tracker:lootSources(nil, { item(corpse, POTION, 1) })
    loot(tracker, POTION)

    local detail = tracker:currentDetail()
    assert.are.equal(1, detail.kills)
    assert.are.same({ [BANDIT] = { kills = 1, value = 40 } }, mobsOf(detail))
    assert.are.equal(40, detail.valuePerKill)
  end)

  it("reads the same window again without counting its loot twice", function()
    local tracker = newTracker()
    tracker:start()
    local corpse = creature(BANDIT, "A1")

    -- LOOT_READY can fire more than once for one window.
    tracker:lootSources(nil, { item(corpse, LINEN, 2) })
    tracker:lootSources(nil, { item(corpse, LINEN, 2) })
    loot(tracker, LINEN, 2)
    loot(tracker, LINEN, 2)

    local detail = tracker:currentDetail()
    assert.are.same({ [BANDIT] = { kills = 1, value = 20 } }, mobsOf(detail))
    assert.are.equal(4, detail.items[1].quantity)
  end)

  it("adds skinning to the mob it killed, as loot but no kill", function()
    local tracker = newTracker()
    tracker:start()
    local corpse = creature(BANDIT, "A1")
    tracker:lootSources(nil, { item(corpse, LINEN, 1) })
    loot(tracker, LINEN)

    tracker:lootSources("gathering", { item(corpse, LEATHER, 2) })
    loot(tracker, LEATHER, 2)

    local detail = tracker:currentDetail()
    assert.are.equal(1, detail.kills)
    assert.are.same({ [BANDIT] = { kills = 1, value = 60 } }, mobsOf(detail))
    assert.are.equal(60, detail.lootedItemValue)
  end)

  it("counts a corpse only skinned as loot, with no kill and no mob", function()
    local tracker = newTracker()
    tracker:start()

    tracker:lootSources("gathering", { item(creature(BANDIT, "B2"), LEATHER, 2) })
    loot(tracker, LEATHER, 2)

    local detail = tracker:currentDetail()
    assert.are.equal(0, detail.kills)
    assert.are.same({}, detail.mobs)
    assert.is_nil(detail.valuePerKill)
    assert.are.equal(50, detail.lootedItemValue)
  end)

  it("counts a gathering node once per node, never as a kill", function()
    local tracker = newTracker()
    tracker:start()
    local vein = gameObject(VEIN, "C3")

    tracker:lootSources("gathering", { item(vein, COPPER_ORE, 2) })
    loot(tracker, COPPER_ORE, 2)
    tracker:lootSources("gathering", { item(vein, COPPER_ORE, 1) })
    loot(tracker, COPPER_ORE)

    local detail = tracker:currentDetail()
    assert.are.equal(0, detail.kills)
    assert.are.equal(1, detail.nodes)
    assert.are.same({}, detail.mobs)
    assert.are.equal(1, #detail.objects)
    assert.are.same({
      objectID = VEIN, count = 1, value = 150, valuePerNode = 150, coin = 0, topLink = COPPER_ORE,
      drops = { { link = COPPER_ORE, quantity = 3, value = 150 } },
    }, detail.objects[1])
  end)

  it("credits each slot of a window with several sources to its own source", function()
    local tracker = newTracker()
    tracker:start()
    local bandit, otherBandit, kobold = creature(BANDIT, "A1"), creature(BANDIT, "A2"), creature(KOBOLD, "K1")

    -- One slot of Linen from two bandits, a potion from the kobold, and
    -- the coin of all three in one slot.
    tracker:lootSources(nil, {
      item(bandit, LINEN, 2), item(otherBandit, LINEN, 1),
      item(kobold, POTION, 1),
      coin(bandit, 30), coin(otherBandit, 20), coin(kobold, 5),
    })
    loot(tracker, LINEN, 3)
    loot(tracker, POTION)
    tracker:chatLine("coin", "You loot 55 Copper")

    local detail = tracker:currentDetail()
    assert.are.equal(3, detail.kills)
    assert.are.same({
      [BANDIT] = { kills = 2, value = 30 + 50 },
      [KOBOLD] = { kills = 1, value = 20 + 5 },
    }, mobsOf(detail))
    assert.are.equal(35, detail.valuePerKill)
  end)

  it("counts a Pick Pocket window's loot, with no kill and no mob, then the kill", function()
    local tracker = newTracker()
    tracker:start()
    local bandit = creature(BANDIT, "A1")

    tracker:lootSources("pickpocket", { item(bandit, POTION, 1), coin(bandit, 12) })
    loot(tracker, POTION)
    tracker:chatLine("coin", "You loot 12 Copper")
    local picked = tracker:currentDetail()
    tracker:lootSources(nil, { item(bandit, LINEN, 1) })
    loot(tracker, LINEN)

    assert.are.equal(0, picked.kills)
    assert.are.same({}, picked.mobs)
    assert.are.equal(32, picked.total)
    local detail = tracker:currentDetail()
    assert.are.equal(1, detail.kills)
    assert.are.same({ [BANDIT] = { kills = 1, value = 10 } }, mobsOf(detail))
  end)

  it("counts a window whose sources the game hid as loot with no kill", function()
    local tracker = newTracker()
    tracker:start()

    tracker:hiddenLootWindow()
    loot(tracker, LINEN, 2)

    local detail = tracker:currentDetail()
    assert.are.equal(0, detail.kills)
    assert.are.equal(1, detail.hiddenLootWindows)
    assert.are.equal(20, detail.lootedItemValue)
    assert.is_nil(detail.valuePerKill)
  end)

  it("credits coin to the mob, in a group only the player's share", function()
    local tracker = newTracker()
    tracker:start()
    local corpse = creature(BANDIT, "A1")

    tracker:lootSources(nil, { coin(corpse, 90) })
    tracker:chatLine("coin", "Your share of the loot is 30 Copper.")

    local detail = tracker:currentDetail()
    assert.are.same({ [BANDIT] = { kills = 1, value = 30 } }, mobsOf(detail))
    assert.are.equal(30, detail.valuePerKill)
  end)

  it("credits a share to its own corpse only, not the next mob's coin to the first", function()
    local tracker = newTracker()
    tracker:start()

    tracker:lootSources(nil, { coin(creature(BANDIT, "A1"), 90) })
    tracker:chatLine("coin", "Your share of the loot is 30 Copper.")
    tracker:lootSources(nil, { coin(creature(KOBOLD, "K1"), 90) })
    tracker:chatLine("coin", "Your share of the loot is 30 Copper.")

    assert.are.same({
      [BANDIT] = { kills = 1, value = 30 },
      [KOBOLD] = { kills = 1, value = 30 },
    }, mobsOf(tracker:currentDetail()))
  end)

  it("splits a share of one window's coin between its corpses in proportion", function()
    local tracker = newTracker()
    tracker:start()

    tracker:lootSources(nil, { coin(creature(BANDIT, "A1"), 60), coin(creature(KOBOLD, "K1"), 30) })
    tracker:chatLine("coin", "Your share of the loot is 31 Copper.")
    tracker:lootSources(nil, { coin(creature(KOBOLD, "K2"), 9) })
    tracker:chatLine("coin", "You loot 9 Copper")

    local detail = tracker:currentDetail()
    assert.are.same({
      [BANDIT] = { kills = 1, value = 20 },
      [KOBOLD] = { kills = 2, value = 11 + 9 },
    }, mobsOf(detail))
    assert.are.equal(40, detail.rawGold)
  end)

  it("gives coin of unknown amount to the next coin line", function()
    local tracker = newTracker()
    tracker:start()

    tracker:lootSources(nil, { coin(creature(BANDIT, "A1"), nil) })
    tracker:chatLine("coin", "You loot 1 Silver, 5 Copper")

    assert.are.equal(105, tracker:currentDetail().valuePerKill)
  end)

  it("credits only loot that arrives: an item left on the corpse is no mob's", function()
    local clock = support.fakeClock(1000)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })

    -- Linen from somewhere else, once the window's has waited too long.
    clock.set(1000 + 11)
    loot(tracker, LINEN)

    local detail = tracker:currentDetail()
    assert.are.same({ [BANDIT] = { kills = 1, value = 0 } }, mobsOf(detail))
    assert.are.equal(10, detail.lootedItemValue)
  end)

  it("credits a line no window holds, such as a won roll, to no mob", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })

    loot(tracker, POTION)
    loot(tracker, LINEN, 3)

    local detail = tracker:currentDetail()
    assert.are.same({ [BANDIT] = { kills = 1, value = 10 } }, mobsOf(detail))
    assert.are.equal(50, detail.lootedItemValue)
  end)

  it("counts no kill while paused or with no session", function()
    local tracker = newTracker()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    tracker:hiddenLootWindow()
    tracker:start()
    tracker:pause()
    tracker:lootSources(nil, { item(creature(BANDIT, "A2"), LINEN, 1) })
    tracker:hiddenLootWindow()
    tracker:resume()
    loot(tracker, LINEN)

    local detail = tracker:currentDetail()
    assert.are.equal(0, detail.kills)
    assert.are.equal(0, detail.hiddenLootWindows)
    assert.are.same({}, detail.mobs)
  end)

  it("gives a session's pending loot to no later session", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    tracker:stop()
    tracker:start()

    loot(tracker, LINEN)

    assert.are.same({}, tracker:currentDetail().mobs)
  end)

  it("still knows a corpse it counted after a reload", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    local corpse = creature(BANDIT, "A1")
    tracker:lootSources(nil, { item(corpse, LINEN, 1) })
    loot(tracker, LINEN)

    tracker:gameUnloading()
    local reloaded = newTracker({ savedState = savedState })
    reloaded:gameLoaded("reload")
    reloaded:lootSources(nil, { item(corpse, POTION, 1) })
    loot(reloaded, POTION)

    local detail = reloaded:currentDetail()
    assert.are.equal(1, detail.kills)
    assert.are.same({ [BANDIT] = { kills = 1, value = 30 } }, mobsOf(detail))
  end)

  it("gives kills per hour of active time", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    for spawn = 1, 5 do
      tracker:lootSources(nil, { item(creature(KOBOLD, "K" .. spawn), LINEN, 1) })
    end
    clock.set(600)

    local figures = tracker:frameFigures()

    assert.are.equal(5, figures.kills)
    assert.are.equal(30, figures.killsPerHour)
  end)
end)

describe("value per kill", function()
  it("is nil with no kills, and the mobs' loot and coin per kill with some", function()
    local tracker = newTracker()
    tracker:start()
    assert.is_nil(tracker:frameFigures().valuePerKill)

    tracker:lootSources(nil, { item(creature(KOBOLD, "K1"), LINEN, 1), coin(creature(KOBOLD, "K1"), 7) })
    tracker:lootSources(nil, { item(creature(KOBOLD, "K2"), POTION, 1) })
    loot(tracker, LINEN)
    tracker:chatLine("coin", "You loot 7 Copper")
    loot(tracker, POTION)
    -- Loot from no mob doesn't count in it.
    tracker:hiddenLootWindow()
    loot(tracker, COPPER_ORE)

    assert.are.equal(18, tracker:frameFigures().valuePerKill)
  end)

  it("follows the current session's item values on refresh", function()
    local priceSource = support.fakePriceSource({ [LINEN] = { copper = 100, ageDays = 0 } })
    local tracker = newTracker({ priceSource = priceSource })
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 2) })
    loot(tracker, LINEN, 2)
    assert.are.equal(200, tracker:frameFigures().valuePerKill)

    priceSource.set(LINEN, 150, 0)
    tracker:refresh()

    assert.are.equal(300, tracker:frameFigures().valuePerKill)
  end)

  it("is frozen at stop, and follows the items when the session is re-priced", function()
    local clock = support.fakeClock(0)
    local priceSource = support.fakePriceSource({ [LINEN] = { copper = 100, ageDays = 0 } })
    local tracker = newTracker({ clock = clock, priceSource = priceSource })
    tracker:start("Westfall")
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 2) })
    loot(tracker, LINEN, 2)
    clock.set(3600)
    local stopped = tracker:stop()
    local key = tracker:history()[1].key

    priceSource.set(LINEN, 150, 0)
    local later = tracker:sessionDetail(key)
    local repriced = tracker:reprice(key)

    assert.are.equal(200, stopped.valuePerKill)
    assert.are.equal(1, stopped.kills)
    assert.are.equal(1, stopped.killsPerHour)
    assert.are.equal(200, later.valuePerKill)
    assert.are.same({ [BANDIT] = { kills = 1, value = 200 } }, mobsOf(later))
    assert.are.equal(300, repriced.valuePerKill)
    assert.are.same({ [BANDIT] = { kills = 1, value = 300 } }, mobsOf(repriced))
    assert.are.equal(1, repriced.kills)
  end)

  it("counts an item opened since as worth nothing to its mob", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 1), item(creature(BANDIT, "A1"), LINEN, 1) })
    loot(tracker, POTION)
    loot(tracker, LINEN)

    tracker:lootWindowOpened(118)

    assert.are.same({ [BANDIT] = { kills = 1, value = 10 } }, mobsOf(tracker:currentDetail()))
  end)

  it("names a node by the item it gave most units of, counting those opened since", function()
    local tracker = newTracker()
    tracker:start()
    local vein = gameObject(VEIN, "C3")
    tracker:lootSources("gathering", { item(vein, POTION, 2), item(vein, COPPER_ORE, 1) })
    loot(tracker, POTION, 2)
    loot(tracker, COPPER_ORE)

    tracker:lootWindowOpened(118)
    tracker:lootWindowClosed()
    tracker:lootWindowOpened(118)
    tracker:lootWindowClosed()

    assert.are.equal(POTION, tracker:currentDetail().objects[1].topLink)
  end)

  it("takes an opened unit off its mob, so the units left keep their value", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 2) })
    loot(tracker, POTION, 2)

    tracker:lootWindowOpened(118)

    assert.are.same({ [BANDIT] = { kills = 1, value = 20 } }, mobsOf(tracker:currentDetail()))
    assert.are.same({ { link = POTION, quantity = 1, value = 20 } }, tracker:currentDetail().mobs[1].drops)
  end)

  it("takes an opened unit off the mob or node that gave the item last", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 1) })
    loot(tracker, POTION)
    tracker:lootSources(nil, { item(creature(KOBOLD, "K1"), POTION, 1) })
    loot(tracker, POTION)

    tracker:lootWindowOpened(118)

    assert.are.same({
      [BANDIT] = { kills = 1, value = 20 },
      [KOBOLD] = { kills = 1, value = 0 },
    }, mobsOf(tracker:currentDetail()))
  end)

  it("takes an opened unit off the mob holding most when the last one gave all it had", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 2) })
    loot(tracker, POTION, 2)
    tracker:lootSources(nil, { item(creature(KOBOLD, "K1"), POTION, 1) })
    loot(tracker, POTION)

    tracker:lootWindowOpened(118)
    tracker:lootWindowOpened(118)

    assert.are.same({
      [BANDIT] = { kills = 1, value = 20 },
      [KOBOLD] = { kills = 1, value = 0 },
    }, mobsOf(tracker:currentDetail()))
  end)

  it("takes nothing off a mob for an opened unit no mob gave, such as a won roll", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), POTION, 1) })
    loot(tracker, POTION)
    loot(tracker, POTION) -- won on a roll, from no window

    tracker:lootWindowOpened(118)

    assert.are.same({ [BANDIT] = { kills = 1, value = 20 } }, mobsOf(tracker:currentDetail()))
  end)

  it("takes an opened unit off the node that gave it", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(gameObject(VEIN, "V1"), COPPER_ORE, 2) })
    loot(tracker, COPPER_ORE, 2)

    tracker:lootWindowOpened(2770)

    local node = tracker:currentDetail().objects[1]
    assert.are.equal(50, node.value)
  end)
end)

describe("a session's mobs", function()
  it("lists the mobs by loot value, with each one's drops", function()
    local tracker = newTracker()
    tracker:start()
    tracker:lootSources(nil, { item(creature(KOBOLD, "K1"), POTION, 1) })
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1), coin(creature(BANDIT, "A1"), 50) })
    tracker:lootSources(nil, { item(creature(BANDIT, "A2"), LINEN, 2) })
    loot(tracker, POTION)
    loot(tracker, LINEN)
    tracker:chatLine("coin", "You loot 50 Copper")
    loot(tracker, LINEN, 2)

    local mobs = tracker:currentDetail().mobs

    assert.are.same({
      {
        npcID = BANDIT, kills = 2, value = 80, valuePerKill = 40, coin = 50,
        drops = { { link = LINEN, quantity = 3, value = 30 } },
      },
      {
        npcID = KOBOLD, kills = 1, value = 20, valuePerKill = 20, coin = 0,
        drops = { { link = POTION, quantity = 1, value = 20 } },
      },
    }, mobs)
  end)

  it("keeps a stopped session's mobs in the history, without their GUIDs", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    tracker:lootSources("gathering", { item(gameObject(VEIN, "C3"), COPPER_ORE, 1) })
    loot(tracker, LINEN)
    loot(tracker, COPPER_ORE)
    tracker:stop()

    local stored = savedState.history[1]
    assert.are.same({
      [BANDIT] = {
        kills = 1, coin = 0, items = { [LINEN] = 1 }, drops = { [LINEN] = 1 },
        timeBuckets = { [1] = { kills = 1, drops = { [LINEN] = 1 }, corpses = 1 } },
      },
    }, stored.mobs)
    assert.are.same({ [VEIN] = { count = 1, coin = 0, items = { [COPPER_ORE] = 1 }, drops = { [COPPER_ORE] = 1 } } },
      stored.objects)
    assert.is_nil(stored.lootedGuids)
    assert.are.equal(1, stored.nodes)
  end)

  it("forgets the corpses and nodes looted longer ago than one can still be looted", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    local old, recent, latest = creature(BANDIT, "A1"), creature(BANDIT, "A2"), creature(BANDIT, "A3")
    tracker:lootSources(nil, { item(old, LINEN, 1) })
    loot(tracker, LINEN)
    clock.set(1000)
    tracker:lootSources(nil, { item(recent, LINEN, 1) })
    loot(tracker, LINEN)
    clock.set(2000)
    tracker:lootSources(nil, { item(latest, LINEN, 1) })
    loot(tracker, LINEN)

    local session = savedState.currentSessions["Farmer-Realm"]
    local guids = {}
    for guid in pairs(session.lootedGuids) do
      guids[guid] = true
    end
    assert.are.same({ [recent] = true, [latest] = true }, guids)
    local gave = {}
    for key in pairs(session.gaveItems) do
      table.insert(gave, key)
    end
    table.sort(gave)
    local sameKey = support.loadCore().ItemLinks.sameItemKey(LINEN)
    assert.are.same({ recent .. "\n" .. sameKey, latest .. "\n" .. sameKey }, gave)
    -- A corpse still lootable is still one kill.
    tracker:lootSources(nil, { item(latest, LINEN, 1) })
    loot(tracker, LINEN)
    assert.are.equal(3, tracker:frameFigures().kills)
    assert.are.equal(3, session.mobs[BANDIT].drops[LINEN])
  end)

  it("times the looted corpses of a session saved before they were, then forgets them in time", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    local session = savedState.currentSessions["Farmer-Realm"]
    local sameKey = support.loadCore().ItemLinks.sameItemKey(LINEN)
    local old, gave = creature(BANDIT, "A1"), creature(BANDIT, "A2")
    session.lootedGuids = { [old] = true, [gave] = "gave" }
    session.gaveItems = { [gave .. "\n" .. sameKey] = true }
    session.kills = 2
    session.mobs = { [BANDIT] = { kills = 2, coin = 0, items = { [LINEN] = 1 }, drops = { [LINEN] = 1 } } }
    tracker:gameUnloading()

    local later = newTracker({ savedState = savedState, clock = clock })
    later:gameLoaded("reload")
    later:resume()
    clock.set(100)
    -- The corpse that gave Linen before the upgrade, opened again: no
    -- second kill and no second drop.
    later:lootSources(nil, { item(gave, LINEN, 1) })
    loot(later, LINEN)

    assert.are.equal(2, session.mobs[BANDIT].kills)
    assert.are.equal(1, session.mobs[BANDIT].drops[LINEN])
    assert.are.equal(100, session.lootedGuids[old].at)
    assert.is_nil(session.lootedGuids[old].gave)
    assert.is_true(session.lootedGuids[gave].gave)

    clock.set(100 + 30 * 60 + 1)
    local fresh = creature(BANDIT, "A3")
    later:lootSources(nil, { item(fresh, LINEN, 1) })
    loot(later, LINEN)

    local guids = {}
    for guid in pairs(session.lootedGuids) do
      guids[guid] = true
    end
    assert.are.same({ [fresh] = true }, guids)
    local keys = {}
    for key in pairs(session.gaveItems) do
      keys[key] = true
    end
    assert.are.same({ [fresh .. "\n" .. sameKey] = true }, keys)
    assert.are.equal(2, session.mobs[BANDIT].drops[LINEN])
  end)

  it("opens a session stored before kills were counted", function()
    local stored = {
      character = "Grimble-", startZone = "Westfall", startedAt = 1000, stoppedAt = 4600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 26, total = 26, gph = 26, unreadableLines = 0,
      items = { [LINEN] = { quantity = 2, itemValue = 13, pricing = "vendor" } },
    }
    local tracker = newTracker({ savedState = { schemaVersion = 1, currentSessions = {}, history = { stored } } })
    local key = tracker:history()[1].key

    local detail = tracker:sessionDetail(key)
    local repriced = tracker:reprice(key)

    assert.is_nil(detail.kills)
    assert.is_nil(detail.valuePerKill)
    assert.are.same({}, detail.mobs)
    assert.are.same({}, detail.objects)
    assert.is_nil(repriced.kills)
    assert.is_nil(stored.kills)
    assert.are.same({}, tracker:mobStats())
    assert.are.same({ kills = 0, value = 0, isToCheck = false }, tracker:mobTotal(BANDIT))
  end)

  it("counts from now in a session started before kills were counted", function()
    local session = {
      state = "running", startedAt = 0, runStartedAt = 0, accumulatedSeconds = 0,
      rawGold = 0, unreadableLines = 0, items = {}, spending = {}, consumed = {},
    }
    local tracker = newTracker({
      savedState = { currentSessions = { ["Farmer-Realm"] = session }, history = {} },
    })
    assert.are.equal(0, tracker:frameFigures().kills)

    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    loot(tracker, LINEN)

    assert.are.equal(1, tracker:frameFigures().kills)
    assert.are.equal(10, tracker:frameFigures().valuePerKill)
  end)
end)

describe("the history by mob", function()
  -- Runs one session of `character` in `zone`, one hour long, killing
  -- `kills` mobs of `npcID`, each giving `linen` Linen.
  local function farm(tracker, clock, zone, npcID, kills, linen)
    tracker:start(zone)
    for spawn = 1, kills do
      tracker:lootSources(nil, { item(creature(npcID, zone .. spawn), LINEN, linen) })
      loot(tracker, LINEN, linen)
    end
    clock.set(clock.now() + 3600)
    tracker:stop()
  end

  it("totals each mob over the sessions, per character or for all", function()
    local savedState, clock = {}, support.fakeClock(0)
    local main = newTracker({ savedState = savedState, clock = clock, character = "Grimble-" })
    local alt = newTracker({ savedState = savedState, clock = clock, character = "Fizzle-" })
    farm(main, clock, "Westfall", BANDIT, 4, 1)
    farm(main, clock, "Elwynn Forest", BANDIT, 2, 4)
    farm(alt, clock, "Elwynn Forest", KOBOLD, 3, 1)
    farm(main, clock, "Elwynn Forest", KOBOLD, 1, 1)

    assert.are.same({
      { npcID = BANDIT, kills = 6, sessions = 2, value = 120, valuePerKill = 20, netPerKill = 20,
        bestZone = "Elwynn Forest", bestValuePerKill = 40, bestLink = LINEN, toCheck = 0 },
      { npcID = KOBOLD, kills = 4, sessions = 2, value = 40, valuePerKill = 10, netPerKill = 10,
        bestZone = "Elwynn Forest", bestValuePerKill = 10, bestLink = LINEN, toCheck = 0 },
    }, main:mobStats())
    assert.are.same({
      { npcID = KOBOLD, kills = 3, sessions = 1, value = 30, valuePerKill = 10, netPerKill = 10,
        bestZone = "Elwynn Forest", bestValuePerKill = 10, bestLink = LINEN, toCheck = 0 },
    }, alt:mobStats("Fizzle-"))
    assert.are.equal(2, #main:mobStats("Grimble-"))
    assert.are.same({ kills = 4, value = 40, valuePerKill = 10, isToCheck = false }, main:mobTotal(KOBOLD))
    assert.are.same({ kills = 0, value = 0, isToCheck = false }, main:mobTotal(9999))
  end)

  it("names an unknown start zone last among zones of equal value per kill", function()
    local savedState, clock = {}, support.fakeClock(0)
    local tracker = newTracker({ savedState = savedState, clock = clock })
    tracker:start()
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    loot(tracker, LINEN)
    tracker:stop()
    farm(tracker, clock, "Westfall", BANDIT, 1, 1)

    assert.are.equal("Westfall", tracker:mobStats()[1].bestZone)
  end)

  it("counts the current sessions too, each as one session more", function()
    local savedState, clock = {}, support.fakeClock(0)
    local main = newTracker({ savedState = savedState, clock = clock, character = "Grimble-" })
    local alt = newTracker({ savedState = savedState, clock = clock, character = "Fizzle-" })
    farm(main, clock, "Westfall", BANDIT, 1, 1)
    alt:start("Elwynn Forest")
    alt:lootSources(nil, { item(creature(BANDIT, "B1"), LINEN, 3) })
    loot(alt, LINEN, 3)
    main:start("Westfall")
    main:lootSources(nil, { item(creature(BANDIT, "A2"), LINEN, 1) })

    assert.are.same({
      { npcID = BANDIT, kills = 3, sessions = 3, value = 40, valuePerKill = 13, netPerKill = 13,
        bestZone = "Elwynn Forest", bestValuePerKill = 30, bestLink = LINEN, toCheck = 0 },
    }, main:mobStats())
    assert.are.equal(2, main:mobStats("Grimble-")[1].kills)
    assert.are.same({ kills = 3, value = 40, valuePerKill = 13, isToCheck = false }, main:mobTotal(BANDIT))
  end)
end)

describe("a session's kills as text to copy", function()
  local ns = support.loadCore()

  it("gives kills, kills per hour, value per kill and nodes", function()
    assert.are.equal("Kills: 12 (30/h), 1g 20s per kill · Nodes: 3",
      ns.SessionText.killsLine({ kills = 12, killsPerHour = 30, valuePerKill = 12000, nodes = 3 }))
    assert.are.equal("Nodes: 2", ns.SessionText.killsLine({ kills = 0, killsPerHour = 0, nodes = 2 }))
  end)

  it("gives nothing with neither, or for a session stored before kills were counted", function()
    assert.is_nil(ns.SessionText.killsLine({ kills = 0, killsPerHour = 0, nodes = 0 }))
    assert.is_nil(ns.SessionText.killsLine({}))
  end)

  it("goes in the session's text after its figures", function()
    local tracker = newTracker()
    tracker:start("Westfall")
    tracker:lootSources(nil, { item(creature(BANDIT, "A1"), LINEN, 1) })
    loot(tracker, LINEN)

    local text = ns.SessionText.of(tracker:currentDetail(), {
      priceSource = "none", sourceLabel = tostring, ahCut = 0, stalePrices = "use",
      timestamp = tostring,
    })

    assert.truthy(text:find("Net GPH: —\nKills: 1 (—/h), 10c per kill\nSources: mobs 10c\nTop items:", 1, true))
  end)
end)
