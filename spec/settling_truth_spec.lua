-- Random evenings at the auction house against what really happened: one or
-- two characters post commodities and items, some of them sell, whole or in
-- part, are cancelled or run out, the owned auctions and the mailbox are
-- looked at at any time, and mail is taken in any order and in parts, over
-- logins. Every posting has a price of its own, one copper a unit from the
-- next, and a stack's buyout needn't divide by its units, so that what each
-- view should say after every step is known.

local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local ns = trackerSupport.loadCore()
local NetWorth, Reminders = ns.NetWorth, ns.Reminders

local MAIN, ALT = "Farmer-Realm", "Fizzle-Realm"
local SILK_ID, NAME = 4306, "Silk Cloth"
local HOUR = 3600
local HOURS = { 2, 8, 24 }
local HISTORIES = 60

local function history(seed)
  local state = seed * 7919
  local function roll(n)
    state = (state * 16807 + 11) % 2147483647
    return state % n + 1
  end
  local sales, _, ports = support.newSales()
  local now = ports.clock.now()
  local auctions, mails, lookedAt, price, nextID = {}, {}, {}, 50, 0
  local function copperOf(mail)
    return mail.units * mail.auction.whole / mail.auction.units
  end
  local netWorth = NetWorth.new({ savedState = ports.savedState })

  local function send(auction, kind, units)
    auction.left = auction.left - units
    auction.isOver = auction.left == 0
    table.insert(mails, { auction = auction, kind = kind, units = units, left = units })
  end
  local function pass(seconds)
    now = now + seconds
    ports.clock.set(now)
    for _, auction in ipairs(auctions) do
      if not auction.isOver and now >= auction.ends then
        send(auction, "expired", auction.left)
      end
    end
  end
  local function pick(list, isIt)
    local fitting = {}
    for _, each in ipairs(list) do
      if isIt(each) then
        table.insert(fitting, each)
      end
    end
    return fitting[1] and fitting[roll(#fitting)]
  end
  local function isUp(auction)
    return not auction.isOver
  end
  local function lookAtMail(character)
    local seen, told = {}, {}
    for _, mail in ipairs(mails) do
      if mail.left > 0 and mail.auction.character == character then
        mail.isSeen = true
        local copper = copperOf(mail)
        table.insert(told, mail.kind == "sold"
          and { kind = "sold", name = NAME, units = mail.units, bid = copper, buyout = copper }
          or { kind = mail.kind, itemID = SILK_ID, name = NAME, units = mail.left })
        table.insert(seen, mail.kind == "sold"
          and { copper = copper, sale = { name = NAME, units = mail.units, bid = copper } }
          or { returned = { kind = mail.kind, itemID = SILK_ID, name = NAME, units = mail.left } })
      end
    end
    netWorth:seenInbox(character, seen, #seen, now)
    sales:inboxSeen(character, told, false)
    Reminders.lookedAt(ports.savedState, character, {}, now, now)
    lookedAt[character] = now
  end
  local function take(mail)
    local auction = mail.auction
    if mail.kind == "sold" then
      mail.left = 0
      auction.paid = auction.paid + mail.units
      support.collect(sales, auction.character, support.saleMail(NAME, mail.units, copperOf(mail)))
    else
      local units = roll(3) == 1 and roll(mail.left) or mail.left
      sales:mailTaken(auction.character, {
        kind = mail.kind, name = NAME, itemID = SILK_ID, quantity = units, inInbox = 1, mailUnits = mail.left,
        signature = ("%d %d"):format(auction.id, mail.left),
      })
      mail.left = mail.left - units
      sales:inboxChanged(function() return 0 end)
    end
    lookAtMail(auction.character)
  end

  local steps = {}
  function steps.post(character)
    price = price + 1
    local isItem = roll(3) == 1
    local count, units, duration = isItem and roll(3) or 1, 5 * roll(isItem and 1 or 6), roll(3)
    local whole = price * units + (isItem and roll(units) - 1 or 0)
    local quantity, unitPrice, _, auctionPrice = ns.Sales.postedUnits(isItem
      and { quantity = count, stackSize = units, buyout = whole }
      or { commodity = true, quantity = units, unitPrice = price })
    sales:postStarted(support.post(character, SILK_ID, NAME, quantity, unitPrice,
      { auctions = count, duration = duration, auctionPrice = auctionPrice }))
    for _ = 1, count do
      nextID = nextID + 1
      local posting = sales:auctionCreated(nextID)
      table.insert(auctions, {
        posting = posting.id,
        id = nextID, character = character, whole = whole, units = units, left = units, paid = 0, isItem = isItem,
        ends = now + HOURS[duration] * HOUR,
      })
    end
  end
  function steps.sell()
    local auction = pick(auctions, isUp)
    if auction then
      send(auction, "sold", auction.isItem and auction.left or roll(auction.left))
    end
  end
  function steps.cancel()
    local auction = pick(auctions, isUp)
    if auction then
      for _ = 1, roll(2) do
        sales:auctionCancelled(auction.id)
      end
      auction.cancelledAt = now
      send(auction, "cancelled", auction.left)
    end
  end
  function steps.owned(character)
    local rows = {}
    for _, auction in ipairs(auctions) do
      if auction.character == character and isUp(auction) then
        table.insert(rows, { auctionID = auction.id, itemID = SILK_ID, active = true,
          timeLeftSeconds = roll(2) == 1 and auction.ends - now or nil })
      end
    end
    sales:ownedAuctions(character, rows)
  end
  steps.mail = lookAtMail
  function steps.take(character)
    local mail = pick(mails, function(each)
      return each.left > 0 and each.auction.character == character
    end)
    if mail then
      lookAtMail(character)
      take(mail)
    end
  end
  function steps.login()
    sales = support.reload(sales)
    netWorth = NetWorth.new({ savedState = ports.savedState })
  end

  -- What each view says of a character, and what it should.
  local function views(character)
    local listed, awaiting, awaited = 0, 0, {}
    for _, row in ipairs(sales:openListings(character)) do
      listed = listed + row.quantity
    end
    for _, row in ipairs(sales:awaitingMail(character)) do
      awaiting = awaiting + row.quantity
      table.insert(awaited, row)
    end
    local ended = Reminders.waiting(ports.savedState, awaited, {}, now).ended[1]
    local totals = sales:itemTotals(character)[1] or { sold = 0, expired = 0, cancelled = 0, awaiting = 0 }
    local inMail, held = 0, NetWorth.listingsHolding(sales:openListings(character, netWorth:mailSeen(character)))
    for _, mail in ipairs(mails) do
      if mail.auction.character == character and mail.kind ~= "sold" and mail.isSeen then
        inMail = inMail + mail.left
      end
    end
    return { listed, awaiting, totals.awaiting, totals.sold, totals.expired, totals.cancelled,
      ended and ended.count or 0 }, (held and held.items[SILK_ID] or 0) + inMail
  end
  local function truth(character)
    local listed, awaiting, isTold, units = 0, 0, 0, 0
    local taken = { sold = 0, expired = 0, cancelled = 0 }
    for _, auction in ipairs(auctions) do
      if auction.character == character then
        local overAt = auction.cancelledAt or (now >= auction.ends and auction.ends)
        local open = auction.units - auction.paid
        units = units + auction.left
        for _, mail in ipairs(mails) do
          if mail.auction == auction then
            local out = mail.units - mail.left
            taken[mail.kind] = taken[mail.kind] + out
            open = open - (mail.kind ~= "sold" and out or 0)
            units = units + (mail.kind == "sold" and mail.isSeen and 0 or mail.left)
          end
        end
        if overAt then
          awaiting = awaiting + open
          isTold = isTold + (open > 0 and overAt > (lookedAt[character] or 0) and 1 or 0)
        else
          listed = listed + open
        end
      end
    end
    return { listed, awaiting, awaiting, taken.sold, taken.expired, taken.cancelled, isTold }, units
  end
  local function check(what)
    for _, character in ipairs({ MAIN, ALT }) do
      local seen, held = views(character)
      local real, units = truth(character)
      assert.are.same(real, seen, ("history %d, after %s"):format(seed, what))
      assert.is_true(held <= units, ("history %d: %d units held of %d"):format(seed, held, units))
    end
  end

  local WAYS = { "post", "post", "sell", "sell", "cancel", "owned", "mail", "take", "take", "login" }
  for _ = 1, 25 do
    local way = WAYS[roll(#WAYS)]
    steps[way](roll(4) == 1 and ALT or MAIN)
    check(way)
    pass(roll(3) == 1 and roll(6 * HOUR) or 60 + roll(900))
  end
  pass(25 * HOUR)
  repeat
    local mail = pick(mails, function(each)
      return each.left > 0
    end)
    if mail then
      take(mail)
      check("the last mails")
    end
  until not mail
  -- Every posting as it went.
  local byPosting = {}
  for _, mail in ipairs(mails) do
    local own = byPosting[mail.auction.posting] or { sold = 0, expired = 0, cancelled = 0 }
    byPosting[mail.auction.posting] = own
    own[mail.kind] = own[mail.kind] + mail.units
  end
  for _, posting in ipairs(ports.savedState.sales.postings) do
    assert.are.equal(byPosting[posting.id].sold, posting.sold, ("history %d"):format(seed))
    assert.are.equal(posting.quantity, posting.sold + posting.expired + posting.cancelled)
  end
end

describe("the auctions of many evenings", function()
  it("are listed, awaited, told and counted as they were at every step", function()
    for seed = 1, HISTORIES do
      history(seed)
    end
  end)
end)
