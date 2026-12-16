-- In-game layer: the Auctionator price source port (ADR 0001 and its
-- amendments). Only Auctionator's public v1 API is called; no Auctionator
-- code is copied here.
--
-- Auctionator is found by its API table, not by its addon name: another
-- addon can answer the same API while Auctionator is not installed (Naowh
-- Forever's "Prices for Other Addons"), and its prices are then read the
-- same way.

local _, ns = ...

-- Auctionator asks every caller to name itself.
local CALLER_ID = "Kezan"

local function api()
  local auctionator = Auctionator
  if type(auctionator) ~= "table" or type(auctionator.API) ~= "table" then
    return nil
  end
  local v1 = auctionator.API.v1
  if type(v1) ~= "table" or type(v1.GetAuctionPriceByItemLink) ~= "function"
    or type(v1.GetAuctionPriceByItemID) ~= "function" then
    return nil
  end
  return v1
end

local function isLoaded()
  return api() ~= nil
end

-- The AH value from the two supported price calls: by item link, falling
-- back to the item ID. nil means no data, never zero.
local function ahCopper(v1, itemLink)
  local ok, copper = pcall(v1.GetAuctionPriceByItemLink, CALLER_ID, itemLink)
  if not ok then
    copper = nil
  end
  if copper == nil then
    local itemID = ns.ItemLinks.itemID(itemLink)
    if itemID then
      ok, copper = pcall(v1.GetAuctionPriceByItemID, CALLER_ID, itemID)
      if not ok then
        copper = nil
      end
    end
  end
  return copper
end

-- Price source port (see Kezan.lua, ns.registerPriceSource): the AH value
-- in copper or nil, then its age in whole days or nil when unknown, then
-- true when the age can't be told at all. The age comes from the
-- undocumented GetAuctionAgeByItemLink, so it is called only when it
-- exists and inside pcall; when it is missing or fails, the age is unknown
-- and no price is marked stale. The labels say when the API comes from
-- another addon; the short one marks it with an asterisk.
local function isAuctionatorItself()
  return C_AddOns.IsAddOnLoaded("Auctionator")
end

ns.auctionatorPrices = {
  label = function()
    if isAuctionatorItself() then
      return "Auctionator"
    end
    return "Auctionator API (from another addon)"
  end,
  shortLabel = function()
    if isAuctionatorItself() then
      return "Auctionator"
    end
    return "Auctionator*"
  end,
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local v1 = api()
    if not v1 then
      return nil, nil, true
    end
    local copper = ahCopper(v1, itemLink)
    if type(copper) ~= "number" then
      return nil, nil
    end
    if type(v1.GetAuctionAgeByItemLink) ~= "function" then
      return copper, nil, true
    end
    local ok, ageDays = pcall(v1.GetAuctionAgeByItemLink, CALLER_ID, itemLink)
    if not ok then
      return copper, nil, true
    end
    -- nil: never seen, or older than Auctionator's price history (stale).
    -- Anything but a number counts as nil, since the core compares ages.
    if type(ageDays) ~= "number" then
      ageDays = nil
    end
    return copper, ageDays
  end,
}

ns.registerPriceSource("auctionator", ns.auctionatorPrices)
