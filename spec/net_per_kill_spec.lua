local support = require("spec.support.tracker")

-- Net per kill and net GPH by zone (#74).

local LINEN = support.itemLink(2589, "Linen Cloth")
local POTION = support.itemLink(118, "Minor Healing Potion")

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
    [POTION] = vendorItem(118, 20),
  })
  return support.newTracker(ports)
end

local function kill(tracker, npcID, spawn)
  tracker:lootSources(nil, { { guid = creature(npcID, spawn), link = LINEN, quantity = 1 } })
  tracker:chatLine("loot", "You receive loot: " .. LINEN)
end

describe("a session's net per kill", function()
  -- 10 bandits each worth a Linen (10c); 30c of repairs and two potions
  -- (40c) used: 7c of costs per kill.
  local function farm(tracker)
    tracker:start("Westfall")
    for spawn = 1, 10 do
      kill(tracker, BANDIT, "A" .. spawn)
    end
    tracker:spent("repair", 30)
    tracker:consumed(POTION, 2)
  end

  it("takes the session's costs over its kills off its value per kill", function()
    local tracker = newTracker()
    farm(tracker)

    local figures = tracker:frameFigures()
    assert.are.equal(10, figures.valuePerKill)
    assert.are.equal(7, figures.costsPerKill)
    assert.are.equal(3, figures.netPerKill)

    local stopped = tracker:stop()
    assert.are.equal(7, stopped.costsPerKill)
    assert.are.equal(3, stopped.netPerKill)
    assert.are.equal(3, tracker:sessionDetail(stopped.key).netPerKill)
  end)

  it("reads as value, costs and net per kill", function()
    local ns = support.loadCore()
    local money = function(copper) return copper .. "c" end
    assert.are.equal("34c per kill · 6c costs · 28c net",
      ns.Kills.perKillText({ valuePerKill = 34, costsPerKill = 6, netPerKill = 28 }, money))
    assert.are.equal("34c per kill", ns.Kills.perKillText({ valuePerKill = 34 }, money))
    assert.is_nil(ns.Kills.perKillText({ kills = 0 }, money))
  end)

  it("is unknown with no kills", function()
    local tracker = newTracker()
    tracker:start()
    tracker:spent("repair", 30)
    local figures = tracker:frameFigures()
    assert.is_nil(figures.costsPerKill)
    assert.is_nil(figures.netPerKill)
  end)

  it("can be below zero", function()
    local tracker = newTracker()
    tracker:start()
    kill(tracker, BANDIT, "A1")
    tracker:spent("repair", 500)
    assert.are.equal(-490, tracker:frameFigures().netPerKill)
  end)

  it("is worked out for a session stored before it when re-priced, and nil until then", function()
    local stored = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 0, lootedItemValue = 40, total = 40, gph = 40, unreadableLines = 0,
      spent = 20, consumedValue = 0, net = 20, netGph = 20, spending = { repair = 20 }, consumed = {},
      items = { [LINEN] = { quantity = 4, itemValue = 10, pricing = "vendor" } },
      kills = 4, killsPerHour = 4, valuePerKill = 10, nodes = 0, hiddenLootWindows = 0,
      mobs = { [BANDIT] = { kills = 4, coin = 0, items = { [LINEN] = 4 } } },
    }
    local tracker = newTracker({ savedState = { history = { stored } } })
    local key = tracker:history()[1].key

    assert.is_nil(tracker:sessionDetail(key).netPerKill)
    local repriced = tracker:reprice(key)
    assert.are.equal(5, repriced.costsPerKill)
    assert.are.equal(5, repriced.netPerKill)
  end)
end)

describe("the Mobs section's net per kill", function()
  it("shares each session's costs over its kills: a mob carries costs times its kills over the session's", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start("Westfall")
    for spawn = 1, 3 do
      kill(tracker, BANDIT, "A" .. spawn)
    end
    kill(tracker, KOBOLD, "B1")
    tracker:spent("repair", 40)
    tracker:stop()
    -- A second session with no costs: the bandit's share stays 30 over 5 kills.
    tracker:start("Westfall")
    kill(tracker, BANDIT, "C1")
    kill(tracker, BANDIT, "C2")

    local rows = {}
    for _, row in ipairs(tracker:mobStats()) do
      rows[row.npcID] = row
    end
    assert.are.equal(10, rows[BANDIT].valuePerKill)
    assert.are.equal(4, rows[BANDIT].netPerKill)
    assert.are.equal(0, rows[KOBOLD].netPerKill)
  end)

  it("counts the current session's costs", function()
    local tracker = newTracker()
    tracker:start()
    kill(tracker, BANDIT, "A1")
    kill(tracker, BANDIT, "A2")
    tracker:consumed(POTION, 1)
    assert.are.equal(0, tracker:mobStats()[1].netPerKill)
  end)

  it("is unknown for a mob none of whose sessions kept its costs", function()
    local stored = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600, items = {},
      kills = 2, mobs = { [BANDIT] = { kills = 2, coin = 20, items = {} } },
    }
    local tracker = newTracker({ savedState = { history = { stored } } })
    local row = tracker:mobStats()[1]
    assert.are.equal(10, row.valuePerKill)
    assert.is_nil(row.netPerKill)
  end)

  it("shares the costs over the kills of the sessions that kept them only", function()
    local old = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600, items = {},
      kills = 3, mobs = { [BANDIT] = { kills = 3, coin = 30, items = {} } },
    }
    local newer = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600, items = {},
      kills = 2, spent = 8, consumedValue = 0, mobs = { [BANDIT] = { kills = 2, coin = 20, items = {} } },
    }
    local tracker = newTracker({ savedState = { history = { old, newer } } })
    -- 10 per kill over 5 kills, less 8 of costs over the 2 kills that carry them.
    assert.are.equal(6, tracker:mobStats()[1].netPerKill)
  end)

  it("takes no costs from a session stored before kills were counted", function()
    local stored = {
      character = "Farmer-Realm", startedAt = 0, stoppedAt = 3600, activeTime = 3600, items = {},
      spent = 1000, mobs = { [BANDIT] = { kills = 2, coin = 20, items = {} } },
    }
    local tracker = newTracker({ savedState = { history = { stored } } })
    assert.are.equal(10, tracker:mobStats()[1].netPerKill)
  end)
end)

describe("net GPH and deaths by zone", function()
  it("takes net gold over the zone's active time, and the deaths of all but its raid nights", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start("Westfall")
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:spent("repair", 2000)
    tracker:died()
    tracker:died()
    clock.set(3600)
    tracker:stop()
    tracker:start("Westfall", "raid")
    tracker:died()
    clock.set(7200)
    tracker:stop()

    local row = tracker:zoneStats()[1]
    -- 8000 net over the first hour, nothing over the raid night's.
    assert.are.equal(4000, row.netGph)
    assert.are.equal(2, row.deaths)
  end)

  it("leaves out sessions stored before spending was counted, and has none when no session has it", function()
    local old = {
      character = "Farmer-Realm", startZone = "Duskwood", startedAt = 0, stoppedAt = 3600, activeTime = 3600,
      rawGold = 9000, lootedItemValue = 0, total = 9000, gph = 9000, unreadableLines = 0, items = {},
    }
    local newer = {
      character = "Farmer-Realm", startZone = "Westfall", startedAt = 0, stoppedAt = 1800, activeTime = 1800,
      rawGold = 2000, lootedItemValue = 0, total = 2000, gph = 4000, unreadableLines = 0, items = {},
      spent = 500, consumedValue = 0, net = 1500, netGph = 3000, deaths = 1,
    }
    local mixed = {
      character = "Farmer-Realm", startZone = "Westfall", startedAt = 0, stoppedAt = 1800, activeTime = 1800,
      rawGold = 4000, lootedItemValue = 0, total = 4000, gph = 8000, unreadableLines = 0, items = {},
    }
    local tracker = newTracker({ savedState = { history = { old, newer, mixed } } })

    local byZone = {}
    for _, row in ipairs(tracker:zoneStats()) do
      byZone[row.zone] = row
    end
    assert.is_nil(byZone.Duskwood.netGph)
    assert.are.equal(0, byZone.Duskwood.deaths)
    assert.are.equal(3000, byZone.Westfall.netGph)
    assert.are.equal(1, byZone.Westfall.deaths)
  end)
end)
