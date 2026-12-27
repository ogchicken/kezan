-- Loot-line reader: turns the client's own loot and coin format strings
-- into patterns, and reads chat lines with them. Internal to the session
-- core; only the tracker calls it.

local _, ns = ...

local LootLines = {}
LootLines.__index = LootLines

local PLACEHOLDER = "\001"

-- Turns a client format string such as "You loot %s" into a Lua pattern.
-- `%s` captures text, `%d` captures digits. The pattern matches the whole
-- line, which may end with or without a full stop whichever form the
-- format string has. `anchored` false leaves it unanchored, for finding
-- one amount inside a longer text.
local function patternFor(format, anchored)
  local marked = format:gsub("%.$", "")
    :gsub("%%%d*%$?([sd])", PLACEHOLDER .. "%1")
  local escaped = marked:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  local pattern = escaped
    :gsub(PLACEHOLDER .. "s", "(.-)")
    :gsub(PLACEHOLDER .. "d", "(%%d+)")
  if anchored == false then
    return pattern
  end
  return "^" .. pattern .. "%.?$"
end

-- Some languages' format strings leave a word's form to the client: Russian
-- "%d |4золотая:золотые:золотых;" by the number before it, Korean
-- "%s|1을;를;" by the last letter. Whether a chat line reaches addons with
-- the escape still in it or with the word chosen is not known, so both are
-- read: every text the format can come as, the one with its escapes first.
local function formsOf(format)
  local before, words, after = format:match("^(.-)|4([^;]*);(.*)$")
  local separator = ":"
  local earlier, first, second, rest = format:match("^(.-)|1([^;]*);([^;]*);(.*)$")
  if earlier and (not before or #earlier < #before) then
    before, words, after, separator = earlier, first .. ";" .. second, rest, ";"
  end
  if not before then
    return { format }
  end
  local written = format:sub(#before + 1, #format - #after)
  local forms = {}
  for _, tail in ipairs(formsOf(after)) do
    table.insert(forms, before .. written .. tail)
    for word in words:gmatch("[^" .. separator .. "]+") do
      table.insert(forms, before .. word .. tail)
    end
  end
  return forms
end

-- A reader of one format string: called with a text, it returns what the
-- format's placeholders stand for there, or nil when the text is not of this
-- format. Nil for a format the client doesn't have, whose line never comes.
-- `anchored` as patternFor's.
local function readerOf(format, anchored)
  if not format then
    return nil
  end
  local patterns = {}
  for index, form in ipairs(formsOf(format)) do
    patterns[index] = patternFor(form, anchored)
  end
  return function(text)
    for index = 1, #patterns do
      local first, second = text:match(patterns[index])
      if first then
        return first, second
      end
    end
    return nil
  end
end

-- For the other lines the core reads by the client's own format strings.
LootLines.readerOf = readerOf

-- strings: the loot strings port, keyed by the WoW global names. One the
-- client doesn't have is left out: its line then never counts, and
-- LootLines:missing names it.
function LootLines.new(strings)
  local reader = setmetatable({}, LootLines)
  -- Solo, the player loots the whole coin; in a group, the coin is split
  -- and the line names only the player's share. Two forms name a second
  -- amount after the coin:
  -- - with a guild perk, part of the coin goes to the guild bank, which is
  --   not the player's, so only the first capture counts;
  -- - with a bonus ("You loot %s (+%s)"), the bonus reaches the player's
  --   wallet too, so both captures count.
  -- Those forms are tried first: the plain forms' `(.-)` would take the
  -- second amount too, and count only the units the first one lacks.
  -- `counted` is how many captures, from the first, are the player's.
  reader.ownCoin = {}
  -- `share` marks the forms of a share of split coin.
  local coinForms = {
    { strings.YOU_LOOT_MONEY_GUILD, 1 },
    { strings.LOOT_MONEY_SPLIT_GUILD, 1, true },
    { strings.YOU_LOOT_MONEY_MOD, 2 },
    { strings.LOOT_MONEY_SPLIT_MOD, 2, true },
    { strings.YOU_LOOT_MONEY, 1 },
    { strings.LOOT_MONEY_SPLIT, 1, true },
  }
  for _, form in ipairs(coinForms) do
    local read = readerOf(form[1])
    if read then
      table.insert(reader.ownCoin, { read = read, counted = form[2], share = form[3] or false })
    end
  end
  -- The multiple form is tried first: the single form's `(.-)` would take
  -- "[Peacebloom]x3" whole as the link.
  reader.ownItemMultiple = readerOf(strings.LOOT_ITEM_SELF_MULTIPLE)
  reader.ownItem = readerOf(strings.LOOT_ITEM_SELF)
  reader.coinUnits = {}
  for _, unit in ipairs({ { "GOLD_AMOUNT", 10000 }, { "SILVER_AMOUNT", 100 }, { "COPPER_AMOUNT", 1 } }) do
    local read = readerOf(strings[unit[1]], false)
    if read then
      table.insert(reader.coinUnits, { read = read, copper = unit[2] })
    end
  end
  -- What the game says of money a quest gives, and may of an opened item's
  -- coin (Core/OpenedLoot.lua).
  reader.receivedMoney = readerOf(strings.ERR_QUEST_REWARD_MONEY_S)
  reader.missingNames = {}
  for _, name in ipairs(LootLines.NEEDED) do
    if not strings[name] then
      table.insert(reader.missingNames, name)
    end
  end
  return reader
end

-- The strings without which something every player loots is not counted. The
-- others are of a guild's or a bonus's coin, which few clients send.
LootLines.NEEDED = {
  "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT",
  "GOLD_AMOUNT", "SILVER_AMOUNT", "COPPER_AMOUNT",
}

-- The names of the needed strings the client doesn't have, as after a patch
-- renamed one; empty as a rule. What they would tell is not counted, so the
-- in-game layer says so.
function LootLines:missing()
  return self.missingNames
end

-- Reads a money text such as "1 Gold, 2 Silver" into whole copper.
function LootLines:copperIn(moneyText)
  local copper = 0
  for _, unit in ipairs(self.coinUnits) do
    local amount = unit.read(moneyText)
    if amount then
      copper = copper + tonumber(amount) * unit.copper
    end
  end
  return copper
end

-- Reads a coin line. Returns the copper the player received and whether
-- it was their share of split coin, or nil when the line is neither the
-- player's own "You loot" line nor their share of split coin. A
-- groupmate's "loots" line is neither. Coin deposited to the guild bank
-- is not the player's, so it never counts; a bonus is, so it does.
function LootLines:ownCoinCopper(text)
  for _, form in ipairs(self.ownCoin) do
    local amounts = { form.read(text) }
    if amounts[1] then
      local copper = 0
      for index = 1, form.counted do
        copper = copper + self:copperIn(amounts[index])
      end
      return copper, form.share
    end
  end
  return nil
end

-- Reads a line of money received, "Received 5 Silver.", into copper; nil for
-- any other line, one of an item or a reputation received among them.
function LootLines:receivedCopper(text)
  local amount = self.receivedMoney and self.receivedMoney(text)
  local copper = amount and self:copperIn(amount) or 0
  return copper > 0 and copper or nil
end

-- Reads an item line. Returns the item link and the quantity of the
-- player's own drop, or nil when the line is not a "You receive loot" line.
function LootLines:ownDrop(text)
  if self.ownItemMultiple then
    local link, quantity = self.ownItemMultiple(text)
    if link then
      return link, tonumber(quantity)
    end
  end
  local link = self.ownItem and self.ownItem(text)
  if not link then
    return nil
  end
  return link, 1
end

ns.LootLines = LootLines
