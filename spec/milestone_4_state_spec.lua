local support = require("spec.support.tracker")

-- Milestone 5 reads the saved state milestone 4 left without a migration
-- (CODING_STANDARDS.md): a current session saved mid-farm, before quarter
-- hours, income sources, the corpse counter and Reals were kept, resumes,
-- loots and stops under the new code, and every new figure starts where
-- the session picked up, never before.

local LINEN = support.itemLink(2589, "Linen Cloth")
local REALS = 3469
local BANDIT = 116
local CHARACTER = "Farmer-Realm"

local function creature(npcID, spawn)
  return ("Creature-0-5250-0-1429-%d-%s"):format(npcID, spawn)
end

local function fakeCurrencies(reals)
  local port = {}
  function port.quantity(currencyID)
    return currencyID == REALS and reals or nil
  end
  function port.set(n)
    reals = n
  end
  return port
end

-- A KezanDB as milestone 4 left it at logout: a session running for 40
-- minutes of active time in Westfall, with 3 Bandit kills that gave 3
-- Linen, counted before corpses were. No timeBuckets, sources, currencies,
-- gaveItems or drops; lootedGuids holds true, as milestone 4 kept it.
local function milestone4State()
  return {
    schemaVersion = 1,
    currentSessions = {
      [CHARACTER] = {
        state = "running",
        startZone = "Westfall",
        startedAt = 0,
        runStartedAt = 0,
        accumulatedSeconds = 0,
        lastSavedAt = 2400,
        rawGold = 300,
        unreadableLines = 0,
        spent = 0,
        consumed = {},
        items = { [LINEN] = { quantity = 3, itemValue = 10, pricing = "vendor" } },
        kills = 3,
        nodes = 0,
        hiddenLootWindows = 0,
        lootedGuids = { [creature(BANDIT, "A1")] = true },
        mobs = { [BANDIT] = { kills = 3, coin = 300, items = { [LINEN] = 3 } } },
        objects = {},
      },
    },
    history = {},
  }
end

local function newTracker(savedState, clock, currencies)
  return support.newTracker({
    clock = clock,
    savedState = savedState,
    character = CHARACTER,
    currencies = currencies,
    itemFacts = support.fakeItemFacts({
      [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 },
    }),
  })
end

describe("a milestone 4 saved state with a session running at logout", function()
  local savedState, clock, currencies, tracker

  before_each(function()
    savedState = milestone4State()
    clock = support.fakeClock(5000)
    currencies = fakeCurrencies(10)
    tracker = newTracker(savedState, clock, currencies)
    tracker:gameLoaded("login")
    tracker:resume()
  end)

  -- Ten minutes more: two Bandits, each giving one Linen and 50 copper,
  -- and 4 Reals from a boss in between.
  local function farm()
    for index, spawn in ipairs({ "B1", "B2" }) do
      clock.set(5000 + index * 300)
      local corpse = creature(BANDIT, spawn)
      tracker:lootSources(nil, {
        { guid = corpse, link = LINEN, quantity = 1 },
        { guid = corpse, coin = true, quantity = 50 },
      })
      tracker:chatLine("loot", "You receive loot: " .. LINEN)
      tracker:chatLine("coin", "You loot 50 Copper")
      tracker:lootWindowClosed()
    end
    currencies.set(14)
    clock.set(5000 + 600)
  end

  it("loads, resumes and keeps its figures", function()
    local detail = tracker:currentDetail()
    assert.are.equal(300, detail.rawGold)
    assert.are.equal(3, detail.kills)
  end)

  it("counts its new kills, coin and drops on top of the old ones", function()
    farm()
    local tally = savedState.currentSessions[CHARACTER].mobs[BANDIT]
    assert.are.equal(5, tally.kills)
    assert.are.equal(400, tally.coin)
    assert.are.equal(5, tally.items[LINEN])
    -- A tally made before the corpse counter gets no drops: its chances
    -- come from its units (Core/Kills.lua).
    assert.is_nil(tally.drops)
  end)

  it("times the GUIDs milestone 4 saved at the first read, and forgets them once no longer lootable", function()
    farm()
    local looted = savedState.currentSessions[CHARACTER].lootedGuids
    assert.are.equal(5300, looted[creature(BANDIT, "A1")].at)
    assert.is_not_nil(looted[creature(BANDIT, "B1")])

    clock.set(5300 + 30 * 60 + 1)
    tracker:lootSources(nil, { { guid = creature(BANDIT, "C1"), link = LINEN, quantity = 1 } })
    assert.is_nil(looted[creature(BANDIT, "A1")])
  end)

  it("counts the Reals gained since it resumed, not those already held", function()
    farm()
    tracker:pause()
    local detail = tracker:currentDetail()
    assert.are.equal(4, detail.reals)
  end)

  it("starts its quarter hours where it picked up, at 40 minutes, on stopping", function()
    farm()
    tracker:stop()
    local detail = tracker:sessionDetail(tracker:history()[1].key)
    assert.is_true(#detail.overTime > 0)
    for _, row in ipairs(detail.overTime) do
      assert.is_true(row.label ~= "0–15 min" and row.label ~= "15–30 min",
        "a row before the session picked up: " .. row.label)
    end
    assert.are.equal(2, detail.overTime[#detail.overTime].kills)
  end)

  it("gives its mob a drop table read from its units, marked as such", function()
    farm()
    local mob = tracker:mobDropTable(BANDIT)
    assert.are.equal(5, mob.kills)
    assert.are.equal(LINEN, mob.drops[1].link)
    assert.are.equal(5, mob.drops[1].units)
    assert.is_true(mob.drops[1].estimated)
  end)
end)
