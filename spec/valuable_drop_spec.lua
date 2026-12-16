local support = require("spec.support.tracker")

local LOTUS = support.itemLink(13468, "Black Lotus")
local SILK = support.itemLink(4306, "Silk Cloth")
local ORB = support.itemLink(12811, "Righteous Orb")

-- A tracker with a Black Lotus worth 10 gold on the AH, Silk Cloth worth
-- 1000 copper and a Righteous Orb whose info hasn't loaded. Returns it
-- and its ports.
local function newTracker(options)
  options = options or {}
  return support.newTracker({
    itemFacts = support.fakeItemFacts({
      [LOTUS] = { itemID = 13468, quality = 1, soulbound = false, vendorValue = 0 },
      [SILK] = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 },
    }),
    priceSource = support.fakePriceSource({
      [LOTUS] = { copper = 100000, ageDays = 0 },
      [SILK] = { copper = 1000, ageDays = 0 },
      [ORB] = { copper = 300000, ageDays = 0 },
    }),
    savedState = options.savedState,
  })
end

local function loot(tracker, link, quantity)
  local text = "You receive loot: " .. link
  if quantity then
    text = text .. "x" .. quantity
  end
  return tracker:chatLine("loot", text)
end

-- Valuable-drop alerts (#54): the tracker reports each drop it counts,
-- and whether it is worth the alert.
describe("a valuable drop", function()
  it("is worth at least the threshold, 10 gold until set", function()
    local tracker = newTracker()
    tracker:start()

    local atThreshold = loot(tracker, LOTUS)

    assert.are.same(
      { link = LOTUS, quantity = 1, value = 100000, pricing = "ah", valuable = true },
      atThreshold)
    assert.is_true(tracker:isValuableDrop(100000))
    assert.is_false(tracker:isValuableDrop(99999))
    assert.is_true(tracker:isValuableDrop(100001))
  end)

  it("is valued per stack looted", function()
    local tracker = newTracker()
    tracker:start()

    local one = loot(tracker, SILK)
    local stack = loot(tracker, SILK, 100)

    assert.are.equal(1000, one.value)
    assert.is_false(one.valuable)
    assert.are.equal(100000, stack.value)
    assert.are.equal(100, stack.quantity)
    assert.is_true(stack.valuable)
  end)

  it("follows the threshold set, below, at and above it", function()
    local tracker = newTracker()
    assert.is_true(tracker:setValuableDrops(true, 50000))
    tracker:start()

    assert.is_false(loot(tracker, SILK, 49).valuable)
    assert.is_true(loot(tracker, SILK, 50).valuable)
    assert.is_true(loot(tracker, SILK, 51).valuable)
  end)

  it("is never one while the alert is off", function()
    local tracker = newTracker()
    assert.is_true(tracker:setValuableDrops(false))
    tracker:start()

    assert.is_false(loot(tracker, LOTUS, 5).valuable)
    assert.is_false(tracker:isValuableDrop(1000000))
  end)

  it("is reported only while a session runs", function()
    local tracker = newTracker()
    assert.is_nil(loot(tracker, LOTUS))

    tracker:start()
    tracker:pause()
    assert.is_nil(loot(tracker, LOTUS))

    tracker:resume()
    assert.is_true(loot(tracker, LOTUS).valuable)

    tracker:stop()
    assert.is_nil(loot(tracker, LOTUS))
  end)

  it("is not reported for coin, another player's loot or old stock opened", function()
    local tracker = newTracker()
    tracker:start()

    assert.is_nil(tracker:chatLine("coin", "You loot 50 Gold"))
    assert.is_nil(tracker:chatLine("loot", "Someone receives loot: " .. LOTUS))
    tracker:lootWindowOpened(5523)
    assert.is_nil(loot(tracker, LOTUS))
  end)

  it("says when its item's info hasn't loaded, so its value is 0 for now", function()
    local tracker = newTracker()
    tracker:start()

    local drop = loot(tracker, ORB)

    assert.are.equal("unpriced", drop.pricing)
    assert.are.equal(0, drop.value)
    assert.is_false(drop.valuable)
    assert.is_true(drop.pending)
  end)

  it("says when an item the session holds keeps its last value until its info loads", function()
    local savedState, clock = {}, support.fakeClock(1000)
    local prices = support.fakePriceSource({ [SILK] = { copper = 1000, ageDays = 0 } })
    local silkFacts = { itemID = 4306, quality = 1, soulbound = false, vendorValue = 37 }
    local tracker = support.newTracker({ savedState = savedState, clock = clock, priceSource = prices,
      itemFacts = support.fakeItemFacts({ [SILK] = silkFacts }) })
    tracker:start()
    loot(tracker, SILK)
    tracker:gameUnloading()

    -- Log back in: the client has not loaded the silk's info yet.
    clock.set(5000)
    local later = support.newTracker({ savedState = savedState, clock = clock, priceSource = prices,
      itemFacts = support.fakeItemFacts() })
    later:gameLoaded("login")
    later:resume()
    local drop = loot(later, SILK)

    assert.are.equal("ah", drop.pricing)
    assert.are.equal(1000, drop.value)
    assert.is_true(drop.pending)
  end)
end)

describe("the valuable-drop alert setting", function()
  it("is on at 10 gold until set, and kept in saved state", function()
    local savedState = {}
    local tracker = newTracker({ savedState = savedState })
    local on, threshold = tracker:valuableDrops()
    assert.is_true(on)
    assert.are.equal(100000, threshold)

    tracker:setValuableDrops(false, 250000)
    local later = newTracker({ savedState = savedState })
    on, threshold = later:valuableDrops()

    assert.is_false(on)
    assert.are.equal(250000, threshold)
  end)

  it("keeps the threshold when only turned on or off", function()
    local tracker = newTracker()
    tracker:setValuableDrops(true, 30000)
    tracker:setValuableDrops(false)
    tracker:setValuableDrops(true)

    assert.are.same({ true, 30000 }, { tracker:valuableDrops() })
  end)

  it("refuses a threshold that isn't a whole number of copper from 1 up", function()
    local tracker = newTracker()
    for _, threshold in ipairs({ 0, -5, 2.5, "100", 2 ^ 31 }) do
      local ok, reason = tracker:setValuableDrops(true, threshold)
      assert.is_nil(ok)
      assert.are.equal("The alert needs a price of at least 1 copper.", reason)
    end
    assert.are.same({ true, 100000 }, { tracker:valuableDrops() })
  end)
end)
