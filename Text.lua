-- In-game layer: text the commands and windows share. Active time,
-- timestamps, character names, start zones, item rules and how items were
-- priced as the player reads them, and the name of the zone the player is
-- in. GetMoneyString formats money; only money that can be a loss, or
-- missing, needs the helper here.

local _, ns = ...

-- Active time in seconds as "h:mm:ss".
function ns.activeTimeText(seconds)
  local hours = math.floor(seconds / 3600)
  local minutes = math.floor(seconds % 3600 / 60)
  return ("%d:%02d:%02d"):format(hours, minutes, seconds % 60)
end

-- Money that can be a loss, such as net gold: a loss reads with a minus
-- sign, since GetMoneyString takes no negative amount. Nil, a figure a
-- session stored before it was counted doesn't have, reads "—".
function ns.signedMoneyText(copper)
  if copper == nil then
    return "—"
  elseif copper < 0 then
    return "-" .. GetMoneyString(-copper)
  end
  return GetMoneyString(copper)
end

-- A moment, such as a session's start or stop, in seconds since the epoch,
-- as "2026-11-29 18:05".
function ns.timestampText(seconds)
  return date("%Y-%m-%d %H:%M", seconds)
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

-- A price source as the player reads it: the label it registered with
-- (Kezan.lua, ns.registerPriceSource), or its id when this build has no
-- such source, as for a session stored with a source since removed.
local function sourceText(id)
  if ns.priceSources[id] then
    return ns.priceSourceLabel(id)
  end
  return id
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

-- How an item was priced, in short, for a column: "Auctionator, 2 d",
-- "TSM", "Vendor", "Fixed", "Ignored", "Unpriced" or "Disenchant".
-- pricing: as the tracker gives it; detail: a table with the price
-- detail's source, ageDays and rule, such as a session detail's item. An
-- item stored before price detail has no source and reads "AH".
function ns.pricedText(pricing, detail)
  if SHORT_PRICING[pricing] then
    return SHORT_PRICING[pricing]
  end
  local text = detail.source and sourceText(detail.source) or "AH"
  if detail.ageDays then
    return ("%s, %d d"):format(text, detail.ageDays)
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
      text = text .. " from " .. sourceText(detail.source)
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
