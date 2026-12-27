-- In-game layer: the tables the main window's sections share. A table is a
-- row of column headings over a ScrollBox list view, its rows built from
-- the same columns. Each column is { heading, width, justify, text }:
-- text(element) is how a row's cell reads. A column's width is its share of
-- the table's, so that a table is as wide as the design chosen has room for
-- (UI/Design.lua). A column may also have:
--   icon(element): the picture at its left, a texture; nil for none, whose
--     place is left free, or false for a row that has no use for it;
--   barValue(element): the number a bar after its text compares, nil for no
--     bar, in a design that has such bars, where the column has BAR_ROOM
--     more. Whoever fills the table says what a full bar is, with
--     ListView.compare;
--   tone(element): the tone its cell is read in (UI/Lettering.lua), for one
--     that isn't the row's, such as a loss's;
--   optional: true for one left out where the rest have too little room.
-- The list of columns may have a width of its own: columns.width, a function
-- that gives it; it is the section's pane unless it has.
--
-- For other modules, ns.ListView:
--   ROW_HEIGHT, the height of a list row; HEADING_HEIGHT, the height of a
--     row of headings.
--   cells(parent, columns) makes the texts of a row across `parent`, one a
--     column, with a thin line over them, and returns them in order.
--   fill(cells, columns, element) shows an element in them.
--   compare(columns, elements) has each bar be as full as its element's
--     number is beside the largest of `elements`.
--   headings(parent, columns, y) makes a row of column headings across the
--     top of `parent`, `y` from its top, on the design's card, which reaches
--     to the foot of `parent`; returns the row and its cells.
--   span(cells, columns, index, last) has a column's text reach to the end
--     of column `last`, for a line that says more than its column has room
--     for; its own index puts it back.
--   hide(columns, isHidden) leaves out the columns isHidden(column) is true of
--     and gives the rest their room, in every row there is.
--   place(columns) is where a table's columns are: for each, by its index,
--     { x, width }, or nil for one left out.
--   isLeftOut(columns, index) is whether a column is left out in the design
--     chosen, for a row that then has to say it elsewhere.
--   scrollList(parent, y, initRow, rowHeight, isCards) makes a ScrollBox list
--     view with its scroll bar, shown while there is more than fits, filling
--     `parent` from `y` below its top, and returns the ScrollBox. isCards: its
--     rows are cards of their own, which take the scroll bar's room while it
--     isn't there; a table's stay under their headings. initRow(row, element) fills a recycled row
--     button; rows are ROW_HEIGHT high unless rowHeight is given: a
--     number of pixels, or a function, rowHeight(element), for rows of
--     different heights.
--   card(parent, y) puts the design's card under a list that has no headings.
--   emptyText(parent, text, y) makes a greyed line of text, `y` from the top
--     of `parent`, where a table's first row would be; hidden until wanted.
--   itemIcon(link) is an item's picture, for a column's icon.

local _, ns = ...

local ROW_HEIGHT = 22
local HEADING_HEIGHT = 24
local COLUMN_GAP = 6
-- The scroll bar with the space beside it.
local SCROLL_BAR_ROOM = 14
local ICON_SIZE, ICON_ROOM = 16, 22
local BAR_WIDTH, BAR_HEIGHT, BAR_GAP = 52, 6, 8
local BAR_ROOM = BAR_WIDTH + BAR_GAP
-- More between a column whose text ends at its right and one whose text
-- begins at its left.
local TURN_GAP = 12

local ListView = { ROW_HEIGHT = ROW_HEIGHT, HEADING_HEIGHT = HEADING_HEIGHT, SCROLL_BAR_ROOM = SCROLL_BAR_ROOM }

-- What a column's bar takes in the design chosen, whatever the table's width.
local function barRoom(column, design)
  return column.barValue and design.hasBars and BAR_ROOM or 0
end

-- The room between a column and the one shown before it, nil for the first.
local function gapBefore(column, before)
  if not before then
    return 0
  end
  return COLUMN_GAP + (before.justify == "RIGHT" and column.justify == "LEFT" and TURN_GAP or 0)
end

function ListView.place(columns)
  local design = ns.design()
  if columns.placedFor == design then
    return columns.places
  end
  local room = (columns.width and columns.width() or ns.paneWidth()) - 2 * design.table.inset - SCROLL_BAR_ROOM
  local isLeftOut = {}
  -- What the columns shown ask for: in all, and what of it doesn't stretch.
  local function wanted()
    local all, fixed, before = 0, 0, nil
    for index, column in ipairs(columns) do
      if not column.isHidden and not isLeftOut[index] then
        local still = gapBefore(column, before) + barRoom(column, design)
        all, fixed, before = all + column.width + still, fixed + still, column
      end
    end
    return all, fixed
  end
  for index, column in ipairs(columns) do
    if column.optional and wanted() > room then
      isLeftOut[index] = true
    end
  end
  local all, fixed = wanted()
  local share = (room - fixed) / (all - fixed)
  local places, x, before = {}, design.table.inset, nil
  for index, column in ipairs(columns) do
    if not column.isHidden and not isLeftOut[index] then
      x = x + gapBefore(column, before)
      local width = column.width * share + barRoom(column, design)
      places[index] = { x = x, width = width }
      x, before = x + width, column
    end
  end
  columns.placedFor, columns.places = design, places
  return places
end

function ListView.isLeftOut(columns, index)
  return ListView.place(columns)[index] == nil
end

local function placeCells(cells, columns)
  local design = ns.design()
  local places = ListView.place(columns)
  for index, cell in ipairs(cells) do
    local place, column = places[index], columns[index]
    cell:SetShown(place ~= nil)
    if place then
      local indent = column.icon and cells.icons and not cells.icons[index].isLeftOut and ICON_ROOM or 0
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", place.x + indent, 0)
      local last = places[cells.spans and cells.spans[index] or index] or place
      cell:SetWidth(last.x + last.width - place.x - indent - (last == place and barRoom(column, design) or 0))
      local icon = cells.icons and cells.icons[index]
      if icon then
        icon:SetPoint("LEFT", place.x, 0)
      end
      local bar = cells.bars and cells.bars[index]
      if bar then
        bar:SetShown(design.hasBars == true)
        bar:SetPoint("LEFT", place.x + place.width - BAR_WIDTH, 0)
      end
    end
  end
  if cells.rule then
    cells.rule:SetPoint("TOPLEFT", design.table.inset, 0)
    cells.rule:SetPoint("TOPRIGHT", -design.table.inset, 0)
  end
end

-- Every row of cells made, to be placed again for another design.
local placed = {}

ns.onDesign(function()
  for _, each in ipairs(placed) do
    placeCells(each.cells, each.columns)
  end
end)

local function newCells(parent, columns, role)
  local cells = {}
  for index, column in ipairs(columns) do
    local cell = ns.text(parent, role)
    cell:SetJustifyH(column.justify)
    cell:SetWordWrap(false)
    cells[index] = cell
  end
  table.insert(placed, { cells = cells, columns = columns })
  return cells
end

function ListView.cells(parent, columns)
  local cells = newCells(parent, columns, "value")
  cells.rule = ns.rule(parent)
  cells.icons, cells.bars = {}, {}
  for index, column in ipairs(columns) do
    if column.icon then
      local icon = parent:CreateTexture(nil, "ARTWORK")
      icon:SetSize(ICON_SIZE, ICON_SIZE)
      -- The game's pictures have a frame of their own drawn round them.
      icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      cells.icons[index] = icon
    end
    if column.barValue then
      local bar = ns.meter(parent)
      bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
      cells.bars[index] = bar
    end
  end
  placeCells(cells, columns)
  return cells
end

function ListView.compare(columns, elements)
  for _, column in ipairs(columns) do
    if column.barValue then
      column.most = 0
      for _, element in ipairs(elements) do
        column.most = math.max(column.most, column.barValue(element) or 0)
      end
    end
  end
end

function ListView.fill(cells, columns, element)
  for index, column in ipairs(columns) do
    cells[index]:SetText(column.text(element))
    if column.tone then
      cells[index]:SetTone(column.tone(element))
    end
    local icon = cells.icons[index]
    if icon then
      local picture = column.icon(element)
      icon:SetShown(picture and true or false)
      if picture then
        icon:SetTexture(picture)
      end
      if icon.isLeftOut ~= (picture == false) then
        icon.isLeftOut = picture == false
        placeCells(cells, columns)
      end
    end
    local bar = cells.bars[index]
    if bar then
      local most, value = column.most or 0, column.barValue(element)
      bar:SetAlpha(value and 1 or 0)
      bar:SetValue(most > 0 and (value or 0) / most or 0)
    end
  end
end

function ListView.span(cells, columns, index, last)
  cells.spans = cells.spans or {}
  if cells.spans[index] ~= last then
    cells.spans[index] = last
    placeCells(cells, columns)
  end
end

function ListView.hide(columns, isHidden)
  local changed = false
  for _, column in ipairs(columns) do
    local hidden = isHidden(column) == true
    changed = changed or hidden ~= (column.isHidden == true)
    column.isHidden = hidden
  end
  if changed then
    columns.placedFor = nil
    for _, each in ipairs(placed) do
      if each.columns == columns then
        placeCells(each.cells, columns)
      end
    end
  end
end

function ListView.itemIcon(link)
  local icon = link and C_Item.GetItemIconByID(link)
  return not ns.isSecret(icon) and icon or nil
end

function ListView.card(parent, y)
  local card = CreateFrame("Frame", nil, parent)
  card:SetPoint("TOPLEFT", 0, y)
  card:SetPoint("BOTTOMRIGHT")
  card:SetFrameLevel(parent:GetFrameLevel())
  ns.panel(card, "card")
  ns.onDesign(function(design)
    card:SetShown(design.table.hasCard == true)
  end)
  return card
end

function ListView.headings(parent, columns, y)
  ListView.card(parent, y)
  local row = CreateFrame("Frame", nil, parent)
  row:SetPoint("TOPLEFT", 0, y)
  row:SetPoint("TOPRIGHT", 0, y)
  row:SetHeight(HEADING_HEIGHT)
  local headingCells = newCells(row, columns, "label")
  for index, cell in ipairs(headingCells) do
    cell:SetText(columns[index].heading)
  end
  placeCells(headingCells, columns)
  return row, headingCells
end

-- The game's scroll bar, in the design's brass.
local function dress(scrollBar)
  local track = scrollBar.Track
  ns.onDesign(function()
    local tone = ns.color("label")
    for _, part in ipairs({ "Begin", "Middle", "End" }) do
      track[part]:SetVertexColor(tone.r, tone.g, tone.b, 0.5)
      track.Thumb[part]:SetVertexColor(tone.r, tone.g, tone.b)
    end
  end)
end

function ListView.scrollList(parent, y, initRow, rowHeight, isCards)
  local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scrollBar:SetPoint("TOPRIGHT", -2, y - 3)
  scrollBar:SetPoint("BOTTOMRIGHT", -2, 3)
  dress(scrollBar)

  local scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 0, y)
  scrollBox:SetPoint("BOTTOMRIGHT", -SCROLL_BAR_ROOM, 2)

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
  local withBar, without
  if isCards then
    local top = CreateAnchor("TOPLEFT", parent, "TOPLEFT", 0, y)
    withBar = { top, CreateAnchor("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -SCROLL_BAR_ROOM, 2) }
    without = { top, CreateAnchor("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 2) }
  end
  ScrollUtil.AddManagedScrollBarVisibilityBehavior(scrollBox, scrollBar, withBar, without)
  return scrollBox
end

function ListView.emptyText(parent, text, y)
  local line = ns.text(parent, "dim")
  line:SetText(text)
  line:Hide()
  ns.onDesign(function(design)
    line:SetPoint("TOPLEFT", design.table.inset, y - 6)
  end)
  return line
end

ns.ListView = ListView
