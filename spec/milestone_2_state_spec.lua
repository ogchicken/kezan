local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local LINEN = support.itemLink(2589, "Linen Cloth")
local POTION = support.itemLink(929, "Healing Potion")

local CHARACTER = "Farmer-Realm"

-- A KezanDB as milestone 2 left it: a current session with none of
-- milestone 3's fields (no items yet, spending, consumables used or
-- purchases), and stopped sessions without spending, consumables used,
-- net figures, the top drop or price detail. `state` is the current
-- session's: "running" or "paused".
local function milestone2State(state)
  return {
    schemaVersion = 1,
    currentSessions = {
      [CHARACTER] = {
        state = state,
        startZone = "Tanaris",
        startedAt = 1000,
        runStartedAt = 1000,
        accumulatedSeconds = state == "paused" and 1800 or 0,
        rawGold = 500,
        unreadableLines = 0,
      },
    },
    history = {
      {
        character = CHARACTER,
        startZone = "Westfall",
        startedAt = 0,
        stoppedAt = 900,
        activeTime = 900,
        rawGold = 100,
        lootedItemValue = 400,
        total = 500,
        gph = 2000,
        unreadableLines = 0,
        items = { [LINEN] = { quantity = 40, itemValue = 10, pricing = "vendor" } },
      },
    },
  }
end

-- A tracker on that saved state at 1000 seconds, Silk Cloth at 1000
-- copper and a Healing Potion at 200 copper on the AH.
local function newTracker(state)
  local savedState = milestone2State(state)
  local clock = support.fakeClock(1000)
  local tracker = support.newTracker({
    clock = clock,
    savedState = savedState,
    character = CHARACTER,
    itemFacts = support.fakeItemFacts({
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 },
      [POTION] = { itemID = 929, quality = 1, soulbound = false, vendorValue = 30 },
    }),
    priceSource = support.fakePriceSource({
      [SILK] = { copper = 1000, ageDays = 0 },
      [POTION] = { copper = 200, ageDays = 0 },
    }),
  })
  if state == "paused" then
    tracker:resume()
  end
  return tracker, clock, savedState
end

-- Milestone 3 reads the saved state milestone 2 left without a migration:
-- every field it added is optional, so a current session or a stopped one
-- without them works as one that has none yet.
for _, state in ipairs({ "running", "paused" }) do
  describe("a milestone 2 saved state with a " .. state .. " session", function()
    it("gives the frame figures, with no spending or consumables used", function()
      local tracker, clock = newTracker(state)
      tracker:refresh()
      clock.set(1000 + 1800)

      local figures = tracker:frameFigures()

      assert.are.equal("running", figures.state)
      assert.are.equal(state == "paused" and 3600 or 1800, figures.activeTime)
      assert.are.equal(500, figures.total)
      assert.are.equal(0, figures.spent)
      assert.are.equal(0, figures.consumedValue)
      assert.are.equal(500, figures.net)
      assert.are.equal(0, figures.topDropValue)
    end)

    it("counts loot, spending, purchases and consumables used, and opened items", function()
      local tracker = newTracker(state)

      assert.are.equal(0, tracker:lootedQuantity(4306))
      -- A clam from before the session: the session holds none to take.
      tracker:lootWindowOpened(5523)
      tracker:lootWindowClosed()
      tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
      tracker:spent("repair", 300)
      tracker:bought(POTION, 1)
      tracker:consumed(POTION, 2)

      local figures = tracker:frameFigures()
      assert.are.equal(2, tracker:lootedQuantity(4306))
      assert.are.equal(2000, figures.lootedItemValue)
      assert.are.equal(300, figures.spent)
      assert.are.equal(200, figures.consumedValue)
      assert.are.equal(500 + 2000 - 300 - 200, figures.net)
    end)

    it("stops into the history, with a detail, beside the old sessions", function()
      local tracker, clock, savedState = newTracker(state)
      tracker:chatLine("loot", "You receive loot: " .. SILK)
      tracker:consumed(POTION, 1)
      clock.set(1000 + 1800)

      local detail = tracker:stop()

      assert.are.equal(1500, detail.total)
      assert.are.equal(1300, detail.net)
      assert.are.same({}, detail.spending)
      assert.are.equal(1, #detail.consumed)
      assert.is_nil(savedState.currentSessions[CHARACTER])
      assert.are.equal(2, #savedState.history)

      local rows = tracker:history()
      assert.are.equal("Tanaris", rows[1].startZone)
      assert.are.equal("Westfall", rows[2].startZone)
      assert.is_nil(rows[2].netGph)
    end)

    it("gives the old stopped session's detail and the zone stats", function()
      local tracker = newTracker(state)

      local old = tracker:sessionDetail(tracker:history()[1].key)
      assert.are.equal(500, old.total)
      assert.is_nil(old.net)
      assert.are.equal(400, old.topDropValue)
      assert.are.same({}, old.consumed)
      assert.are.same({
        link = LINEN, quantity = 40, itemValue = 10, value = 400, pricing = "vendor",
      }, old.items[1])

      local zones = tracker:zoneStats(CHARACTER)
      assert.are.equal(1, #zones)
      assert.are.equal("Westfall", zones[1].zone)
      assert.are.equal(2000, zones[1].gph)
    end)
  end)
end
