-- Which session is which (StoredSession.id): sessions started or stopped the
-- same second are told apart, wherever one is named.

local outcomesSupport = require("spec.support.outcomes")
local salesSupport = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN, ALT = "Farmer-Realm", "Banker-Realm"
local START = 1000000
local SILK_ID = 4306
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")

local function loot(world, quantity)
  world.tracker:chatLine("loot", "You receive loot: " .. SILK .. (quantity and "x" .. quantity or ""))
end

local function vendored(world, units)
  world.outcomes:left({ kind = "vendored", character = MAIN, itemID = SILK_ID, units = units, copper = units * 10 })
end

-- One part of what became of each stopped session's loot, oldest first.
local function parts(world, part)
  local list = {}
  for _, stored in ipairs(world.ports.savedState.history) do
    local detail = world.tracker:sessionDetail(world.ns.StoredSession.key(stored))
    table.insert(list, outcomesSupport.figures(world, detail).parts[part])
  end
  return list
end

describe("a session's id", function()
  local world, tracker
  before_each(function()
    world = outcomesSupport.new()
    tracker = world.tracker
  end)

  local function idNow()
    return tracker:currentDetail().id
  end

  it("is its start time, kept as it is set aside, stopped and reloaded", function()
    tracker:start()
    assert.are.equal(START, idNow())
    tracker:aside()
    assert.are.equal(START, tracker:asideFigures().id)
    tracker:back()
    world.clock.set(START + 60)
    local stopped = tracker:stop()
    assert.are.equal(START, stopped.id)
    tracker = trackerSupport.newTracker({ savedState = world.ports.savedState, clock = world.clock })
    assert.are.equal(START, tracker:sessionDetail(stopped.key).id)
  end)

  it("is no other's, however the sessions of one second ended", function()
    local ids, keys = {}, {}
    local function note(session)
      assert.is_nil(ids[session.id])
      ids[session.id] = true
      assert.are.equal(START, session.startedAt)
    end
    tracker:start()
    note(tracker:currentDetail())
    tracker:aside()
    tracker:start()
    note(tracker:currentDetail())
    tracker:discard()
    for index = 1, 3 do
      tracker:start()
      loot(world)
      local stopped = tracker:stop()
      note(stopped)
      assert.is_nil(keys[stopped.key])
      keys[stopped.key] = true
      if index == 2 then
        assert(tracker:deleteSession(stopped.key))
      end
    end
  end)

  it("goes on from the last one when the clock was set back", function()
    tracker:start()
    tracker:stop()
    world.clock.set(START - 3600)
    tracker:start()
    assert.are.equal(START + 1, idNow())
    assert.are.equal(START - 3600, tracker:currentDetail().startedAt)
  end)

  it("is higher than those of sessions that a version without ids started", function()
    local saved = world.ports.savedState
    tracker:start()
    loot(world)
    tracker:stop()
    saved.history[1].id, saved.history[1].startedAt = nil, START + 5
    world.clock.set(START + 5)
    tracker:start()
    assert.are.equal(START + 6, idNow())
  end)

  it("counts each character's own sessions", function()
    tracker:start()
    tracker:playAs(ALT)
    tracker:start()
    assert.are.equal(START, idNow())
  end)

  it("names one session of two started and stopped the same second", function()
    tracker:start("Felwood")
    loot(world)
    tracker:stop()
    tracker:start("Tanaris")
    loot(world)
    tracker:stop()
    local rows = tracker:history()
    assert(tracker:setStoredNote(rows[2].key, "first"))
    assert.is_nil(tracker:sessionDetail(rows[1].key).note)
    assert(tracker:deleteSession(rows[2].key))
    assert.are.equal("Tanaris", tracker:history()[1].startZone)
  end)
end)

describe("what a session's loot became, for sessions started the same second", function()
  local world, tracker
  before_each(function()
    world = outcomesSupport.new()
    tracker = world.tracker
  end)

  it("is told apart after one was set aside and another stopped", function()
    tracker:start()
    loot(world)
    tracker:aside()
    tracker:start()
    loot(world)
    world.clock.set(START + 1)
    tracker:stop()
    vendored(world, 2)
    tracker:start()
    loot(world)
    tracker:stop()
    tracker:back()
    tracker:stop()
    assert.are.same({ 1, 0, 1 }, parts(world, "vendored"))
  end)

  it("ties postings to the session that looted them, the oldest first", function()
    for _ = 1, 2 do
      tracker:start()
      loot(world, 3)
      tracker:stop()
    end
    salesSupport.postNow(world.sales, salesSupport.post(MAIN, SILK_ID, "Silk Cloth", 4, 100))
    assert.are.same({ 3, 1 }, parts(world, "listed"))
  end)

  it("holds the newest one's units", function()
    for _ = 1, 2 do
      tracker:start()
      loot(world, 3)
      tracker:stop()
    end
    outcomesSupport.bags(world, MAIN, { [SILK_ID] = 4 })
    assert.are.same({ 1, 3 }, parts(world, "held"))
  end)

  it("isn't left to the next by a session that was discarded or deleted", function()
    tracker:start()
    loot(world, 2)
    vendored(world, 2)
    tracker:discard()
    tracker:start()
    loot(world, 2)
    vendored(world, 1)
    assert(tracker:deleteSession(tracker:stop().key))
    tracker:start()
    loot(world, 2)
    tracker:stop()
    assert.are.same({ 0 }, parts(world, "vendored"))
  end)
end)

describe("sessions stored before they had an id", function()
  it("keep their key, their postings and what became of their loot", function()
    local savedState = {
      currentSessions = {
        [MAIN] = { state = "paused", startedAt = START + 100, runStartedAt = START + 100, accumulatedSeconds = 5,
          rawGold = 0, items = { [SILK] = { quantity = 2, itemValue = 10, pricing = "vendor" } } },
      },
      history = {
        { character = MAIN, startedAt = START, stoppedAt = START + 50, activeTime = 50, rawGold = 0, total = 50,
          lootedItemValue = 50, gph = 3600, unreadableLines = 0,
          items = { [SILK] = { quantity = 5, itemValue = 10, pricing = "vendor" } } },
      },
      outcomes = { since = START - 10, archive = {}, records = {
        { kind = "vendored", character = MAIN, itemID = SILK_ID, units = 3, copper = 30, at = START + 60,
          shares = { { session = MAIN .. "|" .. START, units = 3 } } },
      } },
    }
    local world = outcomesSupport.new({ savedState = savedState, clock = trackerSupport.fakeClock(START + 200) })
    local tracker = world.tracker
    assert.are.equal(("%s|%d|%d"):format(MAIN, START, START + 50), tracker:history()[1].key)
    assert.are.same({ 3 }, parts(world, "vendored"))
    vendored(world, 4)
    assert.are.same({ 5 }, parts(world, "vendored"))
    assert.are.equal(START + 100, tracker:currentDetail().id)
    tracker:stop()
    assert.are.same({ 5, 2 }, parts(world, "vendored"))
    tracker:start()
    assert.are.equal(START + 200, tracker:currentDetail().id)
  end)
end)

-- A row that leads to a session names it by its id, wherever it is by then.
describe("a session named by a row", function()
  local world, tracker
  before_each(function()
    world = outcomesSupport.new()
    tracker = world.tracker
    tracker:start("Felwood")
    loot(world)
  end)

  it("is found where it is now, or not at all", function()
    local id = tracker:currentId()
    assert.are.same({ "current" }, { tracker:sessionPlace(id) })
    tracker:aside()
    tracker:start("Tanaris")
    assert.are.same({ "aside" }, { tracker:sessionPlace(id) })
    assert.are.same({ "current" }, { tracker:sessionPlace(tracker:currentId()) })
    tracker:back()
    local key = tracker:stop().key
    assert.are.same({ "stopped", key }, { tracker:sessionPlace(id) })
    tracker:deleteSession(key)
    assert.is_nil(tracker:sessionPlace(id))
  end)

  it("has its own id on an item's page and in a dungeon's runs, though two started the same second", function()
    tracker:placeSeen("none")
    tracker:placeSeen("party", 209, "Zul'Farrak", 1)
    tracker:placeSeen("none")
    tracker:aside()
    tracker:start("Tanaris")
    loot(world)
    tracker:placeSeen("party", 209, "Zul'Farrak", 1)
    local current, aside = tracker:currentId(), tracker:asideId()
    local byId = {}
    for _, row in ipairs(tracker:itemPage(SILK_ID, SILK, 10).sessions.rows) do
      byId[row.id] = row.aside and "aside" or "current"
    end
    assert.are.same({ [current] = "current", [aside] = "aside" }, byId)
    byId = {}
    for _, run in ipairs(tracker:dungeonDetail(tracker:dungeonStats()[1].key).runList) do
      byId[run.sessionId] = run.isAside and "aside" or "current"
    end
    assert.are.same({ [current] = "current", [aside] = "aside" }, byId)
    tracker:stop()
    assert.are.equal(current, tracker:itemPage(SILK_ID, SILK, 10).sessions.rows[2].id)
  end)
end)

-- 0.5.0 stores a session it stops without the id the session had.
describe("a session that a version without ids stopped", function()
  local savedState, world, tracker

  local function load(now)
    world = outcomesSupport.new({ savedState = savedState, clock = trackerSupport.fakeClock(now) })
    tracker = world.tracker
  end

  -- What 0.5.0 leaves of the current session of `character`.
  local function stopWithoutId(character, stoppedAt)
    local session = savedState.currentSessions[character]
    savedState.currentSessions[character] = nil
    table.insert(savedState.history, { character = character, startedAt = session.startedAt, stoppedAt = stoppedAt,
      activeTime = 60, rawGold = 0, total = 10, lootedItemValue = 10, gph = 600, unreadableLines = 0,
      items = { [SILK] = { quantity = 1, itemValue = 10, pricing = "vendor" } } })
  end

  before_each(function()
    savedState = {}
    load(START)
    tracker:start("Felwood")
    loot(world)
    tracker:aside()
    tracker:start("Tanaris")
    loot(world)
  end)

  it("gets its id back, so a sale is one session's", function()
    vendored(world, 1)
    stopWithoutId(MAIN, START + 60)
    load(START + 120)
    local detail = tracker:sessionDetail(tracker:history()[1].key)
    assert.are.equal(START + 1, detail.id)
    assert.are.equal(START, tracker:asideId())
    tracker:back()
    local farm = tracker:stop()
    assert.are.equal(START, farm.id)
    local function vendoredOf(session)
      return outcomesSupport.figures(world, session).parts.vendored
    end
    assert.are.equal(1, vendoredOf(detail) + vendoredOf(farm))
  end)

  it("gets it back though that version started another", function()
    stopWithoutId(MAIN, START + 60)
    savedState.currentSessions[MAIN] = { state = "paused", startedAt = START + 70, runStartedAt = START + 70,
      accumulatedSeconds = 5, rawGold = 0, items = {} }
    load(START + 120)
    assert.are.equal(START + 1, tracker:sessionDetail(tracker:history()[1].key).id)
    assert.are.equal(START + 70, tracker:currentId())
  end)

  it("gets it back for a character that isn't logged in", function()
    stopWithoutId(MAIN, START + 60)
    outcomesSupport.new({ savedState = savedState, clock = trackerSupport.fakeClock(START + 120), character = ALT })
    assert.are.equal(START + 1, savedState.history[1].id)
  end)

  it("leaves its id to no other when that version discarded it", function()
    savedState.currentSessions[MAIN] = nil
    load(START + 60)
    assert.is_nil(savedState.currentIds)
    tracker:start()
    assert.are.equal(START + 60, tracker:currentId())
  end)

  it("keeps nothing extra for a session named by its start", function()
    tracker:stop()
    tracker:back()
    assert.is_nil(savedState.currentIds)
  end)
end)

-- A question or a menu about a session, answered when another is current.
describe("what was asked about a session", function()
  local world, tracker, asked
  before_each(function()
    world = outcomesSupport.new()
    tracker = world.tracker
    tracker:start("Felwood")
    asked = tracker:currentId()
  end)

  -- Every way to act on the current session, by the id asked about.
  local ACTIONS = {
    { undone = "nothing was stopped", run = function(id) return tracker:stop(id) end },
    { undone = "nothing was discarded", run = function(id) return tracker:discard(id) end },
    { undone = "nothing was set aside", run = function(id) return tracker:aside(id) end },
    { undone = "nothing was marked", run = function(id) return tracker:markRaidNight(true, nil, id) end },
    { undone = "its runs are as they were", run = function(id) return tracker:joinRun(nil, 2, id) end },
    { undone = "its runs are as they were", run = function(id) return tracker:splitRun(nil, 2, id) end },
  }

  local function refuses(text)
    for _, action in ipairs(ACTIONS) do
      local currentId, asideId, stopped = tracker:currentId(), tracker:asideId(), #tracker:history()
      local ok, reason = action.run(asked)
      assert.is_nil(ok)
      assert.are.equal(text:format(action.undone), reason)
      assert.are.same({ currentId, asideId, stopped }, { tracker:currentId(), tracker:asideId(), #tracker:history() })
      local current = tracker:currentSession()
      assert.is_true(current == nil or current.kind == nil)
    end
  end

  it("is done to that session while it is current", function()
    assert.is_true((tracker:markRaidNight(true, nil, asked)))
    assert.is_true((tracker:aside(asked)))
    assert.is_true((tracker:back({ aside = asked })))
    assert.are.equal(asked, tracker:stop(asked).id)
    tracker:start()
    assert.is_true((tracker:discard(tracker:currentId())))
  end)

  it("isn't done to the one started after it was set aside", function()
    tracker:aside()
    refuses("Your Felwood session is set aside now, so %s. /kz back returns to it.")
    tracker:start("Tanaris")
    refuses("Your Felwood session is set aside now, so %s. /kz back returns to it.")
  end)

  it("isn't done to the one started after it stopped or was discarded", function()
    tracker:chatLine("coin", "You loot 1 Copper")
    tracker:stop()
    refuses("Your Felwood session has stopped and is in the history, so %s.")
    tracker:start("Tanaris")
    refuses("Your Felwood session has stopped and is in the history, so %s.")
    asked = tracker:currentId()
    tracker:discard()
    tracker:start("Winterspring")
    refuses("That session is gone, so %s.")
  end)

  it("goes back only between the two sessions named", function()
    tracker:aside()
    tracker:start("Tanaris")
    local both = { current = tracker:currentId(), aside = tracker:asideId() }
    tracker:stop()
    local function changed()
      local ok, reason = tracker:back(both)
      assert.is_nil(ok)
      assert.are.equal("Your sessions have changed since, so nothing was stopped.", reason)
    end
    changed()
    tracker:start("Winterspring")
    changed()
    both.current = tracker:currentId()
    assert.is_true((tracker:back(both)))
    changed()
    assert.are.equal(asked, tracker:currentId())
  end)
end)
