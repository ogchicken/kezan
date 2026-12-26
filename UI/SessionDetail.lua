-- In-game layer: the session detail view, the one way Kezan shows a
-- session detail as the tracker gives it, of a stopped session
-- (tracker:sessionDetail, tracker:stop or tracker:latestDetail, in the
-- History section) or of the current one (tracker:currentDetail, in the
-- Session section), so that both look the same. Each section builds its
-- own view; its buttons are the section's. Top to bottom, a view has:
-- - the figures, laid out as the design chosen has them
--   (UI/SessionFigures.lua): the net GPH, how it stands against your usual
--   there, the chart of a current session, and every other figure;
-- - the detail blocks, each only when it has something to show, in
--   BLOCK_ORDER's order: the Reals (UI/Reals.lua), the other gold
--   (UI/OtherGold.lua), the warnings (lines that couldn't be read, here, and
--   hidden loot, UI/Sections/Mobs.lua), the prices to check or missing
--   (UI/PriceChecks.lua), the sold line
--   (UI/Sections/Sales.lua), what became of the loot in one line
--   (UI/Outcomes.lua), the line on today's prices (UI/TodayPrices.lua), the
--   dungeon runs' medians (UI/Runs.lua), the raid night's figures
--   (UI/Raid.lua), then the note, with when the session was re-priced, and
--   beside it the raid night box (UI/Raid.lua). Lines of text follow each
--   other with no gap, so that the table keeps its room;
-- - a row of tabs, each as wide as its label, wrapping to a second row when
--   they would pass the pane's width, over a table in a ScrollBox that shows
--   the tab chosen: every item looted, or the session's spending (each money
--   category, the largest purchases under theirs (UI/Purchases.lua), then
--   each consumable used, most first), or a tab another file
--   adds (What became of it, Sources, Over time, Runs, the raid night's
--   Bosses and Pulls, Mobs & nodes).
--   Looted items are listed by value; the current session's can be listed
--   newest looted first instead, as two buttons choose, and are until the
--   player picks Value. The two buttons sit at the right of the tab row,
--   or on a row of their own under it when the tabs leave no room.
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
--     hides it. block.hasControls is true for a block with a box to type
--     in or to tick, which gets a gap around it. block.besideWidth is for
--     one that stands at the right of the block before it instead of under
--     it: how wide it is.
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
local BUTTON_HEIGHT = 24
local LINE_HEIGHT = 16
local INPUT_HEIGHT = 20
local SECTION_GAP = 8
-- What a block with a box to type in leaves free at its right for the one
-- beside it.
local BESIDE_ROOM = 112
-- How far the copy box reaches past the pane, and how far what is in it is
-- in from its own edges.
local COPY_EDGE, COPY_PADDING = 8, 16
-- A box is drawn a little past what is typed in it, so it sits this far in
-- from what it lines up with.
local INPUT_INSET = 7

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

-- The pictures of those categories, the game's own.
local SPENDING_ICONS = {
  merchant = "Interface\\Icons\\INV_Misc_Bag_10",
  repair = "Interface\\Icons\\Trade_BlackSmithing",
  flight = "Interface\\Icons\\Ability_Mount_Wyvern_01",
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

-- What the Priced column says that a value can't be read without, as a note
-- after the item where the design has no room for that column (UI/ListView.lua,
-- `optional`).
local PRICING_NOTES = { stale = " |cffff9933(stale price)|r", unpriced = " |cff999999(no price)|r" }
local CHECK_NOTE = " |cffff9933(check price)|r"
local LEFT_OUT_NOTE = " |cff999999(left out)|r"
local isPricedLeftOut -- defined below, from the columns

local function pricingNote(item)
  if not isPricedLeftOut() then
    return ""
  end
  return item.doubt and CHECK_NOTE or item.state and LEFT_OUT_NOTE or PRICING_NOTES[item.pricing] or ""
end

-- An item cell: the item's link, with how many were bought during the
-- session for a consumable used, or how many sold for a looted item; a
-- money category's or a purchase's label.
local function itemCellText(item)
  local text = (item.link or item.label) .. pricingNote(item)
  if item.fromPurchase and item.fromPurchase > 0 then
    return text .. BOUGHT_NOTE:format(item.fromPurchase)
  end
  if item.sold then
    return text .. SOLD_NOTE:format(item.sold)
  end
  return text
end

-- The item columns, left to right, as UI/ListView.lua's, reading an element
-- of the table: a session detail's item (looted, or a consumable used),
-- or a row with no item, { label, value }, such as a money category's,
-- which has no link, quantity or pricing, or a purchase's, which has a state
-- and an icon too (ns.purchaseRows).
local ITEM_COLUMNS = {
  {
    heading = "Item", width = 190, justify = "LEFT",
    text = itemCellText,
    icon = function(item)
      return item.link and ListView.itemIcon(item.link) or item.icon or SPENDING_ICONS[item.category]
    end,
  },
  {
    heading = "Qty", width = 40, justify = "RIGHT",
    text = function(item) return item.quantity and tostring(item.quantity) or "" end,
  },
  {
    heading = "Each", width = 92, justify = "RIGHT",
    text = function(item) return item.itemValue and ns.shortMoneyText(item.itemValue) or "" end,
  },
  {
    heading = "Value", width = 92, justify = "RIGHT",
    text = function(item) return ns.shortMoneyText(item.value) end,
  },
  {
    heading = "Priced", width = 94, justify = "RIGHT", optional = true,
    text = function(item) return item.pricing and ns.pricedText(item.pricing, item) or item.state or "" end,
  },
}
local PRICED_COLUMN = #ITEM_COLUMNS
local VALUE_COLUMN = PRICED_COLUMN - 1

function isPricedLeftOut()
  return ListView.isLeftOut(ITEM_COLUMNS, PRICED_COLUMN)
end

-- The order of the blocks and of the tabs, top to bottom and left to
-- right, by id.
local BLOCK_ORDER = {
  "reals", "otherGold", "unreadable", "hiddenLoot", "prices", "sold", "outcomes", "today", "runs", "raid", "note",
  "raidNight",
}
local TAB_ORDER = { "items", "outcomes", "spending", "sources", "overTime", "runs", "bosses", "pulls", "mobs" }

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

-- The right-click menu of an item row (UI/Sections/Items.lua). A purchase's
-- opens at a left click too.
local function rowClicked(row, button)
  if row.item.purchase then
    ns.openPurchaseMenu(row, row.item)
    return
  elseif button ~= "RightButton" then
    return
  end
  local link = row.item.link
  local itemID = link and ns.ItemLinks.itemID(link)
  if itemID then
    ns.openItemMenu(row, itemID, link, { doubtfulValue = row.item.doubt and ns.PriceDoubt.price(row.item) })
  end
end

-- Fills an item row from an element of the table; hovering an item shows
-- its tooltip and how it was priced, and right-clicking it opens its
-- menu. A row with no item has neither. The item tooltip has the sales
-- line already when item tooltips show values (UI/Tooltip.lua), so it isn't
-- added again. The ScrollBox recycles row frames, so a frame gets its
-- cells and handlers the first time it is used.
local function initItemRow(row, item)
  if not row.cells then
    row.cells = cells(row, ITEM_COLUMNS)
    ns.addRowHighlight(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", rowClicked)
    row:SetScript("OnEnter", function(self)
      local shown = self.item
      if shown.purchase then
        ns.showPurchaseTooltip(self, shown)
        return
      elseif not shown.link then
        return
      end
      local color = PRICING_COLORS[shown.pricing]
      ns.showItemTooltip(self, shown.link, function(tooltip)
        tooltip:AddLine(" ")
        tooltip:AddLine(ns.pricedExplanation(shown.pricing, shown), color.r, color.g, color.b, true)
        ns.addPriceCheckLines(tooltip, shown)
        -- The item tooltip's own value lines may carry the same credit.
        local credit = ns.priceCredit(shown.pricing, shown)
        if credit and not ns.tooltipHasCredit(tooltip, credit) then
          tooltip:AddLine(credit, 0.6, 0.6, 0.6, true)
        end
        if shown.fromPurchase and shown.fromPurchase > 0 then
          local one = shown.fromPurchase == 1
          tooltip:AddLine(("%d of the %d used %s bought during the session, so %s 0 here. %s"):format(
            shown.fromPurchase, shown.quantity, one and "was" or "were", one and "it counts" or "they count",
            shown.purchaseLeftOut and "You left a purchase of this item out of the costs."
              or one and "Its cost is in Vendor purchases." or "Their cost is in Vendor purchases."), 1, 1, 1, true)
        end
        if shown.sold then
          local looted = shown.soldOf or shown.quantity
          tooltip:AddLine(looted > shown.quantity
            and ("%d of the %d looted sold at the auction house, this item's other versions included."):format(
              shown.sold, looted)
            or ("%d of the %d looted sold at the auction house."):format(shown.sold, looted), 1, 1, 1, true)
        end
        tooltip:AddLine(ns.ITEM_MENU_HINT, 0.6, 0.6, 0.6, true)
      end, { inBags = true })
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.item = item
  ListView.fill(row.cells, ITEM_COLUMNS, item)
  local color = item.doubt and PRICING_COLORS.stale or PRICING_COLORS[item.pricing] or PRICING_COLORS.ah
  row.cells[PRICED_COLUMN]:SetTextColor(color.r, color.g, color.b)
  local isUnsure = isPricedLeftOut() and (item.doubt or item.pricing == "stale")
  -- A purchase left out of the costs counts nowhere.
  row.cells[VALUE_COLUMN]:SetTone(isUnsure and "warning" or item.state and "dim" or "value")
end

-- A row initializer for a tab with columns of its own and no initRow:
-- each cell's text, and the row's highlight.
local function plainRowInit(columns)
  return function(row, element)
    if not row.cells then
      row.cells = cells(row, columns)
      ns.addRowHighlight(row)
    end
    ListView.fill(row.cells, columns, element)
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
    local elements, purchases = {}, ns.purchaseRows(detail)
    local function addPurchases()
      for _, row in ipairs(purchases) do
        table.insert(elements, row)
      end
      purchases = {}
    end
    for _, spending in ipairs(detail.spending) do
      local label = SPENDING_TEXT[spending.category] or spending.category
      table.insert(elements, { label = label, category = spending.category, value = spending.copper })
      if spending.category == "merchant" then
        addPurchases()
      end
    end
    -- Every purchase left out leaves no vendor purchases to stand under.
    addPurchases()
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
    frame.text = ns.text(frame, "value")
    frame.text:SetPoint("LEFT")
    frame.text:SetTone("worse")
  end,
  fill = function(frame, detail)
    if detail.unreadableLines == 0 then
      return 0
    end
    frame.text:SetText(("%s couldn't be read, so the totals may be low."):format(
      ns.countText(detail.unreadableLines, "loot line")))
    return LINE_HEIGHT
  end,
})

-- Whether two session details are of the same session.
local function sameSession(a, b)
  return a ~= nil and b ~= nil and a.current == b.current and a.key == b.key and a.id == b.id
end

-- Keeps the note typed in the note box for the session it was typed for,
-- through the tracker, and shows it as kept. The tracker keeps it on a
-- session set aside or stopped meanwhile, and refuses only when that
-- session is gone, discarded or deleted: it says so, and the box goes back
-- to the note as it was.
local function saveNote(box)
  local detail = box.detail
  local text = box:GetText()
  if not detail or text == (detail.note or "") then
    return
  end
  local ok, note
  if detail.current then
    ok, note = ns.tracker:setNote(text, detail.id)
  else
    ok, note = ns.tracker:setStoredNote(detail.key, text)
  end
  if not ok then
    ns.print(note)
    note = detail.note
  end
  detail.note = note
  box:SetText(note or "")
end

ns.addSessionDetailBlock({
  id = "note", hasControls = true,
  build = function(frame)
    frame.repriced = ns.text(frame, "dim")
    frame.repriced:SetPoint("RIGHT")

    local box = ns.inputBox(frame)
    box:SetHeight(INPUT_HEIGHT)
    box:SetPoint("LEFT", INPUT_INSET, 0)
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
    if detail.repricedAt then
      box:SetPoint("RIGHT", frame.repriced, "LEFT", -INPUT_INSET - SECTION_GAP, 0)
    else
      box:SetPoint("RIGHT", -INPUT_INSET, 0)
    end
    return INPUT_HEIGHT
  end,
})

local View = {}
View.__index = View

local function buildBlocks(view)
  view.blockFrames = {}
  for index, block in ipairs(blocks) do
    local frame = CreateFrame("Frame", nil, view.frame)
    -- As high as a line until it is filled: a text can only be measured in a
    -- frame that has a height.
    frame:SetSize(1, LINE_HEIGHT)
    frame:Hide()
    block.build(frame)
    view.blockFrames[index] = frame
  end
end

-- How wide the blocks and the tables are, beside the figures of a design
-- that has them at the right.
local function tableWidth()
  return ns.paneWidth() - ns.SessionFigures.railRoom()
end

-- How the current session's items can be ordered. A word each, so that they
-- stay beside the tabs and the table keeps a row more.
local ORDERS = { { id = "newest", label = "Newest" }, { id = "value", label = "Value" } }

-- One button per tab, and per tab its table: its headings over a
-- ScrollBox, and what it says when empty. Placed by View:show.
local function buildTabs(view)
  view.tabButtons, view.tables = {}, {}
  for _, tab in ipairs(tabs) do
    local button = ns.choiceButton(view.frame, tab.label, BUTTON_HEIGHT, function()
      view.tab = tab.id
      view:show(view.detail)
    end)
    view.tabButtons[tab.id] = button
    local columns = tab.columns or ITEM_COLUMNS
    local initRow = tab.initRow or (tab.columns and plainRowInit(tab.columns)) or initItemRow
    columns.width = tableWidth
    local frame = CreateFrame("Frame", nil, view.frame)
    local _, headingCells = headings(frame, columns, 0)
    if tab.heading then
      headingCells[1]:SetText(tab.heading)
    end
    local empty = emptyText(frame, "", -HEADING_HEIGHT)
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
  -- player picks Value, until the UI reloads.
  view.orderRow = ns.choiceRow(view.frame, ORDERS, BUTTON_HEIGHT, function(id)
    view.itemOrder = id
    view:show(view.detail)
  end)
end

-- The copy box, over the whole of `host`, and above it, so that it takes
-- the mouse; its field is UI/CopyBox.lua's. A child of the main window, it
-- needs no name of its own: the edit box takes Escape while it has focus, and
-- the main window's Escape closes both otherwise.
local function buildCopyBox(view, host)
  local copyBox = CreateFrame("Frame", nil, host)
  copyBox:SetPoint("TOPLEFT", -COPY_EDGE, COPY_EDGE)
  copyBox:SetPoint("BOTTOMRIGHT", COPY_EDGE, -COPY_EDGE)
  copyBox:SetFrameLevel(host:GetFrameLevel() + 20)
  copyBox:EnableMouse(true)
  copyBox:Hide()
  ns.panel(copyBox, "popup")

  local function close()
    copyBox:Hide()
  end
  local title, below = ns.copyHeading(copyBox, close)
  title:SetText("Copy this session")
  local hint = ns.text(copyBox, "dim")
  hint:SetPoint("LEFT", title, "RIGHT", SECTION_GAP, 0)
  hint:SetText(ns.COPY_HINT)
  local field = ns.copyField(copyBox, close)
  field:SetPoint("TOPLEFT", COPY_PADDING, -below)
  field:SetPoint("BOTTOMRIGHT", -COPY_PADDING, COPY_PADDING)
  view.copyBox, view.copyField = copyBox, field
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
      -- What a full bar is, before any row is filled.
      ListView.compare(shown.columns, elements)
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
  if before and not sameSession(before, detail) then
    self.copyBox:Hide()
  end
  self.detail = detail
  local width, room = tableWidth(), ns.SessionFigures.railRoom()
  local y = -self.figures:show(detail)
  -- The block above: the figures count as one with a gap below it.
  local isLoose = true
  -- How far down the row of the block above starts, for one beside it.
  local rowTop = y
  for index, block in ipairs(blocks) do
    local frame = self.blockFrames[index]
    -- A line that wraps needs its width to tell its height.
    if not block.besideWidth then
      frame:SetPoint("TOPLEFT", 0, y)
      frame:SetWidth(width - (block.hasControls and BESIDE_ROOM or 0))
    end
    local height = block.fill(frame, detail) or 0
    frame:SetShown(height > 0)
    if height > 0 and block.besideWidth then
      frame:SetPoint("TOPRIGHT", -room, rowTop)
      frame:SetSize(block.besideWidth, height)
    elseif height > 0 then
      if isLoose or block.hasControls then
        y = y - SECTION_GAP
      end
      rowTop = y
      frame:SetPoint("TOPLEFT", 0, y)
      frame:SetHeight(height)
      y = y - height
      isLoose = block.hasControls
    end
  end
  y = y - SECTION_GAP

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
      if x > 0 and x + button:GetWidth() > width then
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
  self.orderRow:SetShown(sortable)
  self.orderRow:SetChoice(self.itemOrder)
  self.orderRow:ClearAllPoints()
  if x + SECTION_GAP + self.orderRow.width <= width then
    self.orderRow:SetPoint("TOPRIGHT", -room, tabRowY)
  else
    self.orderRow:SetPoint("TOPRIGHT", -room, y)
    if sortable then
      y = y - BUTTON_HEIGHT - SECTION_GAP / 2
    end
  end

  for _, shown in pairs(self.tables) do
    shown.frame:SetPoint("TOPLEFT", 0, y)
    shown.frame:SetPoint("BOTTOMRIGHT", -room, 0)
  end
  self:fillTable(keepScroll)
end

-- Opens the copy box on the detail shown, its text selected and the edit
-- box focused, so that Ctrl+C copies it at once.
function View:copy()
  self.copyBox:Show()
  self.copyField:setText(ns.sessionCopyText(self.detail))
end

ns.SessionDetail = {}

function ns.SessionDetail.new(host, top)
  sortBlocksAndTabs()
  local view = setmetatable({ tab = tabs[1].id, itemOrder = "newest" }, View)
  view.frame = CreateFrame("Frame", nil, host)
  view.frame:SetPoint("TOPLEFT", 0, top)
  view.frame:SetPoint("BOTTOMRIGHT")
  view.figures = ns.SessionFigures.new(view.frame)
  view.figures.frame:SetPoint("TOPLEFT")
  buildBlocks(view)
  buildTabs(view)
  buildCopyBox(view, host)
  -- Anything that hides the view closes the copy box.
  view.frame:SetScript("OnHide", function()
    view.copyBox:Hide()
  end)
  -- Another design has other figures, and other room under them.
  ns.onDesign(function()
    if view.detail and view.frame:IsVisible() then
      view:show(view.detail, true)
    end
  end)
  return view
end
