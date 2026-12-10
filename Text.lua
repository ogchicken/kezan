-- In-game layer: text the commands and windows share. Active time,
-- timestamps, character names, start zones, item rules and how items were
-- priced as the player reads them, and the name of the zone the player is
-- in. GetMoneyString formats money; money that can be a loss, or missing,
-- and money in a table's narrow cells need the helpers here.

local _, ns = ...

local COPPER_PER_SILVER = 100
local COPPER_PER_GOLD = 10000

-- Active time in seconds as "h:mm:ss".
function ns.activeTimeText(seconds)
  local hours = math.floor(seconds / 3600)
  local minutes = math.floor(seconds % 3600 / 60)
  return ("%d:%02d:%02d"):format(hours, minutes, seconds % 60)
end

-- An amount of money with its smaller coins dropped: copper from 1 gold
-- up, and silver too from 100 gold up, so that it fits a narrow cell and a
-- figure that changes every few seconds keeps its width.
local function shortened(copper)
  if copper >= 100 * COPPER_PER_GOLD then
    return copper - copper % COPPER_PER_GOLD
  elseif copper >= COPPER_PER_GOLD then
    return copper - copper % COPPER_PER_SILVER
  end
  return copper
end

-- Money with a minus sign for a loss, since GetMoneyString takes no
-- negative amount, shortened when `short` is true. Nil, a figure a session
-- stored before it was counted doesn't have, reads "—".
local function moneyText(copper, short)
  if copper == nil then
    return "—"
  end
  local sign = copper < 0 and "-" or ""
  copper = math.abs(copper)
  if short then
    copper = shortened(copper)
  end
  return sign .. GetMoneyString(copper)
end

-- Money that can be a loss, such as net gold, or missing, in full.
function ns.signedMoneyText(copper)
  return moneyText(copper, false)
end

-- Money for a table cell, the LibDataBroker feed or anything else narrow:
-- "1g 20s" for 1g 20s 5c, "123g" for 123g 45s, in full under 1 gold. A
-- loss and nil read as ns.signedMoneyText's.
function ns.shortMoneyText(copper)
  return moneyText(copper, true)
end

-- A moment, such as a session's start or stop, in seconds since the epoch,
-- as "2026-11-29 18:05".
function ns.timestampText(seconds)
  return date("%Y-%m-%d %H:%M", seconds)
end

-- A moment for a table cell: "11-29 18:05" in the current year, the date
-- alone, "2025-11-29", in an earlier one.
function ns.shortTimestampText(seconds)
  if date("%Y", seconds) == date("%Y") then
    return date("%m-%d %H:%M", seconds)
  end
  return date("%Y-%m-%d", seconds)
end

-- A character as the player reads it. The tracker keys characters
-- "Name-Realm"; Forever has no realms in the usual sense and GetRealmName()
-- comes back empty, which leaves "Name-": show the name alone then. The key
-- itself stays as stored.
function ns.characterText(character)
  return (character:gsub("%-$", ""))
end

-- A session's start zone as the player reads it: "Unknown" when the
-- tracker has none.
function ns.startZoneText(zone)
  return zone or "Unknown"
end

-- The zone the player is in, for the session's start zone: the map
-- instance name (inside an instance, the instance), else the zone text
-- (research/2026-11-27-opened-items-reload-and-zone.md, section 4). Nil
-- when neither can be read.
function ns.currentZone()
  for _, read in ipairs({ GetRealZoneText, GetZoneText }) do
    local zone = read()
    if zone ~= nil and not ns.isSecret(zone) and zone ~= "" then
      return zone
    end
  end
  return nil
end

-- A price source as the player reads it beside an item: the short label
-- it registered with (Kezan.lua, ns.registerPriceSource), or its id when
-- this build has no such source, as for a session stored with a source
-- since removed.
local function sourceText(id)
  if ns.priceSources[id] then
    return ns.priceSourceShortLabel(id)
  end
  return id
end

-- The source in full for a tooltip: the short label, and the long one
-- after it when they differ, "TSM (TradeSkillMaster)", which also says
-- what Auctionator's asterisk stands for.
local function sourceExplanation(id)
  local text = sourceText(id)
  if ns.priceSources[id] then
    local label = ns.priceSourceLabel(id)
    if label ~= text then
      return ("%s (%s)"):format(text, label)
    end
  end
  return text
end

-- An item rule as the player reads it (see Core/ItemRules.lua): "Vendor
-- value", "Fixed: 1g 20s" or "Ignored".
function ns.ruleText(rule)
  if rule.kind == "fixed" then
    return "Fixed: " .. GetMoneyString(rule.copper)
  elseif rule.kind == "ignore" then
    return "Ignored"
  end
  return "Vendor value"
end

local SHORT_PRICING = {
  vendor = "Vendor", fixed = "Fixed", ignored = "Ignored", unpriced = "Unpriced", disenchant = "Disenchant",
}

-- How an item was priced, in short, for a column: "Auctionator, 2d",
-- "Auctionator, today", "TSM", "Vendor", "Fixed", "Ignored", "Unpriced"
-- or "Disenchant".
-- pricing: as the tracker gives it; detail: a table with the price
-- detail's source, ageDays and rule, such as a session detail's item. An
-- item stored before price detail has no source and reads "AH".
function ns.pricedText(pricing, detail)
  if SHORT_PRICING[pricing] then
    return SHORT_PRICING[pricing]
  end
  local text = detail.source and sourceText(detail.source) or "AH"
  if detail.ageDays == 0 then
    return text .. ", today"
  elseif detail.ageDays then
    return ("%s, %dd"):format(text, detail.ageDays)
  elseif pricing == "stale" then
    return text .. ", stale"
  end
  return text
end

local function ageText(ageDays)
  if ageDays == 0 then
    return "seen today"
  elseif ageDays == 1 then
    return "seen 1 day ago"
  end
  return ("seen %d days ago"):format(ageDays)
end

-- How an item was priced, in full, for a tooltip line; arguments as
-- ns.pricedText.
function ns.pricedExplanation(pricing, detail)
  if pricing == "ah" or pricing == "stale" then
    local text = pricing == "stale" and "Stale AH value" or "AH value"
    if detail.source then
      text = text .. " from " .. sourceExplanation(detail.source)
    end
    if detail.ageDays then
      return ("%s, %s."):format(text, ageText(detail.ageDays))
    elseif pricing == "stale" then
      return text .. ", of unknown age."
    end
    return text .. "."
  elseif pricing == "vendor" then
    return detail.rule and "Vendor value, by your item rule." or "Vendor value."
  elseif pricing == "fixed" then
    return "Fixed price, by your item rule."
  elseif pricing == "ignored" then
    return "Ignored by your item rule, so it counts as 0."
  elseif pricing == "disenchant" then
    return "Disenchant value: the materials it is expected to give, each at its own value."
  elseif detail.rule then
    return "Unpriced: your item rule asks for the vendor value, and the item has none."
  end
  return "Unpriced: no AH value or vendor value."
end
