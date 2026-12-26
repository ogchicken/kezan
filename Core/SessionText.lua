-- Session core (ADR 0003): a session and its pricing as text, for the
-- player to read or to copy out of the game. Plain functions over what the
-- tracker gives; the in-game layer passes in what only the client can
-- format, such as a price source's label and a timestamp. Money here is
-- plain text (Money.text), so that a copied session pastes into Discord
-- or a forum as it reads.

local _, ns = ...

local SessionText = {}

-- How many of a session's items the copied text lists.
local TOP_ITEMS = 5

-- The price source id of no price source, as the tracker gives it.
local NONE = "none"

-- Active time in seconds as "h:mm:ss".
function SessionText.activeTime(seconds)
  local hours = math.floor(seconds / 3600)
  local minutes = math.floor(seconds % 3600 / 60)
  return ("%d:%02d:%02d"):format(hours, minutes, seconds % 60)
end

-- A span of time that is an estimate rather than a clock, such as an ETA,
-- the time to the next level or hours of farming: "45m", "6h 20m", "6h",
-- "3d 4h" from 48 hours. Rounded up to the minute, so that what is nearly
-- done never reads 0. Active time reads as a clock instead (activeTime).
function SessionText.duration(seconds)
  local minutes = math.max(1, math.ceil(seconds / 60))
  if minutes < 60 then
    return ("%dm"):format(minutes)
  end
  local hours = math.floor(minutes / 60)
  if hours < 48 then
    local rest = minutes % 60
    if rest == 0 then
      return ("%dh"):format(hours)
    end
    return ("%dh %dm"):format(hours, rest)
  end
  local days = math.floor(hours / 24)
  if hours % 24 == 0 then
    return ("%dd"):format(days)
  end
  return ("%dd %dh"):format(days, hours % 24)
end

-- A dungeon run's time, "11m 40s", or "1h 05m" from an hour.
function SessionText.runTime(seconds)
  local minutes = math.floor(seconds / 60)
  if minutes < 60 then
    return ("%dm %02ds"):format(minutes, seconds % 60)
  end
  return ("%dh %02dm"):format(math.floor(minutes / 60), minutes % 60)
end

local SHORT_PRICING = {
  vendor = "Vendor", fixed = "Fixed", ignored = "Ignored", unpriced = "Unpriced", disenchant = "Disenchant",
}

-- How an item was priced, in short: "Auctionator, 2d", "Auctionator,
-- today", "TSM", "Vendor", "Slow seller", "Fixed", "Ignored", "Unpriced",
-- "Disenchant", or "Rule 83%" for a realised rule, whatever it was priced
-- at before the rule took its share. pricing: as the tracker gives it;
-- item: a table with the price detail's source, ageDays, slowSeller, rule
-- and rulePercent, such as a session detail's item; sourceLabel(id): the
-- label to show for a price source. An item stored before price detail
-- has no source and reads "AH".
function SessionText.pricedText(pricing, item, sourceLabel)
  if item.doubt then
    return "Check price"
  end
  if item.rule == "realised" and item.rulePercent then
    return ("Rule %d%%"):format(item.rulePercent)
  end
  if pricing == "vendor" and item.slowSeller then
    return "Slow seller"
  end
  if SHORT_PRICING[pricing] then
    return SHORT_PRICING[pricing]
  end
  local text = item.source and sourceLabel(item.source) or "AH"
  if item.ageDays == 0 then
    return text .. ", today"
  elseif item.ageDays then
    return ("%s, %dd"):format(text, item.ageDays)
  elseif pricing == "stale" then
    return text .. ", stale"
  end
  return text
end

-- Sales per day as read: one decimal below 10 ("3.2"), "<0.1" for fewer
-- than that but some, "0" for none, and whole numbers from 10 up
-- ("11960").
local function perDayText(soldPerDay)
  if soldPerDay == 0 then
    return "0"
  elseif soldPerDay < 0.05 then
    return "<0.1"
  elseif soldPerDay < 9.95 then
    return ("%.1f"):format(soldPerDay)
  end
  return ("%d"):format(math.floor(soldPerDay + 0.5))
end

-- A sale rate, a fraction from 0 to 1, as a whole percent: "12%", and
-- "<1%" for less than half a percent but more than none.
local function saleRateText(saleRate)
  local percent = math.floor(saleRate * 100 + 0.5)
  if percent == 0 and saleRate > 0 then
    return "<1%"
  end
  return ("%d%%"):format(percent)
end

-- How fast an item sells, from the saleRate and soldPerDay of its price
-- detail: "Sells 3.2/day · sale rate 12%", either half alone when only
-- it is known ("Sells 3.2/day", "Sale rate 12%"), or nil when neither is.
function SessionText.salesText(item)
  local parts = {}
  if item.soldPerDay then
    table.insert(parts, ("sells %s/day"):format(perDayText(item.soldPerDay)))
  end
  if item.saleRate then
    table.insert(parts, "sale rate " .. saleRateText(item.saleRate))
  end
  if #parts == 0 then
    return nil
  end
  local text = table.concat(parts, " · ")
  return text:sub(1, 1):upper() .. text:sub(2)
end

local function ahCutText(percent)
  if percent > 0 then
    return ("AH cut %d%%"):format(percent)
  end
  return "no AH cut"
end

-- With this many items the price source has no price for, and none it has
-- one for, it seems to have no prices at all, as before its first scan.
local NO_PRICES_FROM = 3

-- Whether it does: `without` items have none, `with` have one.
function SessionText.hasNoPrices(without, with)
  return with == 0 and without >= NO_PRICES_FROM
end

-- The GPH frame's line on how its number is priced, and whether it is a
-- warning: "Auctionator · AH cut 5% · 3 stale", a warning while any item
-- is stale, has no price or has one to check; with no price source, "Vendor
-- values only", always a warning. The cut makes room for a second warning,
-- and only the first two are said.
-- state: { priceSource (an id, or "none"), noPriceAddon (true when none
-- is loaded), sourceLabel(id), ahCut (a whole percent), staleItems (how
-- many of the session's items have a stale price), withPrice and
-- withoutPrice (how many the source has a price for, and hasn't though they
-- can be sold on the AH), toCheck (how many prices should be checked, see
-- Core/PriceDoubt.lua) }, the last three 0 when nil.
function SessionText.pricedBy(state)
  if state.priceSource == NONE then
    if state.noPriceAddon then
      return "Vendor values only: no price addon", true
    end
    return "Vendor values only: price source None", true
  end
  local source, without = state.sourceLabel(state.priceSource), state.withoutPrice or 0
  if SessionText.hasNoPrices(without, state.withPrice or 0) then
    return ("%s has no prices for your loot yet"):format(source), true
  end
  local warnings = {}
  for _, warning in ipairs({
    { count = state.toCheck or 0, text = "%d to check" },
    { count = without, text = "%d without a price" },
    { count = state.staleItems, text = "%d stale" },
  }) do
    if warning.count > 0 and #warnings < 2 then
      table.insert(warnings, warning.text:format(warning.count))
    end
  end
  local parts = { source }
  if #warnings < 2 then
    table.insert(parts, ahCutText(state.ahCut))
  end
  for _, warning in ipairs(warnings) do
    table.insert(parts, warning)
  end
  return table.concat(parts, " · "), #warnings > 0
end

-- Money that can be missing, as a figure a session stored before it was
-- counted is: "—".
local function moneyText(copper)
  if copper == nil then
    return "—"
  end
  return ns.Money.text(copper)
end

-- A session's costs: its spending and the value of its consumables used.
-- Nil for a session stored before either was counted.
local function costs(detail)
  if detail.spent == nil and detail.consumedValue == nil then
    return nil
  end
  return (detail.spent or 0) + (detail.consumedValue or 0)
end

-- An item's name from its link, "[Silk Cloth]" read as "Silk Cloth": a
-- link's escape codes paste as noise outside the game.
local function itemName(link)
  return link:match("|h%[(.-)%]|h") or link
end

local function itemLine(rank, item, sourceLabel)
  local name = itemName(item.link)
  if item.quantity > 1 then
    name = ("%s x%d"):format(name, item.quantity)
  end
  return ("%d. %s: %s (%s)"):format(rank, name, ns.Money.text(item.value),
    SessionText.pricedText(item.pricing, item, sourceLabel))
end

local STALE_PRICES_TEXT = {
  use = "stale prices used",
  vendor = "stale prices give way to the vendor value",
}

-- A count and its noun, "1 kill" or "2 kills".
local function counted(count, noun)
  return ("%d %s%s"):format(count, noun, count == 1 and "" or "s")
end

-- A raid night's lines (see Raid.summary): its pulls, kills, wipes and
-- deaths, its cost per boss when a boss died, and each boss's pulls and
-- cost.
local function raidLines(detail)
  local raid = detail.raid
  local lines = {
    ("Raid night: %s · %s: %s, %s · %s"):format(raid.instance or detail.startZone or "Unknown",
      counted(raid.pulls, "pull"), counted(raid.bossKills, "kill"), counted(raid.wipes, "wipe"),
      raid.deaths and counted(raid.deaths, "death") or "deaths unknown"),
  }
  if raid.costPerBoss then
    table.insert(lines, "Cost per boss: " .. ns.Money.text(raid.costPerBoss))
  end
  for _, encounter in ipairs(raid.encounters) do
    table.insert(lines, ("%s: %s (%s), %s"):format(encounter.name or "Unknown boss", counted(encounter.pulls, "pull"),
      counted(encounter.kills, "kill"), ns.Money.text(encounter.cost)))
  end
  table.insert(lines, "Between pulls: " .. (raid.betweenPulls.cost and ns.Money.text(raid.betweenPulls.cost)
    or "cost unknown"))
  return lines
end

local function settingsLine(settings)
  local source = "no price source"
  if settings.priceSource ~= NONE then
    source = settings.sourceLabel(settings.priceSource)
  end
  return ("Price settings now: %s · %s · %s"):format(source, ahCutText(settings.ahCut),
    STALE_PRICES_TEXT[settings.stalePrices] or settings.stalePrices)
end

-- A session's kills and gathering nodes as one line of plain text: "Kills:
-- 12 (30/h), 1g 20s per kill · Nodes: 3", each part only when it is
-- above 0. Nil when there is neither, as in a session stored before kills
-- were counted.
function SessionText.killsLine(detail)
  local parts = {}
  if (detail.kills or 0) > 0 then
    table.insert(parts, ("Kills: %d (%s/h), %s per kill"):format(detail.kills,
      ns.Money.rateText(detail.killsPerHour, detail.kills), moneyText(detail.valuePerKill)))
  end
  if (detail.nodes or 0) > 0 then
    table.insert(parts, ("Nodes: %d"):format(detail.nodes))
  end
  if #parts == 0 then
    return nil
  end
  return table.concat(parts, " · ")
end

-- How each income source (Core/Sources.lua) reads in the copied text.
local SOURCE_TEXT = {
  mobs = "mobs", skinning = "skinning", pickpocket = "pick pocket", herbalism = "herbalism",
  mining = "mining", nodes = "other nodes", fishing = "fishing", other = "other",
}

-- Money in whole gold from 1 gold up ("41g"), whole silver under it
-- ("35s"), copper under 1 silver: a share of a session, where the
-- smaller coins are noise.
local function wholeText(copper)
  if copper < 0 then
    return "-" .. wholeText(-copper)
  elseif copper >= 10000 then
    return ns.Money.text(copper - copper % 10000)
  elseif copper >= 100 then
    return ns.Money.text(copper - copper % 100)
  end
  return ns.Money.text(copper)
end

-- A session's income by source as one line of plain text, most first,
-- "other" last, each in whole gold: "Sources: mobs 41g · herbalism 23g ·
-- skinning 12g · pick pocket 8g". Nil when the session has no sources, as
-- one stored before they were kept, or no loot.
function SessionText.sourcesLine(detail)
  local parts = {}
  for _, source in ipairs(detail.sources or {}) do
    if source.value > 0 then
      table.insert(parts, ("%s %s"):format(SOURCE_TEXT[source.kind] or source.kind, wholeText(source.value)))
    end
  end
  if #parts == 0 then
    return nil
  end
  return "Sources: " .. table.concat(parts, " · ")
end

-- A session's dungeon runs (Runs.summary), a line per dungeon: "Zul'Farrak:
-- 5 runs, 4 complete · median 3g 90s net in 11m 40s", the medians only
-- when there are any. None for a session with no runs.
local function runLines(detail)
  local lines = {}
  for _, dungeon in ipairs(detail.runs and detail.runs.dungeons or {}) do
    local line = ("%s: %s, %d complete"):format(dungeon.name or "Unknown dungeon", counted(dungeon.runs, "run"),
      dungeon.complete)
    if dungeon.medianNet then
      line = ("%s · median %s net in %s"):format(line, ns.Money.text(dungeon.medianNet),
        SessionText.runTime(dungeon.medianTime))
    end
    table.insert(lines, line)
  end
  return lines
end

-- A session as plain text, one figure per line: its start zone and
-- character, its note when it has one, its start and active time, when
-- it was re-priced if it was, its figures from raw gold to net GPH, with
-- its Reals before the total when it has any, its other gold when it has
-- any, its kills and nodes when it has any, its income by source when it
-- has any, its dungeon runs, a raid night's pulls and cost per boss, its
-- top 5 items with their value and how they were priced, what of its haul
-- is safe and what needs the AH (Core/Haul.lua), what became of its loot
-- when the in-game layer added it (detail.outcomes, Outcomes.line), and
-- the price settings now. detail: a session detail as the tracker gives
-- it, of a
-- stopped session or of the current one, which reads "in progress".
-- settings: { priceSource (an id, or "none"), sourceLabel(id), ahCut,
-- stalePrices, timestamp(seconds), a moment as the player reads it,
-- character, optional, the session's as the player reads it }.
function SessionText.of(detail, settings)
  local lines = {
    ("Kezan session%s: %s, %s"):format(detail.current and " (in progress)" or "",
      detail.startZone or "Unknown", settings.character or ns.Characters.displayName({}, detail.character)),
  }
  if detail.note then
    table.insert(lines, "Note: " .. detail.note)
  end
  table.insert(lines, ("Started %s, active time %s"):format(settings.timestamp(detail.startedAt),
    SessionText.activeTime(detail.activeTime)))
  if detail.repricedAt then
    table.insert(lines, ("Re-priced %s"):format(settings.timestamp(detail.repricedAt)))
  end
  table.insert(lines, "Raw gold: " .. moneyText(detail.rawGold))
  table.insert(lines, "Looted item value: " .. moneyText(detail.lootedItemValue))
  local realsLine = ns.Currency.copyLine(detail)
  if realsLine then
    table.insert(lines, realsLine)
  end
  for _, line in ipairs({
    "Total: " .. moneyText(detail.total),
    "GPH: " .. moneyText(detail.gph),
    "GPH w/o top drop: " .. moneyText(detail.gphWithoutTop),
    "Costs: " .. moneyText(costs(detail)),
    "Net gold: " .. moneyText(detail.net),
    "Net GPH: " .. moneyText(detail.netGph),
  }) do
    table.insert(lines, line)
  end
  local otherGold = ns.OtherGold.text(detail.otherGold, ns.Money.text)
  if otherGold then
    table.insert(lines, "Other gold: " .. otherGold)
  end
  local killsLine = SessionText.killsLine(detail)
  if killsLine then
    table.insert(lines, killsLine)
  end
  local sourcesLine = SessionText.sourcesLine(detail)
  if sourcesLine then
    table.insert(lines, sourcesLine)
  end
  for _, line in ipairs(runLines(detail)) do
    table.insert(lines, line)
  end
  if detail.raid then
    for _, line in ipairs(raidLines(detail)) do
      table.insert(lines, line)
    end
  end
  if #detail.items == 0 then
    table.insert(lines, "Top items: none")
  else
    table.insert(lines, "Top items:")
    for rank = 1, math.min(TOP_ITEMS, #detail.items) do
      table.insert(lines, itemLine(rank, detail.items[rank], settings.sourceLabel))
    end
  end
  local haulLine = ns.Haul.line(ns.Haul.of(detail), ns.Money.text)
  if haulLine then
    table.insert(lines, haulLine)
  end
  local outcomesLine = ns.Outcomes.line(detail.outcomes, ns.Money.text)
  if outcomesLine then
    table.insert(lines, outcomesLine)
  end
  table.insert(lines, settingsLine(settings))
  return table.concat(lines, "\n")
end

-- The longest chat message the game sends, in bytes.
local CHAT_BYTES = 255

-- A session in one line for chat (/kz report): "Kezan: Felwood, 1h 2m
-- active, total 92g, net GPH 87g, top drop [Black Lotus] 40g". detail: a
-- session detail as the tracker gives it; the current session's reads "so
-- far". It goes by its note, else its start zone. A session stored before
-- net GPH was counted gives its GPH, and one of less than a minute "—". One
-- that rests on a price to check says so: ", 1 price to check".
-- Names are plain text, not links. The note, which the player wrote, is cut
-- where the line would be too long.
function SessionText.reportLine(detail)
  local figures = (", %s active%s, total %s, "):format(SessionText.duration(detail.activeTime),
    detail.current and " so far" or "", wholeText(detail.total))
  if detail.netGph then
    figures = figures .. "net GPH " .. wholeText(detail.netGph)
  elseif detail.gph then
    figures = figures .. "GPH " .. wholeText(detail.gph)
  else
    figures = figures .. "net GPH —"
  end
  if detail.topDropLink then
    figures = ("%s, top drop [%s] %s"):format(figures, itemName(detail.topDropLink), wholeText(detail.topDropValue))
  end
  if detail.doubtfulItems then
    figures = ("%s, %d %s to check"):format(figures, #detail.doubtfulItems,
      #detail.doubtfulItems == 1 and "price" or "prices")
  end
  local start = "Kezan: "
  local name = detail.note or detail.startZone or "Unknown zone"
  local length = ns.SessionNote.MAX_CHARACTERS
  while #start + #name + #figures > CHAT_BYTES and length > 0 do
    length = length - 1
    name = ns.SessionNote.firstCharacters(name, length)
  end
  return start .. name .. figures
end

ns.SessionText = SessionText
