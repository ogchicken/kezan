local trackerSupport = require("spec.support.tracker")

local SILK, CLAM = 4306, 5523

local function newWatch()
  local clock = trackerSupport.fakeClock(100)
  return trackerSupport.loadCore().Departures.new({ clock = clock }), clock
end

-- What the count says left, as "kind units", in no order that matters.
local function told(watch, counts, held)
  local list = {}
  for _, departure in ipairs(watch:bagsCounted(counts, held)) do
    table.insert(list, ("%s %d"):format(departure.hint.kind, departure.units))
  end
  table.sort(list)
  return list
end

describe("the departures watch", function()
  it("tells of a vendored stack once the bags lost it", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 20 })
    assert.is_true(watch:expect({ kind = "vendored", itemID = SILK, units = 20, slot = "0:1" }))
    assert.are.same({}, told(watch, { [SILK] = 20 }))
    assert.are.same({ "vendored 20" }, told(watch, {}))
    assert.are.same({}, told(watch, {}))
  end)

  it("tells of several stacks lost in one update", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 45 })
    for slot, units in ipairs({ 20, 20, 5 }) do
      watch:expect({ kind = "vendored", itemID = SILK, units = units, slot = slot })
    end
    assert.are.same({ "vendored 20", "vendored 20", "vendored 5" }, told(watch, {}))
  end)

  it("tells of stacks sold quickly, however the bag updates gather them", function()
    for _, case in ipairs({
      { { 20, 20, 5 }, { 20, 20, 5 } }, { { 20, 20, 5 }, { 40, 5 } }, { { 20, 20, 5 }, { 20, 25 } },
      { { 20, 7 }, { 20, 7 } }, { { 5, 20, 20 }, { 5, 20, 20 } }, { { 5, 5, 5 }, { 5, 5, 5 } },
      -- The 5 and the 7 were refused.
      { { 5, 20, 20 }, { 20, 20 } }, { { 20, 7, 20, 3 }, { 20, 23 } },
    }) do
      local watch, units, all = newWatch(), 100, 0
      watch:opened("merchant")
      told(watch, { [SILK] = units })
      for slot, stack in ipairs(case[1]) do
        watch:expect({ kind = "vendored", itemID = SILK, units = stack, slot = slot })
      end
      for _, fall in ipairs(case[2]) do
        units = units - fall
        for _, departure in ipairs(watch:bagsCounted({ [SILK] = units })) do
          all = all + departure.units
        end
      end
      assert.are.equal(100 - units, all, table.concat(case[1], ", ") .. " in " .. table.concat(case[2], ", "))
    end
  end)

  it("tells of a sale and a buyback in one update", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 20 })
    watch:expect({ kind = "vendored", itemID = SILK, units = 5 })
    told(watch, { [SILK] = 15 })
    watch:expect({ kind = "vendored", itemID = SILK, units = 15 })
    watch:expect({ kind = "boughtBack", itemID = SILK, units = 5 })
    assert.are.same({ "boughtBack 5", "vendored 15" }, told(watch, { [SILK] = 5 }))
  end)

  it("tells of a deletion before a sale that may have been refused, whichever came first", function()
    for _, kinds in ipairs({ { "vendored", "destroyed" }, { "destroyed", "vendored" } }) do
      local watch = newWatch()
      watch:opened("merchant")
      told(watch, { [SILK] = 40 })
      for _, kind in ipairs(kinds) do
        watch:expect({ kind = kind, itemID = SILK, units = 20 })
      end
      assert.are.same({ "destroyed 20" }, told(watch, { [SILK] = 20 }))
      assert.are.same({ "vendored 20" }, told(watch, {}))
    end
  end)

  it("keeps a slot's first sale when other units are sold from it", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 25 })
    watch:expect({ kind = "vendored", itemID = SILK, units = 20, slot = "0:1" })
    watch:expect({ kind = "vendored", itemID = SILK, units = 5, slot = "0:1" })
    assert.are.same({ "vendored 20", "vendored 5" }, told(watch, {}))
  end)

  it("counts a slot clicked twice once", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 40 })
    watch:expect({ kind = "vendored", itemID = SILK, units = 20, slot = "0:1" })
    watch:expect({ kind = "vendored", itemID = SILK, units = 20, slot = "0:1" })
    assert.are.same({ "vendored 20" }, told(watch, {}))
  end)

  it("tells nothing of a refused sale", function()
    local watch, clock = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 20 })
    watch:expect({ kind = "vendored", itemID = SILK, units = 20 })
    clock.set(131)
    assert.are.same({}, told(watch, {}))
  end)

  it("tells nothing of a sale with no merchant open", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20 })
    assert.is_false(watch:expect({ kind = "vendored", itemID = SILK, units = 20 }))
    assert.are.same({}, told(watch, {}))
  end)

  it("tells nothing of a split stack, a move to the bank or an auction posted", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20 })
    assert.are.same({}, told(watch, { [SILK] = 15 }, SILK))
    assert.are.same({}, told(watch, { [SILK] = 20 }))
    watch:opened("bank")
    assert.are.same({}, told(watch, {}))
  end)

  it("tells of a deleted part of a stack, held on the cursor before", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20 })
    told(watch, { [SILK] = 15 }, SILK)
    assert.is_true(watch:expect({ kind = "destroyed", itemID = SILK }))
    assert.are.same({ "destroyed 5" }, told(watch, { [SILK] = 15 }))
  end)

  it("tells of a trade when it went through, not of a cancelled one", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20 })
    watch:opened("trade")
    watch:expect({ kind = "traded", itemID = SILK, units = 20, slot = 1 })
    watch:closed("trade")
    assert.are.same({ "traded 20" }, told(watch, {}))

    watch = newWatch()
    told(watch, { [SILK] = 20 })
    watch:opened("trade")
    watch:expect({ kind = "traded", itemID = SILK, units = 20, slot = 1 })
    watch:closed("trade")
    watch:opened("auction")
    assert.are.same({}, told(watch, {}))
  end)

  it("forgets a trade's items when they are read anew", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20, [CLAM] = 1 })
    watch:opened("trade")
    watch:expect({ kind = "traded", itemID = SILK, units = 20, slot = 1 })
    watch:forget("traded")
    watch:expect({ kind = "traded", itemID = CLAM, units = 1, slot = 1 })
    assert.are.same({ "traded 1" }, told(watch, {}))
  end)

  it("waits for a mail as long as the mailbox is open", function()
    local watch, clock = newWatch()
    told(watch, { [SILK] = 20 })
    watch:opened("mail")
    watch:expect({ kind = "mailed", itemID = SILK, units = 20, to = "Banker-" })
    clock.set(400)
    local list = watch:bagsCounted({})
    assert.are.equal("Banker-", list[1].hint.to)
  end)

  it("tells the last thing done when two could explain it", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, { [SILK] = 20 })
    watch:expect({ kind = "vendored", itemID = SILK, units = 20 })
    watch:expect({ kind = "destroyed", itemID = SILK, units = 20 })
    assert.are.same({ "destroyed 20" }, told(watch, {}))
  end)

  it("tells of the last thing done, though a hint before it knew its units", function()
    -- A cancelled trade, a refused sale or an opening cut short still waits.
    for _, stale in ipairs({ { "trade", "traded", 1 }, { "merchant", "vendored", 1 }, { nil, "opened", 1 } }) do
      for _, units in ipairs({ 1, 5 }) do
        local watch = newWatch()
        told(watch, { [CLAM] = 5 })
        if stale[1] then
          watch:opened(stale[1])
        end
        watch:expect({ kind = stale[2], itemID = CLAM, units = stale[3] })
        if stale[1] then
          watch:closed(stale[1])
        end
        watch:expect({ kind = "destroyed", itemID = CLAM })
        assert.are.same({ "destroyed " .. units }, told(watch, { [CLAM] = 5 - units }))
      end
    end
  end)

  it("forgets one mail's items and keeps another's", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20, [CLAM] = 1 })
    watch:opened("mail")
    watch:expect({ kind = "sent", itemID = SILK, units = 20, group = 1 })
    watch:expect({ kind = "sent", itemID = CLAM, units = 1, group = 2 })
    watch:forget("sent", 2)
    assert.are.same({ "sent 20" }, told(watch, {}))
  end)

  it("tells of a buyback when the bags hold it again", function()
    local watch = newWatch()
    watch:opened("merchant")
    told(watch, {})
    watch:expect({ kind = "boughtBack", itemID = SILK, units = 20 })
    assert.are.same({}, told(watch, {}))
    assert.are.same({ "boughtBack 20" }, told(watch, { [SILK] = 20 }))
  end)

  it("opens no item at a window that moves it", function()
    local watch = newWatch()
    told(watch, { [CLAM] = 2 })
    watch:opened("mail")
    assert.is_false(watch:expect({ kind = "opened", itemID = CLAM, units = 1 }))
    watch:closed("mail")
    assert.is_true(watch:expect({ kind = "opened", itemID = CLAM, units = 1 }))
    assert.are.same({ "opened 1" }, told(watch, { [CLAM] = 1 }))
  end)

  it("drops the hint of an item told of another way", function()
    local watch = newWatch()
    told(watch, { [CLAM] = 2 })
    watch:expect({ kind = "opened", itemID = CLAM, units = 1 })
    assert.is_true(watch:takenOff(CLAM))
    assert.is_false(watch:takenOff(CLAM))
    assert.are.same({}, told(watch, { [CLAM] = 1 }))
  end)

  it("doesn't tell of units used twice", function()
    local watch = newWatch()
    told(watch, { [SILK] = 20 })
    watch:expect({ kind = "destroyed", itemID = SILK })
    watch:explain(SILK, 1)
    assert.are.same({ "destroyed 4" }, told(watch, { [SILK] = 15 }))
    watch:expect({ kind = "destroyed", itemID = SILK })
    watch:explain(SILK, 1)
    assert.are.same({}, told(watch, { [SILK] = 14 }))
  end)

  it("compares nothing with the first count, and ignores what it doesn't know", function()
    local watch = newWatch()
    assert.is_false(watch:expect({ kind = "eaten", itemID = SILK }))
    watch:expect({ kind = "destroyed", itemID = SILK })
    assert.are.same({}, told(watch, {}))
    watch:opened("loot")
    watch:closed("bank")
    assert.is_false(watch:isOpen("loot"))
  end)
end)
