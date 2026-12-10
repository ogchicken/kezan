local support = require("spec.support.tracker")

-- Money.parse (spec #34): a price as the player types it, in whole copper.
describe("a typed price", function()
  local Money = support.loadCore().Money

  it("reads gold, silver and copper amounts, with or without spaces", function()
    assert.are.equal(12000, Money.parse("1g20s"))
    assert.are.equal(12005, Money.parse("1g 20s 5c"))
    assert.are.equal(25000, Money.parse("2g50s"))
    assert.are.equal(2000, Money.parse("20s"))
    assert.are.equal(5, Money.parse("5c"))
    assert.are.equal(30000, Money.parse(" 3G "))
    assert.are.equal(1050, Money.parse("10 s 50 c"))
  end)

  it("reads a bare number as gold, to the nearest copper", function()
    assert.are.equal(15000, Money.parse("1.5"))
    assert.are.equal(20000, Money.parse("2"))
    assert.are.equal(11500, Money.parse("1.15"))
    assert.are.equal(5000, Money.parse(".5"))
    assert.are.equal(1, Money.parse("0.00005"))
    assert.are.equal(0, Money.parse("0"))
  end)

  it("reads amounts in any order", function()
    assert.are.equal(12005, Money.parse("5c 1g 20s"))
  end)

  it("gives nil for anything else", function()
    for _, text in ipairs({ "", "  ", "g", "1x", "1g1g", "-1g", "1.5g", "1g 20", "abc", "1.2.3", "1,5" }) do
      assert.is_nil(Money.parse(text), text)
    end
  end)
end)

-- Money.perHour: whole copper per hour of active time.
describe("money per hour", function()
  local Money = support.loadCore().Money

  it("rounds a gain down", function()
    assert.are.equal(1, Money.perHour(1, 3599))
    assert.are.equal(49, Money.perHour(99, 7200))
    assert.are.equal(0, Money.perHour(1, 7200))
  end)

  it("rounds a loss toward zero, so it is never shown bigger than it is", function()
    assert.are.equal(-49, Money.perHour(-99, 7200))
    assert.are.equal(-1, Money.perHour(-1, 3599))
    assert.are.equal(-7200, Money.perHour(-7200, 3600))
  end)

  it("gives 0, never -0, for a loss below a copper an hour", function()
    local copper = Money.perHour(-1, 7200)
    assert.are.equal(0, copper)
    assert.are.equal("0", tostring(copper))
  end)

  it("is 0 with no active time", function()
    assert.are.equal(0, Money.perHour(500, 0))
    assert.are.equal(0, Money.perHour(-500, 0))
  end)
end)
