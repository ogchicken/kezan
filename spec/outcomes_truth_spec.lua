-- What became of the loot against what really happened: random play with
-- one item, looted over several sessions, sold to a merchant, bought back,
-- traded, mailed and mailed back, destroyed, used, posted, sold, expired
-- and posted again, crafted with (which Kezan can't see), over reloads and
-- months. After every step each session's parts must add up to what it
-- looted, none below 0, and all sessions together must never say more of a
-- part than really happened; with no items owned before and one posting
-- up at a time, they must say exactly that, until units come back where Kezan
-- didn't see it: those stay lost track of, whatever becomes of them.
local support = require("spec.support.outcomes")
local salesSupport = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN, ALT = "Farmer-Realm", "Banker-Realm"
local CLAM_ID, NAME = 5523, "Small Barnacled Clam"
local CLAM = trackerSupport.itemLink(CLAM_ID, NAME)
local SEEDS, STEPS = 200, 60
local DAY = 86400
local LEAVING = { "traded", "sent", "destroyed", "used", "disenchanted" }

-- The world as it really is: units in the bags, in the bank, with the
-- alt, sold and so on, and the auctions up.
local function newTruth(mode)
  local truth = {
    bags = 0, bank = 0, alt = 0, mailedEver = 0, sold = 0, vendored = 0, gone = 0, received = 0, paid = 0,
    auctions = {}, stacks = {}, price = 10, sessions = 0,
  }
  for _, kind in ipairs(LEAVING) do
    truth[kind] = 0
  end
  if mode ~= "looted only" then
    truth.bags = math.random(0, 15)
  end
  return truth
end

local function listed(truth)
  local units = 0
  for _, auction in ipairs(truth.auctions) do
    units = units + auction.units
  end
  return units
end

local function some(units)
  return math.random(1, units)
end

local steps = {}

function steps.loot(world, truth)
  if not world.tracker:currentSession() then
    world.tracker:start("Westfall")
    truth.sessions = truth.sessions + 1
  end
  local units = some(12)
  world.tracker:chatLine("loot", units == 1 and "You receive loot: " .. CLAM
    or ("You receive loot: %sx%d"):format(CLAM, units))
  truth.bags = truth.bags + units
end

function steps.stop(world)
  if world.tracker:currentSession() then
    world.tracker:stop()
  end
end

function steps.vendor(world, truth)
  if truth.bags > 0 then
    local units = some(truth.bags)
    local copper = units * 7
    world.outcomes:left({ kind = "vendored", character = MAIN, itemID = CLAM_ID, units = units, copper = copper })
    truth.bags, truth.vendored, truth.paid = truth.bags - units, truth.vendored + units, truth.paid + copper
    table.insert(truth.stacks, { units = units, at = world.clock.now() })
  end
end

function steps.buyBack(world, truth)
  local index = #truth.stacks > 0 and math.random(1, #truth.stacks)
  local stack = index and table.remove(truth.stacks, index)
  if stack and world.clock.now() - stack.at < DAY then
    world.outcomes:boughtBack(MAIN, CLAM_ID, stack.units)
    truth.bags, truth.vendored = truth.bags + stack.units, truth.vendored - stack.units
    truth.paid = truth.paid - stack.units * 7
  end
end

function steps.leave(world, truth)
  if truth.bags > 0 then
    local kind, units = LEAVING[math.random(#LEAVING)], some(truth.bags)
    world.outcomes:left({ kind = kind, character = MAIN, itemID = CLAM_ID, units = units })
    truth.bags, truth[kind] = truth.bags - units, truth[kind] + units
  end
end

function steps.mail(world, truth)
  if truth.bags > 0 then
    local units = some(truth.bags)
    world.outcomes:left({ kind = "mailed", character = MAIN, itemID = CLAM_ID, units = units, to = ALT })
    truth.bags, truth.alt, truth.mailedEver = truth.bags - units, truth.alt + units, truth.mailedEver + units
  end
end

function steps.mailBack(_, truth)
  if truth.alt > 0 then
    local units = some(truth.alt)
    truth.bags, truth.alt = truth.bags + units, truth.alt - units
  end
end

function steps.toBank(_, truth)
  truth.bags, truth.bank = truth.bank, truth.bags
end

function steps.craft(_, truth)
  if truth.bags > 0 then
    local units = some(truth.bags)
    truth.bags, truth.gone = truth.bags - units, truth.gone + units
  end
end

function steps.post(world, truth, mode)
  if truth.bags > 0 and (mode ~= "looted only" or #truth.auctions == 0) then
    local units = some(truth.bags)
    truth.price = truth.price + 10
    salesSupport.postNow(world.sales, salesSupport.post(MAIN, CLAM_ID, NAME, units, truth.price))
    truth.bags = truth.bags - units
    local endsAt = world.clock.now() + DAY
    table.insert(truth.auctions, { units = units, price = truth.price, endsAt = endsAt })
  end
end

function steps.sell(world, truth)
  if #truth.auctions > 0 then
    local index = math.random(#truth.auctions)
    local auction = truth.auctions[index]
    local units = some(auction.units)
    local mail = salesSupport.saleMail(NAME, units, units * auction.price)
    salesSupport.collect(world.sales, MAIN, mail)
    truth.sold, auction.units = truth.sold + units, auction.units - units
    truth.received = truth.received + mail.bid - mail.consignment
    if auction.units == 0 then
      table.remove(truth.auctions, index)
    end
  end
end

function steps.comeBack(world, truth)
  if #truth.auctions > 0 then
    local auction = table.remove(truth.auctions, math.random(#truth.auctions))
    truth.mails = (truth.mails or 0) + 1
    world.sales:mailTaken(MAIN, {
      kind = world.clock.now() > auction.endsAt and "expired" or "cancelled",
      name = NAME, itemID = CLAM_ID, link = CLAM,
      quantity = auction.units, signature = "mail " .. truth.mails, inInbox = 1, mailUnits = auction.units,
    })
    world.sales:inboxChanged(function() return 0 end)
    truth.bags = truth.bags + auction.units
  end
end

-- Every auction is over, their mail, money or units, was taken where Kezan
-- didn't see it, and then the whole inbox shows none.
function steps.unseen(world, truth)
  if #truth.auctions > 0 and math.random() < 0.5 then
    for _, auction in ipairs(truth.auctions) do
      local into = math.random() < 0.5 and "gone" or "bags"
      truth[into] = truth[into] + auction.units
      truth.cameBackUnseen = truth.cameBackUnseen or into == "bags"
    end
    truth.auctions = {}
    world.clock.set(world.clock.now() + 2 * DAY)
    world.sales:inboxSeen(MAIN, {}, false)
  end
end

-- A clam opened: the running session has it taken off its loot when it
-- holds one, whether the bags or the loot window told of it first.
function steps.open(world, truth, mode)
  if mode ~= "opened" or truth.bags == 0 then
    return
  end
  local use = { kind = "used", character = MAIN, itemID = CLAM_ID, units = 1 }
  truth.bags = truth.bags - 1
  local bagsFirst = math.random() < 0.5
  if bagsFirst then
    world.outcomes:left(use)
  end
  local takenOff = world.tracker:lootWindowOpened(CLAM_ID)
  world.tracker:lootWindowClosed()
  if not takenOff then
    truth.used = truth.used + 1
    if not bagsFirst then
      world.outcomes:left(use)
    end
  elseif bagsFirst then
    world.outcomes:takenOff(MAIN, CLAM_ID)
  end
end

-- Months later: auctions still up are lost track of, and what is old folds.
function steps.months(world, truth)
  if math.random() < 0.3 then
    world.clock.set(world.clock.now() + 91 * DAY)
    world.sales:prune()
    world.outcomes:prune()
    truth.gone = truth.gone + listed(truth)
    truth.auctions, truth.stacks = {}, {}
  end
end

local NAMES = {}
for name in pairs(steps) do
  table.insert(NAMES, name)
end
table.sort(NAMES)

local function sessionDetails(world)
  local details = {}
  for _, stored in ipairs(world.ports.savedState.history) do
    table.insert(details, world.tracker:sessionDetail(world.ns.StoredSession.key(stored)))
  end
  table.insert(details, (world.tracker:currentDetail()))
  return details
end

-- What is wrong with the figures of every session now, or nil.
local function check(world, truth, mode)
  support.bags(world, MAIN, { [CLAM_ID] = truth.bags })
  support.bags(world, MAIN, { [CLAM_ID] = truth.bank }, "bank")
  local totals = { soldCopper = 0, vendoredCopper = 0, looted = 0 }
  local taken = world.sales:unitsTaken(CLAM_ID)[CLAM_ID] or {}
  local gone = world.outcomes:unitsGone(CLAM_ID)
  for _, detail in ipairs(sessionDetails(world)) do
    local figures = support.figures(world, detail)
    if figures then
      local sum = 0
      for name, units in pairs(figures.parts) do
        if units < 0 then
          return ("%s is %d"):format(name, units)
        end
        sum = sum + units
        totals[name] = (totals[name] or 0) + units
      end
      local looted = detail.items[1].quantity
      if sum ~= looted or figures.looted ~= looted then
        return ("%d looted, %d told of"):format(looted, sum)
      end
      local key = world.ns.Sales.sessionKey(detail.character, detail.startedAt)
      if mode ~= "opened" and (taken[key] or 0) + (gone[key] or 0) > looted then
        return ("%d looted, %d taken and %d gone"):format(looted, taken[key] or 0, gone[key] or 0)
      end
      for _, field in ipairs({ "soldCopper", "vendoredCopper", "looted" }) do
        totals[field] = totals[field] + figures[field]
      end
    end
  end
  if totals.looted == 0 then
    return nil
  end
  local real = {
    sold = truth.sold, listed = listed(truth), vendored = truth.vendored, mailed = truth.mailedEver,
    held = truth.bags + truth.bank, soldCopper = truth.received, vendoredCopper = truth.paid,
  }
  for _, kind in ipairs(LEAVING) do
    real[kind] = truth[kind]
  end
  for name, units in pairs(real) do
    if totals[name] > units then
      return ("%s says %d of %d"):format(name, totals[name], units)
    end
    if mode == "looted only" and not truth.cameBackUnseen and name ~= "mailed" and name ~= "held"
      and totals[name] ~= units then
      return ("%s says %d, not %d"):format(name, totals[name], units)
    end
  end
  -- Units mailed back count as mailed until they are posted, sold or used.
  if mode == "looted only" and not truth.cameBackUnseen then
    local rest = truth.alt + truth.bags + truth.bank + truth.gone
    if totals.mailed + totals.held + totals.unaccounted ~= rest then
      return ("%d held, mailed or unaccounted, not %d"):format(
        totals.mailed + totals.held + totals.unaccounted, rest)
    end
  end
  return nil
end

-- Runs one seed; returns nil when every step reads true, else what went
-- wrong and at which step.
local function run(seed, mode)
  math.randomseed(seed)
  local world, truth = support.new(), newTruth(mode)
  local done = {}
  for number = 1, STEPS do
    world.clock.set(world.clock.now() + math.random(60, 1200))
    if math.random() < 0.05 then
      world = support.new({ savedState = world.ports.savedState, clock = world.clock })
    end
    local name = NAMES[math.random(#NAMES)]
    steps[name](world, truth, mode)
    table.insert(done, name)
    local failure = check(world, truth, mode)
    if failure then
      return ("seed %d, step %d (%s): %s"):format(seed, number, table.concat(done, " ", math.max(1, number - 9)),
        failure)
    end
  end
  return nil
end

describe("what became of the loot against what really happened", function()
  for _, mode in ipairs({ "looted only", "owned before", "opened" }) do
    it("adds up after every step, with " .. mode, function()
      local wrong = {}
      for seed = 1, SEEDS do
        local failure = run(seed, mode)
        if failure then
          table.insert(wrong, failure)
        end
      end
      assert.are.same({}, wrong)
    end)
  end
end)
