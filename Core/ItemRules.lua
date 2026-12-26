-- Item rules: the player's overrule of how one item is valued, kept per
-- item ID in saved state (KezanDB.itemRules[itemID]). Internal to the
-- session core: the tracker keeps the rules and Valuation applies them.
--
-- A rule is { kind = "vendor" } (the item's vendor value),
-- { kind = "fixed", copper = <price> } (a price the player gives) or
-- { kind = "ignore" } (worth 0; the item stays in the session) or
-- { kind = "realised", percent = <1..100> } (the value the item would take
-- without a rule, times percent / 100: the share of Kezan's estimate it
-- really sells for, #75).

local _, ns = ...

local ItemRules = {}

ItemRules.VENDOR = "vendor"
ItemRules.FIXED = "fixed"
ItemRules.IGNORE = "ignore"
ItemRules.REALISED = "realised"

local KINDS = { vendor = true, fixed = true, ignore = true, realised = true }

-- A realised rule is offered for an item once this many of its units
-- have sold, so that one odd sale doesn't set it.
ItemRules.MIN_UNITS_SOLD = 3

local function isWholeNumber(value)
  return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- An item ID is a whole number above 0.
function ItemRules.isItemID(itemID)
  return isWholeNumber(itemID) and itemID > 0
end

-- A realised rule's percent is a whole number from 1 to 100.
function ItemRules.isPercent(percent)
  return isWholeNumber(percent) and percent >= 1 and percent <= 100
end

local NOT_A_PERCENT = "A percent of its value is a whole number from 1 to 100, such as 83%."

-- The rule as saved state keeps it: a new table with only the fields its
-- kind uses. Nil and a reason when it is no rule.
function ItemRules.normalize(rule)
  if type(rule) ~= "table" or not KINDS[rule.kind] then
    return nil, "A rule is vendor, ignore, a fixed price or a percent of its value."
  end
  if rule.kind == ItemRules.REALISED then
    if not ItemRules.isPercent(rule.percent) then
      return nil, NOT_A_PERCENT
    end
    return { kind = ItemRules.REALISED, percent = rule.percent }
  end
  if rule.kind ~= ItemRules.FIXED then
    return { kind = rule.kind }
  end
  if not isWholeNumber(rule.copper) or rule.copper > ns.Money.MAX_COPPER then
    return nil, "A fixed price is a whole number of copper, from 0 to 214748g 36s 47c."
  end
  return { kind = ItemRules.FIXED, copper = rule.copper }
end

-- The item at the start of /kz value's arguments: an item link, as a
-- shift-click puts it in the chat box (its name may hold spaces), or an
-- item ID. Returns the item ID and the text after it, or nil.
local function leadingItem(text)
  local link, rest = text:match("^(|c[^|]*|H.-|h|r)%s*(.-)$")
  if link then
    local itemID = ns.ItemLinks.itemID(link)
    if itemID then
      return itemID, rest
    end
    return nil
  end
  local id
  id, rest = text:match("^(%d+)%s*(.-)$")
  return tonumber(id), rest
end

-- The words /kz value takes for "no rule": the item is valued as usual.
local NO_RULE = { auto = true, remove = true }

-- Reads the arguments of /kz value: an item link or ID, then "vendor",
-- "ignore", "auto" (or "remove"), a percent such as "83%" (a realised
-- rule) or a price (see Money.parse). Returns the item ID and the rule to
-- set, false for auto (no rule), or nil and a reason the command can
-- print.
function ItemRules.parseCommand(text)
  local itemID, rest = leadingItem(text:match("^%s*(.-)%s*$"))
  if not itemID then
    return nil, "Shift-click the item after /kz value, or type its item ID there."
  elseif not ItemRules.isItemID(itemID) then
    return nil, "An item ID is a whole number above 0."
  end
  local word = rest:lower()
  if word == "" then
    return nil, "Give vendor, ignore, remove, a percent or a price after the item."
  elseif word == ItemRules.VENDOR or word == ItemRules.IGNORE then
    return itemID, { kind = word }
  elseif NO_RULE[word] then
    return itemID, false
  end
  local percent = word:match("^(%d+)%s*%%$")
  if percent then
    percent = tonumber(percent)
    if not ItemRules.isPercent(percent) then
      return nil, NOT_A_PERCENT
    end
    return itemID, { kind = ItemRules.REALISED, percent = percent }
  end
  local copper, reason = ns.Money.parse(rest)
  if not copper then
    -- A text Money.parse reads as a price but refuses has its own reason.
    if rest:lower():match("^[%d%s%.gsc]+$") and reason then
      return nil, reason
    end
    return nil, ("%q is not vendor, ignore, remove, a percent or a price."):format(rest)
  end
  return itemID, { kind = ItemRules.FIXED, copper = copper }
end

-- The percent a realised rule would take for an item, from its row of
-- Sales:itemTotals: what a unit sold with an estimate brought over
-- Kezan's estimate of it with no item rule (its base estimate), rounded
-- to a whole percent, so that neither a rule set since nor units sold
-- with no estimate skew it. Nil until at least MIN_UNITS_SOLD units have
-- sold with an estimate, and when the percent is not below 100: an item
-- that sells at or above its estimate needs no such rule.
function ItemRules.realisedPercent(totals)
  local estimate = totals.baseEstimateUnit
  if (totals.baseSold or 0) < ItemRules.MIN_UNITS_SOLD or not totals.baseRealisedUnit
    or not estimate or estimate <= 0 then
    return nil
  end
  local percent = math.floor(totals.baseRealisedUnit * 100 / estimate + 0.5)
  if percent < 1 or percent >= 100 then
    return nil
  end
  return percent
end

ns.ItemRules = ItemRules
