-- What Kezan checks of KezanDB before it reads anything (Core/SavedData.lua):
-- the save's version, and each record's shape.

local support = require("spec.support.tracker")
local salesSupport = require("spec.support.sales")

local SavedData = support.loadCore().SavedData

local MAIN = "Farmer-Realm"
local LINEN = support.itemLink(2589, "Linen Cloth")
local NOW = 5000000

-- A save with a stopped session, a current one and a posting, as this version
-- makes them.
local function played()
  local sales, tracker, ports = salesSupport.newSales({ itemFacts = support.fakeItemFacts({
    [LINEN] = { itemID = 2589, quality = 1, vendorValue = 13 },
  }) })
  for _ = 1, 3 do
    salesSupport.lootSession(tracker, ports.clock, ports.clock.now() + 1000, LINEN, 3)
  end
  salesSupport.postNow(sales, salesSupport.post(MAIN, 2589, "Linen Cloth", 3, 60))
  tracker:start("Westfall")
  tracker:chatLine("loot", "You receive loot: " .. LINEN)
  return ports.savedState, ports
end

-- Every record moved, by where it was.
local function moved(savedState)
  local from = {}
  for _, record in ipairs(savedState.unreadable or {}) do
    table.insert(from, record.from)
  end
  table.sort(from)
  return from
end

describe("a save's version", function()
  it("fits when it is this version's, an older one's or none", function()
    assert.is_true(SavedData.fits({ schemaVersion = 1 }, 1))
    assert.is_true(SavedData.fits({ schemaVersion = 1 }, 2))
    assert.is_true(SavedData.fits({}, 1))
    assert.is_true(SavedData.fits({ schemaVersion = "x" }, 1))
  end)

  it("doesn't fit when it is a newer one's", function()
    assert.is_false(SavedData.fits({ schemaVersion = 2 }, 1))
  end)
end)

describe("damaged records", function()
  it("are none in a save as this version makes it, which stays as it was", function()
    local savedState = played()
    local history, first = savedState.history, savedState.history[1]

    assert.are.equal(0, SavedData.setAside(savedState, NOW))

    assert.is_nil(savedState.unreadable)
    assert.are.equal(history, savedState.history)
    assert.are.equal(first, savedState.history[1])
    assert.are.equal(3, #savedState.history)
    assert.are.equal(0, SavedData.count(savedState))
  end)

  it("are none in a new save", function()
    local savedState = { schemaVersion = 1 }
    assert.are.equal(0, SavedData.setAside(savedState, NOW))
    assert.are.same({ schemaVersion = 1 }, savedState)
  end)

  it("go aside whole, the sessions around one closing up, and nothing is lost", function()
    local savedState, ports = played()
    local broken = savedState.history[2]
    broken.total = nil
    local others = { savedState.history[1], savedState.history[3] }

    assert.are.equal(1, SavedData.setAside(savedState, NOW))

    assert.are.same({ { at = NOW, from = "history.2", data = broken } }, savedState.unreadable)
    assert.are.equal(others[1], savedState.history[1])
    assert.are.equal(others[2], savedState.history[2])
    local tracker = support.newTracker({ savedState = savedState, clock = ports.clock })
    assert.are.equal(2, #tracker:history())
    -- The next login finds nothing more, and still counts it.
    assert.are.equal(0, SavedData.setAside(savedState, NOW + 1))
    assert.are.equal(1, SavedData.count(savedState))
  end)

  it("close a hole in a list", function()
    local savedState = played()
    savedState.history[1] = nil

    assert.are.equal(0, SavedData.setAside(savedState, NOW))

    assert.are.equal(2, #savedState.history)
    assert.is_not_nil(savedState.history[1])
  end)

  it("are found inside a session: an item without its value, a number that is none", function()
    for _, damage in ipairs({
      function(session) session.items[LINEN].itemValue = nil end,
      function(session) session.items[LINEN].quantity = "3" end,
      function(session) session.total = 0 / 0 end,
      function(session) session.activeTime = math.huge end,
      function(session) session.note = {} end,
      function(session) session.items[7] = session.items[LINEN] end,
      function(session) session.runs = { [2] = {} } end,
      function(session) session.mobs = { [1] = { items = 5 } } end,
    }) do
      local savedState = played()
      damage(savedState.history[1])
      assert.are.equal(1, SavedData.setAside(savedState, NOW))
      assert.are.same({ "history.1" }, moved(savedState))
    end
  end)

  it("are found in the mails of a posting", function()
    for value, count in pairs({ [true] = 0, yes = 1 }) do
      local savedState = played()
      savedState.sales.postings[1].mails = { { kind = "sold", units = 1, at = NOW, isPart = value } }
      assert.are.equal(count, SavedData.setAside(savedState, NOW))
    end
  end)

  it("leave what a later version keeps in a record alone", function()
    local savedState = played()
    savedState.history[1].weather = { "rain" }
    savedState.somethingNew = "x"
    assert.are.equal(0, SavedData.setAside(savedState, NOW))
  end)

  it("free the character whose current session can't be read to start another", function()
    for _, damage in ipairs({
      function(session) session.rawGold = nil end,
      function(session) session.state = "x" end,
      function(session) session.runStartedAt = nil end,
    }) do
      local savedState, ports = played()
      damage(savedState.currentSessions[MAIN])
      assert.are.equal(1, SavedData.setAside(savedState, NOW))
      local tracker = support.newTracker({ savedState = savedState, clock = ports.clock })
      assert.are.equal("none", tracker:frameFigures().state)
      assert.is_true(tracker:start("Westfall"))
    end
  end)

  it("go one by one from a table of them, and whole when the table is none", function()
    local savedState = played()
    savedState.sales.postings[1].quantity = "3"
    savedState.ledger = "x"
    savedState.netWorth = { [MAIN] = { ["2026-12-01"] = 5, ["2026-12-02"] = "x" }, ["Alt-Realm"] = 7 }
    savedState.inventory = { characters = { [MAIN] = { bags = { items = {} }, bank = 5 } } }
    savedState.itemRules = { [2589] = { kind = "vendor" }, [2590] = { kind = "odd" }, ["x"] = { kind = "vendor" } }
    savedState.frame = { point = "TOP", x = "left" }
    savedState.ahCut = "5"

    assert.are.equal(9, SavedData.setAside(savedState, NOW))

    assert.are.same({ "ahCut", "frame.x", "inventory.characters.Farmer-Realm.bank", "itemRules.2590", "itemRules.x",
      "ledger", "netWorth.Alt-Realm", "netWorth.Farmer-Realm.2026-12-02", "sales.postings.1" }, moved(savedState))
    assert.are.same({ [MAIN] = { ["2026-12-01"] = 5 } }, savedState.netWorth)
    assert.are.same({ point = "TOP" }, savedState.frame)
    assert.is_nil(savedState.ledger)
    assert.are.equal(0, #savedState.sales.postings)
  end)

  it("give a list's next number again, above every one in use", function()
    local savedState = played()
    savedState.sales.postings[1].id, savedState.sales.nextId = 41, {}
    savedState.goals = { list = { { id = 7, name = "Mount", target = 100 } } }

    SavedData.setAside(savedState, NOW)

    assert.are.equal(42, savedState.sales.nextId)
    assert.are.equal(8, savedState.goals.nextID)
  end)

  it("keep those set aside before, and a list of them that can't be read", function()
    local before = { at = 1, from = "history.9", data = {} }
    local savedState = { unreadable = { before }, history = "x" }
    assert.are.equal(1, SavedData.setAside(savedState, NOW))
    assert.are.same({ before, { at = NOW, from = "history", data = "x" } }, savedState.unreadable)

    savedState = { unreadable = "x" }
    assert.are.equal(1, SavedData.setAside(savedState, NOW))
    assert.are.same({ { at = NOW, from = "unreadable", data = "x" } }, savedState.unreadable)
  end)
end)
