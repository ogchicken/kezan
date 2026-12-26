-- In-game layer: a table whose headings sort it: a row of column headings
-- over a ScrollBox list view (UI/ListView.lua), each heading a button that sorts by its column, a
-- second click turning the order round, an arrow showing which column and
-- which way. The Zones, Mobs and Nodes sections and the drop tables use
-- it.
--
-- For other modules, ns.SortableTable.new(parent, columns, y, initRow,
-- sortColumn, descending) builds one across `parent`, from `y` below its
-- top to its foot. columns: as UI/ListView.lua's, { heading, width, justify,
-- text }, with sortValue(row): what the column sorts a row by, a number
-- or a string, or nil for a row it holds nothing for, which sorts last
-- either way (a column without sortValue doesn't sort); and
-- ascendingFirst: true for a column whose first click sorts A to Z, as
-- names. initRow(row, element) fills a recycled row button. sortColumn
-- and descending: the order it opens in. It returns the table:
--   table:setRows(rows, retainScroll) shows `rows`, sorted; rows the
--     column holds equal keep the order given. retainScroll keeps the
--     scroll position, for a refresh of the same rows; such a refresh
--     with as many rows as before keeps them where they are and only fills
--     each again, so that the tooltip under the mouse stays up, and shows
--     the new figures.
--   table.emptyText: a greyed line under the headings, hidden; set its
--     text and show it when there are no rows.

local _, ns = ...

local ListView = ns.ListView
local ARROW_GAP = 4
local SORT_ARROW = "auctionhouse-ui-sortarrow"

local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

local SortableTable = {}
SortableTable.__index = SortableTable

function SortableTable:sorted(rows)
  local sortValue = self.columns[self.sortColumn].sortValue
  local position = {}
  for index, row in ipairs(rows) do
    position[row] = index
  end
  local descending = self.descending
  table.sort(rows, function(a, b)
    local valueA, valueB = sortValue(a), sortValue(b)
    if valueA == valueB then
      return position[a] < position[b]
    elseif valueA == nil or valueB == nil then
      return valueB == nil
    elseif descending then
      return valueA > valueB
    end
    return valueA < valueB
  end)
  return rows
end

-- Puts a column's arrow beside its heading's text, as wide as that is now:
-- measured each time the arrow is shown, not only when the table is built.
function SortableTable:placeArrow(index)
  local cell, arrow = self.cells[index], self.arrows[index]
  arrow:ClearAllPoints()
  if self.columns[index].justify == "LEFT" then
    arrow:SetPoint("LEFT", cell, "LEFT", cell:GetStringWidth() + ARROW_GAP, 0)
  else
    arrow:SetPoint("RIGHT", cell, "RIGHT", -cell:GetStringWidth() - ARROW_GAP, 0)
  end
end

function SortableTable:showSortArrow()
  for index, arrow in pairs(self.arrows) do
    arrow:SetShown(index == self.sortColumn)
  end
  local arrow = self.arrows[self.sortColumn]
  if arrow then
    self:placeArrow(self.sortColumn)
    if self.descending then
      arrow:SetTexCoord(0, 1, 0, 1)
    else
      arrow:SetTexCoord(0, 1, 1, 0)
    end
  end
end

function SortableTable:setRows(rows, retainScroll)
  self.rows = rows
  local list = {}
  for index, row in ipairs(rows) do
    list[index] = row
  end
  list = self:sorted(list)
  ListView.compare(self.columns, list)
  if retainScroll and self.slots and #list == #self.slots then
    self:rebind(list)
    return
  end
  -- The list view holds slots, not rows, so that a refresh that leaves the
  -- rows where they are can give each slot its new row (rebind).
  local slots = {}
  for index, row in ipairs(list) do
    slots[index] = { row = row }
  end
  self.slots = slots
  self.scrollBox:SetDataProvider(CreateDataProvider(slots), retainScroll and RETAIN_SCROLL or nil)
  self:showSortArrow()
end

-- Gives each slot its row from `list`, as many as are shown, and fills the
-- rows on screen again from them; a row whose tooltip is up shows it again,
-- with the new row's figures.
function SortableTable:rebind(list)
  for index, slot in ipairs(self.slots) do
    slot.row = list[index]
  end
  for frame in pairs(self.frames) do
    if frame:IsShown() and frame.sortableSlot then
      self.initRow(frame, frame.sortableSlot.row)
      local onEnter = frame:GetScript("OnEnter")
      if onEnter and GameTooltip:IsOwned(frame) then
        onEnter(frame)
      end
    end
  end
end

function SortableTable:sortBy(index)
  if index == self.sortColumn then
    self.descending = not self.descending
  else
    self.sortColumn = index
    self.descending = not self.columns[index].ascendingFirst
  end
  self:setRows(self.rows or {})
end

-- Puts each heading's button over it and its arrow beside its text, where
-- the design chosen has them.
function SortableTable:placeHeadings()
  local places = ListView.place(self.columns)
  for index, button in pairs(self.buttons) do
    local arrow = self.arrows[index]
    button:SetShown(places[index] ~= nil)
    arrow:SetAlpha(places[index] and 1 or 0)
    self:placeArrow(index)
    local tone = ns.color("accent")
    arrow:SetVertexColor(tone.r, tone.g, tone.b)
  end
end

function SortableTable:buildHeadings(parent, y)
  local row, cells = ListView.headings(parent, self.columns, y)
  self.cells = cells
  for index, cell in ipairs(cells) do
    if self.columns[index].sortValue then
      local button = CreateFrame("Button", nil, row)
      button:SetPoint("TOP", 0, -2)
      button:SetPoint("BOTTOM", 0, 2)
      button:SetPoint("LEFT", cell, "LEFT", -2, 0)
      button:SetPoint("RIGHT", cell, "RIGHT", 2, 0)
      ns.addRowHighlight(button)
      button:SetScript("OnClick", function()
        self:sortBy(index)
      end)
      self.buttons[index] = button

      local arrow = row:CreateTexture(nil, "OVERLAY")
      arrow:SetAtlas(SORT_ARROW, true)
      self.arrows[index] = arrow
    end
  end
  ns.onDesign(function()
    self:placeHeadings()
  end)
end

function SortableTable.new(parent, columns, y, initRow, sortColumn, descending)
  local sortable = setmetatable({
    columns = columns, arrows = {}, buttons = {}, sortColumn = sortColumn, descending = descending,
    initRow = initRow, frames = {},
  }, SortableTable)
  sortable:buildHeadings(parent, y)
  sortable.scrollBox = ListView.scrollList(parent, y - ListView.HEADING_HEIGHT, function(frame, slot)
    sortable.frames[frame] = true
    frame.sortableSlot = slot
    initRow(frame, slot.row)
  end)
  sortable.emptyText = ListView.emptyText(parent, "", y - ListView.HEADING_HEIGHT)
  sortable:showSortArrow()
  return sortable
end

ns.SortableTable = SortableTable
