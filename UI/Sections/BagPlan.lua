-- In-game layer: the Bag plan section of the main window (Core/BagPlan.lua,
-- ADR 0009). It lists what is in the bags by what to do with it: Auction,
-- Disenchant, Vendor, Look, No price, Keep and Loading, each group with its
-- total, and each item with what it is worth, all its stacks together, and
-- why. Hovering a row shows everything behind the answer; right-clicking
-- one opens the item's page, keeps the item always, or gives it an item
-- rule. Kezan advises and never acts: nothing here sells, posts, moves or deletes an item.
--
-- The section fills when it is shown and, while it is on screen, a moment
-- after the bags, an item rule or the keep list change (Game/Bags.lua).
--
-- For other modules:
--   ns.showBagRowTooltip(owner, row, hint) shows the item tooltip of one of
--     the plan's rows for the frame `owner`, with all that is behind its
--     answer and, at its foot, `hint` when given.

local _, ns = ...

local BagPlan = ns.BagPlan
local ListView = ns.ListView

local FIGURES_HEIGHT = 18
-- Room for two lines of the intro.
local INTRO_HEIGHT = 28
local SECTION_GAP = 8

-- How each answer's group is headed, and what it asks of the player.
local ANSWERS = {
  [BagPlan.AUCTION] = { label = "Auction", hint = "Worth posting" },
  [BagPlan.DISENCHANT] = { label = "Disenchant", hint = "Worth more as materials" },
  [BagPlan.VENDOR] = { label = "Vendor", hint = "Sell to any merchant" },
  [BagPlan.LOOK] = { label = "Look", hint = "Check these yourself before selling" },
  [BagPlan.NO_PRICE] = { label = "No price", hint = "Kezan can't tell what these are worth" },
  [BagPlan.KEEP] = { label = "Keep", hint = "Not for sale" },
  [BagPlan.LOADING] = { label = "Loading", hint = "The game hasn't told Kezan yet" },
}

local pane -- the section's pane, built with the main window
local figures, scrollBox, emptyText

local function itemText(row)
  if not row.link then
    return ns.countText(row.count, "stack")
  end
  return row.count > 1 and ("%s x%d"):format(row.link, row.count) or row.link
end

-- The list's columns, left to right, as UI/ListView.lua's. An element is a
-- group's heading, { group }, or one of its rows, { row }.
local COLUMNS = {
  { heading = "Item", width = 190, justify = "LEFT", text = function(element)
    if element.group then
      return ("%s (%d)"):format(ANSWERS[element.group.answer].label, #element.group.rows)
    end
    return itemText(element.row)
  end },
  { heading = "Worth about", width = 84, justify = "RIGHT", text = function(element)
    local value = element.group and element.group.value or element.row and element.row.value
    return value and value > 0 and ns.shortMoneyText(value) or ""
  end },
  { heading = "Why", width = 250, justify = "LEFT", text = function(element)
    if element.group then
      return ANSWERS[element.group.answer].hint
    end
    return BagPlan.reasonText(element.row, ns.shortMoneyText)
  end },
}

function ns.showBagRowTooltip(owner, row, hint)
  if not row or not row.link then
    return
  end
  ns.showItemTooltip(owner, row.link, function(tooltip)
    tooltip:AddLine(" ")
    tooltip:AddLine(("%s: %s"):format(ANSWERS[row.answer].label, BagPlan.reasonText(row, ns.shortMoneyText)),
      1, 0.82, 0, true)
    if row.count > 1 then
      tooltip:AddLine(("All %d together:"):format(row.count), 1, 1, 1)
    end
    for _, line in ipairs(BagPlan.detailLines(row, ns.shortMoneyText)) do
      tooltip:AddLine(line, 1, 1, 1, true)
    end
    -- The credits the addons' terms ask for, unless the item tooltip's own
    -- lines carry them.
    local auction = row.auction
    local priceCredit = auction and ns.priceCredit(auction.pricing, auction)
    local salesCredit = auction and auction.saleRate and ns.priceSourceCredit("tsm")
    if priceCredit and not ns.tooltipHasCredit(tooltip, priceCredit) then
      tooltip:AddLine(priceCredit, 0.6, 0.6, 0.6, true)
    end
    if salesCredit and salesCredit ~= priceCredit and not ns.tooltipHasCredit(tooltip, salesCredit) then
      tooltip:AddLine(salesCredit, 0.6, 0.6, 0.6, true)
    end
    if hint then
      tooltip:AddLine(hint, 0.6, 0.6, 0.6, true)
    end
  end, row)
end

-- The right-click menu of an item's row: its page (UI/Sections/Items.lua),
-- the keep list, then the item rules (UI/Sections/ItemRules.lua).
local function openRowMenu(listRow)
  local row = listRow.element.row
  local itemID = row and row.itemID
  if not itemID then
    return
  end
  MenuUtil.CreateContextMenu(listRow, function(_, rootDescription)
    rootDescription:CreateTitle(row.link:match("|h%[(.-)%]|h") or row.link)
    ns.addItemPageButton(rootDescription, itemID, row.link)
    local isKept = ns.isItemKept(itemID)
    rootDescription:CreateButton(isKept and "Stop keeping it" or "Always keep this item", function()
      ns.setItemKept(itemID, not isKept)
    end)
    ns.addItemRuleChoices(rootDescription, itemID, row.link)
  end)
end

-- Fills a list row from a group's heading or an item. The ScrollBox
-- recycles row frames, so a frame gets its cells and handlers the first
-- time it is used.
local function initRow(listRow, element)
  if not listRow.cells then
    listRow.cells = ListView.cells(listRow, COLUMNS, "GameFontHighlightSmall")
    listRow.highlight = ns.addRowHighlight(listRow)
    listRow:RegisterForClicks("RightButtonUp")
    listRow:SetScript("OnClick", openRowMenu)
    listRow:SetScript("OnEnter", function(self)
      ns.showBagRowTooltip(self, self.element.row, "Right-click for its page, to keep it or to set an item rule.")
    end)
    listRow:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  listRow.element = element
  listRow.highlight:SetShown(element.row ~= nil)
  local font = element.group and "GameFontNormalSmall" or "GameFontHighlightSmall"
  for index, column in ipairs(COLUMNS) do
    listRow.cells[index]:SetFontObject(font)
    listRow.cells[index]:SetText(column.text(element))
  end
end

local function update()
  local plan = ns.bagPlan()
  local elements = {}
  for _, group in ipairs(plan and plan.groups or {}) do
    table.insert(elements, { group = group })
    for _, row in ipairs(group.rows) do
      table.insert(elements, { row = row })
    end
  end
  scrollBox:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
  emptyText:SetText(plan and "Your bags are empty." or "Your bags haven't loaded yet.")
  emptyText:SetShown(#elements == 0)

  local text = ""
  if plan and plan.freeSlots then
    text = ("Free slots: %d of %d"):format(plan.freeSlots, plan.totalSlots)
  end
  if plan and plan.worth > 0 then
    text = ("%s    Worth about %s, what you keep left out"):format(text, ns.shortMoneyText(plan.worth))
  end
  figures:SetText(text)
end

local function build()
  figures = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  figures:SetPoint("TOPLEFT")
  figures:SetPoint("TOPRIGHT")
  figures:SetJustifyH("LEFT")
  figures:SetWordWrap(false)

  local intro = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  intro:SetPoint("TOPLEFT", 0, -FIGURES_HEIGHT)
  intro:SetPoint("TOPRIGHT", 0, -FIGURES_HEIGHT)
  intro:SetHeight(INTRO_HEIGHT)
  intro:SetJustifyH("LEFT")
  intro:SetJustifyV("TOP")
  intro:SetText("The best way to part with what is in your bags, with each item's stacks together. Kezan only"
    .. " advises. Right-click an item to keep it always, or to give it an item rule.")

  local y = -FIGURES_HEIGHT - INTRO_HEIGHT - SECTION_GAP
  ListView.headings(pane, COLUMNS, y)
  y = y - ListView.HEADING_HEIGHT
  scrollBox = ListView.scrollList(pane, y, initRow)
  emptyText = ListView.emptyText(pane, "Your bags are empty.")
  emptyText:SetPoint("TOPLEFT", 0, y - 4)
  pane:SetScript("OnShow", update)
end

ns.onBagPlanChange(function()
  if pane and pane:IsVisible() then
    update()
  end
end)

ns.addMainWindowSection("bags", "Bag plan", function(builtPane)
  pane = builtPane
  build()
end)
