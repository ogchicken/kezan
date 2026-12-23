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
-- Takes `units` silk of a returned mail that held `mailUnits`, or as many.
local function back(kind, units, mailUnits)
  mails = mails + 1
  sales:mailTaken(MAIN, {
    kind = kind, name = NAME, itemID = SILK_ID, quantity = units, signature = "mail " .. mails, inInbox = 1,
    mailUnits = mailUnits or units,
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
