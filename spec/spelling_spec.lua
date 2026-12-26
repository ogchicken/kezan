local support = require("spec.support.tracker")

describe("the command a mistyped one was meant to be", function()
  local nearest = support.loadCore().Spelling.nearest
  local COMMANDS = {
    "start", "pause", "resume", "stop", "note", "last", "open", "show", "hide", "settings", "aside", "back",
    "raid", "run", "real", "cut", "value", "watch", "unwatch", "report", "goal", "tsm",
  }

  local close = {
    stort = "start", strat = "start", puase = "pause", resme = "resume", sotp = "stop", nots = "note",
    setings = "settings", sett = "settings", wacth = "watch", lsat = "last", unwach = "unwatch", hid = "hide",
    cutt = "cut", vlaue = "value",
  }
  for typed, meant in pairs(close) do
    it(("is %s for %s"):format(meant, typed), function()
      assert.are.equal(meant, nearest(typed, COMMANDS))
    end)
  end

  it("is none for a word that is close to none", function()
    for _, typed in ipairs({ "banana", "x", "gold", "history", "", "zz", "старт" }) do
      assert.is_nil(nearest(typed, COMMANDS), typed)
    end
  end)
end)
