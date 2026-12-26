local support = require("spec.support.tracker")

local MAIN = "Grimble-"
local ALT = "Fizzle-"
local TODAY = "2026-12-10"
local NOW = 1765400000

local PEACEBLOOM, SILK, DAGGER, HEARTHSTONE, GREY_FANG, BLADE = 2447, 4306, 2632, 6948, 3300, 15211

-- What the fake client knows of each item, by the item string the core
-- falls back on when it has no link.
local function facts()
  return support.fakeItemFacts({
    ["item:" .. PEACEBLOOM] = { itemID = PEACEBLOOM, quality = 1, vendorValue = 5 },
    ["item:" .. SILK] = { itemID = SILK, quality = 1, vendorValue = 150 },
    ["item:" .. DAGGER] = { itemID = DAGGER, quality = 2, vendorValue = 400, classID = 2 },
    ["item:" .. HEARTHSTONE] = { itemID = HEARTHSTONE, quality = 1, soulbound = true, vendorValue = 0 },
    ["item:" .. GREY_FANG] = { itemID = GREY_FANG, quality = 0, vendorValue = 30 },
    ["item:" .. BLADE] = { itemID = BLADE, quality = 2, vendorValue = 900, classID = 2 },
  })
end

local function prices()
  return support.fakePriceSource({
    ["item:" .. PEACEBLOOM] = { copper = 100, ageDays = 0 },
    ["item:" .. SILK] = { copper = 2000, ageDays = 0 },
    ["item:" .. DAGGER] = { copper = 50000, ageDays = 0 },
    ["item:" .. GREY_FANG] = { copper = 9999, ageDays = 0 },
    ["item:" .. BLADE] = { copper = 30000, ageDays = 0 },
  })
end

-- A net worth on `savedState`, with the value port the in-game layer
-- gives it: what the tracker counts an item held for, by the item's link or its item
-- string. Returns the net worth, its value port and the tracker.
local function newNetWorth(savedState)
  savedState = savedState or {}
  local tracker = support.newTracker({ itemFacts = facts(), priceSource = prices(), savedState = savedState })
  local ns = support.loadCore()
  local netWorth = ns.NetWorth.new({ savedState = savedState })
  local function itemValue(itemID, link, bound)
    link = link or ("item:" .. itemID)
    if not tracker.ports.itemFacts.lookup(link) then
      return nil
    end
    return tracker:heldValue(link, bound)
  end
  return netWorth, itemValue, tracker, ns.NetWorth
end

-- A holding from { { itemID, count, bound, link } ... }.
local function holding(NetWorth, stacks)
  local built = NetWorth.newHolding()
  for _, stack in ipairs(stacks) do
    NetWorth.addStack(built, stack[1], stack[2], stack[3], stack[4])
  end
  return built
end

local function byCharacter(report)
  local rows = {}
  for _, row in ipairs(report.characters) do
    rows[row.character] = row
  end
  return rows
end

describe("net worth", function()
  describe("valuing an inventory", function()
    it("values each item at its item value, rules and the AH cut included", function()
      local netWorth, itemValue, tracker, NetWorth = newNetWorth()
      tracker:setAhCut(5)
      tracker:setItemRule(SILK, { kind = "fixed", copper = 1234 })

      local valued = NetWorth.valueHolding(holding(NetWorth, {
        { PEACEBLOOM, 20 }, { SILK, 3 }, { GREY_FANG, 2 },
      }), itemValue)

      -- Peacebloom at its AH value less 5%, silk at its fixed price, the
      -- grey at its vendor value.
      assert.are.equal(20 * 95 + 3 * 1234 + 2 * 30, valued.value)
      assert.are.equal(0, valued.pending)
      assert.is_not_nil(netWorth)
    end)

    it("values soulbound items, and the units bound to the character, at their vendor value", function()
      local _, itemValue, _, NetWorth = newNetWorth()

      local valued = NetWorth.valueHolding(holding(NetWorth, {
        { HEARTHSTONE, 1, true },
        { DAGGER, 1, false }, { DAGGER, 1, true },
      }), itemValue)

      -- The hearthstone sells for nothing; of the two daggers, the one
      -- bound by equipping it takes its vendor value, the other its AH value.
      assert.are.equal(0 + 50000 + 400, valued.value)
    end)

    it("values each version of an item by its own link, bound or not", function()
      local _, _, _, NetWorth = newNetWorth()
      local owl = "|cff1eff00|Hitem:9794::::::771::60:::::::::|h[Bandit Cloak of the Owl]|h|r"
      local otherOwl = "|cff1eff00|Hitem:9794::::::771:55:60:::::::::|h[Bandit Cloak of the Owl]|h|r"
      local bear = "|cff1eff00|Hitem:9794::::::1179::60:::::::::|h[Bandit Cloak of the Bear]|h|r"
      local worth = { [owl] = 200, [bear] = 100 }
      local built = holding(NetWorth, {
        { 9794, 1, false, owl }, { 9794, 1, false, bear }, { 9794, 2, false, otherOwl }, { 9794, 1, true, bear },
        { 9794, 1 },
      })

      local valued = NetWorth.valueHolding(built, function(_, link, bound)
        return bound and 7 or worth[link]
      end)

      -- The one of no known link goes by the first.
      assert.are.equal(3 * 200 + 100 + 7 + 200, valued.value)
      assert.are.equal(1, #valued.items)
      assert.are.same({ 6, 1, 7 }, { valued.items[1].count, valued.items[1].bound, valued.items[1].boundValue })
      assert.are.same({ owl, bear }, { valued.items[1].versions[1].link, valued.items[1].versions[2].link })
    end)

    it("counts an item whose info has not arrived as pending, at 0", function()
      local _, itemValue, _, NetWorth = newNetWorth()

      local valued = NetWorth.valueHolding(holding(NetWorth, { { PEACEBLOOM, 2 }, { 99999, 5 } }), itemValue)

      assert.are.equal(200, valued.value)
      assert.are.equal(1, valued.pending)
    end)

    it("asks the value port once for each item, link and binding in a report", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      local asked = {}
      local function counted(itemID, link, bound)
        local key = ("%d|%s|%s"):format(itemID, tostring(link), tostring(bound))
        asked[key] = (asked[key] or 0) + 1
        return itemValue(itemID, link, bound)
      end
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 4 }, { DAGGER, 2, true } }), NOW)
      netWorth:seen(MAIN, "bank", holding(NetWorth, { { SILK, 6 }, { DAGGER, 1 } }), NOW)
      netWorth:seen(ALT, "bags", holding(NetWorth, { { SILK, 10 } }), NOW)

      local report = netWorth:report({
        known = { { character = MAIN, money = 0 }, { character = ALT, money = 0 } },
        itemValue = counted,
      })

      assert.are.same({
        [SILK .. "|nil|false"] = 1, [DAGGER .. "|nil|false"] = 1, [DAGGER .. "|nil|true"] = 1,
      }, asked)
      local rows = byCharacter(report)
      -- Silk at its AH value wherever it is; the bound daggers at their
      -- vendor value, the other at its AH value.
      assert.are.same({ 4 * 2000 + 2 * 400, 6 * 2000 + 50000 },
        { rows[MAIN].groups.bags.value, rows[MAIN].groups.bank.value })
      assert.are.equal(10 * 2000, rows[ALT].worth)
    end)

    it("ignores a stack with no item ID or no count", function()
      local _, _, _, NetWorth = newNetWorth()

      local built = holding(NetWorth, { { nil, 3 }, { PEACEBLOOM, 0 }, { SILK, 2 } })

      assert.are.same({ [SILK] = 2 }, built.items)
    end)
  end)

  describe("what Kezan sees itself", function()
    it("keeps nothing in KezanDB until it sees something", function()
      local savedState = {}
      local netWorth, itemValue = newNetWorth(savedState)

      netWorth:report({ known = {}, itemValue = itemValue })

      assert.is_nil(savedState.inventory)
      assert.is_nil(savedState.netWorth)
    end)

    it("keeps each group's item IDs and counts and when it was seen, replacing what it saw before", function()
      local savedState = {}
      local netWorth, _, _, NetWorth = newNetWorth(savedState)

      netWorth:seen(MAIN, "bags", holding(NetWorth, { { PEACEBLOOM, 20, false, "|Hitem:2447|h" } }), NOW - 60)
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 4 }, { DAGGER, 1, true } }), NOW)
      netWorth:seen(MAIN, "mail", holding(NetWorth, { { SILK, 1 } }), NOW)

      assert.are.same({
        bags = { items = { [SILK] = 4, [DAGGER] = 1 }, bound = { [DAGGER] = 1 }, seenAt = NOW },
      }, savedState.inventory.characters[MAIN])
    end)

    it("values the bags and the bank of a character with its gold, and says what it saw longest ago", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { PEACEBLOOM, 10 } }), NOW)
      netWorth:seen(MAIN, "bank", holding(NetWorth, { { SILK, 2 } }), NOW - 3 * 86400)

      local report = netWorth:report({
        known = { { character = MAIN, money = 50000, faction = "Horde", class = "MAGE", seenAt = NOW } },
        itemValue = itemValue,
      })

      local main = report.characters[1]
      assert.are.equal(1000, main.groups.bags.value)
      assert.are.equal(4000, main.groups.bank.value)
      assert.are.equal(50000 + 1000 + 4000, main.worth)
      assert.are.same({ group = "bank", seenAt = NOW - 3 * 86400 }, main.oldest)
      assert.is_nil(main.groups.mail)
      assert.is_false(report.hasMail)
    end)

    it("lists a character's items, the most valuable first", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { PEACEBLOOM, 10 }, { DAGGER, 1 } }), NOW)
      netWorth:seen(MAIN, "bank", holding(NetWorth, { { SILK, 2 } }), NOW)

      local items = netWorth:report({ known = {}, itemValue = itemValue }).characters[1].items

      assert.are.same({ DAGGER, SILK, PEACEBLOOM }, { items[1].itemID, items[2].itemID, items[3].itemID })
      assert.are.same({ "bags", "bank", "bags" }, { items[1].group, items[2].group, items[3].group })
      assert.are.equal(10, items[3].count)
    end)

    it("adds the account bank to the overall total, in no faction", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seenAccountBank(holding(NetWorth, { { SILK, 1 } }), NOW)

      local report = netWorth:report({
        known = { { character = MAIN, money = 100, faction = "Horde" } },
        itemValue = itemValue,
      })

      assert.are.same({ value = 2000, seenAt = NOW }, report.accountBank)
      assert.are.equal(2100, report.total.worth)
      assert.are.equal(100, report.factions[1].worth)
    end)
  end)

  describe("mail gold", function()
    it("reads the inbox mail by mail, and drops a read with a mail it couldn't read", function()
      local netWorth = newNetWorth()
      local silk = { name = "Silk Cloth", units = 3, buyout = 6000 }

      assert.is_true(netWorth:seenInbox(MAIN, { { copper = 6000, sale = silk }, nil, { copper = 300 } }, 3, NOW, true))
      assert.are.same({ { kind = "sold", name = "Silk Cloth", units = 3, buyout = 6000, at = NOW } },
        netWorth:mailSeen(MAIN))
      assert.are.same({ copper = 6300, seenAt = NOW, sales = { silk }, partial = true },
        netWorth.savedState.inventory.characters[MAIN].mailGold)

      assert.is_false(netWorth:seenInbox(MAIN, { { copper = 100 }, false }, 2, NOW + 60))
      assert.are.equal(6300, netWorth.savedState.inventory.characters[MAIN].mailGold.copper)

      assert.is_true(netWorth:seenInbox(MAIN, {}, 0, NOW + 120))
      assert.are.same({ copper = 0, seenAt = NOW + 120 }, netWorth.savedState.inventory.characters[MAIN].mailGold)
    end)

    it("takes a mail's gold off once until the inbox is read again", function()
      local netWorth = newNetWorth()
      local silk = { name = "Silk Cloth", units = 3, buyout = 6000 }
      netWorth:seenInbox(MAIN, { { copper = 6000, sale = silk }, { copper = 300 } }, 2, NOW)

      assert.is_true(netWorth:inboxTaken(MAIN, 1, 6000, silk))
      assert.is_false(netWorth:inboxTaken(MAIN, 1, 6000, silk))
      assert.are.same({}, netWorth:mailSeen(MAIN))
      assert.is_false(netWorth:inboxTaken(MAIN, 2, 0))
      assert.is_true(netWorth:inboxTaken(MAIN, 2, 300))
      assert.are.equal(0, netWorth.savedState.inventory.characters[MAIN].mailGold.copper)

      netWorth:seenInbox(MAIN, { { copper = 500 } }, 1, NOW + 60)
      assert.is_true(netWorth:inboxTaken(MAIN, 1, 200))
      assert.are.equal(300, netWorth.savedState.inventory.characters[MAIN].mailGold.copper)
    end)

    it("counts the gold the inbox held when Kezan last saw it, as the oldest data where it is", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 1 } }), NOW)
      netWorth:seenMailGold(MAIN, 50000, NOW - 86400)

      local report = netWorth:report({
        known = { { character = MAIN, money = 100, seenAt = NOW } }, itemValue = itemValue,
      })

      local main = report.characters[1]
      assert.are.same({ value = 50000, seenAt = NOW - 86400, partial = false }, main.mailGold)
      assert.are.equal(100 + 2000 + 50000, main.worth)
      assert.are.equal(100, main.money)
      assert.is_true(report.hasMail)
      assert.are.same({ group = "mailGold", seenAt = NOW - 86400 }, main.oldest)
    end)

    it("leaves out an inbox seen empty, and ignores an amount that isn't whole copper", function()
      local netWorth, itemValue = newNetWorth()
      netWorth:seenMailGold(MAIN, 0, NOW)
      netWorth:seenMailGold(ALT, 70, NOW)
      netWorth:seenMailGold(ALT, 1.5, NOW)
      netWorth:seenMailGold(ALT, -5, NOW)

      local report = netWorth:report({
        known = { { character = MAIN, money = 100 }, { character = ALT, money = 1 } }, itemValue = itemValue,
      })

      local rows = byCharacter(report)
      assert.is_nil(rows[MAIN].mailGold)
      assert.are.equal(70, rows[ALT].mailGold.value)
      assert.are.equal(71, rows[ALT].worth)
    end)

    it("drops by a take, keeps the units whose sale money it holds, and totals per faction and overall", function()
      local netWorth, itemValue = newNetWorth()
      local silk = { name = "Silk Cloth", units = 3, buyout = 6000 }
      local single = { name = "Silk Cloth", units = 1, bid = 2000 }
      netWorth:seenMailGold(MAIN, 9000, NOW, { silk, { name = 7 }, single }, true)

      assert.are.same({ 3, 1 }, { netWorth:mailSeen(MAIN)[1].units, netWorth:mailSeen(MAIN)[2].units })
      netWorth:mailSeen(MAIN)[1].units = 99
      netWorth:mailGoldTaken(MAIN, 6000, { name = "Silk Cloth", units = 3, buyout = 9999 })
      assert.are.equal(2, #netWorth:mailSeen(MAIN))
      netWorth:mailGoldTaken(MAIN, 1000, { name = "Silk Cloth", units = 3, buyout = 6000 })
      assert.are.same({ { kind = "sold", name = "Silk Cloth", units = 1, bid = 2000, at = NOW } },
        netWorth:mailSeen(MAIN))
      netWorth:mailGoldTaken(MAIN, 9999, { name = "Silk Cloth", units = 1, bid = 2000 })
      assert.are.same({}, netWorth:mailSeen(MAIN))
      netWorth:mailGoldTaken(ALT, 100)
      netWorth:seenMailGold(ALT, 300, NOW)

      local report = netWorth:report({
        known = {
          { character = MAIN, money = 1, faction = "Horde" }, { character = ALT, money = 1, faction = "Horde" },
        },
        itemValue = itemValue,
      })

      local rows = byCharacter(report)
      assert.is_nil(rows[MAIN].mailGold)
      assert.are.same({ value = 300, seenAt = NOW, partial = false }, rows[ALT].mailGold)
      assert.are.same({ 300, 300 }, { report.total.mailGold, report.factions[1].mailGold })
    end)

    it("keeps the auctions that came back in the inbox beside its gold", function()
      local netWorth = newNetWorth()
      local back = { kind = "expired", itemID = SILK, name = "Silk Cloth", units = 20 }
      netWorth:seenInbox(MAIN, { { returned = back }, { copper = 300 } }, 2, NOW)

      local seen = netWorth:mailSeen(MAIN)
      assert.are.same({ { kind = "expired", itemID = SILK, name = "Silk Cloth", units = 20, at = NOW } }, seen)
      seen[1].units = 99
      assert.are.equal(20, netWorth:mailSeen(MAIN)[1].units)
      assert.are.equal(300, netWorth.savedState.inventory.characters[MAIN].mailGold.copper)
      netWorth:seenInbox(MAIN, {}, 0, NOW + 60)
      assert.are.same({}, netWorth:mailSeen(MAIN))
      assert.are.same({}, netWorth:mailSeen(ALT))
    end)

    it("adds the listings up as a holding, or none", function()
      local _, _, _, NetWorth = newNetWorth()
      local holdingOf = NetWorth.listingsHolding({
        { itemID = SILK, quantity = 20, link = "item:" .. SILK },
        { itemID = SILK, quantity = 4 },
        { itemID = DAGGER, quantity = 1 },
      })

      assert.are.same({ [SILK] = 24, [DAGGER] = 1 }, holdingOf.items)
      assert.are.equal("item:" .. SILK, holdingOf.links[SILK])
      assert.is_nil(NetWorth.listingsHolding({}))
    end)

    it("says when the inbox showed only some of its mails", function()
      local netWorth, itemValue = newNetWorth()
      netWorth:seenMailGold(MAIN, 500, NOW, nil, true)

      local report = netWorth:report({ known = { { character = MAIN, money = 1 } }, itemValue = itemValue })

      assert.is_true(report.characters[1].mailGold.partial)
    end)

    it("counts as gold in a snapshot, so that taking it moves nothing between gold and goods", function()
      local savedState = {}
      local netWorth, itemValue = newNetWorth(savedState)
      netWorth:seenMailGold(MAIN, 5000, NOW)
      local before = netWorth:report({ known = { { character = MAIN, money = 100 } }, itemValue = itemValue })
      netWorth:keepSnapshots(before, "2026-12-03")
      assert.are.equal(5100, savedState.netWorthDetail[MAIN]["2026-12-03"].gold)

      netWorth:seenMailGold(MAIN, 0, NOW + 60)
      local after = netWorth:report({
        known = { { character = MAIN, money = 5100 } }, itemValue = itemValue, today = TODAY,
      })

      assert.are.equal(0, after.characters[1].change[7])
      assert.are.same({ gold = 0, goods = 0, priceMoves = 0, newGoods = 0 }, after.characters[1].split[7])
    end)
  end)

  describe("with Syndicator", function()
    it("takes Syndicator's groups over Kezan's own for a character it knows, group by group", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seen(ALT, "bags", holding(NetWorth, { { PEACEBLOOM, 99 } }), NOW - 86400)
      netWorth:seen(ALT, "bank", holding(NetWorth, { { SILK, 1 } }), NOW - 5 * 86400)

      local report = netWorth:report({
        known = { { character = ALT, money = 700, faction = "Alliance", seenAt = NOW - 86400 } },
        syndicator = { {
          name = "Fizzle-PvP", money = 900, faction = "Alliance",
          bags = holding(NetWorth, { { PEACEBLOOM, 3 } }),
          mail = holding(NetWorth, { { DAGGER, 1 } }),
        } },
        itemValue = itemValue,
      })

      local alt = byCharacter(report)[ALT]
      assert.are.equal(1, #report.characters)
      -- Bags and mail from Syndicator; the bank Syndicator has not seen
      -- stays Kezan's; the gold the ledger noted stands.
      assert.are.same({ value = 300, fromSyndicator = true }, alt.groups.bags)
      assert.are.same({ value = 2000, seenAt = NOW - 5 * 86400, fromSyndicator = false }, alt.groups.bank)
      assert.are.equal(50000, alt.groups.mail.value)
      assert.are.equal(700, alt.money)
      assert.is_true(alt.fromSyndicator)
      assert.is_true(report.hasMail)
      assert.are.same({ group = "bank", seenAt = NOW - 5 * 86400 }, alt.oldest)
    end)

    it("covers the characters Kezan never saw with Syndicator's gold and faction", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()

      local report = netWorth:report({
        known = { { character = MAIN, money = 100, faction = "Horde", seenAt = NOW } },
        syndicator = { {
          name = "Banky-PvP", money = 5000, faction = "Horde", class = "WARRIOR",
          bank = holding(NetWorth, { { SILK, 1 } }),
        } },
        itemValue = itemValue,
      })

      local banky = byCharacter(report)["Banky-PvP"]
      assert.are.equal(5000, banky.money)
      assert.are.equal("WARRIOR", banky.class)
      assert.are.equal(7000, banky.worth)
      assert.is_nil(banky.oldest)
      assert.are.same({ "Horde", 5100, 7100, 2 }, {
        report.factions[1].faction, report.factions[1].money, report.factions[1].worth, report.factions[1].characters,
      })
      assert.are.equal(1, #report.factions)
    end)

    it("covers the characters Syndicator doesn't know with what Kezan last saw", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { PEACEBLOOM, 1 } }), NOW)

      local report = netWorth:report({
        known = { { character = MAIN, money = 0, seenAt = NOW } },
        syndicator = { { name = "Other-PvP", money = 0 } },
        itemValue = itemValue,
      })

      assert.are.same({ value = 100, seenAt = NOW, fromSyndicator = false }, byCharacter(report)[MAIN].groups.bags)
    end)

    it("matches a character by its full key, else by a name only one of Kezan's characters has", function()
      local _, _, _, NetWorth = newNetWorth()
      local keys = { "Fizzle-", "Grimble-Old", "Grimble-New", "Grimble-Zed", "Zap-PvP" }

      assert.are.equal("Zap-PvP", NetWorth.matchCharacter(keys, "Zap-PvP"))
      assert.are.equal("Grimble-Zed", NetWorth.matchCharacter(keys, "Grimble-Zed"))
      assert.are.equal("Fizzle-", NetWorth.matchCharacter(keys, "Fizzle-PvP"))
      assert.is_nil(NetWorth.matchCharacter(keys, "Grimble-PvP"))
      assert.is_nil(NetWorth.matchCharacter(keys, "Nobody-PvP"))
    end)

    it("matches Syndicator's full names to the keys Kezan gave them", function()
      local _, _, _, NetWorth = newNetWorth()
      local keys = { "Grim-", "Grim Vale-", "Zap-" }
      local fullNames = { ["Grim Stone"] = "Grim-", ["Grim Vale"] = "Grim Vale-" }

      assert.are.equal("Grim-", NetWorth.matchCharacter(keys, "Grim Stone-PvE", fullNames))
      assert.are.equal("Grim Vale-", NetWorth.matchCharacter(keys, "Grim Vale-PvE", fullNames))
      -- Another of the first name, whose key has a full name already.
      assert.is_nil(NetWorth.matchCharacter(keys, "Grim Reed-PvE", fullNames))
      -- A character not played since its full name began to be kept.
      local key, rule = NetWorth.matchCharacter(keys, "Zap Reed-PvE", fullNames)
      assert.are.same({ "Zap-", "firstName" }, { key, rule })
    end)

    it("counts a character once though Syndicator knows it by its full name", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      local function worthOf(records, class)
        local report = netWorth:report({
          known = { { character = ALT, money = 1, class = class } }, syndicator = records, itemValue = itemValue,
        })
        return #report.characters, report.total.worth
      end
      local bags = holding(NetWorth, { { PEACEBLOOM, 1 } })
      local one = { name = "Fizzle Reed-PvE", class = "MAGE", money = 2, bags = bags }

      assert.are.same({ 1, 101 }, { worthOf({ one }, "MAGE") })
      assert.are.same({ 1, 101 }, { worthOf({ one }) })
      -- By first name alone, another class or two records say nothing.
      assert.are.same({ 2, 103 }, { worthOf({ one }, "ROGUE") })
      assert.are.same({ 3, 106 }, { worthOf({ one, { name = "Fizzle Vale-PvE", class = "MAGE", money = 3 } }, "MAGE") })
    end)

    it("keeps a second Syndicator character matched to the same one apart", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()

      local report = netWorth:report({
        known = { { character = ALT, money = 1 } },
        syndicator = {
          { name = "Fizzle-PvP", money = 3 },
          { name = "Fizzle-PvE", money = 2, bags = holding(NetWorth, { { PEACEBLOOM, 1 } }) },
        },
        itemValue = itemValue,
      })

      local rows = byCharacter(report)
      assert.are.equal(2, #report.characters)
      assert.are.equal(100, rows[ALT].groups.bags.value)
      assert.are.equal(3, rows["Fizzle-PvP"].money)
    end)

    it("gives a renamed character's key to no other, in whatever order the records come", function()
      -- Iris Blue became Iris Green and kept her key; another took her old
      -- name since. Zap has no full name yet.
      local netWorth, _, _, NetWorth = newNetWorth()
      local keys = { "Iris Blue-", "Iris-", "Zap-", "Zed-Old" }
      local fullNames = { ["Iris Green"] = "Iris Blue-", ["Iris Stone"] = "Iris-", ["Zoe-Old"] = "Zed-Old" }
      local known = {}
      for index, key in ipairs(keys) do
        known[index] = { character = key, money = 0 }
      end
      local records = {}
      for index, name in ipairs({ "Iris Green-PvE", "Iris Blue-PvE", "Iris Stone-PvE", "Iris Reed-PvE", "Zap Reed-PvE",
        "Zed-Old", "Zoe-Old", "Zoe-PvE" }) do
        records[index] = { name = name, money = 1, bags = holding(NetWorth, { { PEACEBLOOM, 10 ^ (index - 1) } }) }
      end
      local expected = {
        ["Iris Blue-"] = 1, ["Iris Blue-PvE"] = 10, ["Iris-"] = 100, ["Iris Reed-PvE"] = 1000, ["Zap-"] = 10000,
        ["Zed-Old (Syndicator)"] = 100000, ["Zed-Old"] = 1000000, ["Zoe-PvE"] = 10000000,
      }
      math.randomseed(20)
      for _ = 1, 200 do
        for index = #records, 2, -1 do
          local other = math.random(index)
          records[index], records[other] = records[other], records[index]
        end
        local report = netWorth:report({
          known = known, syndicator = records, fullNames = fullNames, itemValue = function()
            return 1
          end,
        })
        local units = {}
        for _, entry in ipairs(report.characters) do
          units[entry.character] = entry.groups.bags.value
        end
        assert.are.same(expected, units)
      end
    end)
  end)

  describe("characters left out", function()
    it("leaves out a character left out, with the Syndicator data matched to it, and keeps no snapshot", function()
      local savedState = {}
      local netWorth, itemValue, _, NetWorth = newNetWorth(savedState)
      netWorth:seen(ALT, "bags", holding(NetWorth, { { PEACEBLOOM, 10 } }), NOW)

      local report = netWorth:report({
        known = {
          { character = MAIN, money = 100, faction = "Horde", seenAt = NOW },
          { character = ALT, money = 700, faction = "Horde", class = "MAGE", seenAt = NOW, leftOut = true },
        },
        syndicator = { { name = "Fizzle-PvP", money = 900, faction = "Horde", mail = holding(NetWorth, {
          { DAGGER, 1 },
        }) } },
        itemValue = itemValue,
        today = TODAY,
      })

      assert.are.equal(1, #report.characters)
      assert.are.equal(MAIN, report.characters[1].character)
      assert.are.equal(100, report.total.worth)
      assert.are.equal(1, report.total.characters)
      assert.are.equal(1, report.factions[1].characters)
      assert.is_false(report.hasMail)
      assert.are.same({ { character = ALT, class = "MAGE" } }, report.leftOut)
      assert.are.equal(1, netWorth:keepSnapshots(report, TODAY))
      assert.is_nil(savedState.netWorth[ALT])
    end)

    it("counts a character Kezan knows whose Syndicator name was left out before Kezan saw it played", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()

      local report = netWorth:report({
        known = { { character = ALT, money = 700, faction = "Horde", seenAt = NOW } },
        syndicator = {
          { name = "Fizzle-PvP", money = 900, faction = "Horde", bags = holding(NetWorth, { { PEACEBLOOM, 3 } }) },
        },
        leftOut = { ["Fizzle-PvP"] = true },
        itemValue = itemValue,
      })

      assert.are.equal(1, #report.characters)
      assert.are.equal(ALT, report.characters[1].character)
      assert.are.equal(1000, report.total.worth)
      assert.are.same({}, report.leftOut)
    end)

    it("leaves out a character only Syndicator knows, by Syndicator's name for it", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()

      local report = netWorth:report({
        known = { { character = MAIN, money = 100, faction = "Horde", seenAt = NOW } },
        syndicator = {
          { name = "Banky-PvP", money = 5000, faction = "Horde", bank = holding(NetWorth, { { SILK, 1 } }) },
          { name = "Zappo-PvP", money = 300, faction = "Horde", class = "ROGUE" },
        },
        leftOut = { ["Banky-PvP"] = true },
        itemValue = itemValue,
      })

      assert.are.same({ "Zappo-PvP", MAIN }, { report.characters[1].character, report.characters[2].character })
      assert.are.equal(400, report.total.worth)
      assert.are.same({ { character = "Banky-PvP" } }, report.leftOut)
    end)
  end)

  describe("listings", function()
    it("has no listings without the sales store", function()
      local netWorth, itemValue = newNetWorth()

      local report = netWorth:report({ known = { { character = MAIN, money = 0 } }, itemValue = itemValue })

      assert.is_false(report.hasListings)
      assert.is_nil(report.characters[1].groups.listings)
    end)

    it("has no listings when no character has one up", function()
      local netWorth, itemValue = newNetWorth()

      local report = netWorth:report({
        known = { { character = MAIN, money = 0 } },
        listings = function()
          return nil
        end,
        itemValue = itemValue,
      })

      assert.is_false(report.hasListings)
    end)

    it("adds each character's open listings from the sales store", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()

      local report = netWorth:report({
        known = { { character = MAIN, money = 0 }, { character = ALT, money = 0 } },
        listings = function(character)
          if character == MAIN then
            return holding(NetWorth, { { SILK, 5 } })
          end
          return nil
        end,
        itemValue = itemValue,
      })

      local rows = byCharacter(report)
      assert.is_true(report.hasListings)
      assert.are.equal(10000, rows[MAIN].groups.listings.value)
      assert.are.equal(10000, rows[MAIN].worth)
      assert.is_nil(rows[ALT].groups.listings)
    end)
  end)

  describe("totals", function()
    it("totals gold and net worth per faction and overall, a character of unknown faction in none", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 1 } }), NOW)
      netWorth:seen(ALT, "bags", holding(NetWorth, { { PEACEBLOOM, 10 } }), NOW)

      local report = netWorth:report({
        known = {
          { character = MAIN, money = 100, faction = "Horde" },
          { character = ALT, money = 200, faction = "Alliance" },
          { character = "Mystery-", money = 300 },
        },
        itemValue = itemValue,
      })

      assert.are.same({
        { faction = "Alliance", money = 200, mailGold = 0, worth = 1200, characters = 1, change = {}, split = {},
          counted = {}, loading = {}, notes = {} },
        { faction = "Horde", money = 100, mailGold = 0, worth = 2100, characters = 1, change = {}, split = {},
          counted = {}, loading = {}, notes = {} },
      }, report.factions)
      assert.are.same({ money = 600, mailGold = 0, worth = 3600, characters = 3, change = {}, split = {}, counted = {},
        loading = {}, notes = {} }, report.total)
      assert.are.same({ MAIN, ALT, "Mystery-" }, {
        report.characters[1].character, report.characters[2].character, report.characters[3].character,
      })
    end)
  end)

  describe("snapshots", function()
    it("counts days across months and leap years", function()
      local _, _, _, NetWorth = newNetWorth()

      assert.are.equal(0, NetWorth.dayNumber("1970-01-01"))
      assert.are.equal(10, NetWorth.dayNumber("2026-12-10") - NetWorth.dayNumber("2026-11-30"))
      assert.are.equal(2, NetWorth.dayNumber("2024-03-01") - NetWorth.dayNumber("2024-02-28"))
      assert.are.equal(365, NetWorth.dayNumber("2027-01-01") - NetWorth.dayNumber("2026-01-01"))
    end)

    it("keeps one snapshot per character a day, the first of the day", function()
      local savedState = {}
      local netWorth = newNetWorth(savedState)

      assert.is_true(netWorth:snapshot(MAIN, TODAY, 1000, 400, {}))
      assert.is_false(netWorth:snapshot(MAIN, TODAY, 5000, 5000, {}))
      assert.is_true(netWorth:snapshot(ALT, TODAY, 70, 70, {}))

      -- The net worth by day as 0.4.0 keeps and reads it, the rest apart.
      assert.are.same({ [MAIN] = { [TODAY] = 1000 }, [ALT] = { [TODAY] = 70 } }, savedState.netWorth)
      assert.are.same({
        [MAIN] = { [TODAY] = { gold = 400, items = {} } },
        [ALT] = { [TODAY] = { gold = 70, items = {} } },
      }, savedState.netWorthDetail)
    end)

    it("splits a snapshot an early 0.5.0 build kept whole, so that 0.4.0 reads it again", function()
      local items = { [SILK] = { count = 1, value = 2000 } }
      local savedState = { netWorth = { [MAIN] = {
        ["2026-12-03"] = { worth = 2100, gold = 100, items = items },
        ["2026-12-04"] = 2200,
        ["2026-12-05"] = { gold = 5 },
      } } }
      local netWorth = newNetWorth(savedState)

      assert.are.equal(2400 - 2100, netWorth:change(MAIN, TODAY, 2400, 7))
      netWorth:prune(TODAY)

      assert.are.same({ [MAIN] = { ["2026-12-03"] = 2100, ["2026-12-04"] = 2200 } }, savedState.netWorth)
      assert.are.same({ [MAIN] = { ["2026-12-03"] = { gold = 100, items = items } } }, savedState.netWorthDetail)
      assert.are.same({ worth = 2100, gold = 100, items = items, day = "2026-12-03" },
        netWorth:baseSnapshot(MAIN, TODAY, 7))
    end)

    it("keeps a day's snapshot over one in the old shape", function()
      local savedState = { netWorth = { [MAIN] = { [TODAY] = 1000 } } }
      local netWorth = newNetWorth(savedState)

      assert.is_false(netWorth:snapshot(MAIN, TODAY, 5000, 5000, {}))

      assert.are.equal(1000, savedState.netWorth[MAIN][TODAY])
    end)

    it("keeps a report's snapshots, leaving out a character whose items are still loading", function()
      local savedState = {}
      local netWorth, itemValue, _, NetWorth = newNetWorth(savedState)
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 1 } }), NOW)
      netWorth:seen(ALT, "bags", holding(NetWorth, { { 99999, 1 } }), NOW)
      local report = netWorth:report({
        known = { { character = MAIN, money = 5 }, { character = ALT, money = 7 } },
        itemValue = itemValue,
      })

      assert.are.equal(1, netWorth:keepSnapshots(report, TODAY))
      assert.are.equal(0, netWorth:keepSnapshots(report, TODAY))

      assert.are.same({ [MAIN] = { [TODAY] = 2005 } }, savedState.netWorth)
      assert.are.same({
        [MAIN] = { [TODAY] = {
          gold = 5, items = { [SILK] = { count = 1, value = 2000 } }, groups = { bags = 2000 },
        } },
      }, savedState.netWorthDetail)
    end)

    it("keeps an item with a price to check at the value it is given meanwhile, and marks it", function()
      local savedState = {}
      local netWorth, itemValue, tracker, NetWorth = newNetWorth(savedState)
      tracker.priceSources.auctionator = support.fakePriceSource({
        ["item:" .. SILK] = { copper = 100000000, ageDays = 0 },
      })
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 2 } }), NOW)
      netWorth:seen(MAIN, "bank", holding(NetWorth, { { SILK, 1 } }), NOW)
      local function report()
        return netWorth:report({ known = { { character = MAIN, money = 5 } }, itemValue = itemValue })
      end
      local first = report()
      netWorth:keepSnapshots(first, TODAY)

      local vendorValue = 150
      assert.are.same({ true, true }, { first.characters[1].items[1].doubt, first.characters[1].items[2].doubt })
      assert.are.equal(5 + 3 * vendorValue, first.total.worth)
      assert.are.same({ [TODAY] = 5 + 3 * vendorValue }, savedState.netWorth[MAIN])

      tracker:acceptPrice(SILK, 100000000)
      local second = report()
      assert.is_nil(second.characters[1].items[1].doubt)
      assert.are.equal(5 + 3 * 100000000, second.total.worth)
    end)

    it("keeps each item of a snapshot once, its units and value added up across its groups", function()
      local savedState = {}
      local netWorth, itemValue, _, NetWorth = newNetWorth(savedState)
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { SILK, 2 }, { DAGGER, 1, true } }), NOW)
      netWorth:seen(MAIN, "bank", holding(NetWorth, { { SILK, 3 }, { DAGGER, 1 } }), NOW)
      local report = netWorth:report({
        known = { { character = MAIN, money = 70 } },
        listings = function() return holding(NetWorth, { { SILK, 1 } }) end,
        itemValue = itemValue,
      })

      netWorth:keepSnapshots(report, TODAY)

      -- One dagger bound at its vendor value, the other at its AH value.
      assert.are.equal(70 + 6 * 2000 + 400 + 50000, savedState.netWorth[MAIN][TODAY])
      assert.are.same({
        gold = 70,
        items = { [SILK] = { count = 6, value = 6 * 2000 },
          [DAGGER] = { count = 2, value = 400 + 50000, bound = 1, boundValue = 400 } },
        groups = { bags = 4400, bank = 56000, listings = 2000 },
      }, savedState.netWorthDetail[MAIN][TODAY])
    end)

    it("gives the change over 7 and 30 days from the latest snapshot on or before each, over missing days", function()
      local netWorth = newNetWorth()
      netWorth:snapshot(MAIN, "2026-11-05", 1000, 0, {}) -- 35 days ago
      netWorth:snapshot(MAIN, "2026-11-25", 4000, 0, {}) -- 15 days ago, too old for 7 days
      netWorth:snapshot(MAIN, "2026-12-01", 6000, 0, {}) -- 9 days ago
      netWorth:snapshot(MAIN, "2026-12-08", 9000, 0, {}) -- 2 days ago

      assert.are.equal(10000 - 6000, netWorth:change(MAIN, TODAY, 10000, 7))
      assert.are.equal(10000 - 1000, netWorth:change(MAIN, TODAY, 10000, 30))
    end)

    it("gives no change when no snapshot is old enough, or the only one is too old", function()
      local netWorth = newNetWorth()
      netWorth:snapshot(MAIN, "2026-12-08", 9000, 0, {})
      netWorth:snapshot(ALT, "2026-11-20", 9000, 0, {}) -- 20 days ago: more than twice 7

      assert.is_nil(netWorth:change(MAIN, TODAY, 10000, 7))
      assert.is_nil(netWorth:change(ALT, TODAY, 10000, 7))
      assert.is_nil(netWorth:change(ALT, TODAY, 10000, 30))
      assert.is_nil(netWorth:change("Nobody-", TODAY, 10000, 7))
    end)

    it("puts each character's change in the report", function()
      local netWorth, itemValue = newNetWorth()
      netWorth:snapshot(MAIN, "2026-12-03", 400, 400, {})

      local report = netWorth:report({
        known = { { character = MAIN, money = 1000 } }, itemValue = itemValue, today = TODAY,
      })

      assert.are.equal(600, report.characters[1].change[7])
      assert.is_nil(report.characters[1].change[30])
    end)

    it("drops snapshots more than 90 days old", function()
      local savedState = {}
      local netWorth = newNetWorth(savedState)
      netWorth:snapshot(MAIN, "2026-09-10", 1, 1, {}) -- 91 days before
      netWorth:snapshot(MAIN, "2026-09-11", 2, 2) -- 90 days before
      netWorth:snapshot(ALT, "2026-01-01", 3, 3, {})

      netWorth:prune(TODAY)

      assert.are.same({ [MAIN] = { ["2026-09-11"] = 2 } }, savedState.netWorth)
      assert.are.same({ [MAIN] = { ["2026-09-11"] = { gold = 2 } } }, savedState.netWorthDetail)
    end)

    it("drops none while the clock can't be trusted, so that one login a year ahead loses nothing", function()
      local sure = false
      local savedState = { netWorth = { [MAIN] = { ["2025-12-09"] = 1, ["2025-12-10"] = { worth = 2 } } } }
      local netWorth = support.loadCore().NetWorth.new({ savedState = savedState, mayPrune = function()
        return sure
      end })

      netWorth:prune(TODAY)
      assert.are.same({ [MAIN] = { ["2025-12-09"] = 1, ["2025-12-10"] = 2 } }, savedState.netWorth)

      sure = true
      netWorth:prune(TODAY)
      assert.are.same({}, savedState.netWorth)
    end)

    it("drops the items of snapshots more than 31 days old, keeping their net worth and gold", function()
      local savedState = {}
      local netWorth = newNetWorth(savedState)
      local items = { [SILK] = { count = 1, value = 2000 } }
      netWorth:snapshot(MAIN, "2026-11-08", 2100, 100, items) -- 32 days before
      netWorth:snapshot(MAIN, "2026-11-09", 2200, 200, items) -- 31 days before

      netWorth:prune(TODAY)

      assert.are.same({ ["2026-11-08"] = 2100, ["2026-11-09"] = 2200 }, savedState.netWorth[MAIN])
      assert.are.same({
        ["2026-11-08"] = { gold = 100 },
        ["2026-11-09"] = { gold = 200, items = { [SILK] = { count = 1, value = 2000 } } },
      }, savedState.netWorthDetail[MAIN])
    end)

    it("prunes snapshots in the old shape by age alone", function()
      local savedState = { netWorth = { [MAIN] = { ["2026-09-10"] = 1, ["2026-11-01"] = 2 } } }
      local netWorth = newNetWorth(savedState)

      netWorth:prune(TODAY)

      assert.are.same({ [MAIN] = { ["2026-11-01"] = 2 } }, savedState.netWorth)
    end)

    it("prunes when it keeps a report's snapshots", function()
      local savedState = {}
      local netWorth, itemValue = newNetWorth(savedState)
      netWorth:snapshot(ALT, "2026-01-01", 3, 3, {})
      local report = netWorth:report({ known = { { character = MAIN, money = 5 } }, itemValue = itemValue })

      netWorth:keepSnapshots(report, TODAY)

      assert.are.same({ [MAIN] = { [TODAY] = 5 } }, savedState.netWorth)
      assert.are.same({ [MAIN] = { [TODAY] = { gold = 5, items = {}, groups = {} } } }, savedState.netWorthDetail)
    end)
  end)

  describe("the change split", function()
    local WEEK_AGO = "2026-12-03"

    -- The report's row of MAIN today, with `money` and its bags as
    -- `stacks`, as holding() takes them.
    local function mainToday(netWorth, itemValue, NetWorth, money, stacks)
      netWorth:seen(MAIN, "bags", holding(NetWorth, stacks), NOW)
      return netWorth:report({
        known = { { character = MAIN, money = money } }, itemValue = itemValue, today = TODAY,
      }).characters[1]
    end

    it("puts the whole change in gold when only the gold changed", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:snapshot(MAIN, WEEK_AGO, 1000 + 2000, 1000, { [SILK] = { count = 1, value = 2000 } })

      local main = mainToday(netWorth, itemValue, NetWorth, 15000, { { SILK, 1 } })

      assert.are.equal(14000, main.change[7])
      assert.are.same({ gold = 14000, goods = 0, priceMoves = 0, newGoods = 0 }, main.split[7])
    end)

    it("counts goods bought as new goods, the gold paid as gold", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:snapshot(MAIN, WEEK_AGO, 60000, 60000, {})

      local main = mainToday(netWorth, itemValue, NetWorth, 5000, { { DAGGER, 1 } })

      assert.are.equal(-5000, main.change[7])
      assert.are.same({ gold = -55000, goods = 50000, priceMoves = 0, newGoods = 50000 }, main.split[7])
    end)

    it("counts a change of an item's value as a price move", function()
      local netWorth, itemValue, tracker, NetWorth = newNetWorth()
      netWorth:snapshot(MAIN, WEEK_AGO, 500 + 20 * 100, 500, { [PEACEBLOOM] = { count = 20, value = 20 * 100 } })
      tracker:setItemRule(PEACEBLOOM, { kind = "fixed", copper = 70 })

      local main = mainToday(netWorth, itemValue, NetWorth, 500, { { PEACEBLOOM, 20 } })

      assert.are.equal(-600, main.change[7])
      assert.are.same({ gold = 0, goods = -600, priceMoves = -600, newGoods = 0 }, main.split[7])
    end)

    it("counts items sold off as goods lost, their price as gold", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:snapshot(MAIN, WEEK_AGO, 100 + 3 * 2000, 100, { [SILK] = { count = 3, value = 3 * 2000 } })

      local main = mainToday(netWorth, itemValue, NetWorth, 100 + 5700, {})

      assert.are.equal(-300, main.change[7])
      assert.are.same({ gold = 5700, goods = -6000, priceMoves = 0, newGoods = -6000 }, main.split[7])
    end)

    it("takes the price move on the units held then, the rest of the goods as new", function()
      local netWorth, itemValue, tracker, NetWorth = newNetWorth()
      -- 20 Peacebloom at 100 then; 5 left now, at 70.
      netWorth:snapshot(MAIN, WEEK_AGO, 20 * 100, 0, { [PEACEBLOOM] = { count = 20, value = 20 * 100 } })
      tracker:setItemRule(PEACEBLOOM, { kind = "fixed", copper = 70 })

      local main = mainToday(netWorth, itemValue, NetWorth, 1000, { { PEACEBLOOM, 5 } })

      assert.are.same({ gold = 1000, goods = 350 - 2000, priceMoves = 20 * (70 - 100), newGoods = (5 - 20) * 70 },
        main.split[7])
    end)

    it("rounds a price move to whole copper, from each item's value per unit", function()
      local _, _, _, NetWorth = newNetWorth()

      local change, split = NetWorth.splitChange(
        { worth = 100, gold = 0, items = { [SILK] = { count = 3, value = 100 } } },
        { worth = 250, gold = 0, items = { [SILK] = { count = 2, value = 125 } } })

      -- 3 units then, from 33.3c to 62.5c each.
      assert.are.equal(150, change)
      assert.are.same({ gold = 0, goods = 150, priceMoves = 88, newGoods = 62 }, split)
    end)

    it("counts no price move when bound and unbound units of an item mix but no value changed", function()
      local _, _, _, NetWorth = newNetWorth()

      -- One dagger unbound at 2500s then; now that one and a bound copy
      -- at its vendor value of 4s.
      local mixedNow = { count = 2, value = 25000400, bound = 1, boundValue = 400 }
      local change, split = NetWorth.splitChange(
        { worth = 25000000, gold = 0, items = { [DAGGER] = { count = 1, value = 25000000 } } },
        { worth = 25000400, gold = 0, items = { [DAGGER] = mixedNow } })

      assert.are.equal(400, change)
      assert.are.same({ gold = 0, goods = 400, priceMoves = 0, newGoods = 400 }, split)

      -- And the bound units' own value moves apart from the others'.
      change, split = NetWorth.splitChange(
        { worth = 25000400, gold = 0, items = { [DAGGER] = mixedNow } },
        { worth = 20000500, gold = 0,
          items = { [DAGGER] = { count = 2, value = 20000500, bound = 1, boundValue = 500 } } })
      assert.are.same({ gold = 0, goods = change, priceMoves = change, newGoods = 0 }, split)
    end)

    it("gives the change alone from a snapshot in the old shape", function()
      local savedState = { netWorth = { [MAIN] = { [WEEK_AGO] = 4000 } } }
      local netWorth, itemValue, _, NetWorth = newNetWorth(savedState)

      local main = mainToday(netWorth, itemValue, NetWorth, 5000, { { PEACEBLOOM, 10 } })

      assert.are.equal(2000, main.change[7])
      assert.is_nil(main.split[7])
      assert.are.equal(2000, netWorth:change(MAIN, TODAY, 6000, 7))
    end)

    it("gives the change alone from a snapshot whose items were pruned", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:snapshot(MAIN, "2026-11-08", 3000, 1000, { [SILK] = { count = 1, value = 2000 } }) -- 32 days ago
      netWorth:snapshot(MAIN, WEEK_AGO, 3000, 1000, { [SILK] = { count = 1, value = 2000 } })
      netWorth:prune(TODAY)

      local main = mainToday(netWorth, itemValue, NetWorth, 1500, { { SILK, 1 } })

      assert.are.equal(500, main.change[30])
      assert.is_nil(main.split[30])
      assert.are.same({ gold = 500, goods = 0, priceMoves = 0, newGoods = 0 }, main.split[7])
    end)

    it("reads a snapshot whose items are past keeping as pruned in every report of the day", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      -- The only snapshot in reach of the 30-day change, 39 days old.
      netWorth:snapshot(MAIN, "2026-11-01", 3000, 1000, { [SILK] = { count = 1, value = 2000 } })

      local first = mainToday(netWorth, itemValue, NetWorth, 1500, { { SILK, 1 } })

      assert.are.equal(500, first.change[30])
      assert.is_nil(first.split[30])
    end)

    it("doesn't split while some of the character's items are still loading", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:snapshot(MAIN, WEEK_AGO, 1000, 1000, {})

      local main = mainToday(netWorth, itemValue, NetWorth, 1000, { { 99999, 1 } })

      assert.are.equal(0, main.change[7])
      assert.is_nil(main.split[7])
      assert.is_true(main.loading[7])
    end)

    it("says loading only where the items still loading alone keep a change from a split", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      -- ALT's snapshot has no items: no split, loading or not.
      netWorth:snapshot(MAIN, WEEK_AGO, 1000, 1000, {})
      netWorth:snapshot(ALT, WEEK_AGO, 3000)
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { 99999, 1 } }), NOW)
      netWorth:seen(ALT, "bags", holding(NetWorth, { { 99999, 1 } }), NOW)

      local report = netWorth:report({
        known = { { character = MAIN, money = 1000, faction = "Horde" }, { character = ALT, money = 3000,
          faction = "Alliance" } },
        itemValue = itemValue, today = TODAY,
      })

      local alliance, horde = report.factions[1], report.factions[2]
      assert.is_true(horde.loading[7])
      assert.is_nil(alliance.loading[7])
      assert.is_nil(report.total.loading[7])
      assert.is_nil(report.characters[1].loading[7])
    end)

    it("reads the change of a character Kezan came to know from its snapshots under Syndicator's name", function()
      local netWorth, itemValue = newNetWorth()
      -- Snapshotted while Syndicator alone knew the character.
      netWorth:snapshot("Banky-PvP", WEEK_AGO, 4000, 4000, {})

      local report = netWorth:report({
        known = { { character = "Banky-", money = 5000 } },
        syndicator = { { name = "Banky-PvP", money = 5000 } },
        itemValue = itemValue, today = TODAY,
      })

      assert.are.equal("Banky-", report.characters[1].character)
      assert.are.equal(1000, report.characters[1].change[7])
    end)

    it("adds up the changes per faction and overall, split only when every character's is", function()
      local savedState = { netWorth = { ["Oldie-"] = { [WEEK_AGO] = 100 } } }
      local netWorth, itemValue, _, NetWorth = newNetWorth(savedState)
      netWorth:snapshot(MAIN, WEEK_AGO, 1000, 1000, {})
      netWorth:snapshot(ALT, WEEK_AGO, 3000, 1000, { [SILK] = { count = 1, value = 2000 } })
      netWorth:seen(MAIN, "bags", holding(NetWorth, { { PEACEBLOOM, 5 } }), NOW)

      local report = netWorth:report({
        known = {
          { character = MAIN, money = 1500, faction = "Horde" },
          { character = ALT, money = 3000, faction = "Horde" },
          { character = "Oldie-", money = 400, faction = "Alliance" },
          { character = "Newbie-", money = 9999, faction = "Alliance" },
        },
        itemValue = itemValue, today = TODAY,
      })

      local alliance, horde = report.factions[1], report.factions[2]
      -- MAIN: +500 gold, +500 new goods; ALT sold its silk for 2000.
      assert.are.equal(1000, horde.change[7])
      assert.are.same({ gold = 2500, goods = -1500, priceMoves = 0, newGoods = -1500 }, horde.split[7])
      assert.are.equal(2, horde.counted[7])
      -- Oldie's snapshot has no items; Newbie has none at all.
      assert.are.equal(300, alliance.change[7])
      assert.is_nil(alliance.split[7])
      assert.are.equal(1, alliance.counted[7])
      assert.are.equal(1300, report.total.change[7])
      assert.is_nil(report.total.split[7])
      assert.are.equal(3, report.total.counted[7])
      assert.is_nil(report.total.change[30])
      assert.is_nil(report.total.counted[30])
    end)

    it("splits the overall change when every character with a change has a split", function()
      local netWorth, itemValue = newNetWorth()
      netWorth:snapshot(MAIN, WEEK_AGO, 1000, 1000, {})
      netWorth:snapshot(ALT, WEEK_AGO, 500, 500, {})

      local report = netWorth:report({
        known = { { character = MAIN, money = 1200 }, { character = ALT, money = 400 } },
        itemValue = itemValue, today = TODAY,
      })

      assert.are.equal(100, report.total.change[7])
      assert.are.same({ gold = 100, goods = 0, priceMoves = 0, newGoods = 0 }, report.total.split[7])
      assert.are.same({}, report.factions)
    end)
  end)

  describe("what was seen for the first time since a snapshot", function()
    local DAY = 86400
    local WEEK_AGO = "2026-12-03"
    local netWorth, itemValue, NetWorth, savedState

    before_each(function()
      savedState = {}
      local _
      netWorth, itemValue, _, NetWorth = newNetWorth(savedState)
    end)

    -- MAIN's report on `day` with `money`, its snapshot kept, as the in-game
    -- layer asks for it. `extra`: more of the report's input.
    local function onDay(day, money, extra)
      local input = { known = { { character = MAIN, money = money, faction = "Horde" } }, itemValue = itemValue,
        today = day }
      for key, value in pairs(extra or {}) do
        input[key] = value
      end
      local report = netWorth:report(input)
      netWorth:keepSnapshots(report, day)
      return byCharacter(report)[MAIN], report
    end

    local function bags(stacks)
      netWorth:seen(MAIN, "bags", holding(NetWorth, stacks), NOW)
    end

    local function bank(stacks)
      netWorth:seen(MAIN, "bank", holding(NetWorth, stacks), NOW)
    end

    it("counts a bank opened for the first time as no gain, in no figure of the change", function()
      bags({ { PEACEBLOOM, 10 } })
      onDay(WEEK_AGO, 1000)
      bank({ { DAGGER, 2 } })
      onDay("2026-12-05", 1000)

      local main, report = onDay(TODAY, 1200)

      assert.are.equal(1200 + 1000 + 100000, main.worth)
      assert.are.equal(200, main.change[7])
      assert.are.same({ gold = 200, goods = 0, priceMoves = 0, newGoods = 0 }, main.split[7])
      assert.are.same({ lacked = { "bank" }, gone = {} }, main.notes[7])
      assert.are.equal(200, report.total.change[7])
      assert.are.equal(200, report.factions[1].change[7])
      assert.are.same({ lacked = { "bank" }, gone = {} }, report.total.notes[7])
      assert.are.same({ gold = 200, goods = 0, priceMoves = 0, newGoods = 0 }, report.factions[1].split[7])
    end)

    it("counts what left the bank for the bags since as no gain, and what left it for good as a loss", function()
      bags({})
      onDay(WEEK_AGO, 1000)
      bank({ { DAGGER, 2 }, { SILK, 5 } })
      onDay("2026-12-05", 1000)
      bank({})
      bags({ { DAGGER, 2 } })

      local main = onDay(TODAY, 1000)

      assert.are.equal(-10000, main.change[7])
      assert.are.same({ gold = 0, goods = -10000, priceMoves = 0, newGoods = -10000 }, main.split[7])
    end)

    it("adds a group first seen later in the day to that day's snapshot, the rest of it standing", function()
      bags({ { PEACEBLOOM, 10 } })
      onDay(WEEK_AGO, 1000)
      onDay(TODAY, 1000)
      bags({ { PEACEBLOOM, 20 } })
      bank({ { SILK, 1 }, { PEACEBLOOM, 1 } })

      local main = onDay(TODAY, 5000)

      assert.are.equal(4000 + 1000, main.change[7])
      assert.are.equal(1000 + 1000 + 2100, savedState.netWorth[MAIN][TODAY])
      assert.are.same({
        gold = 1000, groups = { bags = 1000, bank = 2100 },
        items = { [PEACEBLOOM] = { count = 11, value = 1100 }, [SILK] = { count = 1, value = 2000 } },
        firstSeen = { bank = {
          value = 2100, items = { [PEACEBLOOM] = { count = 1, value = 100 }, [SILK] = { count = 1, value = 2000 } },
        } },
      }, savedState.netWorthDetail[MAIN][TODAY])
    end)

    it("leaves such a group out of the change until its items have loaded", function()
      bags({})
      onDay(WEEK_AGO, 1000)
      onDay(TODAY, 1000)
      bank({ { 99999, 1 }, { SILK, 1 } })

      local main = onDay(TODAY, 1300)

      assert.are.equal(300, main.change[7])
      assert.are.same({ lacked = { "bank" }, gone = {} }, main.notes[7])
      assert.is_nil(savedState.netWorthDetail[MAIN][TODAY].groups.bank)
    end)

    it("counts mail gold seen at the first mailbox as no gain, taken or not", function()
      onDay(WEEK_AGO, 1000)
      onDay(TODAY, 1000)
      netWorth:seenMailGold(MAIN, 80000, NOW)

      local before = onDay(TODAY, 1000)
      assert.are.equal(0, before.change[7])
      assert.are.same({ lacked = { "mailGold" }, gone = {} }, before.notes[7])

      netWorth:mailGoldTaken(MAIN, 80000)
      local after = onDay(TODAY, 81000)
      assert.are.equal(0, after.change[7])
      assert.are.same({ gold = 0, goods = 0, priceMoves = 0, newGoods = 0 }, after.split[7])
    end)

    it("counts a first listing against the bags it left: listings are always known", function()
      bags({ { SILK, 1 } })
      onDay(WEEK_AGO, 1000, { listings = function() return nil end, ended = function() return {} end })
      bags({})

      local main = onDay(TODAY, 1000, {
        listings = function() return holding(NetWorth, { { SILK, 1 } }) end, ended = function() return {} end,
      })

      assert.are.equal(0, main.change[7])
      assert.are.same({ lacked = {}, gone = {} }, main.notes[7])
    end)

    it("leaves mail items Syndicator no longer gives out of the snapshot, with no split", function()
      local function record(mail)
        return { { name = MAIN, money = 1000, mail = mail } }
      end
      onDay(WEEK_AGO, 1000, { syndicator = record(holding(NetWorth, { { SILK, 2 } })) })

      -- Syndicator still there: the mail was taken, or ran out.
      assert.are.equal(-4000, onDay(TODAY, 1000, { syndicator = record(nil) }).change[7])
      local main = onDay(TODAY, 1000)
      assert.are.equal(0, main.change[7])
      assert.is_nil(main.split[7])
      assert.are.same({ lacked = {}, gone = { "mail" } }, main.notes[7])
    end)

    it("gives no change for a character newly known, and totals the others'", function()
      onDay(WEEK_AGO, 1000)
      local report = netWorth:report({
        known = { { character = MAIN, money = 1500 }, { character = ALT, money = 90000 } }, itemValue = itemValue,
        today = TODAY,
      })

      assert.is_nil(byCharacter(report)[ALT].change[7])
      assert.are.equal(500, report.total.change[7])
      assert.are.equal(1, report.total.counted[7])
    end)

    it("reads a snapshot stored before groups were kept as counting all, and says it can't be sure", function()
      savedState.netWorth = { [MAIN] = { [WEEK_AGO] = 1000 } }
      savedState.netWorthDetail = { [MAIN] = { [WEEK_AGO] = { gold = 1000, items = {} } } }
      bank({ { SILK, 1 } })

      local main, report = onDay(TODAY, 1000)

      assert.are.equal(2000, main.change[7])
      assert.are.same({ gold = 0, goods = 2000, priceMoves = 0, newGoods = 2000 }, main.split[7])
      assert.are.same({ lacked = {}, gone = {}, unsure = true }, main.notes[7])
      assert.is_true(report.total.notes[7].unsure)
      assert.is_nil(savedState.netWorthDetail[MAIN][TODAY].firstSeen)
    end)

    it("is sure of such a snapshot where neither a bank nor a mailbox was ever seen", function()
      savedState.netWorth = { [MAIN] = { [WEEK_AGO] = 1000 } }
      bags({})

      assert.is_nil(onDay(TODAY, 1000).notes[7].unsure)
    end)

    it("keeps what a group was first seen worth, and drops its items with the snapshot's", function()
      bags({})
      onDay("2026-11-01", 1000)
      bank({ { SILK, 1 } })
      onDay("2026-11-05", 1000)

      local main = onDay(TODAY, 1500)

      assert.are.same({ bank = { value = 2000 } }, savedState.netWorthDetail[MAIN]["2026-11-05"].firstSeen)
      assert.are.equal(500, main.change[30])
    end)

    describe("and mail gold that has run out", function()
      it("counts for 30 days after it was seen, and then no more", function()
        netWorth:seenMailGold(MAIN, 80000, NOW)

        local still = onDay(TODAY, 1000, { now = NOW + 30 * DAY })
        assert.are.equal(81000, still.worth)
        assert.is_nil(still.mailGoldOver)

        local over, report = onDay(TODAY, 1000, { now = NOW + 30 * DAY + 1 })
        assert.are.equal(1000, over.worth)
        assert.is_nil(over.mailGold)
        assert.are.equal(NOW, over.mailGoldOver)
        assert.are.equal(0, report.total.mailGold)
        assert.are.equal(80000, savedState.inventory.characters[MAIN].mailGold.copper)
      end)

      it("is no loss, as what became of it isn't known, nor a gain when the mailbox is seen again", function()
        netWorth:seenMailGold(MAIN, 80000, NOW)
        onDay(WEEK_AGO, 1000, { now = NOW + 24 * DAY })

        local over = onDay(TODAY, 1100, { now = NOW + 31 * DAY })
        assert.are.equal(100, over.change[7])
        assert.are.same({ lacked = {}, gone = { "mailGold" } }, over.notes[7])

        netWorth:seenMailGold(MAIN, 50000, NOW + 38 * DAY)
        local again = onDay("2026-12-22", 1100, { now = NOW + 38 * DAY })
        assert.are.equal(0, again.change[7])
        assert.are.same({ lacked = { "mailGold" }, gone = {} }, again.notes[7])
      end)
    end)
  end)

  describe("ended auctions", function()
    local function silk(units)
      return { { itemID = SILK, quantity = units } }
    end

    local function reportWith(netWorth, itemValue, unseen, syndicator)
      return netWorth:report({
        known = { { character = MAIN, money = 0 } }, syndicator = syndicator, itemValue = itemValue,
        ended = function() return unseen end,
      })
    end

    it("count at their item value until their mail is seen, so that net worth doesn't dip", function()
      local netWorth, itemValue = newNetWorth()

      local report = reportWith(netWorth, itemValue, silk(3))

      local main = report.characters[1]
      assert.are.equal(6000, main.worth)
      assert.are.equal(6000, main.groups.ended.value)
      assert.are.equal("ended", main.items[1].group)
      assert.is_true(report.hasMail)
      assert.are.equal(0, reportWith(netWorth, itemValue, {}).characters[1].worth)
    end)

    it("count those that came back and wait in the mailbox, until they have run out", function()
      local netWorth, itemValue = newNetWorth()
      netWorth:seenMailGold(MAIN, 0, NOW, nil, nil, { { kind = "expired", itemID = SILK, name = "Silk", units = 2 } })

      assert.are.equal(4000, reportWith(netWorth, itemValue, silk(0)).characters[1].worth)
      local late = netWorth:report({
        known = { { character = MAIN, money = 0 } }, itemValue = itemValue, now = NOW + 31 * 86400,
        ended = function() return {} end,
      })
      assert.are.equal(0, late.characters[1].worth)
    end)

    it("are never counted beside the same units in Syndicator's mail", function()
      local netWorth, itemValue, _, NetWorth = newNetWorth()
      netWorth:seenMailGold(MAIN, 0, NOW, nil, nil, { { kind = "expired", itemID = SILK, name = "Silk", units = 2 } })
      local syndicator = { { name = MAIN, mail = holding(NetWorth, { { SILK, 2 } }) } }

      assert.are.equal(4000, reportWith(netWorth, itemValue, silk(2), syndicator).characters[1].worth)
      assert.are.equal(10000, reportWith(netWorth, itemValue, silk(5), syndicator).characters[1].worth)
    end)
  end)
end)
