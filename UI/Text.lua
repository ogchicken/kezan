-- In-game layer: text the commands and windows share. Active time and
-- other spans of time, how long ago something was, timestamps and days,
-- character names, start zones, item rules and how items were
-- priced as the player reads them, the name of the zone the player is in,
-- and a session as text to copy. The text the session core can build is
-- built there (Core/SessionText.lua); this file adds what only the client
-- knows, such as a price source's label.
--
-- Every amount of money the player reads is written here, and nowhere else
-- with the game's GetMoneyString: how much of it shows goes by where it is
-- (KEEPS below), and thousands are parted as the client's language has them.

local _, ns = ...

local COPPER_PER_SILVER = 100
local COPPER_PER_GOLD = 10000

local SECONDS_PER_MINUTE = 60
local SECONDS_PER_HOUR = 3600
local SECONDS_PER_DAY = 86400

-- Kezan reads time in two forms: a clock for active time, and hours and
-- minutes for an estimate. A moment past reads as how long ago it was.

-- Active time in seconds as "h:mm:ss" (Core/SessionText.lua).
function ns.activeTimeText(seconds)
  return ns.SessionText.activeTime(seconds)
end

-- An estimate's span of time, such as an ETA or the time to the next
-- level: "45m", "6h 20m", "3d 4h" (Core/SessionText.lua).
function ns.durationText(seconds)
  return ns.SessionText.duration(seconds)
end

-- How long ago a moment was: "just now", "5m ago", "3h ago", "2d ago".
function ns.agoText(seconds)
  local age = math.max(0, ns.now() - seconds)
  if age < 2 * SECONDS_PER_MINUTE then
    return "just now"
  elseif age < SECONDS_PER_HOUR then
    return ("%dm ago"):format(math.floor(age / SECONDS_PER_MINUTE))
  elseif age < SECONDS_PER_DAY then
    return ("%dh ago"):format(math.floor(age / SECONDS_PER_HOUR))
  end
  return ("%dd ago"):format(math.floor(age / SECONDS_PER_DAY))
end

-- Which coins an amount keeps, by where it is read: its silver while it is
-- below `silver` copper, its copper while it is below `copper`.
-- - full: a tooltip, a chat line, a setting. Every coin.
-- - short: a figure, a headline, a card, a table's cell. Two kinds of coin at
--   most, and gold alone from 100 gold, so that it fits, and so that a figure
--   that changes every few seconds keeps its width.
-- - whole: the narrowest cells, such as the Zones and Net worth tables'. One
--   kind of coin.
-- - feed: a panel of another addon's, whose width a copper would change
--   every few seconds.
local KEEPS = {
  full = { silver = math.huge, copper = math.huge },
  short = { silver = 100 * COPPER_PER_GOLD, copper = COPPER_PER_GOLD },
  whole = { silver = COPPER_PER_GOLD, copper = COPPER_PER_SILVER },
  feed = { silver = 100 * COPPER_PER_GOLD, copper = COPPER_PER_SILVER },
}

-- An amount as `keeps` has it. A loss has a minus sign, since GetMoneyString
-- takes no negative amount. Nil, a figure a session stored before it was
-- counted doesn't have, or a rate it is too soon for, reads "—".
local function moneyText(copper, keeps)
  if copper == nil then
    return "—"
  end
  local size = math.abs(copper)
  if size >= keeps.silver then
    size = size - size % COPPER_PER_GOLD
  elseif size >= keeps.copper then
    size = size - size % COPPER_PER_SILVER
  end
  return (copper < 0 and "-" or "") .. GetMoneyString(size, true)
end

-- Money in full: "1,234g 56s 7c".
function ns.signedMoneyText(copper)
  return moneyText(copper, KEEPS.full)
end

-- Money for a figure or a table's cell: "1,234g", "12g 34s", "56s 7c".
function ns.shortMoneyText(copper)
  return moneyText(copper, KEEPS.short)
end

-- Money for the narrowest cells: "45g" for 45g 23s, "23s", "7c".
function ns.wholeMoneyText(copper)
  return moneyText(copper, KEEPS.whole)
end

-- Money for the LibDataBroker feed (Integrations/DataBroker.lua).
function ns.feedMoneyText(copper)
  return moneyText(copper, KEEPS.feed)
end

-- What stands after an amount that rests on a price to check
-- (UI/PriceChecks.lua).
ns.CHECK_MARK = " ?"

-- The tone (UI/Design.lua) an amount is read in: the design's for a loss, or
-- `tone`, "value" unless given.
function ns.moneyTone(copper, tone)
  return copper and copper < 0 and "worse" or tone or "value"
end

-- A moment, such as a session's start or stop, in seconds since the epoch,
-- as "2026-11-29 18:05".
function ns.timestampText(seconds)
  return date("%Y-%m-%d %H:%M", seconds)
end

-- When a session was played, on one line: "2026-11-29 18:05 to 21:40",
-- "2026-11-29 22:40 to 2026-11-30 01:15" when it stopped on another day,
-- and "since 2026-11-29 18:05" for the current one, which has no stop.
function ns.playedText(startedAt, stoppedAt)
  if not stoppedAt then
    return "since " .. ns.timestampText(startedAt)
  end
  local isSameDay = date("%Y-%m-%d", startedAt) == date("%Y-%m-%d", stoppedAt)
  return ("%s to %s"):format(ns.timestampText(startedAt),
    isSameDay and date("%H:%M", stoppedAt) or ns.timestampText(stoppedAt))
end

-- A count with its noun: "1 kill", "3 kills"; `plural` when the noun
-- takes more than an s.
function ns.countText(count, singular, plural)
  return ("%d %s"):format(count, count == 1 and singular or (plural or singular .. "s"))
end

-- An item with how many of it, for one line of limited width: "16x [Silk
-- Cloth]", so that what a long name loses is never the count. One alone is its
-- link, unless `always`.
function ns.countedItemText(link, count, always)
  return (always or count > 1) and ("%dx %s"):format(count, link) or link
end

-- A moment for a table cell: "29 Nov 18:05" in the current year, the date
-- alone, "29 Nov 2025", in an earlier one. The month is a word, as two
-- numbers don't say which of them it is. Built from parts, as dayText is.
function ns.shortTimestampText(seconds)
  local isThisYear = date("%Y", seconds) == date("%Y", ns.now())
  return ("%d %s"):format(tonumber(date("%d", seconds)), date(isThisYear and "%b %H:%M" or "%b %Y", seconds))
end

-- A day with its weekday, for lists of nights and weeks: "Tue 8 Dec", and
-- "Tue 8 Dec 2025" in an earlier year. Built from parts, since the day of
-- the month without its leading zero has no portable date() format.
function ns.dayText(seconds)
  local text = ("%s %d %s"):format(date("%a", seconds), tonumber(date("%d", seconds)), date("%b", seconds))
  if date("%Y", seconds) ~= date("%Y", ns.now()) then
    text = text .. " " .. date("%Y", seconds)
  end
  return text
end

-- A moment within a week, for a night listed under its raid week: its
-- weekday and time, "Tue 20:05".
function ns.weekdayTimeText(seconds)
  return date("%a %H:%M", seconds)
end

-- A character as the player reads it, from its key: its first name, or its
-- full name where another character shares the first
-- (Core/Characters.lua). The key itself stays as stored.
function ns.characterText(character)
  return ns.Characters.displayName(ns.db, character)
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
    if not ns.isSecret(zone) and zone ~= nil and zone ~= "" then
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
-- value", "Fixed: 1g 20s", "Ignored" or "83% of its value".
function ns.ruleText(rule)
  if rule.kind == "fixed" then
    return "Fixed: " .. ns.signedMoneyText(rule.copper)
  elseif rule.kind == "ignore" then
    return "Ignored"
  elseif rule.kind == "realised" then
    return ("%d%% of its value"):format(rule.percent or 100)
  end
  return "Vendor value"
end

-- How an item was priced, in short, for a column: "Auctionator, 2d",
-- "Auctionator, today", "TSM", "Vendor", "Slow seller", "Fixed",
-- "Ignored", "Unpriced", "Disenchant" or "Rule 83%" (Core/SessionText.lua).
-- pricing: as the tracker gives it; detail: a table with the price
-- detail's source, ageDays and rule, such as a session detail's item. An
-- item stored before price detail has no source and reads "AH".
function ns.pricedText(pricing, detail)
  return ns.SessionText.pricedText(pricing, detail, sourceText)
end

-- The colour of each pricing mark, for the session detail's Priced column
-- and the frame's priced-by line.
ns.PRICING_COLORS = {
  ah = { r = 1, g = 1, b = 1 },
  stale = { r = 1, g = 0.6, b = 0.2 },
  vendor = { r = 1, g = 1, b = 1 },
  fixed = { r = 0.5, g = 0.8, b = 1 },
  ignored = { r = 0.6, g = 0.6, b = 0.6 },
  unpriced = { r = 0.6, g = 0.6, b = 0.6 },
  disenchant = { r = 0.8, g = 0.6, b = 1 },
}

-- Says in the tooltip of a session's row that the session rests on a price
-- to check, given its history row; nothing when it doesn't.
function ns.addSessionCheckLine(tooltip, row)
  local color = ns.PRICING_COLORS.stale
  if row.doubtful then
    tooltip:AddLine("It has a price to check, so its figures may rest on one absurd listing, and it sets no record."
      .. " Its detail names the item.", color.r, color.g, color.b, true)
  end
end

-- How the running session's number is priced, for the frame: "Auctionator
-- · AH cut 5% · 3 stale", or "Vendor values only: no price addon", and
-- whether to show it in the stale colour (Core/SessionText.lua). Read
-- after tracker:refresh, so that the stale count is current.
function ns.pricedByText()
  local tracker = ns.tracker
  local priceSource, noPriceAddon = tracker:priceSource()
  local counts, toCheck = tracker:pricingCounts()
  return ns.SessionText.pricedBy({
    priceSource = priceSource,
    noPriceAddon = noPriceAddon ~= nil,
    sourceLabel = sourceText,
    ahCut = tracker:ahCut(),
    staleItems = counts.stale or 0,
    withPrice = (counts.ah or 0) + (counts.stale or 0),
    withoutPrice = counts.noPrice,
    toCheck = toCheck,
  })
end

-- A session as plain text for the player to copy, from a session detail
-- as the tracker gives it, of a stopped session or of the current one
-- (Core/SessionText.lua), with the price settings now.
function ns.sessionCopyText(detail)
  local tracker = ns.tracker
  return ns.SessionText.of(detail, {
    priceSource = (tracker:priceSource()),
    sourceLabel = sourceText,
    ahCut = tracker:ahCut(),
    stalePrices = tracker:stalePrices(),
    timestamp = ns.timestampText,
    character = ns.characterText(detail.character),
  })
end

-- A price's age in whole days, as ns.agoText reads an age: "seen today",
-- "seen 2d ago".
local function ageText(ageDays)
  if ageDays == 0 then
    return "seen today"
  end
  return ("seen %dd ago"):format(ageDays)
end

-- How an item's value was found, in full, as ns.pricedExplanation says it
-- for an item no realised rule applies to: a realised rule's share is
-- said apart, so the rule here is a vendor, fixed or ignore rule.
local function valueExplanation(pricing, detail)
  local ruled = detail.rule ~= nil and detail.rule ~= "realised"
  if pricing == "ah" or pricing == "stale" then
    local text = pricing == "stale" and "Stale AH value" or "AH value"
    if detail.buyingPrice then
      text = text .. " with no AH cut (buying price)"
    end
    if detail.source then
      text = text .. " from " .. sourceExplanation(detail.source)
    end
    if detail.ageDays then
      return ("%s, %s."):format(text, ageText(detail.ageDays))
    end
    return text .. ", of unknown age."
  elseif pricing == "vendor" and detail.slowSeller then
    return "Vendor value, as a slow seller: its sale rate is below your threshold."
  elseif pricing == "vendor" and detail.belowVendor then
    return "Vendor value: a merchant pays more than the auction house would bring."
  elseif pricing == "vendor" and detail.noPrice then
    return "Vendor value: the price source has no price for it."
  elseif pricing == "vendor" then
    return ruled and "Vendor value, by your item rule." or "Vendor value."
  elseif pricing == "fixed" then
    return "Fixed price, by your item rule."
  elseif pricing == "ignored" then
    return "Ignored by your item rule, so it counts as 0."
  elseif pricing == "disenchant" then
    return "Disenchant value: the materials it is expected to give, each at its own value."
  elseif ruled then
    return "Unpriced: your item rule asks for the vendor value, and the item has none."
  end
  return "Unpriced: no AH value or vendor value."
end

-- How an item was priced, in full, for a tooltip line; arguments as
-- ns.pricedText. A realised rule says its percent, then how the value it
-- took its share of was found.
function ns.pricedExplanation(pricing, detail)
  local text = valueExplanation(pricing, detail)
  if detail.rule == "realised" and detail.rulePercent then
    return ("%d%% of its value, by your item rule. Without the rule: %s"):format(detail.rulePercent, text)
  end
  return text
end

-- The credit line of the price source an item's value came from, for a
-- tooltip that shows that value: nil unless the value is an AH value from
-- a source whose terms ask for credit (TradeSkillMaster, AHledger).
function ns.priceCredit(pricing, detail)
  if (pricing == "ah" or pricing == "stale") and detail and detail.source then
    return ns.priceSourceCredit(detail.source)
  end
  return nil
end

-- How fast an item sells, for a tooltip line: "Sells 3.2/day · sale rate
-- 12% (TSM region)", or nil when its sales are unknown. detail: a table
-- with the price detail's saleRate and soldPerDay. They come from
-- TradeSkillMaster, whose data terms ask for credit where it is shown.
function ns.salesText(detail)
  local text = ns.SessionText.salesText(detail)
  return text and text .. " (TSM region)"
end
