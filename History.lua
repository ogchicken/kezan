-- In-game layer: the History section of the main window. Its list view
-- shows tracker:history(), every stopped session of every character, newest
-- first, one row each in a ScrollBox list view. It reads nothing but the
-- tracker's calls.
--
-- The list is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, through ns.refreshHistory, whenever a session
-- stops while the window is open.
--
-- Rows are buttons that keep their history row's key in `row.key`, so that
-- a click can name the session back to the tracker. They have no click
-- handler yet.

local _, ns = ...

local ROW_HEIGHT = 18
local HEADING_HEIGHT = 20
local COLUMN_GAP = 4
local SCROLL_BAR_GAP = 4

-- The list's columns, left to right: heading, width, justification and how
-- a history row's cell reads.
local COLUMNS = {
  {
    heading = "Started", width = 96, justify = "LEFT",
    text = function(row) return ns.startTimeText(row.startedAt) end,
  },
  {
    heading = "Character", width = 86, justify = "LEFT",
    text = function(row) return ns.characterText(row.character) end,
  },
  {
    heading = "Start zone", width = 96, justify = "LEFT",
    text = function(row) return row.startZone or "Unknown" end,
  },
  {
    heading = "Active", width = 52, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
  },
  {
    heading = "Total", width = 92, justify = "RIGHT",
    text = function(row) return GetMoneyString(row.total) end,
  },
  {
    heading = "Per hour", width = 92, justify = "RIGHT",
    text = function(row) return GetMoneyString(row.gph) end,
  },
}

local pane, listView, scrollBox, noSessions -- built with the main window

-- One cell per column across `parent`, from its left edge.
local function cells(parent, template)
  local list = {}
  local x = 0
  for index, column in ipairs(COLUMNS) do
    local cell = parent:CreateFontString(nil, "OVERLAY", template)
    cell:SetWidth(column.width)
    cell:SetJustifyH(column.justify)
    cell:SetWordWrap(false)
    cell:SetPoint("LEFT", x, 0)
    list[index] = cell
    x = x + column.width + COLUMN_GAP
  end
  return list
end

-- Fills a list row from a history row. The ScrollBox recycles row frames,
-- so a frame gets its cells the first time it is used.
local function initRow(row, entry)
  if not row.cells then
    row.cells = cells(row, "GameFontHighlightSmall")
  end
  row.key = entry.key
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
end

local function rebuildList()
  local rows = ns.tracker:history()
  scrollBox:SetDataProvider(CreateDataProvider(rows))
  noSessions:SetShown(#rows == 0)
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()

  local headings = CreateFrame("Frame", nil, listView)
  headings:SetPoint("TOPLEFT")
  headings:SetPoint("TOPRIGHT")
  headings:SetHeight(HEADING_HEIGHT)
  for index, cell in ipairs(cells(headings, "GameFontNormalSmall")) do
    cell:SetText(COLUMNS[index].heading)
  end

  local scrollBar = CreateFrame("EventFrame", nil, listView, "MinimalScrollBar")
  scrollBar:SetPoint("TOPRIGHT", 0, -HEADING_HEIGHT)
  scrollBar:SetPoint("BOTTOMRIGHT")

  scrollBox = CreateFrame("Frame", nil, listView, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT)
  scrollBox:SetPoint("BOTTOMRIGHT", scrollBar, "BOTTOMLEFT", -SCROLL_BAR_GAP, 0)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

  noSessions = listView:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  noSessions:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
  noSessions:SetText("No sessions yet.")
  noSessions:Hide()
end

-- Rebuilds the list from the tracker when the History section is on
-- screen; otherwise its next showing rebuilds it.
function ns.refreshHistory()
  if pane and pane:IsVisible() then
    rebuildList()
  end
end

ns.addMainWindowSection("history", "History", function(builtPane)
  pane = builtPane
  buildList()
  pane:SetScript("OnShow", rebuildList)
end)
