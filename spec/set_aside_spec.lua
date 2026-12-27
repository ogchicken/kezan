local support = require("spec.support.tracker")

local LINEN = support.itemLink(2589, "Linen Cloth")
local BLADE = support.itemLink(20002, "Sul'thraze")
local POTION = support.itemLink(118, "Minor Healing Potion")
local NEW = support.itemLink(20009, "Late Item")

local FACTS = {
  [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 },
  [BLADE] = { itemID = 20002, quality = 3, soulbound = false, vendorValue = 5000 },
  [POTION] = { itemID = 118, quality = 1, soulbound = false, vendorValue = 20 },
}

local ZF = { 209, "Zul'Farrak", 1 }
local SM = { 189, "Scarlet Monastery", 1 }
local BANDIT = 116

local MINUTE, HOUR, START = 60, 3600, 100000

-- A tracker in the open world, and a table that plays the game around it.
-- game.tracker is the tracker now: a reload or login builds another.
local function newGame(options)
  options = options or {}
  local game = { at = options.at or START, reals = 0, corpses = 0 }
  local clock = support.fakeClock(game.at)
  local prices = support.fakePriceSource({ [BLADE] = { copper = 90000, ageDays = 0 } })
  local facts = support.fakeItemFacts(FACTS)
  game.saved, game.prices, game.facts = options.savedState or {}, prices, facts
  local function build()
    game.tracker = support.newTracker({
      clock = clock, itemFacts = facts, priceSource = prices, savedState = game.saved,
      currencies = { quantity = function() return game.reals end },
      character = game.character or options.character,
    })
  end
  build()
  function game.wait(seconds)
    game.at = game.at + seconds
    clock.set(game.at)
  end
  function game.load(kind, seconds)
    game.tracker:gameUnloading()
    game.wait(seconds or 10)
    build()
    game.tracker:gameLoaded(kind)
  end
  function game.enter(dungeon)
    return game.tracker:placeSeen("party", dungeon[1], dungeon[2], dungeon[3])
  end
  function game.leave()
    game.tracker:placeSeen("none")
  end
  function game.loot(link, quantity)
    return game.tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and "x" .. quantity or ""))
  end
  function game.coin(copper)
    game.tracker:chatLine("coin", ("You loot %d Copper"):format(copper))
  end
  -- A corpse with `quantity` linen, its window opened.
  function game.corpse(quantity)
    game.corpses = game.corpses + 1
    game.tracker:lootSources(nil, { {
      guid = ("Creature-0-5250-0-1429-%d-%d"):format(BANDIT, game.corpses), link = LINEN, quantity = quantity,
    } })
  end
  function game.kill(quantity)
    game.corpse(quantity)
    game.loot(LINEN, quantity)
  end
  game.leave()
  return game
end

describe("a session set aside", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:start("Felwood")
  end)

  it("is no longer current, and another can start", function()
    game.wait(600)
    game.coin(50)
    assert.is_true((game.tracker:aside()))
    assert.is_nil(game.tracker:currentSession())
    assert.are.equal("none", game.tracker:frameFigures().state)
    local figures = game.tracker:asideFigures()
    assert.are.same({ "Felwood", "running", 600, 50, START },
      { figures.startZone, figures.state, figures.activeTime, figures.net, figures.startedAt })
    assert.is_true(game.tracker:start("Winterspring"))
    assert.are.equal(0, #game.tracker:history())
  end)

  it("goes on running once back, without the time it was away", function()
    game.wait(600)
    game.tracker:aside()
    game.wait(5000)
    assert.is_true((game.tracker:back()))
    assert.is_nil(game.tracker:asideFigures())
    game.wait(60)
    local figures = game.tracker:frameFigures()
    assert.are.same({ "running", 660 }, { figures.state, figures.activeTime })
    assert.is_nil(game.saved.setAside)
  end)

  it("stays paused when it was paused", function()
    game.wait(600)
    game.tracker:pause()
    game.tracker:aside()
    assert.are.equal("paused", game.tracker:asideFigures().state)
    game.wait(60)
    game.tracker:back()
    game.wait(60)
    local figures = game.tracker:frameFigures()
    assert.are.same({ "paused", 600 }, { figures.state, figures.activeTime })
  end)

  it("comes back in place of the one that runs, which stops and is kept", function()
    game.wait(600)
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.wait(300)
    game.coin(70)
    local ok, stopped = game.tracker:back()
    assert.is_true(ok)
    assert.are.same({ "Winterspring", 70, 300, "running" },
      { stopped.startZone, stopped.net, stopped.activeTime, stopped.state })
    assert.are.equal("Felwood", game.tracker:currentDetail().startZone)
    assert.are.equal(1, #game.tracker:history())
    game.tracker:stop()
    assert.are.equal(2, #game.tracker:history())
    assert.is_nil(game.saved.history[2].aside)
    assert.is_nil(game.saved.history[2].dungeonID)
  end)

  it("counts nothing while away: loot belongs to the session that runs, or to none", function()
    game.kill(3)
    game.tracker:aside()
    game.loot(LINEN, 5)
    game.coin(100)
    game.tracker:consumed(POTION, 1)
    game.tracker:spent("repair", 40)
    game.tracker:died()
    assert.are.equal(30, game.tracker:asideFigures().net)
    game.tracker:start("Winterspring")
    game.loot(LINEN, 2)
    game.tracker:spent("repair", 5)
    assert.are.equal(15, game.tracker:frameFigures().net)
    game.tracker:back()
    assert.are.equal(30, game.tracker:frameFigures().net)
    assert.are.equal(0, game.tracker:currentDetail().deaths or 0)
  end)

  it("credits no loot still to come to a corpse it opened", function()
    game.corpse(4)
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.loot(LINEN, 4)
    local total = game.tracker:mobTotal(BANDIT)
    assert.are.same({ 1, 0 }, { total.kills, total.value })
    assert.are.equal(40, game.tracker:frameFigures().net)
  end)

  it("lets a window opened from old stock stay one", function()
    game.tracker:lootWindowOpened(20009)
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.loot(LINEN, 4)
    assert.are.equal(0, game.tracker:frameFigures().net)
    game.tracker:lootWindowClosed()
    game.loot(LINEN, 4)
    assert.are.equal(40, game.tracker:frameFigures().net)
  end)

  it("leaves Reals gained meanwhile out, even within the same second", function()
    game.tracker:setRealPrice(100)
    game.reals = 3
    game.tracker:readCurrencies()
    game.tracker:aside()
    game.reals = 10
    game.tracker:back()
    game.tracker:readCurrencies()
    assert.are.equal(3, game.tracker:frameFigures().reals)
    game.reals = 12
    game.tracker:readCurrencies()
    assert.are.equal(5, game.tracker:frameFigures().reals)
  end)

  it("is told from one started the same second", function()
    game.tracker:aside()
    game.tracker:start("Winterspring")
    assert.are.equal(game.at, game.tracker:currentSession().startedAt)
    assert.are_not.equal(game.tracker:asideFigures().id, game.tracker:currentDetail().id)
    game.wait(60)
    assert.are.equal(60, game.tracker:frameFigures().activeTime)
  end)

  it("is kept across a reload and a logout, and only the current one is paused", function()
    game.wait(600)
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.wait(60)
    game.load("reload")
    assert.are.equal("running", game.tracker:frameFigures().state)
    assert.are.equal(600, game.tracker:asideFigures().activeTime)
    game.load("login", 8 * HOUR)
    assert.are.equal("paused", game.tracker:frameFigures().state)
    assert.are.same({ 600, "running" }, { game.tracker:asideFigures().activeTime, game.tracker:asideFigures().state })
    game.tracker:back()
    game.wait(30)
    assert.are.same({ "running", 630 }, { game.tracker:frameFigures().state, game.tracker:frameFigures().activeTime })
  end)

  it("is one character's: another has a slot of its own", function()
    game.tracker:aside()
    game.tracker:playAs("Bank-Realm")
    assert.is_nil(game.tracker:sessionAside())
    assert.are.same({ nil, "No session is set aside. /kz aside sets the current one aside." }, { game.tracker:back() })
    game.tracker:start("Ironforge")
    assert.is_true((game.tracker:aside()))
    game.tracker:back()
    game.tracker:playAs("Farmer-Realm")
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
  end)

  it("takes a note by its id, and keeps it", function()
    local id = game.tracker:currentId()
    game.wait(10)
    game.tracker:aside()
    assert.is_truthy((game.tracker:setNote("devilsaur", id)))
    game.tracker:start("Winterspring")
    assert.is_truthy((game.tracker:setNote("yetis")))
    assert.is_nil((game.tracker:setNote("lost", 1)))
    game.tracker:back()
    assert.are.equal("devilsaur", game.tracker:currentDetail().note)
  end)

  it("is valued like the current one: new prices, rules and late item info", function()
    game.loot(BLADE)
    game.loot(NEW)
    game.tracker:aside()
    assert.are.equal(90000, game.tracker:asideFigures().net)
    assert.are.equal(1, game.tracker:refresh())
    game.facts.load(NEW, { itemID = 20009, quality = 1, soulbound = false, vendorValue = 7 })
    game.prices.set(BLADE, 50000, 0)
    assert.are.equal(0, game.tracker:refresh())
    assert.are.equal(50007, game.tracker:asideFigures().net)
    assert.is_true((game.tracker:setItemRule(20002, { kind = "ignore" })))
    assert.are.equal(7, game.tracker:asideFigures().net)
  end)

  it("gives a plain history to an older version, which doesn't see the slot", function()
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.wait(60)
    game.tracker:stop()
    assert.are.equal(1, #game.saved.history)
    assert.are.same({}, game.saved.currentSessions)
    assert.are.equal("Felwood", game.saved.setAside["Farmer-Realm"].startZone)
  end)

  it("keeps its recent rate's timeline and its quarter hours whole", function()
    game.wait(600)
    game.coin(100)
    game.tracker:aside()
    game.wait(HOUR)
    game.tracker:back()
    game.wait(600)
    game.coin(200)
    local stopped = game.tracker:stop()
    assert.are.same({ 1200, 300, 900 }, { stopped.activeTime, stopped.net, stopped.netGph })
    local plain = newGame()
    plain.tracker:start("Felwood")
    plain.wait(600)
    plain.coin(100)
    plain.wait(600)
    plain.coin(200)
    plain.tracker:stop()
    assert.are.same(plain.saved.history[1].timeBuckets, game.saved.history[1].timeBuckets)
  end)
end)

describe("a session set aside, in what adds sessions up", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:start("Felwood")
    game.kill(3)
    game.wait(600)
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.kill(2)
    game.wait(300)
  end)

  local function counted()
    local tracker = game.tracker
    local total = tracker:mobTotal(BANDIT)
    local rows = tracker:mobStats()
    local table_ = tracker:mobDropTable(BANDIT)
    local looted = 0
    for _, entry in ipairs(tracker:sessionsThatLooted("Farmer-Realm", 2589)) do
      looted = looted + entry.quantity
    end
    return { total.kills, total.value, rows[1].kills, table_.kills, looted }
  end

  it("counts everywhere the current one does, once, before and after it is back", function()
    local expected = { 2, 50, 2, 2, 5 }
    assert.are.same(expected, counted())
    game.tracker:back()
    assert.are.same(expected, counted())
    game.tracker:stop()
    assert.are.same(expected, counted())
  end)

  it("counts in a goal's rate and farms as if it had stopped when set aside", function()
    local ns = support.loadCore()
    local savedState = {}
    local goals = ns.Goals.new({
      savedState = savedState, clock = { now = function() return game.at end }, character = "Farmer-Realm",
      money = function() return 0 end, history = function() return game.saved.history end,
      setAside = function() return game.tracker:setAsideAsStored() end, runningSession = function() end,
    })
    assert(goals:add({ target = 100000, name = "Mount" }))
    -- Felwood's 600 s and 30 copper alone, then with Winterspring's 300 s
    -- and 20, the same with Felwood back and stopped.
    assert.are.equal(180, goals:list()[1].rate)
    game.tracker:stop()
    assert.are.equal(200, goals:list()[1].rate)
    game.tracker:back()
    game.tracker:stop()
    assert.is_nil(game.tracker:setAsideAsStored())
    assert.are.equal(200, goals:list()[1].rate)
  end)

  it("is given to the goals with the fields they read", function()
    local list = game.tracker:setAsideAsStored()
    assert.are.equal(1, #list)
    assert.are.same({ "Farmer-Realm", "Felwood", 600, 30, START + 600 },
      { list[1].character, list[1].startZone, list[1].activeTime, list[1].net, list[1].stoppedAt })
    assert.are.equal(0, #game.saved.history)
  end)

  it("is on an item's page and in the item search, once", function()
    game.tracker:readItems()
    assert.are.equal(1, #game.tracker:searchItems("Linen").rows)
    local sessions = game.tracker:itemPage(2589, nil, 10).sessions
    assert.are.same({ 2, 5 }, { sessions.total, sessions.units })
    assert.are.same({ "Winterspring", "Felwood" }, { sessions.rows[1].startZone, sessions.rows[2].startZone })
    assert.are.same({ nil, true, true }, { sessions.rows[1].aside, sessions.rows[2].aside, sessions.rows[2].current })
    game.tracker:back()
    sessions = game.tracker:itemPage(2589, nil, 10).sessions
    assert.are.same({ 2, 5 }, { sessions.total, sessions.units })
    game.tracker:stop()
    game.tracker:start("Azshara")
    game.loot(BLADE)
    game.tracker:aside()
    game.tracker:readItems()
    assert.are.equal(1, #game.tracker:searchItems("Sul'thraze").rows)
    assert.are.equal(1, #game.tracker:itemPage(20002, nil, 10).versions)
  end)

  it("isn't in the history, the records or the zones until it stops", function()
    assert.are.equal(0, #game.tracker:history())
    assert.are.equal(0, #game.tracker:zoneStats())
    game.tracker:back()
    assert.are.equal(1, #game.tracker:history())
  end)

  it("isn't touched by re-pricing or deleting stored ones", function()
    local _, stopped = game.tracker:back()
    game.tracker:aside()
    game.tracker:reprice(stopped.key)
    game.tracker:deleteSession(stopped.key)
    assert.are.equal(30, game.tracker:asideFigures().net)
    assert.are.same({ 1, 30, 1, 1, 3 }, counted())
  end)
end)

describe("what the player is told", function()
  local game
  before_each(function() game = newGame() end)
  local function reason(ok, text)
    assert.is_nil(ok)
    return text
  end

  it("says so when nothing can be set aside or brought back", function()
    assert.are.equal("There is no session to set aside.", reason(game.tracker:aside()))
    assert.are.equal("No session is set aside. /kz aside sets the current one aside.", reason(game.tracker:back()))
  end)

  it("says one is set aside already, and changes nothing", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    game.tracker:start("Winterspring")
    assert.are.equal("Only one session can be set aside, and your Felwood session is. "
      .. "/kz back stops this one and returns to it.", reason(game.tracker:aside()))
    assert.are.equal("Winterspring", game.tracker:currentSession().startZone)
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
  end)

  it("tells it from the current one when both have one name", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    game.tracker:start("Felwood")
    assert.are.equal("Only one session can be set aside, and your other Felwood session is. "
      .. "/kz back stops this one and returns to it.", reason(game.tracker:aside()))
  end)

  it("names it whenever a command finds no session", function()
    game.tracker:start("Molten Core", "raid", "Molten Core")
    game.tracker:aside()
    local hint = " Your Molten Core raid night is set aside: /kz back returns to it."
    assert.are.equal("There is no session to pause." .. hint, reason(game.tracker:pause()))
    assert.are.equal("There is no session to resume." .. hint, reason(game.tracker:resume()))
    assert.are.equal("There is no session to stop." .. hint, reason(game.tracker:stop()))
    assert.are.equal("There is no session to discard." .. hint, reason(game.tracker:discard()))
    assert.are.equal("There is no session to give a note." .. hint, reason(game.tracker:setNote("x")))
    assert.are.equal("There is no session to mark as a raid night." .. hint, reason(game.tracker:markRaidNight(true)))
    assert.are.equal("There is no session to set aside." .. hint, reason(game.tracker:aside()))
  end)

  it("does without a start zone that isn't known", function()
    game.tracker:start()
    game.tracker:aside()
    assert.are.equal("There is no session to stop. Your session is set aside: /kz back returns to it.",
      reason(game.tracker:stop()))
  end)

  it("leaves only /kz stop to make room for another once the slot is taken", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    game.tracker:start("Winterspring")
    assert.are.equal("Your Winterspring session is already running. /kz stop ends it, so that another can start.",
      reason(game.tracker:start()))
  end)

  it("leaves it where it is when another is stopped or discarded", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    game.tracker:start("Winterspring")
    game.tracker:discard()
    assert.is_not_nil(game.tracker:sessionAside())
    game.tracker:start("Winterspring")
    game.tracker:stop()
    assert.is_not_nil(game.tracker:sessionAside())
  end)
end)

describe("the line at login", function()
  local loginText = support.loadCore().SetAside.loginText
  local aside, stopped = { startZone = "Felwood" }, { startZone = "Zul'Farrak" }

  it("is one, or none when nothing needs the player", function()
    assert.is_nil(loginText(false, nil, nil))
    local paused = { startZone = "Winterspring" }
    assert.are.equal("Your Winterspring session is paused, as you logged out. /kz resume goes on with it; /kz stop,"
      .. " then /kz start, begins a new one.", loginText(paused))
    assert.are.equal("Your session is paused, as you logged out. /kz resume goes on with it; /kz stop,"
      .. " then /kz start, begins a new one.", loginText({}))
    assert.are.equal("Your Felwood session is set aside: /kz back returns to it.", loginText(false, aside))
    assert.are.equal("Your Winterspring session is paused, as you logged out. /kz resume goes on with it; /kz stop,"
      .. " then /kz start, begins a new one. Your Felwood session is set aside: /kz back stops the other and returns"
      .. " to it."
      .. " Your Zul'Farrak session is stopped and in the history, as you left the dungeon over an hour ago.",
      loginText(paused, aside, stopped))
  end)
end)

describe("raid auto-start with a session current", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:setRaidAutoStart(true)
    game.tracker:instanceEntered("none", "Burning Steppes")
  end)
  local function raid(name)
    return game.tracker:instanceEntered("raid", name or "Molten Core")
  end
  local function out()
    return game.tracker:instanceEntered("none", "Burning Steppes")
  end

  it("says once that nothing counts in the raid, while a paused session stays current", function()
    -- A night the player paused, with auto-start on.
    raid()
    game.tracker:pause()
    out()
    assert.are.equal("uncounted", raid())
    assert.is_nil(raid())
    out()
    assert.is_nil(raid())
    -- Another raid, and the same one after a resume, are told anew.
    out()
    assert.are.equal("uncounted", raid("Onyxia's Lair"))
    game.tracker:resume()
    game.tracker:pause()
    out()
    assert.are.equal("uncounted", raid("Onyxia's Lair"))
    game.tracker:resume()
    out()
    assert.are.equal("resumed", raid())
    -- Any session, with auto-start off; none that runs, and none without one.
    game.tracker:stop()
    out()
    game.tracker:setRaidAutoStart(false)
    assert.is_nil(raid())
    out()
    game.tracker:start("Felwood")
    assert.is_nil(raid())
    out()
    game.tracker:pause()
    assert.are.equal("uncounted", raid())
    assert.are.equal("paused", game.tracker:currentSession().state)
  end)

  it("says once why no raid night starts, and anew once the session is paused", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    game.tracker:start("Winterspring")
    assert.are.equal("busy", raid())
    out()
    assert.is_nil(raid())
    out()
    game.tracker:pause()
    assert.are.equal("busy", raid())
    out()
    assert.is_nil(raid())
    out()
    assert.are.equal("busy", raid("Onyxia's Lair"))
  end)

  it("sets it aside and starts the raid night, running or paused", function()
    for _, state in ipairs({ "running", "paused" }) do
      game.tracker:start("Felwood")
      if state == "paused" then
        game.tracker:pause()
      end
      assert.are.equal("aside", (raid()))
      assert.are.equal("raid", game.tracker:currentDetail().kind)
      assert.are.equal(state, game.tracker:asideFigures().state)
      out()
      game.tracker:back()
      assert.are.equal(state, game.tracker:currentSession().state)
      game.tracker:stop()
    end
  end)

  it("pauses and resumes the night as before, the other staying aside", function()
    game.tracker:start("Felwood")
    raid()
    assert.are.equal("paused", out())
    assert.are.equal("resumed", (raid()))
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
  end)

  it("starts none when one is set aside already, and loses neither", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    game.tracker:start("Winterspring")
    assert.are.equal("busy", (raid()))
    assert.are.equal("Winterspring", game.tracker:currentSession().startZone)
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
  end)

  it("starts one beside a session set aside when none is current", function()
    game.tracker:start("Felwood")
    game.tracker:aside()
    assert.are.equal("started", (raid()))
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
  end)

  it("swaps back a night set aside during a break, and starts another once it is too old", function()
    raid()
    game.coin(100)
    out()
    game.tracker:aside()
    game.tracker:start("Felwood")
    game.wait(HOUR)
    assert.are.equal("swapped", (raid()))
    assert.are.same({ "running", 100 }, { game.tracker:frameFigures().state, game.tracker:frameFigures().net })
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
    out()
    game.tracker:stop()
    game.tracker:back()
    game.tracker:stop()
    assert.are.equal(2, #game.saved.history)

    raid()
    out()
    game.tracker:aside()
    game.wait(HOUR)
    assert.are.equal("resumed", (raid()))
    out()
    game.tracker:aside()
    game.tracker:start("Felwood")
    game.wait(13 * HOUR)
    local did, stopped = raid()
    assert.are.same({ "aside", "raid" }, { did, stopped.kind })
    assert.are.equal("Felwood", game.tracker:sessionAside().startZone)
  end)

  it("does nothing with auto-start off", function()
    game.tracker:setRaidAutoStart(false)
    game.tracker:start("Felwood")
    assert.is_nil(raid())
    assert.is_nil(game.tracker:sessionAside())
  end)
end)

describe("the dungeon setting", function()
  local game
  before_each(function()
    game = newGame()
    game.tracker:setDungeonAside(true)
    game.tracker:start("Tanaris")
    game.wait(600)
  end)
  local function outside(isGhost)
    game.leave()
    game.wait(1)
    return game.tracker:outsideDungeon(isGhost)
  end
  local function zones()
    local tracker = game.tracker
    local current, aside = tracker:currentSession(), tracker:sessionAside()
    return { current and current.startZone or "-", aside and aside.startZone or "-" }
  end

  it("is off until turned on", function()
    local plain = newGame()
    assert.is_false(plain.tracker:dungeonAside())
    plain.tracker:start("Tanaris")
    assert.is_nil(plain.enter(ZF))
    assert.is_nil(plain.tracker:sessionAside())
    assert.are.equal(1, #plain.tracker:currentDetail().runs.list)
    game.tracker:setDungeonAside(false)
    assert.is_nil(game.saved.dungeonAside)
  end)

  it("gives the dungeon a session of its own, and goes on with the first outside", function()
    assert.are.equal("aside", (game.enter(ZF)))
    assert.are.same({ "Zul'Farrak", "Tanaris" }, zones())
    assert.is_nil(game.tracker:sessionAside().runs)
    game.wait(900)
    game.coin(70)
    assert.are.equal("left", outside())
    assert.are.same({ "Tanaris", "Zul'Farrak" }, zones())
    assert.are.equal("running", game.tracker:currentSession().state)
    game.wait(100)
    assert.are.equal(700, game.tracker:frameFigures().activeTime)
    assert.are.same({ 901, 70 }, { game.tracker:asideFigures().activeTime, game.tracker:asideFigures().net })
    assert.is_true(game.tracker:asideFigures().isWaiting)
    assert.is_false(game.tracker:asideFigures().returnsOnLeaving)
  end)

  it("goes on with the dungeon's within the hour: the next run of the same farm", function()
    game.enter(ZF)
    game.wait(600)
    outside()
    game.wait(5 * MINUTE)
    game.tracker:systemLine("Zul'Farrak has been reset.")
    assert.are.equal("continued", (game.enter(ZF)))
    assert.are.same({ "Zul'Farrak", "Tanaris" }, zones())
    game.wait(600)
    outside()
    game.tracker:back()
    local runs = game.tracker:currentDetail().runs.list
    assert.are.equal(2, #runs)
    assert.is_nil(runs[1].partial)
    assert.is_nil(runs[2].partial)
  end)

  it("knows a run's full cycle by the clock, as the dungeon's session stood still outside", function()
    for _ = 1, 3 do
      game.enter(ZF)
      game.wait(600)
      game.coin(200)
      outside()
      game.wait(4 * MINUTE)
      game.tracker:systemLine("Zul'Farrak has been reset.")
    end
    game.tracker:back()
    local runs = game.tracker:currentDetail().runs
    assert.are.same({ 841, 841 }, { runs.list[1].cycle, runs.list[2].cycle })
    assert.is_nil(runs.list[3].cycle)
    assert.are.equal(841, runs.dungeons[1].medianCycle)
    assert.are.equal(math.floor(200 * HOUR / 841), runs.dungeons[1].netGph)
  end)

  it("counts a trip out to sell in the full cycle", function()
    game.enter(ZF)
    game.wait(600)
    outside()
    game.wait(3 * MINUTE)
    game.enter(ZF)
    game.wait(300)
    outside()
    game.wait(2 * MINUTE)
    game.tracker:systemLine("Zul'Farrak has been reset.")
    game.enter(ZF)
    local runs = game.tracker:currentDetail().runs.list
    assert.are.equal(2, #runs)
    assert.are.equal(600 + 180 + 300 + 120 + 2, runs[1].cycle)
  end)

  it("knows no full cycle when the player was outside for over 10 minutes, farming or away", function()
    game.enter(ZF)
    game.wait(600)
    outside()
    game.wait(10 * MINUTE)
    game.tracker:systemLine("Zul'Farrak has been reset.")
    game.enter(ZF)
    local runs = game.tracker:currentDetail().runs.list
    assert.are.equal(2, #runs)
    assert.is_nil(runs[1].cycle)
  end)

  it("goes on with one run after a trip out to sell", function()
    game.enter(ZF)
    game.wait(600)
    outside()
    game.wait(5 * MINUTE)
    game.enter(ZF)
    assert.are.equal(1, #game.tracker:currentDetail().runs.list)
  end)

  it("doesn't swap for a ghost, nor when it runs back in", function()
    game.enter(ZF)
    game.wait(600)
    assert.is_nil(outside(true))
    assert.are.same({ "Zul'Farrak", "Tanaris" }, zones())
    assert.is_nil((game.enter(ZF)))
    game.wait(60)
    assert.are.equal(1, #game.tracker:currentDetail().runs.list)
    assert.is_nil(outside(true))
    assert.are.equal("left", game.tracker:outsideDungeon(false))
    assert.is_nil(game.tracker:outsideDungeon(false))
  end)

  it("still swaps for a ghost that reloads and comes back to life outside", function()
    game.enter(ZF)
    game.wait(600)
    outside(true)
    game.load("reload")
    game.leave()
    assert.is_nil(game.tracker:outsideDungeon(true))
    assert.are.equal("left", game.tracker:outsideDungeon(false))
  end)

  it("moves nothing on a reload or login inside", function()
    game.enter(ZF)
    game.load("reload")
    assert.is_nil((game.enter(ZF)))
    game.load("login")
    assert.is_nil((game.enter(ZF)))
    assert.are.same({ "Zul'Farrak", "Tanaris" }, zones())
    assert.are.equal("left", outside())
    assert.are.equal("running", game.tracker:currentSession().state)
  end)

  it("moves nothing on the first notice after a login", function()
    game.load("login")
    assert.is_nil((game.enter(ZF)))
    assert.are.same({ "Tanaris", "-" }, zones())
  end)

  it("starts another for the same dungeon once the hour is over, though the first hasn't stopped yet", function()
    game.enter(ZF)
    game.wait(600)
    game.coin(70)
    outside()
    game.wait(HOUR + 1)
    local did, stopped = game.enter(ZF)
    assert.are.same({ "aside", "Zul'Farrak", 70 }, { did, stopped.startZone, stopped.rawGold })
    assert.are.same({ "Zul'Farrak", "Tanaris" }, zones())
    assert.are.equal(0, game.tracker:currentSession().rawGold)
    assert.are.equal(1, #game.tracker:history())
  end)

  it("stops the dungeon's after an hour, or when another needs the place", function()
    game.enter(ZF)
    game.wait(600)
    outside()
    game.wait(HOUR)
    assert.is_nil(game.tracker:finishDungeonSession())
    game.wait(1)
    assert.are.equal("Zul'Farrak", game.tracker:finishDungeonSession().startZone)
    assert.is_nil(game.tracker:finishDungeonSession())
    assert.are.same({ "Tanaris", "-" }, zones())

    game.enter(ZF)
    outside()
    local did, stopped = game.enter(SM)
    assert.are.same({ "aside", "Zul'Farrak" }, { did, stopped.startZone })
    assert.are.same({ "Scarlet Monastery", "Tanaris" }, zones())
    outside()
    local ok
    ok, stopped = game.tracker:aside()
    assert.are.same({ true, "Scarlet Monastery" }, { ok, stopped.startZone })
    assert.are.same({ "-", "Tanaris" }, zones())
    -- The last two held nothing and lasted no time, so they aren't kept.
    assert.are.equal(1, #game.saved.history)
    assert.is_true(stopped.notKept)
  end)

  it("goes straight from one dungeon into another", function()
    game.enter(ZF)
    game.wait(60)
    local did, stopped = game.enter(SM)
    assert.are.same({ "aside", "Zul'Farrak", "left" }, { did, stopped.startZone, stopped.runs.list[1].ended })
    assert.are.same({ "Scarlet Monastery", "Tanaris" }, zones())
  end)

  it("never stops a session the player set aside, and says the place is taken", function()
    game.tracker:aside()
    game.tracker:start("Gadgetzan")
    assert.are.equal("taken", (game.enter(ZF)))
    assert.are.same({ "Gadgetzan", "Tanaris" }, zones())
    game.wait(2 * HOUR)
    assert.is_nil(game.tracker:finishDungeonSession())
    assert.is_nil(outside())
  end)

  -- Whatever state the current session is in, with a session set aside or
  -- none and the setting on or off: what is looted in the dungeon counts in
  -- the session current then, or entering says that nothing does.
  it("counts the dungeon, or says that nothing counts, whatever state the session is in", function()
    local states = {
      running = function() end,
      ["paused by the player"] = function() game.tracker:pause() end,
      ["paused on leaving a raid"] = function()
        game.tracker:markRaidNight(true, "Molten Core")
        game.tracker:setRaidAutoStart(true)
        game.tracker:instanceEntered("raid", "Molten Core")
        assert.are.equal("paused", game.tracker:instanceEntered("none", "Burning Steppes"))
      end,
      ["paused by a login"] = function()
        game.load("login")
        game.leave()
      end,
    }
    local function rawGold()
      local total = 0
      for _, session in pairs({ game.tracker:currentSession(), game.tracker:sessionAside() }) do
        total = total + session.rawGold
      end
      return total
    end
    for state, bringAbout in pairs(states) do
      for _, isTaken in ipairs({ true, false }) do
        for _, isOn in ipairs({ true, false }) do
          local note = ("%s, slot taken %s, setting %s"):format(state, tostring(isTaken), tostring(isOn))
          game = newGame()
          game.tracker:setDungeonAside(isOn)
          game.tracker:start("Tanaris")
          game.wait(600)
          if isTaken then
            game.tracker:aside()
            game.tracker:start("Gadgetzan")
          end
          bringAbout()
          local expected
          if isOn and not isTaken then
            expected = "aside"
          elseif state ~= "running" then
            expected = "uncounted"
          elseif isOn then
            expected = "taken"
          end
          assert.are.equal(expected, (game.enter(ZF)), note)
          local before = rawGold()
          game.wait(60)
          game.coin(100)
          assert.are.equal(expected == "uncounted" and 0 or 100, rawGold() - before, note)
          if expected == "uncounted" then
            game.tracker:resume()
            game.coin(100)
            assert.are.equal(100, rawGold() - before, note)
          end
        end
      end
    end
  end)

  it("says that nothing counts once for each copy, until the session is resumed", function()
    game.tracker:setDungeonAside(false)
    game.tracker:pause()
    local function goIn()
      game.leave()
      game.wait(30)
      return (game.enter(ZF))
    end
    assert.are.equal("uncounted", goIn())
    assert.is_nil((game.enter(ZF)))
    assert.is_nil(goIn())
    game.leave()
    game.tracker:dungeonReset("Zul'Farrak")
    assert.are.equal("uncounted", goIn())
    game.tracker:resume()
    assert.is_nil(goIn())
    game.tracker:pause()
    assert.are.equal("uncounted", goIn())
    -- Another session, paused in the same copy, hasn't been told.
    game.tracker:stop()
    game.tracker:start("Tanaris")
    game.tracker:pause()
    assert.are.equal("uncounted", goIn())
    assert.is_nil(goIn())
  end)

  it("says once that the dungeon's goes on outside, when none is left to swap it with", function()
    for _, isTurnedOff in ipairs({ true, false }) do
      game = newGame()
      game.tracker:setDungeonAside(true)
      game.tracker:start("Tanaris")
      game.wait(60)
      game.enter(ZF)
      if isTurnedOff then
        game.tracker:setDungeonAside(false)
      else
        assert.are.equal("left", outside())
        game.tracker:stop()
        assert.are.equal("continued", (game.enter(ZF)))
      end
      assert.is_nil(outside(true))
      game.enter(ZF)
      assert.are.equal("stays", outside())
      assert.are.equal("Zul'Farrak", zones()[1])
      assert.are.equal("running", game.tracker:currentSession().state)
      assert.is_nil((game.enter(ZF)))
      assert.is_nil(outside())
    end
    -- From then on it is set aside like any other, and comes back.
    assert.are.equal("aside", (game.enter(SM)))
    assert.is_false(game.tracker:asideFigures().isWaiting)
    assert.are.equal("left", outside())
    assert.are.same({ "Zul'Farrak", "Scarlet Monastery" }, zones())
  end)

  it("makes a dungeon's left while paused a session like any other, when none is left to swap it with", function()
    local ways = {
      ["paused by the player"] = function()
        game.tracker:pause()
        assert.is_nil(outside())
      end,
      ["paused by a login inside"] = function()
        game.load("login")
        game.enter(ZF)
        assert.is_nil(outside())
      end,
      ["found outside after a login"] = function()
        game.load("login")
        assert.is_nil(outside())
      end,
      ["found outside after a reload, paused"] = function()
        game.tracker:pause()
        game.load("reload")
        assert.is_nil(outside())
      end,
      ["left as a ghost, then a login"] = function()
        assert.is_nil(outside(true))
        game.load("login")
        assert.is_nil(outside(true))
      end,
    }
    for way, leave in pairs(ways) do
      game = newGame()
      game.tracker:setDungeonAside(true)
      game.tracker:start("Tanaris")
      game.wait(60)
      game.enter(ZF)
      assert.are.equal("left", outside(), way)
      game.tracker:stop()
      assert.are.equal("continued", (game.enter(ZF)), way)
      leave()
      game.tracker:resume()
      game.coin(100)
      -- Another dungeon sets it aside until the player leaves, and no hour
      -- stops it.
      assert.are.equal("aside", (game.enter(SM)), way)
      assert.is_false(game.tracker:asideFigures().isWaiting, way)
      game.wait(2 * HOUR)
      assert.is_nil(game.tracker:finishDungeonSession(), way)
      assert.are.equal("left", outside(), way)
      assert.are.same({ "Zul'Farrak", "Scarlet Monastery" }, zones(), way)
      game.coin(100)
      assert.are.equal(200, game.tracker:currentSession().rawGold, way)
    end
  end)

  it("makes a dungeon's the player resumes outside after a login a session like any other", function()
    game.enter(ZF)
    game.wait(600)
    game.load("login")
    assert.is_nil(outside())
    game.tracker:resume()
    game.coin(50)
    game.load("reload")
    assert.is_nil(outside())
    assert.are.same({ "Zul'Farrak", "Tanaris" }, zones())
    -- The slot is taken, so the next dungeon counts in it.
    assert.are.equal("taken", (game.enter(SM)))
    assert.is_nil(outside())
    game.wait(2 * HOUR)
    assert.is_nil(game.tracker:finishDungeonSession())
    assert.is_true((game.tracker:back()))
    assert.are.same({ "Tanaris", "-" }, zones())
  end)

  it("swaps back though the dungeon's was resumed as a ghost outside", function()
    game.enter(ZF)
    game.tracker:pause()
    assert.is_nil(outside(true))
    game.tracker:resume()
    assert.are.equal("left", game.tracker:outsideDungeon(false))
    assert.are.same({ "Tanaris", "Zul'Farrak" }, zones())
    assert.are.equal("continued", (game.enter(ZF)))
    assert.are.equal("left", outside())
  end)

  it("brings a dungeon's back that the player went straight on from, with none behind it", function()
    game.enter(ZF)
    outside()
    game.tracker:stop()
    game.enter(ZF)
    assert.are.equal("aside", (game.enter(SM)))
    assert.is_false(game.tracker:asideFigures().isWaiting)
    assert.is_true(game.tracker:asideFigures().returnsOnLeaving)
    assert.are.equal("left", outside())
    assert.are.same({ "Zul'Farrak", "Scarlet Monastery" }, zones())
    game.wait(HOUR + 1)
    assert.are.equal("Scarlet Monastery", game.tracker:finishDungeonSession().startZone)
  end)

  it("still swaps the farm back when the dungeon's is left while paused", function()
    game.enter(ZF)
    game.load("login")
    game.enter(ZF)
    assert.are.equal("left", outside())
    assert.are.same({ "Tanaris", "Zul'Farrak" }, zones())
    assert.is_true(game.tracker:asideFigures().isWaiting)
  end)

  it("leaves a dungeon's alone once the player set it aside or brought it back", function()
    game.enter(ZF)
    outside()
    game.tracker:back()
    assert.are.same({ "Zul'Farrak", "-" }, zones())
    assert.is_nil((game.enter(ZF)))
    game.tracker:aside()
    game.leave()
    game.wait(2 * HOUR)
    assert.is_nil(game.tracker:finishDungeonSession())
    assert.are.same({ "-", "Zul'Farrak" }, zones())
  end)

  it("starts none without a session, and brings the first back when the dungeon's was stopped inside", function()
    game.enter(ZF)
    assert.is_true(game.tracker:asideFigures().returnsOnLeaving)
    game.tracker:stop()
    assert.is_true(game.tracker:asideFigures().returnsOnLeaving)
    assert.are.equal("returned", outside())
    assert.are.same({ "Tanaris", "-" }, zones())
    game.tracker:stop()
    assert.is_nil((game.enter(ZF)))
    assert.are.same({ "-", "-" }, zones())
  end)

  it("leaves a session already farming the dungeon alone", function()
    game.tracker:setDungeonAside(false)
    game.enter(ZF)
    game.wait(600)
    outside()
    game.tracker:setDungeonAside(true)
    assert.is_nil((game.enter(ZF)))
    assert.are.same({ "Tanaris", "-" }, zones())
  end)

  it("makes room for a raid night, whether from outside or from the dungeon", function()
    game.tracker:setRaidAutoStart(true)
    game.tracker:instanceEntered("none", "Tanaris")
    game.enter(ZF)
    outside()
    local did, stopped = game.tracker:instanceEntered("raid", "Molten Core")
    assert.are.same({ "aside", "Zul'Farrak" }, { did, stopped.startZone })
    assert.are.same({ "Molten Core", "Tanaris" }, zones())
    game.tracker:instanceEntered("none", "Tanaris")
    game.tracker:back()

    game.enter(ZF)
    did, stopped = game.tracker:instanceEntered("raid", "Molten Core")
    game.tracker:placeSeen("raid", 409, "Molten Core", 9)
    assert.are.same({ "aside", "Zul'Farrak" }, { did, stopped.startZone })
    assert.is_nil(game.tracker:outsideDungeon(false))
    assert.are.same({ "Molten Core", "Tanaris" }, zones())
  end)

  it("resets and splits the runs of the dungeon's session while it waits", function()
    game.enter(ZF)
    game.wait(60)
    outside()
    assert.are.equal("ended", (game.tracker:startNewRun()))
    game.enter(ZF)
    assert.are.equal(2, #game.tracker:currentDetail().runs.list)
  end)

  it("counts the runs of both sessions in the dungeon totals", function()
    game.enter(ZF)
    game.wait(600)
    game.coin(100)
    outside()
    local rows = game.tracker:dungeonStats()
    assert.are.equal(1, #rows)
    assert.are.equal("Zul'Farrak", rows[1].name)
  end)
end)

-- The runs of a session set aside inside a dungeon by the player.
describe("a run and a session set aside inside it", function()
  it("is partial, ends, and a new record starts when the session is back", function()
    local game = newGame()
    game.tracker:start("Tanaris")
    game.enter(ZF)
    game.wait(600)
    game.coin(100)
    game.tracker:aside()
    game.tracker:start("Tanaris")
    game.wait(300)
    game.coin(50)
    game.tracker:back()
    game.wait(60)
    game.coin(7)
    game.leave()
    local detail = game.tracker:stop()
    local loot = 0
    for _, run in ipairs(detail.runs.list) do
      assert.is_not_nil(run.partial)
      assert.is_nil(run.cycle)
      loot = loot + run.loot
    end
    assert.are.same({ 107, 660 }, { loot, detail.activeTime })
  end)
end)

-- Any mix of play gives each session the figures it has when it is kept by
-- hand in a tracker of its own, one that hears only of its own loot.
describe("two sessions, over random play", function()
  local FIGURES = {
    "activeTime", "rawGold", "lootedItemValue", "total", "spent", "consumedValue", "net", "netGph", "reals",
    "realsValue",
  }
  local LINKS = { LINEN, BLADE, POTION }
  local Money = support.loadCore().Money

  local function figuresOf(figures)
    local kept = {}
    for _, name in ipairs(FIGURES) do
      kept[name] = figures[name]
    end
    return kept
  end

  for seed = 1, 20 do
    it("are the same as kept by hand, seed " .. seed, function()
      math.randomseed(seed)
      local game = newGame()
      game.tracker:setRealPrice(100)
      game.tracker:setDungeonAside(seed % 2 == 0)
      game.tracker:setRaidAutoStart(seed % 4 > 1)
      game.tracker:instanceEntered("none")

      -- The books kept by hand: each session's own tracker, all on one
      -- clock and one count of Reals.
      local books, current, aside = {}, nil, nil
      local function newBook()
        local book = newGame({ at = game.at })
        book.reals = game.reals
        book.tracker:setRealPrice(100)
        book.prices.set(BLADE, game.blade or 90000, 0)
        book.tracker:start("A")
        table.insert(books, book)
        return book
      end
      local stopped = {}
      local function close(book)
        local detail = book.tracker:stop()
        if not detail.notKept then
          table.insert(stopped, figuresOf(detail))
        end
      end
      local function putAside()
        current.from = current.tracker:currentSession().state
        current.tracker:pause()
        aside, current = current, nil
      end
      local function takeBack()
        current, aside = aside, nil
        if current.from == "running" then
          current.tracker:resume()
        end
      end
      local function swap()
        local waiting = aside
        aside = nil
        if current then
          putAside()
        end
        local other = aside
        aside = waiting
        takeBack()
        aside = other
      end
      local function own(act)
        act(game)
        if current then
          act(current)
        end
      end
      -- What entering or leaving did, told by its answer alone.
      local function follow(did, stoppedDetail)
        local isRaid = did == "started" or did == "restarted"
        if did == "aside" or did == "restarted" then
          if stoppedDetail and game.tracker:sessionAside().startedAt == (aside and aside.startedAt) then
            close(current)
            current = newBook()
          else
            if stoppedDetail and aside then
              close(aside)
              aside = nil
            end
            putAside()
            current = newBook()
          end
        elseif isRaid then
          current = newBook()
        elseif did == "continued" or did == "left" or did == "returned" then
          swap()
        elseif did == "swapped" then
          swap()
          current.tracker:resume()
        elseif did == "paused" then
          -- A raid night paused on leaving still takes spending.
          current.tracker:pause()
          local night = current.tracker:currentSession()
          night.kind, night.autoPaused, night.autoPausedAt = "raid", true, game.at
        elseif did == "resumed" then
          if not current then
            swap()
          end
          current.tracker:resume()
        end
        if current then
          current.startedAt = game.tracker:currentSession().startedAt
        end
      end

      local function wait(n)
        game.wait(n)
        for _, book in ipairs(books) do
          book.wait(n)
        end
      end

      local steps = {
        function() wait(math.random(1, 900)) end,
        function() local n = math.random(1, 500); own(function(g) g.coin(n) end) end,
        function()
          local link, n = LINKS[math.random(3)], math.random(1, 5)
          own(function(g) g.loot(link, n) end)
        end,
        function() local n = math.random(1, 4); own(function(g) g.kill(n) end) end,
        function() local n = math.random(1, 90); own(function(g) g.tracker:spent("merchant", n) end) end,
        function()
          local bought, used = math.random(0, 2), math.random(1, 3)
          own(function(g)
            g.tracker:bought(POTION, bought)
            g.tracker:consumed(POTION, used)
          end)
        end,
        function()
          own(function(g)
            g.tracker:lootWindowOpened(2589)
            g.tracker:lootWindowClosed()
          end)
        end,
        function()
          game.reals = math.random(0, 20)
          for _, book in ipairs(books) do
            book.reals = game.reals
          end
          own(function(g) g.tracker:readCurrencies() end)
        end,
        function()
          game.blade = math.random(1, 9) * 10000
          game.prices.set(BLADE, game.blade, 0)
          game.tracker:refresh()
          for _, book in ipairs(books) do
            book.prices.set(BLADE, game.blade, 0)
            book.tracker:refresh()
          end
        end,
        function() own(function(g) g.tracker:pause() end) end,
        function() own(function(g) g.tracker:resume() end) end,
        function() own(function(g) g.tracker:resume() end) end,
        function()
          if game.tracker:start("A") then
            current = newBook()
            current.startedAt = game.tracker:currentSession().startedAt
          end
        end,
        function()
          local waiting = game.tracker:sessionAside()
          local isWaiting = waiting and waiting.dungeonID and waiting.aside.by == "dungeon"
          if game.tracker:aside() then
            if isWaiting then
              close(aside)
              aside = nil
            end
            putAside()
          end
        end,
        function()
          if game.tracker:back() then
            if current then
              close(current)
              current = nil
            end
            takeBack()
          end
        end,
        function()
          if math.random(3) == 1 and game.tracker:stop() then
            close(current)
            current = nil
          end
        end,
        function()
          if math.random(6) == 1 and game.tracker:discard() then
            current = nil
          end
        end,
        function()
          local kind, n = math.random(3) == 1 and "login" or "reload", math.random(1, 4000)
          for _, book in ipairs(books) do
            if book ~= current then
              book.wait(n)
            end
          end
          game.load(kind, n)
          if current then
            current.load(kind, n)
            current.leave()
          end
          game.leave()
          game.tracker:instanceEntered("none")
        end,
        function() follow(game.enter(math.random(2) == 1 and ZF or SM)) end,
        function()
          game.leave()
          follow(game.tracker:outsideDungeon(math.random(4) == 1))
        end,
        function()
          game.leave()
          follow(game.tracker:instanceEntered("raid", "Molten Core"))
        end,
        function() follow(game.tracker:instanceEntered("none")) end,
        function()
          if game.tracker:finishDungeonSession() then
            close(aside)
            aside = nil
          end
        end,
      }

      local function check()
        local figures, parked = game.tracker:frameFigures(), game.tracker:asideFigures()
        assert.are.equal(current ~= nil, figures.state ~= "none")
        assert.are.equal(aside ~= nil, parked ~= nil)
        if current then
          assert.are.same(figuresOf(current.tracker:frameFigures()), figuresOf(figures))
          assert.are.equal(current.tracker:currentSession().state, figures.state)
        end
        if aside then
          assert.are.same(figuresOf(aside.tracker:frameFigures()), figuresOf(parked))
          assert.are.equal(aside.from, parked.state)
          assert.is_true(current == nil
            or game.tracker:currentSession().startedAt ~= game.tracker:sessionAside().startedAt)
        end
        assert.are.equal(#stopped, #game.saved.history)
      end

      for _ = 1, 250 do
        steps[math.random(#steps)]()
        check()
        -- A book paused and resumed within one second reads no new baseline
        -- for its Reals (Currency.read), so no two steps share a second.
        wait(1)
      end

      -- The kills of every session kept, each counted once.
      local kills = 0
      for _, book in ipairs(books) do
        local isDiscarded = book ~= current and book ~= aside and #book.saved.history == 0
        local total = not isDiscarded and book.tracker:mobTotal(BANDIT)
        kills = kills + (total and total.kills or 0)
      end
      local total = game.tracker:mobTotal(BANDIT)
      assert.are.equal(kills, total and total.kills or 0)
      for index, figures in ipairs(stopped) do
        -- The history keeps the rates a detail of under a minute leaves out.
        assert.are.same(figures, Money.withoutEarlyRates(figuresOf(game.saved.history[index])))
      end
    end)
  end
end)
