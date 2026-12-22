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

  it("leaves cancelled auctions out of the finished ones", function()
    local sales = support.newSales()
    post(sales, SILK_ID, "Silk Cloth", 20)
    cameBack(sales, "cancelled", SILK_ID, SILK, "Silk Cloth", 20)
    assert.are.same({ 0, 0, 1, 0 }, countsOf(sales, SILK_ID))

    -- What sold before the cancel is a sale.
    post(sales, SILK_ID, "Silk Cloth", 20)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 300))
    cameBack(sales, "cancelled", SILK_ID, SILK, "Silk Cloth", 15)
    assert.are.same({ 1, 0, 1, 1 }, countsOf(sales, SILK_ID))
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
    local archived = ports.savedState.sales.archive.items[MAIN]["Silk Cloth"]
    archived.auctionsSold, archived.auctionsExpired, archived.auctionsCancelled = nil, nil, nil

    assert.are.same({ 0, 0, 0, 0 }, countsOf(sales, SILK_ID))
  end)
end)
