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
-- data on Forever (plan section 6, question 3).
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
-- it at once. The page on screen follows (Game/Changes.lua).
-- UI/Settings.lua hooks it, so that /kz tsm updates the panel.
function ns.setTsmPriceString(priceString)
  ns.db.tsmPriceString = priceString
  ns.refreshTracker(true)
  ns.changed("values")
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

-- The value of `priceString` by TSM's item string for the link, falling
-- back to the plain item ("i:<itemID>"): a link TSM can't read, or a
-- random-suffix item TSM prices only as its base item. Nil when TSM has
-- none.
local function priceStringValue(tsm, priceString, itemLink)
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
    return priceStringValue(tsm, ns.tsmPriceString(), itemLink), nil, true
  end,
}

ns.registerPriceSource("tsm", ns.tsmPrices)

-- TSM's region sale rate and sales per day, from its AuctionDB region
-- data. TSM gives price string values in whole numbers, so each is asked
-- for times 1000 and divided back.
local SALE_RATE = "DBRegionSaleRate*1000"
local SOLD_PER_DAY = "DBRegionSoldPerDay*1000"
local SCALE = 1000

local function scaledBack(value)
  if type(value) ~= "number" then
    return nil
  end
  return value / SCALE
end

-- Sale-rate port (see Core/SaleRate.lua), whatever the price source: the
-- item's region sale rate, a fraction from 0 to 1, and its sales per day,
-- each nil when TSM is not loaded or has no data for the item. The session
-- core checks the answers.
ns.tsmSaleRates = {
  lookup = function(itemLink)
    local tsm = api()
    if not tsm then
      return nil, nil
    end
    return scaledBack(priceStringValue(tsm, SALE_RATE, itemLink)),
      scaledBack(priceStringValue(tsm, SOLD_PER_DAY, itemLink))
  end,
}

-- /kz tsm <price string> sets the price string; /kz tsm alone prints it. One
-- TSM can't read is not kept, and its reason is said; unless TSM refuses the
-- default too, as it may refuse every string until it has loaded its prices
-- after login: the string is then kept, with that said. Help lists it last,
-- after the commands every player uses (Kezan.lua, HELP_ORDER).
ns.addCommand("tsm", "show or set TradeSkillMaster's price string, such as /kz tsm DBMinBuyout", function(rest)
  if rest == "" then
    ns.print(("TradeSkillMaster's price string is %s."):format(ns.tsmPriceString()))
    if not isLoaded() then
      print("  TradeSkillMaster is not loaded.")
    end
    return
  end
  local problem = priceStringProblem(rest)
  local isReady = priceStringProblem(DEFAULT_PRICE_STRING) == nil
  if problem and isReady then
    ns.print(("TradeSkillMaster can't read %s: %s"):format(rest:gsub("|", "||"), problem))
    print(("  Its price string stays %s."):format(ns.tsmPriceString()))
    return
  end
  ns.setTsmPriceString(rest)
  ns.print(("TradeSkillMaster's price string is now %s."):format(rest))
  if not isLoaded() then
    print("  TradeSkillMaster is not loaded; the string applies once it is.")
  elseif (ns.tracker:priceSource()) ~= "tsm" then
    print(("  Your price source is %s; choose TradeSkillMaster in the settings for the string to apply.")
      :format(ns.priceSourceLabel((ns.tracker:priceSource()))))
  end
  if problem then
    print("  It couldn't be checked: TradeSkillMaster reads no price string yet. Items get no TSM value until it does.")
  end
end)
