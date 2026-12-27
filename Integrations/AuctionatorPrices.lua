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
-- back to the item ID. nil means no data, never zero. Then the item ID
-- when the price came from the fallback, so that its age is read the same
-- way.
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
      return copper, itemID
    end
  end
  return copper
end

-- The age of the price ahCopper found, from the undocumented age call that
-- matches the price call it came from: by item ID when the price did,
-- else by item link. Returns false when that call is missing or fails, then
-- true when ages are told all the same, so that this one is only missing:
-- the call failed, or the other of the two is there.
local function priceAge(v1, itemLink, itemID)
  local age, key = v1.GetAuctionAgeByItemLink, itemLink
  if itemID then
    age, key = v1.GetAuctionAgeByItemID, itemID
  end
  if type(age) ~= "function" then
    return false, type(v1.GetAuctionAgeByItemLink) == "function" or type(v1.GetAuctionAgeByItemID) == "function"
  end
  local ok, ageDays = pcall(age, CALLER_ID, key)
  if not ok then
    return false, true
  end
  return ageDays
end

-- Price source port (see Kezan.lua, ns.registerPriceSource): the AH value
-- in copper or nil, then its age in whole days or nil when unknown, then
-- true when the age can't be told at all, and true after that when it should
-- have been (priceAge). The age comes from the
-- undocumented GetAuctionAgeByItemLink, or GetAuctionAgeByItemID for a
-- price found by item ID, so it is called only when it exists and inside
-- pcall; when it is missing or fails, the age is unknown and no price is
-- marked stale. The labels say when the API comes from
-- another addon; the short one marks it with an asterisk. With no API at
-- all they name Auctionator, the addon to install.
local function isFromAnotherAddon()
  return isLoaded() and not C_AddOns.IsAddOnLoaded("Auctionator")
end

ns.auctionatorPrices = {
  label = function()
    return isFromAnotherAddon() and "Auctionator API (from another addon)" or "Auctionator"
  end,
  shortLabel = function()
    return isFromAnotherAddon() and "Auctionator*" or "Auctionator"
  end,
  isLoaded = isLoaded,
  ahValue = function(itemLink)
    local v1 = api()
    if not v1 then
      return nil, nil, true
    end
    local copper, itemID = ahCopper(v1, itemLink)
    if type(copper) ~= "number" then
      return nil, nil
    end
    local ageDays, isAgeMissing = priceAge(v1, itemLink, itemID)
    if ageDays == false then
      return copper, nil, true, isAgeMissing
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

-- Auctionator says when a scan or a search gave it new prices; the bag plan
-- on screen then follows them. An addon that stands in for it may not have
-- the call. Every addon has loaded by PLAYER_LOGIN.
ns.on("PLAYER_LOGIN", function()
  local v1 = api()
  if v1 and type(v1.RegisterForDBUpdate) == "function" then
    pcall(v1.RegisterForDBUpdate, CALLER_ID, function()
      ns.bagPlanChanged()
    end)
  end
end)
