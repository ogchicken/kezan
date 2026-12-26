-- Which takes of auction mail are counted, and once (Core/Takes.lua, ADR
-- 0007): by the money that comes, for one mail or for several at once, and by
-- the mail that leaves the inbox, whichever comes first.

local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local ns = trackerSupport.loadCore()

local MAIN, ALT = "Farmer-Realm", "Fizzle-Realm"
local SILK_ID, NAME = 4306, "Silk Cloth"

local sales, ports, inbox

before_each(function()
  local _
  sales, _, ports = support.newSales()
  inbox = {}
end)

-- Posts one auction for each number of units, 60c a unit.
local function post(units, character)
  local postings = {}
  for _, each in ipairs(units) do
    table.insert(postings, support.postNow(sales, support.post(character or MAIN, SILK_ID, NAME, each, 60)))
  end
  return postings
end

-- A sale's mail, in the inbox: mails of as many units are alike.
local function saleIn(units, extra)
  local mail = support.saleMail(NAME, units, units * 60, extra)
  mail.signature = mail.signature or ("sale %d"):format(mail.money)
  inbox[mail.signature] = (inbox[mail.signature] or 0) + 1
  return mail
end

-- Asks for the mail's money.
local function ask(mail, character)
  local take = {}
  for field, value in pairs(mail) do
    take[field] = value
  end
  take.inInbox = inbox[mail.signature]
  assert.is_true(sales:mailTaken(character or MAIN, take))
end

-- The mails leave the inbox.
local function leave(...)
  for _, mail in ipairs({ ... }) do
    inbox[mail.signature] = inbox[mail.signature] - 1
  end
  sales:inboxChanged(function(signature) return inbox[signature] or 0 end, MAIN)
end

local function pay(...)
  local copper = 0
  for _, mail in ipairs({ ... }) do
    copper = copper + mail.money
  end
  return sales:moneyChanged(MAIN, copper, "auction")
end

-- Sales kept, units sold and what they brought.
local function sold(character)
  local totals = sales:itemTotals(character or MAIN)[1] or { sold = 0, received = 0 }
  return { #sales:recentEvents(character or MAIN), totals.sold, totals.received }
end

local function wait(seconds)
  ports.clock.set(ports.clock.now() + seconds)
end

describe("several sales taken before the first is answered", function()
  local a, b, c
  before_each(function()
    post({ 1, 2, 5 })
    a, b, c = saleIn(1), saleIn(2), saleIn(5)
    for _, mail in ipairs({ a, b, c }) do
      ask(mail)
    end
  end)

  it("are all counted when their money comes as one", function()
    pay(a, b, c)
    assert.are.same({ 3, 8, 456 }, sold())
    leave(a, b, c)
    assert.are.same({ 3, 8, 456 }, sold())
  end)

  it("are all counted when their mails leave first, and their money after counts nothing", function()
    leave(a, b, c)
    assert.are.same({ 3, 8, 456 }, sold())
    pay(a, b, c)
    assert.are.same({ 3, 8, 456 }, sold())
  end)

  it("are counted by parts of the money, in a row or not", function()
    pay(a, c)
    assert.are.same({ 2, 6, 342 }, sold())
    pay(b)
    assert.are.same({ 3, 8, 456 }, sold())
  end)

  it("are counted by their mails when the money is more than theirs", function()
    -- A quest's 700 copper came in the same change.
    sales:moneyChanged(MAIN, a.money + b.money + c.money + 700, "auction")
    assert.are.same({ 0, 0, 0 }, sold())
    leave(a, b)
    leave(c)
    assert.are.same({ 3, 8, 456 }, sold())
  end)

  it("leave no wait behind for money that came with other money", function()
    sales:moneyChanged(MAIN, a.money + b.money + c.money + 700, "auction")
    leave(a, b, c)
    post({ 1 })
    local later = saleIn(1)
    ask(later)
    pay(later)
    assert.are.same({ 4, 9, 513 }, sold())
  end)

  it("are counted by the money after the mailbox was closed", function()
    -- Nothing says the mails left, as the inbox can't be read any more.
    wait(10)
    pay(a, b, c)
    wait(60)
    assert.are.same({ 3, 8, 456 }, sold())
  end)
end)

describe("a rise that can be of more than one choice of takes", function()
  it("goes to those the inbox says", function()
    -- 57 + 342 is as much as 114 + 285, which were asked for in a row.
    post({ 1, 2, 5, 6 })
    local one, two, five, six = saleIn(1), saleIn(2), saleIn(5), saleIn(6)
    for _, mail in ipairs({ one, two, five, six }) do
      ask(mail)
    end
    pay(one, six)
    assert.are.same({ 2, 7, 399 }, sold())
    leave(one)
    leave(six)
    assert.are.same({ 2, 7, 399 }, sold())
    -- The others failed, and are taken again.
    ask(two)
    ask(five)
    pay(two, five)
    leave(two, five)
    assert.are.same({ 4, 14, 798 }, sold())
  end)

  it("is of the sales whose mails left before others", function()
    post({ 1, 2, 3 })
    local one, two, three = saleIn(1), saleIn(2), saleIn(3)
    for _, mail in ipairs({ three, one, two }) do
      ask(mail)
    end
    leave(one, two)
    -- As much as the third, whose take fails.
    pay(one, two)
    assert.are.same({ 2, 3, 171 }, sold())
  end)

  it("goes back to the sale whose mail left, when another's was counted for it", function()
    local postings = post({ 5, 5 })
    local first = saleIn(5, { signature = "first" })
    local second = saleIn(5, { signature = "second" })
    ask(first)
    ask(second)
    -- The first take fails, and the money is the second's.
    pay(second)
    leave(second)
    assert.are.same({ 1, 5, 285 }, sold())
    assert.are.equal(5, postings[1].sold + postings[2].sold)
    ask(first)
    pay(first)
    leave(first)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("takes no long time when many takes add up to nothing", function()
    local units = {}
    for index = 1, 50 do
      units[index] = index
    end
    post(units)
    for index = 1, 50 do
      ask(saleIn(index))
    end
    local started = os.clock()
    sales:moneyChanged(MAIN, 40001, "auction")
    assert.is_true(os.clock() - started < 1)
    assert.are.same({ 0, 0, 0 }, sold())
  end)
end)

describe("mails that are alike", function()
  it("count each once, by their money or their number in the inbox", function()
    post({ 5, 5, 5 })
    local mails = { saleIn(5), saleIn(5), saleIn(5) }
    for _, mail in ipairs(mails) do
      ask(mail)
    end
    pay(mails[1])
    leave(mails[1])
    assert.are.same({ 1, 5, 285 }, sold())
    leave(mails[2], mails[3])
    assert.are.same({ 3, 15, 855 }, sold())
    pay(mails[2], mails[3])
    assert.are.same({ 3, 15, 855 }, sold())
  end)

  it("count once when one is asked for twice", function()
    post({ 5, 5 })
    local mail = saleIn(5)
    ask(mail)
    ask(mail)
    leave(mail)
    pay(mail)
    assert.are.same({ 1, 5, 285 }, sold())
  end)

  it("count no more of those alike than there are when one is asked for twice", function()
    post({ 5, 5, 3 })
    local first, second, other = saleIn(5), saleIn(5), saleIn(3)
    ask(first)
    ask(first)
    ask(other)
    ask(second)
    -- Two of the three leave, their money comes with other money, and the
    -- mailbox closes: the third mail's never does.
    leave(second)
    assert.are.same({ 1, 5, 285 }, sold())
    pay(first, second)
    assert.are.same({ 2, 10, 570 }, sold())
    pay(first, other)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("come back as whole mails when one is asked for twice", function()
    post({ 20, 20 })
    ports.clock.set(ports.clock.now() + 3 * 86400)
    -- Two mails of four stacks each. Of the second only three fit in the bags,
    -- and it is asked for twice.
    local signature = "expired 20 5"
    inbox[signature] = 8
    for loot, stacks in ipairs({ 4, 3, 3 }) do
      for stack = 1, stacks do
        assert.is_true(sales:mailTaken(MAIN, {
          kind = "expired", name = NAME, itemID = SILK_ID, quantity = 5, signature = signature, inInbox = 8,
          mailUnits = 20, mailTake = "loot " .. loot, take = loot .. " " .. stack,
        }))
      end
    end
    inbox[signature] = 1
    sales:inboxChanged(function(each) return inbox[each] or 0 end, MAIN)
    assert.are.equal(35, sales:itemTotals(MAIN)[1].expired)
    local matched = 0
    for _, event in ipairs(sales:recentEvents(MAIN)) do
      matched = matched + event.matched
    end
    assert.are.equal(35, matched)
  end)

  it("count each when one like it comes as one paid for leaves", function()
    post({ 5, 5 })
    local first = saleIn(5)
    ask(first)
    pay(first)
    -- It left and another came, so the inbox looks the same.
    sales:inboxChanged(function(signature) return inbox[signature] end, MAIN)
    ask(first)
    pay(first)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("count one by its invoice when the mail doesn't say its money", function()
    post({ 5 })
    local mail = saleIn(5, { deposit = 30 })
    local copper = mail.money
    mail.money = nil
    ask(mail)
    pay({ money = copper })
    assert.are.same({ 1, 5, 285 }, sold())
  end)

  it("count each when more come up in the inbox as they are taken", function()
    post({ 5, 5, 5 })
    local first, second = saleIn(5), saleIn(5)
    ask(first)
    ask(second)
    -- One more moves up into the inbox before the first two are gone.
    local third = saleIn(5)
    sales:inboxChanged(function(signature) return inbox[signature] end, MAIN)
    assert.are.same({ 0, 0, 0 }, sold())
    leave(first, second)
    assert.are.same({ 2, 10, 570 }, sold())
    ask(third)
    leave(third)
    assert.are.same({ 3, 15, 855 }, sold())
  end)

  it("count each when one comes up in the place of one paid for", function()
    post({ 5, 5 })
    local first = saleIn(5, { isPartial = true })
    ask(first)
    pay(first)
    -- It left, and another came up at once.
    sales:inboxChanged(function(signature) return inbox[signature] end, MAIN)
    ask(first)
    pay(first)
    leave(first)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("count each by the inbox alone when it doesn't show them all", function()
    post({ 5, 5 })
    local mail = saleIn(5, { isPartial = true })
    ask(mail)
    pay(mail)
    -- It left, and another came up in its place.
    sales:inboxChanged(function(signature) return inbox[signature] end, MAIN)
    ask(mail)
    leave(mail)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("are told apart by the character whose inbox they are in", function()
    post({ 5 })
    post({ 5 }, ALT)
    local mail = saleIn(5)
    ask(mail, ALT)
    ask(mail)
    leave(mail)
    assert.are.same({ 1, 5, 285 }, sold())
    assert.are.same({ 0, 0, 0 }, sold(ALT))
  end)
end)

describe("a take that fails", function()
  it("counts nothing, and its mail counts once when taken again", function()
    post({ 5 })
    local mail = saleIn(5)
    ask(mail)
    wait(31)
    assert.are.same({ 0, 0, 0 }, sold())
    ask(mail)
    pay(mail)
    leave(mail)
    assert.are.same({ 1, 5, 285 }, sold())
  end)

  it("counts nothing for a mail that was there long after, and leaves", function()
    post({ 5 })
    local mail = saleIn(5)
    ask(mail)
    wait(31)
    leave()
    leave(mail)
    assert.are.same({ 0, 0, 0 }, sold())
  end)
end)

describe("stacks alike in several returned mails", function()
  -- The inbox holds mails of these stacks of 5, then of those left.
  local function mailsOf(stacks)
    local mails = {}
    for index, count in ipairs(stacks) do
      mails[index] = { kind = "expired", itemID = SILK_ID, name = NAME, units = 5 * count }
    end
    return mails
  end
  local count
  local function show(stacks)
    count = 0
    for _, each in ipairs(stacks) do
      count = count + each
    end
    sales:inboxChanged(function() return count end, MAIN, mailsOf(stacks))
    sales:inboxSeen(MAIN, mailsOf(stacks), false)
  end
  -- Asks for `taken` stacks of a mail of `stacks`.
  local function loot(name, stacks, taken)
    for stack = 1, taken do
      assert.is_true(sales:mailTaken(MAIN, {
        kind = "expired", name = NAME, itemID = SILK_ID, quantity = 5, signature = "stack", inInbox = count,
        mailUnits = 5 * stacks, mailTake = name, take = name .. " " .. stack, isFull = true,
      }))
    end
  end
  -- What was taken of each mail and what it held, the smallest first.
  local function begun(posting)
    local list = {}
    for index, mail in ipairs(posting.mails) do
      list[index] = ("%d of %d"):format(mail.units, mail.of)
    end
    table.sort(list)
    return list
  end

  local posting
  before_each(function()
    posting = post({ 20 })[1]
    wait(3 * 86400)
  end)

  it("are told by what a mail begun still holds", function()
    show({ 4, 2 })
    loot("four", 4, 4)
    loot("two", 2, 2)
    show({ 3, 2 })
    show({ 2, 2 })
    assert.are.same({ "10 of 20" }, begun(posting))
  end)

  it("are of the mail that holds less now, when the others hold what they did", function()
    show({ 4, 2, 1 })
    loot("four", 4, 4)
    loot("two", 2, 2)
    loot("one", 1, 1)
    show({ 2, 2, 1 })
    assert.are.same({ "10 of 20" }, begun(posting))
  end)

  it("are told by the mail that has gone, not by the last asked for", function()
    show({ 2, 2 })
    loot("both", 2, 2)
    loot("one", 2, 1)
    show({ 2 })
    assert.are.same({ "10 of 10" }, begun(posting))
    show({ 1 })
    assert.are.same({ "10 of 10", "5 of 10" }, begun(posting))
    -- One mail is left, with a stack.
    assert.are.equal(5, sales:awaitingMail(MAIN)[1].quantity)
  end)

  it("are told when one of the mails was taken in part before", function()
    show({ 2, 2 })
    loot("first", 2, 1)
    show({ 1, 2 })
    loot("rest", 1, 1)
    loot("other", 2, 1)
    show({ 2 })
    assert.are.same({ "10 of 10" }, begun(posting))
    show({ 1 })
    assert.are.same({ "10 of 10", "5 of 10" }, begun(posting))
  end)

  it("count all the same when the mails there don't add up", function()
    show({ 2, 2 })
    loot("both", 2, 2)
    loot("one", 2, 1)
    -- Two stacks fewer, but no mail has as many as one of them would.
    count = 2
    sales:inboxChanged(function() return count end, MAIN, mailsOf({ 3 }))
    assert.are.equal(10, posting.expired)
  end)
end)

describe("a mail of two stacks whose loot is asked for again", function()
  it("is one mail, not a second of as much that has no room", function()
    local posting = post({ 10 })[1]
    for loot = 1, 2 do
      sales:mailTaken(MAIN, { kind = "cancelled", name = NAME, itemID = SILK_ID, quantity = 5, signature = "stack",
        inInbox = 2, mailUnits = 10, mailTake = "loot " .. loot })
    end
    sales:inboxChanged(function() return 0 end, MAIN)
    assert.are.same({ 10, 1 }, { posting.cancelled, #posting.mails })
  end)
end)

describe("a reload between a take and its proof", function()
  it("counts what was proven before it, and once", function()
    post({ 5, 2 })
    local proven, waiting = saleIn(5), saleIn(2)
    ask(proven)
    pay(proven)
    ask(waiting)
    sales = support.reload(sales)
    leave(proven, waiting)
    pay(waiting)
    assert.are.same({ 1, 5, 285 }, sold())
  end)
end)

describe("a sale whose invoice the client doesn't give at the take", function()
  -- What is known then: its subject and its money.
  local function without(mail, count)
    return { kind = "sold", name = NAME, money = mail.money, signature = mail.signature, count = count }
  end

  it("is what an invoice read before its proof says", function()
    post({ 5 })
    local mail = saleIn(5)
    ask(without(mail))
    sales:invoiceRead(mail.signature, mail)
    pay(mail)
    assert.are.same({ 1, 5, 285 }, sold())
  end)

  it("is what the take of one like it says", function()
    post({ 5, 5 })
    local mail = saleIn(5)
    inbox[mail.signature] = 2
    ask(without(mail))
    ask(mail)
    pay(mail, mail)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("is what the take of one like it before it said", function()
    post({ 5, 5 })
    local mail = saleIn(5)
    inbox[mail.signature] = 2
    ask(mail)
    ask(without(mail))
    leave(mail, mail)
    assert.are.same({ 2, 10, 570 }, sold())
  end)

  it("is as many units as bring its money at the price asked", function()
    local posting = support.postNow(sales, support.post(MAIN, SILK_ID, NAME, 20, 60,
      { auctionPrice = 1200, pricedBy = "unit" }))
    posting.deposit = 40
    -- 5 of the 20, with the whole deposit back or its share.
    local mail = saleIn(5, { deposit = 10 })
    ask(without(mail))
    leave(mail)
    local event = sales:recentEvents(MAIN)[1]
    assert.are.same({ 5, 5, 285 }, { event.quantity, event.matched, event.received })
    assert.are.equal(5, posting.sold)
  end)

  it("says its units are unknown when no price tells them", function()
    local posting = support.postNow(sales, support.post(MAIN, SILK_ID, NAME, 20, 60,
      { auctionPrice = 1200, pricedBy = "unit" }))
    posting.deposit = 40
    local mail = saleIn(5, { money = 1000 })
    ask(without(mail))
    leave(mail)
    local event = sales:recentEvents(MAIN)[1]
    assert.are.same({ true, 0, 0, 1000 }, { event.unitsUnknown, event.quantity, event.matched, event.received })
    assert.are.equal(0, posting.sold)
  end)

  it("is counted in a burst with others", function()
    post({ 5, 2 })
    local five, two = saleIn(5), saleIn(2)
    ask(without(five))
    ask(two)
    sales:invoiceRead(five.signature, five)
    pay(five, two)
    leave(five, two)
    assert.are.same({ 2, 7, 399 }, sold())
  end)
end)

describe("deposits", function()
  local function posts(deposits)
    for index, deposit in ipairs(deposits) do
      sales:postStarted(support.post(MAIN, SILK_ID, NAME, index, 60, { expectedDeposit = deposit }))
    end
  end
  local function kept()
    local found = {}
    for _, posting in ipairs(sales:saved().postings) do
      found[posting.quantity] = posting.deposit
    end
    return found
  end

  it("of several posts can be paid as one", function()
    posts({ 100, 250, 40 })
    sales:moneyChanged(MAIN, -390, "auction")
    assert.are.same({ 100, 250, 40 }, kept())
  end)

  it("go to the post they are the deposit of, before one about as dear", function()
    posts({ 100, 130 })
    sales:moneyChanged(MAIN, -130, "auction")
    sales:moneyChanged(MAIN, -100, "auction")
    assert.are.same({ 100, 130 }, kept())
  end)
end)

describe("an item's name", function()
  it("is a mail's subject without a stack's count", function()
    assert.are.same({ NAME, 20 }, { ns.Sales.withoutCount("Silk Cloth (20)") })
    assert.are.same({ "丝绸", 20 }, { ns.Sales.withoutCount("丝绸（20）") })
    assert.are.same({ NAME }, { ns.Sales.withoutCount(NAME) })
    assert.are.same({ "Plans (rare)" }, { ns.Sales.withoutCount("Plans (rare)") })
  end)

  it("is shown without it where a version before 0.6.0 kept it", function()
    local events = sales:saved().events
    for _, name in ipairs({ NAME .. " (20)", NAME }) do
      table.insert(events, { kind = "expired", character = MAIN, name = name, quantity = 20, at = 1, matched = 0 })
    end
    assert.are.same({ NAME, NAME }, { sales:recentEvents(MAIN)[1].name, sales:recentEvents(MAIN)[2].name })
    assert.are.equal(NAME .. " (20)", events[1].name)
  end)
end)
