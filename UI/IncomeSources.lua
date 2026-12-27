-- In-game layer: a session's income by source as the player sees it
-- (Core/Sources.lua). Every session detail (UI/SessionDetail.lua), the
-- current one in the Session section and each stopped one, gets a
-- Sources tab: each source the loot came from (mob loot, skinning, Pick
-- Pocket, herbalism, mining, chests and other nodes, fishing) with its
-- value, its share of the session's loot (raw gold and looted item value;
-- Reals have figures of their own), its coin and its items' value,
-- most first, then Other, what came from no source Kezan could tell.
-- Hovering a row lists its items. A session stored before sources were
-- kept has no tab.
--
-- The zone page (UI/ZonePage.lua) shows its sources in the same words:
-- ns.incomeSourceText(kind), ns.incomeShareText(share) and
-- ns.addIncomeSourceLines(tooltip, source).

local _, ns = ...

-- How each source reads, and what its tooltip says it is.
local SOURCES = {
  mobs = { label = "Mob loot", about = "Corpses you looted, each a kill." },
  skinning = { label = "Skinning", about = "Corpses you skinned, whoever killed them." },
  pickpocket = { label = "Pick Pocket", about = "Mobs you picked the pockets of." },
  herbalism = { label = "Herbalism", about = "Herbs you gathered." },
  mining = { label = "Mining", about = "Veins you mined." },
  nodes = { label = "Chests and other nodes", about = "Chests and other objects opened with no gathering cast." },
  fishing = { label = "Fishing", about = "Fish and whatever else came up on the line." },
  other = {
    label = "Other",
    about = "Loot from no source Kezan could tell: won rolls, opened items' contents, and windows whose"
      .. " source the game hid.",
  },
}

-- How many of a source's items its tooltip lists.
local TOOLTIP_ITEMS = 8

-- A share from 0 to 1 as a whole percent: "41%", "<1%" for some but less
-- than half a percent, "—" when unknown.
function ns.incomeShareText(share)
  if not share then
    return "—"
  end
  local percent = math.floor(share * 100 + 0.5)
  if percent == 0 and share > 0 then
    return "<1%"
  end
  return ("%d%%"):format(percent)
end

-- A source as the player reads it.
function ns.incomeSourceText(kind)
  return SOURCES[kind] and SOURCES[kind].label or kind
end

-- The columns, as UI/ListView.lua's, reading a source row (Sources.list).
local COLUMNS = {
  { heading = "Source", width = 150, justify = "LEFT", text = function(row) return ns.incomeSourceText(row.kind) end },
  {
    heading = "Value", width = 100, justify = "RIGHT", text = function(row) return ns.shortMoneyText(row.value) end,
    barValue = function(row) return row.value end,
  },
  { heading = "Share", width = 50, justify = "RIGHT", text = function(row) return ns.incomeShareText(row.share) end },
  { heading = "Coin", width = 100, justify = "RIGHT", text = function(row) return ns.shortMoneyText(row.coin) end },
  {
    heading = "Items", width = 100, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.itemValue) end,
  },
}

-- A source row's tooltip: what it is, its items by value and its coin.
-- shown: as Sources.list, or a zone page's source (Core/ZonePage.lua).
function ns.addIncomeSourceLines(tooltip, shown)
  tooltip:SetText(ns.incomeSourceText(shown.kind))
  if SOURCES[shown.kind] then
    tooltip:AddLine(SOURCES[shown.kind].about, 0.6, 0.6, 0.6, true)
  end
  for index = 1, math.min(TOOLTIP_ITEMS, #shown.items) do
    local item = shown.items[index]
    tooltip:AddDoubleLine(("%s x%d"):format(item.link, item.quantity), ns.signedMoneyText(item.value),
      1, 1, 1, 1, 1, 1)
  end
  if #shown.items > TOOLTIP_ITEMS then
    tooltip:AddLine(("and %d more"):format(#shown.items - TOOLTIP_ITEMS), 0.6, 0.6, 0.6)
  end
  if shown.coin > 0 then
    tooltip:AddDoubleLine("Coin", ns.signedMoneyText(shown.coin), 1, 1, 1, 1, 1, 1)
  end
  if shown.value then
    tooltip:AddDoubleLine("Together", ns.signedMoneyText(shown.value), 1, 0.82, 0, 1, 1, 1)
  end
end

local function showTooltip(row)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  ns.addIncomeSourceLines(GameTooltip, row.element)
  GameTooltip:Show()
end

local function initRow(row, element)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS)
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.element = element
  ns.ListView.fill(row.cells, COLUMNS, element)
end

ns.addSessionDetailTab({
  id = "sources", label = "Sources",
  columns = COLUMNS,
  initRow = initRow,
  shown = function(detail) return detail.sources ~= nil end,
  empty = function(detail)
    if detail.current then
      return "No loot yet."
    end
    return "No loot in this session."
  end,
  elements = function(detail) return detail.sources end,
})
