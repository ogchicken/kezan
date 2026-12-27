local support = require("spec.support.tracker")

local ns = support.loadCore()
local SessionText = ns.SessionText

local SILK = support.itemLink(4306, "Silk Cloth")
local LOTUS = support.itemLink(13468, "Black Lotus", "ff1eff00")

-- The labels the in-game layer gives price sources by id.
local LABELS = { auctionator = "Auctionator", tsm = "TSM" }
local function sourceLabel(id)
  return LABELS[id] or id
end

-- What the in-game layer passes beside a session detail: the settings now
-- and the formatting only the client can do.
local function settings(overrides)
  local chosen = {
    priceSource = "auctionator",
    sourceLabel = sourceLabel,
    ahCut = 5,
    stalePrices = "use",
    timestamp = function(seconds)
      return "at " .. seconds
    end,
  }
  for key, value in pairs(overrides or {}) do
    chosen[key] = value
  end
  return chosen
end

-- A session detail as tracker:sessionDetail gives it, with the figures
-- given and no items unless `items` is.
local function detail(overrides)
  local shown = {
    key = "Farmer-Realm|100|3700",
    character = "Farmer-Realm",
    startZone = "Elwynn Forest",
    startedAt = 100,
    stoppedAt = 3700,
    activeTime = 3723,
    rawGold = 12345,
    lootedItemValue = 80000,
    total = 92345,
    gph = 89294,
    gphWithoutTop = 50000,
    unreadableLines = 0,
    spent = 1500,
    consumedValue = 500,
    net = 90345,
    netGph = 87360,
    items = {},
    consumed = {},
    spending = {},
  }
  for key, value in pairs(overrides or {}) do
    shown[key] = value
  end
  return shown
end

local function lines(text)
  local list = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    table.insert(list, line)
  end
  return list
end

-- An estimate's span of time, such as an ETA or hours of farming: one
-- form everywhere, rounded up to the minute.
describe("a span of time", function()
  local HOUR, DAY = 3600, 86400

  it("reads minutes, hours and minutes, or days and hours", function()
    assert.are.equal("1m", SessionText.duration(5))
    assert.are.equal("45m", SessionText.duration(44 * 60 + 1))
    assert.are.equal("6h 20m", SessionText.duration(6 * HOUR + 20 * 60))
    assert.are.equal("2h", SessionText.duration(2 * HOUR))
    assert.are.equal("47h 59m", SessionText.duration(48 * HOUR - 60))
    assert.are.equal("3d 4h", SessionText.duration(3 * DAY + 4 * HOUR + 59))
    assert.are.equal("3d", SessionText.duration(3 * DAY))
  end)

  it("never reads 0", function()
    assert.are.equal("1m", SessionText.duration(0))
  end)
end)

-- Core/Money.lua's plain text money, for text that leaves the game, such
-- as a session pasted into Discord: no coin textures.
describe("money as plain text", function()
  it("reads gold, silver and copper, dropping coins that are 0", function()
    assert.are.equal("12g 34s 5c", ns.Money.text(123405))
    assert.are.equal("12g 5c", ns.Money.text(120005))
    assert.are.equal("34s", ns.Money.text(3400))
    assert.are.equal("7c", ns.Money.text(7))
  end)

  it("reads 0 as 0c and a loss with a minus sign", function()
    assert.are.equal("0c", ns.Money.text(0))
    assert.are.equal("-1g 50s", ns.Money.text(-15000))
  end)
end)

-- How an item was priced, in short, for the session detail's Priced column
-- and the copied text (UI/Text.lua's ns.pricedText calls it).
describe("how an item was priced, in short", function()
  it("names the source and the age of an AH value", function()
    assert.are.equal("Auctionator, 2d",
      SessionText.pricedText("ah", { source = "auctionator", ageDays = 2 }, sourceLabel))
    assert.are.equal("TSM, today", SessionText.pricedText("ah", { source = "tsm", ageDays = 0 }, sourceLabel))
    assert.are.equal("TSM", SessionText.pricedText("ah", { source = "tsm" }, sourceLabel))
  end)

  it("marks a stale value of unknown age, and reads AH for an item stored before price detail", function()
    assert.are.equal("Auctionator, stale",
      SessionText.pricedText("stale", { source = "auctionator" }, sourceLabel))
    assert.are.equal("AH", SessionText.pricedText("ah", {}, sourceLabel))
  end)

  it("names every other pricing in a word", function()
    for pricing, text in pairs({
      vendor = "Vendor", fixed = "Fixed", ignored = "Ignored", unpriced = "Unpriced", disenchant = "Disenchant",
    }) do
      assert.are.equal(text, SessionText.pricedText(pricing, {}, sourceLabel))
    end
  end)
end)

-- The GPH frame's line on how its number is priced.
describe("the priced-by line", function()
  it("names the source and the AH cut", function()
    local text, warning = SessionText.pricedBy({
      priceSource = "auctionator", sourceLabel = sourceLabel, ahCut = 5, staleItems = 0,
    })

    assert.are.equal("Auctionator · AH cut 5%", text)
    assert.is_false(warning)
  end)

  it("counts the stale items, as a warning", function()
    local text, warning = SessionText.pricedBy({
      priceSource = "tsm", sourceLabel = sourceLabel, ahCut = 0, staleItems = 3,
    })

    assert.are.equal("TSM · no AH cut · 3 stale", text)
    assert.is_true(warning)
  end)

  it("counts the items with no price, and those to check, as warnings", function()
    local function text(state)
      state.priceSource, state.sourceLabel, state.ahCut = "auctionator", sourceLabel, 5
      state.staleItems = state.staleItems or 0
      return { SessionText.pricedBy(state) }
    end

    assert.are.same({ "Auctionator · AH cut 5% · 2 without a price", true }, text({ withoutPrice = 2, withPrice = 4 }))
    assert.are.same({ "Auctionator · 2 without a price · 3 stale", true },
      text({ withoutPrice = 2, withPrice = 4, staleItems = 3 }))
    assert.are.same({ "Auctionator · 1 to check · 2 without a price", true },
      text({ toCheck = 1, withoutPrice = 2, withPrice = 4, staleItems = 3 }))
  end)

  it("says that a source has no prices when none of several items has one", function()
    local function text(withoutPrice, withPrice)
      return (SessionText.pricedBy({ priceSource = "auctionator", sourceLabel = sourceLabel, ahCut = 5, staleItems = 0,
        withoutPrice = withoutPrice, withPrice = withPrice }))
    end

    assert.are.equal("Auctionator has no prices for your loot yet", text(3, 0))
    assert.are.equal("Auctionator · AH cut 5% · 2 without a price", text(2, 0))
    assert.are.equal("Auctionator · AH cut 5% · 9 without a price", text(9, 1))
  end)

  it("says when values are vendor values only, as a warning", function()
    local noAddon, warning = SessionText.pricedBy({
      priceSource = "none", noPriceAddon = true, sourceLabel = sourceLabel, ahCut = 5, staleItems = 0,
    })
    local chosen = SessionText.pricedBy({
      priceSource = "none", sourceLabel = sourceLabel, ahCut = 5, staleItems = 0,
    })

    assert.are.equal("Vendor values only: no price addon", noAddon)
    assert.is_true(warning)
    assert.are.equal("Vendor values only: price source None", chosen)
  end)
end)

-- SessionText.of(detail, settings): a stopped session as plain text, for
-- the session detail's Copy box.
describe("a session as text", function()
  it("gives the session's place, character, start and active time, then its figures", function()
    local text = lines(SessionText.of(detail(), settings()))

    assert.are.same({
      "Kezan session: Elwynn Forest, Farmer-Realm",
      "Started at 100, active time 1:02:03",
      "Raw gold: 1g 23s 45c",
      "Looted item value: 8g",
      "Total: 9g 23s 45c",
      "GPH: 8g 92s 94c",
      "GPH w/o top drop: 5g",
      "Costs: 20s",
      "Net gold: 9g 3s 45c",
      "Net GPH: 8g 73s 60c",
    }, { unpack(text, 1, 10) })
  end)

  it("shows a character without a realm, an unknown zone and a net loss", function()
    local text = lines(SessionText.of(detail({
      character = "Farmer-", startZone = false, net = -2500, netGph = -2400,
    }), settings()))

    assert.are.equal("Kezan session: Unknown, Farmer", text[1])
    assert.are.equal("Net gold: -25s", text[9])
    assert.are.equal("Net GPH: -24s", text[10])
  end)

  it("names the character as the caller reads it", function()
    local text = lines(SessionText.of(detail(), settings({ character = "Farmer Stone" })))

    assert.are.equal("Kezan session: Elwynn Forest, Farmer Stone", text[1])
  end)

  it("reads — for the costs of a session stored before they were counted", function()
    local old = detail()
    old.spent, old.consumedValue, old.net, old.netGph = nil, nil, nil, nil

    local text = lines(SessionText.of(old, settings()))

    assert.are.equal("Costs: —", text[8])
    assert.are.equal("Net gold: —", text[9])
    assert.are.equal("Net GPH: —", text[10])
  end)

  it("lists the top 5 items by name, with their value and how they were priced", function()
    local items = {
      {
        link = LOTUS, quantity = 1, itemValue = 300000, value = 300000,
        pricing = "ah", source = "auctionator", ageDays = 1,
      },
      { link = SILK, quantity = 20, itemValue = 400, value = 8000, pricing = "stale", source = "auctionator" },
    }
    for n = 1, 4 do
      local link = support.itemLink(1000 + n, "Item " .. n)
      table.insert(items, { link = link, quantity = 1, itemValue = 10, value = 10, pricing = "vendor" })
    end

    local text = lines(SessionText.of(detail({ items = items }), settings()))

    assert.are.same({
      "Top items:",
      "1. Black Lotus: 30g (Auctionator, 1d)",
      "2. Silk Cloth x20: 80s (Auctionator, stale)",
      "3. Item 1: 10c (Vendor)",
      "4. Item 2: 10c (Vendor)",
      "5. Item 3: 10c (Vendor)",
    }, { unpack(text, 11, 16) })
    assert.is_nil(SessionText.of(detail({ items = items }), settings()):find("Item 4", 1, true))
  end)

  it("says when no item was looted", function()
    local text = lines(SessionText.of(detail(), settings()))

    assert.are.equal("Top items: none", text[11])
  end)

  it("ends with the price source, AH cut and stale price setting", function()
    local use = lines(SessionText.of(detail(), settings()))
    local vendor = lines(SessionText.of(detail(),
      settings({ priceSource = "none", ahCut = 0, stalePrices = "vendor" })))

    assert.are.equal("Price settings now: Auctionator · AH cut 5% · stale prices used", use[#use])
    assert.are.equal("Price settings now: no price source · no AH cut · stale prices give way to the vendor value",
      vendor[#vendor])
  end)

  it("gives the session's note under its place, and when it was re-priced under its start", function()
    local text = lines(SessionText.of(detail({ note = "Golems and cloth", repricedAt = 9000 }), settings()))

    assert.are.same({
      "Kezan session: Elwynn Forest, Farmer-Realm",
      "Note: Golems and cloth",
      "Started at 100, active time 1:02:03",
      "Re-priced at 9000",
      "Raw gold: 1g 23s 45c",
    }, { unpack(text, 1, 5) })
  end)

  it("gives a raid night's pulls, cost per boss and each boss's cost after its figures", function()
    local raid = {
      instance = "Molten Core", pulls = 3, bossKills = 2, wipes = 1, deaths = 1, costPerBoss = 15000,
      encounters = {
        { name = "Lucifron", pulls = 2, kills = 1, cost = 20000 },
        { pulls = 1, kills = 1, cost = 500 },
      },
      betweenPulls = { cost = 9500 },
    }

    local text = lines(SessionText.of(detail({ raid = raid }), settings()))

    assert.are.same({
      "Net GPH: 8g 73s 60c",
      "Raid night: Molten Core · 3 pulls: 2 kills, 1 wipe · 1 death",
      "Cost per boss: 1g 50s",
      "Lucifron: 2 pulls (1 kill), 2g",
      "Unknown boss: 1 pull (1 kill), 5s",
      "Between pulls: 95s",
      "Top items: none",
    }, { unpack(text, 10, 16) })
  end)

  it("says when the session is still in progress", function()
    local current = detail({ current = true, state = "running" })
    current.key, current.stoppedAt = nil, nil

    local text = lines(SessionText.of(current, settings()))

    assert.are.equal("Kezan session (in progress): Elwynn Forest, Farmer-Realm", text[1])
    assert.are.equal("Raw gold: 1g 23s 45c", text[3])
  end)
end)

-- tracker:pricingCounts(), how many of the current session's looted items
-- were priced each way, for the frame's priced-by line.
describe("the current session's items by pricing", function()
  local function vendorItem(itemID, vendorValue)
    return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
  end

  it("is empty with no session", function()
    local tracker = support.newTracker()

    assert.are.same({}, tracker:pricingCounts())
  end)

  it("counts each item once, by how it is priced now", function()
    local mageweave = support.itemLink(4338, "Mageweave Cloth")
    local linen = support.itemLink(2589, "Linen Cloth")
    local priceSource = support.fakePriceSource({
      [SILK] = { copper = 400, ageDays = 1 },
      [mageweave] = { copper = 300, ageDays = 9 },
    })
    local tracker = support.newTracker({
      itemFacts = support.fakeItemFacts({
        [SILK] = vendorItem(4306, 37),
        [mageweave] = vendorItem(4338, 50),
        [linen] = vendorItem(2589, 13),
      }),
      priceSource = priceSource,
    })
    tracker:start()
    for _, link in ipairs({ SILK, SILK, mageweave, linen }) do
      tracker:chatLine("loot", "You receive loot: " .. link .. "x2")
    end

    assert.are.same({ ah = 1, stale = 1, vendor = 1, noPrice = 1 }, (tracker:pricingCounts()))

    priceSource.set(SILK, 400, 7)
    tracker:refresh()

    assert.are.same({ stale = 2, vendor = 1, noPrice = 1 }, (tracker:pricingCounts()))
  end)
end)

-- SessionText.reportLine(detail): /kz report's line for chat.
describe("a session in one line for chat", function()
  it("says where, how long, the total, net GPH and the top drop", function()
    assert.are.equal("Kezan: Elwynn Forest, 1h 3m active, total 9g, net GPH 8g, top drop [Black Lotus] 5g",
      SessionText.reportLine(detail({ topDropLink = LOTUS, topDropValue = 50123 })))
  end)

  it("goes by the note, and says so far of the current session", function()
    assert.are.equal("Kezan: herbs, 1h 3m active so far, total 9g, net GPH -24s, top drop [Silk Cloth] 10s",
      SessionText.reportLine(detail({ note = "herbs", current = true, netGph = -2400, topDropLink = SILK,
        topDropValue = 1000 })))
  end)

  it("leaves out what isn't known", function()
    local old = detail({ startZone = false, items = { { link = SILK, quantity = 1, value = 0 } }, topDropValue = 0 })
    old.netGph = nil
    assert.are.equal("Kezan: Unknown zone, 1h 3m active, total 9g, GPH 8g", SessionText.reportLine(old))
  end)

  it("fits a chat message, cutting the note between characters", function()
    local line = SessionText.reportLine(detail({ note = ("\240\159\146\176"):rep(60),
      topDropLink = support.itemLink(1, ("Long name "):rep(5)), topDropValue = 50000 }))
    assert.is_true(#line <= 255)
    assert.matches("^Kezan: \240\159\146\176.*\240\159\146\176, 1h 3m active, ", line)
  end)
end)
