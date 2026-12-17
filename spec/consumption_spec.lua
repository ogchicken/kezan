local support = require("spec.support.tracker")

local POTION = support.itemLink(929, "Healing Potion")
local ARROW = support.itemLink(2512, "Rough Arrow")
local BREAD = support.itemLink(4540, "Tough Hunk of Bread")

-- A consumption watch on a fake clock at 100 seconds, with its first
-- count of the bags taken: 5 potions, 200 arrows and 10 bread.
local function newWatch()
  local ns = support.loadCore()
  local clock = support.fakeClock(100)
  local watch = ns.Consumption.new({ clock = clock })
  watch:bagsCounted({
    [929] = { count = 5, link = POTION },
    [2512] = { count = 200, link = ARROW },
    [4540] = { count = 10, link = BREAD },
  })
  return watch, clock
end

local function counts(potions, arrows, bread)
  return {
    [929] = potions > 0 and { count = potions, link = POTION } or nil,
    [2512] = arrows > 0 and { count = arrows, link = ARROW } or nil,
    [4540] = bread > 0 and { count = bread, link = BREAD } or nil,
  }
end

-- Sorts the watch's answer by link, for comparing.
local function used(list)
  table.sort(list, function(a, b)
    return a.link < b.link
  end)
  return list
end

-- The consumption watch (spec #37): consumables used, found from the
-- counts of consumables in the bags after each bag update.
describe("the consumption watch", function()
  it("sets its base from the first count, and reports nothing for it", function()
    local ns = support.loadCore()
    local watch = ns.Consumption.new({ clock = support.fakeClock(0) })

    assert.are.same({}, watch:bagsCounted(counts(5, 200, 10)))
  end)

  it("reports each fall in a count as used, with the item's link", function()
    local watch = newWatch()

    assert.are.same({
      { link = ARROW, quantity = 15 },
      { link = POTION, quantity = 1 },
    }, used(watch:bagsCounted(counts(4, 185, 10))))
  end)

  it("reports an item whose last unit was used, by the link it was counted with", function()
    local watch = newWatch()

    assert.are.same({ { link = BREAD, quantity = 10 } }, watch:bagsCounted(counts(5, 200, 0)))
  end)

  it("compares each count with the one before, never twice with the same", function()
    local watch = newWatch()
    watch:bagsCounted(counts(4, 200, 10))

    assert.are.same({}, watch:bagsCounted(counts(4, 200, 10)))
    assert.are.same({ { link = POTION, quantity = 2 } }, watch:bagsCounted(counts(2, 200, 10)))
  end)

  it("ignores rises away from a merchant, such as loot", function()
    local watch = newWatch()

    local usedNow, bought = watch:bagsCounted(counts(8, 400, 12))
    assert.are.same({}, usedNow)
    assert.are.same({}, bought)
    assert.are.same({ { link = POTION, quantity = 1 } }, watch:bagsCounted(counts(7, 400, 12)))
  end)

  it("reports rises while the merchant window is open as bought", function()
    local watch = newWatch()
    watch:opened("merchant")

    local usedNow, bought = watch:bagsCounted(counts(5, 1200, 10))

    assert.are.same({}, usedNow)
    assert.are.same({ { link = ARROW, quantity = 1000 } }, bought)
  end)

  it("reports an item new to the bags, bought at a merchant, by its link", function()
    local ns = support.loadCore()
    local watch = ns.Consumption.new({ clock = support.fakeClock(0) })
    watch:bagsCounted(counts(5, 0, 10))
    watch:opened("merchant")

    local _, bought = watch:bagsCounted(counts(5, 200, 10))

    assert.are.same({ { link = ARROW, quantity = 200 } }, bought)
  end)

  it("still reports purchases a moment after the merchant closed, then no more", function()
    local watch, clock = newWatch()
    watch:opened("merchant")
    watch:closed("merchant")

    clock.set(102)
    local _, bought = watch:bagsCounted(counts(5, 400, 10))
    assert.are.same({ { link = ARROW, quantity = 200 } }, bought)
    clock.set(103)
    _, bought = watch:bagsCounted(counts(5, 600, 10))
    assert.are.same({}, bought)
  end)

  for _, window in ipairs({ "mail", "auction", "trade", "bank", "guildBank", "quest" }) do
    it("reports nothing bought while the " .. window .. " window is open", function()
      local watch = newWatch()
      watch:opened(window)

      local _, bought = watch:bagsCounted(counts(9, 400, 12))
      assert.are.same({}, bought)
    end)
  end

  for _, window in ipairs({ "merchant", "mail", "auction", "trade", "bank", "guildBank", "quest" }) do
    it("reports nothing that leaves the bags while the " .. window .. " window is open", function()
      local watch = newWatch()
      watch:opened(window)

      assert.are.same({}, watch:bagsCounted(counts(0, 0, 0)))
      watch:closed(window)
      assert.are.same({}, watch:bagsCounted(counts(0, 0, 0)))
    end)
  end

  it("still ignores falls a moment after the window closed, then counts again", function()
    local watch, clock = newWatch()
    watch:opened("merchant")
    watch:closed("merchant")

    clock.set(102)
    assert.are.same({}, watch:bagsCounted(counts(4, 200, 10)))
    clock.set(103)
    assert.are.same({ { link = POTION, quantity = 1 } }, watch:bagsCounted(counts(3, 200, 10)))
  end)

  it("counts while windows that move no items are open, such as a flight master", function()
    local watch = newWatch()
    watch:opened("flight")
    watch:opened("loot")

    assert.are.same({ { link = POTION, quantity = 1 } }, watch:bagsCounted(counts(4, 200, 10)))
  end)

  it("keeps the last count of a consumable on the cursor, and counts every other item", function()
    local watch = newWatch()

    -- 2 potions split onto the cursor while a bread is eaten.
    assert.are.same({ { link = BREAD, quantity = 1 } }, watch:bagsCounted(counts(3, 200, 9), 929))
    -- Put down in another slot: nothing used.
    assert.are.same({}, watch:bagsCounted(counts(5, 200, 9)))
    -- Split again, one drunk from the stack, then put down: 1 used.
    watch:bagsCounted(counts(2, 200, 9), 929)
    assert.are.same({ { link = POTION, quantity = 1 } }, watch:bagsCounted(counts(4, 200, 9)))
  end)

  it("counts a held consumable it hasn't counted before as read", function()
    local ns = support.loadCore()
    local watch = ns.Consumption.new({ clock = support.fakeClock(100) })
    watch:bagsCounted(counts(0, 200, 10))

    -- Potions new to the bags, part of them on the cursor: nothing to keep.
    assert.are.same({}, watch:bagsCounted(counts(3, 200, 10), 929))
    assert.are.same({ { link = POTION, quantity = 1 } }, watch:bagsCounted(counts(2, 200, 10)))
  end)

  it("judges more of a held consumable bought while it is held when it is put down", function()
    local watch = newWatch()
    watch:opened("merchant")

    -- 2 potions held, 5 bought: the purchase waits for the put-down.
    assert.are.same({ {}, {} }, { watch:bagsCounted(counts(8, 200, 10), 929) })
    local _, bought = watch:bagsCounted(counts(10, 200, 10))
    assert.are.same({ { link = POTION, quantity = 5 } }, bought)
  end)

  it("ignores a fall of an item leaving the bags otherwise, such as deleted, for a moment", function()
    local watch, clock = newWatch()
    watch:leaving(929)

    assert.are.same({ { link = ARROW, quantity = 1 } }, watch:bagsCounted(counts(0, 199, 10)))
    clock.set(103)
    watch:bagsCounted(counts(5, 199, 10))
    assert.are.same({ { link = POTION, quantity = 1 } }, watch:bagsCounted(counts(4, 199, 10)))
  end)
end)
