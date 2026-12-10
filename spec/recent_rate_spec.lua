local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local CLAM = support.itemLink(5523, "Small Barnacled Clam")

-- A tracker whose clock starts at 0, with Silk Cloth worth 1000 copper on
-- the AH and a Small Barnacled Clam worth 500, both items' info loaded
-- unless `options.unloaded` says otherwise. Returns it and its ports.
local function newTracker(options)
  options = options or {}
  local facts = {
    [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    [CLAM] = { itemID = 5523, quality = 1, soulbound = false, vendorValue = 5 },
  }
  if options.unloaded then
    facts[options.unloaded] = nil
  end
  return support.newTracker({
    clock = options.clock or support.fakeClock(0),
    itemFacts = support.fakeItemFacts(facts),
    priceSource = support.fakePriceSource({
      [SILK] = { copper = 1000, ageDays = 0 },
      [CLAM] = { copper = 500, ageDays = 0 },
    }),
    savedState = options.savedState,
  })
end

local function recentGph(tracker)
  return tracker:frameFigures().recentGph
end

-- The recent rate (#54): GPH over the last 10 minutes of active time.
describe("the recent rate", function()
  it("is 0 with no session and at the very start of one", function()
    local tracker = newTracker()
    assert.are.equal(0, recentGph(tracker))

    tracker:start()
    tracker:chatLine("coin", "You loot 1 Gold")

    assert.are.equal(0, recentGph(tracker))
  end)

  it("is the session's GPH while the session is shorter than the window", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("coin", "You loot 1 Gold")
    clock.set(30)
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    clock.set(120)

    local figures = tracker:frameFigures()

    -- 1 gold and two Silk Cloth in 2 minutes.
    assert.are.equal(12000 * 30, figures.recentGph)
    assert.are.equal(figures.gph, figures.recentGph)
  end)

  it("counts only the last 10 minutes of active time, and up to a minute more", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    clock.set(30)
    tracker:chatLine("coin", "You loot 10 Gold")
    clock.set(1250)
    tracker:chatLine("coin", "You loot 1 Gold")
    clock.set(1300)

    -- The window starts at the start of minute 11 (660 s), as 1300 - 600
    -- falls in it: the 10 gold looted at 30 s has left it.
    assert.are.equal(math.floor(10000 * 3600 / 640), recentGph(tracker))
  end)

  it("leaves a pause in the window out, and loot while paused", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    clock.set(30)
    tracker:chatLine("coin", "You loot 5 Gold")
    clock.set(300)
    tracker:pause()
    tracker:chatLine("coin", "You loot 50 Gold")
    clock.set(3000)
    tracker:resume()
    clock.set(3300)

    -- 600 s of active time, the 45 minutes paused left out: the 5 gold
    -- looted before the pause is still in the window.
    assert.are.equal(600, tracker:frameFigures().activeTime)
    assert.are.equal(50000 * 6, recentGph(tracker))
  end)

  it("stays as it was while paused", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("coin", "You loot 2 Gold")
    clock.set(240)
    tracker:pause()
    local atPause = recentGph(tracker)
    clock.set(5000)

    assert.are.equal(20000 * 15, atPause)
    assert.are.equal(atPause, recentGph(tracker))
  end)

  it("carries on across a resume, by active time", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    clock.set(100)
    tracker:chatLine("coin", "You loot 1 Gold")
    clock.set(400)
    tracker:pause()
    clock.set(2000)
    tracker:resume()
    -- Active time 700.
    clock.set(2300)
    tracker:chatLine("coin", "You loot 2 Gold")
    -- Active time 900: the window starts at 300 s of active time, so the
    -- gold looted at 100 s has left it and the gold looted after the
    -- resume is in it.
    clock.set(2500)

    assert.are.equal(900, tracker:frameFigures().activeTime)
    assert.are.equal(20000 * 6, recentGph(tracker))
  end)

  it("values a drop at its item value now, so an item whose info arrives late counts", function()
    local clock = support.fakeClock(0)
    local tracker, ports = newTracker({ clock = clock, unloaded = SILK })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x3")
    clock.set(60)
    assert.are.equal(0, recentGph(tracker))

    ports.itemFacts.load(SILK, { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 })
    tracker:refresh()

    assert.are.equal(3000 * 60, recentGph(tracker))
  end)

  it("leaves out an opened item, and counts what it held", function()
    local clock = support.fakeClock(0)
    local tracker = newTracker({ clock = clock })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM .. "x2")
    clock.set(30)
    tracker:lootWindowOpened(5523)
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:lootWindowClosed()
    clock.set(60)

    -- One clam (500) and the gold it held (10000) in a minute.
    assert.are.equal(10500 * 60, recentGph(tracker))
    assert.are.equal(tracker:frameFigures().gph, recentGph(tracker))
  end)

  it("survives a reload", function()
    local clock = support.fakeClock(0)
    local savedState = {}
    local tracker = newTracker({ clock = clock, savedState = savedState })
    tracker:start()
    clock.set(60)
    tracker:chatLine("coin", "You loot 3 Gold")
    clock.set(120)
    tracker:gameUnloading()

    clock.set(150)
    local reloaded = newTracker({ clock = clock, savedState = savedState })
    reloaded:gameLoaded("reload")
    clock.set(180)

    -- 150 s of active time: the 30 s in the loading screen don't count.
    assert.are.equal(150, reloaded:frameFigures().activeTime)
    assert.are.equal(30000 * 24, recentGph(reloaded))
  end)

  it("is not kept in the history at stop", function()
    local clock = support.fakeClock(0)
    local savedState = {}
    local tracker = newTracker({ clock = clock, savedState = savedState })
    tracker:start()
    tracker:chatLine("coin", "You loot 3 Gold")
    clock.set(60)
    local detail = tracker:stop()

    assert.is_nil(savedState.history[1].timeline)
    assert.is_nil(savedState.history[1].recentGph)
    assert.is_nil(detail.recentGph)
    assert.are.equal(0, recentGph(tracker))
  end)

  it("begins at the next load for a session from before it", function()
    local clock = support.fakeClock(5000)
    -- A paused session with 20 minutes of active time and no timeline.
    local savedState = {
      currentSessions = {
        ["Farmer-Realm"] = {
          state = "paused", startedAt = 0, runStartedAt = 3800, accumulatedSeconds = 1200,
          rawGold = 90000, unreadableLines = 0, items = {}, spending = {}, consumed = {},
        },
      },
    }
    local tracker = newTracker({ clock = clock, savedState = savedState })
    assert.are.equal(0, recentGph(tracker))

    tracker:gameLoaded("login")
    tracker:resume()
    clock.set(5100)
    tracker:chatLine("coin", "You loot 1 Gold")
    clock.set(5300)

    -- The window starts where the timeline began, at 1200 s of active
    -- time: the 9 gold from before isn't in it.
    assert.are.equal(1500, tracker:frameFigures().activeTime)
    assert.are.equal(10000 * 12, recentGph(tracker))
  end)

  it("begins at the active time a session from before it has after a reload", function()
    local clock = support.fakeClock(5000)
    -- A session running for an hour of active time, saved at 4990, with
    -- no timeline: 20 minutes before the run, 40 in it.
    local savedState = {
      currentSessions = {
        ["Farmer-Realm"] = {
          state = "running", startedAt = 0, runStartedAt = 2590, accumulatedSeconds = 1200,
          lastSavedAt = 4990, rawGold = 0, unreadableLines = 0, items = {}, spending = {}, consumed = {},
        },
      },
    }
    local tracker = newTracker({ clock = clock, savedState = savedState })

    tracker:gameLoaded("reload")
    clock.set(5060)
    tracker:chatLine("coin", "You loot 1 Gold")

    -- The timeline began at 3600 s of active time, so its window is the
    -- 60 s since the reload, not the 40 minutes before it.
    assert.are.equal(3600, savedState.currentSessions["Farmer-Realm"].timeline.since)
    assert.are.equal(3660, tracker:frameFigures().activeTime)
    assert.are.equal(10000 * 60, recentGph(tracker))
  end)
end)
