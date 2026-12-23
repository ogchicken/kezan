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

-- For the other lines the core reads by the client's own format strings.
LootLines.patternFor = patternFor

-- strings: the loot strings port, keyed by the WoW global names.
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
    -- A client without one of the forms just never sends that line.
    if form[1] then
      table.insert(reader.ownCoin, {
        pattern = patternFor(form[1]), counted = form[2], share = form[3] or false,
      })
    end
  end
  -- The multiple form is tried first: the single form's `(.-)` would take
  -- "[Peacebloom]x3" whole as the link.
  reader.ownItemMultiple = patternFor(strings.LOOT_ITEM_SELF_MULTIPLE)
  reader.ownItem = patternFor(strings.LOOT_ITEM_SELF)
  reader.coinUnits = {
    { pattern = patternFor(strings.GOLD_AMOUNT, false), copper = 10000 },
    { pattern = patternFor(strings.SILVER_AMOUNT, false), copper = 100 },
    { pattern = patternFor(strings.COPPER_AMOUNT, false), copper = 1 },
  }
  return reader
end

-- Reads a money text such as "1 Gold, 2 Silver" into whole copper.
function LootLines:copperIn(moneyText)
  local copper = 0
  for _, unit in ipairs(self.coinUnits) do
    local amount = moneyText:match(unit.pattern)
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
    local amounts = { text:match(form.pattern) }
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

-- Reads an item line. Returns the item link and the quantity of the
-- player's own drop, or nil when the line is not a "You receive loot" line.
function LootLines:ownDrop(text)
  local link, quantity = text:match(self.ownItemMultiple)
  if link then
    return link, tonumber(quantity)
  end
  link = text:match(self.ownItem)
  if not link then
    return nil
  end
  return link, 1
end

ns.LootLines = LootLines
