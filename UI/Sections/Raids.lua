-- In-game layer: the Raids section of the main window. It totals raid
-- nights by raid week: tracker:raidWeeks(), newest week first, each week
-- a row with its nights, pulls, kills, wipes, deaths, consumables used,
-- repairs and total cost, then a row per night, newest first, with its
-- instance, date and the same figures, in one ScrollBox list view. A raid
-- week starts at the weekly reset, which the game tells
-- (C_DateAndTime.GetSecondsUntilWeeklyReset); should it not, weeks run
-- from the session core's fallback (Raid.weekStart).
--
-- A row of choice buttons above the table, This character and All
-- characters, as the Zones section's, picks whose raid nights it counts;
-- the choice is not saved. Hovering a row shows its costs in full, other
-- spending included; clicking a night opens its session detail in the
-- History section, where its bosses and pulls are listed, and Back there
-- returns here. A week reads by the day it starts, "Week of Tue 8 Dec",
-- and a night by its weekday and time. Money cells are in whole gold
-- (ns.wholeMoneyText), in full in the row's tooltip.
--
-- The current raid night is not in it until it stops: it is in the
-- Session section, as the empty table says.
--
-- The table is rebuilt whenever the pane is shown (the section selected
-- or the window opened) and, while it is on screen, whenever the Zones
-- table would be (ns.refreshZones: a session stopped, discarded, deleted
-- or marked) and when a raid starts, pauses or restarts a session. It
-- reads nothing but the tracker's calls.
--
-- For other modules:
--   ns.refreshRaids() rebuilds the table if the section is on screen.

local _, ns = ...

local HEADING_HEIGHT = ns.ListView.HEADING_HEIGHT
local SCOPE_BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8

-- The week rows' colour, the game's normal (gold) text.
local WEEK_COLOR = { r = 1, g = 0.82, b = 0 }

local function counted(count, noun)
  return ("%d %s%s"):format(count, noun, count == 1 and "" or "s")
end

-- The columns, left to right, as UI/ListView.lua's, reading a week row or a
-- night row (Raid.weeks): a week has `nightList`. The Raid column is the
-- widest, for names such as Temple of Ahn'Qiraj; all fit the pane's 550
-- pixels beside the scroll bar.
local COLUMNS = {
  {
    heading = "Raid", width = 132, justify = "LEFT",
    text = function(row)
      if row.nightList then
        return "Week of " .. ns.dayText(row.weekStart)
      end
      return "   " .. ns.startZoneText(row.instance)
    end,
  },
  {
    heading = "Date", width = 56, justify = "LEFT",
    text = function(row)
      if row.nightList then
        return counted(row.nights, "night")
      end
      return ns.weekdayTimeText(row.startedAt)
    end,
  },
  { heading = "Pulls", width = 34, justify = "RIGHT", text = function(row) return tostring(row.pulls) end },
  { heading = "Kills", width = 30, justify = "RIGHT", text = function(row) return tostring(row.bossKills) end },
  { heading = "Wipes", width = 34, justify = "RIGHT", text = function(row) return tostring(row.wipes) end },
  {
    heading = "Deaths", width = 40, justify = "RIGHT",
    text = function(row) return row.deaths and tostring(row.deaths) or "—" end,
  },
  {
    heading = "Consumables", width = 68, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.consumedValue) end,
  },
  {
    heading = "Repairs", width = 50, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.repairs) end,
  },
  { heading = "Cost", width = 52, justify = "RIGHT", text = function(row) return ns.wholeMoneyText(row.cost) end },
}

local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No raid nights on this character yet.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No raid nights yet. A session started in a raid is one; so is /kz start raid.",
  },
}

local pane -- the section's pane, built with the main window
local scrollBox, noNights
local scopeButtons = {}
local scope = "all"

local function chosenScope()
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      return entry
    end
  end
end

-- The weeks and their nights as one list, each week before its nights.
local function rows()
  local list = {}
  for _, week in ipairs(ns.tracker:raidWeeks(chosenScope().character(), ns.nextWeeklyReset())) do
    table.insert(list, week)
    for _, night in ipairs(week.nightList) do
      table.insert(list, night)
    end
  end
  return list
end

-- Rebuilds the table. `retainScroll` keeps the scroll position, for a
-- refresh of the same view; a new scope starts at the top.
local function rebuild(retainScroll)
  local list = rows()
  scrollBox:SetDataProvider(CreateDataProvider(list), retainScroll and ScrollBoxConstants.RetainScrollPosition)
  local current = ns.tracker:currentSession()
  local running = current and ns.Raid.isRaidNight(current)
  noNights:SetText(running and "No raid nights yet: the current one shows here once stopped, and in the"
    .. " Session section until then." or chosenScope().empty)
  noNights:SetShown(#list == 0)
  for id, button in pairs(scopeButtons) do
    button:SetSelected(id == scope)
  end
end

local function showTooltip(owner)
  local row = owner.entry
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if row.nightList then
    GameTooltip:SetText("Raid week from " .. ns.timestampText(row.weekStart))
    GameTooltip:AddLine(("%s, %s"):format(counted(row.nights, "night"), counted(row.bossKills, "boss kill")), 1, 1, 1)
  else
    GameTooltip:SetText(ns.startZoneText(row.instance))
    GameTooltip:AddLine(("%s, %s"):format(ns.characterText(row.character), ns.timestampText(row.startedAt)), 1, 1, 1)
  end
  GameTooltip:AddLine(" ")
  for _, line in ipairs({
    { "Consumables used", row.consumedValue }, { "Repairs", row.repairs },
    { "Other spending", row.otherSpending }, { "Total cost", row.cost },
  }) do
    GameTooltip:AddDoubleLine(line[1], line[2] and GetMoneyString(line[2]) or "unknown", 1, 0.82, 0, 1, 1, 1)
  end
  GameTooltip:AddDoubleLine("Deaths", row.deaths and tostring(row.deaths) or "unknown", 1, 0.82, 0, 1, 1, 1)
  if not row.nightList then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click for its bosses and pulls.", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

-- Opens a night's session detail in the History section; a night deleted
-- since the table was built is gone from it, so the table is rebuilt.
local function openNight(row)
  local detail, reason = ns.tracker:sessionDetail(row.key)
  if not detail then
    ns.print(reason)
    rebuild(true)
    return
  end
  ns.openSessionDetail(detail, "raids")
end

-- Fills a table row from a week or a night. The ScrollBox recycles row
-- frames, so a frame gets its cells and handlers the first time it is
-- used.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    row.highlight = ns.addRowHighlight(row)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
      if not self.entry.nightList then
        openNight(self.entry)
      end
    end)
  end
  row.entry = entry
  -- A week row has a tooltip but opens nothing: only a night lights up.
  row.highlight:SetShown(not entry.nightList)
  for index, column in ipairs(COLUMNS) do
    local cell = row.cells[index]
    cell:SetText(column.text(entry))
    if entry.nightList then
      cell:SetTextColor(WEEK_COLOR.r, WEEK_COLOR.g, WEEK_COLOR.b)
    else
      cell:SetTextColor(1, 1, 1)
    end
  end
end

local function build()
  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(pane, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuild()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + BUTTON_GAP), 0)
    scopeButtons[entry.id] = button
  end

  local y = -BUTTON_HEIGHT - SECTION_GAP
  ns.ListView.headings(pane, COLUMNS, y)
  scrollBox = ns.ListView.scrollList(pane, y - HEADING_HEIGHT, initRow)
  noNights = ns.ListView.emptyText(pane, "")
  noNights:SetPoint("TOPLEFT", 0, y - HEADING_HEIGHT - 4)
end

function ns.refreshRaids()
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

hooksecurefunc(ns, "refreshZones", function()
  ns.refreshRaids()
end)

ns.addMainWindowSection("raids", "Raids", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild()
  end)
end)
