-- The farm list (Core/FarmList.lua): what the session kills and gathers beside
-- the history, for the frame's Live layout.

local support = require("spec.support.tracker")

local LINEN = support.itemLink(2589, "Linen Cloth")
local SILK = support.itemLink(4306, "Silk Cloth")
local ORE = support.itemLink(2770, "Copper Ore")
local BANDIT, KOBOLD, VEIN = 116, 6, 1731

local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

-- game.kill(npcID, times, link) kills and loots; game.mine(times) mines.
local function newGame()
  local game = { clock = support.fakeClock(0), spawn = 0, time = 0 }
  game.tracker = support.newTracker({
    clock = game.clock,
    itemFacts = support.fakeItemFacts({
      [LINEN] = vendorItem(2589, 10), [SILK] = vendorItem(4306, 40), [ORE] = vendorItem(2770, 50),
    }),
  })
  local function open(kind, id, how, link)
    game.spawn, game.time = game.spawn + 1, game.time + 20
    game.clock.set(game.time)
    local guid = ("%s-0-5250-0-1429-%d-%d"):format(kind, id, game.spawn)
    game.tracker:lootSources(how, link and { { guid = guid, link = link, quantity = 1 } }
      or { { guid = guid, coin = true, quantity = 1 } })
    if link then
      game.tracker:chatLine("loot", "You receive loot: " .. link)
    end
  end
  function game.kill(npcID, times, link)
    for _ = 1, times do
      open("Creature", npcID, nil, link)
    end
  end
  function game.mine(times)
    for _ = 1, times do
      open("GameObject", VEIN, "mining", ORE)
    end
  end
  return game
end

describe("the farm list", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:start("Westfall")
  end)

  it("is empty with no session, and with nothing killed", function()
    assert.are.same({}, newGame().tracker:farmList())
    assert.are.same({}, game.tracker:farmList())
  end)

  it("sets this session beside the history and itself", function()
    game.kill(BANDIT, 8, SILK)
    game.tracker:stop()
    game.time = game.time + 60
    game.clock.set(game.time)
    game.tracker:start("Westfall")
    game.kill(KOBOLD, 1, LINEN)
    game.kill(BANDIT, 4, LINEN)
    local rows = game.tracker:farmList()
    assert.are.equal(2, #rows)
    local bandit, kobold = rows[1], rows[2]
    assert.are.same({ "mob", BANDIT, 4, 10, 12, 30 },
      { bandit.kind, bandit.id, bandit.count, bandit.worth, bandit.allCount, bandit.allWorth })
    assert.are.same({ link = LINEN, quantity = 4, value = 40 }, bandit.best)
    assert.are.same({ KOBOLD, 1, 1 }, { kobold.id, kobold.count, kobold.allCount })
  end)

  it("agrees with the Mobs and Nodes sections, whatever stops, is set aside, re-priced or deleted", function()
    local function assertAgrees()
      local mobs, nodes = {}, {}
      for _, row in ipairs(game.tracker:mobStats()) do
        mobs[row.npcID] = { row.kills, row.valuePerKill }
      end
      for _, row in ipairs(game.tracker:nodeStats()) do
        nodes[row.objectID] = { row.opened, row.valuePerNode }
      end
      local rows = game.tracker:farmList()
      assert.is_true(#rows > 0)
      for _, row in ipairs(rows) do
        assert.are.same((row.kind == "mob" and mobs or nodes)[row.id], { row.allCount, row.allWorth })
      end
    end
    game.kill(BANDIT, 7, SILK)
    game.mine(3)
    game.tracker:stop()
    game.time = game.time + 60
    game.clock.set(game.time)
    game.tracker:start("Westfall")
    game.kill(BANDIT, 5, LINEN)
    game.kill(KOBOLD, 2)
    game.mine(1)
    assertAgrees()
    game.tracker:aside()
    game.tracker:start("Duskwood")
    game.kill(BANDIT, 3, LINEN)
    assertAgrees()
    game.tracker:back()
    assertAgrees()
    local key = game.tracker:history()[2].key
    game.tracker:setItemRule(4306, { kind = "fixed", copper = 9000 })
    assert.is_truthy(game.tracker:reprice(key))
    assertAgrees()
    game.tracker:deleteSession(key)
    assertAgrees()
    assert.are.equal(8, game.tracker:farmList()[1].allCount)
  end)

  it("ranks by worth those with 10 kills or more, equal ones alike", function()
    game.kill(1, 10, SILK)
    game.kill(2, 10, LINEN)
    game.kill(3, 11, LINEN)
    game.kill(4, 10)
    game.kill(5, 9, SILK)
    local places = {}
    for _, row in ipairs(game.tracker:farmList()) do
      places[row.id] = row.place or "none"
      assert.are.equal(4, row.ranked)
    end
    assert.are.same({ 1, 2, 2, 4, "none" }, places)
  end)

  it("lists nodes after mobs, ranked among nodes", function()
    game.kill(BANDIT, 1, LINEN)
    game.mine(12)
    local rows = game.tracker:farmList()
    assert.are.same({ "mob", "node" }, { rows[1].kind, rows[2].kind })
    local vein = rows[2]
    assert.are.same({ VEIN, ORE, 12, 50, 12, 50, 1, 1 }, { vein.id, vein.topLink, vein.count, vein.worth,
      vein.allCount, vein.allWorth, vein.place, vein.ranked })
  end)

  it("says which watched items wait on a mob, the first watched first", function()
    game.tracker:watch(SILK, nil, BANDIT)
    game.kill(BANDIT, 3, LINEN)
    game.clock.set(game.time + 5)
    game.tracker:watch(ORE, nil, BANDIT)
    game.kill(BANDIT, 2, LINEN)
    game.kill(KOBOLD, 1, LINEN)
    local rows = game.tracker:farmList()
    local waiting = {}
    for index, item in ipairs(rows[1].waiting) do
      waiting[index] = { item.link, item.kills }
    end
    assert.are.same({ { SILK, 5 }, { ORE, 2 } }, waiting)
    assert.are.same({}, rows[2].waiting)
  end)
end)
