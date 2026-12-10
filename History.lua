-- In-game layer: the History section of the main window. It has two views,
-- sibling frames of the section's pane, one shown at a time:
-- - the list view shows tracker:history(), every stopped session of every
--   character, newest first, one row each in a ScrollBox list view;
-- - the detail view shows one session's detail from the tracker
--   (tracker:sessionDetail, tracker:stop or tracker:latestDetail): its
--   figures, the unreadable-line warning when there were any, and every
--   item by value in a ScrollBox, with a Back button to the list and a
--   Delete button.
-- It reads nothing but the tracker's calls.
--
-- Delete asks for confirmation first, the way the GPH frame's Stop does:
-- the detail's header swaps its buttons for a question naming the session's
-- character and start time, with Delete and Cancel. Confirming asks the
-- tracker to delete the session and returns to the list, rebuilt; a
-- refusal prints the tracker's reason. The question goes away whenever the
-- detail view hides: Back, another section, Escape or the close button.
-- There is no "clear all".
--
-- The list is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, through ns.refreshHistory, whenever a session
-- stops while the window is open, whichever view is shown.
--
-- List rows are buttons that keep their history row's key in `row.key`;
-- clicking one asks the tracker for that session's detail and shows it.
--
-- Item rows show how each item was priced in the Priced column, and their
-- tooltip says it in full. Right-clicking one opens a menu that gives the
-- item an item rule, or removes its rule, through the tracker. A rule
-- changes values from now on: the detail shown keeps its frozen values.
--
-- For other modules:
--   ns.refreshHistory() rebuilds the list if the section is on screen.
--   ns.openSessionDetail(detail) opens the main window on History, showing
--     a session detail as the tracker gives it.

local _, ns = ...

local ROW_HEIGHT = 18
local HEADING_HEIGHT = 20
local COLUMN_GAP = 4
local SCROLL_BAR_GAP = 4
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local FIGURE_HEIGHT = 16
local LABEL_WIDTH = 110
local FIGURE_COLUMN_WIDTH = 270
local SECTION_GAP = 8

-- Rebuilding the list keeps its scroll position, so that Back returns to
-- the list where the player was.
local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The list's columns, left to right: heading, width, justification and how
-- a history row's cell reads.
local LIST_COLUMNS = {
  {
    heading = "Started", width = 96, justify = "LEFT",
    text = function(row) return ns.timestampText(row.startedAt) end,
  },
  {
    heading = "Character", width = 86, justify = "LEFT",
    text = function(row) return ns.characterText(row.character) end,
  },
  {
    heading = "Start zone", width = 96, justify = "LEFT",
    text = function(row) return ns.startZoneText(row.startZone) end,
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

-- The colour of each pricing mark; its text is ns.pricedText's.
local PRICING_COLORS = {
  ah = { r = 1, g = 1, b = 1 },
  stale = { r = 1, g = 0.6, b = 0.2 },
  vendor = { r = 1, g = 1, b = 1 },
  fixed = { r = 0.5, g = 0.8, b = 1 },
  ignored = { r = 0.6, g = 0.6, b = 0.6 },
  unpriced = { r = 0.6, g = 0.6, b = 0.6 },
}

-- The items table's columns, left to right, as LIST_COLUMNS, reading a
-- session detail's item.
local ITEM_COLUMNS = {
  { heading = "Item", width = 190, justify = "LEFT", text = function(item) return item.link end },
  { heading = "Qty", width = 40, justify = "RIGHT", text = function(item) return tostring(item.quantity) end },
  {
    heading = "Each", width = 92, justify = "RIGHT",
    text = function(item) return GetMoneyString(item.itemValue) end,
  },
  {
    heading = "Value", width = 92, justify = "RIGHT",
    text = function(item) return GetMoneyString(item.value) end,
  },
  {
    heading = "Priced", width = 94, justify = "RIGHT",
    text = function(item) return ns.pricedText(item.pricing, item) end,
  },
}
local PRICED_COLUMN = #ITEM_COLUMNS

-- The detail's figure rows in two columns, top to bottom: label and how a
-- session detail's figure reads.
local FIGURE_COLUMNS = {
  {
    { label = "Character", text = function(d) return ns.characterText(d.character) end },
    { label = "Start zone", text = function(d) return ns.startZoneText(d.startZone) end },
    { label = "Started", text = function(d) return ns.timestampText(d.startedAt) end },
    { label = "Stopped", text = function(d) return ns.timestampText(d.stoppedAt) end },
    { label = "Active time", text = function(d) return ns.activeTimeText(d.activeTime) end },
  },
  {
    { label = "Raw gold", text = function(d) return GetMoneyString(d.rawGold) end },
    { label = "Looted item value", text = function(d) return GetMoneyString(d.lootedItemValue) end },
    { label = "Total", text = function(d) return GetMoneyString(d.total) end },
    { label = "Per hour", text = function(d) return GetMoneyString(d.gph) end },
  },
}
local FIGURE_ROWS = math.max(#FIGURE_COLUMNS[1], #FIGURE_COLUMNS[2])

local pane -- the section's pane, built with the main window
local listView, listScrollBox, noSessions
local detailView, figureValues, warning, itemsBlock, itemScrollBox, noItems
-- The detail's header: its usual widgets, and those that ask whether to
-- delete, one set shown at a time.
local headerWidgets, confirmWidgets, confirmText
-- The session detail on screen, nil while the list is shown.
local shownDetail

-- One cell per column across `parent`, from its left edge.
local function cells(parent, columns, template)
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

-- A row of column headings across the top of `parent`, `y` from its top.
local function headings(parent, columns, y)
  local row = CreateFrame("Frame", nil, parent)
  row:SetPoint("TOPLEFT", 0, y)
  row:SetPoint("TOPRIGHT", 0, y)
  row:SetHeight(HEADING_HEIGHT)
  for index, cell in ipairs(cells(row, columns, "GameFontNormalSmall")) do
    cell:SetText(columns[index].heading)
  end
  return row
end

-- A ScrollBox list view with its scroll bar, filling `parent` from `y`
-- below its top. initRow(row, element) fills a recycled row button.
local function scrollList(parent, y, initRow)
  local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scrollBar:SetPoint("TOPRIGHT", 0, y)
  scrollBar:SetPoint("BOTTOMRIGHT")

  local scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 0, y)
  scrollBox:SetPoint("BOTTOMRIGHT", scrollBar, "BOTTOMLEFT", -SCROLL_BAR_GAP, 0)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
  return scrollBox
end

-- A greyed line of text, hidden until wanted.
local function emptyText(parent, text)
  local line = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  line:SetText(text)
  line:Hide()
  return line
end

local function rebuildList()
  local rows = ns.tracker:history()
  listScrollBox:SetDataProvider(CreateDataProvider(rows), RETAIN_SCROLL)
  noSessions:SetShown(#rows == 0)
end

-- Shows the question whether to delete the shown session, or the header's
-- usual Back, title and Delete.
local function setConfirmingDelete(confirming)
  for _, widget in ipairs(headerWidgets) do
    widget:SetShown(not confirming)
  end
  for _, widget in ipairs(confirmWidgets) do
    widget:SetShown(confirming)
  end
  if confirming then
    confirmText:SetText(("Delete %s's session started %s?"):format(
      ns.characterText(shownDetail.character), ns.timestampText(shownDetail.startedAt)))
  end
end

local function showList()
  shownDetail = nil
  detailView:Hide()
  listView:Show()
end

-- Lays out the detail view for `detail` from the figures down: the
-- warning only when some lines were unreadable, then the items table.
local function showDetail(detail)
  shownDetail = detail
  setConfirmingDelete(false)
  for columnIndex, column in ipairs(FIGURE_COLUMNS) do
    for rowIndex, figure in ipairs(column) do
      figureValues[columnIndex][rowIndex]:SetText(figure.text(detail))
    end
  end

  local y = -BUTTON_HEIGHT - SECTION_GAP - FIGURE_HEIGHT * FIGURE_ROWS - SECTION_GAP
  warning:SetShown(detail.unreadableLines > 0)
  if detail.unreadableLines > 0 then
    warning:SetText(("%d loot lines couldn't be read, so the totals may be low."):format(detail.unreadableLines))
    warning:SetPoint("TOPLEFT", 0, y)
    y = y - FIGURE_HEIGHT - SECTION_GAP
  end
  itemsBlock:SetPoint("TOPLEFT", 0, y)

  itemScrollBox:SetDataProvider(CreateDataProvider(detail.items))
  noItems:SetShown(#detail.items == 0)

  listView:Hide()
  detailView:Show()
end

-- Fills a list row from a history row. The ScrollBox recycles row frames,
-- so a frame gets its cells and click handler the first time it is used.
local function initListRow(row, entry)
  if not row.cells then
    row.cells = cells(row, LIST_COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnClick", function(self)
      local detail, reason = ns.tracker:sessionDetail(self.key)
      if detail then
        showDetail(detail)
      else
        ns.print(reason)
        rebuildList()
      end
    end)
  end
  row.key = entry.key
  for index, column in ipairs(LIST_COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
end

-- The right-click menu of an item row: the item rules it can be given,
-- and Remove rule when it has one, each set through ns.setItemRule
-- (Values.lua). A fixed price needs typing, so that opens the Values
-- section with the item filled in.
local function openItemMenu(row)
  local link = row.item.link
  local itemID = ns.ItemLinks.itemID(link)
  if not itemID then
    return
  end
  local name = link:match("|h%[(.-)%]|h") or link
  MenuUtil.CreateContextMenu(row, function(_, rootDescription)
    rootDescription:CreateTitle(name)
    rootDescription:CreateButton("Value at vendor value", function()
      ns.setItemRule(itemID, { kind = "vendor" })
    end)
    rootDescription:CreateButton("Ignore this item", function()
      ns.setItemRule(itemID, { kind = "ignore" })
    end)
    rootDescription:CreateButton("Set a fixed price…", function()
      ns.openValueRule(link)
    end)
    if ns.tracker:itemRule(itemID) then
      rootDescription:CreateButton("Remove rule", function()
        ns.setItemRule(itemID, nil)
      end)
    end
  end)
end

-- Fills an items table row from a session detail's item; hovering it
-- shows the item's tooltip and how it was priced, and right-clicking it
-- opens its menu.
local function initItemRow(row, item)
  if not row.cells then
    row.cells = cells(row, ITEM_COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", openItemMenu)
    row:SetScript("OnEnter", function(self)
      local shown = self.item
      local color = PRICING_COLORS[shown.pricing]
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(shown.link)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(ns.pricedExplanation(shown.pricing, shown), color.r, color.g, color.b, true)
      GameTooltip:AddLine("Right-click for item rules.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.item = item
  for index, column in ipairs(ITEM_COLUMNS) do
    row.cells[index]:SetText(column.text(item))
  end
  local color = PRICING_COLORS[item.pricing]
  row.cells[PRICED_COLUMN]:SetTextColor(color.r, color.g, color.b)
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  headings(listView, LIST_COLUMNS, 0)
  listScrollBox = scrollList(listView, -HEADING_HEIGHT, initListRow)
  noSessions = emptyText(listView, "No sessions yet.")
  noSessions:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
end

local function fontString(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

local function buildDetail()
  detailView = CreateFrame("Frame", nil, pane)
  detailView:SetAllPoints()
  detailView:Hide()

  -- The header holds the detail's buttons: Back on the left, Delete on the
  -- right; while confirming, the question with Delete and Cancel.
  local detailHeader = CreateFrame("Frame", nil, detailView)
  detailHeader:SetPoint("TOPLEFT")
  detailHeader:SetPoint("TOPRIGHT")
  detailHeader:SetHeight(BUTTON_HEIGHT)

  local function headerButton(text, onClick)
    local button = CreateFrame("Button", nil, detailHeader, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
  end

  local back = headerButton("Back", showList)
  back:SetPoint("LEFT")

  local title = detailHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)
  title:SetText("Session detail")

  local delete = headerButton("Delete", function()
    setConfirmingDelete(true)
  end)
  delete:SetPoint("RIGHT")

  local cancel = headerButton("Cancel", function()
    setConfirmingDelete(false)
  end)
  cancel:SetPoint("RIGHT")

  local confirm = headerButton("Delete", function()
    local deleted, reason = ns.tracker:deleteSession(shownDetail.key)
    if not deleted then
      ns.print(reason)
    end
    rebuildList()
    showList()
  end)
  confirm:SetPoint("RIGHT", cancel, "LEFT", -SECTION_GAP, 0)

  confirmText = detailHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  confirmText:SetPoint("LEFT")
  confirmText:SetPoint("RIGHT", confirm, "LEFT", -SECTION_GAP, 0)
  confirmText:SetJustifyH("LEFT")
  confirmText:SetWordWrap(false)

  headerWidgets = { back, title, delete }
  confirmWidgets = { confirmText, confirm, cancel }
  setConfirmingDelete(false)
  -- Hiding the view, or the window or pane around it, drops the question,
  -- so that it is never still up when the detail is next shown.
  detailView:SetScript("OnHide", function()
    setConfirmingDelete(false)
  end)

  figureValues = {}
  for columnIndex, column in ipairs(FIGURE_COLUMNS) do
    local x = (columnIndex - 1) * FIGURE_COLUMN_WIDTH
    figureValues[columnIndex] = {}
    for rowIndex, figure in ipairs(column) do
      local y = -BUTTON_HEIGHT - SECTION_GAP - (rowIndex - 1) * FIGURE_HEIGHT
      local label = fontString(detailView, "GameFontNormalSmall", LABEL_WIDTH)
      label:SetPoint("TOPLEFT", x, y)
      label:SetText(figure.label)
      local value = fontString(detailView, "GameFontHighlightSmall", FIGURE_COLUMN_WIDTH - LABEL_WIDTH)
      value:SetPoint("TOPLEFT", x + LABEL_WIDTH, y)
      figureValues[columnIndex][rowIndex] = value
    end
  end

  warning = fontString(detailView, "GameFontHighlightSmall", 2 * FIGURE_COLUMN_WIDTH)
  warning:SetTextColor(1, 0.2, 0.2)

  -- The items table, its top placed by showDetail below the warning.
  itemsBlock = CreateFrame("Frame", nil, detailView)
  itemsBlock:SetPoint("BOTTOMRIGHT")
  headings(itemsBlock, ITEM_COLUMNS, 0)
  itemScrollBox = scrollList(itemsBlock, -HEADING_HEIGHT, initItemRow)
  noItems = emptyText(itemsBlock, "No items looted.")
  noItems:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
end

function ns.refreshHistory()
  if pane and pane:IsVisible() then
    rebuildList()
  end
end

function ns.openSessionDetail(detail)
  ns.openMainWindow("history")
  showDetail(detail)
end

ns.addMainWindowSection("history", "History", function(builtPane)
  pane = builtPane
  buildList()
  buildDetail()
  pane:SetScript("OnShow", rebuildList)
end)
