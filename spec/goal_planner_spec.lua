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
  return ("%dg"):format(copper / GOLD)
end

-- Builds goals on fake ports, as goals_spec.lua does: `gold` is each
-- character's gold in copper and `history` the stopped sessions.
local function newGoals(options)
  local ns = support.loadCore()
  local state = { gold = options.gold or {}, history = options.history or {} }
  local goals = ns.Goals.new({
    savedState = {},
    clock = support.fakeClock(NOW),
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
      return nil
    end,
  })
  return goals, ns.Goals, state
end

-- A stopped session as the history keeps it, with the fields the plan
-- reads: of `character` in `zone`, `net` gold over `activeTime`, stopped
-- `daysAgo` days ago (an hour ago when nil).
local function farmed(character, zone, net, activeTime, daysAgo)
  return {
    character = character, startZone = zone, net = net, activeTime = activeTime,
    stoppedAt = NOW - (daysAgo and daysAgo * DAY or HOUR),
  }
end

-- A raid night that cost `spent` and `consumedValue`, stopped `daysAgo`
-- days ago. Its own net gold is never farming.
local function raidNight(character, spent, consumedValue, daysAgo)
  return {
    character = character, startZone = "Molten Core", kind = "raid", net = -spent - consumedValue,
    activeTime = 3 * HOUR, spent = spent, consumedValue = consumedValue, stoppedAt = NOW - daysAgo * DAY,
  }
end

-- `history` with a session of MAIN's that netted nothing 28 days ago, so
-- that the plan's weeks span four whole weeks.
local function fourWeeks(history)
  table.insert(history, 1, farmed(MAIN, "Felwood", 0, HOUR, 28))
  return history
end

-- The first goal listed, 1000 gold for MAIN, who has 640: 360 gold left.
local function planOf(history, options)
  options = options or {}
  local goals, Goals = newGoals({ gold = { [MAIN] = 640 * GOLD, [ALT] = 0 }, history = history })
  goals:add({ name = "Epic riding", target = 1000 * GOLD, allCharacters = options.allCharacters })
  return goals:list()[1], Goals
end

local function zonesOf(farms)
  local list = {}
  for index, farm in ipairs(farms) do
    list[index] = farm.zone
  end
  return list
end

-- The goal planner (#78): hours per farm and weeks while raiding.
describe("the goal planner", function()
  describe("hours per farm", function()
    it("lists the best start zones by net GPH, each with the time it takes to make what is left", function()
      local entry, Goals = planOf({
        farmed(MAIN, "Felwood", 120 * GOLD, 2 * HOUR),
        farmed(MAIN, "Winterspring", 80 * GOLD, 2 * HOUR),
      })

      assert.are.same({ "Felwood", "Winterspring" }, zonesOf(entry.farms))
      assert.are.equal(60 * GOLD, entry.farms[1].netGph)
      assert.are.equal(6 * HOUR, entry.farms[1].seconds)
      assert.are.equal(9 * HOUR, entry.farms[2].seconds)
      assert.are.equal("6h in Felwood (1 session, 2h) or 9h in Winterspring (1 session, 2h)", Goals.farmsText(entry))
      assert.are.equal("6h in Felwood or 9h in Winterspring", Goals.farmsText(entry, true))
    end)

    it("adds up a zone's sessions, net gold over active time", function()
      local entry = planOf({
        farmed(MAIN, "Felwood", 100 * GOLD, HOUR),
        farmed(MAIN, "Felwood", 20 * GOLD, HOUR),
      })

      assert.are.equal(60 * GOLD, entry.farms[1].netGph)
      assert.are.equal(2 * HOUR, entry.farms[1].activeTime)
    end)

    it("lists three zones at most", function()
      local entry, Goals = planOf({
        farmed(MAIN, "Felwood", 60 * GOLD, HOUR),
        farmed(MAIN, "Winterspring", 40 * GOLD, HOUR),
        farmed(MAIN, "Tanaris", 30 * GOLD, HOUR),
        farmed(MAIN, "Azshara", 20 * GOLD, HOUR),
      })

      assert.are.same({ "Felwood", "Winterspring", "Tanaris" }, zonesOf(entry.farms))
      assert.are.equal("6h in Felwood (1 session, 1h), 9h in Winterspring (1 session, 1h) or 12h in Tanaris (1 session,"
        .. " 1h)", Goals.farmsText(entry))
    end)

    it("leaves out sessions stopped more than 30 days ago", function()
      local entry = planOf({
        farmed(MAIN, "Felwood", 600 * GOLD, HOUR, 31),
        farmed(MAIN, "Winterspring", 40 * GOLD, HOUR, 29),
      })

      assert.are.same({ "Winterspring" }, zonesOf(entry.farms))
    end)

    it("leaves out a zone farmed under 30 minutes over the 30 days", function()
      local entry = planOf({
        farmed(MAIN, "Felwood", 300 * GOLD, 29 * 60),
        farmed(MAIN, "Winterspring", 20 * GOLD, 30 * 60),
        farmed(MAIN, "Tanaris", 20 * GOLD, 20 * 60),
        farmed(MAIN, "Tanaris", 20 * GOLD, 10 * 60),
      })

      assert.are.same({ "Tanaris", "Winterspring" }, zonesOf(entry.farms))
    end)

    it("leaves out raid nights, sessions with no net gold or no start zone, and zones that lose gold", function()
      local entry, Goals = planOf({
        raidNight(MAIN, 100 * GOLD, 50 * GOLD, 1),
        { character = MAIN, startZone = "Felwood", activeTime = HOUR, stoppedAt = NOW - HOUR },
        farmed(MAIN, nil, 100 * GOLD, HOUR),
        farmed(MAIN, "Badlands", -10 * GOLD, HOUR),
        farmed(MAIN, "Searing Gorge", 0, HOUR),
      })

      assert.are.same({}, entry.farms)
      assert.are.equal("no zone farmed 30 minutes at a profit in the last 30 days", Goals.farmsText(entry))
    end)

    it("counts the goal's character alone, or every character for a goal of all", function()
      local history = {
        farmed(MAIN, "Felwood", 60 * GOLD, HOUR),
        farmed(ALT, "Winterspring", 90 * GOLD, HOUR),
      }

      assert.are.same({ "Felwood" }, zonesOf(planOf(history).farms))
      assert.are.same({ "Winterspring", "Felwood" }, zonesOf(planOf(history, { allCharacters = true }).farms))
    end)

    it("orders zones of equal net GPH by name", function()
      local entry = planOf({
        farmed(MAIN, "Winterspring", 60 * GOLD, HOUR),
        farmed(MAIN, "Felwood", 60 * GOLD, HOUR),
      })

      assert.are.same({ "Felwood", "Winterspring" }, zonesOf(entry.farms))
    end)

    it("reads sessions stored before net gold was counted, and edited ones, without an error", function()
      local entry = planOf({
        {
          character = MAIN, startZone = "Felwood", activeTime = HOUR, stoppedAt = NOW - HOUR,
          total = GOLD, gph = GOLD,
        },
        { character = MAIN, startZone = "Felwood", net = GOLD, activeTime = HOUR },
      })

      assert.are.same({}, entry.farms)
    end)
  end)

  describe("weeks while raiding", function()
    it("takes what farming makes a week less what raid nights cost a week", function()
      local entry, Goals = planOf(fourWeeks({
        farmed(MAIN, "Felwood", 600 * GOLD, 10 * HOUR, 20),
        farmed(MAIN, "Winterspring", 600 * GOLD, 10 * HOUR, 3),
        raidNight(MAIN, 400 * GOLD, 200 * GOLD, 10),
        raidNight(MAIN, 100 * GOLD, 20 * GOLD, 2),
      }))

      assert.are.equal(300 * GOLD, entry.weekly.farmedPerWeek)
      assert.are.equal(180 * GOLD, entry.weekly.raidCostPerWeek)
      assert.are.equal(2, entry.weekly.raidNights)
      assert.are.equal(3, entry.weekly.weeks)
      assert.are.equal("raids cost you 180g a week · about 3 weeks", Goals.weeksText(entry, goldText))
    end)

    it("has no raid part with no raid nights in the last 28 days", function()
      local entry, Goals = planOf(fourWeeks({
        farmed(MAIN, "Felwood", 1200 * GOLD, 10 * HOUR, 5),
        raidNight(MAIN, 400 * GOLD, 200 * GOLD, 29),
      }))

      assert.is_nil(entry.weekly.raidCostPerWeek)
      assert.are.equal(300 * GOLD, entry.weekly.farmedPerWeek)
      assert.are.equal("you farm 300g a week · about 1 week", Goals.weeksText(entry, goldText))
    end)

    it("says when raids cost more than farming makes", function()
      local entry, Goals = planOf(fourWeeks({
        farmed(MAIN, "Felwood", 480 * GOLD, 10 * HOUR, 5),
        raidNight(MAIN, 600 * GOLD, 120 * GOLD, 4),
      }))

      assert.is_nil(entry.weekly.weeks)
      assert.are.equal("raids cost more than you farm (180g a week against 120g)", Goals.weeksText(entry, goldText))
    end)

    it("reads an amount under 1 gold as it is, equal costs as equal, and a far plan as over 10 years", function()
      local Goals = support.loadCore().Goals
      local function copperText(copper)
        return copper .. "c"
      end
      local function weekly(fields)
        return Goals.weeksText({ weekly = fields }, copperText)
      end

      assert.are.equal("you farm 5000c a week · over 10 years",
        weekly({ farmedPerWeek = 5000, weeks = 1000 }))
      assert.are.equal("raids cost you 5000c a week · about 2 weeks",
        weekly({ farmedPerWeek = 20000, raidCostPerWeek = 5000, weeks = 2 }))
      assert.are.equal("raids cost as much as you farm (1000000c a week)",
        weekly({ farmedPerWeek = 100 * GOLD, raidCostPerWeek = 100 * GOLD }))
      assert.are.equal("raids cost more than you farm (1000000c a week against -5000c)",
        weekly({ farmedPerWeek = -5000, raidCostPerWeek = 100 * GOLD }))
      assert.are.equal("you lost 5000c a week in the last 28 days", weekly({ farmedPerWeek = -5000 }))
    end)

    it("leaves out sessions stopped more than 28 days ago", function()
      local entry = planOf(fourWeeks({
        farmed(MAIN, "Felwood", 4000 * GOLD, 10 * HOUR, 29),
        farmed(MAIN, "Felwood", 400 * GOLD, 10 * HOUR, 27),
      }))

      assert.are.equal(100 * GOLD, entry.weekly.farmedPerWeek)
    end)

    it("says when nothing was farmed", function()
      local entry, Goals = planOf({})

      assert.are.equal(0, entry.weekly.farmedPerWeek)
      assert.is_nil(entry.weekly.weeks)
      assert.are.equal("no net gold farmed in the last 28 days", Goals.weeksText(entry, goldText))
    end)

    it("reads under a week, and rounds weeks to the nearest", function()
      local under, Goals = planOf(fourWeeks({ farmed(MAIN, "Felwood", 4 * 400 * GOLD, 10 * HOUR, 1) }))
      local rounded = planOf(fourWeeks({ farmed(MAIN, "Felwood", 4 * 160 * GOLD, 10 * HOUR, 1) }))

      assert.are.equal("you farm 400g a week · under a week", Goals.weeksText(under, goldText))
      assert.are.equal(2.25, rounded.weekly.weeks)
      assert.are.equal("you farm 160g a week · about 2 weeks", Goals.weeksText(rounded, goldText))
    end)

    it("has no weeks in a new player's first week, and then takes a week's share over the days played", function()
      local yesterday, Goals = planOf({ farmed(MAIN, "Felwood", 300 * GOLD, 2 * HOUR, 6.9) })
      local aWeek = planOf({ farmed(MAIN, "Felwood", 300 * GOLD, 2 * HOUR, 7) })
      local twoWeeks = planOf({
        farmed(MAIN, "Felwood", 300 * GOLD, 2 * HOUR, 14),
        farmed(MAIN, "Felwood", 300 * GOLD, 2 * HOUR, 1),
      })

      assert.is_nil(yesterday.weekly.weeks)
      assert.are.equal("known a week after your first session", Goals.weeksText(yesterday, goldText))
      assert.are.equal("you farm 300g a week · about 1 week", Goals.weeksText(aWeek, goldText))
      assert.are.equal(300 * GOLD, twoWeeks.weekly.farmedPerWeek)
    end)

    it("takes a player back from a break over the whole four weeks", function()
      local entry = planOf({
        farmed(MAIN, "Felwood", 900 * GOLD, 2 * HOUR, 60),
        farmed(MAIN, "Felwood", 400 * GOLD, 2 * HOUR, 8),
      })

      assert.are.equal(100 * GOLD, entry.weekly.farmedPerWeek)
    end)

    it("has no raid part when the raid nights cost nothing", function()
      local entry, Goals = planOf({
        farmed(MAIN, "Felwood", 1200 * GOLD, 10 * HOUR, 28),
        raidNight(MAIN, 0, 0, 3),
      })

      assert.is_nil(entry.weekly.raidCostPerWeek)
      assert.are.equal(1, entry.weekly.raidNights)
      assert.are.equal("you farm 300g a week · about 1 week", Goals.weeksText(entry, goldText))
    end)

    it("counts the goal's character alone, or every character for a goal of all", function()
      local history = fourWeeks({
        farmed(MAIN, "Felwood", 400 * GOLD, 10 * HOUR, 1),
        raidNight(ALT, 400 * GOLD, 0, 1),
      })

      assert.is_nil(planOf(history).weekly.raidCostPerWeek)
      assert.are.equal(100 * GOLD, planOf(history, { allCharacters = true }).weekly.raidCostPerWeek)
    end)
  end)

  it("has no plan for a goal reached", function()
    local goals, Goals = newGoals({
      gold = { [MAIN] = 640 * GOLD },
      history = { farmed(MAIN, "Felwood", 120 * GOLD, 2 * HOUR) },
    })
    goals:add({ name = "Recipe", target = 100 * GOLD })

    local entry = goals:list()[1]

    assert.is_true(entry.reached)
    assert.is_nil(entry.farms)
    assert.is_nil(entry.weekly)
    assert.is_nil(Goals.farmsText(entry))
    assert.is_nil(Goals.weeksText(entry, goldText))
  end)
end)
