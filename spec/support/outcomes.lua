-- Builds the record of what became of the loot (Core/Outcomes.lua) beside
-- the sales and a tracker, on one saved state and one clock, each asking
-- the other for its half of the tally, the way the in-game layer does.

local trackerSupport = require("spec.support.tracker")

local support = {}

local core = trackerSupport.loadCore()

-- `ports` are the tracker's (spec/support/tracker.lua); the clock is at
-- 1,000,000 when left out. The core is loaded once and shared by every
-- world, since its files keep no state. Returns { outcomes, sales, tracker, ports,
-- clock, ns, netWorth }.
function support.new(ports)
  ports = ports or {}
  ports.core = core
  ports.clock = ports.clock or trackerSupport.fakeClock(1000000)
  ports.savedState = ports.savedState or {}
  local tracker, built = trackerSupport.newTracker(ports)
  local ns = core
  local world = { tracker = tracker, ports = built, clock = built.clock, ns = ns }
  local function sessions(character, itemID)
    return tracker:sessionsThatLooted(character, itemID)
  end
  world.sales = ns.Sales.new({
    savedState = built.savedState,
    clock = built.clock,
    sessions = sessions,
    gone = function(itemID)
      return world.outcomes:unitsGone(itemID)
    end,
    comeBack = function(key, itemID, units)
      return world.outcomes:comeBack(key, itemID, units)
    end,
  })
  world.outcomes = ns.Outcomes.new({
    savedState = built.savedState,
    clock = built.clock,
    sessions = sessions,
    taken = function(itemID)
      return world.sales:unitsTaken(itemID)
    end,
  })
  world.netWorth = ns.NetWorth.new({ savedState = built.savedState })
  return world
end

-- What became of a session's loot, from its detail, the way the in-game
-- layer asks: the sales' figures and what the character holds beside it.
function support.figures(world, detail)
  local character, startedAt = detail.character, detail.startedAt
  return world.outcomes:sessionFigures({
    character = character,
    startedAt = startedAt,
    current = detail.current,
    items = detail.items,
    sales = world.sales:sessionFigures(character, startedAt, detail.items, detail.stopValues, detail.repricedAt),
    held = world.netWorth:held(character),
  })
end

-- Notes what the character's bags hold, { [itemID] = <units> }.
function support.bags(world, character, items, group)
  world.netWorth:seen(character, group or "bags", { items = items, bound = {} }, world.clock.now())
end

return support
