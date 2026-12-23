-- What waits in the mail (Core/Reminders.lua): when auctions end, and the
-- line at login.

local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local Reminders = trackerSupport.loadCore().Reminders

local MAIN, ALT = "Grim-", "Zap-"
local SILK_ID = 4306
local HOUR, DAY = 3600, 86400
local NOW = 10000000

local function name(character)
  return (character:gsub("%-$", ""))
end

local function lineOf(savedState, awaiting, leftOut, now)
  return Reminders.line(Reminders.waiting(savedState, awaiting or {}, leftOut or {}, now or NOW), now or NOW, name)
end

local function ended(character, endsAt, auctions)
  return { character = character, endsAt = endsAt, auctions = auctions or 1 }
end

describe("when a listing ends", function()
  local function text(secondsLeft, listing)
    listing = listing or {}
    listing.endsAt = NOW + secondsLeft
    return Reminders.endsText(listing, NOW)
  end

  it("says so as the owned auctions gave it, and about when worked out", function()
    assert.are.equal("in 2h", text(2 * HOUR + 1800, { endIsRead = true }))
    assert.are.equal("about 23h", text(DAY - 1))
    assert.are.equal("in 45m", text(45 * 60 + 5, { endIsRead = true }))
    assert.are.equal("about 1m", text(1))
  end)

  it("says ended, unless it was seen up after its end", function()
    assert.are.equal("ended", text(0))
    assert.are.equal("ended", text(-60, { endIsRead = true }))
    assert.are.equal("—", text(HOUR, { endIsUnknown = true }))
  end)

  it("tells from a listing whether its end was read", function()
    local sales, _, ports = support.newSales()
    local posting = support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60))
    posting.auctionIDs = { 7001 }
    assert.are.equal("about 8h", Reminders.endsText(sales:openListings(MAIN)[1], ports.clock.now()))

    sales:ownedAuctions(MAIN, { { auctionID = 7001, itemID = SILK_ID, active = true, timeLeftSeconds = 5 * HOUR } })
    assert.are.equal("in 5h", Reminders.endsText(sales:openListings(MAIN)[1], ports.clock.now()))
  end)
end)

describe("a look at the mailbox", function()
  it("keeps when the first mail that holds something runs out, from when the mailbox was opened", function()
    local state = {}
    assert.is_true(Reminders.lookedAt(state, MAIN, {
      { holds = true, daysLeft = 20 }, { holds = false, daysLeft = 0.5 }, { holds = true, daysLeft = 2.5 },
    }, NOW, NOW + 600))
    assert.are.same({ [MAIN] = {
      seenAt = NOW + 600, expiresAt = NOW + 2.5 * DAY, expiries = { NOW + 2.5 * DAY, NOW + 20 * DAY },
    } }, state.mailboxes)

    Reminders.lookedAt(state, MAIN, { { holds = false } }, NOW, NOW + 700)
    assert.are.same({ seenAt = NOW + 700 }, state.mailboxes[MAIN])
  end)

  it("keeps no more mails than an inbox shows, the first to run out", function()
    local state, mails = {}, {}
    for index = 1, 130 do
      mails[index] = { holds = true, daysLeft = (index * 37 % 130 + 1) / 5 }
    end
    Reminders.lookedAt(state, MAIN, mails, NOW, NOW)
    local expiries = state.mailboxes[MAIN].expiries
    assert.are.equal(100, #expiries)
    assert.are.equal(state.mailboxes[MAIN].expiresAt, expiries[1])
    assert.are.equal(NOW + 0.2 * DAY, expiries[1])
    assert.are.equal(NOW + 20 * DAY, expiries[100])
  end)

  it("keeps nothing of a mailbox that can't be read, and what was known stays", function()
    local state = { mailboxes = { [MAIN] = { seenAt = 1, expiresAt = 2 } } }
    assert.is_false(Reminders.lookedAt(state, MAIN, { { holds = true } }, NOW, NOW))
    assert.is_false(Reminders.lookedAt(state, MAIN, { { daysLeft = 3 } }, NOW, NOW))
    assert.are.same({ seenAt = 1, expiresAt = 2 }, state.mailboxes[MAIN])
  end)
end)

describe("the line at login", function()
  it("is none when nothing waits", function()
    assert.is_nil(lineOf({}))
    assert.is_nil(lineOf({ mailboxes = { [MAIN] = { seenAt = NOW - DAY, expiresAt = NOW + 6 * DAY } } }))
    assert.is_nil(lineOf({ mailboxes = { [MAIN] = { seenAt = NOW - 9 * DAY, expiresAt = NOW - 1 } } }))
  end)

  it("counts the auctions that ended since each character's mailbox was looked at", function()
    local state = { mailboxes = { [MAIN] = { seenAt = NOW - DAY }, [ALT] = { seenAt = NOW - DAY } } }
    assert.are.equal("5 auctions ended since you last checked the mail (Grim 3, Zap 2).", lineOf(state, {
      ended(MAIN, NOW - HOUR, 3), ended(MAIN, NOW - 2 * DAY), ended(ALT, NOW - 2), ended(ALT, NOW - 3),
    }))
    assert.are.equal("1 auction ended since you last checked the mail (Zap 1).", lineOf(state, { ended(ALT, NOW - 2) }))
  end)

  it("goes by when net worth last saw the mail, before looks were kept", function()
    local state = { inventory = { characters = { [MAIN] = { mailGold = { copper = 0, seenAt = NOW - DAY } } } } }
    local postings = { ended(MAIN, NOW - 2 * DAY), ended(MAIN, NOW - HOUR), ended(ALT, NOW - 31 * DAY) }
    assert.are.equal("1 auction ended since you last checked the mail (Grim 1).", lineOf(state, postings))
  end)

  it("says when mail runs out within 5 days, soonest first", function()
    local state = { mailboxes = {
      [MAIN] = { seenAt = 1, expiresAt = NOW + 4 * DAY + 5 }, [ALT] = { seenAt = 1, expiresAt = NOW + 20 * HOUR },
    } }
    assert.are.equal("Mail runs out on Zap in 20h, Grim in 4 days.", lineOf(state))
  end)

  it("goes on to the next mail once the first has run out", function()
    for _, days in ipairs({ { 6, 10 }, { 10, 6 } }) do
      local state = {}
      Reminders.lookedAt(state, MAIN, { { holds = true, daysLeft = days[1] }, { holds = true, daysLeft = days[2] } },
        NOW, NOW)
      local function after(count)
        return lineOf(state, nil, nil, NOW + count * DAY)
      end
      assert.is_nil(after(0))
      assert.are.equal("Mail runs out on Grim in 3 days.", after(3))
      assert.are.equal("Mail runs out on Grim in 4 days.", after(6))
      assert.are.equal("Mail runs out on Grim in 3 days.", after(7))
      assert.is_nil(after(10))
    end
  end)

  it("says both in one line, and names three characters at most", function()
    local state = { mailboxes = { [MAIN] = { seenAt = 1, expiresAt = NOW + 3 * DAY } } }
    assert.are.equal("5 auctions ended since you last checked the mail (E 2, A 1, B 1 and 1 more)."
      .. " Mail runs out on Grim in 3 days.", lineOf(state, {
      ended("A-", NOW - 1), ended("B-", NOW - 1), ended("C-", NOW - 1), ended("E-", NOW - 1, 2),
    }))
  end)

  it("leaves out the characters left out of net worth", function()
    local state = { mailboxes = { [ALT] = { seenAt = 1, expiresAt = NOW + DAY } } }
    assert.is_nil(lineOf(state, { ended(ALT, NOW - 1) }, { [ALT] = true }))
  end)

  it("counts what the sales record says awaits mail, until the mailbox is looked at", function()
    local sales, _, ports = support.newSales()
    local state = ports.savedState
    support.postNow(sales, support.post(MAIN, SILK_ID, "Silk Cloth", 20, 60, { auctions = 4 }))
    assert.is_nil(lineOf(state, sales:awaitingMail(), nil, ports.clock.now()))

    ports.clock.set(ports.clock.now() + DAY)
    assert.matches("^4 auctions ended", lineOf(state, sales:awaitingMail(), nil, ports.clock.now()))

    Reminders.lookedAt(state, MAIN, {}, ports.clock.now(), ports.clock.now())
    assert.is_nil(lineOf(state, sales:awaitingMail(), nil, ports.clock.now() + HOUR))
  end)
end)
