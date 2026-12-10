-- In-game layer: the tables the main window's sections share. A table is a
-- row of column headings over a ScrollBox list view, its rows built from
-- the same columns. Each column is { heading, width, justify, text }:
-- text(element) is how a row's cell reads.
--
-- For other modules, ns.ListView:
--   ROW_HEIGHT, the height of a list row; HEADING_HEIGHT, the height of a
--     row of headings; COLUMN_GAP, the space between two columns.
--   cells(parent, columns, template) makes one font string per column
--     across `parent`, from its left edge, and returns them in order.
--   headings(parent, columns, y) makes a row of column headings across the
--     top of `parent`, `y` from its top; returns the row and its cells.
--   scrollList(parent, y, initRow, rowHeight) makes a ScrollBox list view
--     with its scroll bar, filling `parent` from `y` below its top, and
--     returns the ScrollBox. initRow(row, element) fills a recycled row
--     button; rows are ROW_HEIGHT high unless rowHeight is given: a
--     number of pixels, or a function, rowHeight(element), for rows of
--     different heights.
--   emptyText(parent, text) makes a greyed line of text, hidden until
--     wanted.

local _, ns = ...

local ROW_HEIGHT = 18
local HEADING_HEIGHT = 20
local COLUMN_GAP = 4
local SCROLL_BAR_GAP = 4

local ListView = { ROW_HEIGHT = ROW_HEIGHT, HEADING_HEIGHT = HEADING_HEIGHT, COLUMN_GAP = COLUMN_GAP }

function ListView.cells(parent, columns, template)
  local list = {}
  local x = 0
  for index, column in ipairs(columns) do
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

function ListView.headings(parent, columns, y)
  local row = CreateFrame("Frame", nil, parent)
  row:SetPoint("TOPLEFT", 0, y)
  row:SetPoint("TOPRIGHT", 0, y)
  row:SetHeight(HEADING_HEIGHT)
  local headingCells = ListView.cells(row, columns, "GameFontNormalSmall")
  for index, cell in ipairs(headingCells) do
    cell:SetText(columns[index].heading)
  end
  return row, headingCells
end

function ListView.scrollList(parent, y, initRow, rowHeight)
  local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scrollBar:SetPoint("TOPRIGHT", 0, y)
  scrollBar:SetPoint("BOTTOMRIGHT")

  local scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 0, y)
  scrollBox:SetPoint("BOTTOMRIGHT", scrollBar, "BOTTOMLEFT", -SCROLL_BAR_GAP, 0)

  local view = CreateScrollBoxListLinearView()
  if type(rowHeight) == "function" then
    view:SetElementExtentCalculator(function(_, element)
      return rowHeight(element)
    end)
  else
    view:SetElementExtent(rowHeight or ROW_HEIGHT)
  end
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  return scrollBox
end

function ListView.emptyText(parent, text)
  local line = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  line:SetText(text)
  line:Hide()
  return line
end

ns.ListView = ListView
