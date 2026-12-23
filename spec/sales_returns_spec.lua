-- Which posting an expired or cancelled mail goes back to, when expiries,
-- named cancels and sales are taken in another order than they happened
-- (Core/Settling.lua, ADR 0007).
local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN = "Farmer-Realm"
local SILK_ID = 4306
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")
local HOUR = 3600
local START = 1000000

local taken = 0
-- Takes a returned mail of `units` silk whose whole mail held mailUnits.
local function back(sales, kind, units, mailUnits)
  taken = taken + 1
  sales:mailTaken(MAIN, {
    kind = kind, name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = units,
    signature = kind .. " " .. taken, inInbox = 1, mailUnits = mailUnits,
  })
  sales:inboxChanged(function() return 0 end)
end

-- Posts `quantity` silk at `price` in `auctions` auctions with these IDs,
-- for the duration index given (1: 2 hours, 2: 8, 3: 24).
local function post(sales, quantity, price, auctions, ids, duration)
  local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", quantity, price,
    { auctions = auctions, duration = duration or 1 }))
  posting.auctionIDs = ids
  return posting
end

local function counts(posting)
  return { posting.sold, posting.expired, posting.cancelled }
end

describe("returns taken out of order", function()
  it("gives an expiry none of a posting's units pending a cancel", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local expiring = post(sales, 20, 10, 1, { 1 })
    ports.clock.set(START + 60)
    local cancelled = post(sales, 10, 20, 1, { 2 })
    ports.clock.set(START + 600)
    sales:auctionCancelled(2)

    -- Both have ended; the expiry is taken first.
    ports.clock.set(START + 13 * HOUR)
    back(sales, "expired", 20, 20)
    back(sales, "cancelled", 10, 10)

    assert.are.same({ 0, 20, 0 }, counts(expiring))
    assert.are.same({ 0, 0, 10 }, counts(cancelled))
  end)

  it("sells an item posting's other auction, not its cancelled one, and moves the guessed expiry", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local expiring = post(sales, 10, 20, 1, { 1 })
    ports.clock.set(START + 60)
    -- Two auctions of 10: one cancelled, the other sells.
    local twoAuctions = post(sales, 20, 10, 2, { 2, 3 }, 3)
    ports.clock.set(START + 600)
    sales:auctionCancelled(2)

    ports.clock.set(START + 49 * HOUR)
    back(sales, "expired", 10, 10)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 100))
    back(sales, "cancelled", 10, 10)

    assert.are.same({ 10, 0, 10 }, counts(twoAuctions))
    assert.are.same({ 0, 10, 0 }, counts(expiring))
  end)

  it("gives a cancelled mail to the posting with as many units pending", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local expiring = post(sales, 10, 30, 1, { 1 })
    ports.clock.set(START + 60)
    -- 18 of a commodity of 20 sell, then it is cancelled: 2 come back.
    local partly = post(sales, 20, 10, 1, { 2 }, 3)
    -- 21 cancelled, back as attachments of 20 and 1.
    local whole = post(sales, 21, 20, 1, { 3 }, 3)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 18, 180))
    sales:auctionCancelled(2)
    sales:auctionCancelled(3)

    ports.clock.set(START + 13 * HOUR)
    back(sales, "cancelled", 20, 21)
    back(sales, "cancelled", 1, 1)
    back(sales, "cancelled", 2, 2)
    back(sales, "expired", 10, 10)

    assert.are.same({ 18, 0, 2 }, counts(partly))
    assert.are.same({ 0, 0, 21 }, counts(whole))
    assert.are.same({ 0, 10, 0 }, counts(expiring))
  end)

  it("gives both attachments of a cancelled commodity's mail, taken whole, to its posting", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local other = post(sales, 10, 50, 1, { 1 }, 3)
    ports.clock.set(START + 60)
    local commodity = post(sales, 300, 10, 1, { 2 }, 3)
    ports.clock.set(START + 600)
    sales:auctionCancelled(2)

    -- The mail holds 200 and 100, both taken in one loot before the inbox
    -- changes; each take says the whole mail and the loot.
    for index, units in ipairs({ 200, 100 }) do
      sales:mailTaken(MAIN, {
        kind = "cancelled", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = units,
        signature = "cancelled attachment " .. index, inInbox = 1, mailUnits = 300, mailTake = "loot 1",
      })
    end
    sales:inboxChanged(function() return 0 end)

    assert.are.same({ 0, 0, 300 }, counts(commodity))
    assert.are.same({ 0, 0, 0 }, counts(other))
  end)

  it("gives a cancelled commodity's mail to its posting whichever of its stacks leaves first", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local other = post(sales, 10, 50, 1, { 1 }, 3)
    ports.clock.set(START + 60)
    local commodity = post(sales, 300, 10, 1, { 2 }, 3)
    ports.clock.set(START + 600)
    sales:auctionCancelled(2)

    -- The mail of 200 and 100 is looted whole: each take says the whole
    -- mail and which loot it was. With the bags nearly full, the 100 leave
    -- first and the 200 only later.
    local stacks = { { units = 200, signature = "stack 200" }, { units = 100, signature = "stack 100" } }
    for _, attachment in ipairs(stacks) do
      sales:mailTaken(MAIN, {
        kind = "cancelled", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = attachment.units,
        signature = attachment.signature, inInbox = 1, mailUnits = 300, mailTake = "loot 1",
      })
    end
    sales:inboxChanged(function(signature) return signature == "stack 200" and 1 or 0 end)
    sales:inboxChanged(function() return 0 end)

    assert.are.same({ 0, 0, 300 }, counts(commodity))
    assert.are.same({ 0, 0, 0 }, counts(other))
  end)

  it("counts a return on no posting once every one it could be of has sold", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local first = post(sales, 5, 10, 1, { 1 }, 3)
    ports.clock.set(START + 60)
    local second = post(sales, 5, 20, 1, { 2 }, 3)

    -- An expiry of a posting from before Kezan is guessed onto the oldest.
    ports.clock.set(START + 600)
    back(sales, "expired", 5, 5)
    assert.are.same({ 0, 5, 0 }, counts(first))
    ports.clock.set(START + 1200)
    local later = post(sales, 5, 30, 1, { 3 }, 3)
    -- The first sells, and the guess moves to the second; that sells too,
    -- and only a posting made after the mail was taken is left.
    ports.clock.set(START + 1800)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 50))
    assert.are.same({ { 5, 0, 0 }, { 0, 5, 0 } }, { counts(first), counts(second) })
    ports.clock.set(START + 2400)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 5, 100))

    assert.are.same({ 5, 0, 0 }, counts(first))
    assert.are.same({ 5, 0, 0 }, counts(second))
    assert.are.same({ 0, 0, 0 }, counts(later))
  end)

  it("moves a guessed expiry only to a posting made before its mail was taken", function()
    local sales, _, ports = support.newSales()
    ports.clock.set(START)
    local expiring = post(sales, 10, 10, 1, { 1 })
    ports.clock.set(START + 60)
    local selling = post(sales, 10, 20, 1, { 2 })

    -- The expiry goes to the posting that ended last, which sold.
    ports.clock.set(START + 13 * HOUR)
    back(sales, "expired", 10, 10)
    ports.clock.set(START + 14 * HOUR)
    local later = post(sales, 10, 30, 1, { 3 })
    ports.clock.set(START + 27 * HOUR)
    support.collect(sales, MAIN, support.saleMail("Silk Cloth", 10, 200))

    assert.are.same({ 10, 0, 0 }, counts(selling))
    assert.are.same({ 0, 10, 0 }, counts(expiring))
    assert.are.same({ 0, 0, 0 }, counts(later))
  end)
end)
