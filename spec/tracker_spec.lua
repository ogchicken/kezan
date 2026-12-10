local support = require("spec.support.tracker")

describe("a tracker with no session", function()
  it("shows zero figures and the state none, and offers Start", function()
    local tracker = support.newTracker()

    assert.are.same({
      state = "none",
      activeTime = 0,
      rawGold = 0,
      lootedItemValue = 0,
      total = 0,
      gph = 0,
      unreadableLines = 0,
      spent = 0,
      consumedValue = 0,
      net = 0,
      netGph = 0,
      topDropValue = 0,
      gphWithoutTop = 0,
      kills = 0,
      killsPerHour = 0,
      nodes = 0,
      hiddenLootWindows = 0,
      recentGph = 0,
      commands = { "start" },
    }, tracker:frameFigures())
  end)
end)
