local support = require("spec.support.tracker")

local MAIN = "Grimble-Stormreaver"
local ALT = "Fizzle-Stormreaver"
local GOLD = 10000
local HOUR = 3600
local DAY = 86400
local NOW = 1765400000

-- Money as the in-game layer would show it, for texts that take a
-- formatter.
local function goldText(copper)
  return ("%dg"):format(math.floor(copper / GOLD))
end

-- Builds goals on fake ports: `gold` is each character's gold in copper,
-- `history` the stopped sessions, `running` the running session or nil;
-- each can be changed after. Returns the goals, the ports' state and the
-- saved state.
local function newGoals(options)
  options = options or {}
  local ns = support.loadCore()
  local state = {
    gold = options.gold or {},
    history = options.history or {},
    running = options.running,
  }
  local savedState = options.savedState or {}
  local clock = support.fakeClock(options.now or NOW)
  local goals = ns.Goals.new({
    savedState = savedState,
    clock = clock,
    character = MAIN,
    money = function(character)
      if character ~= nil then
        return state.gold[character]
      end
      local total = 0
      for _, copper in pairs(state.gold) do
        total = total + copper
      end
      return total
    end,
    history = function()
      return state.history
    end,
    runningSession = function()
      return state.running
    end,
  })
  return goals, state, savedState, ns.Goals, clock
end

-- A stopped session as the history keeps it, with the fields the ETA
-- reads.
local function stored(character, net, activeTime, stoppedAt)
  return { character = character, net = net, activeTime = activeTime, stoppedAt = stoppedAt or NOW - HOUR }
end

-- Gold goals (#50).
describe("gold goals", function()
  describe("adding and removing", function()
    it("keeps nothing in saved state until a goal is added", function()
      local goals, _, savedState = newGoals()

      assert.are.same({}, goals:list())
      assert.is_nil(goals:pinned())
      assert.is_nil(savedState.goals)
    end)

    it("adds a goal for the logged-in character by default", function()
      local goals, _, savedState = newGoals()

      local goal = goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.are.equal("Epic riding", goal.name)
      assert.are.equal(1000 * GOLD, goal.target)
      assert.are.equal(MAIN, goal.character)
      assert.are.equal(NOW, goal.addedAt)
      assert.are.equal(1, #savedState.goals.list)
    end)

    it("adds a goal over every character's gold", function()
      local goals = newGoals()

      local goal = goals:add({ name = "Guild bank tab", target = 500 * GOLD, allCharacters = true })

      assert.is_nil(goal.character)
      assert.is_nil(goals:list()[1].character)
    end)

    it("lists goals in the order they were added", function()
      local goals = newGoals()

      goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:add({ name = "Recipe", target = 80 * GOLD })

      local names = {}
      for _, entry in ipairs(goals:list()) do
        table.insert(names, entry.name)
      end
      assert.are.same({ "Epic riding", "Recipe" }, names)
    end)

    it("removes a goal by its id and keeps the others", function()
      local goals = newGoals()
      local first = goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:add({ name = "Recipe", target = 80 * GOLD })

      local removed = goals:remove(first.id)

      assert.are.equal("Epic riding", removed.name)
      assert.are.equal(1, #goals:list())
      assert.are.equal("Recipe", goals:list()[1].name)
    end)

    it("refuses to remove a goal that is not there", function()
      local goals = newGoals()

      local removed, reason = goals:remove(7)

      assert.is_nil(removed)
      assert.are.equal("That goal is not in the list.", reason)
    end)

    it("never gives a removed goal's id to a new one", function()
      local goals = newGoals()
      local first = goals:add({ name = "A", target = GOLD })
      goals:remove(first.id)

      local second = goals:add({ name = "B", target = GOLD })

      assert.are_not.equal(first.id, second.id)
    end)

    it("names a goal given no name, trims names and cuts long ones", function()
      local goals, _, _, Goals = newGoals()

      assert.are.equal("Gold goal", goals:add({ target = GOLD }).name)
      assert.are.equal("Gold goal", goals:add({ name = "   ", target = GOLD }).name)
      assert.are.equal("Epic riding", goals:add({ name = "  Epic riding  ", target = GOLD }).name)
      local long = goals:add({ name = ("x"):rep(60), target = GOLD }).name
      assert.are.equal(Goals.MAX_NAME_LENGTH, #long)
    end)

    it("cuts a long name between characters, never inside one", function()
      local goals, _, _, Goals = newGoals()

      -- "é" is two bytes, so a cut at 40 bytes would end inside the 20th.
      local name = goals:add({ name = "x" .. ("é"):rep(50), target = GOLD }).name

      assert.are.equal("x" .. ("é"):rep(Goals.MAX_NAME_LENGTH - 1), name)
    end)

    it("drops colour and link codes from names, a link reading as its name, as notes do", function()
      local goals = newGoals()
      local link = "|cffa335ee|Hitem:19019::::::::60:::::::::|h[Thunderfury]|h|r"

      assert.are.equal("Red", goals:add({ name = "|cffff0000Red|r", target = GOLD }).name)
      assert.are.equal("Buy [Thunderfury]", goals:add({ name = "Buy " .. link, target = GOLD }).name)
      assert.are.equal("[Scouting Belt] farm",
        goals:add({ name = "|cnIQ2:|Hitem:6726::::::::60:::::::::|h[Scouting Belt]|h|r farm", target = GOLD }).name)
      assert.are.equal("Gold goal", goals:add({ name = "|TInterface\\Icons\\X:0|t", target = GOLD }).name)
    end)

    it("refuses invalid amounts with a message", function()
      local goals, _, savedState = newGoals()

      for _, target in ipairs({ 0, -5 * GOLD, GOLD - 1, 1.5, 0 / 0, "1000", 10000001 * GOLD }) do
        local goal, reason = goals:add({ name = "Bad", target = target })
        assert.is_nil(goal)
        assert.is_string(reason)
      end
      assert.is_nil(savedState.goals)
    end)

    it("reads stored goals edited into nonsense as missing", function()
      local goals = newGoals({
        savedState = {
          goals = {
            list = { "junk", { id = 1, name = "No target" }, { id = 2, name = "Ok", target = GOLD } },
            nextID = 3,
          },
        },
      })

      local list = goals:list()

      assert.are.equal(1, #list)
      assert.are.equal("Ok", list[1].name)
    end)
  end)

  describe("amounts as typed", function()
    it("reads gold, with or without a g, decimals and thousands separators", function()
      local _, _, _, Goals = newGoals()

      assert.are.equal(1000 * GOLD, Goals.parseTarget("1000"))
      assert.are.equal(1000 * GOLD, Goals.parseTarget(" 1000g "))
      assert.are.equal(1000 * GOLD, Goals.parseTarget("1,000"))
      assert.are.equal(2.5 * GOLD, Goals.parseTarget("2.5"))
      assert.are.equal(250 * GOLD + 5000, Goals.parseTarget("250g 50s"))
    end)

    it("reads /kz goal's amount, of one word or of several coins, and the name after it", function()
      local _, _, _, Goals = newGoals()

      assert.are.same({ 250 * GOLD + 5000, "Epic riding" }, { Goals.parseCommand("250g 50s Epic riding") })
      assert.are.same({ 250 * GOLD + 5000, "" }, { Goals.parseCommand("250g50s") })
      assert.are.same({ 1000 * GOLD, "Epic riding" }, { Goals.parseCommand("1000 Epic riding") })
      -- A bare number of gold takes no coins after it: they are the name.
      assert.are.same({ 1000 * GOLD, "2s of luck" }, { Goals.parseCommand("1000 2s of luck") })
      assert.are.same({ 5 * GOLD + 20, "Tome" }, { Goals.parseCommand("5G 20C Tome") })
      assert.is_nil((Goals.parseCommand("lots")))
    end)

    it("reads gold, silver and copper above the largest price, up to the largest goal", function()
      local _, _, _, Goals = newGoals()

      assert.are.equal(300000 * GOLD + 500, Goals.parseTarget("300000g 5s"))
      assert.are.equal(10000000 * GOLD, Goals.parseTarget("10000000g"))
      local copper, reason = Goals.parseTarget("10000000g 1c")
      assert.is_nil(copper)
      assert.are.equal("A goal is at most 10,000,000 gold.", reason)
    end)

    it("refuses what is no amount, less than 1 gold or more than 10,000,000 gold, saying why", function()
      local _, _, _, Goals = newGoals()

      local cases = {
        [""] = "Type the goal in gold, such as 1000, or as 250g 50s.",
        ["lots"] = "Type the goal in gold, such as 1000, or as 250g 50s.",
        ["-5"] = "Type the goal in gold, such as 1000, or as 250g 50s.",
        ["0"] = "A goal is at least 1 gold.",
        ["50s"] = "A goal is at least 1 gold.",
        ["0.5"] = "A goal is at least 1 gold.",
        ["10000001"] = "A goal is at most 10,000,000 gold.",
        [("9"):rep(400)] = "A goal is at most 10,000,000 gold.",
      }
      for text, expected in pairs(cases) do
        local copper, reason = Goals.parseTarget(text)
        assert.is_nil(copper, text)
        assert.are.equal(expected, reason, text)
      end
    end)
  end)

  describe("progress", function()
    it("is the character's gold for a goal of one character", function()
      local goals = newGoals({ gold = { [MAIN] = 640 * GOLD, [ALT] = 300 * GOLD } })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      local entry = goals:list()[1]

      assert.are.equal(640 * GOLD, entry.progress)
      assert.are.equal(360 * GOLD, entry.remaining)
      assert.are.equal(64, entry.percent)
      assert.is_false(entry.reached)
    end)

    it("is the sum over every character for a goal of all characters", function()
      local goals = newGoals({ gold = { [MAIN] = 640 * GOLD, [ALT] = 300 * GOLD } })
      goals:add({ name = "Guild bank tab", target = 1000 * GOLD, allCharacters = true })

      local entry = goals:list()[1]

      assert.are.equal(940 * GOLD, entry.progress)
      assert.are.equal(60 * GOLD, entry.remaining)
      assert.are.equal(94, entry.percent)
    end)

    it("follows the gold as it changes", function()
      local goals, state = newGoals({ gold = { [MAIN] = 100 * GOLD } })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      state.gold[MAIN] = 250 * GOLD

      assert.are.equal(25, goals:list()[1].percent)
    end)

    it("is nothing for a character whose gold was never seen", function()
      local goals = newGoals()
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      local entry = goals:list()[1]

      assert.are.equal(0, entry.progress)
      assert.are.equal(0, entry.percent)
      assert.are.equal(1000 * GOLD, entry.remaining)
    end)

    it("rounds the percentage down, so that a goal never reads 100% before it is reached", function()
      local goals = newGoals({ gold = { [MAIN] = 999 * GOLD } })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.are.equal(99, goals:list()[1].percent)
    end)
  end)

  describe("ETA", function()
    it("comes from the running session's net GPH while one runs", function()
      local goals = newGoals({
        gold = { [MAIN] = 640 * GOLD },
        history = { stored(MAIN, 10 * GOLD, HOUR) },
        running = { character = MAIN, net = 55 * GOLD, activeTime = HOUR },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      local entry = goals:list()[1]

      assert.are.equal(55 * GOLD, entry.rate)
      assert.are.equal("session", entry.rateFrom)
      -- 360 g at 55 g/h: 6.545... hours, rounded up to the second.
      assert.are.equal(math.ceil(360 * 3600 / 55), entry.etaSeconds)
    end)

    it("comes from the history until the running session has run 10 minutes", function()
      local goals, state = newGoals({
        gold = { [MAIN] = 640 * GOLD },
        history = { stored(MAIN, 30 * GOLD, HOUR) },
        running = { character = MAIN, net = 50 * GOLD, activeTime = 599 },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.are.same({ 30 * GOLD, "history" }, { goals:list()[1].rate, goals:list()[1].rateFrom })
      state.running = { character = MAIN, net = 50 * GOLD, activeTime = 600 }
      assert.are.same({ 300 * GOLD, "session" }, { goals:list()[1].rate, goals:list()[1].rateFrom })
    end)

    it("leaves raid nights out, running or stopped", function()
      local raidNight = stored(MAIN, -500 * GOLD, 3 * HOUR)
      raidNight.kind = "raid"
      local goals = newGoals({
        gold = { [MAIN] = 640 * GOLD },
        history = { stored(MAIN, 30 * GOLD, HOUR), raidNight },
        running = { character = MAIN, net = -200 * GOLD, activeTime = HOUR, raidNight = true },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      local entry = goals:list()[1]

      assert.are.same({ 30 * GOLD, "history", 12 * HOUR }, { entry.rate, entry.rateFrom, entry.etaSeconds })
    end)

    it("comes from the last 30 days of the character's sessions when none runs", function()
      local goals = newGoals({
        gold = { [MAIN] = 640 * GOLD },
        history = {
          stored(MAIN, 40 * GOLD, HOUR),
          stored(MAIN, 50 * GOLD, 2 * HOUR),
          -- Older than 30 days, another character's, or with no net gold:
          -- none of these counts.
          stored(MAIN, 900 * GOLD, HOUR, NOW - 31 * DAY),
          stored(ALT, 900 * GOLD, HOUR),
          { character = MAIN, total = 900 * GOLD, activeTime = HOUR, stoppedAt = NOW - HOUR },
        },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      local entry = goals:list()[1]

      -- 90 g over 3 hours.
      assert.are.equal(30 * GOLD, entry.rate)
      assert.are.equal("history", entry.rateFrom)
      assert.are.equal(12 * HOUR, entry.etaSeconds)
    end)

    it("takes every character's sessions for a goal of all characters", function()
      local goals = newGoals({
        gold = { [MAIN] = 400 * GOLD, [ALT] = 400 * GOLD },
        history = { stored(MAIN, 30 * GOLD, HOUR), stored(ALT, 10 * GOLD, HOUR) },
      })
      goals:add({ name = "Shared", target = 1000 * GOLD, allCharacters = true })

      local entry = goals:list()[1]

      assert.are.equal(20 * GOLD, entry.rate)
      assert.are.equal(10 * HOUR, entry.etaSeconds)
    end)

    it("takes the running session for a goal of all characters", function()
      local goals = newGoals({
        gold = { [MAIN] = 900 * GOLD },
        history = { stored(ALT, 10 * GOLD, HOUR) },
        running = { character = MAIN, net = 50 * GOLD, activeTime = HOUR },
      })
      goals:add({ name = "Shared", target = 1000 * GOLD, allCharacters = true })

      local entry = goals:list()[1]

      assert.are.equal("session", entry.rateFrom)
      assert.are.equal(2 * HOUR, entry.etaSeconds)
    end)

    it("ignores another character's running session for a goal of one character", function()
      local goals = newGoals({
        gold = { [ALT] = 0 },
        history = { stored(ALT, 10 * GOLD, HOUR) },
        running = { character = MAIN, net = 500 * GOLD, activeTime = HOUR },
      })
      goals:add({ name = "Alt's mount", target = 100 * GOLD })
      goals:saved().list[1].character = ALT

      local entry = goals:list()[1]

      assert.are.equal("history", entry.rateFrom)
      assert.are.equal(10 * GOLD, entry.rate)
    end)

    it("has none when the rate is zero or negative", function()
      local goals, state = newGoals({
        gold = { [MAIN] = 100 * GOLD },
        running = { character = MAIN, net = 0, activeTime = HOUR },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.are.equal(0, goals:list()[1].rate)
      assert.is_nil(goals:list()[1].etaSeconds)

      state.running = { character = MAIN, net = -20 * GOLD, activeTime = HOUR }
      assert.are.equal(-20 * GOLD, goals:list()[1].rate)
      assert.is_nil(goals:list()[1].etaSeconds)
    end)

    it("has none, nor a rate, with no sessions", function()
      local goals = newGoals({ gold = { [MAIN] = 100 * GOLD } })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      local entry = goals:list()[1]

      assert.is_nil(entry.rate)
      assert.is_nil(entry.rateFrom)
      assert.is_nil(entry.etaSeconds)
    end)

    it("has none, nor a rate, when the last 30 days hold only raid nights and sessions without net gold",
      function()
        local raidNight = stored(MAIN, -500 * GOLD, 3 * HOUR)
        raidNight.kind = "raid"
        local beforeSpending = stored(MAIN, nil, HOUR)
        local goals, _, _, Goals = newGoals({
          gold = { [MAIN] = 100 * GOLD },
          history = { raidNight, beforeSpending },
        })
        goals:add({ name = "Epic riding", target = 1000 * GOLD })

        local entry = goals:list()[1]

        assert.is_nil(entry.rate)
        assert.are.equal("No ETA: no farming sessions with net gold in the last 30 days",
          Goals.etaText(entry, goldText))
      end)

    it("has none yet with under 10 minutes farmed in all", function()
      local goals, state, _, Goals = newGoals({
        gold = { [MAIN] = 100 * GOLD }, history = { stored(MAIN, 20 * GOLD, 120), stored(MAIN, 20 * GOLD, 479) },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })
      assert.are.equal("No ETA yet: under 10 minutes farmed in the last 30 days",
        Goals.etaText(goals:list()[1], goldText))

      table.insert(state.history, stored(MAIN, 0, 1))
      local entry = goals:list()[1]
      assert.are.same({ 3, 600, 240 * GOLD }, { entry.rateSessions, entry.rateSeconds, entry.rate })
    end)

    it("has none once the goal is reached", function()
      local goals = newGoals({
        gold = { [MAIN] = 1200 * GOLD },
        running = { character = MAIN, net = 55 * GOLD, activeTime = HOUR },
      })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.is_nil(goals:list()[1].etaSeconds)
    end)
  end)

  describe("reached", function()
    it("reads as one short sentence of the line at login", function()
      local Goals = support.loadCore().Goals
      local function text(...)
        local reached = {}
        for _, name in ipairs({ ... }) do
          table.insert(reached, { name = name })
        end
        return Goals.loginText(reached)
      end
      assert.is_nil(text())
      assert.are.equal("Goal reached: Epic riding.", text("Epic riding"))
      assert.are.equal("Goals reached: Epic riding and Bags.", text("Epic riding", "Bags"))
      assert.are.equal("Goals reached: Epic riding, Bags and 2 more.", text("Epic riding", "Bags", "A", "B"))
    end)

    it("is reported once and only once", function()
      local goals, state = newGoals({ gold = { [MAIN] = 900 * GOLD } })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.are.same({}, goals:checkReached())

      state.gold[MAIN] = 1000 * GOLD
      local reached = goals:checkReached()
      assert.are.equal(1, #reached)
      assert.are.equal("Epic riding", reached[1].name)
      assert.is_true(reached[1].reached)

      assert.are.same({}, goals:checkReached())
      state.gold[MAIN] = 1500 * GOLD
      assert.are.same({}, goals:checkReached())
    end)

    it("is reported for a goal added below the gold already there", function()
      local goals = newGoals({ gold = { [MAIN] = 1500 * GOLD } })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })

      assert.are.equal(1, #goals:checkReached())
      assert.are.same({}, goals:checkReached())
    end)

    it("is in Records' Goals reached only when reached after it was added", function()
      local goals, state, _, _, clock = newGoals({ gold = { [MAIN] = 1500 * GOLD } })
      goals:add({ name = "Already there", target = 1000 * GOLD })
      goals:add({ name = "Epic riding", target = 2000 * GOLD })
      goals:checkReached()
      clock.set(NOW + HOUR)
      state.gold[MAIN] = 2000 * GOLD
      goals:checkReached()

      local list = goals:list()
      assert.are.same({ true, false }, { list[1].reached, list[1].inRecords })
      assert.are.same({ true, true }, { list[2].reached, list[2].inRecords })
    end)

    it("stays reached after the gold is spent, until the goal is removed", function()
      local goals, state = newGoals({ gold = { [MAIN] = 1000 * GOLD } })
      local goal = goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:checkReached()

      state.gold[MAIN] = 10 * GOLD

      local entry = goals:list()[1]
      assert.is_true(entry.reached)
      assert.are.equal(100, entry.percent)
      assert.are.equal(0, entry.remaining)
      assert.are.same({}, goals:checkReached())

      goals:remove(goal.id)
      assert.are.same({}, goals:list())
    end)

    it("is kept in saved state, so that a reload doesn't report it again", function()
      local savedState = {}
      local gold = { [MAIN] = 1000 * GOLD }
      local goals = newGoals({ savedState = savedState, gold = gold })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:checkReached()

      local later = newGoals({ savedState = savedState, gold = gold })

      assert.are.same({}, later:checkReached())
      assert.is_true(later:list()[1].reached)
    end)

    it("is told once, at the next login when the player logged out before", function()
      local savedState = {}
      local gold = { [MAIN] = 1000 * GOLD }
      local goals = newGoals({ savedState = savedState, gold = gold })
      goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:add({ name = "Far off", target = 9000 * GOLD })
      assert.are.same({}, goals:takeUntold())
      goals:checkReached()
      gold[MAIN] = 10 * GOLD

      local later = newGoals({ savedState = savedState, gold = gold })
      later:checkReached()
      local untold = later:takeUntold()

      assert.are.same({ 1, "Epic riding", true }, { #untold, untold[1].name, untold[1].reached })
      assert.are.same({}, later:takeUntold())
      assert.are.same({}, newGoals({ savedState = savedState, gold = gold }):takeUntold())
    end)

    it("isn't told again of a goal reached before Kezan kept whether it told", function()
      local savedState = { goals = { nextID = 2, list = {
        { id = 1, name = "Old", target = GOLD, addedAt = NOW - HOUR, reachedAt = NOW - 60 },
      } } }
      local goals = newGoals({ savedState = savedState, gold = { [MAIN] = 5 * GOLD } })
      assert.are.same({}, goals:checkReached())
      assert.are.same({}, goals:takeUntold())
    end)
  end)

  describe("the pin", function()
    it("pins one goal at a time", function()
      local goals = newGoals({ gold = { [MAIN] = 640 * GOLD } })
      local first = goals:add({ name = "Epic riding", target = 1000 * GOLD })
      local second = goals:add({ name = "Recipe", target = 80 * GOLD })

      assert.is_true(goals:pin(first.id))
      assert.are.equal("Epic riding", goals:pinned().name)
      goals:pin(second.id)
      assert.are.equal("Recipe", goals:pinned().name)

      local pinned = {}
      for _, entry in ipairs(goals:list()) do
        pinned[entry.name] = entry.pinned
      end
      assert.are.same({ ["Epic riding"] = false, Recipe = true }, pinned)
    end)

    it("unpins", function()
      local goals = newGoals()
      local goal = goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:pin(goal.id)

      goals:pin(nil)

      assert.is_nil(goals:pinned())
    end)

    it("refuses to pin a goal that is not there", function()
      local goals = newGoals()

      local ok, reason = goals:pin(3)

      assert.is_nil(ok)
      assert.are.equal("That goal is not in the list.", reason)
    end)

    it("goes with its goal when the goal is removed", function()
      local goals = newGoals()
      local goal = goals:add({ name = "Epic riding", target = 1000 * GOLD })
      goals:pin(goal.id)

      goals:remove(goal.id)

      assert.is_nil(goals:pinned())
      assert.is_nil(goals:pinnedID())
    end)
  end)

  describe("as text", function()
    it("gives the frame's progress in whole gold, with the ETA", function()
      local _, _, _, Goals = newGoals()

      assert.are.equal("640g / 1000g · 6h 20m", Goals.progressText(
        { progress = 640 * GOLD + 99, target = 1000 * GOLD, etaSeconds = 6 * HOUR + 20 * 60 }, goldText))
      assert.are.equal("640g / 1000g", Goals.progressText({ progress = 640 * GOLD, target = 1000 * GOLD }, goldText))
      assert.are.equal("reached", Goals.progressText({ reached = true, progress = 0, target = GOLD }, goldText))
    end)

    it("gives durations rounded up to the minute", function()
      local _, _, _, Goals = newGoals()

      assert.are.equal("1m", Goals.durationText(5))
      assert.are.equal("45m", Goals.durationText(44 * 60 + 1))
      assert.are.equal("6h 20m", Goals.durationText(6 * HOUR + 20 * 60))
      assert.are.equal("3d 4h", Goals.durationText(3 * DAY + 4 * HOUR + 59))
    end)

    it("says the ETA, or why there is none", function()
      local _, _, _, Goals = newGoals()

      assert.are.equal("ETA 6h 20m of farming at 55g/h net (3 sessions, 4h 10m)", Goals.etaText({
        rate = 55 * GOLD, etaSeconds = 6 * HOUR + 20 * 60, rateSessions = 3, rateSeconds = 4 * HOUR + 600,
      }, goldText))
      assert.are.equal("Reached", Goals.etaText({ reached = true }, goldText))
      assert.are.equal("No ETA: no farming sessions with net gold in the last 30 days", Goals.etaText({}, goldText))
      assert.are.equal("No ETA at 0g/h net", Goals.etaText({ rate = 0 }, goldText))
    end)
  end)
end)
