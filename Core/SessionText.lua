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

local SHORT_PRICING = {
  vendor = "Vendor", fixed = "Fixed", ignored = "Ignored", unpriced = "Unpriced", disenchant = "Disenchant",
}

-- How an item was priced, in short: "Auctionator, 2d", "Auctionator,
-- today", "TSM", "Vendor", "Fixed", "Ignored", "Unpriced" or
-- "Disenchant". pricing: as the tracker gives it; item: a table with the
-- price detail's source and ageDays, such as a session detail's item;
-- sourceLabel(id): the label to show for a price source. An item stored
-- before price detail has no source and reads "AH".
function SessionText.pricedText(pricing, item, sourceLabel)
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

local function ahCutText(percent)
  if percent > 0 then
    return ("AH cut %d%%"):format(percent)
  end
  return "no AH cut"
end

-- The GPH frame's line on how its number is priced, and whether it is a
-- warning: "Auctionator · AH cut 5% · 3 stale", a warning while any item
-- is stale; with no price source, "Vendor values only", always a warning.
-- state: { priceSource (an id, or "none"), noPriceAddon (true when none
-- is loaded), sourceLabel(id), ahCut (a whole percent), staleItems (how
-- many of the session's items have a stale price) }.
function SessionText.pricedBy(state)
  if state.priceSource == NONE then
    if state.noPriceAddon then
      return "Vendor values only: no price addon", true
    end
    return "Vendor values only: price source None", true
  end
  local parts = { state.sourceLabel(state.priceSource), ahCutText(state.ahCut) }
  if state.staleItems > 0 then
    table.insert(parts, ("%d stale"):format(state.staleItems))
  end
  return table.concat(parts, " · "), state.staleItems > 0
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

-- A character key as the player reads it: "Name-Realm", or the name alone
-- when the realm is empty (see Text.lua, ns.characterText).
local function characterText(character)
  return (character:gsub("%-$", ""))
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

local function settingsLine(settings)
  local source = "no price source"
  if settings.priceSource ~= NONE then
    source = settings.sourceLabel(settings.priceSource)
  end
  return ("Price settings now: %s · %s · %s"):format(source, ahCutText(settings.ahCut),
    STALE_PRICES_TEXT[settings.stalePrices] or settings.stalePrices)
end

-- A session as plain text, one figure per line: its start zone and
-- character, its note when it has one, its start and active time, when
-- it was re-priced if it was, its figures from raw gold to net GPH, its
-- top 5 items with their value and how they were priced, and the price
-- settings now. detail: a session detail as the tracker gives it, of a
-- stopped session or of the current one, which reads "in progress".
-- settings: { priceSource (an id, or "none"), sourceLabel(id), ahCut,
-- stalePrices, timestamp(seconds), a moment as the player reads it }.
function SessionText.of(detail, settings)
  local lines = {
    ("Kezan session%s: %s, %s"):format(detail.current and " (in progress)" or "",
      detail.startZone or "Unknown", characterText(detail.character)),
  }
  if detail.note then
    table.insert(lines, "Note: " .. detail.note)
  end
  table.insert(lines, ("Started %s, active time %s"):format(settings.timestamp(detail.startedAt),
    SessionText.activeTime(detail.activeTime)))
  if detail.repricedAt then
    table.insert(lines, ("Re-priced %s"):format(settings.timestamp(detail.repricedAt)))
  end
  for _, line in ipairs({
    "Raw gold: " .. moneyText(detail.rawGold),
    "Looted item value: " .. moneyText(detail.lootedItemValue),
    "Total: " .. moneyText(detail.total),
    "GPH: " .. moneyText(detail.gph),
    "GPH w/o top drop: " .. moneyText(detail.gphWithoutTop),
    "Costs: " .. moneyText(costs(detail)),
    "Net gold: " .. moneyText(detail.net),
    "Net GPH: " .. moneyText(detail.netGph),
  }) do
    table.insert(lines, line)
  end
  if #detail.items == 0 then
    table.insert(lines, "Top items: none")
  else
    table.insert(lines, "Top items:")
    for rank = 1, math.min(TOP_ITEMS, #detail.items) do
      table.insert(lines, itemLine(rank, detail.items[rank], settings.sourceLabel))
    end
  end
  table.insert(lines, settingsLine(settings))
  return table.concat(lines, "\n")
end

ns.SessionText = SessionText
