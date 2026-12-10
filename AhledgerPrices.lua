-- In-game layer: the AHledger price source port (ADR 0001, amendment of
-- 10 December 2026). Only AHledger's public API, AHledgerAPI, is called;
-- no AHledger code is copied here.
--
-- AHledger prices from player scans pooled at ahledger.com, which its sync
-- app brings in every 30 minutes
-- (research/2026-12-10-goldmaking-features/notes/r2-price-data.md, C16).
-- Its terms ask for its credit line wherever its prices are shown.

local _, ns = ...

-- AHledger's own credit line is AHledgerAPI.CREDIT; this one stands in
-- should a version lack it.
local CREDIT = "Prices from AHledger (ahledger.com)"

local SECONDS_PER_DAY = 86400

local function api()
  local ahledger = AHledgerAPI
  if type(ahledger) ~= "table" or type(ahledger.GetPrice) ~= "function" then
    return nil
  end
  return ahledger
end

local function isLoaded()
  return api() ~= nil
end

local function credit()
  local ahledger = api()
  if ahledger and type(ahledger.CREDIT) == "string" then
    return ahledger.CREDIT
  end
  return CREDIT
end

-- Whole days since `updated`, AHledger's time in Unix seconds for the
-- scans behind the price; nil when it gives none.
local function ageDays(updated)
  if type(updated) ~= "number" then
    return nil
  end
  return math.max(0, math.floor((time() - updated) / SECONDS_PER_DAY))
end

-- Price source port (see Kezan.lua, ns.registerPriceSource). GetPrice
-- takes the item link and gives a table, or nil when the item has no
-- price; Kezan reads its median and the time of the scans behind it. A
-- price of unknown age is stale.
ns.ahledgerPrices = {
  label = "AHledger",
  credit = credit,
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local ahledger = api()
    if not ahledger then
      return nil, nil, true
    end
    local ok, price = pcall(ahledger.GetPrice, itemLink)
    if not ok or type(price) ~= "table" or type(price.median) ~= "number" then
      return nil, nil
    end
    return price.median, ageDays(price.updated)
  end,
}

ns.registerPriceSource("ahledger", ns.ahledgerPrices)
