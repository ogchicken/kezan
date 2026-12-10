-- In-game layer: the Goldwright price source port (ADR 0001, amendment of
-- 10 December 2026). Only Goldwright's public API, GoldwrightAPI, is
-- called; no Goldwright code is copied here.
--
-- Goldwright prices from its daily data pack, or the player's own scan of
-- the item when that is newer, for the player's own auction house
-- (research/2026-12-10-goldmaking-features/notes/r2-price-data.md, C15).

local _, ns = ...

-- Goldwright's normal price: its 7-day typical price, or the 30-day one.
local PRICE_KIND = "normal"

local function api()
  local goldwright = GoldwrightAPI
  if type(goldwright) ~= "table" or type(goldwright.GetPrice) ~= "function" then
    return nil
  end
  return goldwright
end

local function isLoaded()
  return api() ~= nil
end

-- Price source port (see Kezan.lua, ns.registerPriceSource). GetPrice
-- takes the item link and gives copper or nil; it tells no age, so none is
-- marked stale.
ns.goldwrightPrices = {
  label = "Goldwright",
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local goldwright = api()
    if not goldwright then
      return nil, nil, true
    end
    local ok, copper = pcall(goldwright.GetPrice, itemLink, PRICE_KIND)
    if not ok or type(copper) ~= "number" then
      return nil, nil, true
    end
    return copper, nil, true
  end,
}

ns.registerPriceSource("goldwright", ns.goldwrightPrices)
