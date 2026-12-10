-- In-game layer: the TradeSkillMaster price source port (ADR 0001 and its
-- amendments). Only TSM's documented public API, TSM_API, is called; no
-- TSM code is copied here.
--
-- TSM values an item by a price string the player chooses, kept in
-- KezanDB.tsmPriceString: a price source key such as DBMarket, or any
-- custom price string TSM accepts. The settings panel offers presets and
-- /kz tsm sets any string.

local _, ns = ...

-- The price strings the settings panel offers, built from keys that hold
-- data on Forever
-- (research/2026-12-10-goldmaking-features/notes/r2-price-data.md, C3).
-- The first is the default.
ns.tsmPriceStringPresets = {
  "DBMarket",
  "DBMinBuyout",
  "DBRecent",
  "DBHistorical",
  "DBRegionMarketAvg",
  "first(DBMinBuyout, DBMarket)",
}

local DEFAULT_PRICE_STRING = ns.tsmPriceStringPresets[1]

local function api()
  local tsm = TSM_API
  if type(tsm) ~= "table" or type(tsm.GetCustomPriceValue) ~= "function"
    or type(tsm.ToItemString) ~= "function" then
    return nil
  end
  return tsm
end

local function isLoaded()
  return api() ~= nil
end

-- The price string TSM values items by. Call it after ADDON_LOADED.
function ns.tsmPriceString()
  return ns.db.tsmPriceString or DEFAULT_PRICE_STRING
end

-- Keeps the price string and re-values the current session's items with
-- it at once. Settings.lua hooks it, so that /kz tsm updates the panel.
function ns.setTsmPriceString(priceString)
  ns.db.tsmPriceString = priceString
  ns.tracker:refresh()
end

-- Why TSM refuses a price string, or nil when it accepts it or can't say.
-- IsCustomPriceValid is documented, but may not be on every TSM version,
-- so it is called only when it exists and inside pcall.
local function priceStringProblem(priceString)
  local tsm = api()
  if not tsm or type(tsm.IsCustomPriceValid) ~= "function" then
    return nil
  end
  local ok, valid, problem = pcall(tsm.IsCustomPriceValid, priceString)
  if ok and valid == false then
    return type(problem) == "string" and problem or "TSM can't read it."
  end
  return nil
end

-- One TSM value, or nil. TSM raises an error for some bad item strings and
-- answers an invalid price string with nil and a message.
local function priceValue(tsm, priceString, itemString)
  local ok, copper = pcall(tsm.GetCustomPriceValue, priceString, itemString)
  if ok then
    return copper
  end
  return nil
end

-- The AH value by TSM's item string for the link, falling back to the plain
-- item ("i:<itemID>"): a link TSM can't read, or a random-suffix item TSM
-- prices only as its base item.
local function ahCopper(tsm, itemLink)
  local priceString = ns.tsmPriceString()
  local ok, itemString = pcall(tsm.ToItemString, itemLink)
  if not ok or type(itemString) ~= "string" then
    itemString = nil
  end
  local copper
  if itemString then
    copper = priceValue(tsm, priceString, itemString)
  end
  if type(copper) ~= "number" then
    local itemID = ns.ItemLinks.itemID(itemLink)
    if itemID and itemString ~= "i:" .. itemID then
      copper = priceValue(tsm, priceString, "i:" .. itemID)
    end
  end
  if type(copper) ~= "number" then
    return nil
  end
  return copper
end

-- Price source port (see Kezan.lua, ns.registerPriceSource). TSM tells no
-- age for its values, so none is marked stale. TSM's data terms ask for
-- credit and a link wherever its prices are shown.
ns.tsmPrices = {
  label = "TradeSkillMaster",
  shortLabel = "TSM",
  credit = "Pricing data from TradeSkillMaster (tradeskillmaster.com).",
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local tsm = api()
    if not tsm then
      return nil, nil, true
    end
    return ahCopper(tsm, itemLink), nil, true
  end,
}

ns.registerPriceSource("tsm", ns.tsmPrices)

-- /kz tsm <price string> sets the price string; /kz tsm alone prints it. A
-- string TSM refuses is still kept, with TSM's reason: TSM may refuse every
-- string until it has loaded its prices after login. Help lists it last,
-- after the commands every player uses.
local HELP_ORDER = 1

ns.addCommand("tsm", "show or set TradeSkillMaster's price string, such as /kz tsm DBMinBuyout", function(rest)
  if rest == "" then
    ns.print(("TradeSkillMaster's price string is %s."):format(ns.tsmPriceString()))
    if not isLoaded() then
      print("  TradeSkillMaster is not loaded.")
    end
    return
  end
  ns.setTsmPriceString(rest)
  ns.print(("TradeSkillMaster's price string is now %s."):format(rest))
  local problem = priceStringProblem(rest)
  if problem then
    print("  TradeSkillMaster says: " .. problem)
    print("  Items get no TSM value while it refuses the string.")
  end
end, HELP_ORDER)
