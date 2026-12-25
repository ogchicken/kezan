-- In-game layer: figures set out like a page of an account book: each its
-- name at the left and its value at the right, in one or more columns side by
-- side, with a thin line over every row. The drill-downs of a mob, a node
-- and a character use it, and a session's figures in the designs that rule
-- them (UI/SessionFigures.lua).
--
-- ns.figureGrid(parent, columns, options) makes one, a frame for the caller
-- to place by its top left corner. columns: a list of columns, each a list of
-- figures top to bottom, { label, ... }, whatever else the caller keeps in
-- them. options, or nil: width(), how wide it is in the design chosen, the
-- section's pane unless given; isPlain, true for one with no lines;
-- onEnter(row, figure), what the mouse over a figure shows. It returns the
-- grid:
--   grid.cells, a list of { figure, label, value }, column by column: value is
--     the text (UI/Lettering.lua) to write the figure in, and label that of
--     its name;
--   grid.height, how high it is.

local _, ns = ...

local ROW_HEIGHT = 20
local COLUMN_GAP = 26
-- What keeps a value from its label.
local VALUE_GAP = 8

local function newText(parent, role, justify)
  local text = ns.text(parent, role)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  return text
end

local function place(grid, width, inset)
  local columnWidth = (width - 2 * inset - (#grid.columns - 1) * COLUMN_GAP) / #grid.columns
  grid:SetWidth(width)
  for _, cell in ipairs(grid.cells) do
    local x = inset + (cell.column - 1) * (columnWidth + COLUMN_GAP)
    cell.row:SetPoint("TOPLEFT", x, -(cell.place - 1) * ROW_HEIGHT)
    cell.row:SetSize(columnWidth, ROW_HEIGHT)
  end
end

local function newCell(grid, figure, options)
  local row = CreateFrame("Frame", nil, grid)
  if not options.isPlain then
    local rule = ns.rule(row)
    rule:SetPoint("TOPLEFT")
    rule:SetPoint("TOPRIGHT")
  end
  if options.onEnter then
    -- Clicks go through, so that the window can still be dragged by it.
    row:SetMouseMotionEnabled(true)
    row:SetMouseClickEnabled(false)
    row:SetScript("OnEnter", function(self)
      options.onEnter(self, figure)
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  local label, value = newText(row, "label", "LEFT"), newText(row, "value", "RIGHT")
  label:SetPoint("LEFT")
  label:SetText(figure.label)
  value:SetPoint("LEFT", label, "RIGHT", VALUE_GAP, 0)
  value:SetPoint("RIGHT")
  return { figure = figure, row = row, label = label, value = value }
end

function ns.figureGrid(parent, columns, options)
  options = options or {}
  local grid = CreateFrame("Frame", nil, parent)
  grid.columns, grid.cells = columns, {}
  local rows = 0
  for column, figures in ipairs(columns) do
    for index, figure in ipairs(figures) do
      local cell = newCell(grid, figure, options)
      cell.column, cell.place = column, index
      table.insert(grid.cells, cell)
    end
    rows = math.max(rows, #figures)
  end
  grid.height = rows * ROW_HEIGHT
  grid:SetHeight(grid.height)

  ns.onDesign(function(design)
    local width = options.width
    place(grid, width and width() or ns.paneWidth(), width and 0 or design.table.inset)
  end)
  return grid
end
