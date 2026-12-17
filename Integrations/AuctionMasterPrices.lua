-- In-game layer: the AuctionMaster price source port (ADR 0001, amendment
-- of 10 December 2026, milestone 4). Only AuctionMaster's public API,
-- AuctionMaster.API, as its author documents it for other addons in the
-- API.md that ships with it, is called; no AuctionMaster code is copied
-- here.
--
-- AuctionMaster prices from the player's own scans and searches at the
-- auction house.

local _, ns = ...

local SECONDS_PER_DAY = 86400

local function api()
  local auctionMaster = AuctionMaster
  local prices = type(auctionMaster) == "table" and auctionMaster.API
  if type(prices) ~= "table" or type(prices.GetMarketPrice) ~= "function" then
    return nil
  end
  return prices
end

local function isLoaded()
  return api() ~= nil
end

-- One answer of AuctionMaster's, or nil when the function is missing,
-- fails or gives no number.
local function answer(prices, name, itemLink)
  local call = prices[name]
  if type(call) ~= "function" then
    return nil
  end
  local ok, value = pcall(call, itemLink)
  if not ok or type(value) ~= "number" then
    return nil
  end
  return value
end

-- Whole days since AuctionMaster's latest data for the item, nil when it
-- can't tell. GetDataAge gives seconds.
local function ageDays(prices, itemLink)
  local seconds = answer(prices, "GetDataAge", itemLink)
  if not seconds then
    return nil
  end
  return math.max(0, math.floor(seconds / SECONDS_PER_DAY))
end

-- Price source port (see Kezan.lua, ns.registerPriceSource). The item
-- takes AuctionMaster's market price, its typical price over many scans,
-- which has no age, so it is never stale. An item scanned too seldom to
-- have one takes its lowest buyout in the latest scan instead, with the
-- age of that scan: stale when older than 3 days or of unknown age. Both
-- take the item link, which AuctionMaster needs for gear.
ns.auctionMasterPrices = {
  label = "AuctionMaster",
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local prices = api()
    if not prices then
      return nil, nil, true
    end
    local market = answer(prices, "GetMarketPrice", itemLink)
    if market then
      return market, nil, true
    end
    local lowest = answer(prices, "GetLowestPrice", itemLink)
    if not lowest then
      return nil, nil, true
    end
    return lowest, ageDays(prices, itemLink)
  end,
}

ns.registerPriceSource("auctionmaster", ns.auctionMasterPrices)
