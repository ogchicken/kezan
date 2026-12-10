-- In-game layer: the Values section of the main window, and /kz value.
-- Both keep the player's item rules through the tracker's calls (see
-- Core/ItemRules.lua); nothing here holds a copy.
--
-- The section has, top to bottom: a line saying what rules change, an
-- "Add a rule" row (an item box, a rule dropdown, a price box for fixed
-- prices and an Add button), and every item rule in a ScrollBox list, one
-- row each with the item, the rule and a Remove button.
--
-- The item box takes an item ID typed in, or a link shift-clicked into it
-- while it has focus: the client puts shift-clicked links through
-- ChatFrameUtil.InsertLink, which is hooked here.
--
-- Rules name items by item ID, and an item's link comes from
-- C_Item.GetItemInfo, which is nil until the client has loaded the item:
-- the list then shows the item ID and is rebuilt when item info arrives.
--
-- For other modules:
--   ns.setItemRule(itemID, rule) sets an item rule, or removes it when
--     rule is nil, says what changed and rebuilds the list if it is on
--     screen.
--   ns.refreshValues() rebuilds the list if the section is on screen.
--   ns.openValueRule(link) opens the main window on Values with the item
--     in the item box and a fixed price chosen, for the price to be typed.

local _, ns = ...

local ROW_HEIGHT = 20
local HEADING_HEIGHT = 20
local INPUT_HEIGHT = 20
local BUTTON_HEIGHT = 22
local COLUMN_GAP = 4
local SCROLL_BAR_GAP = 4
local SECTION_GAP = 8
local INTRO_HEIGHT = 28
local ITEM_BOX_WIDTH = 200
local KIND_WIDTH = 130
local PRICE_BOX_WIDTH = 80
local ADD_WIDTH = 60
local ITEM_COLUMN_WIDTH = 280
local RULE_COLUMN_WIDTH = 160
local REMOVE_WIDTH = 70
-- InputBoxTemplate draws its border 5 pixels outside the box, so a box
-- sits this far in from what it lines up with.
local INPUT_INSET = 6

-- The rule dropdown's choices, in order.
local KINDS = {
  { kind = "vendor", text = "Vendor value" },
  { kind = "fixed", text = "Fixed price" },
  { kind = "ignore", text = "Ignore" },
}

local pane -- the section's pane, built with the main window
local scrollBox, noRules
local itemBox, kindDropdown, priceBox
local selectedKind = "vendor"

-- The item with this item ID as the player reads it: its link, or its
-- item ID until the client has loaded it.
local function itemText(itemID)
  local _, link = C_Item.GetItemInfo(itemID)
  return link or ("item %d"):format(itemID)
end

local function rebuild()
  local rules = ns.tracker:itemRules()
  scrollBox:SetDataProvider(CreateDataProvider(rules), ScrollBoxConstants.RetainScrollPosition)
  noRules:SetShown(#rules == 0)
end

function ns.refreshValues()
  if pane and pane:IsVisible() then
    rebuild()
  end
end

function ns.setItemRule(itemID, rule)
  local ok, reason = ns.tracker:setItemRule(itemID, rule)
  if not ok then
    ns.print(reason)
    return nil
  end
  local change = rule and ns.ruleText(rule) or "no rule, valued as usual"
  ns.print(("%s: %s from now on. Stopped sessions keep their values."):format(itemText(itemID), change))
  ns.refreshValues()
  return true
end

-- Chooses the kind of rule to add, showing the price box only for a
-- fixed price.
local function selectKind(kind)
  selectedKind = kind
  priceBox:SetShown(kind == "fixed")
  kindDropdown:GenerateMenu()
end

-- Adds the rule the "Add a rule" row describes, then empties the row. An
-- item or price that can't be read is said in chat, and the row is kept.
local function addRule()
  local text = itemBox:GetText()
  local itemID = ns.ItemLinks.itemID(text) or tonumber(text:match("^%s*(%d+)%s*$"))
  if not itemID then
    ns.print("Shift-click an item into the item box, or type its item ID.")
    return
  end
  local rule = { kind = selectedKind }
  if selectedKind == "fixed" then
    rule.copper = ns.Money.parse(priceBox:GetText())
    if not rule.copper then
      ns.print("Type a price such as 1g20s, 1g 20s 5c or 1.5 (gold).")
      return
    end
  end
  if ns.setItemRule(itemID, rule) then
    itemBox:SetText("")
    priceBox:SetText("")
    itemBox:ClearFocus()
    priceBox:ClearFocus()
  end
end

-- A one-line box with greyed instructions while empty; Enter adds the rule.
local function inputBox(parent, width, instructions)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxInstructionsTemplate")
  box:SetSize(width, INPUT_HEIGHT)
  box:SetAutoFocus(false)
  box.Instructions:ClearAllPoints()
  box.Instructions:SetPoint("TOPLEFT")
  box.Instructions:SetPoint("BOTTOMRIGHT")
  box.Instructions:SetText(instructions)
  box:SetScript("OnEnterPressed", addRule)
  return box
end

local function buildAddRow(y)
  local title = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 0, y)
  title:SetText("Add a rule")

  y = y - HEADING_HEIGHT
  itemBox = inputBox(pane, ITEM_BOX_WIDTH, "Shift-click an item, or its item ID")
  itemBox:SetPoint("TOPLEFT", INPUT_INSET, y)

  kindDropdown = CreateFrame("DropdownButton", nil, pane, "WowStyle1DropdownTemplate")
  kindDropdown:SetWidth(KIND_WIDTH)
  kindDropdown:SetPoint("LEFT", itemBox, "RIGHT", SECTION_GAP, 0)
  kindDropdown:SetupMenu(function(_, rootDescription)
    for _, choice in ipairs(KINDS) do
      rootDescription:CreateRadio(choice.text, function(kind)
        return kind == selectedKind
      end, selectKind, choice.kind)
    end
  end)

  priceBox = inputBox(pane, PRICE_BOX_WIDTH, "1g 20s")
  priceBox:SetPoint("LEFT", kindDropdown, "RIGHT", SECTION_GAP + INPUT_INSET, 0)

  local add = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
  add:SetSize(ADD_WIDTH, BUTTON_HEIGHT)
  add:SetPoint("LEFT", priceBox, "RIGHT", SECTION_GAP, 0)
  add:SetText("Add")
  add:SetScript("OnClick", addRule)

  selectKind(selectedKind)
end

-- A one-line cell of a list row, `x` from its left edge.
local function cell(row, width, x)
  local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  text:SetPoint("LEFT", x, 0)
  return text
end

-- Fills a list row from one of tracker:itemRules(). The ScrollBox recycles
-- row frames, so a frame gets its widgets the first time it is used.
local function initRow(row, rule)
  if not row.itemText then
    ns.addRowHighlight(row)
    row.itemText = cell(row, ITEM_COLUMN_WIDTH, 0)
    row.ruleText = cell(row, RULE_COLUMN_WIDTH, ITEM_COLUMN_WIDTH + COLUMN_GAP)
    row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.remove:SetSize(REMOVE_WIDTH, ROW_HEIGHT)
    row.remove:SetPoint("RIGHT")
    row.remove:SetText("Remove")
    row.remove:SetScript("OnClick", function(self)
      ns.setItemRule(self:GetParent().itemID, nil)
    end)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.itemID)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.itemID = rule.itemID
  row.itemText:SetText(itemText(rule.itemID))
  row.ruleText:SetText(ns.ruleText(rule))
end

local function buildList(y)
  local headings = CreateFrame("Frame", nil, pane)
  headings:SetPoint("TOPLEFT", 0, y)
  headings:SetPoint("TOPRIGHT", 0, y)
  headings:SetHeight(HEADING_HEIGHT)
  local x = 0
  for _, column in ipairs({ { "Item", ITEM_COLUMN_WIDTH }, { "Rule", RULE_COLUMN_WIDTH } }) do
    local heading = headings:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    heading:SetPoint("LEFT", x, 0)
    heading:SetText(column[1])
    x = x + column[2] + COLUMN_GAP
  end

  y = y - HEADING_HEIGHT
  local scrollBar = CreateFrame("EventFrame", nil, pane, "MinimalScrollBar")
  scrollBar:SetPoint("TOPRIGHT", 0, y)
  scrollBar:SetPoint("BOTTOMRIGHT")

  scrollBox = CreateFrame("Frame", nil, pane, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", 0, y)
  scrollBox:SetPoint("BOTTOMRIGHT", scrollBar, "BOTTOMLEFT", -SCROLL_BAR_GAP, 0)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

  noRules = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  noRules:SetPoint("TOPLEFT", 0, y - 4)
  noRules:SetText("No item rules yet.")
  noRules:Hide()
end

function ns.openValueRule(link)
  ns.openMainWindow("values")
  itemBox:SetText(link)
  selectKind("fixed")
  priceBox:SetFocus()
end

ns.addMainWindowSection("values", "Values", function(builtPane)
  pane = builtPane
  local intro = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT")
  intro:SetPoint("TOPRIGHT")
  intro:SetHeight(INTRO_HEIGHT)
  intro:SetJustifyH("LEFT")
  intro:SetJustifyV("TOP")
  intro:SetText("An item rule sets how Kezan values an item from now on, in the running session too."
    .. " Stopped sessions keep the values they had. Right-click an item in a session detail for its rules.")
  buildAddRow(-INTRO_HEIGHT - SECTION_GAP)
  buildList(-INTRO_HEIGHT - SECTION_GAP - HEADING_HEIGHT - INPUT_HEIGHT - 2 * SECTION_GAP)
  pane:SetScript("OnShow", rebuild)
end)

-- A link shift-clicked while the item box has focus goes into it. The
-- hook runs after the client's own handling, which puts the link in the
-- chat box only when one is open.
if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
  hooksecurefunc(ChatFrameUtil, "InsertLink", function(text)
    if itemBox and itemBox:HasFocus() and type(text) == "string" and ns.ItemLinks.itemID(text) then
      itemBox:SetText(text)
    end
  end)
end

-- Item info the list was waiting for has arrived.
ns.on("GET_ITEM_INFO_RECEIVED", ns.refreshValues)

-- /kz value alone lists the item rules; with an item and a rule word it
-- sets or removes one (see ItemRules.parseCommand).
ns.addCommand("value", "list item rules; /kz value <item link or ID> vendor, ignore, auto or a price sets one",
  function(rest)
    if rest == "" then
      local rules = ns.tracker:itemRules()
      if #rules == 0 then
        ns.print("No item rules yet.")
        return
      end
      ns.print("Item rules:")
      for _, rule in ipairs(rules) do
        print(("  %s: %s"):format(itemText(rule.itemID), ns.ruleText(rule)))
      end
      return
    end
    local itemID, rule = ns.ItemRules.parseCommand(rest)
    if not itemID then
      ns.print(rule)
      return
    end
    ns.setItemRule(itemID, rule or nil)
  end)
