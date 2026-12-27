-- Session core (ADR 0003): the purchases a session keeps apart. Its merchant
-- spending is one sum; the largest purchases in it are also kept one by one,
-- so that the player can leave one out of the session's costs: a mount or a
-- recipe bought on the way is no cost of the farm. Internal to the session
-- core; only the tracker and the stored sessions call it.
--
-- A session, current or stored, has
--   purchases = { { copper, itemID, at, run, leftOut }, ... }, optional:
--     copper   what was paid,
--     itemID   the item, or nil when it isn't known,
--     at       the active time it was bought at, in seconds,
--     run      the index of the dungeon run it was bought in, or nil,
--     leftOut  true once the player left it out.
-- A purchase left out is in none of the session's spending: not in
-- session.spending, its run's or its chart's. So every figure that reads
-- the spending follows, and putting it back adds it again. Units of it used in
-- the session still count 0 (session.bought in Core/Tracker.lua): which units
-- were whose purchase isn't kept, and their detail says that one was left out.
-- Sessions stored
-- before purchases were kept apart have none, and nothing to leave out.

local _, ns = ...

local Purchases = {}

local CATEGORY = "merchant"

-- How many a session keeps, those left out not counted, and the least one
-- worth keeping, in copper: a farm's bread and water aren't chosen one by
-- one.
Purchases.KEPT = 8
Purchases.MIN_COPPER = 100

-- Adds `copper`, negative to take it off, to what a session and one of its
-- runs spent on purchases.
local function addSpending(session, run, copper)
  local record = run and session.runs and session.runs[run]
  for _, spending in ipairs({ session.spending or false, record and record.spending or false }) do
    if spending then
      local sum = (spending[CATEGORY] or 0) + copper
      spending[CATEGORY] = sum > 0 and sum or nil
    end
  end
end

-- Takes the smallest purchase out of a list that is too long.
local function trim(purchases)
  local counted, smallest = 0, nil
  for index, purchase in ipairs(purchases) do
    if not purchase.leftOut then
      counted = counted + 1
      if not smallest or purchase.copper < purchases[smallest].copper then
        smallest = index
      end
    end
  end
  if counted > Purchases.KEPT then
    table.remove(purchases, smallest)
  end
end

-- Keeps a purchase the session's spending has just counted: `copper` for the
-- item with this ID, nil when unknown, at active time `seconds`, in the run
-- with this index or in none. More of an item already kept adds to it.
function Purchases.add(session, itemID, copper, seconds, run)
  session.purchases = session.purchases or {}
  for _, purchase in ipairs(session.purchases) do
    if itemID and purchase.itemID == itemID and purchase.run == run and not purchase.leftOut then
      purchase.copper = purchase.copper + copper
      return
    end
  end
  if copper < Purchases.MIN_COPPER then
    return
  end
  table.insert(session.purchases, { copper = copper, itemID = itemID, at = seconds, run = run })
  trim(session.purchases)
end

-- Leaves a purchase out of the session's costs, or puts it back. `listed`:
-- the purchase as Purchases.list gave it, which may be a while ago. Returns
-- the session's own, or nil when it has none such or it already is as asked.
function Purchases.leaveOut(session, listed, isLeftOut)
  for _, purchase in ipairs(session.purchases or {}) do
    if purchase.at == listed.at and purchase.itemID == listed.itemID and (purchase.leftOut or false) ~= isLeftOut
      -- Two of an unknown item in one second are told apart by what they cost.
      and (listed.itemID or purchase.copper == listed.copper) then
      purchase.leftOut = isLeftOut or nil
      addSpending(session, purchase.run, isLeftOut and -purchase.copper or purchase.copper)
      return purchase
    end
  end
  return nil
end

-- The merchant gave back `copper` for an item the session bought: it comes
-- off that purchase and the session's spending. Returns the purchase as it
-- was counted, { copper, at }, or nil when the session holds no such
-- purchase, whose money is then none of its costs. One left out of the costs
-- is taken only when there is no other.
function Purchases.refund(session, itemID, copper)
  local place
  for index, purchase in ipairs(session.purchases or {}) do
    if itemID and purchase.itemID == itemID and purchase.copper >= copper
      and (not place or session.purchases[place].leftOut and not purchase.leftOut) then
      place = index
    end
  end
  if not place then
    return nil
  end
  local purchase = session.purchases[place]
  purchase.copper = purchase.copper - copper
  if purchase.copper == 0 then
    table.remove(session.purchases, place)
  end
  if purchase.leftOut then
    return nil
  end
  addSpending(session, purchase.run, -copper)
  return { copper = copper, at = purchase.at }
end

function Purchases.copy(purchases)
  if not purchases or #purchases == 0 then
    return nil
  end
  local copy = {}
  for index, purchase in ipairs(purchases) do
    copy[index] = {
      copper = purchase.copper, itemID = purchase.itemID, at = purchase.at, run = purchase.run,
      leftOut = purchase.leftOut,
    }
  end
  return copy
end

-- A session's purchases for its detail, copies, the largest first. Empty
-- when it has none.
function Purchases.list(session)
  local list = Purchases.copy(session.purchases) or {}
  table.sort(list, function(a, b)
    if a.copper ~= b.copper then
      return a.copper > b.copper
    end
    return a.at < b.at
  end)
  return list
end

-- Whether a purchase of the item with this ID was left out of a session's costs.
function Purchases.isAnyLeftOut(session, itemID)
  for _, purchase in ipairs(session.purchases or {}) do
    if itemID and purchase.itemID == itemID and purchase.leftOut then
      return true
    end
  end
  return false
end

ns.Purchases = Purchases
