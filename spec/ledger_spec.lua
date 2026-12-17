local support = require("spec.support.ledger")

local MAIN = "Grimble-Stormreaver"
local ALT = "Fizzle-Stormreaver"
local TODAY = "2026-12-10"
local YESTERDAY = "2026-12-09"
local LAST_WEEK = "2026-12-03"

-- The ledger (#35): every change of a character's money, totalled per
-- character, day and money category.
describe("the ledger", function()
  it("records income and spending per category", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "merchant", 1500, TODAY)
    ledger:record(MAIN, "merchant", -400, TODAY)
    ledger:record(MAIN, "repair", -250, TODAY)
    ledger:record(MAIN, "loot", 320, TODAY)

    local categories = support.byCategory(ledger:summary({}))
    assert.are.same({ gained = 1500, spent = 400, net = 1100 }, categories.merchant)
    assert.are.same({ gained = 0, spent = 250, net = -250 }, categories.repair)
    assert.are.same({ gained = 320, spent = 0, net = 320 }, categories.loot)
  end)

  it("gives the gained, spent and net totals over every category", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "merchant", 1500, TODAY)
    ledger:record(MAIN, "flight", -300, TODAY)
    ledger:record(MAIN, "auction", -200, TODAY)

    local summary = ledger:summary({})
    assert.are.equal(1500, summary.gained)
    assert.are.equal(500, summary.spent)
    assert.are.equal(1000, summary.net)
  end)

  it("lists every category in a fixed order, those with no money at zero", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "quest", 900, TODAY)

    local names = {}
    for _, row in ipairs(ledger:summary({}).categories) do
      table.insert(names, row.category)
    end
    assert.are.same(
      { "loot", "merchant", "repair", "flight", "auction", "mail", "quest", "trade", "training", "other" },
      names)
    assert.are.same({ gained = 0, spent = 0, net = 0 }, support.byCategory(ledger:summary({})).trade)
  end)

  it("puts a change of an unknown category in other", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "lottery", 700, TODAY)
    ledger:record(MAIN, nil, -100, TODAY)

    assert.are.same({ gained = 700, spent = 100, net = 600 }, support.byCategory(ledger:summary({})).other)
  end)

  it("counts saved totals of a category it does not know under other", function()
    local savedState = {
      ledger = { totals = { [MAIN] = { [TODAY] = { barber = { gained = 0, spent = 300 } } } } },
    }
    local ledger = support.newLedger(savedState)
    ledger:record(MAIN, "other", 50, TODAY)

    local summary = ledger:summary({})
    assert.are.same({ gained = 50, spent = 300, net = -250 }, support.byCategory(summary).other)
    assert.are.equal(300, summary.spent)
  end)

  it("says which category it recorded a change under", function()
    local ledger = support.newLedger()

    assert.are.equal("mail", ledger:record(MAIN, "mail", 50, TODAY))
    assert.are.equal("other", ledger:record(MAIN, "lottery", 50, TODAY))
  end)

  it("ignores a change of nothing", function()
    local savedState = {}
    local ledger = support.newLedger(savedState)

    ledger:record(MAIN, "loot", 0, TODAY)

    assert.are.same({}, savedState.ledger.totals)
  end)

  it("keeps one total per character, day and category, not one entry per change", function()
    local savedState = {}
    local ledger = support.newLedger(savedState)

    for _ = 1, 50 do
      ledger:record(MAIN, "loot", 10, TODAY)
    end
    ledger:record(MAIN, "loot", -5, TODAY)

    assert.are.same({ [MAIN] = { [TODAY] = { loot = { gained = 500, spent = 5 } } } }, savedState.ledger.totals)
  end)

  it("keeps a total per day, and sums the days of a period", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "loot", 100, LAST_WEEK)
    ledger:record(MAIN, "loot", 200, YESTERDAY)
    ledger:record(MAIN, "loot", 400, TODAY)

    local function lootOver(fromDay, toDay)
      return support.byCategory(ledger:summary({ fromDay = fromDay, toDay = toDay })).loot.gained
    end
    assert.are.equal(400, lootOver(TODAY, TODAY))
    assert.are.equal(600, lootOver(YESTERDAY, TODAY))
    assert.are.equal(300, lootOver(LAST_WEEK, YESTERDAY))
    assert.are.equal(700, lootOver(nil, nil))
    assert.are.equal(600, lootOver(YESTERDAY, nil))
    assert.are.equal(100, lootOver(nil, LAST_WEEK))
  end)

  it("gives one character's totals, or every character's", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "merchant", 1000, TODAY)
    ledger:record(ALT, "merchant", 300, TODAY)
    ledger:record(ALT, "training", -200, TODAY)

    local main = ledger:summary({ character = MAIN })
    assert.are.same({ gained = 1000, spent = 0, net = 1000 }, support.byCategory(main).merchant)
    assert.are.equal(0, support.byCategory(main).training.spent)

    local alt = ledger:summary({ character = ALT })
    assert.are.equal(300, alt.gained)
    assert.are.equal(200, alt.spent)

    local all = ledger:summary({})
    assert.are.same({ gained = 1300, spent = 0, net = 1300 }, support.byCategory(all).merchant)
    assert.are.equal(1100, all.net)
  end)

  it("gives the totals of one faction's characters, by the faction last seen", function()
    local ledger = support.newLedger()
    ledger:seen(MAIN, { faction = "Horde" })
    ledger:seen(ALT, { faction = "Horde" })
    ledger:seen("Brightbeard-Stormreaver", { faction = "Alliance" })

    ledger:record(MAIN, "loot", 100, TODAY)
    ledger:record(ALT, "loot", 20, TODAY)
    ledger:record("Brightbeard-Stormreaver", "loot", 3000, TODAY)
    ledger:record("Unseen-Stormreaver", "loot", 7, TODAY)

    assert.are.equal(120, ledger:summary({ faction = "Horde" }).gained)
    assert.are.equal(3000, ledger:summary({ faction = "Alliance" }).gained)
    assert.are.equal(3127, ledger:summary({}).gained)
  end)

  it("leaves a character whose faction is unknown out of every faction", function()
    local ledger = support.newLedger()
    ledger:seen(ALT, { money = 100 })

    ledger:record(ALT, "loot", 20, TODAY)

    assert.are.equal(0, ledger:summary({ faction = "Horde" }).gained)
    assert.are.equal(20, ledger:summary({}).gained)
  end)

  it("filters by faction and period together", function()
    local ledger = support.newLedger()
    ledger:seen(MAIN, { faction = "Horde" })

    ledger:record(MAIN, "quest", 500, YESTERDAY)
    ledger:record(MAIN, "quest", 700, TODAY)

    assert.are.equal(700, ledger:summary({ faction = "Horde", fromDay = TODAY }).gained)
  end)

  it("filters by character and period together", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "quest", 500, YESTERDAY)
    ledger:record(MAIN, "quest", 700, TODAY)
    ledger:record(ALT, "quest", 900, TODAY)

    local summary = ledger:summary({ character = MAIN, fromDay = TODAY, toDay = TODAY })
    assert.are.equal(700, summary.gained)
  end)

  it("gives nothing for a character it has never seen", function()
    local ledger = support.newLedger()

    ledger:record(MAIN, "loot", 100, TODAY)

    local summary = ledger:summary({ character = "Nobody-Stormreaver" })
    assert.are.equal(0, summary.gained)
    assert.are.equal(0, summary.spent)
    assert.are.equal(0, summary.net)
  end)

  it("gives the earliest day it has a total for, of any character", function()
    local ledger = support.newLedger()
    assert.is_nil(ledger:firstDay())

    ledger:record(MAIN, "loot", 100, TODAY)
    ledger:record(ALT, "loot", 100, LAST_WEEK)
    ledger:record(MAIN, "loot", 100, YESTERDAY)

    assert.are.equal(LAST_WEEK, ledger:firstDay())
  end)

  it("folds days more than 13 months back into one total per month, and still sums every period", function()
    local savedState = {}
    local ledger = support.newLedger(savedState)
    ledger:record(MAIN, "loot", 100, "2025-10-03")
    ledger:record(MAIN, "loot", 200, "2025-10-20")
    ledger:record(MAIN, "repair", -50, "2025-10-20")
    ledger:record(MAIN, "loot", 400, "2025-11-05")
    ledger:record(ALT, "loot", 800, "2025-10-04")

    -- The first change of a new day folds that character's old days.
    ledger:record(MAIN, "loot", 1, TODAY)

    local days = savedState.ledger.totals[MAIN]
    assert.is_nil(days["2025-10-03"])
    assert.is_nil(days["2025-10-20"])
    assert.are.same({ loot = { gained = 300, spent = 0 }, repair = { gained = 0, spent = 50 } }, days["2025-10"])
    -- November 2025 is 13 months back: kept by the day.
    assert.is_not_nil(days["2025-11-05"])
    -- Another character's days fold on its own next change.
    assert.is_not_nil(savedState.ledger.totals[ALT]["2025-10-04"])

    local all = support.byCategory(ledger:summary({}))
    assert.are.same({ gained = 1501, spent = 0, net = 1501 }, all.loot)
    assert.are.same({ gained = 0, spent = 50, net = -50 }, all.repair)
    local recent = support.byCategory(ledger:summary({ fromDay = "2026-11-10" }))
    assert.are.same({ gained = 1, spent = 0, net = 1 }, recent.loot)
    assert.are.equal("2025-10-01", ledger:firstDay())
  end)

  it("carries on, built later on the same saved state", function()
    local savedState = {}
    local before = support.newLedger(savedState)
    before:record(MAIN, "loot", 100, TODAY)
    before:seen(MAIN, { money = 5000, faction = "Horde", class = "SHAMAN", seenAt = 1000 })

    local after = support.newLedger(savedState)
    after:record(MAIN, "loot", 50, TODAY)

    assert.are.same({ gained = 150, spent = 0, net = 150 }, support.byCategory(after:summary({})).loot)
    assert.are.equal(5000, after:characters().characters[1].money)
  end)

  it("keeps its state in an optional table of the saved state, leaving the rest alone", function()
    local savedState = { schemaVersion = 1, history = { "kept" } }
    local ledger = support.newLedger(savedState)

    ledger:record(MAIN, "loot", 100, TODAY)

    assert.are.equal(1, savedState.schemaVersion)
    assert.are.same({ "kept" }, savedState.history)
    assert.is_table(savedState.ledger)
  end)
end)

-- ledger:seen and ledger:characters, for the main window's Net worth section.
describe("the ledger's characters", function()
  it("lists every character seen with its money, faction, class and when it was seen", function()
    local ledger = support.newLedger()

    ledger:seen(MAIN, { money = 12000, faction = "Horde", class = "SHAMAN", seenAt = 1000 })

    assert.are.same({
      { character = MAIN, money = 12000, faction = "Horde", class = "SHAMAN", seenAt = 1000 },
    }, ledger:characters().characters)
  end)

  it("keeps the latest sighting, and keeps what a later sighting could not read", function()
    local ledger = support.newLedger()

    ledger:seen(MAIN, { money = 12000, faction = "Horde", class = "SHAMAN", seenAt = 1000 })
    ledger:seen(MAIN, { money = 9000, seenAt = 2000 })

    assert.are.same({
      { character = MAIN, money = 9000, faction = "Horde", class = "SHAMAN", seenAt = 2000 },
    }, ledger:characters().characters)
  end)

  it("lists the richest character first, then by name", function()
    local ledger = support.newLedger()

    ledger:seen("Zed-Stormreaver", { money = 100, faction = "Alliance", seenAt = 1 })
    ledger:seen(MAIN, { money = 5000, faction = "Horde", seenAt = 1 })
    ledger:seen(ALT, { money = 100, faction = "Horde", seenAt = 1 })

    local names = {}
    for _, character in ipairs(ledger:characters().characters) do
      table.insert(names, character.character)
    end
    assert.are.same({ MAIN, ALT, "Zed-Stormreaver" }, names)
  end)

  it("totals money per faction, apart, and overall", function()
    local ledger = support.newLedger()

    ledger:seen(MAIN, { money = 5000, faction = "Horde", seenAt = 1 })
    ledger:seen(ALT, { money = 2000, faction = "Horde", seenAt = 1 })
    ledger:seen("Brightbeard-Stormreaver", { money = 3000, faction = "Alliance", seenAt = 1 })

    local characters = ledger:characters()
    assert.are.same({
      { faction = "Alliance", money = 3000, characters = 1 },
      { faction = "Horde", money = 7000, characters = 2 },
    }, characters.factions)
    assert.are.equal(10000, characters.total)
  end)

  it("counts a character whose faction is unknown in the total but in no faction", function()
    local ledger = support.newLedger()

    ledger:seen(MAIN, { money = 5000, faction = "Horde", seenAt = 1 })
    ledger:seen(ALT, { money = 2000, seenAt = 1 })

    local characters = ledger:characters()
    assert.are.same({ { faction = "Horde", money = 5000, characters = 1 } }, characters.factions)
    assert.are.equal(7000, characters.total)
  end)

  it("leaves a character left out of net worth out of the total and its faction, still listing it", function()
    local savedState = {}
    local ledger = support.newLedger(savedState)
    ledger:seen(MAIN, { money = 5000, faction = "Horde", seenAt = 1 })
    ledger:seen(ALT, { money = 2000, faction = "Horde", seenAt = 1 })
    ledger:record(ALT, "loot", 300, TODAY)

    ledger:leaveOut(ALT)

    local characters = ledger:characters()
    assert.are.same({ { faction = "Horde", money = 5000, characters = 1 } }, characters.factions)
    assert.are.equal(5000, characters.total)
    assert.are.same({
      { character = MAIN, money = 5000, faction = "Horde", seenAt = 1 },
      { character = ALT, money = 2000, faction = "Horde", seenAt = 1, leftOut = true },
    }, characters.characters)
    assert.are.same({ [ALT] = true }, support.newLedger(savedState):leftOut())
    -- Its gains and spending were real: the ledger's totals keep them.
    assert.are.equal(300, ledger:summary({}).gained)
  end)

  it("counts a character left out again once it is brought back or played", function()
    local ledger = support.newLedger()
    ledger:seen(MAIN, { money = 5000, seenAt = 1 })
    ledger:seen(ALT, { money = 2000, seenAt = 1 })

    ledger:leaveOut(MAIN)
    ledger:leaveOut(ALT)
    ledger:bringBack(MAIN)
    ledger:seen(ALT, { money = 2100, seenAt = 2 })

    assert.are.same({}, ledger:leftOut())
    assert.are.equal(7100, ledger:characters().total)
  end)

  it("brings back a character left out by Syndicator's name for it once Kezan sees it played", function()
    local ledger = support.newLedger()
    ledger:leaveOut("Fizzle-PvP")
    ledger:leaveOut("Banky-PvP")

    ledger:seen("Fizzle-", { money = 100, seenAt = 1 })

    assert.are.same({ ["Banky-PvP"] = true }, ledger:leftOut())
  end)

  it("gives a copy of the characters left out", function()
    local ledger = support.newLedger()
    ledger:leaveOut(ALT)

    ledger:leftOut()[MAIN] = true

    assert.are.same({ [ALT] = true }, ledger:leftOut())
  end)

  it("lists nobody before any character is seen", function()
    local characters = support.newLedger():characters()

    assert.are.same({}, characters.characters)
    assert.are.same({}, characters.factions)
    assert.are.equal(0, characters.total)
  end)
end)
