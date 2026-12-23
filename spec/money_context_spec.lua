local support = require("spec.support.ledger")

-- The one category of a change, or nil; and the same a moment later.
local function one(parts)
  return parts and #parts == 1 and parts[1].category or nil
end

local function category(context, delta)
  return one(context:categories(delta))
end

local function lateCategory(context, delta)
  return one(context:lateCategories(delta))
end

-- The money context (#35, ADR 0006): which money category a change of the
-- player's money falls in, from the window open when it happened or what
-- the player had just done.
describe("a change of money", function()
  it("has no category when nothing is open and nothing just happened", function()
    local context = support.newMoneyContext()

    assert.is_nil(category(context, 500))
    assert.is_nil(category(context, -500))
  end)

  for _, window in ipairs({ "merchant", "flight", "mail", "auction", "trade", "training", "quest", "loot" }) do
    it("falls in " .. window .. " while that window is open, gained or spent", function()
      local context = support.newMoneyContext()

      context:opened(window)

      assert.are.equal(window, category(context, 300))
      assert.are.equal(window, category(context, -300))
    end)
  end

  it("still falls in a window's category for a moment after it closes", function()
    local context, clock = support.newMoneyContext()
    context:opened("flight")
    clock.set(10)
    context:closed("flight")

    clock.set(11.5)
    assert.are.equal("flight", category(context, -120))
    clock.set(12.5)
    assert.is_nil(category(context, -120))
  end)

  it("falls in the window opened last when two are open", function()
    local context, clock = support.newMoneyContext()
    context:opened("loot")
    clock.set(1)
    context:opened("merchant")

    assert.are.equal("merchant", category(context, 200))
  end)

  it("prefers an open window to one that has just closed", function()
    local context, clock = support.newMoneyContext()
    context:opened("trade")
    clock.set(1)
    context:opened("mail")
    clock.set(2)
    context:closed("mail")

    assert.are.equal("trade", category(context, 200))
  end)

  it("falls in the window closed last when only closed ones count", function()
    local context, clock = support.newMoneyContext()
    context:opened("mail")
    context:opened("trade")
    clock.set(1)
    context:closed("trade")
    clock.set(1.5)
    context:closed("mail")

    assert.are.equal("mail", category(context, 200))
  end)

  it("treats a window opened again after closing as open", function()
    local context, clock = support.newMoneyContext()
    context:opened("merchant")
    context:closed("merchant")
    clock.set(5)
    context:opened("merchant")

    clock.set(60)
    assert.are.equal("merchant", category(context, -50))
  end)

  it("ignores a close without an open", function()
    local context = support.newMoneyContext()

    context:closed("merchant")

    assert.is_nil(category(context, -50))
  end)

  describe("at a merchant", function()
    it("is a repair when the player has just repaired, and spent", function()
      local context = support.newMoneyContext()
      context:opened("merchant")

      context:repairing()

      assert.are.equal("repair", category(context, -2500))
    end)

    it("counts one change per repair, and the next spending as merchant", function()
      local context = support.newMoneyContext()
      context:opened("merchant")

      context:repairing()

      assert.are.equal("repair", category(context, -2500))
      assert.are.equal("merchant", category(context, -40))
    end)

    it("is a sale, not a repair, when the player gained", function()
      local context = support.newMoneyContext()
      context:opened("merchant")

      context:repairing()

      assert.are.equal("merchant", category(context, 800))
      assert.are.equal("repair", category(context, -2500))
    end)

    it("forgets a repair that cost nothing after a moment", function()
      local context, clock = support.newMoneyContext()
      context:opened("merchant")

      context:repairing()
      clock.set(3)

      assert.are.equal("merchant", category(context, -40))
    end)
  end)

  describe("at the mailbox", function()
    it("falls in the category the take was noted with", function()
      local context = support.newMoneyContext()
      context:opened("mail")

      context:mailTaken("auction")
      context:mailTaken("mail")

      assert.are.equal("auction", category(context, 10000))
      assert.are.equal("mail", category(context, 500))
    end)

    it("falls in mail when no take was noted, as postage is", function()
      local context = support.newMoneyContext()
      context:opened("mail")

      assert.are.equal("mail", category(context, -30))
    end)

    it("counts a take noted just before the mailbox closed", function()
      local context, clock = support.newMoneyContext()
      context:opened("mail")
      context:mailTaken("auction")
      clock.set(0.5)
      context:closed("mail")

      clock.set(1)
      assert.are.equal("auction", category(context, 10000))
    end)
  end)

  describe("for a quest", function()
    it("falls in quest just after a quest is turned in, with no window open", function()
      local context, clock = support.newMoneyContext()

      context:questTurnedIn()
      clock.set(1)

      assert.are.equal("quest", category(context, 4500))
    end)

    it("counts one change per quest turned in", function()
      local context = support.newMoneyContext()

      context:questTurnedIn()

      assert.are.equal("quest", category(context, 4500))
      assert.is_nil(category(context, 4500))
    end)
  end)

  describe("from loot", function()
    it("falls in loot within a second of a coin loot line", function()
      local context, clock = support.newMoneyContext()

      context:lootLine()
      clock.set(0.8)

      assert.are.equal("loot", category(context, 73))
    end)

    it("does not count a coin loot line more than a second old", function()
      local context, clock = support.newMoneyContext()

      context:lootLine()
      clock.set(1.5)

      assert.is_nil(category(context, 73))
    end)

    it("counts a coin loot line before the window open, as a group's coin share at a merchant", function()
      local context = support.newMoneyContext()
      context:opened("merchant")

      context:lootLine()

      assert.are.equal("loot", category(context, 73))
      assert.are.equal("merchant", category(context, 73))
    end)

    it("does not take spending for loot", function()
      local context = support.newMoneyContext()
      context:opened("merchant")

      context:lootLine()

      assert.are.equal("merchant", category(context, -73))
    end)
  end)

  it("uses what happened in the order it happened", function()
    local context = support.newMoneyContext()
    context:opened("mail")

    context:mailTaken("mail")
    context:mailTaken("auction")

    assert.are.equal("mail", category(context, 500))
    assert.are.equal("auction", category(context, 10000))
  end)

  describe("with a window and a note for the same change", function()
    it("counts a quest once when the note comes before the change", function()
      local context, clock = support.newMoneyContext()
      context:opened("quest")
      context:questTurnedIn()

      assert.are.equal("quest", category(context, 5000))
      context:closed("quest")
      clock.set(1)
      context:opened("merchant")

      assert.are.equal("merchant", category(context, -200))
    end)

    it("drops a quest note that comes after the window explained its change", function()
      local context, clock = support.newMoneyContext()
      context:opened("quest")

      assert.are.equal("quest", category(context, 5000))
      context:questTurnedIn()
      context:closed("quest")
      clock.set(1)
      context:opened("merchant")

      assert.are.equal("merchant", category(context, -200))
    end)

    it("counts a coin loot once when the line comes before the change", function()
      local context, clock = support.newMoneyContext()
      context:opened("loot")
      context:lootLine()

      assert.are.equal("loot", category(context, 73))
      context:closed("loot")
      clock.set(0.5)
      context:opened("quest")

      assert.are.equal("quest", category(context, 5000))
    end)

    it("drops a coin loot line that comes after the window explained its change", function()
      local context, clock = support.newMoneyContext()
      context:opened("loot")

      assert.are.equal("loot", category(context, 73))
      context:lootLine()
      context:closed("loot")
      clock.set(0.5)
      context:opened("quest")

      assert.are.equal("quest", category(context, 5000))
    end)

    it("drops one late note per change the window explained", function()
      local context, clock = support.newMoneyContext()
      context:opened("loot")

      assert.are.equal("loot", category(context, 73))
      context:lootLine()
      context:lootLine()
      context:closed("loot")
      clock.set(0.5)
      context:opened("merchant")

      assert.are.equal("loot", category(context, 40))
    end)

    it("keeps a note that comes well after the window explained a change", function()
      local context, clock = support.newMoneyContext()
      context:opened("quest")

      assert.are.equal("quest", category(context, 5000))
      context:closed("quest")
      clock.set(3)
      context:questTurnedIn()
      context:opened("merchant")

      assert.are.equal("quest", category(context, 800))
    end)
  end)

  describe("checked again a moment later", function()
    it("falls in loot when a coin loot line arrived after it", function()
      local context, clock = support.newMoneyContext()
      assert.is_nil(category(context, 73))

      clock.set(0.2)
      context:lootLine()
      clock.set(1)

      assert.are.equal("loot", lateCategory(context, 73))
    end)

    it("falls in quest when the quest was turned in after it", function()
      local context, clock = support.newMoneyContext()
      assert.is_nil(category(context, 4500))

      clock.set(0.2)
      context:questTurnedIn()
      clock.set(1)

      assert.are.equal("quest", lateCategory(context, 4500))
    end)

    it("falls in other when still nothing explains it", function()
      local context, clock = support.newMoneyContext()
      assert.is_nil(category(context, 73))

      clock.set(1)

      assert.are.equal("other", lateCategory(context, 73))
    end)

    it("ignores a window opened since", function()
      local context, clock = support.newMoneyContext()
      assert.is_nil(category(context, 73))

      clock.set(0.5)
      context:opened("merchant")
      clock.set(1)

      assert.are.equal("other", lateCategory(context, 73))
    end)
  end)
end)
