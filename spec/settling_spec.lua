-- Which posting an auction house mail is of, and what its units are until it
-- is taken (Core/Settling.lua, ADR 0007): a cancel seen is not undone by time
-- or by a sale, and a wrong guess is put right by the mail that follows.

local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local ns = trackerSupport.loadCore()
local NetWorth, Reminders = ns.NetWorth, ns.Reminders

local MAIN = "Farmer-Realm"
local SILK_ID, NAME = 4306, "Silk Cloth"
local MINUTE, HOUR = 60, 3600

local sales, ports, postedAt

local function at(seconds)
  ports.clock.set(postedAt + seconds)
end

-- Posts `quantity` silk at 60c, or `price`, as auctions with these IDs.
local function post(quantity, auctionIDs, extra, price)
  sales:postStarted(support.post(MAIN, SILK_ID, NAME, quantity, price or 60, extra))
  local posting
  for _, auctionID in ipairs(auctionIDs) do
    posting = sales:auctionCreated(auctionID) or posting
  end
  return posting
end

local mails = 0
-- Takes `units` silk of a returned mail that held `mailUnits`, or as many;
-- isFull: it held as many stacks as a mail can.
local function back(kind, units, mailUnits, isFull)
  mails = mails + 1
  sales:mailTaken(MAIN, {
    kind = kind, name = NAME, itemID = SILK_ID, quantity = units, signature = "mail " .. mails, inInbox = 1,
    mailUnits = mailUnits or units, isFull = isFull,
  })
  sales:inboxChanged(function() return 0 end)
end

local function sold(units, price)
  return support.collect(sales, MAIN, support.saleMail(NAME, units, units * (price or 60)))
end

local function counts(posting)
  return { posting.sold, posting.expired, posting.cancelled }
end

-- Units listed and awaiting mail.
local function units()
  local listed, awaiting = 0, 0
  for _, row in ipairs(sales:openListings(MAIN)) do
    listed = listed + row.quantity
  end
  for _, row in ipairs(sales:awaitingMail(MAIN)) do
    awaiting = awaiting + row.quantity
  end
  return { listed, awaiting }
end

local function look(rows)
  local list = {}
  for _, auctionID in ipairs(rows) do
    table.insert(list, { auctionID = auctionID, itemID = SILK_ID, active = true })
  end
  sales:ownedAuctions(MAIN, list)
end

-- How many auctions the login line names when the mail was last looked at
-- `lookedAt` seconds after the post.
local function told(lookedAt)
  local state, now = {}, ports.clock.now()
  Reminders.lookedAt(state, MAIN, {}, postedAt + lookedAt, postedAt + lookedAt)
  local ended = Reminders.waiting(state, sales:awaitingMail(), {}, now).ended[1]
  return ended and ended.count or 0
end

-- The units listed as net worth counts them, with these mails in the inbox.
local function listedWith(seen)
  for _, mail in ipairs(seen) do
    mail.name, mail.at = NAME, ports.clock.now()
    mail.itemID = mail.kind ~= "sold" and SILK_ID or nil
  end
  local holding = NetWorth.listingsHolding(sales:openListings(MAIN, seen))
  return holding and holding.items[SILK_ID] or 0
end

before_each(function()
  local _
  sales, _, ports = support.newSales()
  postedAt = ports.clock.now()
end)

describe("a cancelled auction whose mail is left in the mailbox", function()
  it("stays cancelled, at the time of the cancel, once its time is up", function()
    post(3, { 1 }, { duration = 1 })
    at(HOUR)
    sales:auctionCancelled(1)
    for _, hours in ipairs({ 1, 2, 5 }) do
      at(hours * HOUR + 1)
      local rows = sales:awaitingMail(MAIN)
      assert.are.same({ 1, 3, true, postedAt + HOUR },
        { #rows, rows[1].quantity, rows[1].cancelled, rows[1].endsAt })
      -- The mail was looked at after the cancel, and not taken.
      assert.are.equal(0, told(HOUR + MINUTE))
    end
  end)

  it("is told apart from the others of its posting, which ended later", function()
    post(30, { 1, 2, 3 }, { duration = 1, auctions = 3 })
    at(HOUR)
    sales:auctionCancelled(2)
    at(3 * HOUR)

    local rows = sales:awaitingMail(MAIN)
    assert.are.same({ 10, 1, true }, { rows[1].quantity, rows[1].auctions, rows[1].cancelled })
    assert.are.same({ 20, 2 }, { rows[2].quantity, rows[2].auctions, rows[2].cancelled })
    assert.are.same({ 3, 2 }, { told(0), told(HOUR + MINUTE) })
  end)

  it("isn't what a sale in the mail was of, after its time too", function()
    post(3, { 1 }, { duration = 1 })
    post(3, { 2 }, { duration = 3 })
    at(HOUR)
    sales:auctionCancelled(1)
    at(4 * HOUR)
    -- The inbox holds the 3 that came back, and the money of the other 3.
    assert.are.equal(0, listedWith({ { kind = "cancelled", units = 3 }, { kind = "sold", units = 3, bid = 180 } }))
    assert.are.equal(0, listedWith({ { kind = "sold", units = 3, bid = 180 } }))
  end)
end)

describe("a commodity's auction that sold in part and came back", function()
  it("lists nothing: what didn't come back sold, and its money is awaited", function()
    local posting = post(20, { 1 }, { duration = 3 })
    at(HOUR)
    sales:auctionCancelled(1)
    back("cancelled", 15)
    assert.are.same({ 0, 5 }, units())
    -- Nothing new for the login line: it was over when it was cancelled.
    at(30 * HOUR)
    assert.are.same({ 0, 5 }, units())
    assert.are.equal(0, told(HOUR + MINUTE))

    sold(5)
    assert.are.same({ 5, 0, 15 }, counts(posting))
    assert.are.same({ 0, 0 }, units())
  end)

  it("awaits the stacks left in its mail as well", function()
    local posting = post(40, { 1 }, { duration = 3 })
    at(HOUR)
    sales:auctionCancelled(1)
    back("cancelled", 20, 35)
    assert.are.same({ 0, 20 }, units())
    back("cancelled", 15, 15)
    assert.are.same({ 0, 5 }, units())
    assert.are.same({ 0, 0, 35 }, counts(posting))
  end)
end)

describe("a sale and a cancelled auction at one price", function()
  -- 20 cancelled and 5 sold: the same in whatever order they are taken.
  for _, order in ipairs({ "sale", "return" }) do
    it("are one auction each with the " .. order .. " taken first", function()
      local cancelled = post(20, { 1 })
      at(10)
      local selling = post(5, { 2 })
      at(HOUR)
      sales:auctionCancelled(1)
      if order == "sale" then
        sold(5)
        assert.are.same({ { 0, 0, 0 }, { 5, 0, 0 } }, { counts(cancelled), counts(selling) })
        back("cancelled", 20)
      else
        back("cancelled", 20)
        sold(5)
      end

      assert.are.same({ { 0, 0, 20 }, { 5, 0, 0 } }, { counts(cancelled), counts(selling) })
      local record = sales:auctionRecord()[SILK_ID]
      assert.are.same({ 1, 1, 1 }, { record.finished, record.sold, record.cancelled })
    end)
  end

  it("are put right when the cancel wasn't seen, though the sale was counted first", function()
    local cancelled = post(20, { 1 })
    at(10)
    local selling = post(5, { 2 })
    at(HOUR)
    -- The sale can be of either, and goes to the older; the mail of 20 says
    -- that nothing of that one sold.
    sold(5)
    assert.are.equal(5, cancelled.sold)
    back("cancelled", 20)

    assert.are.same({ { 0, 0, 20 }, { 5, 0, 0 } }, { counts(cancelled), counts(selling) })
    assert.are.equal(285, selling.received)
    assert.are.equal(0, cancelled.received)
  end)

  it("move as many mails as it takes", function()
    local first, second, third = post(20, { 1 }), post(15, { 2 }), post(10, { 3 })
    -- 8 and 10 are of the second and third, but fit the first as well.
    sold(8)
    sold(10)
    at(9 * HOUR)
    back("expired", 7)
    back("expired", 20)

    assert.are.same({ { 0, 20, 0 }, { 8, 7, 0 }, { 10, 0, 0 } }, { counts(first), counts(second), counts(third) })
  end)
end)

describe("a cancel asked for", function()
  it("twice before the server answers is one auction's", function()
    post(20, { 1, 2 }, { auctions = 2 })
    at(HOUR)
    sales:auctionCancelled(1)
    sales:auctionCancelled(1)
    assert.are.same({ 10, 10 }, units())
    sales:auctionCancelled(2)
    assert.are.same({ 0, 20 }, units())
  end)

  it("again after its mail was taken is no other auction's", function()
    post(20, { 1, 2 }, { auctions = 2 })
    at(HOUR)
    sales:auctionCancelled(1)
    back("cancelled", 10)
    sales:auctionCancelled(1)
    assert.are.same({ 10, 0 }, units())
  end)

  it("shows a return taken before it was another's", function()
    local older = post(20, { 1 })
    at(10)
    local newer = post(20, { 2 })
    at(HOUR)
    back("cancelled", 20)
    assert.are.equal(20, older.cancelled)
    at(2 * HOUR)
    sales:auctionCancelled(1)
    assert.are.same({ { 0, 0, 0 }, { 0, 0, 20 } }, { counts(older), counts(newer) })
    assert.are.same({ 0, 20 }, units())
  end)
end)

describe("a look at the owned auctions", function()
  it("shows a return taken before it was another's", function()
    local older = post(20, { 1 })
    at(10)
    local newer = post(20, { 2 })
    at(HOUR)
    back("cancelled", 20)
    look({ 1 })
    assert.are.equal(20, older.cancelled)
    at(2 * HOUR)
    look({ 1 })
    assert.are.same({ { 0, 0, 0 }, { 0, 0, 20 } }, { counts(older), counts(newer) })
    assert.are.same({ 20, 0 }, units())
  end)

  it("counts with a cancel before it: both say what was up, and so what can't have sold", function()
    local older = post(15, { 1, 2, 3 }, { auctions = 3, duration = 3 })
    at(10)
    local newer = post(15, { 4, 5, 6 }, { auctions = 3, duration = 1 })
    at(3 * HOUR)
    sold(5)
    assert.are.same({ 5, 0, 0 }, counts(older))
    at(4 * HOUR)
    sales:auctionCancelled(1)
    at(5 * HOUR)
    look({ 2, 3 })
    assert.are.same({ { 0, 0, 0 }, { 5, 0, 0 } }, { counts(older), counts(newer) })
  end)

  it("shows a cancelled mail to be another's, when the cancel it was counted for failed", function()
    local older = post(3, { 1, 2, 3 }, { auctions = 3, duration = 3 })
    at(10)
    local newer = post(3, { 4, 5, 6 }, { auctions = 3, duration = 3 })
    at(HOUR)
    for _, auctionID in ipairs({ 2, 5, 1 }) do
      sales:auctionCancelled(auctionID)
    end
    at(HOUR + 10)
    back("cancelled", 1)
    back("cancelled", 1)
    assert.are.same({ { 0, 0, 2 }, { 0, 0, 0 } }, { counts(older), counts(newer) })
    at(2 * HOUR)
    look({ 1, 4, 6 })
    assert.are.same({ { 0, 0, 1 }, { 0, 0, 1 } }, { counts(older), counts(newer) })
    assert.are.same({ 4, 0 }, units())
  end)

  it("shows one auction of a posting with no auction ID, not of two", function()
    post(20, {})
    sales:auctionCreated(nil)
    at(10)
    post(20, {})
    sales:auctionCreated(nil)
    at(2 * HOUR)
    look({ 99 })
    local rows = sales:openListings(MAIN)
    assert.are.same({ postedAt + 2 * HOUR }, { rows[1].seenListedAt, rows[2].seenListedAt })
  end)
end)

describe("mail seen and not taken", function()
  it("leaves the listings in net worth, without counting as taken", function()
    post(20, { 1 }, { duration = 3 })
    post(20, { 2 }, { duration = 3 }, 75)
    at(HOUR)
    assert.are.equal(40, listedWith({}))
    assert.are.equal(20, listedWith({ { kind = "cancelled", units = 20 } }))
    assert.are.equal(32, listedWith({ { kind = "sold", units = 8, bid = 600 } }))
    assert.are.same({ 40, 0 }, units())
    assert.are.equal(0, sales:itemTotals(MAIN)[1].cancelled)
  end)

  it("isn't counted again for the part of it that was taken", function()
    post(40, { 1 }, { duration = 3 })
    post(40, { 2 }, { duration = 3 })
    at(HOUR)
    sales:auctionCancelled(1)
    back("cancelled", 20, 40)
    assert.are.equal(40, listedWith({ { kind = "cancelled", units = 20 } }))
    -- The other one's is there too.
    assert.are.equal(0, listedWith({ { kind = "cancelled", units = 20 }, { kind = "cancelled", units = 40 } }))
  end)
end)

describe("what 0.5.0 kept of returns and cancels", function()
  it("is read once: a guess can still move, and a cancel is still awaited", function()
    local older = post(20, { 1 })
    at(10)
    local newer = post(20, { 2, 3 }, { auctions = 2 }, 75)
    older.expired, older.settledAt = 20, postedAt + 9 * HOUR
    older.guessedReturns = { { kind = "expired", units = 20, shares = {} } }
    newer.cancelUnits = 10
    sales = support.reload(sales)
    at(HOUR)
    assert.are.same({ 10, 10 }, units())
    assert.are.same({}, { older.guessedReturns, newer.cancelUnits })

    at(9 * HOUR)
    sold(20)
    assert.are.same({ 20, 0, 0 }, counts(older))
  end)

  it("may be the rest of a mail begun, which is then awaited no more", function()
    local posting = post(40, { 1 })
    at(9 * HOUR)
    back("expired", 20, 40)
    -- 0.5.0 takes the rest, and notes no mail.
    posting.expired, posting.settledAt = 40, postedAt + 9 * HOUR
    sales = support.reload(sales)
    back("expired", 20)
    assert.are.same({ 0, 40, 0 }, counts(posting))
  end)
end)

describe("the listings less the mail seen in the inbox", function()
  local function seen(kind, count, price)
    return { kind = kind, itemID = SILK_ID, name = NAME, units = count, at = ports.clock.now(),
      bid = kind == "sold" and count * (price or 60) or nil }
  end

  it("are as worked out anew after anything that changes a posting, or the mail", function()
    local mail = {}
    local function listed(from)
      local rows = {}
      for _, row in ipairs(from:openListings(MAIN, mail)) do
        table.insert(rows, { row.id, row.quantity, row.endsAt })
      end
      return rows
    end
    local before
    local function check(what)
      local rows = listed(sales)
      assert.are.same(listed(support.reload(sales)), rows, what)
      assert.are_not.same(before, rows, what .. " changes nothing")
      before = rows
    end
    post(20, { 1 })
    at(60)
    mail = { seen("sold", 5) }
    check("a post")
    post(30, { 2, 3, 4 }, { auctions = 3 }, 75)
    check("another post")
    at(120)
    sales:auctionCancelled(3)
    check("a cancel")
    at(180)
    sales:ownedAuctions(MAIN, { { auctionID = 1, itemID = SILK_ID, active = true, timeLeftSeconds = 3 * HOUR } })
    check("a look at the auctions")
    at(240)
    mail = { mail[1], seen("sold", 10, 75) }
    check("a mail seen")
    mail = { mail[1] }
    check("a mail seen no more")
    sold(10, 75)
    check("a mail taken")
    at(100 * 24 * HOUR)
    sales:prune()
    assert.are.same({}, listed(sales))
  end)

  it("are worked out once while nothing changes", function()
    post(20, { 1 })
    at(60)
    local mail = { seen("sold", 5) }
    sales:openListings(MAIN, mail)
    local kept = sales.withMail[MAIN]
    at(120)
    assert.are.equal(15, sales:openListings(MAIN, { seen("sold", 5) })[1].quantity)
    assert.are_not.equal(kept, sales.withMail[MAIN])
    kept = sales.withMail[MAIN]
    at(180)
    mail[1].at = mail[1].at + 60
    assert.are.equal(15, sales:openListings(MAIN, mail)[1].quantity)
    assert.are.equal(kept, sales.withMail[MAIN])
  end)
end)

-- What the post call of a commodity or a stack makes, posted with these IDs.
local function posted(call, auctionIDs, duration)
  local quantity, unitPrice, auctions, auctionPrice = support.postedUnits(call)
  local extra = { auctions = auctions, auctionPrice = auctionPrice, duration = duration }
  return post(quantity, auctionIDs, extra, unitPrice)
end

-- Runs `takes` in their order and in the opposite one, each on a fresh record
-- made by `make`, and gives what `result` then says of both.
local function bothOrders(make, takes, result)
  local results, _ = {}, nil
  for order = 1, 2 do
    sales, _, ports = support.newSales()
    postedAt = ports.clock.now()
    local made = { make() }
    for index = 1, #takes do
      takes[order == 1 and index or #takes + 1 - index]()
    end
    results[order] = result(unpack(made))
  end
  return results[1], results[2]
end

describe("two prices a copper apart", function()
  local function result(older, newer)
    return { counts(older), counts(newer) }
  end

  it("are told apart for a commodity, whole or in part, in any order", function()
    for _, count in ipairs({ 20, 7 }) do
      local first, second = bothOrders(function()
        local older = posted({ commodity = true, quantity = 20, unitPrice = 1500 }, { 1 }, 1)
        local newer = posted({ commodity = true, quantity = 20, unitPrice = 1499 }, { 2 }, 3)
        at(25 * HOUR)
        return older, newer
      end, {
        function() sold(count, 1499) end,
        function() back("expired", 20) end,
      }, result)
      assert.are.same({ { 0, 20, 0 }, { count, 0, 0 } }, first)
      assert.are.same(first, second)
    end
  end)

  it("are told apart for stacks, by the whole buyout", function()
    -- 33.3 and 33.0 copper a unit: both 33 when rounded.
    local first, second = bothOrders(function()
      local older = posted({ quantity = 1, stackSize = 3, buyout = 100 }, { 1 }, 1)
      local newer = posted({ quantity = 1, stackSize = 3, buyout = 99 }, { 2 }, 3)
      at(25 * HOUR)
      return older, newer
    end, {
      function() support.collect(sales, MAIN, support.saleMail(NAME, 3, 99)) end,
      function() back("expired", 3) end,
    }, result)
    assert.are.same({ { 0, 3, 0 }, { 3, 0, 0 } }, first)
    assert.are.same(first, second)
  end)

  it("are told apart in a save from before the whole price was kept", function()
    local older, newer = post(20, { 1 }, nil, 1500), post(20, { 2 }, nil, 1499)
    sold(20, 1499)
    assert.are.same({ { 0, 0, 0 }, { 20, 0, 0 } }, { counts(older), counts(newer) })
    -- A stack's price was rounded there: 100 for 3 is 33 a unit.
    local rounded = post(3, { 3 }, nil, 33)
    support.collect(sales, MAIN, support.saleMail(NAME, 3, 100))
    assert.are.same({ 3, 0, 0 }, counts(rounded))
  end)

  it("let an exact price go before one that only fits by rounding", function()
    local rounded = post(3, { 1 }, nil, 33)
    local exact = posted({ quantity = 1, stackSize = 3, buyout = 100 }, { 2 })
    support.collect(sales, MAIN, support.saleMail(NAME, 3, 100))
    assert.are.same({ { 0, 0, 0 }, { 3, 0, 0 } }, { counts(rounded), counts(exact) })
  end)
end)

-- The mails Kezan sees in the character's inbox now.
local function inbox(mailsThere, isPartial)
  for _, mail in ipairs(mailsThere) do
    mail.name = mail.name or NAME
    mail.itemID = mail.kind ~= "sold" and SILK_ID or nil
    mail.buyout = mail.bid
  end
  sales:inboxSeen(MAIN, mailsThere, isPartial)
end
local function saleIn(count, price)
  return { kind = "sold", units = count, bid = count * (price or 60) }
end

describe("a mail seen in the mailbox", function()
  local function live(older, newer)
    local record = sales:auctionRecord()[SILK_ID]
    return { counts(older), counts(newer), units(), record.finished, record.cancelled }
  end

  it("is of no posting made after, whichever mail is taken first", function()
    local first, second = bothOrders(function()
      local older = post(20, { 1 }, { duration = 3 })
      at(HOUR)
      sales:auctionCancelled(1)
      at(2 * HOUR)
      inbox({ saleIn(5), { kind = "cancelled", units = 15 } })
      sales = support.reload(sales)
      at(3 * HOUR)
      local newer = post(5, { 2 }, { duration = 3 })
      at(3 * HOUR + 60)
      inbox({ saleIn(5), { kind = "cancelled", units = 15 } })
      return older, newer
    end, {
      function() sold(5) end,
      function() back("cancelled", 15) end,
    }, live)
    assert.are.same({ { 5, 0, 15 }, { 0, 0, 0 }, { 5, 0 }, 0, 1 }, first)
    assert.are.same(first, second)
  end)

  it("needs no sighting where another place explains both", function()
    local first, second = bothOrders(function()
      local older, newer = post(20, { 1 }, { duration = 3 }), post(5, { 2 }, { duration = 3 })
      at(HOUR)
      sales:auctionCancelled(1)
      at(2 * HOUR)
      return older, newer
    end, {
      function() sold(5) end,
      function() back("cancelled", 15) end,
    }, live)
    assert.are.same({ { 5, 0, 15 }, { 0, 0, 0 }, { 5, 0 }, 0, 1 }, first)
    assert.are.same(first, second)
  end)

  it("leaves the listings of a later posting alone while it stays there", function()
    post(20, { 1 }, { duration = 1 })
    at(HOUR)
    inbox({ saleIn(5) })
    post(5, { 2 }, { duration = 3 })
    at(3 * HOUR)
    local mail = { kind = "sold", name = NAME, units = 5, bid = 300, buyout = 300, at = postedAt + 3 * HOUR }
    assert.are.equal(5, sales:openListings(MAIN, { mail })[1].quantity)
  end)

  it("is one of as many alike as were seen: one that came later can be the later posting's", function()
    local older = post(5, { 1 })
    at(HOUR)
    inbox({ saleIn(5) })
    at(2 * HOUR)
    local newer = post(5, { 2 }, { duration = 3 })
    at(3 * HOUR)
    inbox({ saleIn(5), saleIn(5) })
    sold(5)
    assert.are.same({ { 5, 0, 0 }, { 0, 0, 0 } }, { counts(older), counts(newer) })
    sold(5)
    assert.are.same({ { 5, 0, 0 }, { 5, 0, 0 } }, { counts(older), counts(newer) })
  end)

  -- A sale of a cancelled auction, by its sighting alone: a later posting of
  -- the same is likelier else.
  local function seenOnce()
    local older = post(5, { 1 }, { duration = 3 })
    at(HOUR / 2)
    sales:auctionCancelled(1)
    at(HOUR)
    inbox({ saleIn(5) })
    at(2 * HOUR)
    return older
  end

  it("is forgotten once it is gone", function()
    seenOnce()
    -- Deleted, or taken where Kezan wasn't.
    inbox({})
    assert.are.same({}, ports.savedState.sales.inbox[MAIN].mails)
    local newer = post(5, { 2 }, { duration = 3 })
    at(3 * HOUR)
    inbox({ saleIn(5) })
    sold(5)
    assert.are.same({ 5, 0, 0 }, counts(newer))
  end)

  it("isn't forgotten while the inbox shows only some of its mails", function()
    local older = seenOnce()
    inbox({}, true)
    post(5, { 2 }, { duration = 3 })
    at(3 * HOUR)
    inbox({ saleIn(5) })
    sold(5)
    assert.are.same({ 5, 0, 0 }, counts(older))
  end)

  it("is kept no longer than mail lasts", function()
    seenOnce()
    inbox({}, true)
    at(33 * 24 * HOUR)
    sales:prune()
    assert.are.same({}, ports.savedState.sales.inbox)
  end)

  it("is forgotten where an older version took mail since", function()
    local older = post(5, { 1 })
    at(HOUR)
    inbox({ saleIn(5) })
    at(2 * HOUR)
    older.sold, older.settledAt = 5, postedAt + 2 * HOUR
    table.insert(ports.savedState.sales.events, {
      kind = "sold", character = MAIN, name = NAME, quantity = 5, received = 285, at = postedAt + 2 * HOUR, matched = 5,
    })
    at(3 * HOUR)
    local newer = post(5, { 2 })
    sales = support.reload(sales)
    at(4 * HOUR)
    inbox({ saleIn(5) })
    sold(5)
    assert.are.same({ 5, 0, 0 }, counts(newer))
  end)
end)

describe("two items of one ID", function()
  it("come back to the posting of their own name", function()
    for order = 1, 2 do
      local _
      sales, _, ports = support.newSales()
      local names, postings = { "Cloak of the Bear", "Cloak of the Owl" }, {}
      for index, name in ipairs(names) do
        sales:postStarted(support.post(MAIN, SILK_ID, name, 1, 60 * index))
        postings[index] = sales:auctionCreated(index)
      end
      ports.clock.set(ports.clock.now() + 9 * HOUR)
      sales:mailTaken(MAIN, { kind = "expired", name = names[order], itemID = SILK_ID, quantity = 1, signature = "x",
        inInbox = 1, mailUnits = 1 })
      sales:inboxChanged(function() return 0 end)
      assert.are.equal(1, postings[order].expired)
      assert.are.equal(0, postings[3 - order].expired)
    end
  end)
end)

-- The units listed and awaiting mail, and the counts of each posting.
local function views(...)
  local list = { units() }
  for _, posting in ipairs({ ... }) do
    table.insert(list, counts(posting))
  end
  return list
end

describe("an auction of more stacks than a mail holds", function()
  it("can come back in several mails, each full but the last", function()
    for _, kind in ipairs({ "expired", "cancelled" }) do
      local first, second = bothOrders(function()
        local big, other = post(400, { 1 }, { duration = 2 }), post(200, { 2 }, { duration = 3 }, 55)
        at(HOUR)
        if kind == "cancelled" then
          sales:auctionCancelled(1)
        end
        at(9 * HOUR)
        return big, other
      end, {
        function() back(kind, 320, nil, true) end,
        function() back(kind, 80) end,
      }, views)
      local all = kind == "expired" and { 0, 400, 0 } or { 0, 0, 400 }
      assert.are.same({ { 200, 0 }, all, { 0, 0, 0 } }, first)
      assert.are.same(first, second)
    end
  end)

  it("moves the sales that were taken for its own", function()
    local first, second = bothOrders(function()
      local big, other = post(400, { 1 }, { duration = 3 }), post(100, { 2 }, { duration = 3 })
      at(HOUR)
      sales:auctionCancelled(1)
      at(2 * HOUR)
      sold(60)
      sold(20)
      return big, other
    end, {
      function() back("cancelled", 80) end,
      function() back("cancelled", 320, nil, true) end,
    }, views)
    assert.are.same({ { 20, 0 }, { 0, 0, 400 }, { 80, 0, 0 } }, first)
    assert.are.same(first, second)
  end)

  it("needn't have: an equal posting comes first, and the money still to come has its place", function()
    local first, second = bothOrders(function()
      local big, other = post(400, { 1 }, { duration = 2 }), post(80, { 2 }, { duration = 2 }, 55)
      at(9 * HOUR)
      return big, other
    end, {
      function() back("expired", 320, nil, true) end,
      function() back("expired", 80) end,
    }, views)
    assert.are.same({ { 0, 80 }, { 0, 320, 0 }, { 0, 80, 0 } }, first)
    assert.are.same(first, second)
    -- It had come in two, and the other's comes too.
    back("expired", 80)
    assert.are.same({ 0, 0 }, units())
  end)

  it("is one auction that ended, however many of its mails are taken in part", function()
    post(20, { 1 }, { duration = 2 })
    at(9 * HOUR)
    back("expired", 5, 10, true)
    back("expired", 5, 10, true)
    assert.are.same({ 0, 10 }, units())
    assert.are.same({ 1, 0 }, { told(0), told(8 * HOUR + MINUTE) })
  end)

  it("comes back once when the mail wasn't full", function()
    local big, other = post(400, { 1 }, { duration = 2 }), post(200, { 2 }, { duration = 2 }, 55)
    at(9 * HOUR)
    back("expired", 320)
    back("expired", 80)
    assert.are.same({ { 0, 320, 0 }, { 0, 80, 0 } }, { counts(big), counts(other) })
  end)
end)

describe("two stacks a few copper apart in all", function()
  it("are told apart by the whole buyout", function()
    for _, gap in ipairs({ 1, 5, 20, 60 }) do
      local first, second = bothOrders(function()
        local older = posted({ quantity = 1, stackSize = 20, buyout = 30000 }, { 1 }, 1)
        local newer = posted({ quantity = 1, stackSize = 20, buyout = 30000 - gap }, { 2 }, 3)
        at(27 * HOUR)
        return older, newer
      end, {
        function() support.collect(sales, MAIN, support.saleMail(NAME, 20, 30000 - gap)) end,
        function() back("expired", 20) end,
      }, views)
      assert.are.same({ { 0, 0 }, { 0, 20, 0 }, { 20, 0, 0 } }, first)
      assert.are.same(first, second)
    end
  end)
end)

describe("the rest of a returned mail when the bags were full", function()
  -- How many stacks of 5 the first mail still holds, and what else is there.
  local stacks, others
  local function update(isPartial)
    local there = { unpack(others) }
    if stacks > 0 and not isPartial then
      table.insert(there, 1, { kind = "expired", units = 5 * stacks })
    end
    local count = stacks
    for _, mail in ipairs(others) do
      count = count + mail.units / 5
    end
    for _, mail in ipairs(there) do
      mail.name, mail.itemID = NAME, SILK_ID
    end
    sales:inboxChanged(function() return count end, MAIN, not isPartial and there or nil)
    sales:inboxSeen(MAIN, there, isPartial or false)
  end
  local function ask(loot, held)
    local count = stacks
    for _, mail in ipairs(others) do
      count = count + mail.units / 5
    end
    for stack = 1, held do
      sales:mailTaken(MAIN, { kind = "expired", name = NAME, itemID = SILK_ID, quantity = 5, signature = "five",
        inInbox = count, mailUnits = 5 * held, mailTake = loot, take = loot .. stack })
    end
  end
  local first, second
  -- Six stacks were asked for, and three came.
  before_each(function()
    first, second = post(30, { 1 }, { duration = 1 }), post(15, { 2 }, { duration = 1 })
    at(3 * HOUR)
    stacks, others = 6, {}
  end)
  local function takeHalf()
    update()
    ask("full", 6)
    for _ = 1, 3 do
      stacks = stacks - 1
      update()
    end
    at(3 * HOUR + 10)
  end

  it("is of the same auction when it is asked for soon after", function()
    takeHalf()
    ask("again", 3)
    for _ = 1, 3 do
      stacks = stacks - 1
      update()
    end
    assert.are.same({ { 0, 30, 0 }, { 0, 0, 0 } }, { counts(first), counts(second) })
  end)

  it("is told from another mail that holds as much", function()
    others = { { kind = "expired", units = 15 } }
    takeHalf()
    ask("other", 3)
    others[1].units = 10
    update()
    assert.are.same({ { 0, 15, 0 }, { 0, 5, 0 } }, { counts(first), counts(second) })
  end)

  it("isn't taken for what the inbox shows when it doesn't show every mail", function()
    takeHalf()
    others = { { kind = "expired", units = 15 } }
    update(true)
    ask("other", 3)
    others[1].units = 10
    update(true)
    assert.are.same({ { 0, 15, 0 }, { 0, 5, 0 } }, { counts(first), counts(second) })
  end)

  it("isn't taken for what the inbox shows when it showed every mail in the same second", function()
    takeHalf()
    update()
    others = { { kind = "expired", units = 15 } }
    update(true)
    ask("other", 3)
    others[1].units = 10
    update(true)
    assert.are.same({ { 0, 15, 0 }, { 0, 5, 0 } }, { counts(first), counts(second) })
  end)
end)

describe("a sale asked for twice", function()
  it("leaves the sighting of another like it when its money comes last", function()
    post(5, { 1 })
    at(3 * HOUR)
    inbox({ saleIn(1), saleIn(1) })
    at(5 * HOUR)
    for ask = 1, 2 do
      local mail = support.saleMail(NAME, 1, 60)
      mail.signature, mail.inInbox, mail.take = "alike", 2, tostring(ask)
      sales:mailTaken(MAIN, mail)
    end
    sales:inboxChanged(function() return 1 end)
    inbox({ saleIn(1) })
    sales:moneyChanged(MAIN, support.saleMail(NAME, 1, 60).money, "auction")
    inbox({ saleIn(1) })
    local _, seen = next(ports.savedState.sales.inbox[MAIN].mails)
    assert.are.same({ postedAt + 3 * HOUR }, seen)
  end)
end)

describe("what was seen before a mail", function()
  -- Two stacks of five, and one posting of ten the mail can be of as well.
  local function twoStacks(extra)
    return post(10, { 1, 2 }, extra), post(10, { 3 }, { duration = 3 })
  end

  it("counts for a cancelled mail: it is of no cancel asked for after", function()
    local stacks, other = twoStacks({ auctions = 2, duration = 3 })
    at(HOUR)
    sales:auctionCancelled(3)
    at(HOUR + 60)
    inbox({ { kind = "cancelled", units = 5 } })
    at(2 * HOUR)
    sales:auctionCancelled(1)
    at(3 * HOUR)
    -- Five of the other sold before its cancel.
    back("cancelled", 5)
    assert.are.same({ { 0, 0, 0 }, { 0, 0, 5 } }, { counts(stacks), counts(other) })
  end)

  it("counts for each number of auctions that were up, not only the last look", function()
    local stacks, other = twoStacks({ auctions = 2, duration = 3 })
    at(HOUR)
    inbox({ saleIn(5) })
    at(2 * HOUR)
    look({ 1, 2, 3 })
    at(3 * HOUR)
    look({ 1, 3 })
    assert.are.same({ { at = postedAt + 2 * HOUR, auctions = 2 } }, stacks.seenBefore)
    look({ 1, 3 })
    assert.are.equal(1, #stacks.seenBefore)
    -- Both stacks were up after this was in the mail.
    sold(5)
    assert.are.same({ { 0, 0, 0 }, { 5, 0, 0 } }, { counts(stacks), counts(other) })
  end)
end)

describe("mails that can be of either of two postings", function()
  it("go the same way whichever is taken first", function()
    local function cancelled(count)
      return function() back("cancelled", count) end
    end
    local first, second = bothOrders(function()
      local older, newer = post(20, { 1 }, { duration = 3 }), post(20, { 2 }, { duration = 3 })
      at(HOUR)
      sales:auctionCancelled(1)
      sales:auctionCancelled(2)
      return older, newer
    end, { cancelled(20), cancelled(18) }, views)
    assert.are.same({ { 0, 2 }, { 0, 0, 20 }, { 0, 0, 18 } }, first)
    assert.are.same(first, second)
  end)

  it("fill the older one first, though that moves two for one", function()
    local first, second = bothOrders(function()
      local older, newer = post(10, { 1 }, { duration = 3 }), post(15, { 2 }, { duration = 3 })
      at(HOUR)
      return older, newer
    end, {
      function() sold(5) end,
      function() sold(3) end,
      function() sold(2) end,
      function() sold(6) end,
    }, views)
    assert.are.same({ { 9, 0 }, { 10, 0, 0 }, { 6, 0, 0 } }, first)
    assert.are.same(first, second)
  end)

  it("stay where they are when the other has room for none", function()
    local older, newer = post(5, { 1 }), post(5, { 2 })
    at(HOUR)
    sold(5)
    sold(5)
    assert.are.same({ { 5, 0, 0 }, { 5, 0, 0 } }, { counts(older), counts(newer) })
  end)

  it("make way for one with no other place", function()
    local older = post(20, { 1 }, { duration = 1 })
    at(3 * HOUR)
    -- Of an auction Kezan never saw posted.
    back("cancelled", 1)
    back("expired", 10, nil, true)
    back("expired", 10, nil, true)
    assert.are.same({ 0, 20, 0 }, counts(older))
  end)
end)

describe("a returned mail taken in part", function()
  it("is itself when seen again, each of two with as many units left", function()
    post(20, { 1 }, { duration = 1 })
    post(20, { 2 }, { duration = 1 })
    post(20, { 3 }, { duration = 3 })
    at(3 * HOUR)
    back("expired", 15, 20)
    back("expired", 15, 20)
    local rest = { kind = "expired", units = 5 }
    assert.are.equal(20, listedWith({ rest, { kind = "expired", units = 5 } }))
  end)

  it("is gone on with before one begun earlier that has as many units left", function()
    local first, second = post(20, { 1 }, { duration = 1 }), post(10, { 2 }, { duration = 1 }, 55)
    at(3 * HOUR)
    back("expired", 15, 20)
    at(4 * HOUR)
    back("expired", 5, 10)
    back("expired", 5, 5)
    assert.are.same({ { 0, 15, 0 }, { 0, 10, 0 } }, { counts(first), counts(second) })
  end)

  it("is gone on with before one begun in the same second", function()
    local first, second = post(20, { 1 }, { duration = 1 }), post(10, { 2 }, { duration = 1 }, 55)
    at(3 * HOUR)
    back("expired", 15, 20)
    back("expired", 5, 10)
    back("expired", 5, 5)
    assert.are.same({ { 0, 15, 0 }, { 0, 10, 0 } }, { counts(first), counts(second) })
  end)

  it("doesn't use up the sighting of another with as many units as it had left", function()
    local older = post(20, { 1 }, { duration = 1 })
    local other = post(5, { 2 }, { duration = 1 })
    at(3 * HOUR)
    inbox({ { kind = "expired", units = 20 }, { kind = "expired", units = 5 } })
    at(4 * HOUR)
    local newer = post(5, { 3 }, { duration = 3 })
    -- The last to end first, but for the sighting.
    back("expired", 15, 20)
    inbox({ { kind = "expired", units = 5 }, { kind = "expired", units = 5 } })
    at(5 * HOUR)
    back("expired", 5, 5)
    inbox({ { kind = "expired", units = 5 } })
    local _, seen = next(ports.savedState.sales.inbox[MAIN].mails)
    assert.are.same({ postedAt + 3 * HOUR }, seen)
    at(30 * HOUR)
    back("expired", 5, 5)
    assert.are.same({ { 0, 20, 0 }, { 0, 5, 0 }, { 0, 0, 0 } }, { counts(older), counts(other), counts(newer) })
  end)

  it("leaves the sighting of a third when two alike are gone on with at once", function()
    post(20, { 1 }, { duration = 1 })
    post(20, { 2 }, { duration = 1 })
    local function five(count, ...)
      local all = { ... }
      for _ = 1, count do
        table.insert(all, { kind = "expired", units = 5 })
      end
      inbox(all)
    end
    at(3 * HOUR)
    back("expired", 15, 20)
    five(1, { kind = "expired", units = 20 })
    at(4 * HOUR)
    back("expired", 15, 20)
    five(2)
    at(10 * HOUR)
    five(3)
    for loot = 1, 2 do
      sales:mailTaken(MAIN, { kind = "expired", name = NAME, itemID = SILK_ID, quantity = 5, signature = "five",
        inInbox = 3, mailUnits = 5, mailTake = "loot " .. loot, take = tostring(loot) })
    end
    sales:inboxChanged(function() return 1 end)
    five(1)
    local _, seen = next(ports.savedState.sales.inbox[MAIN].mails)
    assert.are.same({ postedAt + 10 * HOUR }, seen)
  end)

  it("isn't mistaken for another with as many units as it had left, taken with it", function()
    local older = post(20, { 1 }, { duration = 1 })
    local other = post(5, { 2 }, { duration = 1 })
    at(3 * HOUR)
    inbox({ { kind = "expired", units = 20 }, { kind = "expired", units = 5 } })
    at(4 * HOUR)
    local newer = post(5, { 3 }, { duration = 3 })
    back("expired", 15, 20)
    inbox({ { kind = "expired", units = 5 }, { kind = "expired", units = 5 } })
    at(30 * HOUR)
    for loot = 1, 2 do
      sales:mailTaken(MAIN, { kind = "expired", name = NAME, itemID = SILK_ID, quantity = 5, signature = "five",
        inInbox = 2, mailUnits = 5, mailTake = "loot " .. loot, take = tostring(loot) })
    end
    -- Alike, the one asked for last counts first.
    for left = 1, 0, -1 do
      sales:inboxChanged(function() return left end)
    end
    assert.are.same({ { 0, 20, 0 }, { 0, 5, 0 }, { 0, 0, 0 } }, { counts(older), counts(other), counts(newer) })
  end)
end)

describe("an auction whose mail was taken where Kezan didn't see it", function()
  -- Sold, expired, cancelled, lost track of and awaiting mail, of all postings.
  local function totals()
    local all = sales:itemTotals(MAIN)[1]
    return { all.sold, all.expired, all.cancelled, all.lost, all.awaiting }
  end

  it("is lost track of from a look at the mailbox well after its end", function()
    post(20, { 1 }, { duration = 1 })
    at(3 * HOUR)
    inbox({})
    -- A sale's money comes an hour late.
    assert.are.same({ 0, 20 }, units())
    at(4 * HOUR)
    inbox({})
    assert.are.same({ 0, 0 }, units())
    assert.are.same({ 0, 0, 0, 20, 0 }, totals())
    assert.are.equal(0, told(0))
    assert.are.equal(0, listedWith({}))
  end)

  it("stays awaited when the look didn't show every mail, or showed one for it", function()
    post(20, { 1 }, { duration = 1 })
    at(5 * HOUR)
    inbox({}, true)
    assert.are.same({ 0, 20 }, units())
    inbox({ { kind = "expired", units = 20 } })
    assert.are.same({ 0, 20 }, units())
    inbox({ saleIn(5) })
    assert.are.same({ 0, 5 }, units())
    assert.are.same({ 0, 0, 0, 15, 5 }, totals())
  end)

  it("is lost track of a month after its end when no look was seen", function()
    post(20, { 1 }, { duration = 1 })
    at(30 * 24 * HOUR)
    assert.are.same({ 0, 20 }, units())
    at(32 * 24 * HOUR)
    assert.are.same({ 0, 0 }, units())
  end)

  it("stays awaited while a mail counted on another, still up, can have been of it", function()
    post(5, { 1 }, { duration = 1 })
    post(10, { 2 })
    at(HOUR)
    -- All of the second's, or the first's 5 and one more.
    sold(6)
    at(5 * HOUR)
    inbox({})
    assert.are.same({ 4, 5 }, units())
  end)

  it("settles all the same when its mail turns up later", function()
    local posting = post(20, { 1 }, { duration = 1 })
    at(4 * HOUR)
    inbox({})
    at(5 * HOUR)
    back("expired", 20)
    assert.are.same({ 0, 20, 0 }, counts(posting))
    assert.are.same({ 0, 20, 0, 0, 0 }, totals())
  end)

  it("leaves a mail that wasn't there yet to the posting made since", function()
    local first = post(20, { 1 }, { duration = 1 })
    at(4 * HOUR)
    inbox({})
    local second = post(20, { 2 })
    at(6 * HOUR)
    sold(20)
    assert.are.same({ { 0, 0, 0 }, { 20, 0, 0 } }, { counts(first), counts(second) })
    assert.are.same({ 20, 0, 0, 20, 0 }, totals())
  end)

  it("keeps its sale, its cancel too late, when another's cancelled mail comes after", function()
    local first = post(20, { 1 }, { duration = 1 })
    at(HOUR)
    sales:auctionCancelled(1)
    at(2 * HOUR)
    sold(20)
    at(5 * HOUR)
    inbox({})
    local second = post(30, { 2 })
    at(7 * HOUR)
    back("cancelled", 15)
    assert.are.same({ { 20, 0, 0 }, { 0, 0, 15 } }, { counts(first), counts(second) })
    sold(15)
    assert.are.same({ { 20, 0, 0 }, { 15, 0, 15 } }, { counts(first), counts(second) })
  end)

  it("still has a sale whose invoice, or the list it is in, comes after the first look", function()
    for _, early in ipairs({ { { kind = "sold" } }, {} }) do
      local _
      sales, _, ports = support.newSales()
      postedAt = ports.clock.now()
      local first = post(20, { 1 }, { duration = 1 })
      at(5 * HOUR)
      local second = post(20, { 2 })
      at(6 * HOUR)
      inbox(early)
      at(6 * HOUR + 2)
      inbox({ saleIn(20) })
      assert.are.same({ 20, 20 }, units())
      sold(20)
      assert.are.same({ { 20, 0, 0 }, { 0, 0, 0 } }, { counts(first), counts(second) })
    end
  end)

  it("still has a sale that waited when an older version forgot when it was first seen", function()
    local first = post(20, { 1 }, { duration = 1 })
    at(5 * HOUR)
    local second = post(20, { 2 })
    at(6 * HOUR)
    inbox({ saleIn(20) })
    ports.savedState.sales.inbox = nil
    sales = support.reload(sales)
    at(7 * HOUR)
    inbox({ saleIn(20) })
    sold(20)
    assert.are.same({ { 20, 0, 0 }, { 0, 0, 0 } }, { counts(first), counts(second) })
  end)

  it("stays lost track of whatever mail another posting has since", function()
    post(5, { 1 }, { duration = 1 })
    at(4 * HOUR)
    inbox({})
    post(10, { 2 })
    at(6 * HOUR)
    sold(6)
    assert.are.same({ 4, 0 }, units())
    -- Nor does it depend on what the inbox showed last.
    ports.savedState.sales.inbox = nil
    sales = support.reload(sales)
    assert.are.same({ 4, 0 }, units())
  end)
end)

describe("a sale's mail for units of several postings", function()
  it("is split over them, the oldest first, and its money by units", function()
    local first, second, third = post(5, { 1 }), post(6, { 2 }), post(5, { 3 })
    at(HOUR)
    sold(11)
    assert.are.same({ 5, 6, 0 }, { first.sold, second.sold, third.sold })
    assert.are.same({ 285, 342 }, { first.received, second.received })
    local event = sales:recentEvents(MAIN)[1]
    assert.are.same({ 1, 11, 11 }, { #sales:recentEvents(MAIN), event.quantity, event.matched })
  end)

  it("is of one posting when one can have all of it", function()
    local first, second = post(5, { 1 }), post(20, { 2 })
    at(HOUR)
    sold(11)
    assert.are.same({ 0, 11 }, { first.sold, second.sold })
  end)

  it("is of none that asked another price, or was over", function()
    local over, other = post(5, { 1 }, { duration = 1 }), post(5, { 2 }, {}, 61)
    at(HOUR)
    sales:auctionCancelled(1)
    back("cancelled", 5)
    local first, second = post(5, { 3 }), post(5, { 4 })
    sold(10)
    assert.are.same({ 0, 0, 5, 5 }, { over.sold, other.sold, first.sold, second.sold })
  end)

  it("moves as a whole when a mail that follows says so", function()
    local first, second, third = post(5, { 1 }), post(5, { 2 }), post(5, { 3 })
    at(HOUR)
    sold(10)
    assert.are.same({ 5, 5, 0 }, { first.sold, second.sold, third.sold })
    -- The first was cancelled, so the sale was of the other two.
    sales:auctionCancelled(1)
    back("cancelled", 5)
    assert.are.same({ { 0, 0, 5 }, { 5, 0, 0 }, { 5, 0, 0 } }, { counts(first), counts(second), counts(third) })
  end)

  it("has no part in an item's auction, which sells whole", function()
    local stacks = { auctions = 3, auctionPrice = 300, pricedBy = "buyout" }
    local all = { { 0, 5, 0 }, { 20, 0, 0 }, { 5, 0, 0 } }
    local first, second = bothOrders(function()
      local item = post(15, { 1, 2, 3 }, stacks)
      local pair = {}
      for index, quantity in ipairs({ 20, 5 }) do
        pair[index] = post(quantity, { 3 + index }, { auctionPrice = quantity * 60, pricedBy = "unit" })
      end
      at(26 * HOUR)
      return item, pair[1], pair[2]
    end, {
      function() back("expired", 5) end,
      function() sold(25) end,
    }, function(...)
      local list = {}
      for index, posting in ipairs({ ... }) do
        list[index] = counts(posting)
      end
      return list
    end)
    assert.are.same(all, first)
    assert.are.same(all, second)
  end)

  it("has none in one kept before 0.6.0 either, though the sale's own auction was cancelled", function()
    local item, one, own = post(3, { 1, 2, 3 }, { auctions = 3 }), post(1, { 4 }), post(10, { 5 })
    at(HOUR)
    sales:auctionCancelled(5)
    sold(10)
    assert.are.same({ 0, 10 }, { item.sold, one.sold + own.sold })
  end)

  it("still counts whole when a mail that follows moves it", function()
    post(20, { 1 }, { duration = 3 })
    post(20, { 2 })
    post(10, { 3 })
    at(HOUR)
    sales:auctionCancelled(2)
    sales:auctionCancelled(3)
    sold(6)
    back("cancelled", 2)
    sold(16)
    back("cancelled", 5, 10, true)
    sold(6)
    back("cancelled", 5, 10, true)
    assert.are.equal(28, sales:itemTotals(MAIN)[1].sold)
    -- What is left is in the two mails.
    assert.are.same({ 0, 10 }, units())
  end)

  it("moves the returns on all of them that were of others", function()
    local others = { post(20, { 1 }, {}, 55), post(20, { 2 }, {}, 55) }
    local pair = { post(20, { 3 }), post(20, { 4 }) }
    at(26 * HOUR)
    -- No price tells whose these are.
    back("expired", 20)
    back("expired", 20)
    sold(40)
    for index = 1, 2 do
      assert.are.same({ { 0, 20, 0 }, { 20, 0, 0 } }, { counts(others[index]), counts(pair[index]) })
    end
  end)
end)

describe("an item's auction with a bid below its buyout", function()
  local function item(auctionID, buyout, bid)
    return post(1, { auctionID }, { auctions = 1, auctionPrice = buyout or bid,
      pricedBy = buyout and "buyout" or "bid", openingBid = buyout and bid }, buyout or bid)
  end
  local function won(bid, buyout)
    return support.collect(sales, MAIN, support.saleMail(NAME, 1, bid, { buyout = buyout }))
  end

  it("is known by the buyout on the invoice when a bid won it", function()
    local dear, cheap = item(1, 90000, 40000), item(2, 60000, 50000)
    at(HOUR)
    won(60000, 90000)
    assert.are.same({ 1, 0 }, { dear.sold, cheap.sold })
    assert.are.equal(57000, dear.received)
  end)

  it("is not what an auction posted for bids alone was", function()
    local withBuyout, bidOnly = item(1, 50000), item(2, nil, 40000)
    at(HOUR)
    won(50000, 0)
    assert.are.same({ 0, 1 }, { withBuyout.sold, bidOnly.sold })
  end)
end)

describe("a posting that all its mail has settled", function()
  it("makes room for a sale that can be of no other, however long ago it was", function()
    local only, second = post(10, { 1 }, {}, 75), post(10, { 2 }, { duration = 2 })
    at(26 * HOUR)
    inbox({ { kind = "expired", units = 10 }, saleIn(4, 75) })
    at(27 * HOUR)
    local third = post(15, { 3 }, { duration = 1 })
    at(30 * HOUR)
    inbox({ { kind = "expired", units = 10 }, { kind = "expired", units = 10 }, saleIn(4, 75) })
    at(50 * HOUR)
    back("expired", 10)
    back("expired", 5, 10)
    sold(4, 75)
    assert.are.same({ { 4, 0, 0 }, { 0, 10, 0 }, { 0, 5, 0 } }, { counts(only), counts(second), counts(third) })
  end)
end)

describe("two postings that their mail has settled", function()
  it("change it for a mail that fits neither as they are, however long ago it was", function()
    local first, second = post(10, { 1 }, { duration = 2 }), post(15, { 2 }, { duration = 3 })
    at(15 * HOUR)
    inbox({ { kind = "expired", units = 10 }, saleIn(10), saleIn(5) })
    sold(5)
    sold(10)
    assert.are.same({ 10, 5 }, { first.sold, second.sold })
    at(33 * HOUR)
    local third, fourth = post(10, { 3 }, { duration = 2 }), post(15, { 4 }, { duration = 3 })
    at(34 * HOUR)
    inbox({ { kind = "expired", units = 10 }, saleIn(10) })
    sold(10)
    assert.are.equal(15, second.sold)
    back("expired", 10)
    assert.are.same({ { 0, 10, 0 }, { 15, 0, 0 }, { 10, 0, 0 }, { 0, 0, 0 } },
      { counts(first), counts(second), counts(third), counts(fourth) })
  end)
end)

describe("a mail that several have to make way for", function()
  it("finds its place among sales alike and a part of another", function()
    post(5, { 1 }, { duration = 1 })
    sales:auctionCancelled(1)
    at(4 * HOUR)
    post(15, { 2 }, { duration = 3 })
    at(5 * HOUR)
    sales:auctionCancelled(2)
    local whole = post(10, { 3 }, { duration = 1 })
    post(15, { 4, 5, 6 }, { duration = 1, auctions = 3, auctionPrice = 302 })
    at(8 * HOUR)
    post(3, { 7, 8, 9 }, { duration = 2, auctions = 3 })
    at(40 * HOUR)
    local all = { saleIn(11), saleIn(1), saleIn(1), saleIn(1) }
    for kind, held in pairs({ cancelled = { 5, 4 }, expired = { 10, 5, 5, 5 } }) do
      for _, count in ipairs(held) do
        table.insert(all, { kind = kind, units = count })
      end
    end
    inbox(all)
    back("cancelled", 4)
    sold(1)
    back("expired", 5)
    back("cancelled", 5)
    sold(11)
    sold(1)
    back("expired", 5)
    sold(1)
    -- Both of its stacks are taken at once.
    for stack = 1, 2 do
      sales:mailTaken(MAIN, { kind = "expired", name = NAME, itemID = SILK_ID, quantity = 5, signature = "two",
        inInbox = 2, mailUnits = 10, mailTake = "loot", take = tostring(stack), isFull = true })
    end
    sales:inboxChanged(function() return 0 end)
    assert.are.same({ 0, 10, 0 }, counts(whole))
    local totals = sales:itemTotals(MAIN)[1]
    assert.are.same({ 14, 20, 9 }, { totals.sold, totals.expired, totals.cancelled })
  end)
end)

describe("a mail that doesn't fit the postings still open", function()
  it("has enough left to be tried on the others", function()
    post(5, { 1 })
    at(0.2 * HOUR)
    post(15, { 2 }, { duration = 1 })
    at(0.4 * HOUR)
    post(20, { 3 }, { duration = 3 })
    at(0.8 * HOUR)
    post(5, { 4 }, { duration = 3 })
    at(0.9 * HOUR)
    post(15, { 5 }, { duration = 1 })
    -- The inbox with these returns, and sales.
    local function there(returns, sales_)
      local all = {}
      for _, count in ipairs(returns) do
        table.insert(all, { kind = "expired", units = count })
      end
      for _, count in ipairs(sales_ or {}) do
        table.insert(all, saleIn(count))
      end
      inbox(all)
    end
    at(5.6 * HOUR)
    there({ 10, 5, 10, 5 }, { 2, 5 })
    at(5.7 * HOUR)
    look({ 3, 4 })
    at(9.7 * HOUR)
    sold(5)
    back("expired", 5)
    back("expired", 10, 10, true)
    sold(2)
    there({ 10, 5 })
    back("expired", 5, 10, true)
    there({ 5, 5 })
    back("expired", 5)
    at(22.9 * HOUR)
    look({ 3 })
    at(23 * HOUR)
    post(20, { 6 })
    at(48 * HOUR)
    there({ 5, 10, 10, 10, 10 }, { 3 })
    for _ = 1, 2 do
      back("expired", 10, 10, true)
    end
    sold(3)
    back("expired", 10, 10, true)
    there({ 5, 10 })
    back("expired", 5, 5, true)
    back("expired", 10, 10, true)
    local totals = sales:itemTotals(MAIN)[1]
    assert.are.same({ 10, 70 }, { totals.sold, totals.expired })
  end)

  it("has as good as all of it for those open, when they can have it", function()
    local unit, stack = { duration = 3, pricedBy = "unit" }, { auctionPrice = 60, pricedBy = "buyout" }
    post(15, { 1 }, { duration = 1 }, 75)
    at(0.1 * HOUR)
    post(20, { 2 }, unit)
    at(2.5 * HOUR)
    post(20, { 3 }, unit, 75)
    at(2.7 * HOUR)
    back("expired", 15, 15, true)
    sold(7)
    at(2.8 * HOUR)
    look({ 2, 3 })
    at(3 * HOUR)
    stack.auctions = 2
    post(2, { 4, 5 }, stack)
    at(5.5 * HOUR)
    sales:auctionCancelled(3)
    at(5.6 * HOUR)
    sold(1)
    back("cancelled", 20, 20, true)
    at(5.8 * HOUR)
    stack.auctions = 3
    post(3, { 6, 7, 8 }, stack)
    at(16.3 * HOUR)
    inbox({ saleIn(13), saleIn(1), saleIn(1), saleIn(1), saleIn(1) })
    for _ = 1, 4 do
      sold(1)
    end
    sold(13)
    assert.are.equal(25, sales:itemTotals(MAIN)[1].sold)
  end)
end)

describe("a look that contradicts the mails of many postings", function()
  it("costs little, and the looks after it put right what it had no time for", function()
    local all, up = {}, {}
    for index = 1, 60 do
      local id = 4 * index
      all[index] = post(20, { id - 3, id - 2, id - 1, id }, { auctions = 4, auctionPrice = 300, duration = 3 })
      table.insert(up, id - 1)
      table.insert(up, id)
    end
    at(HOUR)
    for _ = 1, #all do
      back("cancelled", 5)
      sold(5)
    end
    local function contradicted()
      local count = 0
      for _, posting in ipairs(all) do
        count = count + (posting.quantity - posting.sold - posting.cancelled < 10 and 1 or 0)
      end
      return count
    end
    assert.is_true(contradicted() > 20)
    for each = 1, 12 do
      at(2 * HOUR + each * MINUTE)
      local started = os.clock()
      look(up)
      assert.is_true(os.clock() - started < 0.5)
    end
    assert.are.equal(0, contradicted())
  end)
end)

describe("a look that contradicts the mails of two postings at once", function()
  it("leaves no mail out for it", function()
    local function stacks(seconds, auctionIDs, duration)
      at(seconds)
      post(5 * #auctionIDs, auctionIDs, { auctions = #auctionIDs, auctionPrice = 300, duration = duration })
    end
    stacks(0, { 1, 2, 3 }, 2)
    stacks(58, { 4, 5, 6 }, 1)
    stacks(3387, { 7 }, 1)
    at(4443)
    sold(5)
    stacks(4556, { 8, 9 }, 1)
    stacks(4705, { 10 }, 1)
    at(4734)
    sales:auctionCancelled(10)
    at(4770)
    sales:auctionCancelled(6)
    at(4845)
    sold(5)
    back("cancelled", 5)
    sold(5)
    at(6703)
    sales:auctionCancelled(4)
    at(7084)
    look({ 1, 5, 6, 8, 9 })
    at(12423)
    back("cancelled", 5)
    for _ = 1, 4 do
      back("expired", 5)
    end
    sold(5)
    local totals = sales:itemTotals(MAIN)[1]
    assert.are.same({ 20, 20, 10 }, { totals.sold, totals.expired, totals.cancelled })
  end)
end)

describe("a posting nothing better was found for", function()
  local Settling = ns.Settling

  -- Of `count` alike postings, all sold, the auctions of the last are seen still
  -- up. Whether it is done with after a look with `left` to try, and whether it
  -- is still to be tried. More postings take more to try.
  local function lookedAt(count, left)
    local postings = {}
    for index = 1, count do
      at(index)
      postings[index] = post(10, { 2 * index - 1, 2 * index }, { auctions = 2, duration = 3 })
    end
    for index = 1, 2 * count do
      at(HOUR + index)
      sold(5)
    end
    at(2 * HOUR)
    look({ 2 * count - 1, 2 * count })
    local posting, again = postings[count], Settling.newLook()
    local known = { failed = { [posting] = true }, tried = {} }
    again.group.left = left
    Settling.seatAgain(postings, posting, known, function() end, again)
    return { isDone = known.tried[posting] ~= nil, isToTry = known.failed[posting] ~= nil }
  end

  it("waits for new evidence, even when all there was to try was used up", function()
    assert.are.same({ isDone = true, isToTry = false }, lookedAt(5, Settling.SHARE_AGAIN))
  end)

  it("waits for it when less than a whole share was more than enough", function()
    assert.are.same({ isDone = true, isToTry = false }, lookedAt(2, Settling.SHARE_AGAIN * 1.5))
  end)

  it("is tried again when less than a whole share was used up", function()
    assert.are.same({ isDone = false, isToTry = true }, lookedAt(5, Settling.SHARE_AGAIN * 1.5))
  end)
end)

describe("the mail of four auctions at one price, taken the day after", function()
  it("all finds its auction, though most of the seatings tried fit less", function()
    for index, auction in ipairs({ { 0.5, 15 }, { 4.5, 20 }, { 7.5, 5, true }, { 10, 10, true } }) do
      local hours, quantity, isCancelled = unpack(auction)
      at(hours * HOUR)
      post(quantity, { index }, { duration = 3, auctionPrice = 60 * quantity, pricedBy = "unit" })
      at(hours * HOUR + 600)
      sales:auctionCancelled(isCancelled and index or nil)
    end
    for index, mail in ipairs({
      { "sold", 6 }, { "sold", 2 }, { "sold", 14 }, { "sold", 13 }, { "cancelled", 2 }, { "sold", 2 }, { "sold", 6 },
      { "cancelled", 5 },
    }) do
      local kind, count = unpack(mail)
      at(40 * HOUR + index)
      if kind == "sold" then
        sold(count)
      else
        back(kind, count)
      end
    end
    local totals = sales:itemTotals(MAIN)[1]
    assert.are.same({ 43, 0, 7 }, { totals.sold, totals.expired, totals.cancelled })
  end)
end)

describe("postings of many auctions, all asked to be cancelled", function()
  it("cost little when a mail is taken that fits none of the cancels", function()
    local count, extra = 100, { auctions = 100, duration = 3, auctionPrice = 300, pricedBy = "buyout" }
    for index = 1, 3 do
      local auctionIDs = {}
      for each = 1, count do
        auctionIDs[each] = 1000 * index + each
      end
      at(index)
      local posting = post(5 * count, auctionIDs, extra)
      posting.mails, posting.cancels = {}, {}
      for each = 1, count do
        posting.cancels[each] = { id = auctionIDs[each], at = postedAt + each * 90 }
        -- The last has had no mail yet.
        if index < 3 then
          local kind = each % 2 == 0 and "cancelled" or "expired"
          posting.mails[each] = { kind = kind, units = 5, at = postedAt + each * MINUTE }
          posting[kind] = posting[kind] + 5
        end
      end
    end
    at(30 * HOUR)
    local started = os.clock()
    for _ = 1, 3 do
      back("expired", 5)
    end
    assert.is_true(os.clock() - started < 1)
    assert.are.equal(5 * count + 15, sales:itemTotals(MAIN)[1].expired)
  end)
end)

describe("evidence that fits nothing", function()
  it("costs little, however many postings are open", function()
    for index = 1, 200 do
      post(1 + index % 20, { index }, { duration = 3 })
    end
    at(HOUR)
    local started = os.clock()
    sold(7, 59)
    sold(5000)
    back("expired", 5000)
    assert.is_true(os.clock() - started < 1)
    assert.are.same({ 0, 0, 0 }, { sales:itemTotals(MAIN)[1].sold, sales:itemTotals(MAIN)[1].expired, 0 })
  end)
end)
