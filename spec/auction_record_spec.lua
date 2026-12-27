local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN, ALT = "Farmer-Realm", "Fizzle-Realm"
local SILK_ID, HELM_ID = 4306, 7937
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")
local HELM = trackerSupport.itemLink(HELM_ID, "Ornate Helm")
local DAY = 86400

local function post(sales, itemID, name, quantity, extra, character)
  return support.postNow(sales, support.post(character or MAIN, itemID, name, quantity, 60, extra))
end

local function cameBack(sales, kind, itemID, link, name, quantity, character)
  sales:mailTaken(character or MAIN, {
    kind = kind, name = name, itemID = itemID, link = link, quantity = quantity,
    signature = kind .. name .. quantity, inInbox = 1,
  })
  sales:inboxChanged(function() return 0 end)
end

local function countsOf(sales, itemID)
  local record = sales:auctionRecord()[itemID]
  return record and { record.sold, record.expired, record.cancelled, record.finished }
end

-- The player's own finished auctions, counted in auctions and not units,
-- for the bag plan's chance to sell (ADR 0009).
describe("the player's auction record", function()
  it("is empty with no postings, and in saved data from before sales", function()
    assert.are.same({}, support.newSales():auctionRecord())
    assert.are.same({}, support.newSales({ savedState = { sessions = {} } }):auctionRecord())
  end)

  it("counts a commodity's post as one auction, however many units it has", function()
    local sales = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 200)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 200, 12000))

    assert.are.same({ 1, 0, 0, 1 }, countsOf(sales, SILK_ID))
  end)

  it("leaves a posting out while any of it is open", function()
    local sales = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 200)
    assert.are.same({ 0, 0, 0, 0 }, countsOf(sales, SILK_ID))
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 150, 9000))
    assert.are.same({ 0, 0, 0, 0 }, countsOf(sales, SILK_ID))
  end)

  it("counts a commodity that sold in part by the share that sold", function()
    local sales = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 200)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 150, 9000))
    cameBack(sales, "expired", SILK_ID, SILK, "Silk Cloth", 50)

    assert.are.same({ 0.75, 0.25, 0, 1 }, countsOf(sales, SILK_ID))
  end)

  -- Posts stacks of silk, { units, sold } each, one at a time, and settles
  -- each before the next is posted, a minute later: what sold is paid for, the
  -- rest comes back.
  local function settleStacks(sales, stacks)
    for _, stack in ipairs(stacks) do
      local units, sold = stack[1], stack[2]
      post(sales, SILK_ID, "Silk Cloth", units)
      if sold > 0 then
        support.collect(sales, MAIN, support.saleMail("Silk Cloth", sold, 60 * sold))
      end
      if sold < units then
        cameBack(sales, "expired", SILK_ID, SILK, "Silk Cloth", units - sold)
      end
      sales.ports.clock.set(sales.ports.clock.now() + 60)
    end
  end

  it("counts auctions sold in part as whole ones, folded away or not", function()
    for _, stacks in ipairs({ { { 20, 1 }, { 20, 1 }, { 20, 1 } }, { { 20, 0 }, { 20, 0 }, { 20, 3 } } }) do
      local sales, _, ports = support.newSales()
      settleStacks(sales, stacks)
      assert.are.same({ 0.15, 2.85, 0, 3 }, countsOf(sales, SILK_ID))
      assert.is_true(sales:auctionRecord()[SILK_ID].inPart)

      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()
      assert.are.equal(0, #ports.savedState.sales.postings)
      assert.are.same({ 0.15, 2.85, 0, 3 }, countsOf(sales, SILK_ID))
      assert.is_true(sales:auctionRecord()[SILK_ID].inPart)
    end
  end)

  it("mends the counts folded away by a version that added them up inexactly", function()
    local sales, _, ports = support.newSales()
    settleStacks(sales, { { 20, 20 } })
    ports.clock.set(ports.clock.now() + 91 * DAY)
    sales:prune()
    local archived = ports.savedState.sales.archive.terms[SILK_ID]
    archived.auctionsSold, archived.auctionsExpired = 0.05 + 0.05 + 0.05, 0.95 + 0.95 + 0.95
    archived.auctionsInPart = nil
    assert.are_not.equal(3, archived.auctionsSold + archived.auctionsExpired)

    assert.are.same({ 0.15, 2.85, 0, 3 }, countsOf(sales, SILK_ID))
    assert.is_true(sales:auctionRecord()[SILK_ID].inPart)
  end)

  -- For any stacks, sold in any part and folded away or not: as many
  -- finished auctions as were posted, the share of them that sold, and the
  -- same whatever the order they finished in.
  it("adds up any auctions sold in part exactly", function()
    math.randomseed(7)
    for case = 1, 60 do
      local stacks, reversed, share = {}, {}, 0
      for index = 1, math.random(1, 12) do
        local units = math.random(1, 200)
        local sold = math.random(0, units)
        stacks[index] = { units, sold }
        table.insert(reversed, 1, stacks[index])
        share = share + sold / units
      end
      local sales, _, ports = support.newSales()
      local other = support.newSales()
      settleStacks(sales, stacks)
      settleStacks(other, reversed)
      local record = sales:auctionRecord()[SILK_ID]

      assert.are.equal(#stacks, record.finished, "case " .. case)
      assert.is_true(math.abs(record.sold - share) < 1e-8)
      assert.are.same(countsOf(sales, SILK_ID), countsOf(other, SILK_ID))
      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()
      assert.are.same(countsOf(other, SILK_ID), countsOf(sales, SILK_ID))
      assert.are.equal(record.inPart, sales:auctionRecord()[SILK_ID].inPart)
    end
  end)

  it("tells auctions that sold in part from as many that sold", function()
    local sales = support.newSales()
    settleStacks(sales, { { 20, 20 }, { 20, 0 } })
    assert.is_false(sales:auctionRecord()[SILK_ID].inPart)
    settleStacks(sales, { { 20, 10 }, { 20, 10 } })
    assert.are.same({ 2, 2, 0, 4 }, countsOf(sales, SILK_ID))
    assert.is_true(sales:auctionRecord()[SILK_ID].inPart)
  end)

  it("leaves cancelled auctions out of the finished ones", function()
    local sales = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 20)
    cameBack(sales, "cancelled", SILK_ID, SILK, "Silk Cloth", 20)
    assert.are.same({ 0, 0, 1, 0 }, countsOf(sales, SILK_ID))

    -- Also one that sold in part before the cancel.
    post(sales, SILK_ID, "Silk Cloth", 20)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))
    cameBack(sales, "cancelled", SILK_ID, SILK, "Silk Cloth", 15)
    assert.are.same({ 0, 0, 2, 0 }, countsOf(sales, SILK_ID))
    assert.is_false(sales:auctionRecord()[SILK_ID].inPart)
    -- One that sold whole is a sale, though the player asked to cancel it.
    local posting = post(sales, SILK_ID, "Silk Cloth", 20)
    posting.auctionIDs = { 7001 }
    sales:auctionCancelled(7001)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
    assert.are.same({ 1, 0, 2, 1 }, countsOf(sales, SILK_ID))
  end)

  it("counts a cancelled auction for nothing until its mail is taken, and what sold of it as units", function()
    local sales, _, ports = support.newSales()
    local posting = post(sales, SILK_ID, "Silk Cloth", 200, { duration = 3 })
    posting.auctionIDs, posting.deposit = { 7001 }, 400
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))
    sales:auctionCancelled(7001)
    assert.are.same({ 0, 0, 0, 0 }, countsOf(sales, SILK_ID))

    cameBack(sales, "cancelled", SILK_ID, SILK, "Silk Cloth", 195)
    local function check()
      assert.are.same({ 0, 0, 1, 0 }, countsOf(sales, SILK_ID))
      local record, totals = sales:auctionRecord()[SILK_ID], sales:itemTotals(MAIN)[1]
      assert.are.same({ 3, { [3] = { copper = 400, quantity = 200 } } }, { record.duration, record.deposits })
      assert.are.same({ 5, 0, 195, 285, 390, 195, 1 }, {
        totals.sold, totals.expired, totals.cancelled, totals.received, totals.lostDeposit, totals.lostDepositUnits,
        totals.sellThrough,
      })
    end
    check()
    ports.clock.set(ports.clock.now() + 91 * DAY)
    sales:prune()
    assert.are.equal(0, #ports.savedState.sales.postings)
    check()
  end)

  it("counts a cancelled auction for nothing when its mail was never taken", function()
    local sales, _, ports = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 200).auctionIDs = { 7001 }
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))
    sales:auctionCancelled(7001)
    ports.clock.set(ports.clock.now() + 91 * DAY)
    sales:prune()
    assert.are.equal(0, #ports.savedState.sales.postings)
    assert.are.same({ 0, 0, 0, 0 }, countsOf(sales, SILK_ID))
    assert.are.equal(5, sales:itemTotals(MAIN)[1].sold)
  end)

  it("follows a cancel it guessed the posting of when a sale moves it", function()
    local sales, _, ports = support.newSales()
    local older = post(sales, SILK_ID, "Silk Cloth", 20)
    ports.clock.set(ports.clock.now() + 60)
    support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 50))
    cameBack(sales, "cancelled", SILK_ID, SILK, "Silk Cloth", 20)
    assert.are.equal(20, older.cancelled)
    assert.are.same({ 0, 0, 1, 0 }, countsOf(sales, SILK_ID))

    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
    assert.are.same({ 1, 0, 1, 1 }, countsOf(sales, SILK_ID))
  end)

  -- Any auctions, of a commodity or an item, sold in any part and then
  -- expired or cancelled, the cancel seen or not and the mails taken in
  -- either order. Time passes between an auction and the next, as nothing
  -- else tells two like returns apart, and no cancel comes too late for a
  -- buyer: with another cancel not seen, that is one of the orders that can't
  -- be known (ADR 0007).
  it("never has a cancelled auction among the finished or the sold, folded away or not", function()
    math.randomseed(11)
    local function finish(sales, link, name, itemID, left, kind)
      if left > 0 then
        cameBack(sales, kind, itemID, link, name, left)
      end
    end
    for case = 1, 30 do
      local sales, _, ports = support.newSales()
      local silk = { sold = 0, finished = 0, cancelled = 0, units = 0, inPart = false }
      local helms = { sold = 0, finished = 0, cancelled = 0 }
      local function pass(hours)
        ports.clock.set(ports.clock.now() + hours * 3600)
      end
      for index = 1, math.random(1, 10) do
        local units = math.random(1, 200)
        local sold = math.random(3) == 1 and 0 or math.random(0, units)
        local kind = math.random(2) == 1 and "cancelled" or "expired"
        local posting = post(sales, SILK_ID, "Silk Cloth", units)
        posting.auctionIDs = { index }
        pass(1)
        if kind == "cancelled" and sold < units and math.random(2) == 1 then
          sales:auctionCancelled(index)
        end
        pass(8)
        local mail = sold > 0 and support.saleMail("Silk Cloth", sold, 60 * sold)
        local isSaleFirst = math.random(2) == 1
        if mail and isSaleFirst then
          support.collect(sales, MAIN, mail)
        end
        finish(sales, SILK, "Silk Cloth", SILK_ID, units - sold, kind)
        if mail and not isSaleFirst then
          support.collect(sales, MAIN, mail)
        end
        silk.units = silk.units + sold
        if kind == "cancelled" and sold < units then
          silk.cancelled = silk.cancelled + 1
        else
          silk.finished, silk.sold = silk.finished + 1, silk.sold + sold / units
          silk.inPart = silk.inPart or (sold > 0 and sold < units)
        end

        local auctions = math.random(1, 5)
        post(sales, HELM_ID, "Ornate Helm", auctions, { auctions = auctions })
        for _ = 2, auctions do
          sales:auctionCreated(nil)
        end
        pass(9)
        for _ = 1, auctions do
          local fate = ({ "sold", "expired", "cancelled" })[math.random(3)]
          if fate == "sold" then
            support.collect(sales, MAIN, support.saleMail("Ornate Helm", 1, 60))
            helms.sold = helms.sold + 1
          else
            cameBack(sales, fate, HELM_ID, HELM, "Ornate Helm", 1)
          end
          local ended = fate == "cancelled" and "cancelled" or "finished"
          helms[ended] = helms[ended] + 1
        end
      end
      local function check(when)
        local record = sales:auctionRecord()
        local mine, other = record[SILK_ID], record[HELM_ID]
        local text = ("case %d, %s"):format(case, when)
        assert.are.same({ silk.finished, silk.cancelled, silk.inPart }, { mine.finished, mine.cancelled, mine.inPart },
          text)
        assert.is_true(math.abs(mine.sold - silk.sold) < 1e-8, text)
        assert.are.same({ helms.sold, helms.finished, helms.cancelled }, { other.sold, other.finished,
          other.cancelled }, text)
        for _, totals in ipairs(sales:itemTotals(MAIN)) do
          assert.are.equal(totals.itemID == SILK_ID and silk.units or helms.sold, totals.sold, text)
        end
      end
      check("kept")
      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()
      assert.are.equal(0, #ports.savedState.sales.postings)
      check("folded away")
    end
  end)

  it("counts each auction of an item's post", function()
    local sales = support.newSales()
    post(sales, HELM_ID, "Ornate Helm", 3, { auctions = 3 })
    support.collect(sales, MAIN, support.saleMail("Ornate Helm", 1, 60))
    support.collect(sales, MAIN, support.saleMail("Ornate Helm", 1, 60))
    cameBack(sales, "expired", HELM_ID, HELM, "Ornate Helm", 1)

    assert.are.same({ 2, 1, 0, 3 }, countsOf(sales, HELM_ID))
  end)

  it("adds up every character's", function()
    local sales = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 20)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
    post(sales, SILK_ID, "Silk Cloth", 20, nil, ALT)
    cameBack(sales, "expired", SILK_ID, SILK, "Silk Cloth", 20, ALT)

    assert.are.same({ 1, 1, 0, 2 }, countsOf(sales, SILK_ID))
  end)

  it("remembers the last duration posted for and the last deposit of each", function()
    local sales, _, ports = support.newSales()
    local first = post(sales, SILK_ID, "Silk Cloth", 20, { duration = 1 })
    ports.clock.set(ports.clock.now() + 60)
    local second = post(sales, SILK_ID, "Silk Cloth", 10, { duration = 3 })
    ports.clock.set(ports.clock.now() + 60)
    post(sales, SILK_ID, "Silk Cloth", 5, { duration = 3 })
    first.deposit, second.deposit = 40, 60

    local record = sales:auctionRecord()[SILK_ID]

    assert.are.equal(3, record.duration)
    assert.are.same({ [1] = { copper = 40, quantity = 20 }, [3] = { copper = 60, quantity = 10 } }, record.deposits)
  end)

  it("keeps its counts when old postings are folded away, and changes no other total", function()
    local sales, _, ports = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 200)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 150, 9000))
    cameBack(sales, "expired", SILK_ID, SILK, "Silk Cloth", 50)
    local totals = sales:itemTotals(MAIN)[1]
    ports.clock.set(ports.clock.now() + 91 * DAY)

    sales:prune()

    assert.are.equal(0, #ports.savedState.sales.postings)
    assert.are.same({ 0.75, 0.25, 0, 1 }, countsOf(sales, SILK_ID))
    assert.are.same(totals, sales:itemTotals(MAIN)[1])
  end)

  it("says what the player last posted anything for, folded away or not", function()
    local sales, _, ports = support.newSales()
    local now = ports.clock.now()
    local function last()
      return (select(2, sales:auctionRecord()))
    end
    assert.is_nil(last())
    post(sales, HELM_ID, "Ornate Helm", 1, { duration = 2 })
    assert.are.equal(2, last())
    ports.clock.set(now + DAY)
    post(sales, SILK_ID, "Silk Cloth", 20, { duration = 1 }, ALT)
    assert.are.equal(1, last())
    ports.clock.set(now + 95 * DAY)
    sales:prune()
    assert.are.equal(1, last())
    -- One whose duration wasn't seen says nothing.
    post(sales, HELM_ID, "Ornate Helm", 1).duration = nil
    assert.are.equal(1, last())
  end)

  it("remembers the last terms after their postings are folded away", function()
    local sales, _, ports = support.newSales()
    local now = ports.clock.now()
    local function postAt(days, quantity, duration, deposit)
      ports.clock.set(now + days * DAY)
      local posting = post(sales, SILK_ID, "Silk Cloth", quantity, { duration = duration })
      posting.deposit = deposit
      return posting
    end
    postAt(0, 20, 1, 40)
    postAt(1, 10, 3, 60)
    local before = sales:auctionRecord()[SILK_ID]
    ports.clock.set(now + 95 * DAY)
    assert.are.equal(2, sales:prune())
    assert.are.same({ before.duration, before.deposits },
      { sales:auctionRecord()[SILK_ID].duration, sales:auctionRecord()[SILK_ID].deposits })

    -- A later one stands instead, pruned or not, for its own duration.
    postAt(96, 5, 1, 9)
    local record = sales:auctionRecord()[SILK_ID]
    assert.are.equal(1, record.duration)
    assert.are.same({ [1] = { copper = 9, quantity = 5 }, [3] = { copper = 60, quantity = 10 } }, record.deposits)
    ports.clock.set(now + 200 * DAY)
    assert.are.equal(1, sales:prune())
    assert.are.same(record.deposits, sales:auctionRecord()[SILK_ID].deposits)
  end)

  it("goes by when it was posted, though a later posting is folded away before an older one", function()
    local sales, _, ports = support.newSales()
    local now = ports.clock.now()
    local older = post(sales, SILK_ID, "Silk Cloth", 20, { duration = 1 })
    ports.clock.set(now + DAY)
    local newer = post(sales, SILK_ID, "Silk Cloth", 10, { duration = 3 })
    older.deposit, newer.deposit = 40, 60
    older.settledAt, newer.settledAt = now + 20 * DAY, now + 2 * DAY
    ports.clock.set(now + 100 * DAY)
    assert.are.equal(1, sales:prune())

    assert.are.equal(3, sales:auctionRecord()[SILK_ID].duration)
    ports.clock.set(now + 120 * DAY)
    sales:prune()
    assert.are.equal(3, sales:auctionRecord()[SILK_ID].duration)
    assert.are.same({ [1] = { copper = 40, quantity = 20 }, [3] = { copper = 60, quantity = 10 } },
      sales:auctionRecord()[SILK_ID].deposits)
  end)

  it("knows no terms of what was folded away before they were kept", function()
    local sales, _, ports = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 20).deposit = 40
    ports.clock.set(ports.clock.now() + 91 * DAY)
    sales:prune()
    ports.savedState.sales.archive.terms = nil

    local record = sales:auctionRecord()[SILK_ID]
    assert.is_nil(record.duration)
    assert.are.same({}, record.deposits)
  end)

  it("counts nothing for what was folded away before auctions were counted", function()
    local sales, _, ports = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 20)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
    ports.clock.set(ports.clock.now() + 91 * DAY)
    sales:prune()
    ports.savedState.sales.archive.terms = nil

    assert.are.same({ 0, 0, 0, 0 }, countsOf(sales, SILK_ID))
  end)

  it("keeps two items of one name apart, folded away or not", function()
    local sales, _, ports = support.newSales()
    for _ = 1, 3 do
      post(sales, SILK_ID, "Twin", 1)
      support.collect(sales, MAIN, support.saleMail("Twin", 1, 60))
    end
    for _ = 1, 2 do
      post(sales, HELM_ID, "Twin", 1)
      cameBack(sales, "expired", HELM_ID, HELM, "Twin", 1)
    end
    for days = 0, 91, 91 do
      ports.clock.set(ports.clock.now() + days * DAY)
      sales:prune()
      assert.are.same({ 3, 0, 0, 3 }, countsOf(sales, SILK_ID))
      assert.are.same({ 0, 2, 0, 2 }, countsOf(sales, HELM_ID))
    end
    assert.are.equal(0, #ports.savedState.sales.postings)
  end)

  -- As the branch 0.6.0 was made on kept them for a while.
  it("still reads counts folded away by name, once, beside those by ID", function()
    local sales, _, ports = support.newSales()
    local function foldAwaySale()
      post(sales, SILK_ID, "Silk Cloth", 20)
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", 20, 1200))
      ports.clock.set(ports.clock.now() + 91 * DAY)
      sales:prune()
    end
    foldAwaySale()
    local archive = ports.savedState.sales.archive
    local byName, byID = archive.items[MAIN]["Silk Cloth"], archive.terms[SILK_ID]
    for _, field in ipairs({ "auctionsSold", "auctionsExpired", "auctionsCancelled", "auctionsInPart" }) do
      assert.is_nil(byName[field])
      byName[field], byID[field] = byID[field], nil
    end
    assert.are.same({ 1, 0, 0, 1 }, countsOf(sales, SILK_ID))
    foldAwaySale()
    assert.are.same({ 2, 0, 0, 2 }, countsOf(sales, SILK_ID))
  end)
end)
