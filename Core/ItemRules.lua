-- Item rules: the player's overrule of how one item is valued, kept per
-- item ID in saved state (KezanDB.itemRules[itemID]). Internal to the
-- session core: the tracker keeps the rules and Valuation applies them.
--
-- A rule is { kind = "vendor" } (the item's vendor value),
-- { kind = "fixed", copper = <price> } (a price the player gives) or
-- { kind = "ignore" } (worth 0; the item stays in the session).

local _, ns = ...

local ItemRules = {}

ItemRules.VENDOR = "vendor"
ItemRules.FIXED = "fixed"
ItemRules.IGNORE = "ignore"

local KINDS = { vendor = true, fixed = true, ignore = true }

local function isWholeNumber(value)
  return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- An item ID is a whole number above 0.
function ItemRules.isItemID(itemID)
  return isWholeNumber(itemID) and itemID > 0
end

-- The rule as saved state keeps it: a new table with only the fields its
-- kind uses. Nil and a reason when it is no rule.
function ItemRules.normalize(rule)
  if type(rule) ~= "table" or not KINDS[rule.kind] then
    return nil, "A rule is vendor, ignore or a fixed price."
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
-- "ignore", "auto" (or "remove") or a price (see Money.parse). Returns the
-- item ID and the rule to set, false for auto (no rule), or nil and a
-- reason the command can print.
function ItemRules.parseCommand(text)
  local itemID, rest = leadingItem(text:match("^%s*(.-)%s*$"))
  if not itemID then
    return nil, "Give an item link or item ID first."
  end
  local word = rest:lower()
  if word == "" then
    return nil, "Give vendor, ignore, remove or a price after the item."
  elseif word == ItemRules.VENDOR or word == ItemRules.IGNORE then
    return itemID, { kind = word }
  elseif NO_RULE[word] then
    return itemID, false
  end
  local copper, reason = ns.Money.parse(rest)
  if not copper then
    -- A text Money.parse reads as a price but refuses has its own reason.
    if rest:lower():match("^[%d%s%.gsc]+$") and reason then
      return nil, reason
    end
    return nil, ("%q is not vendor, ignore, remove or a price."):format(rest)
  end
  return itemID, { kind = ItemRules.FIXED, copper = copper }
end

ns.ItemRules = ItemRules
