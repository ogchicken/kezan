local support = require("spec.support.tracker")

local ns = support.loadCore()
local BagPlan = ns.BagPlan

-- Item qualities (Enum.ItemQuality) and classes (Enum.ItemClass).
local GREY, WHITE, GREEN, BLUE = 0, 1, 2, 3
local CONSUMABLE, CONTAINER, WEAPON, ARMOR, REAGENT, PROJECTILE, TRADE_GOODS = 0, 1, 2, 4, 5, 6, 7
local RECIPE, QUIVER, QUEST_ITEM, KEY, MISCELLANEOUS, PROFESSION = 9, 11, 12, 13, 15, 19

-- What uncommon gear of item level 20 disenchants into.
local STRANGE_DUST = "item:10940"
local MATERIALS = { [STRANGE_DUST] = 10940, ["item:10939"] = 10939, ["item:10978"] = 10978 }

local nextID = 70000

-- An item: { link, facts }. facts: the fields to change from a white cloak
-- worth 1g 60s to a merchant.
local function item(facts, itemID)
  nextID = nextID + 1
  local id = itemID or nextID
  local built = {
    itemID = id, quality = WHITE, soulbound = false, vendorValue = 16000, classID = ARMOR, subclassID = 1,
    bindType = 0,
  }
  for field, value in pairs(facts or {}) do
    built[field] = value
  end
  return { link = support.itemLink(id, "Item " .. id), facts = built }
end

-- The world an item is judged in. options: price (AH value of one unit) and
-- age (0 when left out; "unknown"; "never told", from a source that tells no
-- ages; "failed", when one that does couldn't this time), materials (each
-- disenchant material's AH value) and materialsAge, as age, unpriced (a
-- material without one), rate (region sale rate), rule, ahCut (5 when left out), sources
-- (false for no price addon), record (the player's auctions of it), kept,
-- canDisenchant and selfFound (false when left out; "unknown"), and what
-- goes into the context as it is: level, professions and
-- lastDuration. earlier is what the player's sessions had the item at
-- before, as Tracker:earlierValues gives it.
local function known(option)
  if option == "unknown" then
    return nil
  end
  return option or false
end

-- An AH value of this age, as contextFor's options give it.
local function priceOf(price, age)
  age = age or 0
  return {
    copper = price, ageDays = type(age) == "number" and age or nil,
    untold = age == "never told" or age == "failed", failed = age == "failed",
  }
end

-- A price source port of prices made by priceOf; ageless true for one that
-- tells no ages, as TradeSkillMaster's.
local function sourceOf(prices, ageless)
  return { ahValue = function(link)
    local price = prices[link]
    if not price then
      return nil, nil
    elseif ageless then
      return price.copper, nil, true
    end
    return price.copper, price.ageDays, price.untold, price.failed
  end }
end

local function contextFor(entry, options)
  options = options or {}
  local id = entry.facts.itemID
  local facts, prices = { [entry.link] = entry.facts }, {}
  for link, materialID in pairs(MATERIALS) do
    facts[link] = { itemID = materialID, quality = WHITE, soulbound = false, vendorValue = 0, classID = TRADE_GOODS }
    if options.materials and materialID ~= options.unpriced then
      prices[link] = priceOf(options.materials, options.materialsAge)
    end
  end
  if options.price then
    prices[entry.link] = priceOf(options.price, options.age)
  end
  if options.materialsLoading then
    facts[STRANGE_DUST] = nil
  end
  local savedState = { ahCut = options.ahCut }
  if options.rule then
    savedState.itemRules = { [id] = options.rule }
  end
  local ports = {
    itemFacts = support.fakeItemFacts(facts),
    core = ns,
    priceSource = sourceOf(prices),
    saleRates = support.fakeSaleRates({ [entry.link] = options.rate and { saleRate = options.rate } or nil }),
    savedState = savedState,
  }
  if options.sources == false then
    ports.priceSources = {}
  end
  local valuation = support.newTracker(ports):planContext()
  if options.earlier then
    valuation.earlierValues = function()
      return options.earlier
    end
  end
  return {
    valuation = valuation,
    kept = options.kept and { [id] = true } or nil,
    auctions = options.record and { [id] = options.record } or nil,
    canDisenchant = known(options.canDisenchant),
    selfFound = known(options.selfFound),
    level = options.level, professions = options.professions, lastDuration = options.lastDuration,
  }
end

-- What the game says of an ordinary stack: nothing that keeps it. fields:
-- what to change.
local function stack(entry, fields)
  local built = {
    link = entry.link, count = 1, bound = false, inSet = false, questItem = false, startsQuest = false,
    openable = false, conjured = false,
  }
  for field, value in pairs(fields or {}) do
    built[field] = value
  end
  return built
end

-- An item judged: facts as item's, options as contextFor's, fields as
-- stack's.
local function judged(facts, options, fields)
  local entry = item(facts, options and options.itemID)
  return BagPlan.judge(stack(entry, fields), contextFor(entry, options))
end

local function answerOf(...)
  local row = judged(...)
  return { row.answer, row.reason }
end

-- Money as a test reads it: plain copper.
local function copper(amount)
  return amount .. "c"
end

local function near(expected, actual, tolerance)
  assert.is_true(math.abs(expected - actual) <= tolerance, ("expected %s, near %s"):format(actual, expected))
end

-- The arithmetic of posting: P net of a 5% cut, V the vendor value and the
-- best other way, a deposit of 60, 20 or 5% of V for 24, 8 or 2 hours.
describe("the chance an auction needs", function()
  it("is the deposit over what the auction gains plus the deposit", function()
    -- Vendor 1g 60s, auction 2g 90s, which is 2g 75s 50c after the cut.
    near(0.454, BagPlan.chanceNeeded(27550, 16000, 9600), 0.001)
    near(0.217, BagPlan.chanceNeeded(27550, 16000, 3200), 0.001)
    near(0.065, BagPlan.chanceNeeded(27550, 16000, 800), 0.001)
  end)

  it("is none when the auction pays no more than the other way", function()
    assert.is_nil(BagPlan.chanceNeeded(16000, 16000, 9600))
    assert.is_nil(BagPlan.chanceNeeded(15000, 16000, 9600))
  end)

  -- The lowest price worth posting at, as a multiple of vendor value.
  it("agrees with the table of lowest prices worth posting at", function()
    local V = 1000000
    local multiples = {
      [0.12] = { [0.6] = 5.68, [0.2] = 2.60, [0.05] = 1.44 },
      [0.3] = { [0.6] = 2.53, [0.2] = 1.54, [0.05] = 1.18 },
      [0.5] = { [0.6] = 1.68, [0.2] = 1.26, [0.05] = 1.11 },
      [0.7] = { [0.6] = 1.32, [0.2] = 1.14, [0.05] = 1.08 },
    }
    for chance, byDeposit in pairs(multiples) do
      for share, multiple in pairs(byDeposit) do
        local above, below = (multiple + 0.01) * V * 0.95, (multiple - 0.01) * V * 0.95
        assert.is_true(BagPlan.chanceNeeded(above, V, share * V) < chance)
        assert.is_true((BagPlan.chanceNeeded(below, V, share * V) or 1) > chance)
        -- Reposting until it sells gives the same verdict.
        assert.is_true(BagPlan.postingWorth(above, share * V, chance) > V)
        assert.is_true(BagPlan.postingWorth(below, share * V, chance) < V)
      end
    end
  end)
end)

describe("what posting until it sells brings", function()
  it("is the auction's money less the deposits lost on the way", function()
    -- 2g 75s 50c with 96s lost 2.33 times on average: 51s 50c.
    assert.are.equal(5150, BagPlan.postingWorth(27550, 9600, 0.3))
    assert.are.equal(27550, BagPlan.postingWorth(27550, 9600, 1))
  end)

  it("is unknown at a chance of 0", function()
    assert.is_nil(BagPlan.postingWorth(27550, 9600, 0))
  end)
end)

describe("the chance to sell", function()
  it("blends the player's own auctions with the region sale rate", function()
    near(3.4 / 12, BagPlan.chanceToSell({ sold = 3, finished = 10 }, 0.2), 1e-9)
  end)

  it("is the region sale rate with no auctions of the player's own", function()
    near(0.2, BagPlan.chanceToSell(nil, 0.2), 1e-9)
    near(0.2, BagPlan.chanceToSell({ sold = 0, finished = 0 }, 0.2), 1e-9)
  end)

  it("starts from even odds without a region sale rate, from three finished auctions", function()
    near(4 / 12, BagPlan.chanceToSell({ sold = 3, finished = 10 }, nil), 1e-9)
    near(4 / 5, BagPlan.chanceToSell({ sold = 3, finished = 3 }, nil), 1e-9)
  end)

  it("is unknown with too little to tell by", function()
    assert.is_nil(BagPlan.chanceToSell(nil, nil))
    assert.is_nil(BagPlan.chanceToSell({ sold = 2, finished = 2 }, nil))
  end)
end)

describe("the bag plan's answer", function()
  -- Worth far more on the AH than at a merchant, and it always sells: what
  -- the rules above the arithmetic have to outrank.
  local RICH = { price = 1000000, rate = 1 }

  describe("rule 1, not loaded", function()
    it("is Loading while the item's facts are missing", function()
      local entry = item()
      local context = contextFor(entry, RICH)
      context.valuation.itemFacts = support.fakeItemFacts()

      local row = BagPlan.judge(stack(entry), context)

      assert.are.same({ "loading", "loading" }, { row.answer, row.reason })
      assert.is_nil(row.value)
    end)

    it("is Loading when the stack or its quality can't be read", function()
      assert.are.same({ "loading", "loading" }, answerOf(nil, RICH, { loading = true }))
      local entry = item()
      entry.facts.quality = nil
      assert.are.equal("loading", BagPlan.judge(stack(entry), contextFor(entry, RICH)).answer)
      assert.are.equal("loading", BagPlan.judge({ count = 1 }, contextFor(entry, RICH)).answer)
    end)

    it("comes before the keep list", function()
      assert.are.equal("loading", judged(nil, { kept = true }, { loading = true }).answer)
    end)

    it("is Loading while an enchanter's materials are missing", function()
      local gear = { quality = GREEN, itemLevel = 20 }
      assert.are.equal("loading", judged(gear, { canDisenchant = true, materialsLoading = true }).answer)
      assert.are.equal("loading", judged(gear, { canDisenchant = "unknown", materialsLoading = true }).answer)
      assert.are_not.equal("loading", judged(gear, { materialsLoading = true }).answer)
    end)
  end)

  describe("rules 2 to 5, what is kept whatever it is worth", function()
    it("keeps what is on the keep list, before any other reason", function()
      assert.are.same({ "keep", "kept" }, answerOf(nil, { price = 1000000, rate = 1, kept = true }, { inSet = true }))
    end)

    it("keeps an equipment set's items", function()
      assert.are.same({ "keep", "set" }, answerOf(nil, RICH, { inSet = true }))
    end)

    it("keeps quest items and items that start a quest", function()
      assert.are.same({ "keep", "quest" }, answerOf(nil, RICH, { questItem = true }))
      assert.are.same({ "keep", "startsQuest" }, answerOf(nil, RICH, { startsQuest = true }))
      assert.are.same({ "keep", "quest" }, answerOf({ classID = QUEST_ITEM }, RICH))
      assert.are.same({ "keep", "quest" }, answerOf({ bindType = 4 }, RICH))
    end)

    it("keeps conjured items, unopened containers, ammunition, bags, quivers and keys", function()
      assert.are.same({ "keep", "conjured" }, answerOf({ classID = CONSUMABLE }, RICH, { conjured = true }))
      assert.are.same({ "keep", "openable" }, answerOf({ classID = MISCELLANEOUS }, RICH, { openable = true }))
      assert.are.same({ "keep", "ammunition" }, answerOf({ classID = PROJECTILE }, RICH))
      -- Plain throwing knives, but not a rare axe.
      local THROWN = 16
      assert.are.same({ "keep", "ammunition" }, answerOf({ classID = WEAPON, subclassID = THROWN }, RICH))
      assert.are.equal("auction", judged({ classID = WEAPON, subclassID = THROWN, quality = BLUE }, RICH).answer)
      assert.are.same({ "keep", "bag" }, answerOf({ classID = CONTAINER }, RICH))
      assert.are.same({ "keep", "bag" }, answerOf({ classID = QUIVER }, RICH))
      assert.are.same({ "keep", "key" }, answerOf({ classID = KEY }, RICH))
    end)

    it("keeps the hearthstone and tools", function()
      local function withID(itemID, facts)
        local options = { price = 1000000, rate = 1, itemID = itemID }
        return answerOf(facts, options)
      end
      assert.are.same({ "keep", "hearthstone" }, withID(6948, { classID = MISCELLANEOUS }))
      assert.are.same({ "keep", "tool" }, withID(2901, { classID = WEAPON }))
      assert.are.same({ "keep", "tool" }, withID(7005, { classID = WEAPON }))
      assert.are.same({ "keep", "tool" }, answerOf({ classID = WEAPON, subclassID = 20 }, RICH))
      assert.are.same({ "keep", "tool" }, answerOf({ classID = PROFESSION }, RICH))
    end)

    it("comes before an item rule", function()
      assert.are.same({ "keep", "quest" }, answerOf(nil, { rule = { kind = "vendor" } }, { questItem = true }))
    end)
  end)

  describe("rule 6, item rules", function()
    it("keeps an ignored item", function()
      assert.are.same({ "keep", "ignored" }, answerOf(nil, { price = 1000000, rule = { kind = "ignore" } }))
    end)

    it("vendors an item valued at its vendor value, whatever it is", function()
      local options = { price = 1000000, rule = { kind = "vendor" } }
      assert.are.same({ "vendor", "vendorRule" }, answerOf(nil, options))
      assert.are.same({ "vendor", "vendorRule" }, answerOf({ classID = CONSUMABLE }, options))
      assert.are.same({ "vendor", "vendorRule" }, answerOf({ quality = GREEN }, options, { bound = true }))
      assert.are.same({ "noPrice", "noVendor" }, answerOf({ vendorValue = 0 }, options))
    end)

    it("takes a fixed price for the AH value, with no cut", function()
      local row = judged(nil, { price = 1, age = 9, rate = 1, rule = { kind = "fixed", copper = 40000 } })

      assert.are.same({ "auction", "pays" }, { row.answer, row.reason })
      assert.are.equal(40000, row.auction.net)
      assert.is_false(row.auction.stale)
    end)

    it("scales the AH value by a realised rule", function()
      local options = { price = 40000, rate = 1, ahCut = 0 }
      assert.are.equal("auction", judged(nil, options).answer)
      options.rule = { kind = "realised", percent = 49 }

      local row = judged(nil, options)

      assert.are.equal(19600, row.auction.net)
      assert.are.same({ "vendor", "littleMore" }, { row.answer, row.reason })
    end)
  end)

  describe("rule 7, bound items", function()
    it("vendors greys and has the player look at all other gear, trinkets and tabards included", function()
      assert.are.same({ "vendor", "bound" }, answerOf({ quality = GREY }, RICH, { bound = true }))
      assert.are.same({ "look", "bound" }, answerOf({ quality = WHITE }, RICH, { bound = true }))
      assert.are.same({ "look", "bound" }, answerOf({ quality = GREEN }, RICH, { bound = true }))
      assert.are.same({ "look", "bound" }, answerOf({ quality = BLUE, soulbound = true }, RICH))
      local tabard = judged({ soulbound = true, bindType = 1, subclassID = 0 })
      assert.are.same({ "look", "bound", false }, { tabard.answer, tabard.reason, tabard.nameable })
      assert.are.equal("Soulbound: wear it or sell it", BagPlan.reasonText(tabard, copper))
      -- The player's own word stands.
      assert.are.same({ "vendor", "vendorRule" }, answerOf(nil, { rule = { kind = "vendor" } }, { bound = true }))
    end)

    it("never says Disenchant, but what it would pay a character who can", function()
      local function texts(options, vendorValue)
        options.canDisenchant = true
        local gear = { quality = GREEN, itemLevel = 20, vendorValue = vendorValue or 100 }
        local row = judged(gear, options, { bound = true })
        assert.are.same({ "look", "bound", false }, { row.answer, row.reason, row.nameable })
        row.stacks = { row }
        assert.are.same({}, (BagPlan.warnings({ rows = { row } }, 1, 6)))
        return { BagPlan.reasonText(row, copper), BagPlan.tooltipText(row, copper), row.value }
      end
      local worth = judged({ quality = GREEN, itemLevel = 20 }, { materials = 1000 }).disenchant
      assert.are.same({ ("Wear it, disenchant it (%dc) or sell it"):format(worth),
        ("Disenchanting would pay about %dc"):format(worth), worth }, texts({ materials = 1000 }))
      assert.are.equal(("Wear it or disenchant it (%dc)"):format(worth), texts({ materials = 1000 }, 0)[1])
      assert.are.same({ "Soulbound: wear, disenchant or sell it",
        ("Disenchanting would pay about %dc, material prices up to 90 days old"):format(worth), worth },
        texts({ materials = 1000, materialsAge = 90 }))
      assert.are.equal("Soulbound: wear it or disenchant it", texts({ materials = 1000, materialsAge = 90 }, 0)[1])
      -- Worth less than the merchant pays.
      assert.are.same({ "Soulbound: wear it or sell it", nil, 100 }, texts({ materials = 10 }))
    end)

    it("says nothing of disenchanting to a character who can't, as nobody else could", function()
      local gear = { quality = GREEN, itemLevel = 20, vendorValue = 100 }
      for _, can in ipairs({ false, "unknown" }) do
        local row = judged(gear, { materials = 1000, canDisenchant = can }, { bound = true })
        assert.are.same({ "look", "bound", 100 }, { row.answer, row.reason, row.value })
        assert.are.equal("Soulbound: wear it or sell it", BagPlan.reasonText(row, copper))
        assert.is_nil(BagPlan.tooltipText(row, copper))
        assert.are.same({ "A merchant pays 100c" }, BagPlan.detailLines(row, copper))
      end
      -- An unbound one can be given to an enchanter.
      local row = judged(gear, { materials = 1000 })
      assert.are.same({ "A merchant pays 100c",
        ("An enchanter could make materials worth about %dc of it"):format(row.disenchant) },
        BagPlan.detailLines(row, copper))
    end)

    it("says so when no merchant buys it", function()
      local function reason(facts)
        facts.vendorValue = 0
        local row = judged(facts, RICH, { bound = true })
        assert.are.same({ "look", nil }, { row.answer, row.value })
        return BagPlan.reasonText(row, copper)
      end
      assert.are.equal("Soulbound: wear it, no merchant buys it", reason({}))
      assert.are.equal("Soulbound, and no merchant buys it", reason({ quality = GREY }))
      assert.are.equal("Soulbound, and no merchant buys it", reason({ classID = MISCELLANEOUS }))
      -- The bag slot can say so of a stack whose kind a merchant buys.
      local row = judged({ quality = GREY }, nil, { bound = true, noValue = true })
      assert.are.same({ "look", "worthless" }, { row.answer, row.reason })
    end)
  end)

  describe("rule 8, no AH value", function()
    it("vendors a grey a merchant buys and has no price for the rest", function()
      assert.are.same({ "vendor", "grey" }, answerOf({ quality = GREY }))
      assert.are.same({ "noPrice", "noPrice" }, answerOf({ quality = GREY, vendorValue = 0 }))
      assert.are.same({ "noPrice", "noPrice" }, answerOf({ quality = WHITE }))
      assert.are.same({ "noPrice", "noPrice" }, answerOf({ quality = GREEN }))
    end)

    it("says so when there is no price addon", function()
      assert.are.same({ "noPrice", "noSource" }, answerOf({ quality = GREEN }, { sources = false }))
      assert.are.same({ "vendor", "grey" }, answerOf({ quality = GREY }, { sources = false }))
    end)
  end)

  describe("a stack the auction house refuses", function()
    it("is Look, or Vendor for a grey, whatever its price", function()
      local refused = { refused = true }
      assert.are.same({ "look", "refused" }, answerOf(nil, RICH, refused))
      assert.are.same({ "look", "refused" }, answerOf({ quality = GREEN }, nil, refused))
      assert.are.same({ "vendor", "refused" }, answerOf({ quality = GREY }, RICH, refused))
      assert.are.same({ "look", "refused" }, answerOf({ quality = GREY, vendorValue = 0 }, RICH, refused))
      assert.is_nil(judged(nil, RICH, refused).auction)
      assert.are.same({ "keep", "kept" }, answerOf(nil, { kept = true }, refused))
    end)

    it("has a row of its own beside one it takes", function()
      local wand = item({ classID = MISCELLANEOUS })
      local slots = { stack(wand), stack(wand, { refused = true }) }
      local plan = BagPlan.plan(slots, contextFor(wand, RICH))
      assert.are.same({ "auction", "look" }, { plan.rows[1].answer, plan.rows[2].answer })
    end)
  end)

  describe("a doubtful price", function()
    local BEFORE = { highest = 500000, count = 3 }

    it("is one to check, and counts for nothing in what the bags are worth", function()
      local entry = item({ quality = BLUE, bindType = 2 })
      local context = contextFor(entry, { price = 9000000, earlier = BEFORE })
      local plan = BagPlan.plan({ stack(entry) }, context)
      local row = plan.rows[1]

      assert.are.same({ "look", "doubtful", 16000, false }, { row.answer, row.reason, row.value, row.nameable })
      assert.are.equal(16000, plan.worth)
      assert.are.equal("Check the price: 8550000c at auction", BagPlan.reasonText(row, copper))
      assert.are.equal("Check the auction price first: 8550000c looks doubtful", BagPlan.tooltipText(row, copper))
      assert.are.equal("Check that price before you go by it: "
        .. "it is over 10 times what it was worth in your sessions before.",
        BagPlan.detailLines(row, copper)[3])
      local list = BagPlan.warnings(plan, 5000, 6)
      assert.are.same({ "doubtful" }, { list[1].kind, list[1].gain })
      assert.are.same({ "Auction: 8550000c, vendor: 16000c. The first looks doubtful: check it.",
        "Binds when equipped: buying it back makes it soulbound." }, BagPlan.warningLines(list[1], copper))
    end)

    it("is none with nothing that speaks against it, nor below the bound, nor the player's own fixed price", function()
      assert.are.equal("auction", judged(nil, { price = 9000000 }).answer)
      assert.are.equal("auction", judged(nil, { price = 5000000, earlier = BEFORE }).answer)
      local fixed = { kind = "fixed", copper = 9000000 }
      assert.are.equal("auction", judged(nil, { rule = fixed, earlier = BEFORE }).answer)
    end)

    it("leaves a grey to the merchant, whose price counts for nothing anyway", function()
      assert.are.same({ "vendor", "unproven" }, answerOf({ quality = GREY }, { price = 9000000, earlier = BEFORE }))
    end)
  end)

  describe("a grey with an AH value", function()
    local function grey(options)
      return judged({ quality = GREY, vendorValue = 2500 }, options)
    end

    it("goes to a merchant while nothing shows that it sells", function()
      for _, options in ipairs({ { price = 500000 }, { price = 500000, rate = 0.01 },
        { price = 500000, record = { sold = 0, finished = 3, deposits = {} } } }) do
        local row = grey(options)
        assert.are.same({ "vendor", "unproven", 2500, false }, { row.answer, row.reason, row.value, row.nameable })
        assert.are.equal("Best: vendor", BagPlan.tooltipText(row, copper))
        assert.are.equal("Nothing shows that it sells: a grey's price can be one listing nobody buys.",
          BagPlan.detailLines(row, copper)[3])
      end
      assert.are.equal("less", grey({ price = 2500 }).reason)
      local row = judged({ quality = GREY, vendorValue = 0 }, { price = 500000 })
      assert.are.same({ "look", "unproven" }, { row.answer, row.reason })
      assert.is_nil(row.value)
    end)

    it("may be auctioned when one sold, by its sale rate, or by the player's own rule", function()
      assert.are.equal("auction", grey({ price = 500000, rate = 0.05 }).answer)
      assert.are.equal("auction", grey({ price = 500000, record = { sold = 1, finished = 1, deposits = {} } }).answer)
      assert.are.equal("auction", grey({ rule = { kind = "fixed", copper = 500000 } }).answer)
    end)
  end)

  describe("rules 9 and 10, post or vendor", function()
    it("wants more for the posting the higher the character's level", function()
      local margins = {}
      for _, level in ipairs({ 1, 14, 34, 40, 50, 60 }) do
        table.insert(margins, BagPlan.leastMargin(level))
      end
      assert.are.same({ 100, 100, 100, 133, 208, 300 }, margins)
      assert.are.equal(100, BagPlan.leastMargin(nil))
      -- Five light leather: 3s 30c for what a merchant buys at 75c.
      local function leather(level)
        return answerOf({ classID = TRADE_GOODS, vendorValue = 15 }, { price = 70, rate = 1, level = level },
          { count = 5 })
      end
      assert.are.same({ "auction", "pays" }, leather(14))
      assert.are.same({ "look", "useful" }, leather(60))
    end)

    it("judges the duration the player last posted anything for when they never posted the item", function()
      local function hours(options)
        options.price = 29000
        local row = judged(nil, options)
        return row.auction.hours, row.auction.deposit, BagPlan.reasonText(row, copper)
      end
      assert.are.same({ 24, 9600, "Auction at 24 hours, if over 1 in 2 sells" }, { hours({}) })
      assert.are.same({ 2, 800, "At 2 hours, if over 1 in 15 sells" }, { hours({ lastDuration = 1 }) })
      assert.are.same({ 8, 3200, "At 8 hours, if over 1 in 4 sells" }, { hours({ lastDuration = 2 }) })
      -- The item's own comes first, and one Kezan doesn't know is none.
      local record = { sold = 0, finished = 0, duration = 3, deposits = {} }
      assert.are.equal(24, (hours({ lastDuration = 1, record = record })))
      assert.are.equal(24, (hours({ lastDuration = 9 })))
    end)

    it("follows the worked example: 2g 90s against 1g 60s doesn't pay at a 30% chance over 24 hours", function()
      local row = judged(nil, { price = 29000, rate = 0.3 })

      assert.are.equal(27550, row.auction.net)
      assert.are.equal(9600, row.auction.deposit)
      assert.is_true(row.auction.depositAbout)
      assert.are.equal(24, row.auction.hours)
      near(0.454, row.auction.needed, 0.001)
      assert.are.same({ "vendor", "rarely" }, { row.answer, row.reason })
      assert.are.equal(16000, row.value)
    end)

    it("judges the duration the player last posted the item for", function()
      local record = { sold = 0, finished = 0, duration = 2, deposits = {} }

      local row = judged(nil, { price = 29000, rate = 0.5, record = record })

      assert.are.same({ 8, 3200 }, { row.auction.hours, row.auction.deposit })
      assert.are.equal("auction", row.answer)
      record.duration = 9
      assert.are.equal(24, judged(nil, { price = 29000, rate = 0.5, record = record }).auction.hours)
    end)

    it("takes the player's own deposit at that duration, by units", function()
      local record = { sold = 0, finished = 0, duration = 2, deposits = { [2] = { copper = 300, quantity = 20 } } }

      local row = judged(nil, { price = 29000, rate = 0.5, record = record }, { count = 5 })

      assert.are.equal(75, row.auction.deposit)
      assert.is_false(row.auction.depositAbout)
    end)

    it("never takes a deposit under 1 copper", function()
      assert.are.equal(1, judged({ vendorValue = 0 }, { price = 100 }).auction.deposit)
      assert.are.equal(1, judged({ vendorValue = 1 }, { price = 100 }).auction.deposit)
    end)

    it("counts the whole stack", function()
      -- One pays 60 copper more than the vendor, less than the least margin
      -- of 1 silver; twenty pay 12 silver more.
      local facts, options = { vendorValue = 100, classID = TRADE_GOODS }, { price = 160, rate = 1, ahCut = 0 }
      assert.are.equal("look", judged(facts, options).answer)
      local row = judged(facts, options, { count = 20 })
      assert.are.equal("auction", row.answer)
      assert.are.same({ 3200, 2000 }, { row.auction.net, row.vendor })
    end)

    it("wants a quarter of the vendor value more", function()
      local function at(price)
        return judged(nil, { price = price, rate = 1, ahCut = 0 }).answer
      end
      assert.are.equal("vendor", at(19999))
      assert.are.equal("auction", at(20000))
    end)

    it("takes the player's own cut when there is one, else 5%", function()
      assert.are.equal(95000, judged(nil, { price = 100000 }).auction.net)
      assert.are.equal(85000, judged(nil, { price = 100000, ahCut = 15 }).auction.net)
      assert.are.equal(100000, judged(nil, { price = 100000, ahCut = 0 }).auction.net)
    end)

    it("measures the auction against disenchanting when the character can", function()
      local gear = { quality = GREEN, itemLevel = 20, vendorValue = 100 }
      local options = { price = 1500, rate = 1, materials = 1000 }
      assert.are.equal("auction", judged(gear, options).answer)
      options.canDisenchant = true
      assert.are.equal("disenchant", judged(gear, options).answer)
    end)

    it("with no chance known advises posting only when it needs little", function()
      local sure = judged(nil, { price = 1000000 })
      assert.are.same({ "auction", "pays" }, { sure.answer, sure.reason })
      assert.is_nil(sure.auction.chance)
      assert.are.equal(sure.auction.net, sure.value)
      assert.are.same({ "look", "chance" }, answerOf(nil, { price = 29000 }))
    end)

    it("never makes up a chance from one or two auctions", function()
      local record = { sold = 2, finished = 2, deposits = {} }
      assert.are.same({ "look", "chance" }, answerOf(nil, { price = 29000, record = record }))
      record = { sold = 9, finished = 9, deposits = {} }
      assert.are.same({ "auction", "pays" }, answerOf(nil, { price = 29000, record = record }))
      record = { sold = 0, finished = 9, deposits = {} }
      assert.are.same({ "vendor", "rarely" }, answerOf(nil, { price = 29000, record = record }))
    end)

    it("has the player look when the auction pays little and no merchant buys it", function()
      assert.are.same({ "look", "littleAuction" }, answerOf({ vendorValue = 0 }, { price = 50, rate = 1 }))
    end)
  end)

  describe("rule 11, stale prices", function()
    it("lets an Auction answer stand, marked with its age", function()
      local row = judged({ quality = GREEN }, { price = 1000000, age = 5, rate = 1 })
      assert.are.equal("auction", row.answer)
      assert.is_true(row.auction.stale)
      assert.truthy(BagPlan.reasonText(row, copper):find("price 5 days old", 1, true))
      for _, age in ipairs({ "unknown", "never told", "failed" }) do
        row = judged({ quality = GREEN }, { price = 1000000, age = age, rate = 1 })
        assert.are.equal("auction", row.answer)
        assert.truthy(BagPlan.reasonText(row, copper):find("price age unknown", 1, true))
        assert.are.equal("Best: auction (TSM: 100% sell), price age unknown", BagPlan.tooltipText(row, copper))
      end
    end)

    it("counts a price from a source that tells no ages as of unknown age", function()
      -- 1,000c at a merchant against a quote of 950c nobody dates.
      local cheap = { quality = GREEN, vendorValue = 1000 }
      for _, age in ipairs({ "never told", "failed" }) do
        assert.are.same({ "look", "less" }, answerOf(cheap, { price = 950, age = age, rate = 1 }))
        -- A session goes on taking it as fresh, here for an item a merchant
        -- pays less for.
        local entry = item({ quality = GREEN, vendorValue = 900 })
        local context = contextFor(entry, { price = 950, age = age })
        assert.are.equal("ah", select(2, ns.Valuation.itemValue(entry.link, context.valuation)))
      end
    end)

    it("turns Vendor into Look for uncommon and better items", function()
      assert.are.same({ "look", "less" }, answerOf({ quality = GREEN }, { price = 100, age = 5, rate = 1 }))
      assert.are.same({ "look", "less" }, answerOf({ quality = GREEN }, { price = 100, age = "unknown" }))
      assert.are.same({ "vendor", "less" }, answerOf({ quality = WHITE }, { price = 100, age = 5, rate = 1 }))
      assert.are.same({ "vendor", "less" }, answerOf({ quality = GREEN }, { price = 100, age = 3, rate = 1 }))
    end)

    it("gives the true reason, and the price's age", function()
      local function reason(options)
        return BagPlan.reasonText(judged({ quality = GREEN }, options), copper)
      end
      assert.are.equal("Auction pays no more, price 9 days old", reason({ price = 100, age = 9, rate = 1 }))
      assert.are.equal("Auction pays little more, price 9 days old", reason({ price = 18000, age = 9, rate = 1 }))
      assert.are.equal("Sells too rarely at auction, price age unknown",
        reason({ price = 100000, age = "never told", rate = 0.03 }))
      assert.are.equal("Sells too rarely at auction (TSM: 3% sell)", reason({ price = 100000, rate = 0.03 }))
    end)

    it("doesn't depend on the player's choice for stale prices", function()
      local entry = item({ quality = GREEN })
      local context = contextFor(entry, { price = 1000000, age = 5, rate = 1 })
      context.valuation.stalePrices = "vendor"
      assert.are.equal("auction", BagPlan.judge(stack(entry), context).answer)
    end)
  end)

  describe("rule 11, the prices of an enchanter's materials", function()
    -- Two at a merchant for 100c; green armor of its level is worth 2.225
    -- materials on average.
    local GEAR = { quality = GREEN, itemLevel = 20, vendorValue = 100 }

    local function enchanted(options, fields)
      options.canDisenchant, options.rate = true, 1
      return judged(GEAR, options, fields)
    end

    -- What the row, its two tooltips and the panel at a merchant say.
    local function textsOf(row)
      local details = BagPlan.detailLines(row, copper)
      row.stacks = { row }
      local warning = BagPlan.warnings({ rows = { row } }, 1, 6)[1]
      return {
        BagPlan.reasonText(row, copper), BagPlan.tooltipText(row, copper), details[#details],
        table.concat(BagPlan.warningLines(warning, copper), " / "),
      }
    end

    it("mark a Disenchant answer wherever its worth is named", function()
      local fresh = enchanted({ price = 1000, materials = 1000 })
      assert.are.same({ "disenchant", true }, { fresh.answer, fresh.nameable })
      assert.are.equal("Vendor pays 100c", BagPlan.reasonText(fresh, copper))
      -- From a source that tells no ages, as the auction's.
      local row = enchanted({ price = 1000, age = "never told", materials = 1000, materialsAge = "never told" })
      local worth = fresh.disenchant
      assert.are.same({ "disenchant", worth, true }, { row.answer, row.value, row.nameable })
      assert.are.same({
        "Vendor pays 100c, price age unknown",
        ("Best: disenchant, about %dc, material price age unknown"):format(worth),
        ("Disenchanting gives materials worth about %dc, material price age unknown"):format(worth),
        ("Disenchanting: about %dc, vendor: 100c, material price age unknown"):format(worth),
      }, textsOf(row))
    end)

    it("are as old as the oldest of them", function()
      local entry = item(GEAR)
      local context = contextFor(entry, { materials = 1000 })
      local ages = { [STRANGE_DUST] = 2, ["item:10939"] = 40, ["item:10978"] = 12 }
      context.valuation.priceSource = { ahValue = function(link)
        return ages[link] and 1000, ages[link]
      end }
      assert.are.equal(40, BagPlan.judge(stack(entry), context).materials.ageDays)
      ages["item:10978"] = nil
      assert.is_true(BagPlan.judge(stack(entry), context).materials.unpriced)
    end)

    it("make Disenchant a Look when they are known less well than the auction it beats, or either is old", function()
      local function answer(age, materialsAge)
        return enchanted({ price = 1000, age = age, materials = 1000, materialsAge = materialsAge }).answer
      end
      assert.are.equal("disenchant", answer(0, 0))
      assert.are.equal("disenchant", answer("never told", "never told"))
      for _, ages in ipairs({ { 0, 9 }, { 0, "unknown" }, { 0, "failed" }, { 0, "never told" }, { 9, 0 }, { 9, 9 },
        { "never told", 0 }, { "never told", 9 } }) do
        assert.are.equal("look", answer(ages[1], ages[2]))
      end
    end)

    it("say why it is a Look, and lead with the auction at a merchant", function()
      local row = enchanted({ price = 1000, materials = 1000, materialsAge = 90 })
      assert.are.same({
        "Disenchanting pays more, prices 90 days old",
        ("Disenchanting would pay about %dc, material prices up to 90 days old"):format(row.disenchant),
        ("Disenchanting gives materials worth about %dc, material prices up to 90 days old"):format(row.disenchant),
        ("Auction: about 950c, vendor: 100c / Disenchanting: about %dc, material prices up to 90 days old"):format(
          row.disenchant),
      }, textsOf(row))
      -- Known as well as the auction's, there is nothing to weigh.
      row = enchanted({ price = 1000, materials = 1000 })
      assert.are.equal(("Disenchanting: about %dc, vendor: 100c"):format(row.disenchant), textsOf(row)[4])
      row = enchanted({ price = 1000, age = 9, materials = 1000 })
      assert.are.equal("Disenchanting pays more, auction price 9 days old", BagPlan.reasonText(row, copper))
    end)

    it("make Vendor a Look when they are old, of unknown age or missing", function()
      local function reasonAt(options)
        options.price, options.materials = 50, options.materials or 1
        local row = enchanted(options)
        return row.answer, BagPlan.reasonText(row, copper)
      end
      assert.are.same({ "vendor", "Auction pays no more" }, { reasonAt({}) })
      assert.are.same({ "look", "Disenchanting pays no more, prices 9 days old" }, { reasonAt({ materialsAge = 9 }) })
      assert.are.same({ "look", "Disenchanting pays no more, price age unknown" },
        { reasonAt({ materialsAge = "never told" }) })
      assert.are.same({ "look", "Some of its materials have no price" }, { reasonAt({ unpriced = 10978 }) })
      -- The classic table has no epics.
      local epic = judged({ quality = 4, itemLevel = 60 }, { price = 50, rate = 1, canDisenchant = true })
      assert.are.same({ "look", "Can't tell what it disenchants into" },
        { epic.answer, BagPlan.reasonText(epic, copper) })
    end)

    it("don't matter to who can't disenchant, nor to the player's own fixed prices", function()
      local options = { price = 50, rate = 1, materials = 1000, materialsAge = 9 }
      assert.are.equal("vendor", judged(GEAR, options).answer)
      local entry = item(GEAR)
      local context = contextFor(entry, { price = 50, rate = 1, canDisenchant = true })
      context.valuation.rules = {}
      for _, materialID in pairs(MATERIALS) do
        context.valuation.rules[materialID] = { kind = "fixed", copper = 1000 }
      end
      local row = BagPlan.judge(stack(entry), context)
      assert.are.same({ "disenchant", false }, { row.answer, row.materials.stale })
    end)
  end)

  describe("rule 12, Self-Found characters", function()
    it("never says Auction, nor that a price is missing", function()
      local options = { price = 1000000, rate = 1, selfFound = true }
      assert.are.same({ "vendor", "selfFound" }, answerOf({ quality = WHITE }, options))
      assert.are.same({ "vendor", "selfFound" }, answerOf({ quality = GREY }, { selfFound = true }))
      assert.is_nil(judged(nil, options).auction)
    end)

    it("has the player look at uncommon or better gear, bound or not, as it may be worn", function()
      for _, quality in ipairs({ GREEN, BLUE, 4 }) do
        local row = judged({ quality = quality, classID = WEAPON }, { price = 100, rate = 1, selfFound = true })
        assert.are.same({ "look", "selfFound" }, { row.answer, row.reason })
        assert.are.equal("Self-Found: wear it or sell it", BagPlan.reasonText(row, copper))
        assert.are.equal("look", judged({ quality = quality }, { selfFound = true }, { bound = true }).answer)
      end
    end)

    it("counts nothing for what disenchanting gives, but says it can be done", function()
      -- Whatever the materials cost at the auction house, and loaded or not.
      for _, options in ipairs({ { materials = 1 }, { materials = 1000000 }, { materials = 1000000, materialsAge = 9 },
        { materialsLoading = true } }) do
        for _, bound in ipairs({ false, true }) do
          options.canDisenchant, options.selfFound = true, true
          local row = judged({ quality = GREEN, itemLevel = 20, vendorValue = 100 }, options, { bound = bound })
          assert.are.same({ "look", "selfFound", 100 }, { row.answer, row.reason, row.value })
          assert.are.equal("Self-Found: wear, disenchant or sell it", BagPlan.reasonText(row, copper))
          assert.are.same({ "A merchant pays 100c", "Disenchanting gives materials for your own use." },
            BagPlan.detailLines(row, copper))
          assert.is_nil(BagPlan.tooltipText(row, copper))
          assert.is_false(row.nameable)
          row.stacks = { row }
          assert.are.same({}, (BagPlan.warnings({ rows = { row } }, 1, 6)))
        end
      end
      -- No price of the materials for who can't disenchant, either.
      local row = judged({ quality = GREEN, itemLevel = 20 }, { materials = 1000000, selfFound = true })
      assert.are.same({ "A merchant pays 16000c" }, BagPlan.detailLines(row, copper))
    end)

    it("names only what can be done with gear", function()
      local function reason(facts, canDisenchant)
        facts.quality = facts.quality or GREEN
        return BagPlan.reasonText(judged(facts, { canDisenchant = canDisenchant, selfFound = true }), copper)
      end
      assert.are.equal("Self-Found: wear it or disenchant it", reason({ itemLevel = 20, vendorValue = 0 }, true))
      assert.are.equal("Self-Found: you may want to wear it", reason({ itemLevel = 20, vendorValue = 0 }, false))
      assert.are.equal("Self-Found: wear it or sell it", reason({ quality = 4, itemLevel = 60 }, true))
    end)

    it("still follows the player's own word", function()
      local options = { selfFound = true, canDisenchant = true, materials = 1000 }
      options.rule = { kind = "vendor" }
      assert.are.same({ "vendor", "vendorRule" }, answerOf({ quality = GREEN, itemLevel = 20 }, options))
      options.kept = true
      assert.are.same({ "keep", "kept" }, answerOf({ quality = GREEN, itemLevel = 20 }, options))
    end)

    it("still looks before a merchant takes a useful item", function()
      assert.are.same({ "look", "useful" }, answerOf({ classID = TRADE_GOODS }, { selfFound = true }))
      assert.are.same({ "look", "useful" }, answerOf({ subclassID = 0 }, { selfFound = true }))
      assert.are.same({ "look", "worthless" }, answerOf({ vendorValue = 0 }, { selfFound = true }))
    end)
  end)

  describe("rule 13, useful items", function()
    it("turns Vendor into Look for white and better items that aren't gear", function()
      for _, classID in ipairs({ CONSUMABLE, REAGENT, TRADE_GOODS, RECIPE, MISCELLANEOUS }) do
        assert.are.same({ "look", "useful" }, answerOf({ classID = classID }, { price = 100, rate = 1 }))
        assert.are.same({ "look", "useful" }, answerOf({ classID = classID }, nil, { bound = true }))
        assert.are.same({ "look", "useful" }, answerOf({ classID = classID, quality = GREEN }, nil, { bound = true }))
        local grey = { classID = classID, quality = GREY }
        assert.are.same({ "vendor", "less" }, answerOf(grey, { price = 100, rate = 1 }))
      end
    end)

    it("turns it into Look for white trinkets, tabards and shirts, and not for other white gear", function()
      assert.are.same({ "look", "useful" }, answerOf({ subclassID = 0 }, { price = 100, rate = 1 }))
      assert.are.same({ "vendor", "less" }, answerOf({ subclassID = 1 }, { price = 100, rate = 1 }))
      assert.are.same({ "vendor", "less" }, answerOf({ subclassID = 0, quality = GREEN }, { price = 100, rate = 1 }))
      assert.are.same({ "vendor", "less" }, answerOf({ classID = WEAPON, subclassID = 0 }, { price = 100, rate = 1 }))
    end)

    it("leaves Auction alone", function()
      assert.are.equal("auction", judged({ classID = TRADE_GOODS }, RICH).answer)
    end)
  end)

  describe("what the game didn't say", function()
    local FIELDS = { "bound", "inSet", "questItem", "startsQuest", "openable", "conjured" }

    -- The answer of a stack with one field unknown.
    local function without(field, facts, options)
      local entry = item(facts)
      local unknown = stack(entry)
      unknown[field] = nil
      local row = BagPlan.judge(unknown, contextFor(entry, options))
      return { row.answer, row.reason }
    end

    it("is Look, before any price and any item rule", function()
      for _, field in ipairs(FIELDS) do
        for _, facts in ipairs({ {}, { quality = GREY }, { quality = BLUE }, { classID = TRADE_GOODS } }) do
          assert.are.same({ "look", "unchecked" }, without(field, facts, RICH))
          assert.are.same({ "look", "unchecked" }, without(field, facts, { price = 100, rate = 1 }))
          assert.are.same({ "look", "unchecked" }, without(field, facts, { rule = { kind = "vendor" } }))
          assert.are.same({ "look", "unchecked" }, without(field, facts, { rule = { kind = "ignore" } }))
        end
      end
    end)

    it("doesn't matter for what is kept anyway", function()
      for _, field in ipairs(FIELDS) do
        assert.are.same({ "keep", "kept" }, without(field, nil, { kept = true }))
        assert.are.same({ "keep", "bag" }, without(field, { classID = CONTAINER }, RICH))
      end
    end)

    it("doesn't matter for the binding of an item that is soulbound by itself", function()
      assert.are.same({ "vendor", "bound" }, without("bound", { soulbound = true, quality = GREY }))
      assert.are.same({ "look", "bound" }, without("bound", { soulbound = true }))
    end)

    it("is Look without the item's class or how it binds", function()
      for _, field in ipairs({ "classID", "bindType" }) do
        local entry = item()
        entry.facts[field] = nil
        assert.are.equal("unchecked", BagPlan.judge(stack(entry), contextFor(entry, RICH)).reason)
      end
    end)

    it("counts no auction for a stack that may be bound", function()
      local entry = item({ quality = BLUE, bindType = 2 })
      local unknown = stack(entry)
      unknown.bound = nil
      local row = BagPlan.judge(unknown, contextFor(entry, RICH))
      assert.are.same({ 16000 }, { row.value, row.auction })
      assert.is_false(row.bindOnEquip)
    end)

    it("is Look instead of Auction when the character may be Self-Found", function()
      local options = { price = 1000000, rate = 1, selfFound = "unknown" }
      assert.are.same({ "look", "unchecked" }, answerOf(nil, options))
      assert.are.same({ "look", "unchecked" }, answerOf(nil, { price = 29000, selfFound = "unknown" }))
      assert.are.same({ "vendor", "less" }, answerOf(nil, { price = 100, rate = 1, selfFound = "unknown" }))
      -- One it might wear, or whose materials it couldn't sell.
      assert.are.same({ "look", "unchecked" }, answerOf({ quality = GREEN, itemLevel = 20 },
        { price = 100, rate = 1, materials = 1000000, canDisenchant = true, selfFound = "unknown" }))
      assert.are.same({ "look", "unchecked" },
        answerOf({ quality = GREEN }, { price = 100, rate = 1, selfFound = "unknown" }))
    end)

    it("is Look when disenchanting would pay more and the character may be able to", function()
      local gear = { quality = GREEN, itemLevel = 20, vendorValue = 100 }
      local options = { price = 100, rate = 1, materials = 1000, canDisenchant = "unknown" }
      assert.are.same({ "look", "unchecked" }, answerOf(gear, options))
      options.materials = 1
      assert.are.same({ "vendor", "less" }, answerOf(gear, options))
      options.materialsAge = 9
      assert.are.same({ "look", "unchecked" }, answerOf(gear, options))
    end)
  end)
end)

-- Every answer over a grid of items: no Vendor answer for what a player
-- could regret.
describe("a Vendor answer", function()
  it("is never given for a green or better item with a price that beats it, or none", function()
    for _, quality in ipairs({ GREY, WHITE, GREEN, BLUE }) do
      for _, price in ipairs({ 0, 100, 15000, 25000, 60000, 1000000 }) do
        for _, age in ipairs({ 0, 9, "unknown", "never told", "failed" }) do
          for _, rate in ipairs({ -1, 0, 0.05, 0.3, 1 }) do
            local options = { price = price > 0 and price or nil, age = age, rate = rate >= 0 and rate or nil }
            local row = judged({ quality = quality }, options)
            if row.answer == "vendor" then
              assert.is_true(quality <= WHITE or (row.auction ~= nil and row.auction.ageDays == 0))
              assert.is_true(quality == GREY or row.auction == nil or row.auction.chance ~= nil
                or row.auction.net - row.vendor < 4000)
            elseif row.answer == "auction" then
              assert.is_true(row.auction.worth - row.vendor >= 4000)
            end
            assert.is_string(BagPlan.reasonText(row, copper))
            assert.is_true(#BagPlan.reasonText(row, copper) > 0)
            assert.is_true(#BagPlan.detailLines(row, copper) > 0)
          end
        end
      end
    end
  end)
end)

-- Gear in every state its prices and the character can be in: whatever
-- can't be undone rests on what is known.
describe("an answer that can't be undone", function()
  local AGES = { false, 0, 9, "unknown", "failed", "never told" }

  -- How well a price of this age is known: 0 well, 1 as well as its source
  -- tells, 2 not; nil for no price.
  local function doubt(age)
    return ({ [0] = 0, [9] = 2, unknown = 2, failed = 2, ["never told"] = 1 })[age]
  end

  it("rests on no old, missing or worse known price, and on no guess of the character", function()
    for _, quality in ipairs({ WHITE, GREEN }) do
      for _, bound in ipairs({ false, true }) do
        for _, age in ipairs(AGES) do
          for _, materialsAge in ipairs(AGES) do
            for _, price in ipairs({ 50, 1000, 90000 }) do
              for _, materials in ipairs({ 1, 1000 }) do
                for _, can in ipairs({ true, false, "unknown" }) do
                  for _, selfFound in ipairs({ true, false, "unknown" }) do
                    local row = judged({ quality = quality, itemLevel = 20, vendorValue = 100 }, {
                      price = age and price, age = age or nil, rate = 1, canDisenchant = can, selfFound = selfFound,
                      materials = materialsAge and materials, materialsAge = materialsAge or nil,
                    }, { bound = bound })
                    local auction, dust = doubt(age), doubt(materialsAge)
                    if row.answer == "auction" then
                      assert.is_true(selfFound == false and not bound)
                    elseif bound then
                      assert.are.same({ "look", false }, { row.answer, row.nameable })
                    elseif row.answer == "vendor" and quality == GREEN then
                      assert.is_true(selfFound == false and auction == 0
                        and (can == false or dust == 0))
                    elseif row.answer == "disenchant" then
                      assert.is_true(can == true and selfFound == false
                        and auction == dust and auction < 2)
                    end
                    if selfFound == true and quality == GREEN then
                      assert.are.same({ "look", false }, { row.answer, row.nameable })
                      assert.is_nil(row.disenchant)
                    end
                    if row.nameable and quality == GREEN then
                      assert.is_true((row.answer ~= "auction" or auction < 2)
                        and (can == false or (dust or 2) < 2))
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end)
end)

-- Stacks in one world: parts is a list of { entry, options, fields }, the
-- options only price, age and rate. Returns the slots, in bag 0 in that
-- order, and the context, with the fields of `shared` added; its `ageless`
-- is true for a price source that tells no ages.
local function bagsOf(parts, shared)
  local facts, prices, sales, slots = {}, {}, {}, {}
  for index, part in ipairs(parts) do
    local entry, options, fields = part[1], part[2] or {}, part[3]
    facts[entry.link] = entry.facts
    if options.price then
      prices[entry.link] = priceOf(options.price, options.age)
    end
    if options.rate then
      sales[entry.link] = { saleRate = options.rate }
    end
    local slot = stack(entry, fields)
    slot.bag, slot.slot = 0, index
    slot.ordinary = slot.ordinary == nil or slot.ordinary
    slots[index] = slot
  end
  shared = shared or {}
  local context = {
    valuation = support.newTracker({
      itemFacts = support.fakeItemFacts(facts),
      core = ns,
      priceSource = sourceOf(prices, shared.ageless),
      saleRates = support.fakeSaleRates(sales),
    }):planContext(),
    canDisenchant = false, selfFound = false,
  }
  for field, value in pairs(shared) do
    context[field] = known(value)
  end
  return slots, context
end

local function planOf(parts, shared)
  return BagPlan.plan(bagsOf(parts, shared))
end

-- A plan's groups: { answer, value, item IDs } each.
local function groupsOf(plan)
  local groups = {}
  for index, group in ipairs(plan.groups) do
    local ids = {}
    for place, row in ipairs(group.rows) do
      ids[place] = row.itemID
    end
    groups[index] = { group.answer, group.value, ids }
  end
  return groups
end

describe("the bag plan", function()
  it("is empty for empty bags", function()
    assert.are.same({ groups = {}, rows = {}, loading = 0, waitsForInfo = false, worth = 0, noPriceSource = false },
      planOf({}))
  end)

  it("waits for item info while a stack loads, or while a material behind a figure it shows does", function()
    local gown = item({ quality = GREEN, itemLevel = 20 })
    assert.is_true(planOf({ { gown, nil, { loading = true } } }).waitsForInfo)
    -- An enchanter's figure is shown to a character that isn't one.
    local slots = { stack(gown) }
    local plan = BagPlan.plan(slots, contextFor(gown, { materials = 100, materialsLoading = true }))
    assert.are.equal(0, plan.loading)
    assert.is_true(plan.waitsForInfo)
    assert.is_false(BagPlan.plan(slots, contextFor(gown, { materials = 100 })).waitsForInfo)
  end)

  it("groups the bags by answer, the most valuable first, with each group's total", function()
    local cloth = item({ classID = TRADE_GOODS, vendorValue = 100 })
    local ore = item({ classID = TRADE_GOODS, vendorValue = 100 })
    local tusk, tail = item({ quality = GREY, vendorValue = 30 }), item({ quality = GREY, vendorValue = 50 })
    local gown = item({ quality = GREEN })

    local plan = planOf({
      { tusk }, { cloth, { price = 2000, rate = 1 }, { count = 10 } }, { gown, nil, { inSet = true } },
      { tail, nil, { count = 2 } }, { ore, { price = 4000, rate = 1 }, { count = 10 } },
      { gown, nil, { loading = true } },
    })

    assert.are.same({
      { "auction", 57000, { ore.facts.itemID, cloth.facts.itemID } },
      { "vendor", 130, { tail.facts.itemID, tusk.facts.itemID } },
      { "keep", 16000, { gown.facts.itemID } },
      { "loading", 0, { gown.facts.itemID } },
    }, groupsOf(plan))
    -- What is kept is not for sale, so it is no part of the bags' worth.
    assert.are.equal(57130, plan.worth)
    assert.are.equal(1, plan.loading)
  end)

  it("puts the stacks of an item with one answer in one row, its amounts their sums", function()
    local cloth = item({ classID = TRADE_GOODS, vendorValue = 100 })
    local priced = { price = 160, rate = 1 }

    local plan = planOf({ { cloth, priced, { count = 20 } }, { cloth, priced, { count = 10 } } })

    local row = plan.rows[1]
    assert.are.equal(1, #plan.rows)
    assert.are.same({ 30, 20, 2, 2 }, { row.count, row.largest, #row.slots, #row.stacks })
    assert.are.same({ "auction", 4560, 3000, 1800 }, { row.answer, row.auction.net, row.vendor, row.auction.deposit })
    assert.are.same({ 3040, 1520 }, { row.stacks[1].auction.net, row.stacks[2].auction.net })
    assert.are.equal(row.value, plan.worth)
  end)

  it("judges each stack by itself, whatever else of the item there is", function()
    -- One pays less than the least margin of 1 silver more; twenty clear it.
    local ore = item({ classID = TRADE_GOODS, vendorValue = 10 })
    local priced = { price = 84, rate = 1 }

    local plan = planOf({ { ore, priced }, { ore, priced, { count = 20 } } })

    assert.are.same({ { "auction", 1580, { ore.facts.itemID } }, { "look", 79, { ore.facts.itemID } } },
      groupsOf(plan))
    assert.are.equal(2, BagPlan.leastValuable(plan).slot.slot)
  end)

  it("keeps bound and unbound stacks of an item apart", function()
    local sword = item({ classID = WEAPON, quality = GREEN })

    local priced = { price = 1000000, rate = 1 }
    local plan = planOf({ { sword, priced }, { sword, priced, { bound = true } } })

    assert.are.equal(2, #plan.rows)
    assert.are.same({ "auction", "look" }, { plan.rows[1].answer, plan.rows[2].answer })
  end)

  it("changes neither the slots nor the context it is given", function()
    local slots, context = bagsOf({ { item(), { price = 29000 } }, { item(), nil, { bound = true } } })
    local before = { slots[1].count, slots[1].loading, context.valuation.bound, #slots }

    BagPlan.plan(slots, context)

    assert.are.same(before, { slots[1].count, slots[1].loading, context.valuation.bound, #slots })
  end)
end)

describe("the least valuable stack that may go", function()
  it("is the cheapest one with a clear answer, by what its best way pays", function()
    local tail = item({ quality = GREY, vendorValue = 5 })
    local cloth = item({ classID = TRADE_GOODS, vendorValue = 1 })
    local plan = planOf({
      { tail, nil, { count = 20 } }, { tail, nil, { count = 3 } }, { cloth, { price = 900, rate = 1 } },
      { item({ quality = GREY, vendorValue = 1 }), nil, { questItem = true } },
      { item({ classID = CONSUMABLE, vendorValue = 1 }), { price = 1, rate = 1 } },
      { item({ quality = GREEN, vendorValue = 1 }) }, { item({ quality = GREY }), nil, { loading = true } },
    })

    local least = BagPlan.leastValuable(plan)

    assert.are.same({ tail.facts.itemID, 2, 15 }, { least.row.itemID, least.slot.slot, least.value })
    assert.are.same({ 23, 3 }, { least.row.count, least.stack.count })
  end)

  it("is none whose worth hangs on an old price, or on one whose source has no age for it", function()
    for _, age in ipairs({ 9, "unknown", "failed" }) do
      local old = { price = 100, rate = 1, age = age }
      local plan = planOf({
        { item({ classID = TRADE_GOODS, vendorValue = 0 }), old, { count = 9 } },
        { item({ quality = GREY, vendorValue = 5000 }), old },
      })
      assert.are.equal("auction", plan.rows[1].answer)
      assert.are.equal(5000, BagPlan.leastValuable(plan).value)
    end
  end)

  it("may be one to auction at a price from a source that tells no ages, which its tooltip says", function()
    for _, quality in ipairs({ WHITE, GREEN }) do
      local cloth = item({ classID = TRADE_GOODS, quality = quality, vendorValue = 0 })
      local plan = planOf({
        { cloth, { price = 100, rate = 1 }, { count = 9 } }, { item({ quality = GREY, vendorValue = 5000 }) },
      }, { ageless = true })

      local least = BagPlan.leastValuable(plan)

      assert.are.same({ cloth.facts.itemID, 855 }, { least.row.itemID, least.value })
      assert.are.equal("An auction pays about 855c after the 5% cut, price age unknown",
        BagPlan.detailLines(least.stack, copper)[2])
    end
  end)

  it("is never one to look at because of such a price", function()
    local plan = planOf({ { item({ quality = GREEN, vendorValue = 1000 }), { price = 950, rate = 1 } } },
      { ageless = true })
    assert.are.equal("look", plan.rows[1].answer)
    assert.is_nil(BagPlan.leastValuable(plan))
  end)

  it("is none the player could take another for that may not go, or is worth something else", function()
    local shield = item({ quality = GREEN, vendorValue = 100 })
    local worth, tusk = { price = 90000, rate = 1 }, item({ quality = GREY, vendorValue = 99999 })
    for _, other in ipairs({ { inSet = true }, { bound = true }, { questItem = "unknown" }, { ordinary = false } }) do
      for _, isFirst in ipairs({ true, false }) do
        local parts = { { shield, worth }, { shield, worth, other }, { tusk } }
        if not isFirst then
          parts[1], parts[2] = parts[2], parts[1]
        end
        assert.are.equal(tusk.facts.itemID, BagPlan.leastValuable(planOf(parts)).row.itemID)
      end
    end
    -- Two alike that may both go: either will do.
    local least = BagPlan.leastValuable(planOf({ { shield, worth }, { shield, worth }, { tusk } }))
    assert.are.same({ shield.facts.itemID, false }, { least.row.itemID, least.others })
  end)

  it("goes by the name and not the item ID, as two items can have one name", function()
    local function twin(id, vendorValue)
      local link = support.itemLink(id, "Twin", "ff9d9d9d")
      return { link = link, facts = {
        itemID = id, quality = GREY, classID = 15, subclassID = 0, bindType = 0, soulbound = false,
        vendorValue = vendorValue,
      } }
    end
    local one, other = twin(70001, 10), twin(70002, 10)
    local kept = { kept = { [70002] = true } }
    -- Whichever is dropped may be the one to keep.
    assert.is_nil(BagPlan.leastValuable(planOf({ { one }, { other } }, kept)))
    assert.is_nil(BagPlan.leastValuable(planOf({ { other }, { one } }, kept)))
    assert.is_nil(BagPlan.leastValuable(planOf({ { one }, { twin(70002, 90) } })))
    assert.are.equal(10, BagPlan.leastValuable(planOf({ { one }, { other } })).value)
    -- Another count tells it from the one to keep.
    local least = BagPlan.leastValuable(planOf({ { one }, { other, nil, { count = 5 } } }, kept))
    assert.are.same({ 10, true }, { least.value, least.others })

    -- The line on the item itself, and on one that isn't in the bags.
    local plan = planOf({ { one }, { other } }, kept)
    assert.is_nil(BagPlan.heldText(plan, one.link, copper))
    assert.are.equal("In your bags, best: vendor", BagPlan.heldText(planOf({ { one }, { other } }), one.link, copper))
    assert.is_nil(BagPlan.heldText(planOf({ { other } }), one.link, copper))

    -- The merchant's panel says that not every one that looks so is meant.
    local rich = { price = 100000, rate = 1 }
    local list = BagPlan.warnings(planOf({ { one, rich }, { other, rich } }, kept), 5000, 6)
    assert.are.equal(1, #list)
    assert.are.equal(2, list[1].units)
  end)

  it("tells a stack from the item's others by its count, and from a namesake by its suffix", function()
    local cloth = item({ quality = GREY, vendorValue = 10 })
    local plan = planOf({ { cloth }, { cloth, nil, { count = 20, inSet = true } } })
    local least = BagPlan.leastValuable(plan)
    assert.are.same({ 1, true }, { least.stack.count, least.others })
    assert.is_false(BagPlan.leastValuable(planOf({ { cloth } })).others)

    local owl, bear = item({ quality = GREY, vendorValue = 10 }), item({ quality = GREY, vendorValue = 20 })
    bear.facts.itemID = owl.facts.itemID
    bear.link = support.itemLink(owl.facts.itemID, "Item of the Bear")
    assert.are.equal(10, BagPlan.leastValuable(planOf({ { owl }, { bear, nil, { inSet = true } } })).value)
  end)

  it("is none while a stack can't be read, as it could be a copy", function()
    local slots, context = bagsOf({ { item({ quality = GREY }) } })
    assert.is_table(BagPlan.leastValuable(BagPlan.plan(slots, context)))
    table.insert(slots, { bag = 0, slot = 2, ordinary = true, count = 1, loading = true })
    assert.is_nil(BagPlan.leastValuable(BagPlan.plan(slots, context)))
  end)

  it("leaves reagent bags and quivers alone", function()
    local cheap, dear = item({ quality = GREY, vendorValue = 1 }), item({ quality = GREY, vendorValue = 9 })

    local least = BagPlan.leastValuable(planOf({ { cheap, nil, { ordinary = false } }, { dear } }))

    assert.are.equal(dear.facts.itemID, least.row.itemID)
  end)

  it("is none when nothing has a clear answer", function()
    assert.is_nil(BagPlan.leastValuable(planOf({})))
    assert.is_nil(BagPlan.leastValuable(planOf({ { item({ quality = GREEN }) }, { item(), nil, { inSet = true } } })))
  end)
end)

-- Bags filled at random from a fixed seed. unknown: true to have some of
-- what the game says of a stack, or of the character, missing. Returns the
-- parts and the shared fields for bagsOf, and the slots, by their place,
-- that miss something.
local function randomBags(random, unknown)
  local function pick(...)
    return (select(random(select("#", ...)), ...))
  end
  local parts, missing = {}, {}
  for _ = 1, random(1, 6) do
    local entry = item({
      quality = random(0, 3), vendorValue = pick(0, 1, 10, 1000, 16000), itemLevel = pick(20, 60),
      classID = pick(ARMOR, WEAPON, TRADE_GOODS, CONSUMABLE, MISCELLANEOUS), bindType = pick(0, 0, 2),
    })
    local options = {
      price = pick(1, 84, 950, 29000, 1000000), age = pick(0, 0, 9), rate = pick(0.05, 0.3, 1),
    }
    if random(4) == 1 then
      options = {}
    end
    table.insert(parts, { entry, options, {
      count = pick(1, 1, 3, 20), bound = random(5) == 1, inSet = random(12) == 1, questItem = random(12) == 1,
    } })
    if random(2) == 1 then
      table.insert(parts, { entry, options, { count = pick(1, 2, 20) } })
    end
  end
  local slots, context = bagsOf(parts, {
    canDisenchant = random(2) == 1, selfFound = random(5) == 1, ageless = random(2) == 1,
  })
  if unknown then
    for index, slot in ipairs(slots) do
      if random(2) == 1 then
        slot[pick("bound", "inSet", "questItem", "startsQuest", "openable", "conjured")] = nil
        missing[index] = true
      end
    end
  end
  return slots, context, missing
end

local SELLS = { vendor = true, disenchant = true, auction = true }

describe("any bags", function()
  -- A generator of its own, so that every run tests the same bags.
  local seed = 20261222
  local function random(low, high)
    if not high then
      low, high = 1, low
    end
    seed = (seed * 16807) % 2147483647
    return low + seed % (high - low + 1)
  end

  it("get no answer to sell a stack something is unknown of, nor is it named to drop", function()
    for _ = 1, 150 do
      local slots, context, missing = randomBags(random, true)
      -- Rules of the player's change nothing about it.
      local rules = {}
      for _, slot in ipairs(slots) do
        rules[ns.ItemLinks.itemID(slot.link)] = ({ { kind = "vendor" }, { kind = "fixed", copper = 9 } })[random(4)]
      end
      context.valuation.rules = rules
      local plan = BagPlan.plan(slots, context)
      for _, row in ipairs(plan.rows) do
        for _, slot in ipairs(row.slots) do
          assert.is_false(missing[slot.slot] and not ns.Valuation.routes(slot.link, context.valuation).facts.soulbound
            and SELLS[row.answer] or false)
        end
      end
      local least = BagPlan.leastValuable(plan)
      assert.is_falsy(least and missing[least.slot.slot])
    end
  end)

  it("give each stack the answer it has alone, in rows that add up", function()
    for _ = 1, 150 do
      local slots, context = randomBags(random, random(2) == 1)
      local plan = BagPlan.plan(slots, context)
      local placed, worth = 0, 0
      for _, row in ipairs(plan.rows) do
        local count, value, net = 0, 0, 0
        for index, slot in ipairs(row.slots) do
          local alone = BagPlan.judge(slot, context)
          assert.are.same({ alone.answer, alone.reason }, { row.answer, row.reason })
          assert.are.same(alone, row.stacks[index])
          count, value = count + alone.count, value + (alone.value or 0)
          net = net + (alone.auction and alone.auction.net or 0)
          placed = placed + 1
        end
        assert.are.same({ count, value, net },
          { row.count, row.value or 0, row.auction and row.auction.net or 0 })
        worth = worth + (row.answer ~= "keep" and row.answer ~= "loading" and value or 0)
      end
      assert.are.same({ #slots, worth }, { placed, plan.worth })
    end
  end)

  it("vendor nothing uncommon or better but at a price known to be fresh", function()
    for _ = 1, 150 do
      local slots, context = randomBags(random, false)
      for _, row in ipairs(BagPlan.plan(slots, context).rows) do
        if row.answer == "vendor" and row.quality >= GREEN then
          assert.is_true(not context.selfFound and row.auction.ageDays == 0)
        end
      end
    end
  end)
end)

describe("the warning before vendoring", function()
  local function namesOf(list)
    local names = {}
    for index, warning in ipairs(list) do
      names[index] = { warning.row.itemID, warning.kind, warning.gain }
    end
    return names
  end

  it("names what is worth clearly more elsewhere, the most first", function()
    local cloth, sword, belt = item({ classID = TRADE_GOODS, vendorValue = 100 }), item({ quality = GREEN }), item()
    local plan = planOf({
      { cloth, { price = 1000, rate = 1 }, { count = 20 } }, { sword, { price = 100000, rate = 1 } },
      { belt, { price = 100, rate = 1 } },
    })

    local list, more = BagPlan.warnings(plan, 5000, 6)

    assert.are.same({
      { sword.facts.itemID, "worth", 95000 - 16000 }, { cloth.facts.itemID, "worth", 19000 - 2000 },
    }, namesOf(list))
    assert.are.same({ 0, 19000 }, { more, list[2].elsewhere })
  end)

  it("names nothing that gains less than the least gain a stack", function()
    local cloth = item({ classID = TRADE_GOODS, vendorValue = 0 })
    -- Two stacks that gain 47s 50c each, less than 50s, though 95s together.
    local priced = { price = 500, rate = 1 }
    local plan = planOf({ { cloth, priced, { count = 10 } }, { cloth, priced, { count = 10 } } })

    assert.are.equal("auction", plan.rows[1].answer)
    assert.are.same({}, (BagPlan.warnings(plan, 5000, 6)))
    assert.are.equal(1, #BagPlan.warnings(plan, 4000, 6))
  end)

  it("names greys only at a fresh price, as greys", function()
    local shell, old = item({ quality = GREY, vendorValue = 10 }), item({ quality = GREY, vendorValue = 10 })
    local plan = planOf({ { shell, { price = 100000, rate = 1 } }, { old, { price = 100000, rate = 1, age = 9 } } })

    assert.are.same({ { shell.facts.itemID, "grey", 94990 } }, namesOf((BagPlan.warnings(plan, 5000, 6))))
  end)

  it("names nothing kept, bound or still loading", function()
    local rich = { price = 1000000, rate = 1 }
    local kept = item()
    local plan = planOf({
      { kept, rich }, { item({ quality = BLUE }), rich, { bound = true } }, { item(), rich, { inSet = true } },
      { item(), rich, { loading = true } },
    }, { kept = { [kept.facts.itemID] = true } })

    assert.are.same({}, (BagPlan.warnings(plan, 5000, 6)))
  end)

  it("names what pays only if it sells often enough", function()
    local plan = planOf({ { item(), { price = 29000 } } })

    assert.are.equal("look", plan.rows[1].answer)
    assert.are.equal(1, #BagPlan.warnings(plan, 5000, 6))
  end)

  it("names what the character would use up itself only from twenty times that gain on", function()
    local function named(facts, price, professions)
      local plan = planOf({ { item(facts), { price = price, rate = 1 } } }, { professions = professions })
      assert.are.equal("auction", plan.rows[1].answer)
      return #BagPlan.warnings(plan, 5000, 6) == 1
    end
    local TAILORING, COOKING = 197, 185
    -- 95s and 9g 50s to gain, then 19g.
    for _, price in ipairs({ 10000, 100000 }) do
      assert.is_false(named({ classID = CONSUMABLE, vendorValue = 0 }, price))
      assert.is_false(named({ classID = REAGENT, vendorValue = 0 }, price))
      local cloth = { classID = TRADE_GOODS, subclassID = 5, vendorValue = 0 }
      assert.is_false(named(cloth, price, { [TAILORING] = true }))
      assert.is_true(named(cloth, price, { [COOKING] = true }))
      assert.is_true(named(cloth, price))
      assert.is_true(named({ vendorValue = 0 }, price))
    end
    local flask = item({ classID = CONSUMABLE, vendorValue = 0 })
    local list = BagPlan.warnings(planOf({ { flask, { price = 200000, rate = 1 } } }), 5000, 6)
    assert.are.same({ "Auction: about 190000c, vendor: nothing",
      "Yours to use? Right-click it in the bag plan to keep it." }, BagPlan.warningLines(list[1], copper))
  end)

  it("names only unbound Bind on Equip items of rare quality or better with no AH value", function()
    local blue = item({ quality = BLUE, bindType = 2 })
    local plan = planOf({
      { blue }, { item({ quality = BLUE, bindType = 2 }), nil, { bound = true } }, { item({ quality = BLUE }) },
      { item({ quality = GREEN, bindType = 2 }) },
    })

    local list = BagPlan.warnings(plan, 5000, 6)

    assert.are.same({ { blue.facts.itemID, "unpriced" } }, namesOf(list))
  end)

  it("says what each pays elsewhere and what can't be undone", function()
    local function linesOf(facts, options, fields)
      local plan = planOf({ { item(facts), options, fields } })
      return BagPlan.warningLines(BagPlan.warnings(plan, 5000, 6)[1], copper)
    end
    assert.are.same({ "Auction: about 95000c, vendor: 16000c" }, linesOf(nil, { price = 100000, rate = 1 }))
    assert.are.same({ "Auction: about 95000c, vendor: nothing, price 5 days old" },
      linesOf({ vendorValue = 0 }, { price = 100000, rate = 1, age = 5 }))
    assert.are.same({ "Auction for 24 hours: about 27550c if it sells more than 1 time in 2, vendor: 16000c" },
      linesOf(nil, { price = 29000 }))
    assert.are.same({
      "Auction: about 95000c, vendor: 16000c", "Sell All Junk sells it too, and then you can't buy it back.",
    }, linesOf({ quality = GREY }, { price = 100000, rate = 1 }))
    assert.are.same({
      "No auction price: look it up before you sell it.", "Binds when equipped: buying it back makes it soulbound.",
    }, linesOf({ quality = BLUE, bindType = 2 }))
  end)

  it("names what an enchanter gets more for", function()
    local entry = item({ quality = GREEN, itemLevel = 20, vendorValue = 100 })
    local context = contextFor(entry, { price = 100, materials = 20000, canDisenchant = true })
    local plan = BagPlan.plan({ stack(entry) }, context)
    local list = BagPlan.warnings(plan, 5000, 6)
    assert.are.equal(1, #list)
    assert.are.same({ ("Disenchanting: about %dc, vendor: 100c"):format(plan.rows[1].disenchant) },
      BagPlan.warningLines(list[1], copper))
  end)

  it("says so when it means only some of the item in the bags", function()
    local shield, rich = item({ quality = GREEN }), { price = 100000, rate = 1 }
    local list = BagPlan.warnings(planOf({ { shield, rich, { inSet = true } }, { shield, rich } }), 5000, 6)
    assert.are.equal(1, #list)
    assert.are.same({
      "Auction: about 95000c, vendor: 16000c", "Only 1 of your 2: hover each in your bags to see which.",
    }, BagPlan.warningLines(list[1], copper))
  end)

  it("names no more than it is asked to and says how many more there are", function()
    local parts = {}
    for index = 1, 9 do
      parts[index] = { item(), { price = 100000 + index, rate = 1 } }
    end

    local list, more = BagPlan.warnings(planOf(parts), 5000, 6)

    assert.are.same({ 6, 3 }, { #list, more })
    assert.are.equal(parts[9][1].facts.itemID, list[1].row.itemID)
  end)
end)

describe("the bag plan's words", function()
  local BEST = "Best: auction for 24 hours, "
  local VENDOR_BEST = "Best: vendor. Auction for 24 hours pays "

  it("give a chance as times in a number", function()
    local cases = {
      { 0.004, "1 time in 100" }, { 0.065, "1 time in 15" }, { 0.1, "1 time in 10" }, { 0.217, "1 time in 4" },
      { 0.25, "1 time in 4" }, { 0.2727, "3 times in 10" }, { 0.45, "9 times in 20" }, { 0.454, "1 time in 2" },
      { 0.5, "1 time in 2" }, { 0.8, "4 times in 5" }, { 0.95, "19 times in 20" },
    }
    for _, case in ipairs(cases) do
      assert.are.equal(case[2], BagPlan.chanceText(case[1]))
    end
    assert.is_nil(BagPlan.chanceText(0.99))
  end)

  it("never give a chance to beat that loses", function()
    for permille = 10, 950 do
      local times, of = BagPlan.chanceText(permille / 1000):match("^(%d+) times? in (%d+)$")
      assert.is_true(times / of >= permille / 1000 - 1e-9)
    end
  end)

  it("give an auction's reason: what the player sold, the region's rate, else how often it has to sell", function()
    local function reason(options)
      return BagPlan.reasonText(judged(nil, options), copper)
    end
    local record = { sold = 9, finished = 10, deposits = {} }
    assert.are.equal("You sold 9 of 10", reason({ price = 29000, record = record }))
    assert.are.equal("TSM: 23% sell", reason({ price = 1000000, rate = 0.23 }))
    assert.are.equal("At 24 hours, if over 1 in 10 sells", reason({ price = 110000 }))
    assert.are.equal("Pays most, if it sells at that price", reason({ price = 1000000 }))
    assert.are.equal("Pays most, price 4 days old", reason({ price = 110000, age = 4 }))
    assert.are.equal("Your fixed price", reason({ rule = { kind = "fixed", copper = 1000000 } }))
  end)

  it("give the tooltip's advice", function()
    local function advice(...)
      return BagPlan.tooltipText(judged(...), copper)
    end
    local record = { sold = 3, finished = 10, deposits = {} }
    assert.are.equal(VENDOR_BEST .. "if it sells more than 1 time in 2 (you sold 3 of 10)",
      advice(nil, { price = 29000, record = record }))
    assert.are.equal(BEST .. "if it sells more than 1 time in 2", advice(nil, { price = 29000 }))
    record = { sold = 9, finished = 10, deposits = {} }
    assert.are.equal(BEST .. "if it sells more than 1 time in 2 (you sold 9 of 10)",
      advice(nil, { price = 29000, record = record }))
    assert.are.equal("Best: auction (TSM: 23% sell)", advice(nil, { price = 1000000, rate = 0.23 }))
    assert.are.equal("Best: auction, if it sells at that price", advice(nil, { price = 1000000 }))
    assert.are.equal("Best: auction", advice(nil, { rule = { kind = "fixed", copper = 1000000 } }))
    assert.are.equal("Best: vendor", advice({ quality = GREY }))
    local function adviceOnOne(facts, options)
      local entry = item(facts)
      return BagPlan.tooltipText(BagPlan.judgeOne(entry.link, contextFor(entry, options)), copper)
    end
    assert.are.equal("With one of these, best: vendor", adviceOnOne({ quality = GREY }))
    assert.are.equal("With one of these, best: auction (TSM: 23% sell)",
      adviceOnOne(nil, { price = 1000000, rate = 0.23 }))
    assert.are.equal("Kept: on your keep list", advice(nil, { kept = true }))
    assert.is_nil(advice({ quality = GREEN }))
    assert.is_nil(advice(nil, nil, { loading = true }))
  end)

  it("advise on the character's own in the bags, for a list that names the item", function()
    local shield, rich = item({ quality = GREEN }), { price = 1000000, rate = 1 }
    local function held(parts, link)
      return BagPlan.heldText(planOf(parts), link or shield.link, copper)
    end
    local best = "In your bags, best: auction (TSM: 100% sell)"
    assert.are.equal(best, held({ { shield, rich } }))
    assert.are.equal(best, held({ { shield, rich }, { shield, rich }, { item({ quality = GREY }) } }))
    local tusk = item({ quality = GREY })
    assert.are.equal("In your bags (soulbound), best: vendor", held({ { tusk, nil, { bound = true } } }, tusk.link))
    -- A bound one beside one that isn't has another answer.
    assert.is_nil(held({ { shield, rich }, { shield, rich, { bound = true } } }))
    -- None in the bags, or not known by its name.
    assert.is_nil(held({}))
    assert.is_nil(held({ { item({ quality = GREY }) } }))
    assert.is_nil(held({ { shield, rich } }, "item:" .. shield.facts.itemID))
    -- One the plan keeps or can't check, alone or beside one it doesn't.
    for _, fields in ipairs({
      { inSet = true }, { questItem = true }, { startsQuest = true }, { openable = true }, { conjured = true },
      { loading = true },
    }) do
      assert.is_nil(held({ { shield, rich, fields } }))
      assert.is_nil(held({ { shield, rich }, { shield, rich, fields } }))
    end
    -- Another item that can't be read could be one of it.
    local plan = BagPlan.plan({ stack(shield), { loading = true, count = 1 } }, contextFor(shield, rich))
    assert.is_nil(BagPlan.heldText(plan, shield.link, copper))
  end)

  it("say what share of the player's auctions sold when one sold in part", function()
    local function texts(sold, finished, price)
      local record = { sold = sold, finished = finished, inPart = true, deposits = {} }
      local row = judged(nil, { price = price, record = record })
      local details = BagPlan.detailLines(row, copper)
      local said
      for _, line in ipairs(details) do
        said = line:find("^You sold") and line or said
      end
      return BagPlan.tooltipText(row, copper), BagPlan.reasonText(row, copper), said
    end
    assert.are.same({
      "Best: auction for 24 hours, if it sells more than 1 time in 10 (you sold 30% of 1)", "You sold 30% of 1 auction",
      "You sold 30% of 1 finished auction of it, counting what sold of each.",
    }, { texts(0.3, 1, 110000) })
    assert.are.same({
      "Best: auction for 24 hours, if it sells more than 1 time in 10 (you sold 50% of 4)",
      "You sold 50% of 4 auctions",
      "You sold 50% of 4 finished auctions of it, counting what sold of each.",
    }, { texts(2, 4, 110000) })
    assert.are.same({ VENDOR_BEST .. "if it sells more than 1 time in 2 (you sold under 1% of 5)",
      "Sells too rarely at auction (you sold under 1% of 5)" }, { (texts(0.02, 5, 29000)),
      (select(2, texts(0.02, 5, 29000))) })
    -- 0.29 x 100 is a little under 29 for a number.
    assert.are.equal("You sold 29% of 1 auction", (select(2, texts(0.29, 1, 110000))))
  end)

  it("never show a share sold that says the opposite of the answer", function()
    for finished = 3, 4 do
      for units = 1, finished * 40, 3 do
        for price = 21000, 90000, 2300 do
          local record = { sold = units / 40, finished = finished, inPart = true, deposits = {} }
          local row = judged(nil, { price = price, record = record })
          local text = BagPlan.tooltipText(row, copper) or ""
          local times, of, share = text:match("more than (%d+) times? in (%d+) %(you sold (%d+)%% of %d%)$")
          if times and row.answer == BagPlan.AUCTION then
            assert.is_true(share / 100 > times / of, text)
          elseif times and row.reason == "rarely" then
            assert.is_true(share / 100 <= times / of, text)
          end
        end
      end
    end
  end)

  it("name what tipped the answer when the player's own auctions would contradict it", function()
    local function texts(sold, finished, price, rate)
      local record = { sold = sold, finished = finished, deposits = {} }
      local row = judged(nil, { price = price, rate = rate, record = record })
      return BagPlan.tooltipText(row, copper), BagPlan.reasonText(row, copper)
    end
    assert.are.equal(BEST .. "if it sells more than 7 times in 20 (you sold 3 of 10, TSM: 90% sell)",
      (texts(3, 10, 36500, 0.9)))
    assert.are.equal(BEST .. "if it sells more than 1 time in 10 (you sold 0 of 3, too few to go by)",
      (texts(0, 3, 110000)))
    assert.are.equal(BEST .. "if it sells more than 1 time in 2 (you sold 9 of 10)", (texts(9, 10, 29000, 0.01)))
    local tooltip, reason = texts(5, 10, 29000, 0.01)
    assert.are.equal(VENDOR_BEST .. "if it sells more than 1 time in 2 (you sold 5 of 10, TSM: 1% sell)",
      tooltip)
    assert.are.equal("Sells too rarely at auction (TSM: 1% sell)", reason)
    -- Often enough, for too little.
    tooltip, reason = texts(6, 10, 29000, 0.01)
    assert.are.equal("Best: vendor", tooltip)
    assert.are.equal("Auction pays little more", reason)
  end)

  it("say so when one or two auctions are too few, or the player's own are just enough", function()
    local function advice(sold, finished, price)
      return BagPlan.tooltipText(judged(nil, { price = price,
        record = { sold = sold, finished = finished, deposits = {} } }), copper)
    end
    assert.are.equal(BEST .. "if it sells more than 1 time in 10 (you sold 0 of 2, too few to go by)",
      advice(0, 2, 110000))
    assert.are.equal(BEST .. "if it sells more than 1 time in 10 (you sold 1 of 2)", advice(1, 2, 110000))
    -- For every need from 5% to all but certain and every record, the player's
    -- share is above the figure shown, or the text says why it isn't.
    local seen = {}
    for finished = 1, 12 do
      for sold = 0, finished do
        for price = 21000, 200000, 700 do
          local text = advice(sold, finished, price) or ""
          local times, of = text:match("^" .. BEST .. "if it sells more than (%d+) times? in (%d+) %(you sold ")
          if times and sold / finished <= times / of then
            local why = text:match(", (too few to go by)%)$") or text:match(", (just enough)%)$")
            assert.is_not_nil(why, text)
            seen[why] = true
          end
        end
      end
    end
    assert.same({ ["too few to go by"] = true, ["just enough"] = true }, seen)
  end)

  it("never set the player's own auctions against the answer alone", function()
    for sold = 0, 10 do
      for price = 20000, 60000, 500 do
        for _, rate in ipairs({ 0.01, 0.5, 0.99, false }) do
          local row = judged(nil, { price = price, rate = rate or nil,
            record = { sold = sold, finished = 10, deposits = {} } })
          local text = BagPlan.tooltipText(row, copper) or ""
          local isAuction = row.answer == BagPlan.AUCTION
          if text:find("%(you sold %d+ of 10%)") and (isAuction or row.reason == "rarely") and row.auction.needed then
            assert.are.equal(isAuction, sold / 10 > row.auction.needed, text)
          end
        end
      end
    end
  end)

  it("give everything behind an answer", function()
    local record = { sold = 3, finished = 10, duration = 3, deposits = {} }
    local row = judged(nil, { price = 29000, rate = 0.2, record = record })

    assert.are.same({
      "A merchant pays 16000c",
      "An auction pays about 27550c after the 5% cut",
      "Deposit for 24 hours: about 9600c, lost if it doesn't sell",
      "Posting pays if it sells more than 1 time in 2.",
      "You sold 3 of 10 finished auctions of it.",
      "Region sale rate: 20% (TradeSkillMaster).",
      ("Less the deposits it is likely to lose, posting it brings about %dc."):format(row.auction.worth),
    }, BagPlan.detailLines(row, copper))
    assert.are.same({}, BagPlan.detailLines(judged(nil, nil, { loading = true }), copper))
  end)

  it("have a reason for every answer that fits a table's cell", function()
    local reasons = {
      "loading", "kept", "set", "startsQuest", "quest", "conjured", "hearthstone", "openable", "ammunition", "bag",
      "key", "tool", "ignored", "vendorRule", "noVendor", "grey", "noPrice", "noSource", "selfFound", "less",
      "littleMore", "littleAuction", "useful", "unchecked", "disenchantUntold", "unproven", "refused", "worthless",
    }
    for _, reason in ipairs(reasons) do
      local answer = (reason == "less" or reason == "littleMore") and "vendor" or "look"
      local text = BagPlan.reasonText({ answer = answer, reason = reason }, copper)
      assert.is_true(#text > 0 and #text <= 42, reason .. ": " .. text)
    end
  end)
end)

describe("the keep list", function()
  it("is empty in saved data that has none", function()
    assert.is_false(BagPlan.isKept({}, 4306))
  end)

  it("keeps an item until told otherwise, in saved state", function()
    local savedState = {}

    assert.is_true(BagPlan.setKept(savedState, 4306, true))

    assert.is_true(BagPlan.isKept(savedState, 4306))
    assert.is_false(BagPlan.isKept(savedState, 2447))
    assert.are.same({ keepItems = { [4306] = true } }, savedState)
    assert.is_true(BagPlan.setKept(savedState, 4306, false))
    assert.are.same({ keepItems = {} }, savedState)
  end)

  it("refuses what is no item ID", function()
    for _, itemID in ipairs({ 0, -1, 1.5, "4306" }) do
      local savedState = {}
      local ok, reason = BagPlan.setKept(savedState, itemID, true)
      assert.is_nil(ok)
      assert.is_string(reason)
      assert.are.same({}, savedState)
    end
  end)

  it("changes no item value", function()
    local entry = item({ vendorValue = 400 })
    local savedState = { keepItems = { [entry.facts.itemID] = true } }
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({ [entry.link] = entry.facts }),
      priceSource = support.fakePriceSource({ [entry.link] = { copper = 500, ageDays = 0 } }),
      savedState = savedState,
    })

    assert.are.equal(500, (tracker:itemValue(entry.link)))
  end)
end)
