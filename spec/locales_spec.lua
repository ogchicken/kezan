local support = require("spec.support.tracker")
local clientStrings = require("spec.support.client_strings")

local LINK = support.itemLink(2447, "Peacebloom")
local LANGUAGES = {
  "enUS", "deDE", "frFR", "esES", "esMX", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW",
}

-- string.format as the client's, which takes "%1$s" too.
local function filled(format, ...)
  local values, used = { ... }, 0
  return (format:gsub("%%(%d*)%$?[sd]", function(place)
    if place == "" then
      used = used + 1
      place = used
    end
    return tostring(values[tonumber(place)])
  end))
end

local function russianForm(number, one, few, many)
  local last, lastTwo = number % 10, number % 100
  if last == 1 and lastTwo ~= 11 then
    return one
  elseif last >= 2 and last <= 4 and (lastTwo < 12 or lastTwo > 14) then
    return few
  end
  return many
end

-- A chat line as it would read with the client's grammar escapes resolved.
-- `second` takes the second of a Korean pair.
local function resolved(text, second)
  text = text:gsub("(%d+)( ?)|4([^:;]+):([^:;]+):([^;]+);", function(number, space, one, few, many)
    return number .. space .. russianForm(tonumber(number), one, few, many)
  end)
  return (text:gsub("|1([^;]*);([^;]*);", second and "%2" or "%1"))
end

local function asIs(text)
  return text
end

local READINGS = {
  ["raw"] = asIs,
  ["resolved"] = resolved,
  ["resolved to the other particle"] = function(text)
    return resolved(text, true)
  end,
}

local function money(strings, gold, silver, copper)
  local parts = {}
  for _, part in ipairs({ { "GOLD_AMOUNT", gold }, { "SILVER_AMOUNT", silver }, { "COPPER_AMOUNT", copper } }) do
    if part[2] > 0 then
      table.insert(parts, filled(strings[part[1]], part[2]))
    end
  end
  return table.concat(parts, ", ")
end

local AMOUNTS = { { 1, 2, 3 }, { 5, 21, 11 }, { 0, 4, 1 }, { 12, 0, 0 }, { 0, 0, 14 } }

for _, language in ipairs(LANGUAGES) do
  describe("the loot lines of a client in " .. language, function()
    local strings = clientStrings[language]
    local core = support.loadCore()

    -- The raw gold of a session after one coin line, as copper.
    local function rawGoldAfter(line)
      local tracker = support.newTracker({ core = core, lootStrings = strings })
      tracker:start()
      tracker:chatLine("coin", line)
      return tracker:frameFigures().rawGold
    end

    for how, read in pairs(READINGS) do
      it("count coin with the text " .. how, function()
        for _, amount in ipairs(AMOUNTS) do
          local text = money(strings, amount[1], amount[2], amount[3])
          local copper = amount[1] * 10000 + amount[2] * 100 + amount[3]
          local other = filled(strings.COPPER_AMOUNT, 7)
          assert.are.equal(copper, rawGoldAfter(read(filled(strings.YOU_LOOT_MONEY, text))))
          assert.are.equal(copper, rawGoldAfter(read(filled(strings.LOOT_MONEY_SPLIT, text))))
          assert.are.equal(copper, rawGoldAfter(read(filled(strings.YOU_LOOT_MONEY_GUILD, text, other))))
          assert.are.equal(copper, rawGoldAfter(read(filled(strings.LOOT_MONEY_SPLIT_GUILD, text, other))))
          assert.are.equal(copper + 7, rawGoldAfter(read(filled(strings.YOU_LOOT_MONEY_MOD, text, other))))
          assert.are.equal(copper + 7, rawGoldAfter(read(filled(strings.LOOT_MONEY_SPLIT_MOD, text, other))))
          assert.are.equal(0, rawGoldAfter(read(filled(strings.LOOT_MONEY, "Thrall", text))))
        end
      end)

      it("tell that a dungeon was reset with the text " .. how, function()
        local tracker = support.newTracker({
          core = core, dungeonStrings = { reset = strings.INSTANCE_RESET_SUCCESS },
        })
        assert.are.same({ "reset", "Deadmines" },
          { tracker:systemLine(read(filled(strings.INSTANCE_RESET_SUCCESS, "Deadmines"))) })
      end)
    end

    it("count the player's own items and no one else's", function()
      local tracker = support.newTracker({ lootStrings = strings })
      tracker:start()
      assert.are.equal(1, tracker:chatLine("loot", filled(strings.LOOT_ITEM_SELF, LINK)).quantity)
      local many = tracker:chatLine("loot", filled(strings.LOOT_ITEM_SELF_MULTIPLE, LINK, 20))
      assert.are.same({ LINK, 20 }, { many.link, many.quantity })
      assert.is_nil(tracker:chatLine("loot", filled(strings.LOOT_ITEM, "Thrall", LINK)))
      assert.is_nil(tracker:chatLine("loot", filled(strings.LOOT_ITEM_MULTIPLE, "Thrall", LINK, 3)))
    end)

    it("has none of the strings missing", function()
      assert.are.same({}, support.newTracker({ lootStrings = strings }):missingLootStrings())
    end)
  end)
end

describe("a client that lacks one of the loot strings", function()
  local function without(...)
    local strings = {}
    for name, text in pairs(support.enUSLootStrings) do
      strings[name] = text
    end
    for _, name in ipairs({ ... }) do
      strings[name] = nil
    end
    return support.newTracker({ lootStrings = strings })
  end

  it("counts everything else", function()
    local tracker = without("LOOT_ITEM_SELF", "SILVER_AMOUNT")
    tracker:start()
    assert.are.equal(3, tracker:chatLine("loot", "You receive loot: " .. LINK .. "x3").quantity)
    tracker:chatLine("coin", "You loot 1 Gold, 5 Copper")
    assert.are.equal(10005, tracker:frameFigures().rawGold)
  end)

  it("names those that are gone", function()
    assert.are.same({ "LOOT_ITEM_SELF", "SILVER_AMOUNT" },
      without("LOOT_ITEM_SELF", "SILVER_AMOUNT"):missingLootStrings())
  end)

  it("says nothing of a guild's or a bonus's coin line, which few clients send", function()
    assert.are.same({}, without("YOU_LOOT_MONEY_GUILD", "LOOT_MONEY_SPLIT_MOD"):missingLootStrings())
  end)
end)

describe("lower case", function()
  local lower = support.loadCore().Letters.lower

  it("knows A to Z, letters with accents and Cyrillic", function()
    assert.are.equal("peacebloom", lower("PeaceBloom"))
    assert.are.equal("äöü ß éèç ñ œ", lower("ÄÖÜ ß ÉÈÇ Ñ Œ"))
    assert.are.equal("мироцвет ёж я", lower("МИРОЦВЕТ ЁЖ Я"))
    assert.are.equal("łódź žižka ÿ", lower("ŁÓDŹ ŽIŽKA Ÿ"))
  end)

  it("leaves everything else as it is", function()
    assert.are.equal("3 × 4 ÷ 2, 寧神花 평온초", lower("3 × 4 ÷ 2, 寧神花 평온초"))
    assert.are.equal("мир łódź", lower("мир łódź"))
    assert.are.equal("a\195", lower("A\195"))
  end)

  it("finds items, notes and characters whatever the capitals", function()
    local ns = support.loadCore()
    local index = ns.ItemIndex.new(function() return nil end)
    index:sync(ns.LootIndex.new())
    index:setOthers("watched", { { itemID = 2447, link = support.itemLink(2447, "Мироцвет") } })
    assert.are.equal(1, #index:search("МИРО").rows)
    assert.are.equal(1, #index:search("миро").rows)

    assert.is_true(ns.SessionNote.matches({ character = "A-B", note = "Kräuter im Ödland" }, "ödland"))
    assert.is_true(ns.SessionNote.matches({ character = "A-B", startZone = "Зимние Ключи" }, "зимние ключи"))

    local saved = { currentSessions = {}, history = {} }
    local seen = {}
    ns.Characters.learn(seen, { name = "Éowyn", surname = "Ärger", realm = "", class = "MAGE", guid = "P-1" })
    ns.Characters.resolve(saved, seen)
    assert.is_truthy(ns.Characters.byFullName(saved, "éowyn ärger"))
  end)
end)
