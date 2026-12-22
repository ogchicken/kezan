-- In-game layer: the session detail view, the one way Kezan shows a
-- session detail as the tracker gives it, of a stopped session
-- (tracker:sessionDetail, tracker:stop or tracker:latestDetail, in the
-- History section) or of the current one (tracker:currentDetail, in the
-- Session section), so that both look the same. Each section builds its
-- own view under a header of its own buttons. Top to bottom, a view has:
-- - the figures, in two columns;
-- - the detail blocks, each only when it has something to show, in
--   BLOCK_ORDER's order: how it stands against your usual there
--   (UI/UsualHere.lua), the kill figures (UI/Sections/Mobs.lua), the Reals
--   (UI/Reals.lua), the warnings (lines that couldn't be read, here, and
--   hidden loot, UI/Sections/Mobs.lua), the sold line (UI/Sections/Sales.lua), the lines on
--   today's prices and on the safe share (UI/TodayPrices.lua), the note and
--   when the session was re-priced, then the raid night box (UI/Raid.lua);
-- - a row of tab buttons, each as wide as its label, wrapping to a second
--   row when they would pass the pane's width, over a table in a
--   ScrollBox that shows the tab chosen: every item looted, or the
--   session's spending (each money category, then each consumable used,
--   most first), or a tab another file adds (Sources, Over time, the raid
--   night's Bosses and Pulls, Mobs & nodes). Looted items are listed by
--   value; the current session's can be listed newest looted first
--   instead, as two buttons choose, and are until the player picks By
--   value. The two buttons sit at the right of the tab row, or on a row of
--   their own under it when the tabs leave no room.
-- It reads nothing but the tracker's calls.
--
-- Item rows show how each item was priced in the Priced column, and their
-- tooltip says it in full. Right-clicking one opens a menu that opens the
-- item's page (UI/Sections/Items.lua), and gives the item an item rule, or
-- removes its rule, through the tracker. A rule
-- changes values from now on: a stopped session keeps its frozen values,
-- and the current session takes the new ones at its next refresh.
--
-- The note is set in the note box: Enter or leaving the box keeps it
-- (tracker:setNote for the current session, tracker:setStoredNote for a
-- stopped one), Escape puts back the note as it was.
--
-- The copy box opens over the whole section, header included: the
-- session as plain text (ns.sessionCopyText) in a read-only edit box,
-- selected, so that Ctrl+C copies it to paste into Discord or a forum.
-- Escape or Close closes it, and so does anything that hides the view.
--
-- Extension points, for files that add to every session detail. Call them
-- at file load, before the main window is built. Blocks show in
-- BLOCK_ORDER's order and tabs in TAB_ORDER's, by id, whatever the file
-- load order; one not listed comes after, in the order added:
--   ns.addSessionDetailBlock(block) adds a block below the figures.
--     block.id names it. block.build(frame) runs once per view, given
--     the block's own frame, as wide as the view. block.fill(frame,
--     detail) runs each time a detail is shown, the current session's
--     every few seconds, and returns the block's height in pixels: 0
--     hides it.
--   ns.addSessionDetailTab(tab) adds a tab: a button over the table and
--     what the table shows when it is chosen. tab = { id, label, empty,
--     elements, columns, heading, initRow, shown, sortable }:
--     - elements(detail): the table's rows, a list;
--     - empty(detail): what the table says when it has none;
--     - columns: as UI/ListView.lua's, { heading, width, justify, text };
--       the item columns when nil (Item, Qty, Each, Value, Priced), each
--       row then read as a session detail's item, or as { label, value }
--       for a row with no item, such as a money category;
--     - heading: the first column's heading, instead of the columns' own;
--     - initRow(row, element): fills a recycled row button; when nil,
--       the item rows' own for the item columns, else each cell's text;
--     - shown(detail): whether the tab applies to this detail; always
--       when nil;
--     - sortable: true for a list of items that the current session can
--       show newest looted first (StoredSession.newestFirst).
--
-- For other modules:
--   ns.addItemRuleButtons(rootDescription, itemID, link) adds the item
--     rules to an item's right-click menu; link may be nil while the
--     client has not loaded the item.
--
-- For the sections:
--   ns.SessionDetail.new(host, top) builds a view in the frame `host`,
--     filling it from `top` pixels below its top, its copy box over the
--     whole of `host`. It returns the view:
--     view.frame, the view's frame;
--     view:show(detail, keepScroll) shows a session detail; keepScroll
--       keeps the table's scroll position, for a refresh of the same
--       session;
--     view:copy() opens the copy box on the detail shown.

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local FIGURE_HEIGHT = 16
local INPUT_HEIGHT = 20
local LABEL_WIDTH = 110
local FIGURE_COLUMN_WIDTH = 270
local SECTION_GAP = 8
-- A tab button is its label's width and this much more, and no
-- narrower than MIN_TAB_WIDTH.
local TAB_PADDING = 20
local MIN_TAB_WIDTH = 60
-- A tab button's width when its label can't be measured.
local FALLBACK_TAB_WIDTH = 90
local ORDER_BUTTON_WIDTH = 90
local NOTE_BOX_WIDTH = 250
-- InputBoxTemplate draws its border 5 pixels outside the box, so a box
-- sits this far in from what it lines up with.
local INPUT_INSET = 6

-- Rebuilding a table keeps its scroll position on a refresh.
local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The colour of each pricing mark (UI/Text.lua); its text is ns.pricedText's.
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
-- (UI/Sections/Sales.lua, ns.addSalesToDetail).
local SOLD_NOTE = " |cff999999(%d sold)|r"

-- The tables' helpers, shared with the other sections (UI/ListView.lua).
local cells, headings = ListView.cells, ListView.headings
local scrollList, emptyText = ListView.scrollList, ListView.emptyText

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

-- The item columns, left to right, as UI/ListView.lua's, reading an element
-- of the table: a session detail's item (looted, or a consumable used),
-- or a row with no item, { label, value }, such as a money category's,
-- which has no link, quantity or pricing.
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

-- A session's costs: its spending and the value of its consumables used,
-- so that Total less Costs is net gold. Nil for a session stored before
-- either was counted.
local function costs(detail)
  if detail.spent == nil and detail.consumedValue == nil then
    return nil
  end
  return (detail.spent or 0) + (detail.consumedValue or 0)
end

-- When the session stopped: the current session hasn't yet.
local function stoppedText(detail)
  if detail.current then
    return "Not yet"
  end
  return ns.timestampText(detail.stoppedAt)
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
    { label = "Stopped", text = stoppedText },
    { label = "Active time", text = function(d) return ns.activeTimeText(d.activeTime) end },
    { label = "Raw gold", text = function(d) return GetMoneyString(d.rawGold) end },
    { label = "Looted item value", text = function(d) return GetMoneyString(d.lootedItemValue) end },
    { label = "Total", text = function(d) return ns.signedMoneyText(d.total) end },
  },
  {
    { label = "GPH", text = function(d) return ns.signedMoneyText(d.gph) end },
    { label = "GPH w/o top drop", text = function(d) return ns.signedMoneyText(d.gphWithoutTop) end },
    { label = "Spending", text = function(d) return ns.signedMoneyText(d.spent) end },
    { label = "Consumables used", text = function(d) return ns.signedMoneyText(d.consumedValue) end },
    { label = "Costs", text = function(d) return ns.signedMoneyText(costs(d)) end },
    { label = "Net gold", text = function(d) return ns.signedMoneyText(d.net) end },
    { label = "Net GPH", text = function(d) return ns.signedMoneyText(d.netGph) end },
  },
}
local FIGURE_ROWS = math.max(#FIGURE_COLUMNS[1], #FIGURE_COLUMNS[2])

-- The order of the blocks and of the tabs, top to bottom and left to
-- right, by id.
local BLOCK_ORDER = {
  "usual", "kills", "reals", "unreadable", "hiddenLoot", "sold", "today", "haul", "note", "raidNight",
}
local TAB_ORDER = { "items", "spending", "sources", "overTime", "bosses", "pulls", "mobs" }

-- The blocks and tabs, each list in its order once the first view is
-- built.
local blocks = {}
local tabs = {}

-- Sorts `list`, blocks or tabs, by their place in `order`; one not in it
-- goes after, in the order added.
local function sortByOrder(list, order)
  local places = {}
  for place, id in ipairs(order) do
    places[id] = place
  end
  table.sort(list, function(a, b)
    return (places[a.id] or #order + a.added) < (places[b.id] or #order + b.added)
  end)
end

local sorted = false

local function sortBlocksAndTabs()
  if not sorted then
    sortByOrder(blocks, BLOCK_ORDER)
    sortByOrder(tabs, TAB_ORDER)
    sorted = true
  end
end

function ns.addSessionDetailBlock(block)
  block.added = #blocks + 1
  table.insert(blocks, block)
end

function ns.addSessionDetailTab(tab)
  tab.added = #tabs + 1
  table.insert(tabs, tab)
end

local function fontString(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- The item rules an item can be given, and Remove rule when it has one,
-- as buttons of its right-click menu, each set through ns.setItemRule
-- (UI/Sections/ItemRules.lua). A fixed price needs typing, so that opens
-- the Values section with the item filled in.
function ns.addItemRuleButtons(rootDescription, itemID, link)
  rootDescription:CreateButton("Value at vendor value", function()
    ns.setItemRule(itemID, { kind = "vendor" })
  end)
  rootDescription:CreateButton("Ignore this item", function()
    ns.setItemRule(itemID, { kind = "ignore" })
  end)
  rootDescription:CreateButton("Set a fixed price…", function()
    ns.openValueRule(link or tostring(itemID))
  end)
  if ns.tracker:itemRule(itemID) then
    rootDescription:CreateButton("Remove rule", function()
      ns.setItemRule(itemID, nil)
    end)
  end
end

-- The right-click menu of an item row: its page and its item rules.
local function openItemMenu(row)
  local link = row.item.link
  local itemID = link and ns.ItemLinks.itemID(link)
  if not itemID then
    return
  end
  local name = link:match("|h%[(.-)%]|h") or link
  MenuUtil.CreateContextMenu(row, function(_, rootDescription)
    rootDescription:CreateTitle(name)
    ns.addItemPageButton(rootDescription, itemID, link)
    ns.addItemRuleButtons(rootDescription, itemID, link)
  end)
end

-- Fills an item row from an element of the table; hovering an item shows
-- its tooltip and how it was priced, and right-clicking it opens its
-- menu. A row with no item has neither. The item tooltip has the sales
-- line already when item tooltips show values (UI/Tooltip.lua), so it isn't
-- added again. The ScrollBox recycles row frames, so a frame gets its
-- cells and handlers the first time it is used.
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
      ns.showItemTooltip(self, shown.link, function(tooltip)
        tooltip:AddLine(" ")
        tooltip:AddLine(ns.pricedExplanation(shown.pricing, shown), color.r, color.g, color.b, true)
        -- The item tooltip's own value lines may carry the same credit.
        local credit = ns.priceCredit(shown.pricing, shown)
        if credit and not ns.tooltipHasCredit(tooltip, credit) then
          tooltip:AddLine(credit, 0.6, 0.6, 0.6, true)
        end
        if shown.fromPurchase and shown.fromPurchase > 0 then
          local one = shown.fromPurchase == 1
          tooltip:AddLine(("%d of the %d used %s bought during the session. %s cost is in Vendor"
            .. " purchases, so %s 0 here."):format(shown.fromPurchase, shown.quantity, one and "was" or "were",
            one and "Its" or "Their", one and "it counts" or "they count"), 1, 1, 1, true)
        end
        if shown.sold then
          local looted = shown.soldOf or shown.quantity
          tooltip:AddLine(looted > shown.quantity
            and ("%d of the %d looted sold at the auction house, this item's other versions included."):format(
              shown.sold, looted)
            or ("%d of the %d looted sold at the auction house."):format(shown.sold, looted), 1, 1, 1, true)
        end
        tooltip:AddLine("Right-click for its page and item rules.", 0.6, 0.6, 0.6)
      end)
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

-- A row initializer for a tab with columns of its own and no initRow:
-- each cell's text, and the row's highlight.
local function plainRowInit(columns)
  return function(row, element)
    if not row.cells then
      row.cells = cells(row, columns, "GameFontHighlightSmall")
      ns.addRowHighlight(row)
    end
    for index, column in ipairs(columns) do
      row.cells[index]:SetText(column.text(element))
    end
  end
end

-- The built-in tabs: the items looted and the spending.
ns.addSessionDetailTab({
  id = "items", label = "Items looted", sortable = true,
  empty = function() return "No items looted." end,
  elements = function(detail) return detail.items end,
})

ns.addSessionDetailTab({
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
})

-- The built-in blocks: the unreadable-line warning, then the note.
ns.addSessionDetailBlock({
  id = "unreadable",
  build = function(frame)
    frame.text = fontString(frame, "GameFontHighlightSmall", 2 * FIGURE_COLUMN_WIDTH)
    frame.text:SetPoint("LEFT")
    frame.text:SetTextColor(1, 0.2, 0.2)
  end,
  fill = function(frame, detail)
    if detail.unreadableLines == 0 then
      return 0
    end
    frame.text:SetText(("%s couldn't be read, so the totals may be low."):format(
      ns.countText(detail.unreadableLines, "loot line")))
    return FIGURE_HEIGHT
  end,
})

-- Whether two session details are of the same session.
local function sameSession(a, b)
  return a ~= nil and b ~= nil and a.current == b.current and a.key == b.key and a.startedAt == b.startedAt
end

-- Keeps the note typed in the note box for the session it was typed for,
-- through the tracker, and shows it as kept. ns.refreshHistory shows it
-- in the history list. The tracker refuses only when that session is gone,
-- stopped or deleted while the note was being typed: there is nothing to
-- keep it on, so the box goes back to the note as it was, quietly.
local function saveNote(box)
  local detail = box.detail
  local text = box:GetText()
  if not detail or text == (detail.note or "") then
    return
  end
  local ok, note
  if detail.current then
    ok, note = ns.tracker:setNote(text, detail.startedAt)
  else
    ok, note = ns.tracker:setStoredNote(detail.key, text)
  end
  if not ok then
    note = detail.note
  end
  detail.note = note
  box:SetText(note or "")
  ns.refreshHistory()
end

ns.addSessionDetailBlock({
  id = "note",
  build = function(frame)
    local label = fontString(frame, "GameFontNormalSmall", LABEL_WIDTH)
    label:SetPoint("LEFT")
    label:SetText("Note")

    local box = CreateFrame("EditBox", nil, frame, "InputBoxInstructionsTemplate")
    box:SetSize(NOTE_BOX_WIDTH, INPUT_HEIGHT)
    box:SetPoint("LEFT", LABEL_WIDTH + INPUT_INSET, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(ns.SessionNote.MAX_CHARACTERS)
    box.Instructions:ClearAllPoints()
    box.Instructions:SetPoint("TOPLEFT")
    box.Instructions:SetPoint("BOTTOMRIGHT")
    box.Instructions:SetText("Add a note, such as what you farmed")
    box:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
      self:SetText(self.detail and self.detail.note or "")
      self:ClearFocus()
    end)
    box:HookScript("OnEditFocusLost", saveNote)
    frame.box = box
    -- Hiding the view, as Back or closing the window does, keeps the note.
    frame:SetScript("OnHide", function()
      box:ClearFocus()
    end)

    frame.repriced = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.repriced:SetPoint("LEFT", box, "RIGHT", SECTION_GAP, 0)
    frame.repriced:SetPoint("RIGHT")
    frame.repriced:SetJustifyH("RIGHT")
    frame.repriced:SetWordWrap(false)
  end,
  fill = function(frame, detail)
    local box = frame.box
    -- A note being typed for another session is kept for that one first.
    if box:HasFocus() and not sameSession(box.detail, detail) then
      box:ClearFocus()
    end
    box.detail = detail
    if not box:HasFocus() then
      box:SetText(detail.note or "")
    end
    frame.repriced:SetText(detail.repricedAt and ("Re-priced " .. ns.timestampText(detail.repricedAt)) or "")
    return INPUT_HEIGHT
  end,
})

local View = {}
View.__index = View

-- The figures, top left of the view.
local function buildFigures(view)
  view.figureValues = {}
  for columnIndex, column in ipairs(FIGURE_COLUMNS) do
    local x = (columnIndex - 1) * FIGURE_COLUMN_WIDTH
    view.figureValues[columnIndex] = {}
    for rowIndex, figure in ipairs(column) do
      local y = -(rowIndex - 1) * FIGURE_HEIGHT
      local label = fontString(view.frame, "GameFontNormalSmall", LABEL_WIDTH)
      label:SetPoint("TOPLEFT", x, y)
      label:SetText(figure.label)
      local value = fontString(view.frame, "GameFontHighlightSmall", FIGURE_COLUMN_WIDTH - LABEL_WIDTH)
      value:SetPoint("TOPLEFT", x + LABEL_WIDTH, y)
      view.figureValues[columnIndex][rowIndex] = value
    end
  end
end

local function buildBlocks(view)
  view.blockFrames = {}
  for index, block in ipairs(blocks) do
    local frame = CreateFrame("Frame", nil, view.frame)
    frame:Hide()
    block.build(frame)
    view.blockFrames[index] = frame
  end
end

-- A tab button's width: its label's, padded.
local function tabWidth(button)
  local labelWidth = button.label:GetStringWidth()
  if not labelWidth or labelWidth <= 0 then
    return FALLBACK_TAB_WIDTH
  end
  return math.max(MIN_TAB_WIDTH, math.ceil(labelWidth) + TAB_PADDING)
end

-- One button per tab, and per tab its table: its headings over a
-- ScrollBox, and what it says when empty. Placed by View:show.
local function buildTabs(view)
  view.tabButtons, view.tables = {}, {}
  for _, tab in ipairs(tabs) do
    local button = ns.choiceButton(view.frame, tab.label, FALLBACK_TAB_WIDTH, BUTTON_HEIGHT, function()
      view.tab = tab.id
      view:show(view.detail)
    end)
    button:SetWidth(tabWidth(button))
    view.tabButtons[tab.id] = button
    local columns = tab.columns or ITEM_COLUMNS
    local initRow = tab.initRow or (tab.columns and plainRowInit(tab.columns)) or initItemRow
    local frame = CreateFrame("Frame", nil, view.frame)
    frame:SetPoint("BOTTOMRIGHT")
    local _, headingCells = headings(frame, columns, 0)
    if tab.heading then
      headingCells[1]:SetText(tab.heading)
    end
    local empty = emptyText(frame, "")
    empty:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
    -- The list view holds slots, not elements, so that a refresh that
    -- reads the same can give each slot its new element (rebindRows).
    local shown = { frame = frame, columns = columns, empty = empty, initRow = initRow, rows = {} }
    shown.scrollBox = scrollList(frame, -HEADING_HEIGHT, function(row, slot)
      shown.rows[row] = true
      row.detailSlot = slot
      initRow(row, slot.element)
    end)
    view.tables[tab.id] = shown
  end

  -- How the current session's items are ordered: "newest" until the
  -- player picks By value, until the UI reloads.
  view.orderButtons = {}
  local orders = { { id = "value", label = "By value" }, { id = "newest", label = "Newest first" } }
  for index, order in ipairs(orders) do
    local button = ns.choiceButton(view.frame, order.label, ORDER_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      view.itemOrder = order.id
      view:show(view.detail)
    end)
    view.orderButtons[order.id] = button
    if index > 1 then
      button:SetPoint("RIGHT", view.orderButtons[orders[index - 1].id], "LEFT", -SECTION_GAP / 2, 0)
    end
  end
  view.rightOrderButton = view.orderButtons.value
  view.orderButtonsWidth = #orders * ORDER_BUTTON_WIDTH + (#orders - 1) * SECTION_GAP / 2
end

-- The copy box, over the whole of `host`, and above it, so that it takes
-- the mouse. It is there to be copied, not changed. A child of the main
-- window, it needs no name of its own: the edit box takes Escape while
-- it has focus, and the main window's Escape closes both otherwise.
local function buildCopyBox(view, host)
  local copyBox = CreateFrame("Frame", nil, host)
  copyBox:SetAllPoints()
  copyBox:SetFrameLevel(host:GetFrameLevel() + 20)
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

  local editBox = CreateFrame("Frame", nil, copyBox, "ScrollingEditBoxTemplate")
  editBox:SetPoint("TOPLEFT", field, "TOPLEFT", 6, -6)
  editBox:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -6, 6)
  -- Any change, typed or the template's newline on Enter, is undone.
  editBox:RegisterCallback("OnTextChanged", function(_, box)
    if view.copyText and box:GetText() ~= view.copyText then
      editBox:SetText(view.copyText)
      box:HighlightText()
    end
  end, copyBox)
  -- The template clears the focus on Escape too.
  editBox:RegisterCallback("OnEscapePressed", function()
    copyBox:Hide()
  end, copyBox)
  view.copyBox, view.copyEditBox = copyBox, editBox
end

-- Every cell of a table as it would read, row by row: what is on screen.
local function tableText(elements, columns)
  local texts = {}
  for _, element in ipairs(elements) do
    for _, column in ipairs(columns) do
      table.insert(texts, column.text(element))
    end
  end
  return table.concat(texts, "\n")
end

-- Gives each slot of a table its element from `elements`, which reads the
-- same as the rows shown, and fills the rows on screen again from them,
-- so that their tooltips show the new figures; a row whose tooltip is up
-- shows it again.
local function rebindRows(shown, elements)
  for index, slot in ipairs(shown.slots) do
    slot.element = elements[index]
  end
  for row in pairs(shown.rows) do
    if row:IsShown() and row.detailSlot then
      shown.initRow(row, row.detailSlot.element)
      local onEnter = row:GetScript("OnEnter")
      if onEnter and GameTooltip:IsOwned(row) then
        onEnter(row)
      end
    end
  end
end

-- Fills the table of the tab chosen from the detail shown. A refresh
-- (keepScroll) that would show the same cells keeps the rows where they
-- are, so that a row's tooltip stays up under the mouse, and only hands
-- them their new elements.
function View:fillTable(keepScroll)
  local detail = self.detail
  for _, tab in ipairs(tabs) do
    local shown = self.tables[tab.id]
    shown.frame:SetShown(tab.id == self.tab)
    if tab.id == self.tab then
      local elements = tab.elements(detail)
      if tab.sortable and detail.lootOrder and self.itemOrder == "newest" then
        elements = ns.StoredSession.newestFirst(elements, detail.lootOrder)
      end
      local text = tableText(elements, shown.columns)
      if keepScroll and text == shown.text and shown.slots and #shown.slots == #elements then
        rebindRows(shown, elements)
      else
        local slots = {}
        for index, element in ipairs(elements) do
          slots[index] = { element = element }
        end
        shown.slots = slots
        shown.scrollBox:SetDataProvider(CreateDataProvider(slots), keepScroll and RETAIN_SCROLL or nil)
      end
      -- Only this table is filled: another's text is stale once it is
      -- hidden.
      for _, other in pairs(self.tables) do
        other.text = nil
      end
      shown.text = text
      shown.empty:SetText(tab.empty(detail))
      shown.empty:SetShown(#elements == 0)
    end
  end
end

-- Whether a tab applies to a detail.
local function isTabShown(tab, detail)
  return tab.shown == nil or tab.shown(detail)
end

-- Lays out the view for `detail` from the figures down: the blocks that
-- have something to show, then the tab buttons over the table.
function View:show(detail, keepScroll)
  -- The copy box holds the text of the session it was opened on: showing
  -- another closes it.
  local before = self.detail
  if before and (before.key ~= detail.key or before.current ~= detail.current) then
    self.copyBox:Hide()
  end
  self.detail = detail
  for columnIndex, column in ipairs(FIGURE_COLUMNS) do
    for rowIndex, figure in ipairs(column) do
      self.figureValues[columnIndex][rowIndex]:SetText(figure.text(detail))
    end
  end

  local y = -FIGURE_HEIGHT * FIGURE_ROWS - SECTION_GAP
  for index, block in ipairs(blocks) do
    local frame = self.blockFrames[index]
    local height = block.fill(frame, detail) or 0
    frame:SetShown(height > 0)
    if height > 0 then
      frame:SetPoint("TOPLEFT", 0, y)
      frame:SetPoint("TOPRIGHT", 0, y)
      frame:SetHeight(height)
      y = y - height - SECTION_GAP
    end
  end

  -- A tab that doesn't apply to this detail gives way to the first.
  local chosen
  for _, tab in ipairs(tabs) do
    if tab.id == self.tab and isTabShown(tab, detail) then
      chosen = tab
    end
  end
  self.tab = (chosen or tabs[1]).id
  -- A tab that would pass the pane's right edge starts a new row; the
  -- table starts below the last.
  local x = 0
  for _, tab in ipairs(tabs) do
    local button = self.tabButtons[tab.id]
    local isShown = isTabShown(tab, detail)
    button:SetShown(isShown)
    button:SetSelected(tab.id == self.tab)
    if isShown then
      if x > 0 and x + button:GetWidth() > ns.MAIN_WINDOW_PANE_WIDTH then
        x = 0
        y = y - BUTTON_HEIGHT - SECTION_GAP / 2
      end
      button:SetPoint("TOPLEFT", x, y)
      x = x + button:GetWidth() + SECTION_GAP / 2
    end
  end
  local tabRowY = y
  y = y - BUTTON_HEIGHT - SECTION_GAP / 2

  -- The order buttons go at the right of the tab row while the tabs leave
  -- room for them, else on a row of their own under it, which the table
  -- then starts below.
  local sortable = (chosen or tabs[1]).sortable and detail.lootOrder ~= nil
  for id, button in pairs(self.orderButtons) do
    button:SetShown(sortable)
    button:SetSelected(id == self.itemOrder)
  end
  self.rightOrderButton:ClearAllPoints()
  if x + SECTION_GAP + self.orderButtonsWidth <= ns.MAIN_WINDOW_PANE_WIDTH then
    self.rightOrderButton:SetPoint("TOPRIGHT", 0, tabRowY)
  else
    self.rightOrderButton:SetPoint("TOPRIGHT", 0, y)
    if sortable then
      y = y - BUTTON_HEIGHT - SECTION_GAP / 2
    end
  end

  for _, shown in pairs(self.tables) do
    shown.frame:SetPoint("TOPLEFT", 0, y)
  end
  self:fillTable(keepScroll)
end

-- Opens the copy box on the detail shown, its text selected and the edit
-- box focused, so that Ctrl+C copies it at once.
function View:copy()
  self.copyText = ns.sessionCopyText(self.detail)
  self.copyBox:Show()
  self.copyEditBox:SetText(self.copyText)
  self.copyEditBox:SetFocus()
  self.copyEditBox:GetEditBox():HighlightText()
end

ns.SessionDetail = {}

function ns.SessionDetail.new(host, top)
  sortBlocksAndTabs()
  local view = setmetatable({ tab = tabs[1].id, itemOrder = "newest" }, View)
  view.frame = CreateFrame("Frame", nil, host)
  view.frame:SetPoint("TOPLEFT", 0, top)
  view.frame:SetPoint("BOTTOMRIGHT")
  buildFigures(view)
  buildBlocks(view)
  buildTabs(view)
  buildCopyBox(view, host)
  -- Anything that hides the view closes the copy box.
  view.frame:SetScript("OnHide", function()
    view.copyBox:Hide()
  end)
  return view
end
