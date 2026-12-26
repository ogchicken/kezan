local support = require("spec.support.tracker")

-- Item classes (Enum.ItemClass) and qualities (Enum.ItemQuality).
local WEAPON, ARMOR, TRADE_GOODS = 2, 4, 7
local COMMON, UNCOMMON, RARE = 1, 2, 3

-- Materials, as the core asks the ports about them: by item string.
local STRANGE_DUST = "item:10940"
local LESSER_MAGIC_ESSENCE = "item:10938"
local GREATER_MAGIC_ESSENCE = "item:10939"
local SMALL_GLIMMERING_SHARD = "item:10978"
local LARGE_GLIMMERING_SHARD = "item:11084"
local DREAM_DUST = "item:11176"
local LESSER_ETERNAL_ESSENCE = "item:16202"
local SMALL_BRILLIANT_SHARD = "item:14343"
local LARGE_BRILLIANT_SHARD = "item:14344"
local NEXUS_CRYSTAL = "item:20725"

local function materialFacts(itemID, quality, vendorValue)
  return {
    itemID = itemID, quality = quality, soulbound = false, vendorValue = vendorValue or 0, classID = TRADE_GOODS,
  }
end

local MATERIAL_FACTS = {
  [STRANGE_DUST] = materialFacts(10940, COMMON),
  [LESSER_MAGIC_ESSENCE] = materialFacts(10938, UNCOMMON),
  [GREATER_MAGIC_ESSENCE] = materialFacts(10939, UNCOMMON),
  [SMALL_GLIMMERING_SHARD] = materialFacts(10978, RARE),
  [LARGE_GLIMMERING_SHARD] = materialFacts(11084, RARE),
  [DREAM_DUST] = materialFacts(11176, COMMON),
  [LESSER_ETERNAL_ESSENCE] = materialFacts(16202, UNCOMMON),
  [SMALL_BRILLIANT_SHARD] = materialFacts(14343, RARE),
  [LARGE_BRILLIANT_SHARD] = materialFacts(14344, RARE),
  [NEXUS_CRYSTAL] = materialFacts(20725, 4),
}

-- Fresh AH values of the materials, in copper.
local MATERIAL_PRICES = {
  [STRANGE_DUST] = 100,
  [LESSER_MAGIC_ESSENCE] = 200,
  [GREATER_MAGIC_ESSENCE] = 400,
  [SMALL_GLIMMERING_SHARD] = 1000,
  [LARGE_GLIMMERING_SHARD] = 2000,
  [DREAM_DUST] = 300,
  [LESSER_ETERNAL_ESSENCE] = 1000,
  [SMALL_BRILLIANT_SHARD] = 4000,
  [LARGE_BRILLIANT_SHARD] = 5000,
  [NEXUS_CRYSTAL] = 100000,
}

-- A piece of gear: its link and facts. options: quality, itemLevel,
-- classID, soulbound, vendorValue.
local nextGearID = 50000
local function gear(options)
  nextGearID = nextGearID + 1
  local link = support.itemLink(nextGearID, "Gear " .. nextGearID, "ff1eff00")
  return link, {
    itemID = nextGearID,
    quality = options.quality or UNCOMMON,
    soulbound = options.soulbound or false,
    vendorValue = options.vendorValue or 0,
    itemLevel = options.itemLevel,
    classID = options.classID or ARMOR,
    subclassID = 0,
  }
end

-- A tracker that knows the materials, priced as `prices` says (by default
-- MATERIAL_PRICES), and the given gear, priced at `gearPrices` (copper by
-- link). options: gearValue, savedState, materialFacts.
local function trackerWith(gearFacts, gearPrices, options)
  options = options or {}
  local facts, prices = {}, {}
  for link, materialFact in pairs(options.materialFacts or MATERIAL_FACTS) do
    facts[link] = materialFact
  end
  for link, copper in pairs(options.prices or MATERIAL_PRICES) do
    prices[link] = { copper = copper, ageDays = 0 }
  end
  for link, gearFact in pairs(gearFacts) do
    facts[link] = gearFact
  end
  for link, copper in pairs(gearPrices or {}) do
    prices[link] = { copper = copper, ageDays = 0 }
  end
  local tracker = support.newTracker({
    itemFacts = support.fakeItemFacts(facts),
    priceSource = support.fakePriceSource(prices),
    savedState = options.savedState,
  })
  if options.gearValue then
    assert.is_true(tracker:setGearValue(options.gearValue))
  end
  return tracker
end

-- The disenchant value the tracker gives one piece of gear, with every
-- material at MATERIAL_PRICES and the gear itself with no AH value.
local function disenchantValue(options)
  local link, facts = gear(options)
  local tracker = trackerWith({ [link] = facts }, nil, { gearValue = "disenchant" })
  local copper, pricing = tracker:itemValue(link)
  assert.are.equal("disenchant", pricing)
  return copper
end

-- The disenchant table (#38): expected materials by item level, quality
-- and class, each at its own item value.
describe("the disenchant value", function()
  it("is the expected dust, essence and shard of uncommon armor, rounded down", function()
    -- 16-20: 75% 2-3 Strange Dust, 20% 1-2 Greater Magic Essence, 5% a Small Glimmering Shard.
    assert.are.equal(357, disenchantValue({ itemLevel = 20 }))
    -- 5-15: 80% 1-2 Strange Dust, 20% 1-2 Lesser Magic Essence.
    assert.are.equal(180, disenchantValue({ itemLevel = 10 }))
  end)

  it("favours essences for uncommon weapons", function()
    -- 16-20: 20% 2-3 Strange Dust, 75% 1-2 Greater Magic Essence, 5% a Small Glimmering Shard.
    assert.are.equal(550, disenchantValue({ itemLevel = 20, classID = WEAPON }))
    -- 51-55: 22% 2-5 Dream Dust, 75% 1-2 Lesser Eternal Essence, 3% a Small Brilliant Shard.
    assert.are.equal(1476, disenchantValue({ itemLevel = 55, classID = WEAPON }))
  end)

  it("is one shard for rare gear, with a small chance of a Nexus Crystal at the top", function()
    assert.are.equal(2000, disenchantValue({ quality = RARE, itemLevel = 30 }))
    assert.are.equal(2000, disenchantValue({ quality = RARE, itemLevel = 30, classID = WEAPON }))
    -- 56-65: 99.5% a Large Brilliant Shard, 0.5% a Nexus Crystal.
    assert.are.equal(5475, disenchantValue({ quality = RARE, itemLevel = 60 }))
  end)

  it("takes each material's value net of the AH cut", function()
    local link, facts = gear({ quality = RARE, itemLevel = 30 })
    local tracker = trackerWith({ [link] = facts }, nil, { gearValue = "disenchant" })
    tracker:setAhCut(15)

    assert.are.equal(1700, (tracker:itemValue(link)))
  end)

  it("follows the item rules of materials", function()
    local link, facts = gear({ itemLevel = 10 })
    local tracker = trackerWith({ [link] = facts }, nil, { gearValue = "disenchant" })
    tracker:setItemRule(10940, { kind = "ignore" })
    tracker:setItemRule(10938, { kind = "fixed", copper = 1000 })

    -- 20% of 1.5 Lesser Magic Essence at 10s; the dust counts 0.
    assert.are.same({ 300, "disenchant", {} }, { tracker:itemValue(link) })
  end)

  it("takes a material's vendor value, or 0, when it has no AH value", function()
    local link, facts = gear({ itemLevel = 10 })
    local tracker = trackerWith({ [link] = facts }, nil, {
      gearValue = "disenchant",
      prices = {},
      materialFacts = {
        [STRANGE_DUST] = materialFacts(10940, COMMON, 50),
        [LESSER_MAGIC_ESSENCE] = materialFacts(10938, UNCOMMON),
      },
    })

    -- 80% of 1.5 Strange Dust at its vendor value; the essence counts 0.
    assert.are.same({ 60, "disenchant", {} }, { tracker:itemValue(link) })
  end)

  it("gives way to the usual value when no material has a value", function()
    local link, facts = gear({ itemLevel = 20, vendorValue = 75 })
    local tracker = trackerWith({ [link] = facts }, nil, {
      gearValue = "disenchant",
      prices = {},
    })

    assert.are.same({ 75, "vendor", { noPrice = true } }, { tracker:itemValue(link) })
  end)

  it("leaves gear the table doesn't cover to the usual rules", function()
    local cases = {
      { itemLevel = 70 },
      { itemLevel = 3 },
      { itemLevel = 5, classID = WEAPON },
      { itemLevel = nil },
      { itemLevel = 20, quality = COMMON },
      { itemLevel = 60, quality = 4 },
      { itemLevel = 20, classID = TRADE_GOODS },
    }
    for _, options in ipairs(cases) do
      local link, facts = gear(options)
      local tracker = trackerWith({ [link] = facts }, { [link] = 900 }, { gearValue = "disenchant" })

      assert.are.same({ 900, "ah", { source = "auctionator", ageDays = 0 } }, { tracker:itemValue(link) })
    end
  end)
end)

-- The gear value policy (#38): tradable uncommon and rare armor and
-- weapons take their AH value, their disenchant value or the higher.
describe("the gear value policy", function()
  -- Uncommon armor of item level 20, disenchant value 357.
  local function valued(gearValue, ahValue, options)
    options = options or {}
    local link, facts = gear({ itemLevel = 20, soulbound = options.soulbound, vendorValue = options.vendorValue })
    local tracker = trackerWith({ [link] = facts }, { [link] = ahValue }, { gearValue = gearValue })
    if options.rule then
      tracker:setItemRule(facts.itemID, options.rule)
    end
    local copper, pricing = tracker:itemValue(link)
    return { copper, pricing }
  end

  it("is the AH value until set", function()
    local tracker = support.newTracker()

    assert.are.equal("ah", tracker:gearValue())
    assert.are.same({ 500, "ah" }, valued(nil, 500))
  end)

  it("values gear as any other item with \"ah\"", function()
    assert.are.same({ 200, "ah" }, valued("ah", 200))
    assert.are.same({ 40, "vendor" }, valued("ah", nil, { vendorValue = 40 }))
  end)

  it("values gear at its disenchant value with \"disenchant\", whatever its AH value", function()
    assert.are.same({ 357, "disenchant" }, valued("disenchant", 5000))
    assert.are.same({ 357, "disenchant" }, valued("disenchant", 200))
    assert.are.same({ 357, "disenchant" }, valued("disenchant", nil, { vendorValue = 40 }))
  end)

  it("values gear at the higher of the two with \"best\"", function()
    assert.are.same({ 500, "ah" }, valued("best", 500))
    assert.are.same({ 357, "disenchant" }, valued("best", 200))
    assert.are.same({ 400, "vendor" }, valued("best", nil, { vendorValue = 400 }))
    assert.are.same({ 357, "disenchant" }, valued("best", nil, { vendorValue = 40 }))
  end)

  it("values uncommon and rare gear at its vendor value with \"vendor\", whatever its AH value", function()
    assert.are.same({ 40, "vendor" }, valued("vendor", 5000, { vendorValue = 40 }))
    assert.are.same({ 40, "vendor" }, valued("vendor", 10, { vendorValue = 40 }))
    assert.are.same({ 40, "vendor" }, valued("vendor", nil, { vendorValue = 40 }))
  end)

  it("leaves gear no merchant buys, and all other items, at their usual value with \"vendor\"", function()
    assert.are.same({ 5000, "ah" }, valued("vendor", 5000))
    for _, options in ipairs({ { quality = COMMON }, { quality = 4 }, { classID = TRADE_GOODS } }) do
      options.itemLevel, options.vendorValue = 20, 40
      local link, facts = gear(options)
      local tracker = trackerWith({ [link] = facts }, { [link] = 5000 }, { gearValue = "vendor" })
      assert.are.same({ 5000, "ah" }, { (tracker:itemValue(link)), (select(2, tracker:itemValue(link))) })
    end
  end)

  it("leaves soulbound gear at its vendor value", function()
    for _, gearValue in ipairs({ "disenchant", "best", "vendor" }) do
      assert.are.same({ 40, "vendor" }, valued(gearValue, 5000, { soulbound = true, vendorValue = 40 }))
    end
  end)

  it("leaves gear with an item rule to its rule", function()
    for _, gearValue in ipairs({ "disenchant", "best", "vendor" }) do
      assert.are.same({ 0, "ignored" }, valued(gearValue, 5000, { rule = { kind = "ignore" } }))
      assert.are.same({ 100, "fixed" }, valued(gearValue, 5000, { rule = { kind = "fixed", copper = 100 } }))
    end
  end)

  it("keeps the disenchant pricing in the session detail", function()
    local link, facts = gear({ itemLevel = 20 })
    local tracker = trackerWith({ [link] = facts }, nil, { gearValue = "disenchant" })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. link)

    local items = support.itemsByLink(tracker:stop())

    assert.are.same({ quantity = 1, itemValue = 357, pricing = "disenchant" }, items[link])
  end)

  it("re-values the current session at once when set", function()
    local link, facts = gear({ itemLevel = 20 })
    local tracker = trackerWith({ [link] = facts }, { [link] = 200 })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. link .. "x2")
    assert.are.equal(400, tracker:frameFigures().lootedItemValue)

    tracker:setGearValue("best")

    assert.are.equal("best", tracker:gearValue())
    assert.are.equal(714, tracker:frameFigures().lootedItemValue)
  end)

  it("is kept in saved state", function()
    local savedState = {}
    support.newTracker({ savedState = savedState }):setGearValue("disenchant")

    assert.are.equal("disenchant", savedState.gearValue)
    assert.are.equal("disenchant", support.newTracker({ savedState = savedState }):gearValue())
  end)

  it("refuses a policy it doesn't know", function()
    local tracker = support.newTracker()
    for _, policy in ipairs({ "auction", "", 1 }) do
      local ok, reason = tracker:setGearValue(policy)
      assert.is_nil(ok)
      assert.is_string(reason)
    end
    assert.are.equal("ah", tracker:gearValue())
  end)
end)

-- A material's facts load late, as any item's: until they do, a value
-- that reads the disenchant value can't be known.
describe("materials whose facts have not loaded", function()
  -- Uncommon armor of item level 20, disenchant value 357, AH value 200,
  -- looted and stopped with every material loaded; then a tracker on the
  -- same saved state that knows the gear but no material yet.
  local function stoppedThenReloaded()
    local link, facts = gear({ itemLevel = 20 })
    local savedState = {}
    local tracker = trackerWith({ [link] = facts }, { [link] = 200 },
      { gearValue = "disenchant", savedState = savedState })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. link)
    local stopped = tracker:stop()
    local later = trackerWith({ [link] = facts }, { [link] = 200 },
      { gearValue = "disenchant", savedState = savedState, materialFacts = {} })
    return later, stopped, link
  end

  it("say so in the price detail", function()
    local later, _, link = stoppedThenReloaded()

    local _, _, detail = later:itemValue(link)

    assert.is_true(detail.materialsUnknown)
  end)

  it("leave a re-priced item at its value", function()
    local later, stopped, link = stoppedThenReloaded()

    local detail, left = later:reprice(stopped.key)

    assert.are.equal(1, left)
    assert.are.same({ quantity = 1, itemValue = 357, pricing = "disenchant" }, support.itemsByLink(detail)[link])
  end)

  it("leave gear held unpriced to take the value its own facts give, on a later drop", function()
    local link, facts = gear({ itemLevel = 20 })
    local itemFacts = support.fakeItemFacts()
    local tracker = support.newTracker({ itemFacts = itemFacts,
      priceSource = support.fakePriceSource({ [link] = { copper = 50000, ageDays = 0 } }) })
    assert.is_true(tracker:setGearValue("best"))
    tracker:start()
    -- The first drops before the gear's facts load; the second once they
    -- have, while no material's facts have.
    tracker:chatLine("loot", "You receive loot: " .. link)
    itemFacts.load(link, facts)
    local drop = tracker:chatLine("loot", "You receive loot: " .. link)

    assert.are.same({ 50000, "ah", true }, { drop.value, drop.pricing, drop.pending })
    assert.are.equal(100000, tracker:stop().lootedItemValue)
  end)

  it("give gear held unpriced at stop its partial value on re-pricing, not counted as kept", function()
    local link, facts = gear({ itemLevel = 20 })
    local itemFacts = support.fakeItemFacts()
    local tracker = support.newTracker({ itemFacts = itemFacts,
      priceSource = support.fakePriceSource({ [link] = { copper = 50000, ageDays = 0 } }) })
    assert.is_true(tracker:setGearValue("best"))
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. link)
    local stopped = tracker:stop()
    itemFacts.load(link, facts)

    local detail, left = tracker:reprice(stopped.key)

    assert.are.equal(0, left)
    assert.are.equal(50000, support.itemsByLink(detail)[link].itemValue)
  end)

  it("say the item's value can't be known yet, for the valuable-drop alert", function()
    local later, _, link = stoppedThenReloaded()
    local copper, known = later:itemValueKnown(link)

    assert.is_false(known)
    assert.are.equal(200, copper)
    -- Net worth asks for the value only, and for bound units, which take
    -- their vendor value and read no material.
    assert.is_false(select(2, later:itemValueKnown(link, false, true)))
    assert.is_true(select(2, later:itemValueKnown(link, true, true)))
  end)

  it("leave the item at its value from stop at today's prices", function()
    local later, stopped = stoppedThenReloaded()

    local today = later:todayValues(stopped.key)

    assert.are.same({ 357, 357, 1 }, { today.thenTotal, today.nowTotal, today.unknown })
  end)
end)

-- The quantity of an item the current session has looted, for the item
-- tooltip's "This session" line (#38).
describe("the looted quantity", function()
  local SILK = support.itemLink(4306, "Silk Cloth")

  it("is 0 with no current session", function()
    assert.are.equal(0, support.newTracker():lootedQuantity(4306))
  end)

  it("adds up every link of the item, while running or paused", function()
    local tracker = support.newTracker()
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x3")
    tracker:chatLine("loot", "You receive loot: " .. support.itemLink(4306, "Silk Cloth", nil, 61) .. "x2")
    tracker:pause()

    assert.are.equal(5, tracker:lootedQuantity(4306))
    assert.are.equal(0, tracker:lootedQuantity(2589))
  end)
end)
