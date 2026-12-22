-- In-game layer: estimated versus sold on screen (ADR 0007). It reads
-- the sales record (ns.sales, Game/Sales.lua) and nothing else.
--
-- The Sales section of the main window has four views, as a row of
-- choice buttons picks, each one table in a ScrollBox list view:
-- - Listings: the postings whose auctions can still be up, newest first,
--   with when the owned auctions last showed each still listed;
-- - Awaiting mail: the postings whose auctions have ended, sold, expired
--   or cancelled, until the player takes their mail; not in net worth;
-- - Activity: the sales, expiries and cancellations kept, newest first;
-- - Items: per item, units posted, sold and expired, sell-through, and
--   what a unit sold brought against Kezan's estimate at posting.
-- A second row of choice buttons, This character and All characters, as
-- the History's, picks whose. Neither choice is saved: the section opens
-- on Listings for all characters after a reload. The table is rebuilt
-- whenever the pane is shown, a choice changes, and, while it is on
-- screen, after every posting, sale or return (ns.onSalesChange); it keeps
-- its scroll position unless a choice changed.
--
-- Hovering a row with an item shows the item's tooltip, and right-clicking
-- it opens the item's page (UI/Sections/Items.lua). Right-clicking an
-- Items row whose item has sold at least 3 units with an estimate, on
-- average below its estimate with no item rule, offers a realised rule
-- (#75): "Value at what it sells for (83%)", the percent being what such
-- a unit sold for over that estimate (ItemRules.realisedPercent), set
-- through ns.setItemRule (UI/Sections/ItemRules.lua); not when the item has that rule
-- already. The tooltip says so, naming that estimate where a rule makes
-- the Estimate column differ.
--
-- For other modules:
--   ns.addSalesToDetail(detail) adds estimated versus sold to a session
--     detail as the tracker gives it, stopped or current: detail.sales
--     (Sales:sessionFigures, at the values from stop when the session was
--     re-priced, with no estimate when those are unknown; nil when no
--     posting is tied to the session) and, on the first item of each
--     item ID that sold, item.sold and item.soldOf, the units sold and
--     the units looted of that item ID under every link.
--   ns.soldLineText(detail) is the detail's "Sold 34 of 120 for 412g
--     (estimated 450g, -8%)" line, the estimate left out when unknown, or
--     nil when nothing was posted; this
--     file adds it to the session detail as a block (UI/SessionDetail.lua).

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8
local VIEW_BUTTON_WIDTH = 100
local SCOPE_BUTTON_WIDTH = 120

-- The session detail.

-- The first item of a detail with each item ID, so that an item looted
-- under several links shows its sold units once; and the units looted of
-- each item ID, under every link.
local function firstOfEach(items)
  local first, looted = {}, {}
  for _, item in ipairs(items) do
    local itemID = item.link and ns.ItemLinks.itemID(item.link)
    if itemID then
      first[itemID] = first[itemID] or item
      looted[itemID] = (looted[itemID] or 0) + (item.quantity or 0)
    end
  end
  return first, looted
end

function ns.addSalesToDetail(detail)
  detail.sales = ns.sales
    and ns.sales:sessionFigures(detail.character, detail.startedAt, detail.items, detail.stopValues,
      detail.repricedAt) or nil
  if not detail.sales then
    return
  end
  local first, looted = firstOfEach(detail.items)
  for itemID, item in pairs(first) do
    local sold = detail.sales.items[itemID]
    item.sold = sold and sold.sold > 0 and sold.sold or nil
    item.soldOf = item.sold and looted[itemID]
  end
end

-- How far what sold for is from its estimate, as a whole percent with its
-- sign: "+3%", "-8%", "0%". Nil with no
-- estimate.
local function differenceText(received, estimate)
  if estimate <= 0 then
    return nil
  end
  local percent = (received - estimate) * 100 / estimate
  local whole = math.floor(math.abs(percent) + 0.5)
  if whole == 0 then
    return "0%"
  end
  return (percent < 0 and "-" or "+") .. whole .. "%"
end

function ns.soldLineText(detail)
  local sales = detail.sales
  if not sales then
    return nil
  end
  local text
  if sales.sold > 0 and not sales.estimate then
    text = ("Sold %d of %d for %s"):format(sales.sold, sales.listed, ns.shortMoneyText(sales.received))
  elseif sales.sold > 0 then
    local difference = differenceText(sales.received, sales.estimate)
    text = ("Sold %d of %d for %s (estimated %s%s)"):format(sales.sold, sales.listed,
      ns.shortMoneyText(sales.received), ns.shortMoneyText(sales.estimate), difference and ", " .. difference or "")
  else
    text = ("Sold 0 of %d posted"):format(sales.listed)
  end
  for _, part in ipairs({
    { count = sales.expired, label = "expired" },
    { count = sales.cancelled, label = "cancelled" },
    { count = sales.open, label = "still listed" },
    -- Units still awaiting mail when their posting was archived.
    { count = sales.lost or 0, label = "lost track of" },
  }) do
    if part.count > 0 then
      text = ("%s · %d %s"):format(text, part.count, part.label)
    end
  end
  return text
end

-- The sold line, a session detail block (UI/SessionDetail.lua) under the
-- figures, shown when any of the session's loot was posted. The History
-- and Session sections add the sales to a detail before showing it.
ns.addSessionDetailBlock({
  id = "sold",
  build = function(frame)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.text:SetPoint("LEFT")
    frame.text:SetPoint("RIGHT")
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(false)
  end,
  fill = function(frame, detail)
    local text = ns.soldLineText(detail)
    if not text then
      return 0
    end
    frame.text:SetText(text)
    return 16
  end,
})

-- The section.

-- An item as a cell reads it: its link when known, else its name.
local function itemText(row)
  return row.link or row.name or "?"
end

-- "75%", or "—" before anything sold or expired.
local function sellThroughText(sellThrough)
  if sellThrough == nil then
    return "—"
  end
  return ("%d%%"):format(math.floor(sellThrough * 100 + 0.5))
end

-- A time the owned auctions showed a posting, or "—" when they never did.
local function seenText(seconds)
  return seconds and ns.shortTimestampText(seconds) or "—"
end

-- How each event reads.
local EVENT_TEXT = { sold = "Sold", expired = "Expired", cancelled = "Cancelled" }

-- The views, in button order: each with its table's columns (as
-- UI/ListView.lua's), its rows, and what it says with none.
local VIEWS = {
  {
    id = "listings", label = "Listings",
    columns = {
      { heading = "Item", width = 170, justify = "LEFT", text = itemText },
      { heading = "Qty", width = 40, justify = "RIGHT", text = function(row) return tostring(row.quantity) end },
      {
        heading = "Each", width = 80, justify = "RIGHT",
        text = function(row) return ns.shortMoneyText(row.unitPrice) end,
      },
      {
        heading = "Posted", width = 66, justify = "LEFT",
        text = function(row) return ns.shortTimestampText(row.postedAt) end,
      },
      {
        heading = "Seen listed", width = 66, justify = "LEFT",
        text = function(row) return seenText(row.seenListedAt) end,
      },
      {
        heading = "Character", width = 80, justify = "LEFT",
        text = function(row) return ns.characterText(row.character) end,
      },
    },
    rows = function(character) return ns.sales:openListings(character) end,
    empty = "No open listings. Items you post at the auction house show here.",
  },
  {
    id = "awaiting", label = "Awaiting mail",
    columns = {
      { heading = "Item", width = 170, justify = "LEFT", text = itemText },
      { heading = "Qty", width = 40, justify = "RIGHT", text = function(row) return tostring(row.quantity) end },
      {
        heading = "Each", width = 80, justify = "RIGHT",
        text = function(row) return ns.shortMoneyText(row.unitPrice) end,
      },
      {
        heading = "Posted", width = 66, justify = "LEFT",
        text = function(row) return ns.shortTimestampText(row.postedAt) end,
      },
      {
        heading = "Ended", width = 66, justify = "LEFT",
        text = function(row) return ns.shortTimestampText(row.endsAt) end,
      },
      {
        heading = "Character", width = 80, justify = "LEFT",
        text = function(row) return ns.characterText(row.character) end,
      },
    },
    rows = function(character) return ns.sales:awaitingMail(character) end,
    empty = "Nothing awaiting mail. An auction that has ended waits here until you take its mail.",
  },
  {
    id = "activity", label = "Activity",
    columns = {
      { heading = "When", width = 66, justify = "LEFT", text = function(row) return ns.shortTimestampText(row.at) end },
      { heading = "Item", width = 170, justify = "LEFT", text = itemText },
      { heading = "Qty", width = 40, justify = "RIGHT", text = function(row) return tostring(row.quantity) end },
      {
        heading = "What", width = 66, justify = "LEFT",
        text = function(row) return EVENT_TEXT[row.kind] or row.kind end,
      },
      {
        heading = "Received", width = 80, justify = "RIGHT",
        text = function(row) return row.received and ns.shortMoneyText(row.received) or "" end,
      },
      {
        heading = "Character", width = 80, justify = "LEFT",
        text = function(row) return ns.characterText(row.character) end,
      },
    },
    rows = function(character) return ns.sales:recentEvents(character) end,
    empty = "No sales yet. A sale counts when you take its money from the mailbox.",
  },
  {
    id = "items", label = "Items",
    columns = {
      { heading = "Item", width = 160, justify = "LEFT", text = itemText },
      { heading = "Posted", width = 46, justify = "RIGHT", text = function(row) return tostring(row.posted) end },
      { heading = "Sold", width = 40, justify = "RIGHT", text = function(row) return tostring(row.sold) end },
      { heading = "Expired", width = 46, justify = "RIGHT", text = function(row) return tostring(row.expired) end },
      {
        heading = "Sell-through", width = 70, justify = "RIGHT",
        text = function(row) return sellThroughText(row.sellThrough) end,
      },
      {
        heading = "Sold at", width = 68, justify = "RIGHT",
        text = function(row) return row.realisedUnit and ns.shortMoneyText(row.realisedUnit) or "—" end,
      },
      {
        heading = "Estimate", width = 68, justify = "RIGHT",
        text = function(row) return row.estimateUnit and ns.shortMoneyText(row.estimateUnit) or "—" end,
      },
    },
    rows = function(character) return ns.sales:itemTotals(character) end,
    empty = "Nothing posted yet.",
  },
}

-- What each item view's row says in its tooltip, under the item.
local TOOLTIP_LINES = {
  listings = function(row)
    if row.seenListedAt then
      return "Seen listed " .. ns.timestampText(row.seenListedAt) .. "."
    end
    return "Not seen listed since it was posted. Open the auction house's Auctions tab to check."
  end,
  awaiting = function()
    return "Its auction has ended: sold, expired or cancelled. It counts when you take its mail;"
      .. " net worth counts a sale's gold once you open the mailbox."
  end,
  items = function()
    return "Sell-through: sold over sold plus expired. Sold at: what a unit brought, net of the AH cut."
      .. " Estimate: Kezan's item value when it was posted."
  end,
}

local SCOPES = {
  { id = "character", label = "This character" },
  { id = "all", label = "All characters" },
}

local pane -- the section's pane, built with the main window
local viewButtons, scopeButtons = {}, {}
local tables = {} -- by view id: { frame, scrollBox, emptyLine }
local view = "listings"
local scope = "all"
local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- Rebuilds the table shown, keeping its scroll position when keepScroll
-- is true, as when a sale comes in while the player scrolls it.
local function rebuild(keepScroll)
  if not ns.sales then
    return
  end
  local character = scope == "character" and ns.characterKey() or nil
  for _, entry in ipairs(VIEWS) do
    local shown = entry.id == view
    viewButtons[entry.id]:SetSelected(shown)
    tables[entry.id].frame:SetShown(shown)
    if shown then
      local rows = entry.rows(character)
      tables[entry.id].scrollBox:SetDataProvider(CreateDataProvider(rows), keepScroll and RETAIN_SCROLL or nil)
      tables[entry.id].emptyLine:SetShown(#rows == 0)
    end
  end
  for id, button in pairs(scopeButtons) do
    button:SetSelected(id == scope)
  end
end

-- The realised rule an Items row offers, its item ID and percent, or nil
-- when it offers none, or when the item has that rule already.
local function offeredRule(row)
  local percent = row.itemID and ns.ItemRules.realisedPercent(row)
  if not percent then
    return nil
  end
  local rule = ns.tracker:itemRule(row.itemID)
  if rule and rule.kind == ns.ItemRules.REALISED and rule.percent == percent then
    return nil
  end
  return row.itemID, percent
end

-- The offer's line in an Items row's tooltip. The percent is of the
-- item's value with no item rule, which the Estimate column shows only
-- when the item has none: with a rule, that value is named.
local function offerLine(row, percent)
  local line = ("It sold at %d%% of Kezan's value"):format(percent)
  if ns.tracker:itemRule(row.itemID) then
    line = ("%s without item rules (%s a unit)"):format(line, ns.shortMoneyText(row.baseEstimateUnit))
  end
  return line .. ". Right-click to value it at that."
end

-- The right-click menu of a row: its item's page (UI/Sections/Items.lua);
-- and on an Items row, the realised rule it offers, if any, and Remove
-- rule when the item has a rule. No menu while the row's item is unknown,
-- as on a sale whose posting Kezan never saw.
local function openItemMenu(row, isItemsRow)
  local element = row.element
  local itemID = element.itemID
  if not itemID then
    return
  end
  local percent = isItemsRow and select(2, offeredRule(element)) or nil
  MenuUtil.CreateContextMenu(row, function(_, rootDescription)
    rootDescription:CreateTitle(element.name or ("item %d"):format(itemID))
    ns.addItemPageButton(rootDescription, itemID, element.link)
    if percent then
      rootDescription:CreateButton(("Value at what it sells for (%d%%)"):format(percent), function()
        ns.setItemRule(itemID, { kind = "realised", percent = percent })
      end)
    end
    if isItemsRow and ns.tracker:itemRule(itemID) then
      rootDescription:CreateButton("Remove rule", function()
        ns.setItemRule(itemID, nil)
      end)
    end
  end)
end

-- A table's row initializer for one view: cells on first use, the item's
-- tooltip on hover, and the right-click menu.
local function rowInitializer(entry)
  return function(row, element)
    if not row.cells then
      row.cells = ListView.cells(row, entry.columns, "GameFontHighlightSmall")
      ns.addRowHighlight(row)
      row:RegisterForClicks("RightButtonUp")
      row:SetScript("OnClick", function(self)
        openItemMenu(self, entry.id == "items")
      end)
      row:SetScript("OnEnter", function(self)
        local shown = self.element
        if not shown.link then
          return
        end
        ns.showItemTooltip(self, shown.link, function(tooltip)
          local line = TOOLTIP_LINES[entry.id]
          if line then
            tooltip:AddLine(" ")
            tooltip:AddLine(line(shown), 0.6, 0.6, 0.6, true)
          end
          local percent
          if entry.id == "items" then
            percent = select(2, offeredRule(shown))
          end
          if percent then
            tooltip:AddLine(offerLine(shown, percent), 0.6, 0.6, 0.6, true)
          end
          if shown.itemID then
            tooltip:AddLine("Right-click for its page.", 0.6, 0.6, 0.6)
          end
        end)
      end)
      row:SetScript("OnLeave", function()
        GameTooltip:Hide()
      end)
    end
    row.element = element
    for index, column in ipairs(entry.columns) do
      row.cells[index]:SetText(column.text(element))
    end
  end
end

local function choiceRow(entries, width, y, buttons, choose)
  for index, entry in ipairs(entries) do
    local button = ns.choiceButton(pane, entry.label, width, BUTTON_HEIGHT, function()
      choose(entry.id)
      rebuild()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (width + BUTTON_GAP), y)
    buttons[entry.id] = button
  end
end

local function build()
  choiceRow(VIEWS, VIEW_BUTTON_WIDTH, 0, viewButtons, function(id) view = id end)
  choiceRow(SCOPES, SCOPE_BUTTON_WIDTH, -BUTTON_HEIGHT - BUTTON_GAP, scopeButtons, function(id) scope = id end)
  local y = -2 * BUTTON_HEIGHT - BUTTON_GAP - SECTION_GAP
  for _, entry in ipairs(VIEWS) do
    local frame = CreateFrame("Frame", nil, pane)
    frame:SetPoint("TOPLEFT", 0, y)
    frame:SetPoint("BOTTOMRIGHT")
    frame:Hide()
    ListView.headings(frame, entry.columns, 0)
    local scrollBox = ListView.scrollList(frame, -HEADING_HEIGHT, rowInitializer(entry))
    local emptyLine = ListView.emptyText(frame, entry.empty)
    emptyLine:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
    tables[entry.id] = { frame = frame, scrollBox = scrollBox, emptyLine = emptyLine }
  end
end

ns.onSalesChange(function()
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end)

ns.addMainWindowSection("sales", "Sales", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild(true)
  end)
end)
