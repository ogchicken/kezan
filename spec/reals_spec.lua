-- Reals in a session's value (#77; Core/Currency.lua): counted from the
-- character's quantity of currency 3469, valued at the player's crate
-- rate or a value the player fixed, and counted in the total.

local support = require("spec.support.tracker")

local REALS = 3469
local CRATE = 226405 -- a Damaged Undermine Supply Crate
local SILK = support.itemLink(4306, "Silk Cloth")
local BLADE = support.itemLink(2244, "Krol Blade", "ffa335ee")
local JUNKBOX = 16883

-- Currency port: quantity(currencyID) returns the character's Reals, nil
-- for any other currency; set(n) changes them, nil when the game can't
-- tell.
local function fakeCurrencies(reals)
  local port = {}
  function port.quantity(currencyID)
    if currencyID == REALS then
      return reals
    end
    return nil
  end
  function port.set(n)
    reals = n
  end
  return port
end

-- A tracker whose clock starts at 0, holding `reals` Reals, with Silk
-- Cloth at 1000 copper and the Krol Blade at 40 gold on the AH. Returns it
-- and its ports.
local function newTracker(reals, options)
  options = options or {}
  return support.newTracker({
    clock = support.fakeClock(0),
    currencies = options.noPort and nil or fakeCurrencies(reals),
    itemFacts = support.fakeItemFacts({
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
      [BLADE] = { itemID = 2244, quality = 4, soulbound = false, vendorValue = 30000 },
    }),
    priceSource = support.fakePriceSource({
      [SILK] = { copper = 1000, ageDays = 0 },
      [BLADE] = { copper = 400000, ageDays = 0 },
    }),
    savedState = options.savedState,
  })
end

-- Moves the clock and changes the Reals held, then reads them as a bag
-- update would.
local function readAt(tracker, ports, seconds, reals)
  ports.clock.set(seconds)
  ports.currencies.set(reals)
  tracker:readCurrencies()
end

describe("counting Reals", function()
  it("counts the rise from the quantity at start while the session runs", function()
    local tracker, ports = newTracker(10)
    tracker:start()
    readAt(tracker, ports, 60, 12)
    readAt(tracker, ports, 120, 13)

    local figures = tracker:frameFigures()
    assert.are.equal(3, figures.reals)
    assert.are.equal(3, figures.realsEarned)
  end)

  it("counts nothing before a session starts, or after it stops", function()
    local tracker, ports = newTracker(10)
    readAt(tracker, ports, 0, 14)
    tracker:start()
    readAt(tracker, ports, 60, 15)
    local stopped = tracker:stop()
    readAt(tracker, ports, 120, 20)

    assert.are.equal(1, stopped.reals)
    assert.is_nil(tracker:frameFigures().reals)
  end)

  it("ignores changes while paused, and reads a new baseline on resume", function()
    local tracker, ports = newTracker(10)
    tracker:start()
    readAt(tracker, ports, 60, 11)
    tracker:pause()
    readAt(tracker, ports, 120, 15)
    readAt(tracker, ports, 180, 4)
    tracker:resume()
    readAt(tracker, ports, 240, 6)

    local figures = tracker:frameFigures()
    assert.are.equal(3, figures.reals)
    assert.are.equal(3, figures.realsEarned)
  end)

  it("counts Reals gained since the last read when the session pauses", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    ports.clock.set(60)
    ports.currencies.set(7)
    tracker:pause()
    tracker:resume()
    local stopped = tracker:stop()

    assert.are.equal(7, stopped.reals)
  end)

  it("counts Reals gained since the last read when the game unloads", function()
    local savedState = {}
    local tracker, ports = newTracker(0, { savedState = savedState })
    tracker:start()
    ports.clock.set(60)
    ports.currencies.set(7)
    tracker:gameUnloading()

    local later, laterPorts = newTracker(7, { savedState = savedState })
    laterPorts.clock.set(70)
    later:gameLoaded("reload")
    local stopped = later:stop()

    assert.are.equal(7, stopped.reals)
  end)

  it("reads a new baseline after a login, once the player resumes", function()
    local savedState = {}
    local tracker, ports = newTracker(10, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 12)
    tracker:gameUnloading()

    local later, laterPorts = newTracker(30, { savedState = savedState })
    laterPorts.clock.set(500)
    later:gameLoaded("login")
    later:readCurrencies()
    later:resume()
    readAt(later, laterPorts, 600, 31)

    assert.are.equal(3, later:frameFigures().reals)
  end)

  it("counts a rise read as the game unloads, but no fall, which it may read wrongly", function()
    local savedState = {}
    local tracker, ports = newTracker(10, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 12)
    ports.currencies.set(0)
    tracker:gameUnloading()
    assert.are.equal(2, tracker:frameFigures().reals)

    local other, otherPorts = newTracker(10)
    other:start()
    readAt(other, otherPorts, 60, 12)
    otherPorts.currencies.set(15)
    other:gameUnloading()
    assert.are.equal(5, other:frameFigures().reals)
  end)

  it("goes on counting after a reload", function()
    local savedState = {}
    local tracker, ports = newTracker(10, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 12)
    tracker:gameUnloading()

    local later, laterPorts = newTracker(12, { savedState = savedState })
    laterPorts.clock.set(70)
    later:gameLoaded("reload")
    later:readCurrencies()
    readAt(later, laterPorts, 100, 13)

    assert.are.equal(3, later:frameFigures().reals)
  end)

  it("counts no read made before the game has loaded, when the client may not have its currencies yet", function()
    local savedState = {}
    local tracker, ports = newTracker(10, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 12)
    tracker:gameUnloading()

    -- The new load reads before the game has loaded, as when the frame
    -- shows at ADDON_LOADED, and the client says 0.
    local later, laterPorts = newTracker(0, { savedState = savedState })
    readAt(later, laterPorts, 65, 0)
    laterPorts.currencies.set(12)
    laterPorts.clock.set(70)
    later:gameLoaded("reload")
    later:readCurrencies()
    readAt(later, laterPorts, 100, 13)

    assert.are.equal(3, later:frameFigures().reals)
  end)

  it("counts a session paused at logout from its resume after the login", function()
    local savedState = {}
    local tracker, ports = newTracker(10, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 12)
    tracker:pause()
    tracker:gameUnloading()

    local later, laterPorts = newTracker(12, { savedState = savedState })
    laterPorts.clock.set(500)
    later:gameLoaded("login")
    later:resume()
    readAt(later, laterPorts, 600, 14)

    assert.are.equal(4, later:frameFigures().reals)
    assert.are.equal(60 + 100, later:currentDetail().activeTime)
  end)

  it("lowers net Reals by those spent, but not those earned", function()
    local tracker, ports = newTracker(10)
    tracker:start()
    readAt(tracker, ports, 60, 14)
    readAt(tracker, ports, 120, 9)

    local figures = tracker:frameFigures()
    assert.are.equal(-1, figures.reals)
    assert.are.equal(4, figures.realsEarned)
  end)

  it("skips a quantity the game can't tell, and keeps the last one read", function()
    local tracker, ports = newTracker(nil)
    tracker:start()
    readAt(tracker, ports, 60, 10)
    readAt(tracker, ports, 120, nil)
    readAt(tracker, ports, 180, 12)
    readAt(tracker, ports, 240, 12.5)

    assert.are.equal(2, tracker:frameFigures().reals)
  end)

  it("counts nothing with no currency port", function()
    local tracker = newTracker(10, { noPort = true })
    tracker:start()
    tracker:chatLine("coin", "You loot 1 Copper")
    tracker:readCurrencies()

    local stopped = tracker:stop()
    assert.is_nil(stopped.reals)
    assert.is_nil(tracker:sessionDetail(stopped.key).realsByBoss)
  end)

  it("gives per hour the Reals earned over active time", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    readAt(tracker, ports, 600, 4)
    readAt(tracker, ports, 1200, 0)
    ports.clock.set(1800)

    local figures = tracker:frameFigures()
    assert.are.equal(0, figures.reals)
    assert.are.equal(8, figures.realsPerHour)
  end)
end)

describe("Reals from a boss", function()
  it("are the boss's when they come within 120 seconds of its kill", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    ports.clock.set(100)
    tracker:encounterEnded(1094, "Edwin VanCleef", 1, 5, true)
    readAt(tracker, ports, 220, 1)
    ports.clock.set(400)
    tracker:encounterEnded(1091, "Mr. Smite", 1, 5, true)
    readAt(tracker, ports, 450, 2)
    ports.clock.set(500)
    tracker:encounterEnded(1094, "Edwin VanCleef", 1, 5, true)
    readAt(tracker, ports, 510, 4)

    assert.are.same({
      { name = "Edwin VanCleef", reals = 3 },
      { name = "Mr. Smite", reals = 1 },
    }, tracker:currentDetail().realsByBoss)
  end)

  it("are its own by its name where the game left its encounter ID out", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    ports.clock.set(100)
    tracker:encounterEnded(1094, "Edwin VanCleef", 1, 5, true)
    readAt(tracker, ports, 110, 1)
    ports.clock.set(300)
    tracker:encounterEnded(nil, "Edwin VanCleef", 1, 5, true)
    readAt(tracker, ports, 310, 3)

    assert.are.same({ { name = "Edwin VanCleef", reals = 3 } }, tracker:currentDetail().realsByBoss)
  end)

  it("are no boss's later than that, after a wipe, or with no encounter known", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    ports.clock.set(100)
    tracker:encounterEnded(1094, "Edwin VanCleef", 1, 5, true)
    readAt(tracker, ports, 221, 1)
    ports.clock.set(300)
    tracker:encounterEnded(1091, "Mr. Smite", 1, 5, false)
    readAt(tracker, ports, 310, 2)
    ports.clock.set(400)
    tracker:encounterEnded(nil, nil, nil, nil, true)
    readAt(tracker, ports, 410, 3)

    local detail = tracker:currentDetail()
    assert.are.equal(3, detail.reals)
    assert.are.same({}, detail.realsByBoss)
  end)

  it("counts a rise the kill brought before the encounter ended", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    ports.clock.set(100)
    ports.currencies.set(1)
    tracker:encounterEnded(1094, "Edwin VanCleef", 1, 5, true)

    assert.are.same({ { name = "Edwin VanCleef", reals = 1 } }, tracker:currentDetail().realsByBoss)
  end)

  it("keeps each boss's Reals in the history", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    ports.clock.set(100)
    tracker:encounterEnded(1094, "Edwin VanCleef", 1, 5, true)
    readAt(tracker, ports, 120, 1)
    local stopped = tracker:stop()

    assert.are.same({ { name = "Edwin VanCleef", reals = 1 } }, tracker:sessionDetail(stopped.key).realsByBoss)
  end)
end)

describe("a Real's value", function()
  it("is unknown until a crate is opened or a value is fixed: Reals are counted, worth 0", function()
    local tracker, ports = newTracker(0)
    tracker:start()
    tracker:chatLine("coin", "You loot 1 Gold")
    readAt(tracker, ports, 3600, 3)

    local value, how = tracker:realValue()
    assert.is_nil(value)
    assert.is_nil(how)
    local figures = tracker:frameFigures()
    assert.are.equal(3, figures.reals)
    assert.is_nil(figures.realValue)
    assert.are.equal(0, figures.realsValue)
    assert.are.equal(10000, figures.total)
    assert.are.equal("3 (value unknown) · 3 an hour", support.loadCore().Currency.text(figures, tostring))
  end)

  it("is what the player fixes, until the player goes back to the crate rate", function()
    local tracker = newTracker(0)
    assert.is_true(tracker:setRealPrice(12800))
    assert.are.same({ 12800, "fixed", 0 }, { tracker:realValue() })
    assert.is_true(tracker:setRealPrice(0))
    assert.are.same({ 0, "fixed", 0 }, { tracker:realValue() })

    tracker:setRealPrice(nil)
    assert.is_nil((tracker:realValue()))
  end)

  it("refuses a value that is not whole copper, 0 or more", function()
    local tracker = newTracker(0)
    tracker:setRealPrice(500)
    for _, wrong in ipairs({ -1, 1.5, "1g" }) do
      local ok, reason = tracker:setRealPrice(wrong)
      assert.is_nil(ok)
      assert.are.equal("A Real's value is a whole number of copper, 0 or more.", reason)
    end
    assert.are.equal(500, (tracker:realValue()))
  end)

  it("is the crate rate: what the crates opened in sessions gave, per Real they cost", function()
    local savedState = {}
    local tracker, ports = newTracker(20, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 15)
    tracker:lootWindowOpened(CRATE)
    tracker:chatLine("loot", "You receive loot: " .. BLADE)
    tracker:chatLine("coin", "You loot 50 Silver")
    -- A groupmate's coin, split: never in a crate.
    tracker:chatLine("coin", "Your share of the loot is 3 Silver.")
    tracker:lootWindowClosed()

    assert.are.same({ crates = 1, value = 405000 }, savedState.realRate)
    assert.are.same({ 81000, "crates", 1 }, { tracker:realValue() })

    readAt(tracker, ports, 120, 10)
    tracker:lootWindowOpened(CRATE)
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:lootWindowOpened(nil) -- a new window replaces the crate's

    assert.are.same({ crates = 2, value = 406000 }, savedState.realRate)
    assert.are.same({ 40600, "crates", 2 }, { tracker:realValue() })
  end)

  it("gives way to a value the player fixed, and comes back with /kz real auto", function()
    local tracker = newTracker(0, { savedState = { realRate = { crates = 2, value = 100000 } } })
    tracker:setRealPrice(7000)
    assert.are.same({ 7000, "fixed", 2 }, { tracker:realValue() })
    tracker:setRealPrice(nil)
    assert.are.same({ 10000, "crates", 2 }, { tracker:realValue() })
  end)

  it("is learned afresh after /kz real reset, a value the player fixed staying", function()
    local savedState = { realRate = { crates = 1, value = 9000000 } }
    local tracker, ports = newTracker(20, { savedState = savedState })
    tracker:start()
    readAt(tracker, ports, 60, 25)
    tracker:refresh()
    assert.are.equal(9000000, tracker:frameFigures().realsValue)

    assert.are.equal(1, tracker:resetCrateRate())
    assert.are.same({ nil, nil, 0 }, { tracker:realValue() })
    assert.are.equal(0, tracker:frameFigures().realsValue)
    assert.are.equal(0, tracker:resetCrateRate())

    tracker:setRealPrice(7000)
    tracker:resetCrateRate()
    assert.are.same({ 7000, "fixed", 0 }, { tracker:realValue() })
  end)

  it("learns nothing from a crate whose window gave nothing of value", function()
    local savedState = {}
    local tracker = newTracker(20, { savedState = savedState })
    tracker:start()
    tracker:lootWindowOpened(CRATE)
    tracker:lootWindowClosed()

    assert.is_nil(savedState.realRate)
  end)

  it("learns nothing from a crate opened with no session running", function()
    local savedState = {}
    local tracker = newTracker(20, { savedState = savedState })
    tracker:lootWindowOpened(CRATE)
    tracker:chatLine("loot", "You receive loot: " .. BLADE)
    tracker:lootWindowClosed()

    assert.is_nil(savedState.realRate)
  end)
end)

describe("a crate opened in a session", function()
  it("counts its contents when the session's Reals bought it, and its Reals leave the net", function()
    local tracker, ports = newTracker(0)
    tracker:setRealPrice(10000)
    tracker:start()
    readAt(tracker, ports, 60, 5)
    ports.currencies.set(0) -- bought, and opened before any bag update
    tracker:lootWindowOpened(CRATE)
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:lootWindowClosed()

    local figures = tracker:frameFigures()
    assert.are.equal(0, figures.reals)
    assert.are.equal(5, figures.realsEarned)
    assert.are.equal(0, figures.realsValue)
    assert.are.equal(1000, figures.lootedItemValue)
    assert.are.equal(1000, figures.total)
  end)

  it("counts its contents, less the Reals it cost, when older Reals bought it", function()
    local tracker, ports = newTracker(20)
    tracker:setRealPrice(10000)
    tracker:start()
    readAt(tracker, ports, 60, 15)
    tracker:lootWindowOpened(CRATE)
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:lootWindowClosed()

    tracker:refresh()
    local figures = tracker:frameFigures()
    assert.are.equal(-5, figures.reals)
    assert.are.equal(-50000, figures.realsValue)
    assert.are.equal(1000 - 50000, figures.total)
  end)

  it("counts none of its contents when it was bought before the session", function()
    local savedState = {}
    local tracker = newTracker(20, { savedState = savedState })
    tracker:start()
    tracker:lootWindowOpened(CRATE)
    tracker:chatLine("loot", "You receive loot: " .. BLADE)
    tracker:lootWindowClosed()

    assert.are.equal(0, tracker:frameFigures().total)
    -- Its window still teaches the crate rate.
    assert.are.same({ crates = 1, value = 400000 }, savedState.realRate)
  end)

  it("counts one crate's contents per crate the session's Reals paid for", function()
    local tracker, ports = newTracker(20)
    tracker:start()
    readAt(tracker, ports, 60, 15)
    for _ = 1, 2 do
      tracker:lootWindowOpened(CRATE)
      tracker:chatLine("loot", "You receive loot: " .. SILK)
      tracker:lootWindowClosed()
    end

    assert.are.equal(1000, tracker:frameFigures().lootedItemValue)
  end)

  it("leaves other opened items as they were", function()
    local tracker, ports = newTracker(20)
    tracker:start()
    readAt(tracker, ports, 60, 15)
    tracker:lootWindowOpened(JUNKBOX)
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:lootWindowClosed()

    assert.are.equal(0, tracker:frameFigures().lootedItemValue)
  end)
end)

describe("Reals in the session's figures", function()
  -- A session of one hour of active time: 1 gold looted, one Silk Cloth
  -- (1000 copper), a 500 copper repair and 3 Reals at 1 gold each.
  local function oneHour()
    local tracker, ports = newTracker(0)
    tracker:setRealPrice(10000)
    tracker:start()
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    tracker:spent("repair", 500)
    readAt(tracker, ports, 3600, 3)
    -- Figures are read after a refresh, as the frame reads them.
    tracker:refresh()
    return tracker, ports
  end

  it("count their value in the total, so in GPH, GPH w/o top drop and net GPH", function()
    local figures = oneHour():frameFigures()

    assert.are.equal(3, figures.reals)
    assert.are.equal(3, figures.realsPerHour)
    assert.are.equal(10000, figures.realValue)
    assert.are.equal(30000, figures.realsValue)
    assert.are.equal(10000 + 1000 + 30000, figures.total)
    assert.are.equal(41000, figures.gph)
    assert.are.equal(40000, figures.gphWithoutTop)
    assert.are.equal(40500, figures.net)
    assert.are.equal(40500, figures.netGph)
  end)

  it("count in the recent rate as they do in GPH, those spent taken off", function()
    local tracker, ports = newTracker(0, { savedState = { realPrice = 10000 } })
    tracker:start()
    readAt(tracker, ports, 300, 3)
    readAt(tracker, ports, 360, 2)
    tracker:refresh()
    assert.are.equal(200000, tracker:frameFigures().gph)
    assert.are.equal(200000, tracker:frameFigures().recentGph)

    ports.clock.set(3600)
    tracker:chatLine("coin", "You loot 1 Copper")
    assert.are.equal(20001, tracker:frameFigures().gph)
    assert.are.equal(6, tracker:frameFigures().recentGph)
  end)

  it("follow the value of a Real while the session runs", function()
    local tracker = oneHour()
    tracker:setRealPrice(20000)

    assert.are.equal(60000, tracker:frameFigures().realsValue)
    assert.are.equal(71000, tracker:frameFigures().total)
  end)

  it("are frozen at stop, and valued again when the session is re-priced", function()
    local tracker, ports = oneHour()
    local stopped = tracker:stop()
    tracker:setRealPrice(20000)

    local kept = tracker:sessionDetail(stopped.key)
    assert.are.equal(10000, kept.realValue)
    assert.are.equal(30000, kept.realsValue)
    assert.are.equal(41000, kept.total)
    assert.are.equal(3, kept.realsEarned)
    assert.are.equal(3, kept.realsPerHour)

    ports.clock.set(9000)
    local repriced = tracker:reprice(stopped.key)
    assert.are.equal(20000, repriced.realValue)
    assert.are.equal(60000, repriced.realsValue)
    assert.are.equal(71000, repriced.total)
    assert.are.equal(71000, repriced.gph)
    assert.are.equal(70000, repriced.gphWithoutTop)
    assert.are.equal(70500, repriced.net)
    assert.are.equal(70500, repriced.netGph)
    assert.are.equal(3, repriced.reals)
    assert.are.equal(71000, tracker:history()[1].total)
  end)

  it("keep their value from stop when a session is re-priced with no value of a Real", function()
    local tracker = oneHour()
    local stopped = tracker:stop()
    tracker:setRealPrice(nil)

    local repriced = tracker:reprice(stopped.key)
    assert.are.equal(10000, repriced.realValue)
    assert.are.equal(30000, repriced.realsValue)
    assert.are.equal(41000, repriced.total)
  end)

  it("go into the zones' total and GPH, and the farming rate", function()
    local tracker = oneHour()
    local stopped = tracker:stop()

    assert.are.equal(41000, tracker:zoneStats()[1].total)
    assert.are.equal(41000, tracker:zoneStats()[1].gph)
    assert.are.equal(40500, tracker:farmingRate("Farmer-Realm", stopped.stoppedAt))
  end)

  it("are none for a session without Reals, whose figures are as before", function()
    local tracker, ports = newTracker(7)
    tracker:setRealPrice(10000)
    tracker:start()
    tracker:chatLine("coin", "You loot 1 Gold")
    readAt(tracker, ports, 3600, 7)
    local stopped = tracker:stop()

    assert.are.equal(10000, stopped.total)
    assert.are.equal(10000, stopped.gph)
    for _, field in ipairs({ "reals", "realsEarned", "realsPerHour", "realsValue", "realValue", "realsByBoss" }) do
      assert.is_nil(stopped[field])
    end
  end)
end)

describe("Reals at today's prices", function()
  -- A session of one hour of active time, stopped: 1 gold looted, one
  -- Silk Cloth (1000 copper) and 3 Reals at 1 gold each, 41000 in all.
  local function stoppedHour()
    local tracker, ports = newTracker(0)
    tracker:setRealPrice(10000)
    tracker:start("Scholomance")
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:chatLine("loot", "You receive loot: " .. SILK)
    readAt(tracker, ports, 3600, 3)
    return tracker, ports, tracker:stop()
  end

  it("value them at stop then and at today's value of a Real now", function()
    local tracker, _, stopped = stoppedHour()
    tracker:setRealPrice(20000)

    local today = tracker:todayValues(stopped.key)

    assert.are.equal(41000, today.thenTotal)
    assert.are.equal(71000, today.nowTotal)
    assert.are.equal(71000, tracker:zoneTodayValues().Scholomance.nowTotal)
  end)

  it("keep their value at stop, then and now, while the value of a Real is unknown", function()
    local tracker, _, stopped = stoppedHour()
    tracker:setRealPrice(nil)

    local today = tracker:todayValues(stopped.key)

    assert.are.equal(41000, today.thenTotal)
    assert.are.equal(41000, today.nowTotal)
    assert.are.equal(41000, tracker:zoneTodayValues().Scholomance.nowTotal)
  end)

  it("keep their value at stop as then once the session is re-priced, however often", function()
    local tracker, ports, stopped = stoppedHour()
    tracker:setRealPrice(20000)
    ports.clock.set(9000)
    tracker:reprice(stopped.key)
    tracker:setRealPrice(25000)
    tracker:reprice(stopped.key)
    tracker:setRealPrice(30000)

    local today = tracker:todayValues(stopped.key)

    assert.are.equal(30000, tracker.saved.history[1].stopRealsValue)
    assert.are.equal(41000, today.thenTotal)
    assert.are.equal(10000 + 1000 + 90000, today.nowTotal)
    assert.are.equal(101000, tracker:zoneTodayValues().Scholomance.nowTotal)
  end)

  it("keep their re-priced value as then for a session re-priced before their value at stop was kept",
    function()
      local tracker, ports, stopped = stoppedHour()
      tracker:setRealPrice(20000)
      ports.clock.set(9000)
      tracker:reprice(stopped.key)
      tracker.saved.history[1].stopRealsValue = nil
      tracker:setRealPrice(30000)

      local today = tracker:todayValues(stopped.key)

      assert.are.equal(10000 + 1000 + 60000, today.thenTotal)
      assert.are.equal(101000, today.nowTotal)
    end)
end)

describe("a session stored before Reals were counted", function()
  local function oldHistory()
    return {
      schemaVersion = 1,
      currentSessions = {},
      history = {
        {
          character = "Farmer-Realm", startZone = "Elwynn Forest", startedAt = 1000, stoppedAt = 4600,
          activeTime = 3600, rawGold = 5000, lootedItemValue = 1000, total = 6000, gph = 6000,
          unreadableLines = 0, spent = 0, consumedValue = 0, net = 6000, netGph = 6000,
          items = { [SILK] = { quantity = 1, itemValue = 1000, pricing = "ah" } },
          consumed = {}, spending = {},
        },
      },
    }
  end

  it("opens with no Reals", function()
    local tracker = newTracker(0, { savedState = oldHistory() })
    local detail = tracker:sessionDetail(tracker:history()[1].key)

    assert.are.equal(6000, detail.total)
    assert.is_nil(detail.reals)
    assert.is_nil(detail.realsByBoss)
  end)

  it("keeps its total of raw gold and looted item value when re-priced", function()
    local tracker = newTracker(0, { savedState = oldHistory() })
    tracker:setRealPrice(10000)

    local repriced = tracker:reprice(tracker:history()[1].key)
    assert.are.equal(6000, repriced.total)
    assert.is_nil(repriced.realsValue)
    assert.is_nil(repriced.realValue)
  end)
end)

describe("the Reals line", function()
  local ns = support.loadCore()

  -- A session detail with 13 Reals worth 17g 53s 50c, earned at 9 an
  -- hour; `overrides` changes figures and `without` names those left out.
  local function detail(overrides, without)
    local shown = {
      key = "Farmer-Realm|100|3700", character = "Farmer-Realm", startZone = "Deadmines",
      startedAt = 100, stoppedAt = 3700, activeTime = 3600, rawGold = 0, lootedItemValue = 0,
      total = 175000, gph = 175000, unreadableLines = 0, spent = 0, consumedValue = 0,
      net = 175000, netGph = 175000, topDropValue = 0, gphWithoutTop = 175000, items = {}, consumed = {},
      spending = {}, purchases = {}, mobs = {}, objects = {},
      reals = 13, realsEarned = 13, realsPerHour = 9, realsValue = 175350, realValue = 13488,
    }
    for key, value in pairs(overrides or {}) do
      shown[key] = value
    end
    for _, key in ipairs(without or {}) do
      shown[key] = nil
    end
    return shown
  end

  local settings = {
    priceSource = "none", sourceLabel = tostring, ahCut = 0, stalePrices = "use",
    timestamp = function(seconds) return "at " .. seconds end,
  }

  local function lines(text)
    local list = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
      table.insert(list, line)
    end
    return list
  end

  it("reads the net Reals, their value and the Reals earned per hour", function()
    assert.are.equal("13 (about 17g) · 9 an hour", ns.Currency.text(detail(), function(copper)
      return ns.Money.text(copper - copper % 10000)
    end))
  end)

  it("is in the copied session before the total, its value in whole gold", function()
    local text = lines(ns.SessionText.of(detail(), settings))

    assert.are.equal("Looted item value: 0c", text[4])
    assert.are.equal("Reals: 13 (about 17g) · 9 an hour", text[5])
    assert.are.equal("Total: 17g 50s", text[6])
  end)

  it("says when a Real has no value", function()
    local text = ns.SessionText.of(detail({ realsValue = 0 }, { "realValue" }), settings)

    assert.truthy(text:find("Reals: 13 (value unknown) · 9 an hour", 1, true))
  end)

  it("is not in the copied session without Reals", function()
    local text = ns.SessionText.of(detail(nil, { "reals", "realsEarned", "realsPerHour", "realsValue", "realValue" }),
      settings)

    assert.is_nil(text:find("Reals", 1, true))
  end)
end)
