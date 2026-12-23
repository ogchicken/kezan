-- Builds the sales record (Core/Sales.lua) beside a tracker, on one saved
-- state and one clock, the way the in-game layer does, so that postings
-- tie to the tracker's sessions (ADR 0003, ADR 0007).

local tracker = require("spec.support.tracker")

local support = {}

-- Builds a tracker and the sales record over it. `ports` are the
-- tracker's (spec/support/tracker.lua); the clock is wall-clock seconds,
-- at 1,000,000 when left out, so that times are plausible. Returns the
-- sales record, the tracker and the tracker's ports.
function support.newSales(ports)
  ports = ports or {}
  ports.clock = ports.clock or tracker.fakeClock(1000000)
  ports.savedState = ports.savedState or {}
  local built, builtPorts = tracker.newTracker(ports)
  local ns = tracker.loadCore()
  local sales = ns.Sales.new({
    savedState = builtPorts.savedState,
    clock = builtPorts.clock,
    sessions = function(character, itemID)
      return built:sessionsThatLooted(character, itemID)
    end,
  })
  return sales, built, builtPorts
end

-- The sales record over the same saved state after a login or a reload.
function support.reload(sales)
  return tracker.loadCore().Sales.new(sales.ports)
end

-- Sales.postedUnits, for tests of what a post call makes.
function support.postedUnits(call)
  return tracker.loadCore().Sales.postedUnits(call)
end

-- Runs a session from `at` to `at + 600` that loots `quantity` of the item
-- with this link, in one drop.
function support.lootSession(built, clock, at, link, quantity)
  clock.set(at)
  built:start("Elwynn Forest")
  if quantity == 1 then
    built:chatLine("loot", "You receive loot: " .. link)
  else
    built:chatLine("loot", ("You receive loot: %sx%d"):format(link, quantity))
  end
  clock.set(at + 600)
  built:stop()
end

-- A post of `quantity` units of an item at `unitPrice` copper each by
-- `character`, as the in-game layer reads it from a commodity post.
function support.post(character, itemID, name, quantity, unitPrice, extra)
  local post = {
    character = character,
    itemID = itemID,
    link = tracker.itemLink(itemID, name),
    name = name,
    quantity = quantity,
    unitPrice = unitPrice,
    duration = 2,
  }
  for field, value in pairs(extra or {}) do
    post[field] = value
  end
  return post
end

-- Posts and confirms at once, with an auction created, and returns the
-- posting kept.
function support.postNow(sales, post)
  sales:postStarted(post)
  return sales:auctionCreated(nil)
end

-- A seller's invoice for `quantity` units sold for `bid` copper, with the
-- deposit back and a 5% AH cut, as a mail taken.
function support.saleMail(name, quantity, bid, extra)
  local mail = {
    kind = "sold",
    name = name,
    quantity = quantity,
    bid = bid,
    buyout = bid,
    deposit = 0,
    consignment = math.floor(bid * 0.05),
  }
  for field, value in pairs(extra or {}) do
    mail[field] = value
  end
  mail.money = mail.money or (mail.bid + mail.deposit - mail.consignment)
  return mail
end

-- Takes a sale's money and has it arrive: the sale it recorded.
function support.collect(sales, character, mail)
  sales:mailTaken(character, mail)
  return sales:moneyChanged(character, mail.money, "auction")
end

return support
