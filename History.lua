-- In-game layer: the History section of the main window. It has two views,
-- sibling frames of the section's pane, one shown at a time:
-- - the list view shows tracker:history(), every stopped session, newest
--   first, one row each in a ScrollBox list view: of every character, or
--   of the logged-in one alone, as a row of choice buttons above it
--   picks, as the Zones section's do. The choice is not saved: the list
--   opens on all characters after a reload;
-- - the detail view shows one session's detail from the tracker
--   (tracker:sessionDetail, tracker:stop or tracker:latestDetail): its
--   figures, the unreadable-line warning when there were any, and a
--   table in a ScrollBox that shows either every item looted by value or
--   the session's spending (each money category, then each consumable
--   used, most first), as two buttons above it choose, with a Back button
--   to the list, a Copy button and a Delete button.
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
-- Copy opens the copy box over the detail view: the session as plain text
-- (ns.sessionCopyText) in a read-only edit box, selected, so that Ctrl+C
-- copies it to paste into Discord or a forum. Escape or Close closes it,
-- and so does anything that hides the detail view. It is a child of the
-- main window, which needs no name of its own: the edit box takes Escape
-- while it has focus, and the main window's Escape closes both otherwise.
--
-- The list is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, through ns.refreshHistory, whenever a session
-- stops while the window is open, whichever view is shown.
--
-- List rows are buttons that keep their history row in `row.entry`;
-- clicking one asks the tracker for that session's detail and shows it,
-- and hovering one shows its start zone and start time in full. The
-- cells are compact, to fit the Net GPH column into the pane's 550
-- pixels: money without its smaller coins (ns.shortMoneyText), and the
-- start time without the year in the current year.
--
-- Item rows show how each item was priced in the Priced column, and their
-- tooltip says it in full. Right-clicking one opens a menu that gives the
-- item an item rule, or removes its rule, through the tracker. A rule
-- changes values from now on: the detail shown keeps its frozen values.
--
-- When any of a session's loot was posted at the auction house, the detail
-- also shows what it sold for, under the figures, and each item row how
-- many of it sold: SalesSection.lua adds them (ns.addSalesToDetail).
--
-- For other modules:
--   ns.refreshHistory() rebuilds the list if the section is on screen.
--   ns.openSessionDetail(detail) opens the main window on History, showing
--     a session detail as the tracker gives it.

local _, ns = ...

local HEADING_HEIGHT = ns.ListView.HEADING_HEIGHT
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local FIGURE_HEIGHT = 16
local LABEL_WIDTH = 110
local FIGURE_COLUMN_WIDTH = 270
local SECTION_GAP = 8
local SCOPE_BUTTON_WIDTH = 120

-- Rebuilding the list keeps its scroll position, so that Back returns to
-- the list where the player was.
local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The list's columns, left to right: heading, width, justification and how
-- a history row's cell reads. A session stored before spending was
-- counted has no net GPH, which reads "—".
local LIST_COLUMNS = {
  {
    heading = "Started", width = 66, justify = "LEFT",
    text = function(row) return ns.shortTimestampText(row.startedAt) end,
  },
  {
    heading = "Character", width = 80, justify = "LEFT",
    text = function(row) return ns.characterText(row.character) end,
  },
  {
    heading = "Start zone", width = 96, justify = "LEFT",
    text = function(row) return ns.startZoneText(row.startZone) end,
  },
  {
    heading = "Active", width = 48, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
  },
  {
    heading = "Total", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.total) end,
  },
  {
    heading = "GPH", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.gph) end,
  },
  {
    heading = "Net GPH", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.netGph) end,
  },
}

-- The colour of each pricing mark (Text.lua); its text is ns.pricedText's.
local PRICING_COLORS = ns.PRICING_COLORS

-- How each money category a session spends in reads.
local SPENDING_TEXT = {
  merchant = "Vendor purchases",
  repair = "Repairs",
  flight = "Flights",
}

-- The note after a consumable used that was partly bought during the
-- session: those units count 0, so Qty times Each is more than Value.
local BOUGHT_NOTE = " |cff999999(%d bought)|r"

-- The note after a looted item some of which sold at the auction house
-- (SalesSection.lua, ns.addSalesToDetail).
local SOLD_NOTE = " |cff999999(%d sold)|r"

-- An item cell: the item's link, with how many were bought during the
-- session for a consumable used, or how many sold for a looted item; a
-- money category's label.
local function itemCellText(item)
  if not item.link then
    return item.label
  end
  if item.fromPurchase and item.fromPurchase > 0 then
    return item.link .. BOUGHT_NOTE:format(item.fromPurchase)
  end
  if item.sold then
    return item.link .. SOLD_NOTE:format(item.sold)
  end
  return item.link
end

-- The items table's columns, left to right, as LIST_COLUMNS, reading an
-- element of the table: a session detail's item (looted, or a consumable
-- used), or, in the Spending view, a money category's row, { label,
-- value }, which has no link, quantity or pricing.
local ITEM_COLUMNS = {
  {
    heading = "Item", width = 190, justify = "LEFT",
    text = itemCellText,
  },
  {
    heading = "Qty", width = 40, justify = "RIGHT",
    text = function(item) return item.quantity and tostring(item.quantity) or "" end,
  },
  {
    heading = "Each", width = 92, justify = "RIGHT",
    text = function(item) return item.itemValue and GetMoneyString(item.itemValue) or "" end,
  },
  {
    heading = "Value", width = 92, justify = "RIGHT",
    text = function(item) return GetMoneyString(item.value) end,
  },
  {
    heading = "Priced", width = 94, justify = "RIGHT",
    text = function(item) return item.pricing and ns.pricedText(item.pricing, item) or "" end,
  },
}
local PRICED_COLUMN = #ITEM_COLUMNS

-- The two views of the table, each with its first heading, what it says
-- when empty, and its elements from a session detail.
local TABLE_VIEWS = {
  {
    id = "items", label = "Items looted", heading = "Item",
    empty = function() return "No items looted." end,
    elements = function(detail) return detail.items end,
  },
  {
    id = "spending", label = "Spending", heading = "Spent on",
    empty = function(detail)
      if detail.spent == nil then
        return "Spending wasn't counted when this session was played."
      end
      return "Nothing spent."
    end,
    elements = function(detail)
      local elements = {}
      for _, spending in ipairs(detail.spending) do
        local label = SPENDING_TEXT[spending.category] or spending.category
        table.insert(elements, { label = label, value = spending.copper })
      end
      for _, item in ipairs(detail.consumed) do
        table.insert(elements, item)
      end
      return elements
    end,
  },
}
local VIEW_BUTTON_WIDTH = 110

-- The list's scopes, in button order: which history rows each keeps, and
-- what the list says with none.
local SCOPES = {
  {
    id = "character", label = "This character",
    keeps = function(row) return row.character == ns.tracker.character end,
    empty = "No sessions on this character yet.",
  },
  {
    id = "all", label = "All characters",
    keeps = function() return true end,
    empty = "No sessions yet. Press Start on the frame, or type /kz start where you farm.",
  },
}

-- A session's costs: its spending and the value of its consumables used,
-- so that Total less Costs is net gold. Nil for a session stored before
-- either was counted.
local function costs(detail)
  if detail.spent == nil and detail.consumedValue == nil then
    return nil
  end
  return (detail.spent or 0) + (detail.consumedValue or 0)
end

-- The detail's figure rows in two columns, top to bottom: label and how a
-- session detail's figure reads. The first column says what the session
-- was and what it earned, the second its rates and costs. A session
-- stored before spending was counted has no spending figures;
-- ns.signedMoneyText shows "—" for them.
local FIGURE_COLUMNS = {
  {
    { label = "Character", text = function(d) return ns.characterText(d.character) end },
    { label = "Start zone", text = function(d) return ns.startZoneText(d.startZone) end },
    { label = "Started", text = function(d) return ns.timestampText(d.startedAt) end },
    { label = "Stopped", text = function(d) return ns.timestampText(d.stoppedAt) end },
    { label = "Active time", text = function(d) return ns.activeTimeText(d.activeTime) end },
    { label = "Raw gold", text = function(d) return GetMoneyString(d.rawGold) end },
    { label = "Looted item value", text = function(d) return GetMoneyString(d.lootedItemValue) end },
    { label = "Total", text = function(d) return GetMoneyString(d.total) end },
  },
  {
    { label = "GPH", text = function(d) return GetMoneyString(d.gph) end },
    { label = "GPH w/o top drop", text = function(d) return GetMoneyString(d.gphWithoutTop) end },
    { label = "Spending", text = function(d) return ns.signedMoneyText(d.spent) end },
    { label = "Consumables used", text = function(d) return ns.signedMoneyText(d.consumedValue) end },
    { label = "Costs", text = function(d) return ns.signedMoneyText(costs(d)) end },
    { label = "Net gold", text = function(d) return ns.signedMoneyText(d.net) end },
    { label = "Net GPH", text = function(d) return ns.signedMoneyText(d.netGph) end },
  },
}
local FIGURE_ROWS = math.max(#FIGURE_COLUMNS[1], #FIGURE_COLUMNS[2])

local pane -- the section's pane, built with the main window
local listView, listScrollBox, noSessions
-- The list's scope buttons by scope id, and the scope chosen: "all" until
-- the player picks another, until the UI reloads.
local scopeButtons = {}
local scope = "all"
local detailView, figureValues, warning, itemsBlock, itemScrollBox, noItems
-- The detail's estimated versus sold line (showSoldLine).
local soldLine
-- The table's view buttons by view id, its first heading, and the view
-- shown: "items" until the player picks another, until the UI reloads.
local viewButtons, firstHeading
local tableView = "items"
-- The detail's header: its usual widgets, and those that ask whether to
-- delete, one set shown at a time.
local headerWidgets, confirmWidgets, confirmText
-- The session detail on screen, nil while the list is shown.
local shownDetail
-- The copy box, its scrolling edit box, and the text it holds.
local copyBox, copyEditBox, copyText

-- The tables' helpers, shared with the other sections (ListView.lua).
local cells, headings = ns.ListView.cells, ns.ListView.headings
local scrollList, emptyText = ns.ListView.scrollList, ns.ListView.emptyText

-- Rebuilds the list from the history, keeping the rows of the scope
-- chosen. `startAtTop` drops the scroll position, for a new scope.
local function rebuildList(startAtTop)
  local chosen
  for _, entry in ipairs(SCOPES) do
    scopeButtons[entry.id]:SetSelected(entry.id == scope)
    if entry.id == scope then
      chosen = entry
    end
  end
  local rows = {}
  for _, row in ipairs(ns.tracker:history()) do
    if chosen.keeps(row) then
      table.insert(rows, row)
    end
  end
  listScrollBox:SetDataProvider(CreateDataProvider(rows), not startAtTop and RETAIN_SCROLL or nil)
  noSessions:SetText(chosen.empty)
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

-- Opens the copy box on the shown session, its text selected and the
-- edit box focused, so that Ctrl+C copies it at once.
local function showCopyBox()
  copyText = ns.sessionCopyText(shownDetail)
  copyBox:Show()
  copyEditBox:SetText(copyText)
  copyEditBox:SetFocus()
  copyEditBox:GetEditBox():HighlightText()
end

local function showList()
  shownDetail = nil
  detailView:Hide()
  listView:Show()
end

-- Fills the table from the shown detail, in the view chosen.
local function fillTable()
  for _, view in ipairs(TABLE_VIEWS) do
    viewButtons[view.id]:SetSelected(view.id == tableView)
    if view.id == tableView then
      local elements = view.elements(shownDetail)
      firstHeading:SetText(view.heading)
      itemScrollBox:SetDataProvider(CreateDataProvider(elements))
      noItems:SetText(view.empty(shownDetail))
      noItems:SetShown(#elements == 0)
    end
  end
end

-- Shows the detail's estimated versus sold line at `y` when any of its
-- loot was posted (SalesSection.lua), and returns the `y` below it.
local function showSoldLine(detail, y)
  local text = ns.soldLineText(detail)
  soldLine:SetShown(text ~= nil)
  if not text then
    return y
  end
  soldLine:SetText(text)
  soldLine:SetPoint("TOPLEFT", 0, y)
  return y - FIGURE_HEIGHT - SECTION_GAP
end

-- Lays out the detail view for `detail` from the figures down: the
-- warning only when some lines were unreadable, the sold line only when
-- some loot was posted, then the view buttons over the table.
local function showDetail(detail)
  ns.addSalesToDetail(detail)
  shownDetail = detail
  setConfirmingDelete(false)
  copyBox:Hide()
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
  y = showSoldLine(detail, y)
  for index, view in ipairs(TABLE_VIEWS) do
    viewButtons[view.id]:SetPoint("TOPLEFT", (index - 1) * (VIEW_BUTTON_WIDTH + SECTION_GAP / 2), y)
  end
  itemsBlock:SetPoint("TOPLEFT", 0, y - BUTTON_HEIGHT - SECTION_GAP / 2)
  fillTable()

  listView:Hide()
  detailView:Show()
end

-- Fills a list row from a history row. The ScrollBox recycles row frames,
-- so a frame gets its cells, click handler and tooltip the first time it
-- is used.
local function initListRow(row, entry)
  if not row.cells then
    row.cells = cells(row, LIST_COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnClick", function(self)
      local detail, reason = ns.tracker:sessionDetail(self.entry.key)
      if detail then
        showDetail(detail)
      else
        ns.print(reason)
        rebuildList()
      end
    end)
    row:SetScript("OnEnter", function(self)
      local shown = self.entry
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.startZoneText(shown.startZone))
      GameTooltip:AddLine(("%s, started %s"):format(
        ns.characterText(shown.character), ns.timestampText(shown.startedAt)), 1, 1, 1)
      GameTooltip:AddLine("Click for the session's detail.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry = entry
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
  local itemID = link and ns.ItemLinks.itemID(link)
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

-- Fills a table row from an element of the table; hovering an item shows
-- its tooltip and how it was priced, and right-clicking it opens its
-- menu. A money category's row has neither.
local function initItemRow(row, item)
  if not row.cells then
    row.cells = cells(row, ITEM_COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", openItemMenu)
    row:SetScript("OnEnter", function(self)
      local shown = self.item
      if not shown.link then
        return
      end
      local color = PRICING_COLORS[shown.pricing]
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(shown.link)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(ns.pricedExplanation(shown.pricing, shown), color.r, color.g, color.b, true)
      local sales = ns.salesText(shown)
      if sales then
        GameTooltip:AddLine(sales, 1, 1, 1, true)
      end
      if shown.fromPurchase and shown.fromPurchase > 0 then
        GameTooltip:AddLine(("%d of the %d used were bought during the session. Their cost is in Vendor"
          .. " purchases, so they count 0 here."):format(shown.fromPurchase, shown.quantity), 1, 1, 1, true)
      end
      if shown.sold then
        GameTooltip:AddLine(("%d of the %d looted sold at the auction house."):format(shown.sold, shown.quantity),
          1, 1, 1, true)
      end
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
  local color = PRICING_COLORS[item.pricing] or PRICING_COLORS.ah
  row.cells[PRICED_COLUMN]:SetTextColor(color.r, color.g, color.b)
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(listView, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuildList(true)
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + SECTION_GAP / 2), 0)
    scopeButtons[entry.id] = button
  end
  local y = -BUTTON_HEIGHT - SECTION_GAP
  headings(listView, LIST_COLUMNS, y)
  listScrollBox = scrollList(listView, y - HEADING_HEIGHT, initListRow)
  noSessions = emptyText(listView, "")
  noSessions:SetPoint("TOPLEFT", 0, y - HEADING_HEIGHT - 4)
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

  local copy = headerButton("Copy", showCopyBox)
  copy:SetPoint("RIGHT", delete, "LEFT", -SECTION_GAP, 0)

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

  headerWidgets = { back, title, copy, delete }
  confirmWidgets = { confirmText, confirm, cancel }
  setConfirmingDelete(false)
  -- Hiding the view, or the window or pane around it, drops the question,
  -- so that it is never still up when the detail is next shown.
  detailView:SetScript("OnHide", function()
    setConfirmingDelete(false)
    copyBox:Hide()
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
  soldLine = fontString(detailView, "GameFontHighlightSmall", 2 * FIGURE_COLUMN_WIDTH)

  -- The view buttons and the table, placed by showDetail below the
  -- warning.
  viewButtons = {}
  for _, view in ipairs(TABLE_VIEWS) do
    viewButtons[view.id] = ns.choiceButton(detailView, view.label, VIEW_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      tableView = view.id
      fillTable()
    end)
  end
  itemsBlock = CreateFrame("Frame", nil, detailView)
  itemsBlock:SetPoint("BOTTOMRIGHT")
  local _, headingCells = headings(itemsBlock, ITEM_COLUMNS, 0)
  firstHeading = headingCells[1]
  itemScrollBox = scrollList(itemsBlock, -HEADING_HEIGHT, initItemRow)
  noItems = emptyText(itemsBlock, "")
  noItems:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
end

-- The copy box, over the whole detail view, header included, and above
-- it, so that it takes the mouse. It is there to be copied, not changed.
local function buildCopyBox()
  copyBox = CreateFrame("Frame", nil, detailView)
  copyBox:SetAllPoints()
  copyBox:SetFrameLevel(detailView:GetFrameLevel() + 20)
  copyBox:EnableMouse(true)
  copyBox:Hide()
  local background = copyBox:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.95)

  local close = CreateFrame("Button", nil, copyBox, "UIPanelButtonTemplate")
  close:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  close:SetPoint("TOPRIGHT")
  close:SetText("Close")
  close:SetScript("OnClick", function()
    copyBox:Hide()
  end)

  local title = copyBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", copyBox, "TOPLEFT", 0, -BUTTON_HEIGHT / 2)
  title:SetText("Copy this session")
  local hint = copyBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("LEFT", title, "RIGHT", SECTION_GAP, 0)
  hint:SetText("Ctrl+C copies the selected text; Escape closes.")

  local field = copyBox:CreateTexture(nil, "BORDER")
  field:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP)
  field:SetPoint("BOTTOMRIGHT")
  field:SetColorTexture(1, 1, 1, 0.05)

  copyEditBox = CreateFrame("Frame", nil, copyBox, "ScrollingEditBoxTemplate")
  copyEditBox:SetPoint("TOPLEFT", field, "TOPLEFT", 6, -6)
  copyEditBox:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -6, 6)
  -- Any change, typed or the template's newline on Enter, is undone.
  copyEditBox:RegisterCallback("OnTextChanged", function(_, editBox)
    if copyText and editBox:GetText() ~= copyText then
      copyEditBox:SetText(copyText)
      editBox:HighlightText()
    end
  end, copyBox)
  -- The template clears the focus on Escape too.
  copyEditBox:RegisterCallback("OnEscapePressed", function()
    copyBox:Hide()
  end, copyBox)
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
  buildCopyBox()
  pane:SetScript("OnShow", function()
    rebuildList()
  end)
end)
