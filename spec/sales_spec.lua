local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN = "Farmer-Realm"
local ALT = "Fizzle-Realm"
local SILK_ID = 4306
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")
local LOTUS_ID = 13468
local LOTUS = trackerSupport.itemLink(LOTUS_ID, "Black Lotus")
local DAY = 86400

-- A white item worth `vendorValue` copper at a vendor and nothing on the AH.
local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

-- The share of each session in a posting, by start time, and the units no
-- session gave.
local function sharesOf(posting)
  local shares, given = {}, 0
  for _, share in ipairs(posting.shares) do
    shares[tonumber(share.session:match("|(%d+)$"))] = share.units
    given = given + share.units
  end
  return shares, posting.quantity - given
end

-- The newest stopped session's detail.
local function newestDetail(built)
  return built:sessionDetail(built:history()[1].key)
end

-- The figures of the stopped session that started at `startedAt`.
local function figuresOf(sales, built, startedAt)
  for _, row in ipairs(built:history()) do
    local detail = built:sessionDetail(row.key)
    if detail.startedAt == startedAt then
      return sales:sessionFigures(detail.character, detail.startedAt, detail.items, detail.stopValues,
        detail.repricedAt)
    end
  end
  return nil
end

-- An auction of `quantity` Silk Cloth that came back, as a mail taken,
-- and its mail gone from the inbox.
local function silkCameBack(sales, kind, quantity)
  sales:mailTaken(MAIN, {
    kind = kind, name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = quantity,
    signature = kind .. " silk " .. quantity, inInbox = 1,
  })
  sales:inboxChanged(function() return 0 end)
end

-- A tracker and sales record with Silk Cloth worth 50 copper a unit and
-- Black Lotus 4000.
local function newSales()
  local itemFacts = trackerSupport.fakeItemFacts({
    [SILK] = vendorItem(SILK_ID, 50),
    [LOTUS] = vendorItem(LOTUS_ID, 4000),
  })
  return support.newSales({ itemFacts = itemFacts })
end

-- Estimated versus sold (#51, ADR 0007): postings tied to the sessions
-- that looted them, and the sales, expiries and cancellations that follow.
describe("estimated versus sold", function()
  describe("tying postings to sessions", function()
    it("takes units from the oldest session first, each capped at what it looted", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.lootSession(built, ports.clock, 5000, SILK, 30)

      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60))

      local shares, unattributed = sharesOf(posting)
      assert.are.same({ [1000] = 20, [5000] = 20 }, shares)
      assert.are.equal(0, unattributed)
    end)

    it("leaves what no session looted unattributed", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.lootSession(built, ports.clock, 5000, SILK, 30)

      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 80, 60))

      local shares, unattributed = sharesOf(posting)
      assert.are.same({ [1000] = 20, [5000] = 30 }, shares)
      assert.are.equal(30, unattributed)
    end)

    it("gives a later posting only what earlier postings left", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.lootSession(built, ports.clock, 5000, SILK, 30)

      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 25, 60))
      local second = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60))

      local shares, unattributed = sharesOf(second)
      assert.are.same({ [5000] = 25 }, shares)
      assert.are.equal(15, unattributed)
    end)

    it("ties only the character's own sessions, and the current session too", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      ports.clock.set(5000)
      built:start("Duskwood")
      built:chatLine("loot", "You receive loot: " .. SILK .. "x5")

      local alts = support.postNow(sales, support.post(ALT, SILK_ID, "Silk Cloth", 10, 60))
      local mine = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 30, 60))

      local altShares, altUnattributed = sharesOf(alts)
      assert.are.same({}, altShares)
      assert.are.equal(10, altUnattributed)
      local shares, unattributed = sharesOf(mine)
      assert.are.same({ [1000] = 20, [5000] = 5 }, shares)
      assert.are.equal(5, unattributed)
    end)

    it("gives units that came back to the next posting again", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      sales:mailTaken(MAIN, {
        kind = "expired", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = 20,
        signature = "expired silk", inInbox = 1,
      })
      sales:inboxChanged(function() return 0 end)

      local repost = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 55))

      assert.are.same({ [1000] = 20 }, (sharesOf(repost)))
    end)
  end)

  describe("posts", function()
    it("keeps a post only once the auction house confirms it", function()
      local sales = newSales()

      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      assert.are.equal(0, #sales:openListings(MAIN))

      sales:auctionCreated(7001)
      local listings = sales:openListings(MAIN)
      assert.are.equal(1, #listings)
      assert.are.equal(20, listings[1].quantity)
    end)

    it("takes the deposit paid after a post as its deposit, which confirms it too", function()
      local sales = newSales()

      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { expectedDeposit = 300 }))
      local posting = sales:moneyChanged(MAIN, -300, "auction")
      sales:auctionCreated(7001)

      assert.are.equal(300, posting.deposit)
      assert.are.same({ 7001 }, posting.auctionIDs)
      assert.are.equal(1, #sales:openListings(MAIN))
    end)

    it("ties no deposit that isn't the post's, nor one paid away from the auction house", function()
      local sales = newSales()

      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { expectedDeposit = 300 }))

      assert.is_nil(sales:moneyChanged(MAIN, -5000, "auction"))
      assert.is_nil(sales:moneyChanged(MAIN, -300, "repair"))
      assert.are.equal(0, #sales:openListings(MAIN))
    end)

    it("waits again for a post the player confirms after a warning, and keeps it once", function()
      local sales, _, ports = newSales()
      local post = support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60)

      sales:postStarted(post)
      ports.clock.set(ports.clock.now() + 25)
      sales:postConfirmed(post)
      ports.clock.set(ports.clock.now() + 25)
      sales:auctionCreated(7001)
      sales:auctionCreated(7002)

      assert.are.equal(1, #sales:openListings(MAIN))
    end)

    it("drops a post the auction house refused, or never confirmed", function()
      local sales, _, ports = newSales()

      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      sales:postFailed()
      sales:postStarted(support.post(MAIN, LOTUS_ID, "Black Lotus", 1, 90000))
      ports.clock.set(ports.clock.now() + 31)
      sales:auctionCreated(7001)

      assert.are.equal(0, #sales:openListings(MAIN))
    end)

    -- A moment of the game's clock: what one call of the client's does has one.
    local function warnedPost(sales, price, isTold, moment)
      local post = support.post(MAIN, SILK_ID, "Silk Cloth", 20, price)
      if isTold == "before" then
        sales:postWarned(moment)
      end
      sales:postStarted(post, moment)
      if isTold == "after" then
        sales:postWarned(moment)
      end
      return post
    end

    for _, when in ipairs({ "before", "after" }) do
      it("makes no posting of one warned about and dismissed, told " .. when .. " the post", function()
        local sales = newSales()

        warnedPost(sales, 999, when, 1)
        warnedPost(sales, 60, nil, 2)
        sales:auctionCreated(7001)

        local listings = sales:openListings(MAIN)
        assert.are.same({ 1, 60 }, { #listings, listings[1].unitPrice })
      end)

      it("keeps one warned about once the player confirms it, told " .. when .. " the post", function()
        local sales = newSales()

        warnedPost(sales, 60, nil, 1)
        sales:postConfirmed(warnedPost(sales, 999, when, 2))
        sales:auctionCreated(7001)
        sales:auctionCreated(7002)

        local listings = sales:openListings(MAIN)
        assert.are.same({ 2, 999, 60 }, { #listings, listings[1].unitPrice, listings[2].unitPrice })
      end)
    end

    it("drops the post an error is of, told before it was seen", function()
      local sales = newSales()

      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60), 1)
      sales:postFailed(2)
      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 61), 2)
      sales:auctionCreated(7001)
      sales:auctionCreated(7002)

      local listings = sales:openListings(MAIN)
      assert.are.same({ 1, 60 }, { #listings, listings[1].unitPrice })
    end)

    it("keeps one posting for an item post that makes several auctions", function()
      local sales = newSales()

      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 3, 60, { auctions = 3 }))
      sales:auctionCreated(1)
      sales:auctionCreated(2)
      sales:auctionCreated(3)
      sales:postStarted(support.post(MAIN, LOTUS_ID, "Black Lotus", 1, 90000))
      sales:auctionCreated(4)

      local listings = sales:openListings(MAIN)
      assert.are.equal(2, #listings)
      assert.are.equal("Black Lotus", listings[1].name)
      assert.are.equal(3, listings[2].quantity)
    end)
  end)

  describe("commodities and items", function()
    it("prices a commodity per unit", function()
      local units, unitPrice, auctions = support.postedUnits({ commodity = true, quantity = 20, unitPrice = 60 })

      assert.are.same({ 20, 60, 1 }, { units, unitPrice, auctions })
    end)

    it("prices an item per stack, normalised to per unit", function()
      local units, unitPrice, auctions = support.postedUnits({ quantity = 1, stackSize = 5, buyout = 1000, bid = 800 })

      assert.are.same({ 5, 200, 1 }, { units, unitPrice, auctions })
    end)

    it("posts an item several times as one auction each, at the bid when there is no buyout", function()
      local units, unitPrice, auctions = support.postedUnits({ quantity = 3, stackSize = 1, bid = 4500 })

      assert.are.same({ 3, 4500, 3 }, { units, unitPrice, auctions })
    end)

    it("matches the sale of a stack to its posting by the price per unit", function()
      local sales = newSales()
      local units, unitPrice = support.postedUnits({ quantity = 1, stackSize = 5, buyout = 1000 })
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", units, unitPrice))

      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 1000))

      assert.are.equal(5, sale.matched)
    end)

    it("matches an item sold on a bid by its buyout", function()
      local sales = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 5, 200))

      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 900, { buyout = 1000 }))

      assert.are.equal(5, sale.matched)
      assert.are.equal(900 - 45, sale.received)
    end)
  end)

  describe("sales", function()
    it("matches a sale whose invoice has no readable sale price by its buyout", function()
      local sales = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 70))
      local wanted = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      local mail = support.saleMail("Silk Cloth", 20, 1200)
      mail.bid = nil

      local sale = support.collect(sales, MAIN, mail)

      assert.are.equal(20, sale.matched)
      assert.are.equal(20, wanted.sold)
    end)

    it("matches a sale to the posting by character, item name and unit price", function()
      local sales = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 70))
      local wanted = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.postNow(sales, support.post(ALT, SILK_ID, "Silk Cloth", 20, 60))

      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))

      assert.are.equal(20, sale.matched)
      assert.are.equal(SILK_ID, sale.itemID)
      assert.are.equal(20, wanted.sold)
      assert.are.equal(1200 - 60, wanted.received)
    end)

    it("settles the oldest of identical postings first", function()
      local sales, _, ports = newSales()
      local first = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 10, 60))
      ports.clock.set(ports.clock.now() + 60)
      local second = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 10, 60))

      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 600))

      assert.are.equal(10, first.sold)
      assert.are.equal(0, second.sold)
    end)

    it("splits a posting when only part of it sold", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))

      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))

      assert.are.equal(5, posting.sold)
      local listings = sales:openListings(MAIN)
      assert.are.equal(15, listings[1].quantity)
    end)

    it("records a sale it can't match, with nothing matched", function()
      local sales = newSales()

      local sale = support.collect(sales, MAIN, support.saleMail("Runecloth", 20, 4000))

      assert.are.equal(0, sale.matched)
      assert.are.equal("Runecloth", sales:recentEvents(MAIN)[1].name)
    end)

    it("counts a sale once its money arrives, not when the take is asked", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))

      sales:mailTaken(MAIN, support.saleMail("Silk Cloth", 20, 1200))

      assert.are.equal(0, posting.sold)
      assert.are.equal(0, #sales:recentEvents(MAIN))
    end)

    it("counts the same mail's money once, however often it is taken", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60))
      local mail = support.saleMail("Silk Cloth", 20, 1200, { take = "1|3|mail" })

      -- An open-all addon asks for the money twice before the server
      -- answers, and again after the inbox changed; the money comes once.
      sales:mailTaken(MAIN, mail)
      sales:mailTaken(MAIN, mail)
      local retried = {}
      for field, value in pairs(mail) do
        retried[field] = value
      end
      retried.take = "1|4|mail"
      sales:mailTaken(MAIN, retried)
      sales:moneyChanged(MAIN, mail.money, "auction")

      assert.are.equal(20, posting.sold)
      assert.are.equal(1, #sales:recentEvents(MAIN))
    end)

    it("counts two identical sales twice when both their moneys arrive", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60))
      local mail = support.saleMail("Silk Cloth", 20, 1200)

      sales:mailTaken(MAIN, mail)
      sales:mailTaken(MAIN, mail)
      sales:moneyChanged(MAIN, mail.money, "auction")
      sales:moneyChanged(MAIN, mail.money, "auction")

      assert.are.equal(40, posting.sold)
      assert.are.equal(2, #sales:recentEvents(MAIN))
    end)

    it("takes no money as a sale that isn't the mail's, or comes too late", function()
      local sales, _, ports = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      local mail = support.saleMail("Silk Cloth", 20, 1200)

      sales:mailTaken(MAIN, mail)
      sales:moneyChanged(MAIN, mail.money + 1, "loot")
      ports.clock.set(ports.clock.now() + 31)
      sales:moneyChanged(MAIN, mail.money, "auction")

      assert.are.equal(0, posting.sold)
    end)
  end)

  describe("expiries and cancellations", function()
    local function returned(kind, quantity, signature, inInbox)
      return {
        kind = kind, name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = quantity,
        signature = signature, inInbox = inInbox,
      }
    end

    it("returns the units of an expired auction to unsold once its mail is taken", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))

      sales:mailTaken(MAIN, returned("expired", 20, "expired silk 20", 1))
      assert.are.equal(0, posting.expired)
      sales:inboxChanged(function() return 0 end)

      assert.are.equal(20, posting.expired)
      assert.are.equal(0, #sales:openListings(MAIN))
      assert.are.equal("expired", sales:recentEvents(MAIN)[1].kind)
    end)

    it("counts a cancelled auction apart from an expired one", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))

      sales:mailTaken(MAIN, returned("cancelled", 20, "cancelled silk 20", 1))
      sales:inboxChanged(function() return 0 end)

      assert.are.equal(20, posting.cancelled)
      assert.are.equal(0, posting.expired)
    end)

    it("counts a returned mail once, however often its item is taken", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60))
      local inbox = 2 -- two identical expired mails

      -- The first is asked for twice, then the inbox changes without it,
      -- and it is asked for again before it goes.
      sales:mailTaken(MAIN, returned("expired", 10, "expired silk 10", inbox))
      sales:mailTaken(MAIN, returned("expired", 10, "expired silk 10", inbox))
      sales:inboxChanged(function() return inbox end)
      inbox = 1
      sales:inboxChanged(function() return inbox end)

      assert.are.equal(10, posting.expired)

      sales:mailTaken(MAIN, returned("expired", 10, "expired silk 10", inbox))
      inbox = 0
      sales:inboxChanged(function() return inbox end)

      assert.are.equal(20, posting.expired)
    end)

    it("leaves units sold, expired and listed in one posting", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 3, 4500, { auctions = 3 }))

      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 1, 4500))
      sales:mailTaken(MAIN, returned("expired", 1, "expired silk 1", 1))
      sales:inboxChanged(function() return 0 end)

      assert.are.same({ 1, 1, 0 }, { posting.sold, posting.expired, posting.cancelled })
      assert.are.equal(1, sales:openListings(MAIN)[1].quantity)
    end)

    it("counts two identical returned mails taken in one inbox update", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60, { auctions = 2 }))

      -- An open-all addon takes the second mail after the first has left
      -- the client's inbox, before Kezan sees the inbox change.
      sales:mailTaken(MAIN, returned("expired", 20, "expired silk 20", 2))
      sales:mailTaken(MAIN, returned("expired", 20, "expired silk 20", 1))
      sales:inboxChanged(function() return 1 end)
      sales:inboxChanged(function() return 0 end)

      assert.are.equal(40, posting.expired)
    end)

    it("counts both when the inbox update comes only after both mails left", function()
      local sales = newSales()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 40, 60, { auctions = 2 }))

      sales:mailTaken(MAIN, returned("expired", 20, "expired silk 20", 2))
      sales:mailTaken(MAIN, returned("expired", 20, "expired silk 20", 1))
      sales:inboxChanged(function() return 0 end)

      assert.are.equal(40, posting.expired)
    end)
  end)

  describe("mail taken in another order than the auctions ended", function()
    local HOUR = 3600

    local function returnedSilk(sales, kind)
      sales:mailTaken(MAIN, {
        kind = kind, name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = 20,
        signature = kind .. " silk 20", inInbox = 1,
      })
      sales:inboxChanged(function() return 0 end)
    end

    -- Two sessions loot 20 silk each; A posts 20 at 60c for 8 hours, and
    -- two hours later B posts 20 at 55c for 8 hours.
    local function twoPostings()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.lootSession(built, ports.clock, 5000, SILK, 20)
      local postedAt = 1000000
      ports.clock.set(postedAt)
      local a = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 2 }))
      ports.clock.set(postedAt + 2 * HOUR)
      local b = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 55, { duration = 2 }))
      return sales, built, ports, a, b, postedAt
    end

    it("gives an expiry to the posting that ended last, not the oldest", function()
      local sales, built, ports, a, b, postedAt = twoPostings()
      ports.clock.set(postedAt + 15 * HOUR)

      -- A sold; B expired. The expiry's mail is taken before the sale's.
      returnedSilk(sales, "expired")
      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))

      assert.are.same({ 20, 0 }, { a.sold, a.expired })
      assert.are.same({ 0, 20 }, { b.sold, b.expired })
      assert.are.equal(20, sale.matched)
      assert.are.same({}, sales:awaitingMail(MAIN))
      assert.are.equal(0.5, sales:itemTotals(MAIN)[1].sellThrough)
      local old, new = figuresOf(sales, built, 1000), figuresOf(sales, built, 5000)
      assert.are.same({ 20, 0, 0 }, { old.sold, old.expired, old.open })
      assert.are.same({ 0, 20, 0 }, { new.sold, new.expired, new.open })
    end)

    it("gives an expiry only to a posting whose auction has ended", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      a.duration = 3 -- A lasts 24 hours and is still up.
      ports.clock.set(postedAt + 15 * HOUR)

      returnedSilk(sales, "expired")

      assert.are.same({ 0, 20 }, { a.expired, b.expired })
      assert.are.equal(1, #sales:openListings(MAIN))
    end)

    it("gives a cancellation to the posting whose auction the player cancelled", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      a.auctionIDs, b.auctionIDs = { 7001 }, { 7002 }
      ports.clock.set(postedAt + 3 * HOUR)

      sales:auctionCancelled(7002)
      returnedSilk(sales, "cancelled")

      assert.are.same({ 0, 20 }, { a.cancelled, b.cancelled })
      assert.are.equal(60, sales:openListings(MAIN)[1].unitPrice)
    end)

    it("moves a return guessed onto a posting that then sells to another open posting", function()
      local sales, built, ports, a, b, postedAt = twoPostings()
      ports.clock.set(postedAt + 3 * HOUR)

      -- B is cancelled with no auction ID known: the return goes to the
      -- oldest open posting, A. Then A sells at its own price.
      returnedSilk(sales, "cancelled")
      assert.are.equal(20, a.cancelled)
      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))

      assert.are.equal(20, sale.matched)
      assert.are.same({ 20, 0 }, { a.sold, a.cancelled })
      assert.are.same({ 0, 20 }, { b.sold, b.cancelled })
      assert.are.same({}, sales:openListings(MAIN))
      local old, new = figuresOf(sales, built, 1000), figuresOf(sales, built, 5000)
      assert.are.same({ 20, 0, 0 }, { old.sold, old.cancelled, old.open })
      assert.are.same({ 0, 20, 0 }, { new.sold, new.cancelled, new.open })
      assert.are.equal(1140, old.received)
    end)

    it("moves no return the player's cancel named", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      a.auctionIDs, b.auctionIDs = { 7001 }, { 7002 }
      ports.clock.set(postedAt + 3 * HOUR)

      sales:auctionCancelled(7001)
      returnedSilk(sales, "cancelled")
      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))

      assert.are.equal(0, sale.matched)
      assert.are.same({ 0, 20 }, { a.sold, a.cancelled })
      assert.are.same({ 0, 0 }, { b.sold, b.cancelled })
    end)

    it("uses a named cancel up with its mail, so a later cancel of another posting goes to it", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      -- A was two auctions of 10; the player cancels one of them, then B.
      a.auctions, a.auctionIDs, b.auctionIDs = 2, { 7001, 7002 }, { 7003 }
      ports.clock.set(postedAt + 3 * HOUR)
      sales:auctionCancelled(7001)
      sales:mailTaken(MAIN, {
        kind = "cancelled", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = 10,
        signature = "cancelled silk 10", inInbox = 1,
      })
      sales:inboxChanged(function() return 0 end)
      assert.are.equal(10, a.cancelled)
      assert.are.same({}, sales:awaitingMail(MAIN))

      sales:auctionCancelled(7003)
      returnedSilk(sales, "cancelled")
      assert.are.same({ 10, 20 }, { a.cancelled, b.cancelled })

      -- A's other auction sells at its own price.
      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 600))
      assert.are.equal(10, sale.matched)
      assert.are.same({}, sales:openListings(MAIN))
      assert.are.same({}, sales:awaitingMail(MAIN))
    end)

    it("counts a cancel saved with only its time once", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      b.cancelAskedAt = postedAt + 2 * HOUR
      sales = support.reload(sales)
      ports.clock.set(postedAt + 3 * HOUR)

      returnedSilk(sales, "cancelled")

      assert.are.same({ 0, 20 }, { a.cancelled, b.cancelled })
      assert.are.same({}, sales:awaitingMail(MAIN))
    end)

    it("names a cancel saved with only its time no more once some of the posting came back", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      -- A's cancel was saved as a time, and 5 of A came back cancelled
      -- since; then the player cancels B.
      a.cancelled, a.cancelAskedAt = 5, postedAt + HOUR
      sales = support.reload(sales)
      b.auctionIDs = { 7002 }
      ports.clock.set(postedAt + 3 * HOUR)
      sales:auctionCancelled(7002)
      returnedSilk(sales, "cancelled")

      assert.are.same({ 5, 20 }, { a.cancelled, b.cancelled })
    end)

    it("names no more of a cancelled commodity than came back in its mail", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      a.auctionIDs, b.auctionIDs = { 7001 }, { 7002 }
      ports.clock.set(postedAt + 3 * HOUR)
      -- 5 of A sold, its mail not yet taken; the player cancels A, then B.
      sales:auctionCancelled(7001)
      sales:auctionCancelled(7002)

      -- Open All takes the newest mails first: A's 15 back, B's 20 back,
      -- then A's sale of 5.
      for _, back in ipairs({ { 15, "A" }, { 20, "B" } }) do
        sales:mailTaken(MAIN, {
          kind = "cancelled", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = back[1],
          signature = "cancelled " .. back[2], inInbox = 1, mailUnits = back[1],
        })
        sales:inboxChanged(function() return 0 end)
      end
      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))

      assert.are.same({ 5, 15 }, { a.sold, a.cancelled })
      assert.are.equal(20, b.cancelled)
      assert.are.equal(5, sale.matched)
      assert.are.same({}, sales:awaitingMail(MAIN))
    end)

    it("gives every take of a cancelled auction's units to its posting", function()
      local sales, _, ports, a, b, postedAt = twoPostings()
      b.auctionIDs = { 7002 }
      ports.clock.set(postedAt + 3 * HOUR)
      sales:auctionCancelled(7002)

      -- B's 20 come back as two stacks of 10, taken one at a time.
      for take = 1, 2 do
        sales:mailTaken(MAIN, {
          kind = "cancelled", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = 10,
          signature = "cancelled silk stack " .. take, inInbox = 1, mailUnits = 30 - 10 * take,
        })
        sales:inboxChanged(function() return 0 end)
      end

      assert.are.same({ 0, 20 }, { a.cancelled, b.cancelled })
      assert.are.equal(1, #b.mails)
    end)

    it("never ties a session to more units than it looted when a guess moves after a repost", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      local postedAt = 1000000
      ports.clock.set(postedAt)
      -- A: the session's 20 silk for 24 hours; B: 20 bought silk for 8.
      local a = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 3 }))
      ports.clock.set(postedAt + HOUR)
      local b = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 55, { duration = 2 }))
      assert.are.same({}, b.shares)

      -- Both have ended; B's expiry is taken first and guessed onto A,
      -- which ended last, and the 20 are posted again as C.
      ports.clock.set(postedAt + 25 * HOUR)
      returnedSilk(sales, "expired")
      assert.are.equal(20, a.expired)
      local c = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 50, { duration = 1 }))
      assert.are.equal(20, c.shares[1].units)

      -- A's sale money arrives: the expiry was B's, and the session's 20
      -- are A's again, so C's 20 are no longer the session's.
      local sale = support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
      assert.are.equal(20, sale.matched)
      assert.are.same({ 20, 0 }, { a.sold, a.expired })
      assert.are.equal(20, b.expired)
      assert.are.equal(0, c.shares[1].units)

      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1000))
      local figures = figuresOf(sales, built, 1000)
      assert.are.same({ 20, 20, 0, 0 }, { figures.listed, figures.sold, figures.expired, figures.open })
    end)
  end)

  describe("session figures", function()
    it("gives none for a session with no postings", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      local detail = newestDetail(built)

      assert.is_nil(sales:sessionFigures(detail.character, detail.startedAt, detail.items))
    end)

    it("gives what sold, for how much, against the session's estimate", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 120)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 120, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 34, 34 * 60))
      sales:mailTaken(MAIN, {
        kind = "expired", name = "Silk Cloth", itemID = SILK_ID, quantity = 20, signature = "x", inInbox = 1,
      })
      sales:inboxChanged(function() return 0 end)
      local detail = newestDetail(built)

      local figures = sales:sessionFigures(detail.character, detail.startedAt, detail.items)

      assert.are.same({ 120, 34, 20, 0, 66 }, {
        figures.listed, figures.sold, figures.expired, figures.cancelled, figures.open,
      })
      assert.are.equal(34 * 60 - math.floor(34 * 60 * 0.05), figures.received)
      assert.are.equal(34 * 50, figures.estimate)
      assert.are.equal(34, figures.items[SILK_ID].sold)
    end)

    it("gives everything sold when every unit sold", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.lootSession(built, ports.clock, 5000, LOTUS, 1)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
      local oldest = built:history()[2]
      local detail = built:sessionDetail(oldest.key)

      local figures = sales:sessionFigures(detail.character, detail.startedAt, detail.items)

      assert.are.same({ 20, 20, 0 }, { figures.listed, figures.sold, figures.open })
      assert.are.equal(1000, figures.estimate)
      assert.are.equal(1200 - 60, figures.received)
      local newest = newestDetail(built)
      assert.is_nil(sales:sessionFigures(newest.character, newest.startedAt, newest.items))
    end)

    it("settles the oldest session's units first and splits the money between sessions", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 10)
      support.lootSession(built, ports.clock, 5000, SILK, 10)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 61))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 15, 915, { consignment = 0 }))

      local newest, oldest = built:history()[1], built:history()[2]
      local old = built:sessionDetail(oldest.key)
      local new = built:sessionDetail(newest.key)
      local oldFigures = sales:sessionFigures(old.character, old.startedAt, old.items)
      local newFigures = sales:sessionFigures(new.character, new.startedAt, new.items)

      assert.are.same({ 10, 5 }, { oldFigures.sold, newFigures.sold })
      assert.are.equal(915, oldFigures.received + newFigures.received)
      assert.are.equal(610, oldFigures.received)
    end)
  end)

  describe("each share's own counters", function()
    it("are the same whichever mail of the posting came first, units posted again too", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 5)
      support.lootSession(built, ports.clock, 5000, SILK, 5)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 10, 60))

      -- Three come back from the oldest session's units, and are posted
      -- again at another price; then the rest of the first posting sells.
      silkCameBack(sales, "cancelled", 3)
      local repost = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 3, 55))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 7, 7 * 60, { consignment = 0 }))

      -- As with the sale first: the oldest session's sold, and what came back,
      -- and was posted again, is the other's.
      assert.are.same({ [1000] = 0, [5000] = 3 }, (sharesOf(repost)))
      local old, new = figuresOf(sales, built, 1000), figuresOf(sales, built, 5000)
      assert.are.same({ 5, 5, 0, 0 }, { old.listed, old.sold, old.cancelled, old.open })
      assert.are.same({ 8, 2, 3, 3 }, { new.listed, new.sold, new.cancelled, new.open })
      assert.are.equal(300, old.received)
      assert.are.equal(120, new.received)
    end)

    it("never gives a session more units to post than it looted", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 5)
      support.lootSession(built, ports.clock, 5000, SILK, 5)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 10, 60))
      silkCameBack(sales, "cancelled", 3)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 3, 55))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 7, 7 * 60))

      local later = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 4, 50))

      local shares, unattributed = sharesOf(later)
      assert.are.same({}, shares)
      assert.are.equal(4, unattributed)
    end)

    it("give a session no more than it looted when units it had back are the unattributed ones", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 17)
      local first = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      silkCameBack(sales, "expired", 17)
      local repost = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 17, 55))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 17, 17 * 55))

      -- The three that sold are the session's, so three of those that came back
      -- weren't, and yet all of its seventeen have sold in the second posting.
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 3 * 60))

      assert.are.same({ 3, 17 }, { first.sold, first.expired })
      assert.are.equal(17, repost.sold)
      local _, key = next(repost.shares)
      assert.are.equal(17, sales:unitsTaken(SILK_ID)[SILK_ID][key.session])
    end)

    it("takes a return from the oldest session with units still out, after a partial sale", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 10)
      support.lootSession(built, ports.clock, 5000, SILK, 10)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 25, 60))

      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 8, 8 * 60))
      silkCameBack(sales, "expired", 6)

      local old, new = figuresOf(sales, built, 1000), figuresOf(sales, built, 5000)
      assert.are.same({ 8, 2, 0 }, { old.sold, old.expired, old.open })
      assert.are.same({ 0, 4, 6 }, { new.sold, new.expired, new.open })
    end)

    it("gives postings saved before shares kept counters the counters they were read as, once", function()
      local key1, key5 = "Farmer-Realm|1000", "Farmer-Realm|5000"
      local savedState = {
        sales = {
          nextId = 2,
          events = {},
          postings = {
            {
              id = 1, character = MAIN, itemID = SILK_ID, link = SILK, name = "Silk Cloth",
              quantity = 25, unitPrice = 61, duration = 2, postedAt = 900000,
              sold = 12, expired = 3, cancelled = 2, received = 732,
              shares = { { session = key1, units = 10 }, { session = key5, units = 10 } },
            },
          },
        },
      }
      local sales = support.newSales({ savedState = savedState })

      sales:saved()
      local shares = savedState.sales.postings[1].shares
      assert.is_true(savedState.sales.shareCounters)
      assert.are.same({ session = key1, units = 10, sold = 10, expired = 0, cancelled = 0, received = 610 }, shares[1])
      assert.are.same({ session = key5, units = 10, sold = 2, expired = 3, cancelled = 2, received = 122 }, shares[2])

      -- A later return goes to the oldest share with a unit out.
      silkCameBack(sales, "cancelled", 1)
      assert.are.same({ 2, 3, 3 }, { shares[2].sold, shares[2].expired, shares[2].cancelled })
      assert.are.same({ 10, 0, 0 }, { shares[1].sold, shares[1].expired, shares[1].cancelled })

      -- One that lost a counter since is given all of them again.
      shares[1].expired = nil
      support.newSales({ savedState = savedState }):saved()
      assert.are.same({ 10, 0, 0 }, { shares[1].sold, shares[1].expired, shares[1].cancelled })
    end)
  end)

  describe("listings and mail awaited", function()
    local HOUR = 3600

    it("lists a posting until its auction ends, then as awaiting mail", function()
      local sales, _, ports = newSales()
      local postedAt = ports.clock.now()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 2 }))

      ports.clock.set(postedAt + 7 * HOUR)
      assert.are.equal(1, #sales:openListings(MAIN))
      assert.are.equal(0, #sales:awaitingMail(MAIN))

      ports.clock.set(postedAt + 9 * HOUR)
      assert.are.equal(0, #sales:openListings(MAIN))
      local awaiting = sales:awaitingMail(MAIN)
      assert.are.equal(1, #awaiting)
      assert.are.same({ 20, postedAt + 8 * HOUR }, { awaiting[1].quantity, awaiting[1].endsAt })
    end)

    it("gives the units over whose mail Kezan hasn't seen, for net worth", function()
      local sales, _, ports = newSales()
      local postedAt = ports.clock.now()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 2 }))
      assert.are.same({}, sales:endedUnseen(MAIN, {}))

      ports.clock.set(postedAt + 9 * HOUR)
      local ended = sales:endedUnseen(MAIN, {})
      assert.are.same({ SILK_ID, 20 }, { ended[1].itemID, ended[1].quantity })
      assert.are.same({}, sales:endedUnseen("Other-Realm", {}))

      -- Its mail in the inbox: the gold or the units there count instead.
      local mail = { kind = "expired", itemID = SILK_ID, name = "Silk Cloth", units = 20, at = ports.clock.now() }
      assert.are.same({}, sales:endedUnseen(MAIN, { mail }))

      -- A look at the whole inbox well after its end that shows no mail of it:
      -- lost track of.
      ports.clock.set(postedAt + 11 * HOUR)
      sales:inboxSeen(MAIN, {}, false)
      assert.are.same({}, sales:endedUnseen(MAIN, {}))
    end)

    it("gives none longer ago than a mail is kept", function()
      local sales, _, ports = newSales()
      local postedAt = ports.clock.now()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 2 }))

      ports.clock.set(postedAt + 40 * 24 * HOUR)

      assert.are.same({}, sales:endedUnseen(MAIN, {}))
    end)

    it("gives each duration its hours, and the longest when it is unknown", function()
      local sales, _, ports = newSales()
      local postedAt = ports.clock.now()
      for duration = 1, 3 do
        support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", duration, 60, { duration = duration }))
      end
      local unknown = support.post(MAIN, SILK_ID, "Silk Cloth", 4, 60)
      unknown.duration = nil
      support.postNow(sales, unknown)

      -- The durations the auction house offers on Forever: 2, 8 and 24
      -- hours.
      local hours = {}
      for _, posting in ipairs(sales:openListings(MAIN)) do
        hours[posting.quantity] = (posting.endsAt - postedAt) / HOUR
      end
      assert.are.same({ 2, 8, 24, 24 }, hours)

      ports.clock.set(postedAt + 10 * HOUR)
      assert.are.equal(2, #sales:openListings(MAIN))
      assert.are.equal(2, #sales:awaitingMail(MAIN))
    end)

    it("takes when an auction ends from the owned auctions when they say", function()
      local sales, _, ports = newSales()
      local postedAt = ports.clock.now()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 2 }))
      posting.auctionIDs = { 7001 }

      ports.clock.set(postedAt + 7 * HOUR)
      sales:ownedAuctions(MAIN, { { auctionID = 7001, itemID = SILK_ID, active = true, timeLeftSeconds = 3 * HOUR } })

      ports.clock.set(postedAt + 9 * HOUR)
      assert.are.equal(1, #sales:openListings(MAIN))
      ports.clock.set(postedAt + 11 * HOUR)
      assert.are.equal(0, #sales:openListings(MAIN))
      assert.are.equal(1, #sales:awaitingMail(MAIN))
    end)

    it("keeps a posting the owned auctions showed a moment ago listed", function()
      local sales, _, ports = newSales()
      local postedAt = ports.clock.now()
      local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 1 }))
      posting.auctionIDs = { 7001 }

      ports.clock.set(postedAt + 12 * HOUR + 600)
      sales:ownedAuctions(MAIN, { { auctionID = 7001, itemID = SILK_ID, active = true } })

      ports.clock.set(postedAt + 13 * HOUR)
      assert.are.equal(1, #sales:openListings(MAIN))
      ports.clock.set(postedAt + 14 * HOUR)
      assert.are.equal(0, #sales:openListings(MAIN))
    end)

    it("lists neither a posting settled", function()
      local sales, _, ports = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { duration = 1 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))

      ports.clock.set(ports.clock.now() + 13 * HOUR)

      assert.are.same({}, sales:openListings(MAIN))
      assert.are.same({}, sales:awaitingMail(MAIN))
    end)
  end)

  describe("re-pricing", function()
    it("compares what sold with the values at stop, not the values re-priced", function()
      local itemFacts = trackerSupport.fakeItemFacts({ [SILK] = vendorItem(SILK_ID, 50) })
      local sales, built, ports = support.newSales({ itemFacts = itemFacts })
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 600))
      local key = built:history()[1].key

      itemFacts.load(SILK, vendorItem(SILK_ID, 80))
      local repriced = built:reprice(key)
      itemFacts.load(SILK, vendorItem(SILK_ID, 120))
      built:reprice(key)

      assert.are.equal(80, repriced.items[1].itemValue)
      assert.are.same({ [SILK_ID] = { value = 1000, quantity = 20 } }, repriced.stopValues)
      assert.are.equal(500, figuresOf(sales, built, 1000).estimate)
    end)

    it("has no estimate for a session re-priced before values at stop were kept", function()
      local itemFacts = trackerSupport.fakeItemFacts({ [SILK] = vendorItem(SILK_ID, 50) })
      local sales, built, ports = support.newSales({ itemFacts = itemFacts })
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 600))
      local key = built:history()[1].key
      itemFacts.load(SILK, vendorItem(SILK_ID, 80))
      built:reprice(key)
      -- As milestone 3 left it: re-priced, with no values at stop.
      built.saved.history[1].stopValues = nil

      local figures = figuresOf(sales, built, 1000)

      assert.are.equal(10, figures.sold)
      assert.is_nil(figures.estimate)
      assert.is_nil(figures.items[SILK_ID].estimate)
    end)

    it("has no values at stop for a session never re-priced", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 600))

      assert.is_nil(newestDetail(built).stopValues)
      assert.are.equal(500, figuresOf(sales, built, 1000).estimate)
    end)
  end)

  describe("the running session", function()
    it("gives what of its loot was posted and sold so far, at its values now", function()
      local sales, built, ports = newSales()
      ports.clock.set(5000)
      built:start("Duskwood")
      built:chatLine("loot", "You receive loot: " .. SILK .. "x20")
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))
      local detail = built:currentDetail()

      local figures = sales:sessionFigures(detail.character, detail.startedAt, detail.items, detail.stopValues)

      assert.are.same({ 20, 5, 15 }, { figures.listed, figures.sold, figures.open })
      assert.are.equal(5 * 50, figures.estimate)
    end)
  end)

  describe("the Sales section's figures", function()
    it("gives each item's sell-through and realised price against the estimate at posting", function()
      local sales = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { estimate = 50 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 15, 900, { consignment = 0 }))
      sales:mailTaken(MAIN, {
        kind = "expired", name = "Silk Cloth", itemID = SILK_ID, quantity = 5, signature = "x", inInbox = 1,
      })
      sales:inboxChanged(function() return 0 end)

      local item = sales:itemTotals(MAIN)[1]

      assert.are.same({ 20, 15, 5, 0 }, { item.posted, item.sold, item.expired, item.open })
      assert.are.equal(0.75, item.sellThrough)
      assert.are.equal(60, item.realisedUnit)
      assert.are.equal(50, item.estimateUnit)
      -- A posting with no base estimate, as one kept before them, takes
      -- its estimate.
      assert.are.equal(50, item.baseEstimateUnit)
    end)

    it("gives the estimate with no item rule beside the estimate, over the units sold", function()
      local sales = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 3, 60, { estimate = 100, baseEstimate = 100 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 180, { consignment = 0 }))
      -- A rule set since: the next posting's estimate is 83, its base 100.
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 3, 61, { estimate = 83, baseEstimate = 100 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 183, { consignment = 0 }))

      local item = sales:itemTotals(MAIN)[1]

      assert.are.equal(91, item.estimateUnit)
      assert.are.equal(100, item.baseEstimateUnit)
    end)

    it("measures what a realised rule would take only on units sold with an estimate", function()
      local sales = newSales()
      support.postNow(sales,
        support.post(MAIN, SILK_ID, "Silk Cloth", 3, 830, { estimate = 1000, baseEstimate = 1000 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 2490, { consignment = 0 }))
      -- Posted while the item had no value (an estimate of 0), and sold
      -- cheap: no part of the percent.
      support.postNow(sales,
        support.post(MAIN, SILK_ID, "Silk Cloth", 3, 300, { estimate = 0, baseEstimate = 0 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 900, { consignment = 0 }))
      -- Posted with none at all: no part of it either.
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 3, 2000))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 6000, { consignment = 0 }))

      local item = sales:itemTotals(MAIN)[1]

      assert.are.same({ 9, 3, 830, 1000 }, { item.sold, item.baseSold, item.baseRealisedUnit, item.baseEstimateUnit })
      assert.are.equal(83, trackerSupport.loadCore().ItemRules.realisedPercent(item))
    end)

    it("gives no sell-through before anything sold or expired", function()
      local sales = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))

      local item = sales:itemTotals(nil)[1]

      assert.is_nil(item.sellThrough)
      assert.is_nil(item.realisedUnit)
      assert.are.equal(20, item.open)
    end)

    it("marks open postings still listed when the owned auctions show them", function()
      local sales, _, ports = newSales()
      local listed = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      listed.auctionIDs = { 7001 }
      local gone = support.postNow(sales, support.post(MAIN, LOTUS_ID, "Black Lotus", 1, 90000))
      gone.auctionIDs = { 7002 }
      ports.clock.set(ports.clock.now() + 3600)

      sales:ownedAuctions(MAIN, { { auctionID = 7001, itemID = SILK_ID, active = true } })

      assert.are.equal(ports.clock.now(), listed.seenListedAt)
      assert.is_nil(gone.seenListedAt)
    end)

    it("lists open postings of every character, newest first", function()
      local sales, _, ports = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      ports.clock.set(ports.clock.now() + 60)
      support.postNow(sales, support.post(ALT, LOTUS_ID, "Black Lotus", 1, 90000))

      local listings = sales:openListings(nil)

      assert.are.equal(2, #listings)
      assert.are.equal(ALT, listings[1].character)
      assert.are.same({ SILK_ID, 20, 60 }, { listings[2].itemID, listings[2].quantity, listings[2].unitPrice })
    end)
  end)

  describe("pruning", function()
    it("folds settled postings older than 90 days away, keeping the session figures", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { estimate = 50 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
      local detail = newestDetail(built)
      local before = sales:sessionFigures(detail.character, detail.startedAt, detail.items)
      local itemBefore = sales:itemTotals(MAIN)[1]

      ports.clock.set(ports.clock.now() + 91 * DAY)
      local pruned = sales:prune()

      assert.are.equal(2, pruned)
      assert.are.equal(0, #ports.savedState.sales.postings)
      assert.are.equal(0, #sales:recentEvents(MAIN))
      assert.are.same(before, sales:sessionFigures(detail.character, detail.startedAt, detail.items))
      assert.are.same(itemBefore, sales:itemTotals(MAIN)[1])
    end)

    it("keeps postings and events from the last 90 days", function()
      local sales, _, ports = newSales()
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))

      ports.clock.set(ports.clock.now() + 89 * DAY)

      assert.are.equal(0, sales:prune())
      assert.are.equal(1, #ports.savedState.sales.postings)
    end)

    it("still counts archived units as taken from their session", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()

      local later = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 5, 60))

      local shares, unattributed = sharesOf(later)
      assert.are.same({}, shares)
      assert.are.equal(5, unattributed)
    end)

    it("folds a posting still open at 90 days away as lost track, neither listed nor taken", function()
      local sales, built, ports = newSales()
      support.lootSession(built, ports.clock, 1000, SILK, 20)
      -- Its mail is taken while Kezan doesn't see it.
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      ports.clock.set(ports.clock.now() + 91 * DAY)

      assert.are.equal(1, sales:prune())

      local detail = newestDetail(built)
      local figures = sales:sessionFigures(detail.character, detail.startedAt, detail.items)
      assert.are.same({ 20, 0, 20 }, { figures.listed, figures.open, figures.lost })
      local item = sales:itemTotals(MAIN)[1]
      assert.are.same({ 20, 0, 20 }, { item.posted, item.open, item.lost })
      local again = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      assert.are.same({ [1000] = 20 }, (sharesOf(again)))
    end)

    it("reads open units archived before lost track was kept as lost", function()
      local key = "Farmer-Realm|1000"
      local sales, built, ports = support.newSales({ savedState = { sales = {
        nextId = 2, shareCounters = true, postings = {}, events = {},
        archive = {
          sessions = { [key] = { [SILK_ID] = { listed = 20, sold = 5, expired = 0, cancelled = 0, received = 285 } } },
          items = { [MAIN] = { ["Silk Cloth"] = { itemID = SILK_ID, link = SILK, posted = 20, sold = 5,
            expired = 0, cancelled = 0, received = 285 } } },
        },
      } } })
      support.lootSession(built, ports.clock, 1000, SILK, 20)

      local detail = newestDetail(built)
      local figures = sales:sessionFigures(detail.character, detail.startedAt, detail.items)
      assert.are.same({ 0, 15 }, { figures.open, figures.lost })
      assert.are.same({ 0, 15 }, { sales:itemTotals(MAIN)[1].open, sales:itemTotals(MAIN)[1].lost })
      local again = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
      assert.are.same({ [1000] = 15 }, (sharesOf(again)))
    end)
    it("measures a realised rule on item totals archived before what estimated units brought was kept", function()
      local function archived(fields)
        local sales = support.newSales({ savedState = { sales = {
          nextId = 2, shareCounters = true, postings = {}, events = {},
          archive = { sessions = {}, items = { [MAIN] = { ["Silk Cloth"] = fields } } },
        } } })
        return sales:itemTotals(MAIN)[1]
      end
      -- Every unit sold had an estimate: what they brought is all received.
      local whole = archived({ itemID = SILK_ID, posted = 3, sold = 3, expired = 0, cancelled = 0, received = 2490,
        baseEstimated = 3000, baseEstimatedUnits = 3 })
      assert.are.same({ 3, 830, 1000 }, { whole.baseSold, whole.baseRealisedUnit, whole.baseEstimateUnit })
      -- Some had none: what the others brought can't be told apart.
      local mixed = archived({ itemID = SILK_ID, posted = 6, sold = 6, expired = 0, cancelled = 0, received = 8490,
        baseEstimated = 3000, baseEstimatedUnits = 3 })
      assert.are.same({ 0 }, { mixed.baseSold, mixed.baseRealisedUnit, mixed.baseEstimateUnit })
    end)

    it("settles such archived totals before a later posting is archived into them", function()
      local sales, _, ports = support.newSales({ savedState = { sales = {
        nextId = 2, shareCounters = true, postings = {}, events = {},
        archive = { sessions = {}, items = { [MAIN] = { ["Silk Cloth"] = { itemID = SILK_ID, posted = 3, sold = 3,
          expired = 0, cancelled = 0, received = 2490, baseEstimated = 3000, baseEstimatedUnits = 3 } } } },
      } } })
      support.postNow(sales,
        support.post(MAIN, SILK_ID, "Silk Cloth", 3, 830, { estimate = 1000, baseEstimate = 1000 }))
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 3, 2490, { consignment = 0 }))

      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()

      local item = sales:itemTotals(MAIN)[1]
      assert.are.same({ 6, 830, 1000 }, { item.baseSold, item.baseRealisedUnit, item.baseEstimateUnit })
    end)
  end)

  describe("lost deposits", function()
    -- Posts 20 silk with this deposit, nil for one never seen.
    local function postWith(sales, deposit)
      sales:postStarted(support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { expectedDeposit = deposit }))
      if deposit then
        sales:moneyChanged(MAIN, -deposit, "auction")
      end
      return sales:auctionCreated(7000 + sales:saved().nextId)
    end

    local function lost(sales)
      local item = sales:itemTotals(MAIN)[1]
      return { item.lostDeposit, item.lostDepositUnits, item.expired + item.cancelled }
    end

    it("adds up the deposits of the units expired and cancelled, not of those sold", function()
      local sales = newSales()
      local a, b = postWith(sales, 300), postWith(sales, 200)
      assert.are.same({ 0, 0, 0 }, lost(sales))

      a.expired = 20
      b.sold, b.cancelled = 15, 5
      assert.are.same({ 350, 25, 25 }, lost(sales))
    end)

    it("counts the units whose deposit wasn't seen apart, archived ones included", function()
      local sales, _, ports = newSales()
      local a, b = postWith(sales, 300), postWith(sales, nil)
      a.expired, b.expired = 20, 20
      assert.are.same({ 300, 20, 40 }, lost(sales))

      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()
      assert.are.same({ 300, 20, 40 }, lost(sales))

      -- Archived before lost deposits were counted.
      local archived = ports.savedState.sales.archive.items[MAIN]["Silk Cloth"]
      archived.lostDeposit, archived.lostDepositUnits = nil, nil
      assert.are.same({ 0, 0, 40 }, lost(sales))
    end)
  end)

  describe("saved state", function()
    it("makes its table in KezanDB on first use and leaves the rest alone", function()
      local savedState = { schemaVersion = 1, history = {} }
      local sales = support.newSales({ savedState = savedState })

      assert.are.same({}, sales:openListings(MAIN))
      support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))

      assert.are.equal(1, savedState.schemaVersion)
      assert.are.equal(1, #savedState.sales.postings)
    end)
  end)
end)
