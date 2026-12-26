-- In-game layer: a page, the view a row opens into that shows one thing in
-- full: a zone (UI/ZonePage.lua) or an item (UI/ItemPage.lua). A Back
-- button and a title over one ScrollBox list, whose rows are the page's
-- lines, top to bottom.
--
-- For the sections, ns.PageView.new(host, onBack) builds one over the
-- whole of `host`, hidden; onBack() runs when Back is clicked. It returns
-- the page:
--   page.frame, the page's frame;
--   page:show(title, lines, retainScroll) fills it; retainScroll keeps
--     the scroll position, for a refresh of the same page; such a refresh
--     whose lines read the same keeps the rows where they are and only
--     gives each its new line, so that a row's tooltip stays up under the
--     mouse, as a SortableTable's does.
-- A line is a new table, one of:
--   { heading, cells, widths }: a block's title, with column headings;
--   { figures = { { label, value, tone }, ... } }: one or two figures side
--     by side, as the session detail's, in a tone of UI/Lettering.lua's,
--     "value" when nil;
--   { text, cells, widths, grey, colors, link, tooltip, hint, onClick,
--     onRightClick }: a row. cells: its texts at the right, each `widths`
--     wide or CELL_WIDTH in a pane of BASE_WIDTH, and wider in a wider one,
--     under the heading's; the text has the rest.
--     grey: true for a note. colors: { [index] = { r, g, b } } of cells, or
--     the name of a tone.
--     link: the item whose tooltip it shows. tooltip(GameTooltip): adds
--     its own lines. hint: a grey last line, what a click does.
--     onClick(row) and onRightClick(row): what clicking it does; a figures
--     line takes them, the tooltip and the hint too.
--   {}: a gap.

local _, ns = ...

local ListView = ns.ListView
local BUTTON_WIDTH = 70
local BUTTON_HEIGHT = 24
local SECTION_GAP = 10
local HEADING_HEIGHT = 24
local GAP_HEIGHT = 10
-- A cell's width in a pane as wide as BASE_WIDTH; it grows with the pane.
local CELL_WIDTH = 72
local CELL_GAP = 6
local MAX_CELLS = 5
local BASE_WIDTH = 540
local LABEL_WIDTH = 120

local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The width of a line, beside the scroll bar.
local function listWidth()
  return ns.paneWidth() - ListView.SCROLL_BAR_ROOM - 2 * ns.design().table.inset
end

local function newText(parent, role, justify)
  local text = ns.text(parent, role)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  return text
end

local function hasTooltip(line)
  return line.link ~= nil or line.tooltip ~= nil or line.hint ~= nil
end

local function showTooltip(row)
  local line = row.line
  if not line or not hasTooltip(line) then
    return
  end
  local function addLines(tooltip)
    if line.tooltip then
      line.tooltip(tooltip)
    end
    if line.hint then
      tooltip:AddLine(line.hint, 0.6, 0.6, 0.6, true)
    end
  end
  if line.link then
    ns.showItemTooltip(row, line.link, function(tooltip)
      if line.tooltip or line.hint then
        tooltip:AddLine(" ")
        addLines(tooltip)
      end
    end, { inBags = true })
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  addLines(GameTooltip)
  GameTooltip:Show()
end

local function onClick(row, button)
  local line = row.line
  local run = button == "RightButton" and line.onRightClick or button == "LeftButton" and line.onClick
  if run then
    GameTooltip:Hide()
    run(row)
  end
end

local function buildRow(row)
  row.rule = ns.rule(row)
  row.text = newText(row, "value", "LEFT")
  row.cells = {}
  for index = 1, MAX_CELLS do
    row.cells[index] = newText(row, "value", "RIGHT")
  end
  row.figures = {}
  for index = 1, 2 do
    local label, value = newText(row, "label", "LEFT"), newText(row, "value", "LEFT")
    label:SetWidth(LABEL_WIDTH)
    value:SetPoint("LEFT", label, "RIGHT")
    row.figures[index] = { label = label, value = value }
  end
  row.highlight = ns.addRowHighlight(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", onClick)
  row:SetScript("OnEnter", showTooltip)
  row:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Places a line's cells from the row's right end and gives its text what
-- is left.
local function fillCells(row, line)
  local cells, widths = line.cells or {}, line.widths or {}
  local inset = ns.design().table.inset
  local lineWidth = listWidth()
  local share = lineWidth / BASE_WIDTH
  local right = 0
  for index = MAX_CELLS, 1, -1 do
    local cell = row.cells[index]
    local text = cells[index]
    cell:SetShown(text ~= nil)
    if text ~= nil then
      local width = (widths[index] or CELL_WIDTH) * share
      cell:ClearAllPoints()
      cell:SetPoint("RIGHT", -right - inset, 0)
      cell:SetWidth(width)
      cell:SetText(text)
      local color = line.colors and line.colors[index]
      if line.heading then
        cell:SetTone("label")
      elseif type(color) == "string" then
        cell:SetTone(color)
      elseif color then
        cell:SetTextColor(color.r, color.g, color.b)
      else
        cell:SetTone("value")
      end
      right = right + width + CELL_GAP
    end
  end
  row.text:SetPoint("LEFT", inset, 0)
  row.text:SetWidth(lineWidth - right)
end

-- What the lines read, as one string: two pages that read the same have
-- the same rows.
local function linesText(lines)
  local parts = {}
  local function add(text)
    table.insert(parts, tostring(text))
  end
  for _, line in ipairs(lines) do
    add(line.heading and "heading" or line.grey and "grey" or "row")
    add(line.heading or line.text)
    for index = 1, MAX_CELLS do
      add(line.cells and line.cells[index])
    end
    for _, figure in ipairs(line.figures or {}) do
      add(figure[1])
      add(figure[2])
    end
    add("\n")
  end
  return table.concat(parts, "\t")
end

-- Fills a recycled row from a line.
local function fillRow(row, line)
  if not row.text then
    buildRow(row)
  end
  row.line = line
  fillCells(row, line)
  row.text:SetText(line.heading or line.text or "")
  row.text:SetRole(line.heading and "heading" or "value")
  row.text:SetTone(line.heading and "title" or line.grey and "dim" or "value")
  local inset, half = ns.design().table.inset, listWidth() / 2
  row.rule:SetShown(line.text ~= nil or line.figures ~= nil)
  row.rule:SetPoint("TOPLEFT", inset, 0)
  row.rule:SetPoint("TOPRIGHT", -inset, 0)
  local figures = line.figures or {}
  for index, shown in ipairs(row.figures) do
    local figure = figures[index]
    shown.label:SetShown(figure ~= nil)
    shown.value:SetShown(figure ~= nil)
    if figure then
      shown.label:SetPoint("LEFT", inset + (index - 1) * half, 0)
      shown.label:SetText(figure[1])
      shown.value:SetText(figure[2])
      shown.value:SetTone(figure[3] or "value")
      -- A figure alone on its line has the whole of it.
      shown.value:SetWidth((#figures == 1 and 2 * half or half) - LABEL_WIDTH - CELL_GAP)
    end
  end
  row.highlight:SetShown(line.onClick ~= nil or line.onRightClick ~= nil)
end

-- The list view holds slots, not lines, so that a refresh that leaves the
-- rows where they are can give each slot its new line (PageView:rebind).
local function lineHeight(slot)
  local line = slot.line
  if line.heading then
    return HEADING_HEIGHT
  elseif line.text == nil and line.figures == nil then
    return GAP_HEIGHT
  end
  return ListView.ROW_HEIGHT
end

local PageView = {}
PageView.__index = PageView

function PageView:show(title, lines, retainScroll)
  self.title:SetText(title)
  local text = linesText(lines)
  if retainScroll and text == self.shownText then
    self:rebind(lines)
    return
  end
  self.shownText = text
  self.slots = {}
  for index, line in ipairs(lines) do
    self.slots[index] = { line = line }
  end
  self.scrollBox:SetDataProvider(CreateDataProvider(self.slots), retainScroll and RETAIN_SCROLL or nil)
end

-- Gives each slot its line from `lines`, which read the same as those
-- shown; a row whose tooltip is up shows it again, with the new figures.
function PageView:rebind(lines)
  for index, slot in ipairs(self.slots) do
    slot.line = lines[index]
  end
  for row in pairs(self.rows) do
    if row:IsShown() and row.slot then
      fillRow(row, row.slot.line)
      if GameTooltip:IsOwned(row) then
        showTooltip(row)
      end
    end
  end
end

ns.PageView = {}

function ns.PageView.new(host, onBack)
  local page = setmetatable({ rows = {} }, PageView)
  page.frame = CreateFrame("Frame", nil, host)
  page.frame:SetAllPoints()
  page.frame:Hide()

  local back = ns.button(page.frame, "normal", "Back", onBack)
  back:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetPoint("TOPLEFT")
  page.title = newText(page.frame, "title", "LEFT")
  page.title:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)
  page.title:SetPoint("RIGHT", page.frame, "TOPRIGHT", 0, -BUTTON_HEIGHT / 2)

  local listTop = -BUTTON_HEIGHT - SECTION_GAP
  ListView.card(page.frame, listTop)
  page.scrollBox = ListView.scrollList(page.frame, listTop, function(row, slot)
    page.rows[row] = true
    row.slot = slot
    fillRow(row, slot.line)
  end, lineHeight)
  -- The rows on screen are as wide as another design's page.
  ns.onDesign(function()
    for row in pairs(page.rows) do
      if row.slot then
        fillRow(row, row.slot.line)
      end
    end
  end)
  return page
end

-- Adds to `lines` the first `limit` of `rows`, each as lineOf(row) gives
-- it, and under them, when there are more, a line that shows them all:
-- "Show all 34 sessions". expanded: a table of the page's, whose `key`
-- keeps that they are shown; refresh() fills the page again.
function ns.PageView.addRows(lines, rows, limit, lineOf, options)
  local shown = options.expanded[options.key] and #rows or math.min(limit, #rows)
  for index = 1, shown do
    table.insert(lines, lineOf(rows[index]))
  end
  local total = options.total or #rows
  if shown < total then
    table.insert(lines, {
      text = ("Show all %d %s"):format(total, options.noun), grey = true,
      onClick = function()
        options.expanded[options.key] = true
        options.refresh()
      end,
    })
  end
end
