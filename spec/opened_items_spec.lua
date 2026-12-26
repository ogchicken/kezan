local support = require("spec.support.tracker")

local CLAM = support.itemLink(7973, "Big-mouth Clam")
local PEARL = support.itemLink(13926, "Golden Pearl", "ff1eff00")

local function farmItemFacts()
  return support.fakeItemFacts({
    [CLAM] = { itemID = 7973, quality = 1, soulbound = false, vendorValue = 2 },
    [PEARL] = { itemID = 13926, quality = 2, soulbound = false, vendorValue = 1500 },
  })
end

describe("an opened item the session holds", function()
  it("leaves the session, one unit, and its contents count", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM)

    tracker:lootWindowOpened(7973)
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()

    local stopped = tracker:stop()
    assert.are.equal(1500, stopped.lootedItemValue)
    assert.are.same({ [PEARL] = { quantity = 1, itemValue = 1500, pricing = "vendor" } }, support.itemsByLink(stopped))
  end)
end)

describe("an opened item from before the session", function()
  it("adds none of its contents, items or coin", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:chatLine("coin", "You loot 3 Silver")

    tracker:lootWindowOpened(16883) -- a Worn Junkbox that was in the bags already
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()

    local stopped = tracker:stop()
    assert.are.equal(300, stopped.rawGold)
    assert.are.equal(0, stopped.lootedItemValue)
    assert.are.same({}, support.itemsByLink(stopped))
  end)

  it("still counts a share of split coin from a groupmate's loot while its window is open", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()

    tracker:lootWindowOpened(16883)
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:chatLine("coin", "Your share of the loot is 4 Silver.")
    tracker:lootWindowClosed()

    assert.are.equal(400, tracker:stop().rawGold)
  end)
end)

describe("an opened item that could not be identified", function()
  it("removes nothing, and its contents count", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM)

    tracker:lootWindowOpened(nil)
    tracker:chatLine("coin", "You loot 2 Silver")
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()

    local stopped = tracker:stop()
    assert.are.equal(200, stopped.rawGold)
    assert.are.equal(1502, stopped.lootedItemValue)
    assert.are.equal(1, support.itemsByLink(stopped)[CLAM].quantity)
  end)
end)

describe("several clams opened from one stack", function()
  it("each take one unit out, and once the session's units are gone the old stock adds nothing", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM .. "x2")

    -- Three clams opened one after another from a stack of five: two
    -- looted this session and three that were in the bags before.
    for _ = 1, 3 do
      tracker:lootWindowOpened(7973)
      tracker:chatLine("loot", "You receive loot: " .. PEARL)
      tracker:lootWindowClosed()
    end

    local stopped = tracker:stop()
    assert.are.equal(3000, stopped.lootedItemValue)
    assert.are.same({ [PEARL] = { quantity = 2, itemValue = 1500, pricing = "vendor" } }, support.itemsByLink(stopped))
  end)

  it("leaves the clams not opened in the session", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM .. "x4")

    tracker:lootWindowOpened(7973)
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()

    local stopped = tracker:stop()
    assert.are.equal(3, support.itemsByLink(stopped)[CLAM].quantity)
    assert.are.equal(1506, stopped.lootedItemValue)
  end)
end)

describe("lines after an opened item's window closes", function()
  it("count as usual, even when the window was from old stock", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:lootWindowOpened(7973)
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()

    tracker:chatLine("coin", "You loot 5 Copper")
    tracker:chatLine("loot", "You receive loot: " .. PEARL)

    local stopped = tracker:stop()
    assert.are.equal(5, stopped.rawGold)
    assert.are.equal(1, support.itemsByLink(stopped)[PEARL].quantity)
  end)

  it("count when a new window replaces one from old stock before it closed", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:lootWindowOpened(7973)

    tracker:lootWindowOpened(nil)
    tracker:chatLine("loot", "You receive loot: " .. PEARL)

    assert.are.equal(1, support.itemsByLink(tracker:stop())[PEARL].quantity)
  end)
end)

-- What a window holds: a coin slot when `coin`, and a slot of each link.
local function slots(coin, ...)
  local sources = {}
  if coin then
    table.insert(sources, { guid = "Item-1-0-1", coin = true })
  end
  for _, link in ipairs({ ... }) do
    table.insert(sources, { guid = "Item-1-0-1", link = link, quantity = 1 })
  end
  return sources
end

describe("what a window from old stock was seen to hold", function()
  local clock, tracker
  before_each(function()
    clock = support.fakeClock(1000)
    tracker = support.newTracker({ itemFacts = farmItemFacts(), clock = clock })
    tracker:start()
    tracker:lootWindowOpened(16883)
    tracker:lootSources(nil, slots(true, PEARL))
  end)

  it("doesn't count when its lines come just after the window closed", function()
    tracker:lootWindowClosed()
    clock.set(1001)
    assert.is_nil(tracker:chatLine("loot", "You receive loot: " .. PEARL))
    tracker:chatLine("coin", "You loot 1 Gold")
    assert.are.equal(0, tracker:frameFigures().rawGold)

    -- Once each, and nothing it didn't hold.
    assert.is_truthy(tracker:chatLine("loot", "You receive loot: " .. PEARL))
    tracker:chatLine("coin", "You loot 5 Copper")
    assert.are.equal(5, tracker:frameFigures().rawGold)
  end)

  it("counts nothing off what comes after its lines came in time", function()
    tracker:chatLine("coin", "You loot 1 Gold")
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()
    assert.is_truthy(tracker:chatLine("loot", "You receive loot: " .. PEARL))
    tracker:chatLine("coin", "You loot 5 Copper")
    assert.are.equal(5, tracker:frameFigures().rawGold)
  end)

  it("leaves other loot, a share of split coin and anything later alone", function()
    tracker:lootWindowClosed()
    assert.is_truthy(tracker:chatLine("loot", "You receive loot: " .. CLAM))
    tracker:chatLine("coin", "Your share of the loot is 4 Silver.")
    assert.are.equal(400, tracker:frameFigures().rawGold)
    clock.set(1003)
    assert.is_truthy(tracker:chatLine("loot", "You receive loot: " .. PEARL))
    tracker:chatLine("coin", "You loot 1 Gold")
    assert.are.equal(10400, tracker:frameFigures().rawGold)
  end)

  it("is what its last read showed", function()
    tracker:lootSources(nil, slots(false, PEARL))
    tracker:lootWindowClosed()
    tracker:chatLine("coin", "You loot 1 Gold")
    assert.are.equal(10000, tracker:frameFigures().rawGold)
    assert.is_nil(tracker:chatLine("loot", "You receive loot: " .. PEARL))
  end)
end)

describe("the coin of an opened item the session held", function()
  local clock, tracker
  before_each(function()
    clock = support.fakeClock(1000)
    tracker = support.newTracker({ itemFacts = farmItemFacts(), clock = clock })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM)
  end)

  local function rawGold()
    return tracker:frameFigures().rawGold
  end

  it("counts when the game tells it as money received, once", function()
    tracker:lootWindowOpened(7973)
    tracker:lootSources(nil, slots(true))
    assert.are.equal("coin", tracker:systemLine("Received 3 Silver."))
    assert.is_nil(tracker:systemLine("Received 3 Silver."))
    tracker:chatLine("coin", "You loot 3 Silver")
    assert.are.equal(300, rawGold())
    tracker:chatLine("coin", "You loot 3 Silver")
    assert.are.equal(600, rawGold())
  end)

  it("counts just after the window closed too, and no later", function()
    tracker:lootWindowOpened(7973)
    tracker:lootSources(nil, slots(true))
    tracker:lootWindowClosed()
    clock.set(1002)
    assert.are.equal("coin", tracker:systemLine("Received 3 Silver."))
    assert.are.equal(300, rawGold())

    tracker:chatLine("loot", "You receive loot: " .. CLAM)
    tracker:lootWindowOpened(7973)
    tracker:lootSources(nil, slots(true))
    tracker:lootWindowClosed()
    clock.set(1005)
    assert.is_nil(tracker:systemLine("Received 3 Silver."))
    assert.are.equal(300, rawGold())
  end)

  it("isn't counted again when a loot line told it", function()
    tracker:lootWindowOpened(7973)
    tracker:lootSources(nil, slots(true))
    tracker:chatLine("coin", "You loot 3 Silver")
    assert.is_nil(tracker:systemLine("Received 3 Silver."))
    assert.are.equal(300, rawGold())
  end)

  it("is never a quest's money, nor that of a window without coin or from old stock", function()
    assert.is_nil(tracker:systemLine("Received 3 Silver."))
    tracker:lootWindowOpened(7973)
    tracker:lootSources(nil, slots(false, PEARL))
    assert.is_nil(tracker:systemLine("Received 3 Silver."))
    tracker:lootWindowOpened(16883)
    tracker:lootSources(nil, slots(true))
    assert.is_nil(tracker:systemLine("Received 3 Silver."))
    assert.is_nil(tracker:systemLine("Received a letter."))
    assert.are.equal(0, rawGold())
  end)
end)

describe("a disenchanted drop", function()
  it("is replaced by its materials", function()
    local BLADE = support.itemLink(15213, "Mercenary Blade", "ff1eff00")
    local DUST = support.itemLink(11176, "Dream Dust")
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [BLADE] = { itemID = 15213, quality = 2, soulbound = true, vendorValue = 900 },
        [DUST] = { itemID = 11176, quality = 1, soulbound = false, vendorValue = 250 },
      }),
    })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. BLADE)

    tracker:lootWindowOpened(15213)
    tracker:chatLine("loot", "You receive loot: " .. DUST .. "x2")
    tracker:lootWindowClosed()

    local stopped = tracker:stop()
    assert.are.equal(500, stopped.lootedItemValue)
    assert.is_nil(support.itemsByLink(stopped)[BLADE])
  end)

  it("is the one whose link the window names, of two random suffixes of one item", function()
    local function blade(suffix, name)
      return ("|cff1eff00|Hitem:15213::::::%d::60:::::::::|h[%s]|h|r"):format(suffix, name)
    end
    local BEAR = blade(1179, "Mercenary Blade of the Bear")
    local EAGLE = blade(1219, "Mercenary Blade of the Eagle")
    local facts = { itemID = 15213, quality = 2, soulbound = false, vendorValue = 900 }
    for _, case in ipairs({ { opened = EAGLE, kept = BEAR }, { opened = BEAR, kept = EAGLE } }) do
      local tracker = support.newTracker({ itemFacts = support.fakeItemFacts({ [BEAR] = facts, [EAGLE] = facts }) })
      tracker:start()
      tracker:chatLine("loot", "You receive loot: " .. BEAR)
      tracker:chatLine("loot", "You receive loot: " .. EAGLE)

      -- The link names the item, whatever the player's level in it.
      tracker:lootWindowOpened(15213, (case.opened:gsub("::60:", "::61:")))
      tracker:lootWindowClosed()

      local items = support.itemsByLink(tracker:stop())
      assert.is_not_nil(items[case.kept])
      assert.is_nil(items[case.opened])
    end
  end)

  it("is the first held of its item ID when its link names none held", function()
    local BLADE = support.itemLink(15213, "Mercenary Blade", "ff1eff00")
    local OTHER = ("|cff1eff00|Hitem:15213::::::1179::60:::::::::|h[Mercenary Blade of the Bear]|h|r")
    local tracker = support.newTracker({ itemFacts = support.fakeItemFacts({
      [BLADE] = { itemID = 15213, quality = 2, soulbound = false, vendorValue = 900 },
    }) })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. BLADE)

    tracker:lootWindowOpened(15213, OTHER)
    tracker:lootWindowClosed()

    assert.is_nil(support.itemsByLink(tracker:stop())[BLADE])
  end)
end)

describe("an item opened while paused", function()
  it("stays in the session, and its contents do not count", function()
    local tracker = support.newTracker({ itemFacts = farmItemFacts() })
    tracker:start()
    tracker:chatLine("loot", "You receive loot: " .. CLAM)
    tracker:pause()

    tracker:lootWindowOpened(7973)
    tracker:chatLine("loot", "You receive loot: " .. PEARL)
    tracker:lootWindowClosed()

    local stopped = tracker:stop()
    assert.are.same({ [CLAM] = { quantity = 1, itemValue = 2, pricing = "vendor" } }, support.itemsByLink(stopped))
  end)
end)
