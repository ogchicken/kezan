-- In-game layer: drops across session time as the player sees them
-- (#74, Core/SessionTime.lua):
-- - every session detail (UI/SessionDetail.lua) gets an Over time tab: one
--   row per quarter hour of active time, "0–15 min", with its active
--   time, kills, GPH in that quarter hour at the session's item values,
--   and the corpses that gave any item per 100 kills. Hovering a row
--   says it in full. A session stored before quarter hours were kept has
--   no tab; the current session always has it;
-- - a mob's drill-down (UI/DropTable.lua) gets an "Over session time"
--   block: across the sessions it shows, the corpses that gave any item
--   per 100 kills in the bands 0–15, 15–30, 30–60 and 60+ minutes of a
--   session, with the kills behind each, and a verdict: the first band
--   against the last band with 50 kills or more (else the last with any),
--   by a two-proportion z-test, or Fisher's exact test on few corpses. It
--   counts corpses, not value, so that a price move can't fake a
--   decline. Hovering the block says so.
-- It reads nothing but the tracker's session details and drop tables.

local _, ns = ...

local FIGURE_HEIGHT = 16
local LABEL_WIDTH = 110
local BAND_WIDTH = 100

-- The verdicts' colours: grey while nothing can be told, the stale
-- colour for fewer drops late, green for more.
local VERDICT_COLORS = {
  [ns.SessionTime.TOO_FEW] = { r = 0.6, g = 0.6, b = 0.6 },
  [ns.SessionTime.NO_CHANGE] = { r = 1, g = 1, b = 1 },
  [ns.SessionTime.FEWER_LATE] = ns.PRICING_COLORS.stale,
  [ns.SessionTime.MORE_LATE] = { r = 0.25, g = 0.75, b = 0.25 },
}

local function newText(parent, role, width, justify)
  local text = ns.text(parent, role)
  text:SetWidth(width)
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

local function killsText(kills)
  return kills == 1 and "1 kill" or ("%d kills"):format(kills)
end

-- The Over time tab. Its columns, as UI/ListView.lua's, reading a row of
-- detail.overTime (SessionTime.rows).
local COLUMNS = {
  { heading = "Session time", width = 110, justify = "LEFT", text = function(row) return row.label end },
  {
    heading = "Active", width = 60, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
  },
  { heading = "Kills", width = 50, justify = "RIGHT", text = function(row) return tostring(row.kills) end },
  {
    heading = "GPH", width = 100, justify = "RIGHT", text = function(row) return ns.shortMoneyText(row.gph) end,
    barValue = function(row) return row.gph end,
  },
  {
    heading = "Drops/100 kills", width = 100, justify = "RIGHT",
    text = function(row) return ns.SessionTime.per100Text(row.corpsesPer100) end,
  },
}

local function showRowTooltip(row)
  local shown = row.element
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(shown.label .. " of the session")
  GameTooltip:AddLine(("Loot worth %s in %s of active time: %s an hour"):format(ns.signedMoneyText(shown.value),
    ns.activeTimeText(shown.activeTime), ns.signedMoneyText(shown.gph)), 1, 1, 1, true)
  if shown.kills > 0 then
    -- A session kept before corpses went with their kills can hold more.
    local corpses = math.min(shown.corpses, shown.kills)
    GameTooltip:AddLine(shown.kills == 1
      and ("1 kill, which %s"):format(corpses > 0 and "gave an item" or "gave no item")
      or ("%s, %d of them gave an item"):format(killsText(shown.kills), corpses), 1, 1, 1)
  end
  GameTooltip:AddLine("Drops/100 kills: corpses that gave any item, per 100 kills. Items are valued at the"
    .. " session's item values.", 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end

local function initRow(row, element)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS)
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", showRowTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.element = element
  ns.ListView.fill(row.cells, COLUMNS, element)
end

ns.addSessionDetailTab({
  id = "overTime", label = "Over time",
  columns = COLUMNS,
  initRow = initRow,
  shown = function(detail) return detail.overTime ~= nil or detail.current end,
  empty = function() return "Nothing killed or looted yet." end,
  elements = function(detail) return detail.overTime or {} end,
})

-- The drill-down's block: a heading row of bands, then each band's drops
-- per 100 kills and its kills, then the verdict.
local BAND_ROWS = {
  { label = "Drops/100 kills", text = function(band) return ns.SessionTime.per100Text(band.per100) end },
  { label = "Kills", text = function(band) return tostring(band.kills) end },
}

local function showBlockTooltip(frame)
  local overTime = frame.overTime
  GameTooltip:SetOwner(frame, "ANCHOR_TOP")
  GameTooltip:SetText("Over session time")
  GameTooltip:AddLine("Drops/100 kills: corpses that gave any item, per 100 kills, by how long the session"
    .. " had run. Corpses are counted, not value, so price moves can't fake a decline.", 1, 1, 1, true)
  if overTime and overTime.compared then
    GameTooltip:AddLine(("The verdict compares %s with %s: under 50 kills in either is too few to tell."):format(
      overTime.bands[1].label, overTime.bands[overTime.compared].label), 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

ns.addDropDetailBlock({
  id = "overTime",
  kinds = { mob = true },
  build = function(frame)
    -- In line with the figures above it and the table under it.
    local body = CreateFrame("Frame", nil, frame)
    ns.onDesign(function(design)
      body:SetPoint("TOPLEFT", design.table.inset, 0)
      body:SetPoint("BOTTOMRIGHT")
    end)
    local title = newText(body, "label", LABEL_WIDTH)
    title:SetPoint("TOPLEFT")
    title:SetText("Over session time")
    frame.headings, frame.cells = {}, {}
    for place = 1, 4 do
      local heading = newText(body, "label", BAND_WIDTH, "RIGHT")
      heading:SetPoint("TOPLEFT", LABEL_WIDTH + (place - 1) * BAND_WIDTH, 0)
      frame.headings[place] = heading
    end
    for rowIndex, bandRow in ipairs(BAND_ROWS) do
      local y = -rowIndex * FIGURE_HEIGHT
      local label = newText(body, "label", LABEL_WIDTH)
      label:SetPoint("TOPLEFT", 0, y)
      label:SetText(bandRow.label)
      frame.cells[rowIndex] = {}
      for place = 1, 4 do
        local cell = newText(body, "value", BAND_WIDTH, "RIGHT")
        cell:SetPoint("TOPLEFT", LABEL_WIDTH + (place - 1) * BAND_WIDTH, y)
        frame.cells[rowIndex][place] = cell
      end
    end
    local verdictLabel = newText(body, "label", LABEL_WIDTH)
    verdictLabel:SetPoint("TOPLEFT", 0, -(#BAND_ROWS + 1) * FIGURE_HEIGHT)
    verdictLabel:SetText("Verdict")
    frame.verdict = newText(body, "value", 4 * BAND_WIDTH)
    frame.verdict:SetPoint("TOPLEFT", LABEL_WIDTH, -(#BAND_ROWS + 1) * FIGURE_HEIGHT)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", showBlockTooltip)
    frame:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end,
  fill = function(frame, entry)
    local overTime = entry.overTime
    frame.overTime = overTime
    if not overTime then
      return 0
    end
    for place, band in ipairs(overTime.bands) do
      frame.headings[place]:SetText(band.label)
      for rowIndex, bandRow in ipairs(BAND_ROWS) do
        frame.cells[rowIndex][place]:SetText(bandRow.text(band))
      end
    end
    local verdict = overTime.verdict
    local color = VERDICT_COLORS[verdict]
    local text = ns.SessionTime.verdictText(verdict)
    frame.verdict:SetText(text:sub(1, 1):upper() .. text:sub(2))
    frame.verdict:SetTextColor(color.r, color.g, color.b)
    return (#BAND_ROWS + 2) * FIGURE_HEIGHT
  end,
})
