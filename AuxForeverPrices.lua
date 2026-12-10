-- In-game layer: the auxForever price source port (ADR 0001, amendment of
-- 10 December 2026). Only aux's public API, AuxForeverAPI, is called; no
-- aux code is copied here.
--
-- aux learns prices from the player's own searches and full scans at the
-- auction house, and prices random-suffix items apart
-- (research/2026-12-10-goldmaking-features/notes/r2-price-data.md, C17).

local _, ns = ...

local function api()
  local aux = AuxForeverAPI
  if type(aux) ~= "table" or type(aux.IsReady) ~= "function"
    or type(aux.GetLatestPrice) ~= "function" then
    return nil
  end
  return aux
end

local function isLoaded()
  return api() ~= nil
end

-- Whether aux has loaded its saved prices; before that it has none.
local function isReady(aux)
  local ok, ready = pcall(aux.IsReady)
  return ok and ready == true
end

-- Price source port (see Kezan.lua, ns.registerPriceSource). Kezan reads
-- aux's latest price, the value its tooltips show, and its age in whole
-- days (0 is today). A price of unknown age is stale.
ns.auxForeverPrices = {
  label = "auxForever",
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local aux = api()
    if not aux then
      return nil, nil, true
    end
    if not isReady(aux) then
      return nil, nil
    end
    local ok, copper, ageDays = pcall(aux.GetLatestPrice, itemLink)
    if not ok or type(copper) ~= "number" then
      return nil, nil
    end
    if type(ageDays) ~= "number" then
      ageDays = nil
    end
    return copper, ageDays
  end,
}

ns.registerPriceSource("auxforever", ns.auxForeverPrices)
