local support = require("spec.support.tracker")

-- The zone page (Core/ZonePage.lua): one row of the Zones section opened.

local LINEN = support.itemLink(2589, "Linen Cloth")
local PEACEBLOOM = support.itemLink(2447, "Peacebloom")
local BANDIT, KOBOLD, HERB = 116, 6, 1618

local clock, tracker, savedState

local function newTracker(ports)
  ports.clock = clock
  ports.savedState = savedState
  ports.itemFacts = support.fakeItemFacts({
    [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 },
    [PEACEBLOOM] = { itemID = 2447, quality = 1, soulbound = false, vendorValue = 5 },
  })
  return support.newTracker(ports)
end

-- Runs a session of `seconds` that kills `kills` of the mob for one linen
-- each and opens `herbs` nodes for one peacebloom each.
local function farm(zone, startedAt, seconds, npcID, kills, herbs, kind)
  clock.set(startedAt)
  tracker:start(zone, kind)
  for kill = 1, kills do
    local corpse = ("Creature-0-5250-0-1429-%d-%d%d"):format(npcID, startedAt, kill)
    tracker:lootSources(nil, { { guid = corpse, link = LINEN, quantity = 1 } })
    tracker:chatLine("loot", "You receive loot: " .. LINEN)
  end
  for herb = 1, herbs do
    local node = ("GameObject-0-5250-0-1429-%d-%d%d"):format(HERB, startedAt, herb)
    tracker:lootSources("herbalism", { { guid = node, link = PEACEBLOOM, quantity = 1 } })
    tracker:chatLine("loot", "You receive loot: " .. PEACEBLOOM)
  end
  clock.set(startedAt + seconds)
  return tracker:stop()
end

describe("the zone page", function()
  before_each(function()
    clock, savedState = support.fakeClock(0), {}
    tracker = newTracker({})
    farm("Westfall", 1000, 600, BANDIT, 1, 1)
    farm("Westfall", 5000, 1200, KOBOLD, 3, 0)
    farm("Duskwood", 9000, 600, BANDIT, 5, 0)
    farm(nil, 12000, 600, BANDIT, 2, 0)
  end)

  it("shows the figures of the zone's row", function()
    local row
    for _, entry in ipairs(tracker:zoneStats()) do
      row = entry.zone == "Westfall" and entry or row
    end
    local page = tracker:zonePage("Westfall")
    assert.are.same(row, page.figures)
    assert.are.same(tracker:zoneTodayValues()["Westfall"], page.today)
  end)

  it("lists its sessions, newest first, as the history does", function()
    local page = tracker:zonePage("Westfall")
    assert.are.equal(2, #page.sessions)
    assert.are.equal(5000, page.sessions[1].startedAt)
    assert.are.equal(1000, page.sessions[2].startedAt)
    assert.are.same(tracker:history()[3], page.sessions[1])
    assert.is_table(tracker:sessionDetail(page.sessions[1].key))
  end)

  it("lists its mobs and nodes, the ones worth most first", function()
    local page = tracker:zonePage("Westfall")
    assert.are.equal(KOBOLD, page.mobs[1].npcID)
    assert.are.equal(3, page.mobs[1].kills)
    assert.are.equal(BANDIT, page.mobs[2].npcID)
    assert.are.equal(1, page.mobs[2].kills)
    assert.are.equal(HERB, page.nodes[1].objectID)
    assert.are.equal(PEACEBLOOM, page.nodes[1].topLink)
  end)

  it("adds up its income by source", function()
    local page = tracker:zonePage("Westfall")
    assert.are.equal(2, page.withSources)
    assert.are.equal(2, #page.sources)
    local mobs, herbs = page.sources[1], page.sources[2]
    assert.are.equal("mobs", mobs.kind)
    assert.are.equal(40, mobs.value)
    assert.are.same({ { itemID = 2589, link = LINEN, quantity = 4, value = 40 } }, mobs.items)
    assert.are.equal("herbalism", herbs.kind)
    assert.are.equal(5 / 45, herbs.share)
  end)

  it("opens the zone that is unknown", function()
    local page = tracker:zonePage(nil)
    assert.is_nil(page.zone)
    assert.are.equal(1, page.figures.sessions)
    assert.is_table(page.today)
  end)

  it("keeps to one character and to a side of a patch marker", function()
    local alt = newTracker({ character = "Alt-Realm" })
    clock.set(20000)
    alt:start("Westfall")
    clock.set(20600)
    alt:stop()
    assert.are.equal(3, tracker:zonePage("Westfall").figures.sessions)
    assert.are.equal(2, tracker:zonePage("Westfall", "Farmer-Realm").figures.sessions)
    assert.are.equal(1, tracker:zonePage("Westfall", "Alt-Realm").figures.sessions)
    assert.are.equal(1, tracker:zonePage("Westfall", "Farmer-Realm", 5000).figures.sessions)
    assert.is_nil(tracker:zonePage("Westfall", "Farmer-Realm", 5001))
    assert.is_nil(tracker:zonePage("Tanaris"))
  end)

  it("counts a raid night as the zone's row does", function()
    farm("Westfall", 30000, 600, BANDIT, 1, 0, "raid")
    local page = tracker:zonePage("Westfall")
    assert.are.equal(3, page.figures.sessions)
    assert.are.equal(1, page.raidNights)
    assert.is_true(page.sessions[1].raidNight)
    assert.is_nil(page.sessions[2].raidNight)
  end)

  it("reads sessions stored before mobs and sources were kept", function()
    for _, stored in ipairs(savedState.history) do
      stored.mobs, stored.objects, stored.sources, stored.net, stored.netGph = nil, nil, nil, nil, nil
    end
    local page = tracker:zonePage("Westfall")
    assert.are.same({}, page.mobs)
    assert.are.same({}, page.nodes)
    assert.are.same({}, page.sources)
    assert.are.equal(0, page.withSources)
    assert.is_nil(page.figures.netGph)
  end)
end)
