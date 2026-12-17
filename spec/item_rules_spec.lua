local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local MAGEWEAVE = support.itemLink(4338, "Mageweave Cloth")
local BROKEN_FANG = support.itemLink(3300, "Broken Fang", "ff9d9d9d")
local SCOUTING_BELT = support.itemLink(6587, "Scouting Belt", "ff1eff00")

local SILK_FACTS = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }

-- A running session with Silk Cloth at 250 copper on the AH, seen today.
local function silkTracker(ports)
  ports = ports or {}
  local tracker, built = support.newTracker({
    itemFacts = ports.itemFacts or support.fakeItemFacts({ [SILK] = SILK_FACTS }),
    priceSource = support.fakePriceSource({ [SILK] = { copper = 250, ageDays = 0 } }),
    savedState = ports.savedState,
  })
  tracker:start()
  return tracker, built
end

local function silkItem(tracker)
  return support.itemsByLink(tracker:stop())[SILK]
end

-- Item rules (spec #34, "Item rules"): the player's overrule of how an
-- item is valued, kept per item ID.
describe("item rules", function()
  it("value an item with a vendor rule at its vendor value, over its AH value", function()
    local tracker = silkTracker()
    assert.is_true(tracker:setItemRule(4306, { kind = "vendor" }))
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    assert.are.equal(74, tracker:frameFigures().lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 37, pricing = "vendor" }, silkItem(tracker))
  end)

  it("value an item with a fixed rule at the price given", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "fixed", copper = 12000 })
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    assert.are.equal(24000, tracker:frameFigures().lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 12000, pricing = "fixed" }, silkItem(tracker))
  end)

  it("value an ignored item at 0, and keep it in the session's items", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "ignore" })
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x3")

    assert.are.equal(0, tracker:frameFigures().lootedItemValue)
    assert.are.same({ quantity = 3, itemValue = 0, pricing = "ignored" }, silkItem(tracker))
  end)

  it("beat a grey's vendor value", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [BROKEN_FANG] = { itemID = 3300, quality = 0, soulbound = false, vendorValue = 21 },
      }),
    })
    tracker:start()
    tracker:setItemRule(3300, { kind = "fixed", copper = 500 })
    tracker:chatLine("loot", "You receive loot: " .. BROKEN_FANG)

    assert.are.same({ quantity = 1, itemValue = 500, pricing = "fixed" },
      support.itemsByLink(tracker:stop())[BROKEN_FANG])
  end)

  it("beat a soulbound item's vendor value", function()
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SCOUTING_BELT] = { itemID = 6587, quality = 2, soulbound = true, vendorValue = 180 },
      }),
    })
    tracker:start()
    tracker:setItemRule(6587, { kind = "ignore" })
    tracker:chatLine("loot", "You receive loot: " .. SCOUTING_BELT)

    assert.are.same({ quantity = 1, itemValue = 0, pricing = "ignored" },
      support.itemsByLink(tracker:stop())[SCOUTING_BELT])
  end)

  it("apply before the item's facts have loaded", function()
    local tracker = silkTracker({ itemFacts = support.fakeItemFacts() })
    tracker:setItemRule(4306, { kind = "fixed", copper = 900 })
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    assert.are.same({ quantity = 1, itemValue = 900, pricing = "fixed" }, silkItem(tracker))
  end)

  it("leave an item with a vendor rule and no vendor value unpriced", function()
    local tracker = silkTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 0 },
      }),
    })
    tracker:setItemRule(4306, { kind = "vendor" })
    tracker:chatLine("loot", "You receive loot: " .. SILK)

    assert.are.same({ quantity = 1, itemValue = 0, pricing = "unpriced" }, silkItem(tracker))
  end)

  it("re-value the current session at once when set", function()
    local tracker = silkTracker()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    assert.are.equal(500, tracker:frameFigures().lootedItemValue)

    tracker:setItemRule(4306, { kind = "ignore" })

    assert.are.equal(0, tracker:frameFigures().lootedItemValue)
  end)

  it("give way to the usual valuation when removed", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "ignore" })
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")

    assert.is_true(tracker:setItemRule(4306, nil))

    assert.is_nil(tracker:itemRule(4306))
    assert.are.equal(500, tracker:frameFigures().lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 250, pricing = "ah" }, silkItem(tracker))
  end)

  it("never change a stopped session", function()
    local tracker = silkTracker()
    tracker:chatLine("loot", "You receive loot: " .. SILK .. "x2")
    tracker:stop()

    tracker:setItemRule(4306, { kind = "ignore" })

    local detail = tracker:sessionDetail(tracker:history()[1].key)
    assert.are.equal(500, detail.lootedItemValue)
    assert.are.same({ quantity = 2, itemValue = 250, pricing = "ah" }, support.itemsByLink(detail)[SILK])
  end)

  it("are kept in saved state by item ID, for a later tracker", function()
    local savedState = {}
    local tracker = silkTracker({ savedState = savedState })
    tracker:setItemRule(4306, { kind = "fixed", copper = 12000 })

    assert.are.same({ [4306] = { kind = "fixed", copper = 12000 } }, savedState.itemRules)
    local later = support.newTracker({ savedState = savedState })
    assert.are.same({ kind = "fixed", copper = 12000 }, later:itemRule(4306))
  end)

  it("keep only the fields their kind uses", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "vendor", copper = 500 })

    assert.are.same({ kind = "vendor" }, tracker:itemRule(4306))
  end)

  it("are listed by item ID", function()
    local tracker = silkTracker()
    tracker:setItemRule(4338, { kind = "ignore" })
    tracker:setItemRule(4306, { kind = "fixed", copper = 12000 })
    tracker:setItemRule(3300, { kind = "vendor" })

    assert.are.same({
      { itemID = 3300, kind = "vendor" },
      { itemID = 4306, kind = "fixed", copper = 12000 },
      { itemID = 4338, kind = "ignore" },
    }, tracker:itemRules())
  end)

  it("are given out as copies, so a caller can't change them", function()
    local tracker = silkTracker()
    tracker:setItemRule(4306, { kind = "fixed", copper = 12000 })

    tracker:itemRule(4306).copper = 1
    tracker:itemRules()[1].copper = 1

    assert.are.same({ kind = "fixed", copper = 12000 }, tracker:itemRule(4306))
  end)

  it("refuse a rule of no known kind, or a fixed price that isn't whole copper", function()
    local tracker = silkTracker()

    for _, rule in ipairs({
      { kind = "auction" },
      { kind = "fixed" },
      { kind = "fixed", copper = -5 },
      { kind = "fixed", copper = 1.5 },
      { kind = "fixed", copper = 2147483648 },
    }) do
      local ok, reason = tracker:setItemRule(4306, rule)
      assert.is_nil(ok)
      assert.is_string(reason)
    end
    local ok, reason = tracker:setItemRule("silk", { kind = "ignore" })
    assert.is_nil(ok)
    assert.is_string(reason)
    assert.are.same({}, tracker:itemRules())
  end)

  it("leave other items alone", function()
    local tracker = silkTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = SILK_FACTS,
        [MAGEWEAVE] = { itemID = 4338, quality = 1, soulbound = false, vendorValue = 50 },
      }),
    })
    tracker:setItemRule(4306, { kind = "ignore" })
    tracker:chatLine("loot", "You receive loot: " .. MAGEWEAVE)

    assert.are.equal(50, tracker:frameFigures().lootedItemValue)
  end)
end)

-- /kz value's arguments (spec #34): an item link or ID, then vendor,
-- ignore, remove or a price.
describe("the value command's arguments", function()
  local ItemRules = support.loadCore().ItemRules

  it("read an item ID and a rule word", function()
    assert.are.same({ 4306, { kind = "vendor" } }, { ItemRules.parseCommand("4306 vendor") })
    assert.are.same({ 4306, { kind = "ignore" } }, { ItemRules.parseCommand("4306 IGNORE") })
  end)

  it("read auto, or remove, as removing the rule", function()
    assert.are.same({ 4306, false }, { ItemRules.parseCommand("4306 auto") })
    assert.are.same({ 4306, false }, { ItemRules.parseCommand("4306 remove") })
    assert.are.same({ 4306, false }, { ItemRules.parseCommand("4306 Remove") })
  end)

  it("refuse a price above 2^31 - 1 copper, or one that rounds to 0, saying why", function()
    local itemID, reason = ItemRules.parseCommand("4306 300000g")
    assert.is_nil(itemID)
    assert.matches("at most", reason, nil, true)

    itemID, reason = ItemRules.parseCommand("4306 0.00001")
    assert.is_nil(itemID)
    assert.matches("below 1 copper", reason, nil, true)

    assert.are.same({ 4306, { kind = "fixed", copper = 0 } }, { ItemRules.parseCommand("4306 0") })
  end)

  it("name the words it takes when the rule is no price at all", function()
    local itemID, reason = ItemRules.parseCommand("4306 banana")

    assert.is_nil(itemID)
    assert.are.equal('"banana" is not vendor, ignore, remove, a percent or a price.', reason)
  end)

  it("read an item link, with spaces in its name, and a price", function()
    local link = support.itemLink(4338, "Mageweave Cloth")

    assert.are.same({ 4338, { kind = "fixed", copper = 25000 } }, { ItemRules.parseCommand(link .. " 2g50s") })
    assert.are.same({ 4338, { kind = "fixed", copper = 12005 } }, { ItemRules.parseCommand(link .. " 1g 20s 5c") })
  end)

  it("read a link in the client's quality-colour form", function()
    local link = "|cnIQ2:|Hitem:6587::::::::60:::::::::|h[Scouting Belt]|h|r"

    assert.are.same({ 6587, { kind = "fixed", copper = 15000 } }, { ItemRules.parseCommand(link .. " 1.5") })
  end)

  it("refuse item ID 0, saying an item ID is above 0", function()
    assert.are.same({ nil, "An item ID is a whole number above 0." }, { ItemRules.parseCommand("0 vendor") })
  end)

  it("refuse a line without an item or without a rule, giving a reason", function()
    for _, text in ipairs({ "vendor", "4306", "4306 cheap", SILK, "Silk Cloth 2g" }) do
      local itemID, reason = ItemRules.parseCommand(text)
      assert.is_nil(itemID)
      assert.is_string(reason)
    end
  end)
end)
