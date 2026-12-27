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

  it("gives nil and a reason for anything else", function()
    for _, text in ipairs({ "", "  ", "g", "1x", "1g1g", "-1g", "1.5g", "1g 20", "abc", "1.2.3", "1,5" }) do
      local copper, reason = Money.parse(text)
      assert.is_nil(copper, text)
      assert.is_string(reason, text)
    end
  end)

  it("reads up to 2^31 - 1 copper, the most the client keeps, and refuses more", function()
    assert.are.equal(2147483647, Money.parse("214748g 36s 47c"))
    assert.are.equal(2147483647, Money.parse("2147483647c"))
    for _, text in ipairs({ "214748g 36s 48c", "214749", "99999999999999999999", "300000g" }) do
      local copper, reason = Money.parse(text)
      assert.is_nil(copper, text)
      assert.matches("at most", reason, nil, true)
    end
  end)

  it("refuses a bare number that rounds to 0 copper, but reads 0 typed as 0", function()
    for _, text in ipairs({ "0.00001", "0.000049", ".00001" }) do
      local copper, reason = Money.parse(text)
      assert.is_nil(copper, text)
      assert.matches("below 1 copper", reason, nil, true)
      assert.are.equal(Money.BELOW_COPPER, reason, text)
    end
    assert.are.equal(0, Money.parse("0.0"))
    assert.are.equal(0, Money.parse("0g"))
    assert.are.equal(0, Money.parse("0c"))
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

  it("reads a rate below 1 an hour as <1 once something was counted", function()
    assert.are.equal("<1", Money.rateText(Money.perHour(1, 7200), 1))
    assert.are.equal("0", Money.rateText(0, 0))
    assert.are.equal("30", Money.rateText(30, 12))
  end)

  it("reads as no rate while there is none", function()
    assert.are.equal("—", Money.rateText(nil, 12))
  end)
end)
