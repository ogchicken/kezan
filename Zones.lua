-- In-game layer: the Zones section of the main window. It compares farms
-- by place: tracker:zoneStats(), the history grouped by start zone, one row
-- per zone in a ScrollBox list view. It reads nothing but the tracker.
--
-- Clicking a column heading sorts the rows by that column, and clicking it
-- again reverses the order; an arrow beside the heading shows which column
-- and which way. Numbers sort highest first, the zone A to Z, and the rows
-- start by average GPH, the order the tracker gives them in. A button above
-- the table, "Showing <scope>", switches between every character's sessions
-- and this character's alone. Neither choice is saved: the section opens on every
-- character, by GPH, after a reload.
--
-- Hovering a row shows when the zone was last played.
--
-- The table is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, through ns.refreshZones, whenever a session stops
-- while the window is open.
--
-- For other modules:
--   ns.refreshZones() rebuilds the table if the section is on screen.

local _, ns = ...

local HEADING_HEIGHT = ns.ListView.HEADING_HEIGHT
local BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 22
local SECTION_GAP = 8
local ARROW_GAP = 2

-- The sort arrow is the auction house's (Blizzard_AuctionHouseUI), which
-- flips it vertically for an ascending sort.
local SORT_ARROW = "auctionhouse-ui-sortarrow"

-- The table's columns, left to right, as ListView.lua's, with sortValue:
-- what the column sorts a zone row by. A column with ascendingFirst sorts
-- lowest first on its first click; the others sort highest first.
local COLUMNS = {
  {
    heading = "Zone", width = 130, justify = "LEFT", ascendingFirst = true,
    text = function(row) return ns.startZoneText(row.zone) end,
    sortValue = function(row) return ns.startZoneText(row.zone) end,
  },
  {
    heading = "Sessions", width = 52, justify = "RIGHT",
    text = function(row) return tostring(row.sessions) end,
    sortValue = function(row) return row.sessions end,
  },
  {
    heading = "Active", width = 56, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
    sortValue = function(row) return row.activeTime end,
  },
  {
    heading = "Total", width = 92, justify = "RIGHT",
    text = function(row) return GetMoneyString(row.total) end,
    sortValue = function(row) return row.total end,
  },
  {
    heading = "Per hour", width = 92, justify = "RIGHT",
    text = function(row) return GetMoneyString(row.gph) end,
    sortValue = function(row) return row.gph end,
  },
  {
    heading = "Best per hour", width = 92, justify = "RIGHT",
    text = function(row) return GetMoneyString(row.bestGph) end,
    sortValue = function(row) return row.bestGph end,
  },
}
local GPH_COLUMN = 5

-- The scopes the button switches between: the character to ask the
-- tracker for (nil for every character) and the button's text.
local SCOPES = {
  { text = "All characters", character = function() return nil end },
  { text = "This character", character = function() return ns.tracker.character end },
}

local pane -- the section's pane, built with the main window
local scrollBox, noSessions, scopeButton
local arrows = {} -- each column's sort arrow, by column index

-- The choices on screen: the sorted column, its direction and the scope.
local sortColumn, descending = GPH_COLUMN, true
local scope = 1

-- `rows` in the chosen column's order. Rows the column holds equal keep
-- the tracker's order, so that ties never shuffle between rebuilds.
local function sorted(rows)
  local sortValue = COLUMNS[sortColumn].sortValue
  local position = {}
  for index, row in ipairs(rows) do
    position[row] = index
  end
  table.sort(rows, function(a, b)
    local valueA, valueB = sortValue(a), sortValue(b)
    if valueA == valueB then
      return position[a] < position[b]
    elseif descending then
      return valueA > valueB
    end
    return valueA < valueB
  end)
  return rows
end

-- Shows the arrow of the sorted column alone, pointing its way.
local function showSortArrow()
  for index, arrow in ipairs(arrows) do
    arrow:SetShown(index == sortColumn)
  end
  if descending then
    arrows[sortColumn]:SetTexCoord(0, 1, 0, 1)
  else
    arrows[sortColumn]:SetTexCoord(0, 1, 1, 0)
  end
end

-- Rebuilds the table. `retainScroll` keeps the scroll position, for a
-- refresh of the same view; a new order or scope starts at the top.
local function rebuild(retainScroll)
  local rows = sorted(ns.tracker:zoneStats(SCOPES[scope].character()))
  scrollBox:SetDataProvider(CreateDataProvider(rows), retainScroll and ScrollBoxConstants.RetainScrollPosition)
  noSessions:SetShown(#rows == 0)
  scopeButton:SetText(SCOPES[scope].text)
  showSortArrow()
end

-- Sorts by the column at `index`, or reverses the order when it is the
-- column sorted already.
local function sortBy(index)
  if index == sortColumn then
    descending = not descending
  else
    sortColumn = index
    descending = not COLUMNS[index].ascendingFirst
  end
  rebuild()
end

-- Fills a table row from a zone row. The ScrollBox recycles row frames, so
-- a frame gets its cells and tooltip the first time it is used.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.startZoneText(self.zone))
      GameTooltip:AddLine("Last played " .. ns.timestampText(self.lastPlayedAt), 1, 1, 1)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.zone, row.lastPlayedAt = entry.zone, entry.lastPlayedAt
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
end

-- The headings, each a button that sorts by its column, with the sort
-- arrow just beyond the heading's text: right of it in a left-justified
-- column, left of it in a right-justified one.
local function buildHeadings(y)
  local row, cells = ns.ListView.headings(pane, COLUMNS, y)
  for index, cell in ipairs(cells) do
    local button = CreateFrame("Button", nil, row)
    button:SetPoint("TOP")
    button:SetPoint("BOTTOM")
    button:SetPoint("LEFT", cell, "LEFT")
    button:SetPoint("RIGHT", cell, "RIGHT")
    ns.addRowHighlight(button)
    button:SetScript("OnClick", function()
      sortBy(index)
    end)

    local arrow = row:CreateTexture(nil, "OVERLAY")
    arrow:SetAtlas(SORT_ARROW, true)
    local textWidth = cell:GetStringWidth()
    if COLUMNS[index].justify == "LEFT" then
      arrow:SetPoint("LEFT", cell, "LEFT", textWidth + ARROW_GAP, 0)
    else
      arrow:SetPoint("RIGHT", cell, "RIGHT", -textWidth - ARROW_GAP, 0)
    end
    arrows[index] = arrow
  end
end

local function build()
  local showing = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  showing:SetPoint("LEFT", pane, "TOPLEFT", 0, -BUTTON_HEIGHT / 2)
  showing:SetText("Showing")

  scopeButton = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
  scopeButton:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  scopeButton:SetPoint("LEFT", showing, "RIGHT", SECTION_GAP, 0)
  scopeButton:SetScript("OnClick", function()
    scope = scope % #SCOPES + 1
    rebuild()
  end)

  local y = -BUTTON_HEIGHT - SECTION_GAP
  buildHeadings(y)
  scrollBox = ns.ListView.scrollList(pane, y - HEADING_HEIGHT, initRow)
  noSessions = ns.ListView.emptyText(pane, "No sessions yet.")
  noSessions:SetPoint("TOPLEFT", 0, y - HEADING_HEIGHT - 4)
end

function ns.refreshZones()
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

ns.addMainWindowSection("zones", "Zones", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild()
  end)
end)
