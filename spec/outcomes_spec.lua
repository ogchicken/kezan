local support = require("spec.support.outcomes")
local salesSupport = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN = "Farmer-Realm"
local ALT = "Banker-Realm"
local SILK_ID, CLAM_ID, ARROW_ID = 4306, 5523, 2512
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")
local CLAM = trackerSupport.itemLink(CLAM_ID, "Small Barnacled Clam")
local ARROW = trackerSupport.itemLink(ARROW_ID, "Rough Arrow")
local DAY = 86400

local function loot(world, at, link, quantity)
  salesSupport.lootSession(world.tracker, world.clock, at, link, quantity)
end

local function left(world, kind, units, extra)
  local fact = { kind = kind, character = MAIN, itemID = SILK_ID, units = units }
  for field, value in pairs(extra or {}) do
    fact[field] = value
  end
  return world.outcomes:left(fact)
end

local function detailAt(world, index)
  local list = world.ports.savedState.history
  return world.tracker:sessionDetail(world.ns.StoredSession.key(list[index]))
end

local function figuresAt(world, index)
  return support.figures(world, detailAt(world, index))
end

-- The parts that aren't 0.
local function parts(figures)
  local some = {}
  for name, units in pairs(figures.parts) do
    if units ~= 0 then
      some[name] = units
    end
  end
  return some
end

local function post(world, units, price)
  return salesSupport.postNow(world.sales, salesSupport.post(MAIN, SILK_ID, "Silk Cloth", units, price or 100))
end

describe("what became of a session's loot", function()
  it("tells vendored loot with what the merchant paid", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 4, { copper = 600 })
    support.bags(world, MAIN, { [SILK_ID] = 6 })
    local figures = figuresAt(world, 1)
    assert.are.same({ vendored = 4, held = 6 }, parts(figures))
    assert.are.equal(10, figures.looted)
    assert.are.equal(600, figures.vendoredCopper)
    assert.is_nil(figures.vendoredAbout)
  end)

  it("says when a vendor sale's coin is worked out, and when it isn't known", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 4, { copper = 600, about = true })
    left(world, "vendored", 2)
    local figures = figuresAt(world, 1)
    assert.is_true(figures.vendoredAbout)
    assert.are.equal(600, figures.vendoredCopper)
    assert.are.equal(2, figures.vendoredUnpriced)
  end)

  it("gives units to the oldest session first, up to what each looted", function()
    local world = support.new()
    loot(world, 1000000, SILK, 5)
    loot(world, 1001000, SILK, 5)
    left(world, "vendored", 7, { copper = 700 })
    assert.are.same({ vendored = 5, unaccounted = 0 }, {
      vendored = figuresAt(world, 1).parts.vendored, unaccounted = figuresAt(world, 1).parts.unaccounted,
    })
    assert.are.equal(500, figuresAt(world, 1).vendoredCopper)
    assert.are.equal(2, figuresAt(world, 2).parts.vendored)
    assert.are.equal(200, figuresAt(world, 2).vendoredCopper)
  end)

  it("leaves more units than were looted to no session", function()
    local world = support.new()
    loot(world, 1000000, SILK, 5)
    left(world, "vendored", 20, { copper = 2000 })
    assert.are.same({ vendored = 5 }, parts(figuresAt(world, 1)))
    assert.are.equal(500, figuresAt(world, 1).vendoredCopper)
  end)

  it("names destroyed loot with its value, in none of the session's figures", function()
    local prices = trackerSupport.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } })
    local facts = trackerSupport.fakeItemFacts({ [SILK] = { itemID = SILK_ID, quality = 1, soulbound = false,
      vendorValue = 10 } })
    local world = support.new({ priceSource = prices, itemFacts = facts })
    loot(world, 1000000, SILK, 10)
    local before = detailAt(world, 1)
    left(world, "destroyed", 3)
    left(world, "vendored", 3, { copper = 30 })
    local after = detailAt(world, 1)
    assert.are.same(before, after)
    local figures = support.figures(world, after)
    assert.are.equal(3, figures.parts.destroyed)
    assert.are.equal(3 * after.items[1].itemValue, figures.destroyedValue)
    assert.is_true(figures.destroyedValue > 0)
  end)

  it("knows of nothing before anything left", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    support.bags(world, MAIN, { [SILK_ID] = 10 })
    local figures = figuresAt(world, 1)
    assert.is_nil(figures.known)
    assert.are.same({ held = 10 }, parts(figures))
    assert.is_nil(world.ns.Outcomes.line(figures, tostring))
  end)

  it("has no figures for a session without loot", function()
    local world = support.new()
    world.tracker:start("Elwynn Forest")
    world.clock.set(1000600)
    world.tracker:stop()
    assert.is_nil(figuresAt(world, 1))
  end)

  it("adds the links of one item together", function()
    local world = support.new()
    world.tracker:start("Elwynn Forest")
    local bear = SILK:gsub("::::::::60", "::::::1200:1:60")
    world.tracker:chatLine("loot", "You receive loot: " .. SILK)
    world.tracker:chatLine("loot", "You receive loot: " .. bear)
    world.clock.set(1000600)
    world.tracker:stop()
    left(world, "vendored", 2, { copper = 200 })
    local figures = figuresAt(world, 1)
    assert.are.equal(1, #figures.items)
    assert.are.same({ vendored = 2 }, parts(figures))
  end)

  it("reads nothing it can't", function()
    local world = support.new()
    loot(world, 1000000, SILK, 5)
    assert.is_nil(world.outcomes:left(nil))
    assert.is_nil(left(world, "eaten", 1))
    assert.is_nil(left(world, "used", 0))
    assert.is_nil(left(world, "used", 1.5))
    assert.is_nil(left(world, "used", 1, { itemID = "4306" }))
    assert.are.same({ unaccounted = 5 }, parts(figuresAt(world, 1)))
  end)
end)

describe("one tally with the sales", function()
  it("never gives a vendored unit to a posting", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 8, { copper = 80 })
    local posting = post(world, 10)
    assert.are.equal(2, posting.shares[1].units)
    assert.are.same({ vendored = 8, listed = 2 }, parts(figuresAt(world, 1)))
  end)

  it("never gives a listed or sold unit to a vendor sale", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    post(world, 8)
    salesSupport.collect(world.sales, MAIN, salesSupport.saleMail("Silk Cloth", 3, 300))
    left(world, "vendored", 10, { copper = 100 })
    local figures = figuresAt(world, 1)
    assert.are.same({ sold = 3, listed = 5, vendored = 2 }, parts(figures))
    assert.are.equal(285, figures.soldCopper)
  end)

  it("frees units that came back unsold", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    post(world, 10)
    world.sales:mailTaken(MAIN, { kind = "expired", name = "Silk Cloth", itemID = SILK_ID, link = SILK,
      quantity = 10, signature = "a", inInbox = 1, mailUnits = 10 })
    world.sales:inboxChanged(function() return 0 end)
    left(world, "vendored", 10, { copper = 100 })
    assert.are.same({ vendored = 10 }, parts(figuresAt(world, 1)))
  end)

  it("ties a posting's units given back by a wrong guess to no more than is left", function()
    local world = support.new()
    loot(world, 1000000, SILK, 5)
    local first = post(world, 5, 100)
    world.clock.set(world.clock.now() + 60)
    local second = post(world, 5, 200)
    -- The second expired, but its mail names neither, so the first is
    -- guessed; its units are then sold to a merchant.
    world.sales:mailTaken(MAIN, { kind = "expired", name = "Silk Cloth", itemID = SILK_ID, link = SILK,
      quantity = 5, signature = "a", inInbox = 1, mailUnits = 5 })
    world.sales:inboxChanged(function() return 0 end)
    assert.are.equal(5, first.expired)
    left(world, "vendored", 5, { copper = 50 })
    salesSupport.collect(world.sales, MAIN, salesSupport.saleMail("Silk Cloth", 5, 500))
    assert.are.equal(5, first.sold)
    assert.are.equal(5, second.expired)
    assert.are.same({ vendored = 5 }, parts(figuresAt(world, 1)))
    assert.are.equal(0, world.sales:unitsTaken(SILK_ID)[SILK_ID][world.ns.Sales.sessionKey(MAIN, 1000000)])
  end)

  it("shares as before with no outcomes to ask", function()
    local sales, tracker, ports = salesSupport.newSales()
    salesSupport.lootSession(tracker, ports.clock, 1000000, SILK, 10)
    local posting = salesSupport.postNow(sales, salesSupport.post(MAIN, SILK_ID, "Silk Cloth", 12, 100))
    assert.are.equal(10, posting.shares[1].units)
  end)

  it("changes no figure of the Sales section", function()
    local function played(with)
      local world = support.new()
      loot(world, 1000000, SILK, 10)
      if with then
        left(world, "vendored", 6, { copper = 60 })
        left(world, "destroyed", 2)
      end
      post(world, 8)
      salesSupport.collect(world.sales, MAIN, salesSupport.saleMail("Silk Cloth", 3, 300))
      return {
        totals = world.sales:itemTotals(), open = world.sales:openListings(), waiting = world.sales:awaitingMail(),
        events = world.sales:recentEvents(), record = world.sales:auctionRecord(),
      }
    end
    local function withoutShares(figures)
      for _, posting in ipairs(figures.open) do
        posting.shares = nil
      end
      return figures
    end
    assert.are.same(withoutShares(played(false)), withoutShares(played(true)))
  end)
end)

describe("buying back", function()
  it("undoes the vendor sale, coin and all", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 4, { copper = 40 })
    left(world, "vendored", 5, { copper = 50 })
    assert.are.equal(4, world.outcomes:boughtBack(MAIN, SILK_ID, 4))
    local figures = figuresAt(world, 1)
    assert.are.same({ vendored = 5, unaccounted = 5 }, parts(figures))
    assert.are.equal(50, figures.vendoredCopper)
    left(world, "destroyed", 5)
    assert.are.same({ vendored = 5, destroyed = 5 }, parts(figuresAt(world, 1)))
  end)

  it("takes part of a sale when no sale is of that many", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 10, { copper = 101 })
    assert.are.equal(4, world.outcomes:boughtBack(MAIN, SILK_ID, 4))
    local figures = figuresAt(world, 1)
    assert.are.equal(6, figures.parts.vendored)
    assert.are.equal(61, figures.vendoredCopper)
  end)

  it("matches a sale of no session's loot first of all by its units", function()
    local world = support.new()
    left(world, "vendored", 3, { copper = 30 })
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 10, { copper = 100 })
    world.outcomes:boughtBack(MAIN, SILK_ID, 3)
    assert.are.equal(10, figuresAt(world, 1).parts.vendored)
  end)

  it("undoes no sale of a day ago, nor another character's", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 4, { copper = 40 })
    assert.are.equal(0, world.outcomes:boughtBack(ALT, SILK_ID, 4))
    world.clock.set(world.clock.now() + DAY + 1)
    assert.are.equal(0, world.outcomes:boughtBack(MAIN, SILK_ID, 4))
    assert.are.equal(0, world.outcomes:boughtBack(MAIN, SILK_ID, nil))
  end)
end)

describe("mail to one's own characters", function()
  it("isn't a loss, and comes back when the character has the units again", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "mailed", 10, { to = ALT })
    assert.are.same({ mailed = 10 }, parts(figuresAt(world, 1)))
    -- The bank character sent 6 back, and they are posted.
    local posting = post(world, 6)
    assert.are.equal(6, posting.shares[1].units)
    assert.are.same({ mailed = 4, listed = 6 }, parts(figuresAt(world, 1)))
  end)

  it("gives a posting what is left at hand before what was mailed", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "mailed", 10, { to = ALT })
    loot(world, 1002000, SILK, 10)
    local posting = post(world, 12)
    assert.are.equal(2, #posting.shares)
    assert.are.equal(2, posting.shares[1].units)
    assert.are.equal(10, posting.shares[2].units)
  end)

  it("takes no units back that were sent to someone else", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "sent", 10)
    assert.are.equal(0, #post(world, 6).shares)
    assert.are.same({ sent = 10 }, parts(figuresAt(world, 1)))
  end)

  it("takes mailed units back from the archive too", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "mailed", 10, { to = ALT })
    world.clock.set(world.clock.now() + 91 * DAY)
    assert.are.equal(1, world.outcomes:prune())
    left(world, "vendored", 3, { copper = 30 })
    assert.are.same({ mailed = 7, vendored = 3 }, parts(figuresAt(world, 1)))
  end)
end)

describe("items used", function()
  it("are one record for an hour of arrows", function()
    local world = support.new()
    loot(world, 1000000, ARROW, 200)
    for _ = 1, 50 do
      world.clock.set(world.clock.now() + 2)
      left(world, "used", 1, { itemID = ARROW_ID })
    end
    assert.are.equal(1, #world.ports.savedState.outcomes.records)
    assert.are.equal(50, figuresAt(world, 1).parts.used)
    world.clock.set(world.clock.now() + 3601)
    left(world, "used", 1, { itemID = ARROW_ID })
    assert.are.equal(2, #world.ports.savedState.outcomes.records)
  end)

  it("keep no record when no session looted them", function()
    local world = support.new()
    left(world, "used", 1)
    left(world, "destroyed", 1)
    left(world, "traded", 1)
    assert.are.equal(nil, world.ports.savedState.outcomes)
  end)

  it("aren't counted when the running session had them taken off", function()
    local world = support.new()
    loot(world, 1000000, CLAM, 3)
    world.tracker:start("Westfall")
    world.tracker:chatLine("loot", ("You receive loot: %sx2"):format(CLAM))
    -- The clam left the bags before its loot window told of it.
    left(world, "used", 1, { itemID = CLAM_ID })
    assert.is_true(world.tracker:lootWindowOpened(CLAM_ID))
    assert.is_true(world.outcomes:takenOff(MAIN, CLAM_ID))
    assert.is_false(world.outcomes:takenOff(MAIN, CLAM_ID))
    assert.are.same({ unaccounted = 3 }, parts(figuresAt(world, 1)))
  end)

  it("stay used a minute later", function()
    local world = support.new()
    loot(world, 1000000, CLAM, 3)
    left(world, "used", 1, { itemID = CLAM_ID })
    world.clock.set(world.clock.now() + 61)
    assert.is_false(world.outcomes:takenOff(MAIN, CLAM_ID))
    assert.are.equal(1, figuresAt(world, 1).parts.used)
  end)
end)

describe("loot still held", function()
  it("is the newest sessions' first, since the oldest loot leaves first", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    loot(world, 1002000, SILK, 10)
    support.bags(world, MAIN, { [SILK_ID] = 8 })
    support.bags(world, MAIN, { [SILK_ID] = 5 }, "bank")
    assert.are.equal(10, figuresAt(world, 2).parts.held)
    assert.are.equal(3, figuresAt(world, 1).parts.held)
    assert.are.equal(7, figuresAt(world, 1).parts.unaccounted)
  end)

  it("says when the bags and the bank were seen", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    support.bags(world, MAIN, {})
    local figures = figuresAt(world, 1)
    assert.are.equal(world.clock.now(), figures.bagsAt)
    assert.is_nil(figures.bankAt)
  end)

  it("counts nothing of the account bank, which every character would, but says how much it may be", function()
    local world = support.new()
    loot(world, 1000000, SILK, 2)
    world.tracker.character = ALT
    loot(world, 1002000, SILK, 2)
    for _, character in ipairs({ MAIN, ALT }) do
      left(world, "vendored", 1, { character = character, copper = 10 })
      support.bags(world, character, {})
    end
    world.netWorth:seenAccountBank({ items = { [SILK_ID] = 1 }, bound = {} }, world.clock.now())

    for index = 1, 2 do
      local figures = figuresAt(world, index)
      assert.are.same({ vendored = 1, unaccounted = 1 }, parts(figures))
      assert.are.equal(1, figures.inAccountBank)
    end
    support.bags(world, ALT, { [SILK_ID] = 1 })
    local figures = figuresAt(world, 2)
    assert.are.same({ vendored = 1, held = 1 }, parts(figures))
    assert.are.equal(0, figures.inAccountBank)
  end)

  -- What two characters hold at most what there is, however it is spread.
  it("never adds up to more than the characters hold", function()
    for inBags = 0, 4 do
      for shared = 0, 4 do
        local world = support.new()
        loot(world, 1000000, SILK, 3)
        world.tracker.character = ALT
        loot(world, 1002000, SILK, 3)
        support.bags(world, MAIN, { [SILK_ID] = inBags })
        support.bags(world, ALT, { [SILK_ID] = 1 })
        world.netWorth:seenAccountBank({ items = { [SILK_ID] = shared }, bound = {} }, world.clock.now())
        local held = 0
        for index = 1, 2 do
          local figures, sum = figuresAt(world, index), 0
          for _, units in pairs(figures.parts) do
            sum = sum + units
          end
          assert.are.equal(3, sum)
          held = held + figures.parts.held
        end
        assert.are.equal(math.min(3, inBags) + 1, held)
      end
    end
  end)

  it("is unknown for bags never seen", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    assert.is_nil(world.netWorth:held(MAIN))
    local figures = figuresAt(world, 1)
    assert.is_nil(figures.bagsAt)
    assert.are.same({ unaccounted = 10 }, parts(figures))
  end)
end)

describe("the saved outcomes", function()
  it("are made on first use and carry on after a reload", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    assert.is_nil(world.ports.savedState.outcomes)
    left(world, "vendored", 4, { copper = 40 })
    local later = support.new({ savedState = world.ports.savedState, clock = world.clock })
    assert.are.equal(4, figuresAt(later, 1).parts.vendored)
    left(later, "vendored", 10, { copper = 100 })
    assert.are.same({ vendored = 10 }, parts(figuresAt(later, 1)))
  end)

  it("fold after 90 days and read the same", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    left(world, "vendored", 4, { copper = 45, about = true })
    left(world, "vendored", 1)
    left(world, "traded", 2)
    left(world, "destroyed", 1)
    local before = figuresAt(world, 1)
    world.clock.set(world.clock.now() + 91 * DAY)
    assert.are.equal(4, world.outcomes:prune())
    assert.are.equal(0, #world.ports.savedState.outcomes.records)
    assert.are.same(before, figuresAt(world, 1))
    local later = support.new({ savedState = world.ports.savedState, clock = world.clock })
    assert.are.same(before, figuresAt(later, 1))
    assert.are.same(world.outcomes:unitsGone(SILK_ID), later.outcomes:unitsGone(SILK_ID))
  end)

  it("drop a vendor sale of no session's loot after a day", function()
    local world = support.new()
    left(world, "vendored", 3, { copper = 30 })
    assert.are.equal(0, world.outcomes:prune())
    world.clock.set(world.clock.now() + DAY + 1)
    assert.are.equal(1, world.outcomes:prune())
  end)

  it("stay with the other sessions when one is deleted", function()
    local world = support.new()
    loot(world, 1000000, SILK, 5)
    loot(world, 1002000, SILK, 5)
    left(world, "vendored", 7, { copper = 70 })
    assert.is_true(world.tracker:deleteSession(detailAt(world, 1).key) ~= nil)
    assert.are.equal(2, figuresAt(world, 1).parts.vendored)
    left(world, "vendored", 5, { copper = 50 })
    assert.are.equal(5, figuresAt(world, 1).parts.vendored)
  end)
end)

describe("other sessions and characters", function()
  it("keep apart: a character's units come from its own sessions", function()
    local savedState, clock = {}, trackerSupport.fakeClock(1000000)
    local main = support.new({ savedState = savedState, clock = clock })
    loot(main, 1000000, SILK, 5)
    local alt = support.new({ savedState = savedState, clock = clock, character = ALT })
    loot(alt, 1002000, SILK, 5)
    alt.outcomes:left({ kind = "vendored", character = ALT, itemID = SILK_ID, units = 5, copper = 50 })
    assert.are.same({ unaccounted = 5 }, parts(figuresAt(alt, 1)))
    assert.are.same({ vendored = 5 }, parts(figuresAt(alt, 2)))
  end)

  it("leave what a newer session holds out of one set aside and brought back", function()
    local world = support.new()
    world.tracker:start("Westfall")
    world.tracker:chatLine("loot", ("You receive loot: %sx4"):format(SILK))
    world.tracker:aside()
    world.clock.set(world.clock.now() + 600)
    world.tracker:start("Duskwood")
    world.tracker:chatLine("loot", ("You receive loot: %sx3"):format(SILK))
    -- One of the seven is gone: the oldest loot leaves first.
    left(world, "vendored", 1, { copper = 10 })
    support.bags(world, MAIN, { [SILK_ID] = 6 })
    world.tracker:back()
    assert.are.same({ vendored = 1, held = 3 }, parts(support.figures(world, world.tracker:currentDetail())))
    assert.are.same({ held = 3 }, parts(figuresAt(world, 1)))
    -- With three gone from the bags unseen, they are missed from the older.
    support.bags(world, MAIN, { [SILK_ID] = 3 })
    assert.are.same({ vendored = 1, unaccounted = 3 },
      parts(support.figures(world, world.tracker:currentDetail())))
  end)

  it("read the current session as it goes", function()
    local world = support.new()
    loot(world, 1000000, SILK, 5)
    world.tracker:start("Westfall")
    world.tracker:chatLine("loot", ("You receive loot: %sx4"):format(SILK))
    left(world, "vendored", 7, { copper = 70 })
    support.bags(world, MAIN, { [SILK_ID] = 2 })
    assert.are.same({ vendored = 2, held = 2 }, parts(support.figures(world, world.tracker:currentDetail())))
    local ahead = figuresAt(world, 1)
    assert.are.same({ vendored = 5 }, parts(ahead))
    -- Stopping changes none of it.
    world.clock.set(world.clock.now() + 600)
    world.tracker:stop()
    assert.are.same({ vendored = 2, held = 2 }, parts(figuresAt(world, 2)))
  end)

  it("keep what became of the loot when a session is re-priced", function()
    local prices = trackerSupport.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } })
    local facts = trackerSupport.fakeItemFacts({ [SILK] = { itemID = SILK_ID, quality = 1, soulbound = false,
      vendorValue = 10 } })
    local world = support.new({ priceSource = prices, itemFacts = facts })
    loot(world, 1000000, SILK, 5)
    left(world, "vendored", 2, { copper = 20 })
    local before = figuresAt(world, 1)
    prices.set(SILK, 4000, 0)
    assert.is_truthy(world.tracker:reprice(detailAt(world, 1).key))
    assert.are.same(before, figuresAt(world, 1))
  end)
end)

describe("the copied line", function()
  it("names every part with its money", function()
    local world = support.new()
    loot(world, 1000000, SILK, 10)
    post(world, 3)
    salesSupport.collect(world.sales, MAIN, salesSupport.saleMail("Silk Cloth", 3, 300))
    left(world, "vendored", 2, { copper = 20, about = true })
    left(world, "traded", 1)
    support.bags(world, MAIN, { [SILK_ID] = 3 })
    local detail = detailAt(world, 1)
    detail.outcomes = support.figures(world, detail)
    local line = "Of 10 looted: 3 sold at auction (2s 85c), 2 vendored (about 20c), 1 traded, 3 still held,"
      .. " 1 unaccounted"
    assert.are.equal(line, world.ns.Outcomes.line(detail.outcomes, world.ns.Money.text))
    local text = world.ns.SessionText.of(detail, {
      priceSource = "none", sourceLabel = tostring, ahCut = 0, stalePrices = "use", timestamp = tostring,
    })
    assert.is_truthy(text:find(line, 1, true))
  end)
end)

describe("the block's summary", function()
  local summary = trackerSupport.loadCore().Outcomes.summary

  local function figures(some, known)
    local all, looted = {}, 0
    for _, name in ipairs(trackerSupport.loadCore().Outcomes.PARTS) do
      all[name] = some[name] or 0
      looted = looted + all[name]
    end
    return { parts = all, looted = looted, known = known ~= false or nil }
  end

  it("names the parts, most units first", function()
    assert.are.equal("Of 90 looted: 40 vendored, 30 sold at auction, 20 still held",
      summary(figures({ sold = 30, vendored = 40, held = 20 })))
  end)

  it("names three parts, what was destroyed always, and counts the rest", function()
    assert.are.equal("Of 101 looted: 40 vendored, 30 sold at auction, 1 destroyed, 30 more",
      summary(figures({ sold = 30, vendored = 40, held = 20, used = 10, destroyed = 1 })))
  end)

  it("names a last part instead of counting it", function()
    assert.are.equal("Of 100 looted: 40 vendored, 30 sold at auction, 20 still held, 10 used",
      summary(figures({ sold = 30, vendored = 40, held = 20, used = 10 })))
  end)

  it("is nil while nothing of the loot is known to have left", function()
    assert.is_nil(summary(nil))
    assert.is_nil(summary(figures({ held = 5 }, false)))
  end)
end)

describe("a mail's recipient", function()
  it("is the player's own character by its full name only", function()
    local Characters = trackerSupport.loadCore().Characters
    local saved = { characterKeys = { names = { ["Bran Holt"] = "Bran-", ["Bran Moss"] = "Bran Moss-" } } }
    assert.are.equal("Bran-", Characters.byFullName(saved, "Bran Holt"))
    assert.are.equal("Bran Moss-", Characters.byFullName(saved, " bran moss "))
    assert.is_nil(Characters.byFullName(saved, "Bran"))
    assert.is_nil(Characters.byFullName(saved, nil))
    assert.is_nil(Characters.byFullName({}, "Bran Holt"))
  end)
end)
