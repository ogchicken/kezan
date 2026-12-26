local support = require("spec.support.tracker")

local SCARAB = support.itemLink(20001, "Scarab")
local BLADE = support.itemLink(20002, "Sul'thraze")
local CLAM = support.itemLink(20003, "Clam")
local POTION = support.itemLink(20004, "Potion")

local FACTS = {
  [SCARAB] = { itemID = 20001, quality = 1, soulbound = false, vendorValue = 100 },
  [BLADE] = { itemID = 20002, quality = 3, soulbound = false, vendorValue = 5000 },
  [CLAM] = { itemID = 20003, quality = 1, soulbound = false, vendorValue = 30 },
  [POTION] = { itemID = 20004, quality = 1, soulbound = false, vendorValue = 200 },
}

-- Two dungeons as GetInstanceInfo gives them: instance ID, name and
-- difficulty ID.
local ZF = { 209, "Zul'Farrak", 1 }
local SM = { 189, "Scarlet Monastery", 1 }
local GAHZRILLA = 594
local ANTUSUL = 595

local MINUTE = 60
local HOUR = 3600
local START = 100000

-- A tracker outside any dungeon, and a table that moves its clock.
local function newTracker(options)
  options = options or {}
  local game = { at = options.at or START, reals = 0 }
  local clock = support.fakeClock(game.at)
  local prices = support.fakePriceSource({ [BLADE] = { copper = 90000, ageDays = 0 } })
  local tracker, ports = support.newTracker({
    clock = clock,
    itemFacts = options.itemFacts or support.fakeItemFacts(FACTS),
    priceSource = prices,
    currencies = { quantity = function() return game.reals end },
    savedState = options.savedState,
    character = options.character,
    dungeonStrings = options.dungeonStrings,
  })
  game.prices, game.saved = prices, ports.savedState
  function game.wait(seconds)
    game.at = game.at + seconds
    clock.set(game.at)
  end
  function game.enter(dungeon)
    tracker:placeSeen("party", dungeon[1], dungeon[2], dungeon[3])
  end
  function game.leave()
    tracker:placeSeen("none")
  end
  function game.reset(dungeon)
    return tracker:systemLine(dungeon[2] .. " has been reset.")
  end
  function game.loot(link, quantity)
    tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and "x" .. quantity or ""))
  end
  function game.coin(copper)
    tracker:chatLine("coin", ("You loot %d Copper"):format(copper))
  end
  function game.kill(encounterID, name)
    tracker:encounterEnded(encounterID, name, 1, 5, true)
  end
  -- With `loading`, a tracker as a load builds it, told no place yet.
  if not options.loading then
    game.leave()
  end
  return tracker, game
end

local function runs(tracker)
  local detail = tracker:currentDetail()
  return detail.runs and detail.runs.list or {}
end

-- One whole run of `dungeon`: ten minutes inside, `copper` of coin, then
-- out and reset.
local function fullRun(game, dungeon, copper, seconds)
  game.enter(dungeon)
  game.wait(seconds or 10 * MINUTE)
  game.coin(copper)
  game.leave()
  game.reset(dungeon)
  game.wait(2 * MINUTE)
end

describe("dungeon runs", function()
  local tracker, game
  before_each(function()
    tracker, game = newTracker()
    tracker:start("Tanaris")
  end)

  it("keeps what was counted inside, and leaves the rest between runs", function()
    game.coin(7)
    game.wait(5 * MINUTE)
    game.enter(ZF)
    game.wait(10 * MINUTE)
    game.coin(50)
    game.loot(SCARAB, 3)
    tracker:spent("repair", 40)
    tracker:consumed(POTION, 1)
    tracker:died()
    game.leave()
    game.wait(5 * MINUTE)
    game.loot(SCARAB)
    tracker:died()
    local detail = tracker:stop()
    local run = detail.runs.list[1]
    assert.equal(1, #detail.runs.list)
    assert.equal(209, run.instanceID)
    assert.equal("Zul'Farrak", run.name)
    assert.equal(10 * MINUTE, run.activeTime)
    assert.equal(350, run.loot)
    assert.equal(240, run.costs)
    assert.equal(110, run.net)
    assert.equal(1, run.deaths)
    assert.equal("left", run.ended)
    assert.is_nil(run.partial)
    assert.same({ activeTime = 10 * MINUTE, loot = 107, costs = 0, net = 107, repairsShared = 0, deaths = 1 },
      detail.runs.between)
  end)

  it("makes no run of a raid, a battleground or the open world", function()
    tracker:placeSeen("raid", 409, "Molten Core", 9)
    game.coin(50)
    tracker:placeSeen("pvp", 489, "Warsong Gulch", 1)
    game.leave()
    assert.is_nil(tracker:currentDetail().runs)
    assert.is_nil(tracker:stop().runs)
  end)

  it("tells two readings of one place as one entry", function()
    game.enter(ZF)
    game.wait(1)
    game.enter(ZF)
    assert.equal(1, #runs(tracker))
    assert.equal(1, #runs(tracker)[1].parts)
    assert.is_true(runs(tracker)[1].running)
  end)

  it("ignores a place that can't be read", function()
    game.enter(ZF)
    game.wait(60)
    tracker:placeSeen(nil)
    tracker:placeSeen("party", nil, "Zul'Farrak")
    game.coin(5)
    assert.equal(5, runs(tracker)[1].coin)
    assert.is_true(runs(tracker)[1].running)
  end)

  it("continues a run after a death run-back, with only the time inside", function()
    game.enter(ZF)
    game.wait(5 * MINUTE)
    game.leave()
    game.wait(3 * MINUTE)
    game.enter(ZF)
    game.wait(5 * MINUTE)
    game.leave()
    local list = runs(tracker)
    assert.equal(1, #list)
    assert.equal(2, #list[1].parts)
    assert.equal(10 * MINUTE, list[1].activeTime)
    assert.is_nil(list[1].partial)
  end)

  it("starts a new run after the reset line, and not after a failed reset", function()
    game.enter(ZF)
    game.leave()
    assert.is_nil(tracker:systemLine("Cannot reset Zul'Farrak.  There are players still inside the instance."))
    game.enter(ZF)
    assert.equal(1, #runs(tracker))
    game.leave()
    assert.equal("reset", (game.reset(ZF)))
    game.enter(ZF)
    assert.equal(2, #runs(tracker))
    assert.equal("reset", runs(tracker)[1].ended)
  end)

  it("reads the reset line from the client's own string, whatever its language", function()
    tracker, game = newTracker({ dungeonStrings = { reset = "%1$s (Instanz) wurde zurückgesetzt." } })
    tracker:start("Tanaris")
    game.enter(ZF)
    game.leave()
    local kind, name = tracker:systemLine("Zul'Farrak (Instanz) wurde zurückgesetzt.")
    assert.equal("reset", kind)
    assert.equal("Zul'Farrak", name)
    game.enter(ZF)
    assert.equal(2, #runs(tracker))
  end)

  it("reads no system line when the client has no such strings", function()
    tracker, game = newTracker({ dungeonStrings = {} })
    assert.is_nil(tracker:systemLine("Zul'Farrak has been reset."))
    assert.is_nil(tracker:systemLine("You have entered too many instances recently."))
  end)

  it("keeps a run through the reset line of another dungeon, or of the one the player is in", function()
    game.enter(ZF)
    game.leave()
    game.reset(SM)
    game.enter(ZF)
    game.reset(ZF)
    game.wait(11)
    game.leave()
    game.enter(ZF)
    assert.equal(1, #runs(tracker))
  end)

  it("ends a run whose reset line comes just before the player is seen outside", function()
    game.enter(ZF)
    game.reset(ZF)
    game.wait(1)
    game.leave()
    game.enter(ZF)
    assert.equal(2, #runs(tracker))
    assert.equal("reset", runs(tracker)[1].ended)
    assert.equal(2, tracker:dungeonHour().count)
  end)

  it("ends a run after an hour outside", function()
    game.enter(ZF)
    game.leave()
    game.wait(HOUR)
    game.enter(ZF)
    assert.equal(1, #runs(tracker))
    game.leave()
    game.wait(HOUR + 1)
    game.enter(ZF)
    assert.equal(2, #runs(tracker))
    assert.equal("left", runs(tracker)[1].ended)
  end)

  it("keeps two dungeons played in turn apart, each continued until it is reset", function()
    game.enter(ZF)
    game.coin(1)
    game.leave()
    game.enter(SM)
    game.coin(10)
    game.leave()
    game.enter(ZF)
    game.coin(100)
    game.leave()
    game.reset(SM)
    game.enter(SM)
    game.coin(1000)
    local list = runs(tracker)
    assert.equal(3, #list)
    assert.same({ 101, 10, 1000 }, { list[1].coin, list[2].coin, list[3].coin })
  end)

  it("counts the wings of one instance ID as one run until a reset", function()
    game.enter(SM)
    game.kill(445, "Houndmaster Loksey")
    game.leave()
    game.enter(SM)
    game.kill(450, "Scarlet Commander Mograine")
    local list = runs(tracker)
    assert.equal(1, #list)
    assert.equal(2, #list[1].bosses)
  end)

  it("goes straight from one dungeon into another", function()
    game.enter(ZF)
    game.wait(60)
    game.enter(SM)
    game.wait(30)
    local list = runs(tracker)
    assert.same({ 60, 30 }, { list[1].activeTime, list[2].activeTime })
    assert.is_nil(list[1].running)
  end)

  it("says whether the session was in a dungeon: still inside however long, else for an hour", function()
    local Runs = support.loadCore().Runs
    local function wasIn(dungeon)
      return Runs.wasIn(tracker:currentSession(), dungeon[1], game.at)
    end
    assert.is_false(wasIn(ZF))
    game.enter(ZF)
    game.wait(3 * HOUR)
    assert.is_true(wasIn(ZF))
    assert.is_false(wasIn(SM))
    game.leave()
    game.wait(HOUR)
    assert.is_true(wasIn(ZF))
    game.wait(1)
    assert.is_false(wasIn(ZF))
  end)

  it("starts a new run at another difficulty", function()
    game.enter(ZF)
    game.leave()
    game.enter({ 209, "Zul'Farrak", 2 })
    assert.equal(2, #runs(tracker))
  end)

  it("starts a new run at another difficulty than the run's, though its last entry didn't tell one", function()
    game.enter(ZF)
    game.leave()
    game.enter({ 209, "Zul'Farrak" })
    game.leave()
    game.enter({ 209, "Zul'Farrak", 2 })
    local list = runs(tracker)
    assert.same({ 2, 1, 2 }, { #list, list[1].difficultyID, list[2].difficultyID })
    assert.equal(2, tracker:dungeonHour().count)
  end)

  it("starts a new run once the difficulty is told and is another", function()
    game.enter(ZF)
    game.wait(MINUTE)
    game.leave()
    game.enter({ 209, "Zul'Farrak" })
    assert.equal(1, #runs(tracker))
    game.enter({ 209, "Zul'Farrak", 2 })
    local list = runs(tracker)
    assert.same({ 2, 1, 2, "left" }, { #list, list[1].difficultyID, list[2].difficultyID, list[1].ended })
    assert.equal(2, tracker:dungeonHour().count)
    -- The same one again changes nothing.
    game.wait(MINUTE)
    game.leave()
    game.enter({ 209, "Zul'Farrak" })
    game.enter({ 209, "Zul'Farrak", 2 })
    assert.equal(2, #runs(tracker))
    assert.equal(2, tracker:dungeonHour().count)
  end)

  describe("a boss that dies again", function()
    it("splits the run at the last entry: a reset was missed", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.kill(GAHZRILLA, "Gahz'rilla")
      game.leave()
      game.enter(ZF)
      game.coin(5)
      game.kill(ANTUSUL, "Antu'sul")
      local list = runs(tracker)
      assert.equal(2, #list)
      assert.equal("missed", list[1].ended)
      assert.equal(2, #list[1].bosses)
      assert.equal(5, list[2].coin)
      assert.is_nil(list[1].partial)
      assert.is_nil(list[2].partial)
    end)

    it("splits at the last entry when an earlier one of the run had it", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.leave()
      game.enter(ZF)
      game.leave()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      local list = runs(tracker)
      assert.same({ 2, 1 }, { #list[1].parts, #list[2].parts })
    end)

    it("makes the run partial with no entry since", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.kill(ANTUSUL, "Antu'sul")
      local list = runs(tracker)
      assert.equal(1, #list)
      assert.equal("boss", list[1].partial)
    end)

    it("leaves a run the player joined by hand joined", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.leave()
      game.reset(ZF)
      game.enter(ZF)
      assert.is_true(tracker:joinRun(nil, 2))
      game.kill(ANTUSUL, "Antu'sul")
      local list = runs(tracker)
      assert.equal(1, #list)
      assert.equal("boss", list[1].partial)
    end)

    it("does not split on a wipe or a boss the game did not name", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.leave()
      game.enter(ZF)
      tracker:encounterEnded(ANTUSUL, "Antu'sul", 1, 5, false)
      game.kill(nil, nil)
      assert.equal(1, #runs(tracker))
      assert.equal(1, #runs(tracker)[1].bosses)
    end)
  end)

  describe("loot", function()
    it("that comes within a minute of leaving is the run's, later it is not", function()
      game.enter(ZF)
      game.leave()
      game.wait(60)
      game.loot(SCARAB)
      game.coin(4)
      tracker:spent("repair", 9)
      game.wait(1)
      game.loot(SCARAB)
      local run = runs(tracker)[1]
      assert.equal(104, run.loot)
      assert.equal(0, run.spent)
      assert.equal(9, run.repairShare)
    end)

    it("that comes after going into another dungeon is that one's", function()
      game.enter(ZF)
      game.leave()
      game.enter(SM)
      game.loot(SCARAB)
      assert.same({ 0, 100 }, { runs(tracker)[1].loot, runs(tracker)[2].loot })
    end)

    it("opened later leaves the newest run that has it", function()
      game.enter(ZF)
      game.loot(CLAM, 2)
      game.leave()
      game.reset(ZF)
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.loot(CLAM)
      game.leave()
      game.wait(5 * MINUTE)
      tracker:lootWindowOpened(20003)
      game.loot(SCARAB)
      tracker:lootWindowClosed()
      local detail = tracker:stop()
      local list = detail.runs.list
      assert.same({ 60, 0 }, { list[1].loot, list[2].loot })
      assert.equal(0, list[2].bosses[1].value)
      assert.equal(100, detail.runs.between.loot)
    end)

    it("opened from units looted outside leaves the runs alone", function()
      game.loot(CLAM)
      game.enter(ZF)
      game.loot(CLAM)
      tracker:lootWindowOpened(20003)
      assert.equal(30, runs(tracker)[1].loot)
    end)

    it("in the two minutes after a boss dies is the boss's too", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.wait(120)
      game.loot(BLADE)
      game.coin(10)
      game.reals = 3
      tracker:readCurrencies()
      game.wait(1)
      game.coin(1000)
      local boss = runs(tracker)[1].bosses[1]
      assert.equal(90010, boss.value)
      assert.equal(3, boss.reals)
    end)

    it("is revalued with the session, now and when it is re-priced", function()
      game.enter(ZF)
      game.loot(BLADE)
      game.prices.set(BLADE, 50000, 0)
      tracker:refresh()
      assert.equal(50000, runs(tracker)[1].loot)
      local detail = tracker:stop()
      assert.equal(50000, detail.runs.list[1].loot)
      game.prices.set(BLADE, 20000, 0)
      assert.equal(50000, tracker:sessionDetail(detail.key).runs.list[1].loot)
      assert.equal(20000, tracker:reprice(detail.key).runs.list[1].loot)
    end)

    it("of an item the client has not loaded counts 0 until it has", function()
      local itemFacts = support.fakeItemFacts()
      tracker, game = newTracker({ itemFacts = itemFacts })
      tracker:start("Tanaris")
      game.enter(ZF)
      game.loot(SCARAB)
      assert.equal(0, runs(tracker)[1].loot)
      itemFacts.load(SCARAB, FACTS[SCARAB])
      tracker:refresh()
      assert.equal(100, runs(tracker)[1].loot)
    end)
  end)

  it("counts Reals gained inside, not those spent outside", function()
    tracker:setRealPrice(100)
    game.enter(ZF)
    game.reals = 6
    game.leave()
    game.reals = 1
    tracker:readCurrencies()
    local detail = tracker:stop()
    assert.equal(6, detail.runs.list[1].reals)
    assert.equal(600, detail.runs.list[1].loot)
    assert.equal(-500, detail.runs.between.loot)
  end)

  it("counts units bought during the session at 0, as the session does", function()
    game.enter(ZF)
    tracker:spent("merchant", 70)
    tracker:bought(POTION, 1)
    tracker:consumed(POTION, 2)
    assert.equal(270, runs(tracker)[1].costs)
  end)

  describe("partial runs", function()
    it("are those of a session started inside", function()
      tracker:discard()
      game.enter(ZF)
      tracker:start("Zul'Farrak")
      assert.equal("started", runs(tracker)[1].partial)
    end)

    it("are those in a copy entered before the session started", function()
      tracker:discard()
      game.enter(ZF)
      game.leave()
      tracker:start("Tanaris")
      game.enter(ZF)
      assert.equal("started", runs(tracker)[1].partial)
      game.leave()
      game.reset(ZF)
      game.enter(ZF)
      assert.is_nil(runs(tracker)[2].partial)
    end)

    it("are those paused inside", function()
      game.enter(ZF)
      game.wait(60)
      tracker:pause()
      game.wait(600)
      tracker:resume()
      game.wait(60)
      local list = runs(tracker)
      assert.equal(1, #list)
      assert.equal("paused", list[1].partial)
      assert.equal(120, list[1].activeTime)
    end)

    it("are those entered while paused", function()
      tracker:pause()
      game.enter(ZF)
      assert.is_nil(tracker:currentDetail().runs)
      tracker:resume()
      assert.equal("resumed", runs(tracker)[1].partial)
    end)

    it("are those gone back to while paused", function()
      game.enter(ZF)
      game.leave()
      tracker:pause()
      game.enter(ZF)
      game.leave()
      assert.equal("paused", runs(tracker)[1].partial)
    end)

    it("ends at the door when the player leaves while paused", function()
      game.enter(ZF)
      game.wait(60)
      tracker:pause()
      game.leave()
      tracker:resume()
      game.wait(500)
      game.coin(5)
      assert.equal(60, runs(tracker)[1].activeTime)
      assert.is_nil(runs(tracker)[1].running)
    end)

    it("are left out of the medians, and so is the run going on", function()
      fullRun(game, ZF, 100)
      fullRun(game, ZF, 300)
      fullRun(game, ZF, 200)
      game.enter(ZF)
      tracker:pause()
      tracker:resume()
      game.leave()
      game.reset(ZF)
      game.enter(ZF)
      local dungeon = tracker:currentDetail().runs.dungeons[1]
      assert.same({ 5, 3, 200 }, { dungeon.runs, dungeon.complete, dungeon.medianNet })
    end)
  end)

  it("keeps the run whole through a pause outside", function()
    game.enter(ZF)
    game.leave()
    tracker:pause()
    tracker:resume()
    game.enter(ZF)
    assert.equal(1, #runs(tracker))
    assert.is_nil(runs(tracker)[1].partial)
  end)

  it("closes its runs when the session is put aside, and starts a partial one when it is back", function()
    local Runs = support.loadCore().Runs
    game.enter(SM)
    game.leave()
    game.enter(ZF)
    game.wait(60)
    local session = tracker:currentSession()
    Runs.close(session, 60, game.at, "left")
    assert.is_nil(runs(tracker)[2].since)
    Runs.placeSeen(session, { instanceID = 209, name = "Zul'Farrak", difficultyID = 1 }, 60, game.at, true, "resumed")
    local list = runs(tracker)
    assert.equal(3, #list)
    assert.same({ "left", "left" }, { list[1].ended, list[2].ended })
    assert.same({ "paused", "resumed" }, { list[2].partial, list[3].partial })
  end)

  describe("a load inside", function()
    local function load(kind, seconds)
      tracker:gameUnloading()
      tracker, game = newTracker({ savedState = game.saved, at = game.at + seconds, loading = true })
      tracker:gameLoaded(kind)
    end

    it("goes on with the run after a reload, without the loading screen", function()
      game.enter(ZF)
      game.wait(100)
      game.coin(5)
      load("reload", 20)
      game.enter(ZF)
      game.wait(100)
      game.coin(5)
      local list = runs(tracker)
      assert.equal(1, #list)
      assert.equal(1, #list[1].parts)
      assert.equal(200, list[1].activeTime)
      assert.equal(10, list[1].coin)
      assert.is_nil(list[1].partial)
    end)

    it("makes a run partial that a session from before runs were kept finds the player in", function()
      game.saved.dungeonHour = nil
      load("reload", 20)
      game.enter(ZF)
      assert.equal("started", runs(tracker)[1].partial)
      game.leave()
      game.enter(SM)
      assert.is_nil(runs(tracker)[2].partial)
    end)

    it("makes the run partial after a logout, and goes on with it", function()
      game.enter(ZF)
      game.wait(100)
      load("login", 600)
      game.enter(ZF)
      tracker:resume()
      game.wait(50)
      local list = runs(tracker)
      assert.equal(1, #list)
      assert.equal("logout", list[1].partial)
      assert.equal(150, list[1].activeTime)
    end)

    it("splits at the login when a boss dies again: the copy was reset meanwhile", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      load("login", 600)
      game.enter(ZF)
      tracker:resume()
      game.kill(ANTUSUL, "Antu'sul")
      local list = runs(tracker)
      assert.equal(2, #list)
      assert.equal("missed", list[1].ended)
    end)

    it("starts a new run when the player comes back after more than an hour", function()
      game.enter(ZF)
      load("login", HOUR + 1)
      game.enter(ZF)
      tracker:resume()
      assert.equal(2, #runs(tracker))
    end)

    it("leaves the run at the logout when the player comes back outside", function()
      game.enter(ZF)
      game.wait(100)
      load("login", 600)
      game.leave()
      tracker:resume()
      game.wait(500)
      local list = runs(tracker)
      assert.equal(100, list[1].activeTime)
      assert.equal(START + 100, list[1].endedAt)
    end)
  end)

  describe("figures", function()
    it("give medians from 3 complete runs, and the full cycle from one entry to the next", function()
      fullRun(game, ZF, 100, 600)
      fullRun(game, ZF, 500, 720)
      local dungeon = tracker:currentDetail().runs.dungeons[1]
      assert.same({ 2, 2 }, { dungeon.runs, dungeon.complete })
      assert.is_nil(dungeon.medianNet)
      fullRun(game, ZF, 200, 630)
      dungeon = tracker:currentDetail().runs.dungeons[1]
      assert.equal(200, dungeon.medianNet)
      assert.equal(630, dungeon.medianTime)
      assert.equal(2, dungeon.cycles)
      -- 600 and 720 seconds inside, each with 2 minutes before the next.
      assert.equal(780, dungeon.medianCycle)
      assert.equal(math.floor(200 * 3600 / 780), dungeon.netGph)
      assert.equal(500, dungeon.best.net)
    end)

    it("take the last 10 complete runs", function()
      for _ = 1, 10 do
        fullRun(game, ZF, 10, 60)
      end
      for _ = 1, 10 do
        fullRun(game, ZF, 90, 60)
      end
      local dungeon = tracker:currentDetail().runs.dungeons[1]
      assert.same({ 20, 10, 90 }, { dungeon.complete, dungeon.sample, dungeon.medianNet })
    end)

    it("keep dungeons apart", function()
      for _ = 1, 3 do
        fullRun(game, ZF, 100)
        fullRun(game, SM, 900)
      end
      local dungeons = tracker:currentDetail().runs.dungeons
      assert.same({ "Zul'Farrak", 100 }, { dungeons[1].name, dungeons[1].medianNet })
      assert.same({ "Scarlet Monastery", 900 }, { dungeons[2].name, dungeons[2].medianNet })
    end)

    it("know no cycle across a break of more than an hour, or for a run gone back to", function()
      fullRun(game, ZF, 1)
      game.wait(HOUR)
      game.enter(ZF)
      game.leave()
      game.enter(SM)
      game.leave()
      game.enter(ZF)
      game.leave()
      local list = runs(tracker)
      assert.is_nil(list[1].cycle)
      assert.is_nil(list[2].cycle)
      assert.is_nil(list[3].cycle)
    end)

    it("share the repairs paid between runs out over the runs", function()
      fullRun(game, ZF, 100)
      fullRun(game, ZF, 100)
      fullRun(game, ZF, 100)
      tracker:spent("repair", 20)
      tracker:spent("flight", 5)
      local detail = tracker:currentDetail()
      local list = detail.runs.list
      assert.same({ 93, 93, 94 }, { list[1].net, list[2].net, list[3].net })
      assert.equal(20, detail.runs.between.repairsShared)
      assert.equal(-5, detail.runs.between.net)
    end)
  end)

  describe("join and split", function()
    it("join a run to the one before, and split it off again, in a stopped session", function()
      fullRun(game, ZF, 100)
      game.enter(SM)
      game.leave()
      fullRun(game, ZF, 300)
      local key = tracker:stop().key
      local before = tracker:sessionDetail(key)
      assert.is_true(tracker:joinRun(key, 3))
      local joined = tracker:sessionDetail(key)
      assert.equal(2, #joined.runs.list)
      assert.equal(400, joined.runs.list[1].net)
      assert.same({ before.total, before.net, before.gph }, { joined.total, joined.net, joined.gph })
      assert.is_true(tracker:splitRun(key, 3))
      assert.same(before.runs.list, tracker:sessionDetail(key).runs.list)
    end)

    it("say why not", function()
      game.enter(ZF)
      assert.is_nil((tracker:joinRun(nil, 1)))
      assert.is_nil((tracker:joinRun(nil, 9)))
      assert.is_nil((tracker:splitRun(nil, 1)))
      assert.is_nil((tracker:splitRun("no such session", 1)))
      tracker:discard()
      assert.is_nil((tracker:joinRun(nil, 1)))
    end)

    it("join no runs of two difficulties, at any of their entries", function()
      local unknown, heroic = { 209, "Zul'Farrak" }, { 209, "Zul'Farrak", 2 }
      fullRun(game, ZF, 100)
      fullRun(game, unknown, 200)
      fullRun(game, heroic, 300)
      fullRun(game, heroic, 400)
      local function canJoin()
        local can = {}
        for number, run in ipairs(runs(tracker)) do
          can[number] = run.canJoin or false
        end
        return can
      end
      assert.same({ false, true, true, true }, canJoin())
      assert.is_true(tracker:joinRun(nil, 3))
      assert.same({ false, false, true }, canJoin())
      local ok, reason = tracker:joinRun(nil, 2)
      assert.is_nil(ok)
      assert.equal("The run before it was at another difficulty, so it can't be the same run.", reason)
      assert.is_true(tracker:joinRun(nil, 4))
      assert.is_true(tracker:splitRun(nil, 3))
      assert.is_true(tracker:joinRun(nil, 2))
      assert.is_nil((tracker:joinRun(nil, 3)))
      assert.same({ false, false }, canJoin())
      assert.equal(2, #tracker:dungeonStats())
    end)

    it("by /kz run new inside, splits at the last entry", function()
      game.enter(ZF)
      game.coin(1)
      assert.is_nil((tracker:startNewRun()))
      game.leave()
      game.wait(30)
      game.enter(ZF)
      game.coin(2)
      assert.equal("split", tracker:startNewRun())
      local list = runs(tracker)
      assert.same({ 1, 2 }, { list[1].coin, list[2].coin })
      assert.equal("split", list[1].ended)
      assert.equal(2, tracker:dungeonHour().count)
    end)

    it("by /kz run new outside, starts a new run at the next entry", function()
      assert.is_nil((tracker:startNewRun()))
      game.enter(ZF)
      game.leave()
      assert.equal("ended", tracker:startNewRun())
      game.enter(ZF)
      assert.equal(2, #runs(tracker))
      assert.is_nil(runs(tracker)[2].partial)
      tracker:discard()
      assert.is_nil((tracker:startNewRun()))
    end)
  end)

  it("are in the copied text, a line per dungeon", function()
    for _ = 1, 3 do
      fullRun(game, ZF, 20000, 700)
    end
    fullRun(game, SM, 5)
    local text = support.loadCore().SessionText.of(tracker:stop(), {
      priceSource = "none", ahCut = 0, stalePrices = "use", timestamp = tostring,
    })
    assert.is_truthy(text:find("\nZul'Farrak: 3 runs, 3 complete · median 2g net in 11m 40s\n", 1, true))
    assert.is_truthy(text:find("\nScarlet Monastery: 1 run, 1 complete\n", 1, true))
  end)

  it("keeps the first 100 entries of a session, and counts the rest between runs", function()
    for _ = 1, 100 do
      fullRun(game, ZF, 1, 60)
    end
    game.enter(ZF)
    game.coin(1000)
    game.leave()
    game.coin(1000)
    local detail = tracker:stop()
    assert.equal(100, #detail.runs.list)
    assert.is_true(detail.runs.full)
    assert.equal(2000, detail.runs.between.loot)
  end)

  it("ends every open run at stop, and frees the stored session from later ones", function()
    game.enter(ZF)
    game.coin(5)
    game.leave()
    game.enter(SM)
    local key = tracker:stop().key
    local list = tracker:sessionDetail(key).runs.list
    assert.same({ "left", "stopped" }, { list[1].ended, list[2].ended })
    assert.is_nil(list[2].running)
    game.coin(5)
    game.leave()
    assert.same(list, tracker:sessionDetail(key).runs.list)
  end)

  describe("over the history", function()
    it("gives one row per dungeon, with the current session's runs", function()
      fullRun(game, ZF, 100)
      fullRun(game, ZF, 300)
      tracker:stop()
      tracker:start("Tanaris")
      fullRun(game, ZF, 200)
      fullRun(game, SM, 5)
      local rows = tracker:dungeonStats("Farmer-Realm")
      assert.equal(2, #rows)
      assert.same({ "Zul'Farrak", 3, 200, 300 }, { rows[1].name, rows[1].runs, rows[1].medianNet, rows[1].best.net })
      assert.is_nil(rows[2].medianNet)
      assert.same({}, tracker:dungeonStats("Other-Realm"))
      assert.equal(2, #tracker:dungeonStats())
    end)

    it("tells bosses the game gave no encounter ID apart by their names", function()
      for _, name in ipairs({ "Gahz'rilla", "Antu'sul", "Gahz'rilla" }) do
        game.enter(ZF)
        game.kill(nil, name)
        game.coin(name == "Antu'sul" and 10 or 50)
        game.wait(5 * MINUTE)
        game.leave()
        game.reset(ZF)
      end
      local entry = tracker:dungeonDetail("209:1")
      assert.equal(2, #entry.bosses)
      assert.same({ "Gahz'rilla", 2 }, { entry.bosses[1].name, entry.bosses[1].kills })
      assert.same({ "Antu'sul", 1 }, { entry.bosses[2].name, entry.bosses[2].kills })
    end)

    it("knows a boss by its name where the game left its encounter ID out, in any run", function()
      for missing = 1, 3 do
        tracker, game = newTracker()
        tracker:start("Tanaris")
        for run = 1, 3 do
          game.enter(ZF)
          game.kill(run ~= missing and GAHZRILLA or nil, "Gahz'rilla")
          -- Another boss of that name has an ID of its own.
          game.kill(ANTUSUL, "Gahz'rilla")
          game.leave()
          game.reset(ZF)
        end
        local bosses = tracker:dungeonDetail("209:1").bosses
        assert.equal(2, #bosses)
        local kills = {}
        for _, boss in ipairs(bosses) do
          kills[boss.encounterID] = boss.kills
        end
        -- In the first run the kill can be of either.
        assert.equal(6, kills[GAHZRILLA] + kills[ANTUSUL])
        if missing > 1 then
          assert.same({ [GAHZRILLA] = 3, [ANTUSUL] = 3 }, kills)
        end
      end
    end)

    it("gives a dungeon's runs newest first, and its bosses by what they gave", function()
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.coin(10)
      game.wait(200)
      game.kill(GAHZRILLA, "Gahz'rilla")
      game.coin(500)
      game.leave()
      game.reset(ZF)
      game.wait(60)
      local key = tracker:stop().key
      tracker:start("Tanaris")
      game.enter(ZF)
      game.kill(ANTUSUL, "Antu'sul")
      game.coin(30)
      local entry = tracker:dungeonDetail(tracker:dungeonStats()[1].key)
      assert.equal(2, #entry.runList)
      assert.is_nil(entry.runList[1].sessionKey)
      assert.equal(key, entry.runList[2].sessionKey)
      assert.same({ "Gahz'rilla", 1, 500 },
        { entry.bosses[1].name, entry.bosses[1].kills, entry.bosses[1].valuePerKill })
      assert.same({ "Antu'sul", 2, 20 },
        { entry.bosses[2].name, entry.bosses[2].kills, entry.bosses[2].valuePerKill })
      assert.is_nil(tracker:dungeonDetail("1:1"))
    end)

    it("forgets a deleted session's runs, and reads sessions from before runs were kept", function()
      fullRun(game, ZF, 100)
      local key = tracker:stop().key
      assert.equal(1, #tracker:dungeonStats())
      tracker:deleteSession(key)
      assert.same({}, tracker:dungeonStats())
      tracker:start("Tanaris")
      game.coin(5)
      key = tracker:stop().key
      assert.is_nil(game.saved.history[1].runs)
      assert.is_nil(tracker:sessionDetail(key).runs)
      assert.same({}, tracker:dungeonStats())
      assert.is_nil((tracker:joinRun(key, 1)))
    end)

    it("shows another character's run only to that character", function()
      fullRun(game, ZF, 100)
      tracker:stop()
      local other, otherGame = newTracker({ savedState = game.saved, at = game.at, character = "Alt-Realm" })
      other:start("Tanaris")
      otherGame.enter(ZF)
      assert.is_nil(runs(other)[1].partial)
      assert.equal(1, other:dungeonStats("Alt-Realm")[1].runs)
      assert.equal(2, other:dungeonStats()[1].runs)
    end)
  end)
end)

describe("dungeons this hour", function()
  local tracker, game
  before_each(function()
    tracker, game = newTracker()
  end)

  it("counts the copies entered in the last 60 minutes, with no session", function()
    assert.is_nil(tracker:dungeonHour())
    for _ = 1, 3 do
      fullRun(game, ZF, 0)
    end
    fullRun(game, SM, 0)
    game.enter(ZF)
    game.leave()
    game.enter(ZF)
    local status = tracker:dungeonHour()
    assert.same({ 209, "Zul'Farrak", 4, START }, { status.instanceID, status.name, status.count, status.oldestAt })
    game.wait(13 * MINUTE)
    assert.equal(3, tracker:dungeonHour().count)
  end)

  it("shows the dungeon left last for an hour, then nothing", function()
    game.enter(ZF)
    game.leave()
    game.wait(HOUR - 1)
    assert.equal(1, tracker:dungeonHour().count)
    game.wait(1)
    assert.is_nil(tracker:dungeonHour())
  end)

  it("says when the game refused an entry, until a new copy is entered or an hour goes by", function()
    fullRun(game, ZF, 0)
    assert.equal("refused", tracker:systemLine("You have entered too many instances recently."))
    assert.equal(game.at, tracker:dungeonHour().refusedAt)
    game.enter(ZF)
    assert.is_nil(tracker:dungeonHour().refusedAt)
    game.leave()
    tracker:systemLine("You have entered too many instances recently.")
    game.enter(ZF)
    assert.is_number(tracker:dungeonHour().refusedAt)
    game.wait(HOUR)
    assert.is_nil(tracker:dungeonHour().refusedAt)
  end)

  it("says so with no dungeon seen", function()
    tracker:systemLine("You have entered too many instances recently.")
    assert.same({ count = 0, refusedAt = START }, tracker:dungeonHour())
  end)

  it("counts another difficulty as another copy", function()
    game.enter(ZF)
    game.leave()
    game.enter({ 209, "Zul'Farrak", 2 })
    assert.equal(2, tracker:dungeonHour().count)
  end)

  it("counts per character, and drops what is two hours old", function()
    fullRun(game, ZF, 0)
    local other, otherGame = newTracker({ savedState = game.saved, at = game.at, character = "Alt-Realm" })
    assert.is_nil(other:dungeonHour())
    otherGame.wait(3 * HOUR)
    otherGame.enter(SM)
    assert.is_nil(game.saved.dungeonHour["Farmer-Realm"])
    assert.equal(1, other:dungeonHour().count)
  end)

  it("counts a missed reset once a boss dies again", function()
    game.enter(ZF)
    game.kill(ANTUSUL, "Antu'sul")
    game.leave()
    game.wait(30)
    game.enter(ZF)
    assert.equal(1, tracker:dungeonHour().count)
    game.kill(ANTUSUL, "Antu'sul")
    assert.equal(2, tracker:dungeonHour().count)
    game.kill(GAHZRILLA, "Gahz'rilla")
    assert.equal(2, tracker:dungeonHour().count)
  end)

  it("knows after a missed reset which bosses the last entry killed", function()
    game.enter(ZF)
    game.kill(ANTUSUL, "Antu'sul")
    for _, bosses in ipairs({ { GAHZRILLA, ANTUSUL }, { GAHZRILLA } }) do
      game.leave()
      game.wait(30)
      game.enter(ZF)
      for _, boss in ipairs(bosses) do
        game.kill(boss, "Boss " .. boss)
      end
    end
    assert.equal(3, tracker:dungeonHour().count)
  end)

  it("knows a boss killed again by its name where its encounter ID was left out once, as a run does", function()
    for _, kills in ipairs({
      { { GAHZRILLA, "Gahz'rilla" }, { nil, "Gahz'rilla" } }, { { nil, "Gahz'rilla" }, { GAHZRILLA, "Gahz'rilla" } },
      { { nil, "Gahz'rilla" }, { nil, "Gahz'rilla" } }, { { GAHZRILLA, "Gahz'rilla" }, { GAHZRILLA } },
    }) do
      tracker, game = newTracker()
      tracker:start("Tanaris")
      for _, kill in ipairs(kills) do
        game.enter(ZF)
        game.kill(kill[1], kill[2])
        game.leave()
        game.wait(30)
      end
      assert.equal(2, tracker:dungeonHour().count)
      assert.equal(2, #runs(tracker))
    end
    -- Two bosses of one name have IDs that differ.
    tracker, game = newTracker()
    tracker:start("Tanaris")
    for _, boss in ipairs({ GAHZRILLA, ANTUSUL }) do
      game.enter(ZF)
      game.kill(boss, "Twin")
      game.leave()
    end
    assert.equal(1, tracker:dungeonHour().count)
    assert.equal(1, #runs(tracker))
  end)

  it("reads an entry whose bosses were kept without their names", function()
    game.enter(ZF)
    game.kill(ANTUSUL, "Antu'sul")
    game.leave()
    game.saved.dungeonHour["Farmer-Realm"].copies[1].bosses = { [ANTUSUL] = true, ["Gahz'rilla"] = true }
    game.enter(ZF)
    game.kill(ANTUSUL, "Antu'sul")
    assert.equal(2, tracker:dungeonHour().count)
  end)

  it("reads a copy kept before each entry had a record of its own", function()
    game.wait(HOUR)
    game.saved.dungeonHour = { ["Farmer-Realm"] = { copies = { {
      instanceID = 209, name = "Zul'Farrak", difficultyID = 1, enteredAt = game.at - 900, lastEnteredAt = game.at - 300,
      leftAt = game.at - 60, bosses = { [ANTUSUL] = true }, entryBosses = {},
    } } } }
    assert.equal(1, tracker:dungeonHour().count)
    game.enter(ZF)
    assert.equal(1, tracker:dungeonHour().count)
    game.kill(ANTUSUL, "Antu'sul")
    assert.equal(2, tracker:dungeonHour().count)
  end)

  -- A missed reset put right with /kz run new or in the Runs tab.
  describe("after a correction", function()
    -- The current session's records that start a run or, with `continuing`,
    -- those that go on with one, by their index.
    local function entries(continuing)
      local list = {}
      for _, run in ipairs(runs(tracker)) do
        for part = continuing and 2 or 1, continuing and #run.parts or 1 do
          table.insert(list, run.parts[part].index)
        end
      end
      return list
    end

    local function enterFiveTimes(correct)
      tracker:start("Tanaris")
      for time = 1, 5 do
        game.enter(ZF)
        if time > 1 and correct then
          correct()
        end
        game.wait(5 * MINUTE)
        game.leave()
        game.wait(30)
      end
    end

    it("is the same count whether the player typed it or clicked it, at once or later", function()
      enterFiveTimes(function() assert.equal("split", (tracker:startNewRun())) end)
      local typed = tracker:dungeonHour()
      assert.equal(5, typed.count)

      tracker, game = newTracker()
      enterFiveTimes(function() assert.is_true(tracker:splitRun(nil, #tracker:currentSession().runs)) end)
      assert.same(typed, tracker:dungeonHour())

      tracker, game = newTracker()
      enterFiveTimes()
      assert.equal(1, tracker:dungeonHour().count)
      for _, index in ipairs({ 4, 2, 5, 3 }) do
        assert.is_true(tracker:splitRun(nil, index))
      end
      assert.same(typed, tracker:dungeonHour())
      for _, index in ipairs({ 3, 5, 4, 2 }) do
        assert.is_true(tracker:joinRun(nil, index))
      end
      assert.equal(1, tracker:dungeonHour().count)
    end)

    it("counts it from a session that has stopped, and for its own character alone", function()
      enterFiveTimes()
      local key = tracker:stop().key
      local other = newTracker({ savedState = game.saved, at = game.at, character = "Alt-Realm" })
      other:placeSeen("party", 209, "Zul'Farrak", 1)
      assert.is_true(other:splitRun(key, 3))
      assert.equal(2, tracker:dungeonHour().count)
      assert.equal(1, other:dungeonHour().count)
    end)

    it("leaves this hour's copies alone when the run is an older one", function()
      enterFiveTimes()
      local key = tracker:stop().key
      game.wait(3 * HOUR)
      enterFiveTimes()
      -- Every entry as text, as the saved table itself is what may change.
      local function copies()
        local list = {}
        for _, entry in ipairs(game.saved.dungeonHour["Farmer-Realm"].copies) do
          table.insert(list, table.concat({ entry.enteredAt, tostring(entry.continues), tostring(entry.byHand),
            tostring(entry.agreed) }, " "))
        end
        return list
      end
      local before = copies()
      assert.is_true(tracker:splitRun(key, 3))
      assert.is_true(tracker:joinRun(key, 3))
      assert.same(before, copies())
    end)

    it("doesn't split a copy the player joined when its boss dies again", function()
      tracker:start("Tanaris")
      fullRun(game, ZF, 0)
      game.enter(ZF)
      assert.is_true(tracker:joinRun(nil, 2))
      game.kill(ANTUSUL, "Antu'sul")
      game.wait(60)
      game.leave()
      game.wait(30)
      game.enter(ZF)
      assert.is_true(tracker:splitRun(nil, 3))
      assert.is_true(tracker:joinRun(nil, 3))
      game.kill(ANTUSUL, "Antu'sul")
      assert.same({ 1, 1 }, { #runs(tracker), tracker:dungeonHour().count })
    end)

    it("says nothing about copies when both records are of one entry", function()
      tracker:start("Tanaris")
      fullRun(game, ZF, 0)
      game.enter(ZF)
      game.wait(60)
      tracker:aside()
      game.wait(60)
      tracker:back()
      local count = tracker:dungeonHour().count
      assert.equal(3, #runs(tracker))
      assert.is_true(tracker:joinRun(nil, 3))
      assert.equal(count, tracker:dungeonHour().count)
      assert.is_true(tracker:splitRun(nil, 3))
      assert.equal(count, tracker:dungeonHour().count)
    end)

    -- One evening, played twice: each reset the game didn't tell is
    -- corrected by typing in one and by a click in the other. A session
    -- that ran throughout has a run for each copy, whatever is joined and
    -- split since.
    it("has a copy for each run, over random play, however it was corrected", function()
      math.randomseed(11)
      local DUNGEONS = { ZF, SM, { 209, "Zul'Farrak", 2 }, { 209, "Zul'Farrak" } }
      local function check(note)
        local status = tracker:dungeonHour()
        local count, oldest = 0, nil
        for _, run in ipairs(runs(tracker)) do
          if status and run.instanceID == status.instanceID and run.enteredAt > game.at - HOUR then
            count, oldest = count + 1, math.min(oldest or run.enteredAt, run.enteredAt)
          end
        end
        assert.same({ count, oldest }, { status and status.count or 0, status and status.oldestAt }, note)
      end
      for round = 1, 60 do
        local steps = {}
        for index = 1, math.random(3, 25) do
          steps[index] = {
            dungeon = DUNGEONS[math.random(#DUNGEONS)], inside = math.random(1, 900), outside = math.random(1, 300),
            boss = math.random(3) == 1 and math.random(600, 602), reset = math.random(3) == 1,
            missed = math.random(2) == 1,
          }
        end
        local ends = {}
        for way = 1, 2 do
          tracker, game = newTracker()
          tracker:start("Tanaris")
          for index, step in ipairs(steps) do
            game.enter(step.dungeon)
            if step.missed and way == 1 then
              tracker:startNewRun()
            elseif step.missed then
              tracker:splitRun(nil, index)
            end
            game.wait(step.inside)
            if step.boss then
              game.kill(step.boss, "Boss " .. step.boss)
            end
            check(("round %d, way %d, inside %d"):format(round, way, index))
            game.leave()
            game.wait(step.outside)
            if step.reset then
              game.reset(step.dungeon)
            end
            check(("round %d, way %d, outside %d"):format(round, way, index))
          end
          ends[way] = tracker:dungeonHour()
        end
        assert.same(ends[1], ends[2], "round " .. round)
        for _ = 1, 20 do
          local isJoin = math.random(2) == 1
          local list = entries(not isJoin)
          if #list > 0 then
            local index = list[math.random(#list)]
            if isJoin then
              tracker:joinRun(nil, index)
            else
              assert.is_true(tracker:splitRun(nil, index))
            end
          end
          check("round " .. round .. ", corrected")
        end
      end
    end)

    -- The session may have missed copies: paused, set aside or stopped.
    it("is what it was once a correction is taken back, whatever the session saw", function()
      math.randomseed(12)
      local taken = 0
      for round = 1, 80 do
        tracker, game = newTracker()
        tracker:start("Tanaris")
        for _ = 1, math.random(4, 15) do
          local what = math.random(8)
          if what == 1 then
            tracker:pause()
          elseif what == 2 then
            tracker:resume()
          elseif what == 3 then
            tracker:aside()
          elseif what == 4 then
            tracker:back()
          end
          game.enter(math.random(3) == 1 and SM or ZF)
          game.wait(math.random(1, 300))
          if math.random(3) == 1 then
            game.kill(600, "Boss")
          end
          if math.random(4) == 1 then
            tracker:resume()
          end
          game.leave()
          game.wait(math.random(1, 100))
          if math.random(4) == 1 then
            game.reset(ZF)
          end
        end
        for index in ipairs((tracker:currentSession() or {}).runs or {}) do
          local before = tracker:dungeonHour()
          if tracker:splitRun(nil, index) then
            assert.is_true(tracker:joinRun(nil, index))
            taken = taken + 1
          elseif tracker:joinRun(nil, index) then
            assert.is_true(tracker:splitRun(nil, index))
            taken = taken + 1
          end
          assert.same(before, tracker:dungeonHour(), "round " .. round)
        end
      end
      assert.is_true(taken > 75)
    end)
  end)

  it("counts as many copies as the session has runs, over random entries and bosses", function()
    math.randomseed(6)
    for round = 1, 100 do
      tracker, game = newTracker()
      tracker:start("Tanaris")
      local played = {}
      for _ = 1, math.random(2, 8) do
        game.enter(ZF)
        local bosses = {}
        for _ = 1, math.random(0, 4) do
          local boss = math.random(600, 603)
          table.insert(bosses, boss)
          game.wait(10)
          game.kill(boss, "Boss " .. boss)
        end
        table.insert(played, table.concat(bosses, " "))
        game.wait(10)
        game.leave()
        game.wait(20)
        if math.random(5) == 1 then
          game.reset(ZF)
          table.insert(played, "reset")
        end
      end
      assert.equal(#runs(tracker), tracker:dungeonHour().count, round .. ": " .. table.concat(played, ", "))
    end
  end)

  it("counts one copy through a reload, and another after a logout of more than an hour", function()
    game.enter(ZF)
    tracker:gameUnloading()
    tracker, game = newTracker({ savedState = game.saved, at = game.at + 20, loading = true })
    tracker:gameLoaded("reload")
    game.enter(ZF)
    assert.equal(1, tracker:dungeonHour().count)
    tracker:gameUnloading()
    tracker, game = newTracker({ savedState = game.saved, at = game.at + HOUR + 1, loading = true })
    tracker:gameLoaded("login")
    game.enter(ZF)
    assert.equal(1, tracker:dungeonHour().count)
    assert.equal(game.at, tracker:dungeonHour().oldestAt)
  end)
end)

-- Runs only repeat what the session holds: the same play, told to one
-- tracker with its dungeons and to another without, is worth the same.
describe("a session's figures, over random play", function()
  local LINKS = { SCARAB, BLADE, CLAM, POTION }
  local ITEM_IDS = { 20001, 20002, 20003, 20004 }
  local CATEGORIES = { "merchant", "repair", "flight" }
  local DUNGEONS = { ZF, SM, { 209, "Zul'Farrak", 2 } }
  local FIGURES = {
    "activeTime", "rawGold", "lootedItemValue", "total", "gph", "spent", "consumedValue", "net", "netGph",
    "reals", "realsValue",
  }

  local function figuresOf(detail)
    local figures = {}
    for _, name in ipairs(FIGURES) do
      figures[name] = detail[name]
    end
    return figures
  end

  -- That runs and what is between them add up to the session, that no run
  -- holds more than it, and that each item's units fit.
  local function checkRuns(detail, stored)
    if not detail.runs then
      return
    end
    local sums = { activeTime = 0, coin = 0, itemValue = 0, loot = 0, costs = 0, net = 0, spent = 0, consumedValue = 0 }
    for _, run in ipairs(detail.runs.list) do
      for name in pairs(sums) do
        sums[name] = sums[name] + run[name]
      end
    end
    local between = detail.runs.between
    assert.is_true(sums.coin <= detail.rawGold)
    assert.is_true(sums.itemValue <= detail.lootedItemValue)
    assert.is_true(sums.spent <= detail.spent)
    assert.is_true(sums.consumedValue <= detail.consumedValue)
    assert.is_true(sums.activeTime <= detail.activeTime)
    assert.equal(detail.activeTime, sums.activeTime + between.activeTime)
    assert.equal(detail.total, sums.loot + between.loot)
    assert.equal(detail.spent + detail.consumedValue, sums.costs + between.costs)
    assert.equal(detail.net, sums.net + between.net)
    for link, entry in pairs(stored and stored.items or {}) do
      local units = 0
      for _, record in ipairs(stored.runs or {}) do
        units = units + (record.items[link] or 0)
      end
      assert.is_true(units <= entry.quantity)
    end
    for _, record in ipairs(stored and stored.runs or {}) do
      for link, quantity in pairs(record.items) do
        assert.is_true(quantity > 0 and stored.items[link] ~= nil)
        local units = 0
        for _, boss in ipairs(record.bosses) do
          units = units + (boss.items[link] or 0)
        end
        assert.is_true(units <= quantity)
      end
    end
  end

  for seed = 1, 25 do
    it("are the same with runs and without, seed " .. seed, function()
      math.randomseed(seed)
      local with, withGame = newTracker()
      local without, withoutGame = newTracker()
      local both = { { with, withGame }, { without, withoutGame } }
      local function each(act)
        for _, pair in ipairs(both) do
          act(pair[1], pair[2])
        end
      end
      each(function(tracker)
        tracker:setRealPrice(100)
        tracker:start("Tanaris")
      end)
      local steps = {
        function() local n = math.random(1, 900); each(function(_, game) game.wait(n) end) end,
        function() local n = math.random(1, 500); each(function(_, game) game.coin(n) end) end,
        function()
          local link, n = LINKS[math.random(#LINKS)], math.random(1, 5)
          each(function(_, game) game.loot(link, n) end)
        end,
        function()
          local itemID = ITEM_IDS[math.random(#ITEM_IDS)]
          each(function(tracker)
            tracker:lootWindowOpened(itemID)
            tracker:lootWindowClosed()
          end)
        end,
        function()
          local category, n = CATEGORIES[math.random(3)], math.random(1, 90)
          each(function(tracker) tracker:spent(category, n) end)
        end,
        function()
          local bought, used = math.random(0, 2), math.random(1, 3)
          each(function(tracker)
            tracker:bought(POTION, bought)
            tracker:consumed(POTION, used)
          end)
        end,
        function()
          local n = math.random(0, 20)
          each(function(tracker, game)
            game.reals = n
            tracker:readCurrencies()
          end)
        end,
        function()
          local boss = math.random(1, 3)
          each(function(_, game) game.kill(boss, "Boss " .. boss) end)
        end,
        function() each(function(tracker) tracker:died() end) end,
        function() each(function(tracker) tracker:pause() end) end,
        function() each(function(tracker) tracker:resume() end) end,
        function() each(function(tracker) tracker:resume() end) end,
        function()
          local n = math.random(1, 9) * 10000
          each(function(tracker, game)
            game.prices.set(BLADE, n, 0)
            tracker:refresh()
          end)
        end,
        function() withGame.enter(DUNGEONS[math.random(#DUNGEONS)]) end,
        function() withGame.enter(DUNGEONS[math.random(#DUNGEONS)]) end,
        function() withGame.leave() end,
        function() withGame.reset(DUNGEONS[math.random(#DUNGEONS)]) end,
        function() with:startNewRun() end,
        function() with:joinRun(nil, math.random(1, 10)) end,
        function() with:splitRun(nil, math.random(1, 10)) end,
      }
      for _ = 1, 250 do
        steps[math.random(#steps)]()
        local detail = with:currentDetail()
        assert.same(figuresOf(without:currentDetail()), figuresOf(detail))
        checkRuns(detail)
      end
      local stopped, plain = with:stop(), without:stop()
      assert.same(figuresOf(plain), figuresOf(stopped))
      local stored = withGame.saved.history[1]
      checkRuns(stopped, stored)
      for _ = 1, 20 do
        with:joinRun(stopped.key, math.random(1, 20))
        with:splitRun(stopped.key, math.random(1, 20))
        local detail = with:sessionDetail(stopped.key)
        assert.same(figuresOf(plain), figuresOf(detail))
        checkRuns(detail, stored)
      end
      each(function(_, game) game.prices.set(BLADE, 12345, 0) end)
      local repriced = with:reprice(stopped.key)
      assert.same(figuresOf((without:reprice(plain.key))), figuresOf(repriced))
      checkRuns(repriced, stored)
    end)
  end
end)
