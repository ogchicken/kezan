-- In-game layer: the Zones section of the main window. It compares farms
-- by place: tracker:zoneStats(), the history grouped by start zone, one row
-- per zone in a ScrollBox list view. It reads nothing but the tracker.
--
-- Clicking a column heading sorts the rows by that column, and clicking it
-- again reverses the order; an arrow beside the heading shows which column
-- and which way. Numbers sort highest first, the zone A to Z, and the rows
-- start by average GPH, the order the tracker gives them in. A row of
-- choice buttons above the table, This character and All characters, as
-- the Ledger's, picks whose sessions it counts. Neither choice is saved:
-- the section opens on all characters, by GPH, after a reload. Money cells
-- show whole gold from 1 gold up (ns.wholeMoneyText), so that nine
-- columns fit.
--
-- Net GPH is the net gold of the zone's sessions over their active time,
-- those stored before spending was counted left out ("—" when every one
-- was); Deaths the player's deaths in its sessions, raid nights left out
-- (#74).
--
-- The Today column is the GPH of the zone's sessions at today's item
-- values (tracker:zoneTodayValues, #75), worked out when the pane is shown
-- and kept while the player sorts or changes scope. Hovering a row shows
-- when the zone was last played and, beside Today, the items that fell
-- and rose most in value since those sessions stopped.
--
-- The table is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, through ns.refreshZones, whenever a session stops
-- while the window is open.
--
-- For other modules:
--   ns.refreshZones() rebuilds the table if the section is on screen.

local _, ns = ...

local HEADING_HEIGHT = ns.ListView.HEADING_HEIGHT
local SCOPE_BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8
local ARROW_GAP = 2

-- The sort arrow is the auction house's (Blizzard_AuctionHouseUI), which
-- flips it vertically for an ascending sort.
local SORT_ARROW = "auctionhouse-ui-sortarrow"

-- The table's columns, left to right, as ListView.lua's, with sortValue:
-- what the column sorts a zone row by. A column with ascendingFirst sorts
-- lowest first on its first click; the others sort highest first.
-- They take 534 of the 536 pixels beside the scroll bar.
local COLUMNS = {
  {
    heading = "Zone", width = 110, justify = "LEFT", ascendingFirst = true,
    text = function(row) return ns.startZoneText(row.zone) end,
    sortValue = function(row) return ns.startZoneText(row.zone) end,
  },
  {
    heading = "Sessions", width = 48, justify = "RIGHT",
    text = function(row) return tostring(row.sessions) end,
    sortValue = function(row) return row.sessions end,
  },
  {
    heading = "Active", width = 52, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
    sortValue = function(row) return row.activeTime end,
  },
  {
    heading = "Total", width = 54, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.total) end,
    sortValue = function(row) return row.total end,
  },
  {
    heading = "GPH", width = 48, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.gph) end,
    sortValue = function(row) return row.gph end,
  },
  {
    heading = "Best GPH", width = 52, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.bestGph) end,
    sortValue = function(row) return row.bestGph end,
  },
  {
    heading = "Net GPH", width = 50, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.netGph) end,
    -- A zone with no net GPH, its sessions from before spending was
    -- counted, sorts below any loss.
    sortValue = function(row) return row.netGph or -math.huge end,
  },
  {
    heading = "Today", width = 46, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.todayGph) end,
    sortValue = function(row) return row.todayGph or -1 end,
  },
  {
    heading = "Deaths", width = 42, justify = "RIGHT",
    text = function(row) return tostring(row.deaths) end,
    sortValue = function(row) return row.deaths end,
  },
}
local GPH_COLUMN = 5

-- The scopes, in button order: the character to ask the tracker for (nil
-- for every character), and what the table says with no sessions.
local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No sessions on this character yet.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No sessions yet. Press Start on the frame, or type /kz start where you farm.",
  },
}

local pane -- the section's pane, built with the main window
local scrollBox, noSessions
local scopeButtons = {} -- each scope's button, by scope id
local arrows = {} -- each column's sort arrow, by column index

-- The choices on screen: the sorted column, its direction and the scope.
local sortColumn, descending = GPH_COLUMN, true
local scope = "all"

-- Each scope's zones at today's values, by scope id, until the pane is
-- shown again or a session stops: valuing the whole history is the
-- slowest part of a rebuild.
local todayByScope = {}

local function chosenScope()
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      return entry
    end
  end
end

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
  local chosen = chosenScope()
  todayByScope[scope] = todayByScope[scope] or ns.tracker:zoneTodayValues(chosen.character())
  local rows = ns.tracker:zoneStats(chosen.character())
  for _, row in ipairs(rows) do
    local today = todayByScope[scope][row.zone or false]
    row.todayGph = today and today.todayGph
    row.faller, row.riser = today and today.faller, today and today.riser
  end
  rows = sorted(rows)
  scrollBox:SetDataProvider(CreateDataProvider(rows), retainScroll and ScrollBoxConstants.RetainScrollPosition)
  noSessions:SetText(chosen.empty)
  noSessions:SetShown(#rows == 0)
  for id, button in pairs(scopeButtons) do
    button:SetSelected(id == scope)
  end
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

-- An item as the tooltip names it: its link.
local function linkText(link)
  return link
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
      GameTooltip:AddDoubleLine("GPH", GetMoneyString(self.entry.gph), 1, 0.82, 0, 1, 1, 1)
      GameTooltip:AddDoubleLine("Net GPH", ns.signedMoneyText(self.entry.netGph), 1, 0.82, 0, 1, 1, 1)
      GameTooltip:AddLine("Net GPH: net gold, after spending and consumables used, per hour. Deaths leave"
        .. " out raid nights.", 0.6, 0.6, 0.6, true)
      if self.faller or self.riser then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Today: the GPH of these sessions at today's item values.", 1, 1, 1, true)
        for _, change in ipairs({ { label = "Biggest faller", item = self.faller },
          { label = "Biggest riser", item = self.riser } }) do
          if change.item then
            GameTooltip:AddDoubleLine(change.label, ns.TodayValues.itemText(change.item, linkText),
              1, 0.82, 0, 1, 1, 1)
          end
        end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry, row.zone, row.lastPlayedAt = entry, entry.zone, entry.lastPlayedAt
  row.faller, row.riser = entry.faller, entry.riser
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
  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(pane, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuild()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + BUTTON_GAP), 0)
    scopeButtons[entry.id] = button
  end

  local y = -BUTTON_HEIGHT - SECTION_GAP
  buildHeadings(y)
  scrollBox = ns.ListView.scrollList(pane, y - HEADING_HEIGHT, initRow)
  noSessions = ns.ListView.emptyText(pane, "")
  noSessions:SetPoint("TOPLEFT", 0, y - HEADING_HEIGHT - 4)
end

function ns.refreshZones()
  todayByScope = {}
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

ns.addMainWindowSection("zones", "Zones", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    todayByScope = {}
    rebuild()
  end)
end)
