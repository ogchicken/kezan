-- Builds a ledger and a money context from the session core with fake
-- ports, the way the ledger and money tests start (ADR 0003).

local tracker = require("spec.support.tracker")

local support = {}

-- Builds a ledger on `savedState`, the table the game keeps as KezanDB;
-- an empty one when left out. Pass one table to two ledgers to see what a
-- later ledger finds.
function support.newLedger(savedState)
  local ns = tracker.loadCore()
  return ns.Ledger.new({ savedState = savedState or {} })
end

-- Builds a money context on `clock`, a fake clock in seconds (fractions
-- allowed, as GetTime() gives them); the clock at 0 when left out. Returns
-- the context and its clock.
function support.newMoneyContext(clock)
  local ns = tracker.loadCore()
  clock = clock or tracker.fakeClock(0)
  return ns.MoneyContext.new({ clock = clock }), clock
end

-- A ledger summary's categories by name, each as { gained, spent, net },
-- for tests about one category rather than the order.
function support.byCategory(summary)
  local categories = {}
  for _, row in ipairs(summary.categories) do
    categories[row.category] = { gained = row.gained, spent = row.spent, net = row.net }
  end
  return categories
end

return support
