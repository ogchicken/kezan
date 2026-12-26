local support = require("spec.support.tracker")
local salesSupport = require("spec.support.sales")

-- The item page (Core/ItemPage.lua): each block says what the view it
-- comes from says.

local LINEN = support.itemLink(2589, "Linen Cloth")
local OWL = "|cff1eff00|Hitem:9794::::::771::60:::::::::|h[Bandit Cloak of the Owl]|h|r"
local BEAR = "|cff1eff00|Hitem:9794::::::1179::60:::::::::|h[Bandit Cloak of the Bear]|h|r"
local BANDIT, KOBOLD, CHEST = 116, 6, 2843
local MAIN, ALT = "Farmer-Realm", "Alt-Realm"

local clock, tracker, savedState, prices

local function newTracker(character)
  return support.newTracker({
    clock = clock, savedState = savedState, character = character, priceSource = prices,
    itemFacts = support.fakeItemFacts({
      [LINEN] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 10 },
      [OWL] = { itemID = 9794, quality = 2, soulbound = false, vendorValue = 100 },
      [BEAR] = { itemID = 9794, quality = 2, soulbound = false, vendorValue = 100 },
    }),
  })
end

local spawn = 0

-- Kills one of the mob, for `quantity` of the item, or none.
local function kill(npcID, link, quantity)
  spawn = spawn + 1
  local guid = ("Creature-0-5250-0-1429-%d-%d"):format(npcID, spawn)
  tracker:lootSources(nil, { { guid = guid, link = link or OWL, quantity = quantity or 1 } })
  tracker:chatLine("loot", "You receive loot: " .. (link or OWL) .. (quantity and "x" .. quantity or ""))
end

local function start()
  clock.set(clock.now() + 1000)
  tracker:start("Westfall")
end

local function stop()
  clock.set(clock.now() + 900)
  return tracker:stop()
end

describe("the item page", function()
  before_each(function()
    clock, savedState = support.fakeClock(1000000), {}
    prices = support.fakePriceSource({
      [LINEN] = { copper = 100, ageDays = 0 }, [OWL] = { copper = 9000, ageDays = 0 },
      [BEAR] = { copper = 400, ageDays = 0 },
    })
    tracker = newTracker(MAIN)
    start()
    kill(BANDIT, LINEN, 2)
    kill(BANDIT)
    kill(KOBOLD, LINEN, 1)
    stop()
    prices.set(LINEN, 200, 0)
    start()
    kill(BANDIT, LINEN, 3)
    spawn = spawn + 1
    tracker:lootSources(nil, { {
      guid = ("GameObject-0-5250-0-1429-%d-%d"):format(CHEST, spawn), link = LINEN, quantity = 4,
    } })
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x4")
    -- A won roll, from no window.
    clock.set(clock.now() + 60)
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x5")
    stop()
  end)

  it("gives the drops the mobs' and nodes' drop tables give", function()
    local drops = tracker:itemPage(2589, nil, 10).drops
    assert.are.equal(2, #drops.mobs)
    assert.are.equal(BANDIT, drops.mobs[1].npcID)
    for _, mob in ipairs(drops.mobs) do
      local tableOf = tracker:mobDropTable(mob.npcID)
      assert.are.equal(tableOf.kills, mob.kills)
      local expected
      for _, row in ipairs(tableOf.drops) do
        expected = row.itemID == 2589 and row or expected
      end
      expected.npcID, expected.kills, expected.isToCheck = mob.npcID, mob.kills, false
      assert.are.same(expected, mob)
    end
    assert.are.equal(1, #drops.nodes)
    local node = tracker:nodeDropTable(CHEST)
    assert.are.equal(node.opened, drops.nodes[1].opened)
    assert.are.equal(node.drops[1].unitsEach, drops.nodes[1].unitsEach)
    assert.are.equal(node.topLink, drops.nodes[1].topLink)
  end)

  it("says how many units nothing it lists gave", function()
    assert.are.same({ units = 5, fishing = 0, pickpocket = 0 }, tracker:itemPage(2589, nil, 10).elsewhere)
    start()
    tracker:lootSources("fishing", { { link = LINEN, quantity = 2 } })
    tracker:chatLine("loot", "You receive loot: " .. LINEN .. "x2")
    assert.are.same({ units = 7, fishing = 2, pickpocket = 0 }, tracker:itemPage(2589, nil, 10).elsewhere)
  end)

  it("lists the sessions that looted it, the current one first, with its values at stop", function()
    start()
    kill(BANDIT, LINEN, 1)
    local sessions = tracker:itemPage(2589, nil, 2).sessions
    assert.are.equal(3, sessions.total)
    assert.are.equal(16, sessions.units)
    assert.are.equal(2, #sessions.rows)
    assert.is_true(sessions.rows[1].current)
    assert.is_nil(sessions.rows[1].key)
    assert.are.equal(12, sessions.rows[2].quantity)
    local values = tracker:priceHistory(2589)
    assert.are.same(values, tracker:itemPage(2589, nil, 2).values)
    assert.are.equal(values[#values].value, sessions.rows[2].unitValue)
    assert.is_table(tracker:sessionDetail(sessions.rows[2].key))
  end)

  it("keeps the values from stop when a session is re-priced", function()
    local key = tracker:latestDetail().key
    local before = tracker:itemPage(2589, nil, 10).sessions.rows[1].unitValue
    prices.set(LINEN, 5000, 0)
    tracker:reprice(key)
    assert.are.equal(before, tracker:itemPage(2589, nil, 10).sessions.rows[1].unitValue)
    savedState.history[2].stopValues = nil
    assert.is_nil(tracker:itemPage(2589, nil, 10).sessions.rows[1].unitValue)
  end)

  it("values each version of the item now, as the tracker does", function()
    local versions = tracker:itemPage(9794, BEAR, 10).versions
    assert.are.equal(2, #versions)
    assert.are.equal("Bandit Cloak of the Bear", versions[1].name)
    assert.are.equal((tracker:itemValue(BEAR)), versions[1].itemValue)
    assert.are.equal((tracker:itemValue(OWL)), versions[2].itemValue)
    assert.are.equal("ah", versions[2].pricing)
    assert.is_true(versions[1].known)
  end)

  it("lists the versions the sales alone know, before their postings are pruned and after", function()
    tracker = support.newTracker({ clock = clock, savedState = {}, priceSource = prices })
    local sales, _, ports = salesSupport.newSales()
    for _, link in ipairs({ OWL, BEAR }) do
      salesSupport.postNow(sales, salesSupport.post(MAIN, 9794, link:match("%[(.-)%]"), 1, 100, { link = link }))
    end
    for _, days in ipairs({ 0, 91 }) do
      ports.clock.set(ports.clock.now() + days * 86400)
      sales:prune()
      tracker:readItems(nil, sales:itemTotalsByID(), function()
        return "Bandit Cloak"
      end)
      local versions = tracker:itemPage(9794, nil, 10).versions
      assert.are.same({ BEAR, OWL }, { versions[1].link, versions[2].link })
      assert.are.equal(OWL, tracker:searchItems("owl").rows[1].link)
      assert.are.equal(1, #tracker:searchItems("cloak").rows)
    end
  end)

  it("has the item's rule and its watch", function()
    local page = tracker:itemPage(2589, nil, 10)
    assert.is_nil(page.rule)
    assert.is_nil(page.watch)
    tracker:setItemRule(2589, { kind = "fixed", copper = 7 })
    tracker:watch(LINEN)
    page = tracker:itemPage(2589, nil, 10)
    assert.are.same(tracker:itemRule(2589), page.rule)
    assert.are.same(tracker:watchStatus(2589), page.watch)
    assert.are.equal(7, page.versions[1].itemValue)
  end)

  it("opens for an item nothing knows", function()
    local page = tracker:itemPage(4242, nil, 10)
    assert.are.same({}, page.versions)
    assert.are.same({ mobs = {}, nodes = {} }, page.drops)
    assert.are.same({ rows = {}, total = 0, units = 0 }, page.sessions)
    assert.are.same({}, page.values)
  end)

  it("reads sessions stored before mobs, nodes and sources were kept", function()
    for _, stored in ipairs(savedState.history) do
      stored.mobs, stored.objects, stored.sources = nil, nil, nil
    end
    local page = tracker:itemPage(2589, nil, 10)
    assert.are.same({ mobs = {}, nodes = {} }, page.drops)
    assert.are.equal(15, page.elsewhere.units)
    assert.are.equal(2, page.sessions.total)
  end)

  it("changes nothing in the saved state", function()
    local history, first = #savedState.history, savedState.history[1]
    local detail = tracker:sessionDetail(tracker:history()[1].key)
    tracker:itemPage(2589, nil, 10)
    tracker:searchItems("linen")
    tracker:zonePage("Westfall")
    tracker:usualHere(detail)
    assert.are.equal(history, #savedState.history)
    assert.are.equal(first, savedState.history[1])
    assert.are.same(detail, tracker:sessionDetail(tracker:history()[1].key))
    assert.is_nil(savedState.index)
  end)
end)

describe("who holds an item", function()
  local ns = support.loadCore()
  local NOW = 1797000000

  local function holding(stacks)
    local built = ns.NetWorth.newHolding()
    for _, stack in ipairs(stacks) do
      ns.NetWorth.addStack(built, stack[1], stack[2], stack[3])
    end
    return built
  end

  local function itemValue(_, _, bound)
    return bound and 10 or 100
  end

  it("has the net worth report's counts and values, by character and place", function()
    local netWorth = ns.NetWorth.new({ savedState = {} })
    netWorth:seen(MAIN, "bags", holding({ { 2589, 4 }, { 2589, 1, true }, { 1, 9 } }), NOW)
    netWorth:seen(MAIN, "bank", holding({ { 2589, 20 } }), NOW - 86400)
    netWorth:seen(ALT, "bags", holding({ { 2589, 40 } }), NOW)
    netWorth:seen("Bank-Realm", "bags", holding({ { 2589, 1000 } }), NOW)
    netWorth:seenAccountBank(holding({ { 2589, 3 } }), NOW)
    local report = netWorth:report({
      known = {
        { character = MAIN, money = 5, class = "MAGE" }, { character = "Bank-Realm", money = 0, leftOut = true },
      },
      itemValue = itemValue,
    })
    local held = ns.ItemPage.held(report, netWorth:inventory().accountBank, 2589, itemValue)
    assert.are.equal(2, #held.rows)
    assert.are.equal(ALT, held.rows[1].character)
    assert.are.same({
      character = MAIN, class = "MAGE", count = 25, value = 2410,
      places = { { group = "bags", count = 5, seenAt = NOW, fromSyndicator = false },
        { group = "bank", count = 20, seenAt = NOW - 86400, fromSyndicator = false } },
    }, held.rows[2])
    assert.are.same({ count = 3, value = 300, seenAt = NOW }, held.accountBank)
    assert.are.equal(68, held.count)
    assert.are.equal(6710, held.value)
  end)

  it("is no one with no report, no snapshot and none held", function()
    assert.are.same({ rows = {}, count = 0, value = 0 }, ns.ItemPage.held(nil, nil, 2589, itemValue))
    assert.are.same({ rows = {}, count = 0, value = 0 }, ns.ItemPage.held({ characters = {} }, {}, 2589, itemValue))
  end)
end)

describe("an item's sales", function()
  it("are the Sales section's rows of that item", function()
    local ns = support.loadCore()
    local sales = salesSupport.newSales()
    salesSupport.postNow(sales, salesSupport.post(MAIN, 2589, "Linen Cloth", 10, 100, { estimate = 90 }))
    salesSupport.postNow(sales, salesSupport.post(MAIN, 2996, "Bolt of Linen Cloth", 1, 100))
    salesSupport.collect(sales, MAIN, salesSupport.saleMail("Linen Cloth", 10, 1000))
    local rows = ns.ItemPage.sold(sales:itemTotals(), 2589)
    assert.are.equal(1, #rows)
    assert.are.equal(10, rows[1].sold)
    assert.are.equal(950, rows[1].received)
    assert.are.same({}, ns.ItemPage.sold(sales:itemTotals(), 1))
  end)
end)
