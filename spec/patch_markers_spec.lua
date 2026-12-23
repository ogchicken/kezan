local support = require("spec.support.tracker")

-- Patch markers (Core/PatchMarkers.lua): the Zones, Mobs and Nodes
-- figures from before a hotfix told from those since.

local HOTFIX = 1797552000 -- 18 December 2026, 00:00 UTC
local BANDIT = 116
local HERB = 1618
local LINEN = support.itemLink(2589, "Linen Cloth")
local PEACEBLOOM = support.itemLink(2447, "Peacebloom")

local function newTracker(clock, savedState)
  return support.newTracker({
    clock = clock, savedState = savedState,
    itemFacts = support.fakeItemFacts({
      [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 },
      [PEACEBLOOM] = { itemID = 2447, quality = 1, soulbound = false, vendorValue = 5 },
    }),
  })
end

-- Starts a session in Westfall at `startedAt` that kills one bandit for a
-- linen and opens one herb node for a peacebloom.
local function farm(tracker, clock, startedAt)
  clock.set(startedAt)
  tracker:start("Westfall")
  local corpse = ("Creature-0-5250-0-1429-%d-%d"):format(BANDIT, startedAt)
  tracker:lootSources(nil, { { guid = corpse, link = LINEN, quantity = 1 } })
  tracker:chatLine("loot", "You receive loot: " .. LINEN)
  local node = ("GameObject-0-5250-0-1429-%d-%d"):format(HERB, startedAt)
  tracker:lootSources("herbalism", { { guid = node, link = PEACEBLOOM, quantity = 1 } })
  tracker:chatLine("loot", "You receive loot: " .. PEACEBLOOM)
  clock.set(startedAt + 1800)
end

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local copied = {}
  for key, entry in pairs(value) do
    copied[key] = copy(entry)
  end
  return copied
end

describe("patch markers", function()
  local PatchMarkers = support.loadCore().PatchMarkers

  it("lists the hotfix of 17 December 2026, in order of time", function()
    assert.are.equal(HOTFIX, PatchMarkers.latest().at)
    assert.are.equal("Since 17 Dec", PatchMarkers.sinceText(PatchMarkers.latest()))
    for index = 2, #PatchMarkers.LIST do
      assert.is_true(PatchMarkers.LIST[index].at > PatchMarkers.LIST[index - 1].at)
    end
  end)

  it("puts a session on a side by its start", function()
    local across, since, unknown = { startedAt = HOTFIX - 1 }, { startedAt = HOTFIX }, {}
    assert.are.same({ since }, PatchMarkers.sessionsSince({ across, since, unknown }, HOTFIX))
    assert.are.same({ across, since, unknown }, PatchMarkers.sessionsSince({ across, since, unknown }, nil))
  end)
end)

describe("the figures since a patch marker", function()
  local clock, tracker, savedState

  before_each(function()
    clock = support.fakeClock(0)
    savedState = {}
    tracker = newTracker(clock, savedState)
    farm(tracker, clock, HOTFIX - 86400)
    tracker:stop()
    farm(tracker, clock, HOTFIX + 60)
    tracker:stop()
    -- Still going.
    farm(tracker, clock, HOTFIX + 7200)
  end)

  it("count only the sessions started since, the current one with them", function()
    assert.are.equal(2, tracker:zoneStats()[1].sessions)
    assert.are.equal(1, tracker:zoneStats(nil, HOTFIX)[1].sessions)
    assert.are.equal(15, tracker:zoneTodayValues(nil, HOTFIX)["Westfall"].nowTotal)
    assert.are.equal(3, tracker:mobStats()[1].kills)
    assert.are.equal(2, tracker:mobStats(nil, HOTFIX)[1].kills)
    assert.are.equal(3, tracker:nodeStats()[1].opened)
    assert.are.equal(2, tracker:nodeStats(nil, HOTFIX)[1].opened)
    assert.are.equal(2, tracker:mobDropTable(BANDIT, nil, HOTFIX).kills)
    assert.are.equal(2, tracker:nodeDropTable(HERB, nil, HOTFIX).opened)
  end)

  it("have no rows when nothing was farmed since", function()
    assert.are.same({}, tracker:zoneStats(nil, HOTFIX + 86400))
    assert.are.same({}, tracker:mobStats(nil, HOTFIX + 86400))
    assert.is_nil(tracker:mobDropTable(BANDIT, nil, HOTFIX + 86400))
    assert.is_nil(tracker:nodeDropTable(HERB, nil, HOTFIX + 86400))
  end)

  it("are said to mix both sides only when a drop table does", function()
    local PatchMarkers = support.loadCore().PatchMarkers
    local sides = tracker:mobDropTable(BANDIT).patch
    assert.are.equal("Mixes both sides of the 17 Dec hotfix: 1 kill before, 2 since", PatchMarkers.sidesText(sides))
    sides = tracker:nodeDropTable(HERB).patch
    assert.are.equal("Mixes both sides of the 17 Dec hotfix: 1 node before, 2 since", PatchMarkers.sidesText(sides))
    assert.is_nil(tracker:mobDropTable(BANDIT, nil, HOTFIX).patch)
    assert.is_nil(tracker:nodeDropTable(HERB, nil, HOTFIX).patch)
    assert.is_nil(tracker:mobDropTable(BANDIT, "Other-Realm"))
  end)

  it("are said to mix both sides by the sessions of the character asked for alone", function()
    local PatchMarkers = support.loadCore().PatchMarkers
    local function kills(character, startedAt, count)
      return { character = character, startedAt = startedAt, mobs = { [BANDIT] = { kills = count } } }
    end
    local sessions = {
      kills("Farmer-", HOTFIX - 60, 1), kills("Farmer-", HOTFIX + 60, 2),
      kills("Banker-", HOTFIX - 60, 4), kills("Miner-", HOTFIX + 60, 8),
    }
    local function counts(character)
      local sides = PatchMarkers.sides(sessions, "mobs", "kills", BANDIT, character)
      return sides and { sides.before, sides.after }
    end
    assert.are.same({ 5, 10 }, counts(nil))
    assert.are.same({ 1, 2 }, counts("Farmer-"))
    assert.is_nil(counts("Banker-"))
    assert.is_nil(counts("Miner-"))
  end)

  it("leave the history as it was", function()
    local before = copy(savedState.history)
    tracker:mobDropTable(BANDIT, nil, HOTFIX)
    tracker:zoneStats(nil, HOTFIX)
    assert.are.same(before, savedState.history)
  end)
end)
