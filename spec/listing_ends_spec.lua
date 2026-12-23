-- When a listing has ended (Core/Sales.lua): an end the client gave goes
-- before an earlier look at the owned auctions, a look after the end before
-- both, and a cancelled auction's units are in the mail. No unit is listed
-- and awaiting mail at once, and every view that asks says the same.

local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local ns = trackerSupport.loadCore()
local Reminders, NetWorth = ns.Reminders, ns.NetWorth

local MAIN = "Farmer-Realm"
local SILK_ID, LOTUS_ID = 4306, 13468
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")
local MINUTE, HOUR, DAY = 60, 3600, 86400

local sales, built, ports, postedAt

-- Posts `quantity` silk as auctions with these IDs, each one auction.
local function post(quantity, auctionIDs, extra)
  sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", quantity, 60, extra))
  local posting
  for _, auctionID in ipairs(auctionIDs) do
    posting = sales:auctionCreated(auctionID) or posting
  end
  return posting
end

-- The owned auctions show these auctions of silk up at `at`, { [auctionID]
-- = <seconds left, or false when the client doesn't say> }.
local function seen(at, left)
  ports.clock.set(at)
  local rows = {}
  for auctionID, seconds in pairs(left) do
    table.insert(rows, { auctionID = auctionID, itemID = SILK_ID, active = true, timeLeftSeconds = seconds or nil })
  end
  sales:ownedAuctions(MAIN, rows)
end

-- Units listed and units awaiting mail at `at`, as the Sales section, net
-- worth, the login reminder and the item totals each count them; they must
-- say the same.
local function unitsAt(at)
  ports.clock.set(at)
  local listed, awaiting, auctions = 0, 0, 0
  for _, row in ipairs(sales:openListings(MAIN)) do
    listed = listed + row.quantity
    assert.are_not.equal("ended", Reminders.endsText(row, at))
  end
  for _, row in ipairs(sales:awaitingMail(MAIN)) do
    awaiting, auctions = awaiting + row.quantity, auctions + row.auctions
    assert.is_true(row.endsAt <= at)
  end
  local holding = NetWorth.listingsHolding(sales:openListings(MAIN), sales:awaitingMail(MAIN), {})
  assert.are.equal(listed, holding and holding.items[SILK_ID] or 0)
  local waiting = Reminders.waiting({}, sales:awaitingMail(), {}, at).ended[1]
  assert.are.equal(auctions, waiting and waiting.count or 0)
  local totals = sales:itemTotals(MAIN)[1]
  assert.are.same({ listed + awaiting, awaiting }, { totals.open, totals.awaiting })
  return { listed, awaiting }
end

describe("a listing's end", function()
  before_each(function()
    sales, built, ports = support.newSales()
    postedAt = ports.clock.now()
  end)

  it("the client gave goes before a look at the auctions before it", function()
    post(20, { 7001 })
    seen(postedAt + 8 * HOUR - 10 * MINUTE, { [7001] = 10 * MINUTE })
    assert.are.same({ 20, 0 }, unitsAt(postedAt + 8 * HOUR - 1))
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR))
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR + 10 * MINUTE))
  end)

  it("worked out from the duration goes before such a look too", function()
    post(20, { 7001 })
    seen(postedAt + 8 * HOUR - 10 * MINUTE, { [7001] = false })
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR + 10 * MINUTE))
  end)

  it("stays the one the client gave when a later look gives none", function()
    post(20, { 7001 })
    seen(postedAt + HOUR, { [7001] = 2 * HOUR })
    seen(postedAt + 3 * HOUR - 10 * MINUTE, { [7001] = false })
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 3 * HOUR + 1))
  end)

  it("isn't known once a look shows it up after its end, given or worked out: up for an hour more", function()
    for _, given in ipairs({ 2 * HOUR, false }) do
      sales, built, ports = support.newSales()
      postedAt = ports.clock.now()
      post(20, { 7001 })
      seen(postedAt + HOUR, { [7001] = given })
      local ends = postedAt + (given and 3 or 8) * HOUR
      seen(ends + 10 * MINUTE, { [7001] = false })
      assert.are.same({ 20, 0 }, unitsAt(ends + 69 * MINUTE))
      assert.are.equal("—", Reminders.endsText(sales:openListings(MAIN)[1], ports.clock.now()))
      assert.are.same({ 0, 20 }, unitsAt(ends + 70 * MINUTE))
      assert.is_true(sales:awaitingMail(MAIN)[1].endIsUnknown)
    end
  end)

  it("moves when a look after it gives a new one", function()
    post(20, { 7001 })
    seen(postedAt + HOUR, { [7001] = 2 * HOUR })
    seen(postedAt + 4 * HOUR, { [7001] = 3 * HOUR })
    assert.are.same({ 20, 0 }, unitsAt(postedAt + 7 * HOUR - 1))
    assert.are.equal("in 1m", Reminders.endsText(sales:openListings(MAIN)[1], ports.clock.now()))
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 7 * HOUR))
  end)

  it("is not passed by a look a few seconds around it", function()
    post(20, { 7001 })
    seen(postedAt + 8 * HOUR - 3, { [7001] = 0 })
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR))
    seen(postedAt + 8 * HOUR + 4, { [7001] = false })
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR + 5))
  end)

  it("is the last one of a posting of several auctions, with those that give none beside them", function()
    post(20, { 7001, 7002 }, { auctions = 2 })
    seen(postedAt + 7 * HOUR, { [7001] = 30 * MINUTE, [7002] = HOUR })
    assert.are.same({ 20, 0 }, unitsAt(postedAt + 8 * HOUR - 1))
    seen(postedAt + 8 * HOUR - 1, { [7001] = false, [7002] = 1 })
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR))
  end)

  it("of a posting with no auction ID is never another auction's", function()
    local first = post(20, { 7001 })
    first.auctionIDs = nil
    ports.clock.set(postedAt + 6 * HOUR)
    post(5, { 7002 })
    -- Only the second is up, known by its ID.
    seen(postedAt + 7 * HOUR, { [7002] = 7 * HOUR })
    assert.is_nil(first.seenListedAt)
    -- An auction nothing knows, that ends after the first can.
    seen(postedAt + 7 * HOUR, { [7002] = 7 * HOUR, [7009] = 4 * HOUR })
    assert.is_nil(first.seenListedAt)
    seen(postedAt + 7 * HOUR, { [7002] = 7 * HOUR, [7001] = HOUR, [7009] = 4 * HOUR })
    assert.are.equal(postedAt + 8 * HOUR, first.endsAt)
    assert.are.same({ 5, 20 }, unitsAt(postedAt + 8 * HOUR))
  end)

  it("leaves an expiry to the posting that has ended, not one still up after its end", function()
    local up, over = post(20, { 7001 }), post(20, { 7002 })
    seen(postedAt + 8 * HOUR + 10 * MINUTE, { [7001] = false })
    sales:mailTaken(MAIN, { kind = "expired", name = "Silk Cloth", itemID = SILK_ID, link = SILK,
      quantity = 20, signature = "a", inInbox = 1, mailUnits = 20 })
    sales:inboxChanged(function() return 0 end)
    assert.are.same({ 0, 20 }, { up.expired, over.expired })
  end)

  it("is told by a session's figures as by the Sales section", function()
    support.lootSession(built, ports.clock, postedAt, SILK, 30)
    postedAt = ports.clock.now()
    post(10, { 7001 }, { duration = 1 })
    post(20, { 7002 })
    ports.clock.set(postedAt + 3 * HOUR)
    local detail = built:sessionDetail(built:history()[1].key)
    local figures = sales:sessionFigures(MAIN, detail.id, detail.items)
    assert.are.same({ 30, 10 }, { figures.open, figures.awaiting })
    assert.are.same({ 30, 10 }, { figures.items[SILK_ID].open, figures.items[SILK_ID].awaiting })
  end)
end)

describe("a cancelled auction", function()
  before_each(function()
    sales, built, ports = support.newSales()
    postedAt = ports.clock.now()
  end)

  it("is no listing any more, and awaits its mail from when it was cancelled", function()
    post(20, { 7001, 7002 }, { auctions = 2 })
    ports.clock.set(postedAt + HOUR)
    sales:auctionCancelled(7002)
    assert.are.same({ 10, 10 }, unitsAt(postedAt + HOUR))
    assert.are.equal(postedAt + HOUR, sales:awaitingMail(MAIN)[1].endsAt)

    local state = {}
    Reminders.lookedAt(state, MAIN, {}, postedAt + 2 * HOUR, postedAt + 2 * HOUR)
    assert.are.equal(0, #Reminders.waiting(state, sales:awaitingMail(), {}, postedAt + 3 * HOUR).ended)
    -- The other ends, and the two are one posting's.
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 8 * HOUR))
  end)

  it("saved with only the time of the cancel is told the same", function()
    local posting = post(20, { 7001 })
    posting.cancelAskedAt = postedAt + HOUR
    assert.are.same({ 0, 20 }, unitsAt(postedAt + 2 * HOUR))
    assert.are.equal(postedAt + HOUR, sales:awaitingMail(MAIN)[1].endsAt)
  end)

  it("the auction house still shows later was not cancelled", function()
    post(20, { 7001 })
    ports.clock.set(postedAt + HOUR)
    sales:auctionCancelled(7001)
    -- The list as it was, before the cancel went through.
    seen(postedAt + HOUR + 1, { [7001] = 7 * HOUR })
    assert.are.same({ 0, 20 }, unitsAt(postedAt + HOUR + 1))
    seen(postedAt + HOUR + 5 * MINUTE, { [7001] = 7 * HOUR - 5 * MINUTE })
    assert.are.same({ 20, 0 }, unitsAt(postedAt + HOUR + 5 * MINUTE))
  end)

  it("of a few in one posting stays cancelled while the others are up", function()
    post(30, { 7001, 7002, 7003 }, { auctions = 3 })
    ports.clock.set(postedAt + HOUR)
    sales:auctionCancelled(7002)
    seen(postedAt + 2 * HOUR, { [7001] = 6 * HOUR, [7003] = 6 * HOUR })
    assert.are.same({ 20, 10 }, unitsAt(postedAt + 2 * HOUR))
  end)

  it("is the last a sale in the mail comes off in net worth", function()
    post(20, { 7001 })
    post(20, { 7002 })
    sales:auctionCancelled(7001)
    local function listed(units, bid)
      local holding = NetWorth.listingsHolding(sales:openListings(MAIN), sales:awaitingMail(MAIN),
        { { name = "Silk Cloth", units = units, bid = bid } })
      return holding and holding.items[SILK_ID] or 0
    end
    assert.are.same({ 0, 15 }, { listed(20, 1200), listed(5, 300) })
  end)
end)

describe("listings over many evenings", function()
  -- Postings of known truth, looked at, cancelled and ended at random, the
  -- client giving an end or not: each unit is listed or awaits mail as the
  -- auction house has it.
  it("add up at every step", function()
    local state = 8
    local function roll(n)
      state = (state * 16807) % 2147483647
      return state % n + 1
    end
    for _ = 1, 40 do
      sales, built, ports = support.newSales()
      local now, auctions, nextID = ports.clock.now(), {}, 7000
      for _ = 1, 25 do
        now = now + roll(3 * HOUR)
        ports.clock.set(now)
        local what = roll(4)
        if what == 1 then
          nextID = nextID + 1
          local duration = roll(3)
          post(10, { nextID }, { duration = duration })
          auctions[nextID] = now + ({ 2, 8, 24 })[duration] * HOUR
        elseif what == 2 then
          local left = {}
          for auctionID, ends in pairs(auctions) do
            if now < ends then
              left[auctionID] = roll(2) == 1 and ends - now
            end
          end
          seen(now, left)
        elseif what == 3 and next(auctions) then
          local auctionID = next(auctions)
          if now < auctions[auctionID] then
            sales:auctionCancelled(auctionID)
            auctions[auctionID] = now
          end
        end
        local listed, awaiting = 0, 0
        for _, ends in pairs(auctions) do
          if now < ends then
            listed = listed + 10
          else
            awaiting = awaiting + 10
          end
        end
        if next(auctions) then
          local holding = NetWorth.listingsHolding(sales:openListings(MAIN), sales:awaitingMail(MAIN), {})
          local waits = 0
          for _, row in ipairs(sales:awaitingMail(MAIN)) do
            waits = waits + row.quantity
          end
          assert.are.same({ listed, awaiting }, { holding and holding.items[SILK_ID] or 0, waits })
        end
      end
    end
  end)
end)

describe("two items of one name", function()
  local A, B = 9001, 9002

  before_each(function()
    sales, built, ports = support.newSales()
  end)

  local function postItem(itemID, quantity, price, extra)
    return support.postNow(sales, support.post(MAIN, itemID, "Band of Fire", quantity, price, extra))
  end

  local function sell(quantity, bid)
    support.collect(sales, MAIN, support.saleMail("Band of Fire", quantity, bid, { consignment = 0 }))
  end

  -- What the item page says of an item: { posted, sold, received } a row.
  local function page(itemID)
    local list = {}
    for _, row in ipairs(ns.ItemPage.sold(sales:itemTotalsByID(), itemID)) do
      table.insert(list, { row.posted, row.sold, row.received, row.itemIDs and "either" or nil })
    end
    return list
  end

  local function prune()
    ports.clock.set(ports.clock.now() + 91 * DAY)
    sales:prune()
  end

  it("have a page each, before and after pruning, and one row in the Sales section", function()
    postItem(A, 4, 125)
    postItem(B, 6, 460)
    sell(6, 2760)
    for _ = 1, 2 do
      assert.are.same({ { 4, 0, 0 } }, page(A))
      assert.are.same({ { 6, 6, 2760 } }, page(B))
      assert.are.equal(1, #sales:itemTotals())
      assert.are.same({ 10, 6 }, { sales:itemTotals()[1].posted, sales:itemTotals()[1].sold })
      prune()
    end
    -- Posted again after pruning.
    postItem(A, 2, 125)
    assert.are.same({ { 6, 0, 0 } }, page(A))
    assert.are.equal(12, sales:itemTotals()[1].posted)
  end)

  it("have what was kept by name alone in a row of its own, on both pages and counted once", function()
    postItem(A, 4, 125)
    postItem(B, 6, 460)
    sell(6, 2760)
    prune()
    -- As an older version folds them.
    ports.savedState.sales.archive.itemsByID = nil
    assert.are.same({ { 10, 6, 2760 } }, page(A))
    postItem(B, 3, 460)
    assert.are.same({ { 3, 0, 0 }, { 10, 6, 2760, "either" } }, { page(B)[2], page(B)[1] })
    assert.are.same({ { 10, 6, 2760, "either" } }, page(A))
    local posted = 0
    for _, row in ipairs(sales:itemTotalsByID()) do
      posted = posted + row.posted
    end
    assert.are.equal(13, posted)
  end)

  it("lose nothing when an older version folds postings in between", function()
    postItem(A, 4, 125)
    prune()
    postItem(A, 5, 125)
    local byID = ports.savedState.sales.archive.itemsByID
    ports.savedState.sales.archive.itemsByID = nil
    prune()
    ports.savedState.sales.archive.itemsByID = byID
    assert.are.same({ { 9, 0, 0 } }, page(A))
    assert.are.equal(9, sales:itemTotals()[1].posted)
  end)

  it("have a realised rule offered by what the row's own item sold for", function()
    postItem(A, 5, 50, { estimate = 100, baseEstimate = 100 })
    postItem(B, 5, 100, { estimate = 100, baseEstimate = 100 })
    sell(5, 250)
    sell(5, 500)
    for _ = 1, 2 do
      local row = sales:itemTotals()[1]
      assert.are.same({ A, 10, 75 }, { row.itemID, row.sold, row.realisedUnit })
      assert.are.equal(50, ns.ItemRules.realisedPercent(row))
      prune()
    end
    -- Whose the units kept by name alone were isn't known: no offer.
    ports.savedState.sales.archive.itemsByID = nil
    postItem(B, 1, 100)
    assert.is_nil(ns.ItemRules.realisedPercent(sales:itemTotals()[1]))
  end)

  it("give one item's figures exactly as the Sales section's while no other has its name", function()
    postItem(A, 5, 50, { estimate = 100, baseEstimate = 90 })
    sell(3, 150)
    support.postNow(sales, support.post(MAIN, LOTUS_ID, "Black Lotus", 1, 90000))
    for _ = 1, 2 do
      assert.are.same(sales:itemTotals(), sales:itemTotalsByID())
      prune()
    end
    ports.savedState.sales.archive.itemsByID = nil
    assert.are.same(sales:itemTotals(), sales:itemTotalsByID())
  end)
end)
