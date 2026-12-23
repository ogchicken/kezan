-- In-game layer: the Item rules section of the main window, and /kz value.
-- Both keep the player's item rules through the tracker's calls (see
-- Core/ItemRules.lua); nothing here holds a copy.
--
-- The section has, top to bottom: a line saying what rules change, an
-- "Add a rule" row (an item box, a rule dropdown, a price box for fixed
-- prices and an Add button), and every item rule in a ScrollBox list, one
-- row each with the item, the rule and a Remove rule button, as the
-- session detail's right-click menu words it. A realised rule ("83% of
-- its value") is listed too; it is set from the Sales section or with
-- /kz value, not from the "Add a rule" row. A right-click on a row opens
-- the item's menu, as on every item's row (ns.openItemMenu).
--
-- The item box takes an item ID typed in, or a link shift-clicked into it
-- while it has focus: the client puts shift-clicked links through
-- ChatFrameUtil.InsertLink, which is hooked here.
--
-- Rules name items by item ID, and an item's link comes from
-- C_Item.GetItemInfo, which is nil until the client has loaded the item:
-- the list then shows the item ID and is rebuilt, a moment later, when
-- info arrives for an item a row shows that way.
--
-- For other modules:
--   ns.setItemRule(itemID, rule) sets an item rule, or removes it when
--     rule is nil, and says what changed. The list follows, as every page
--     on screen does (Game/Changes.lua).
--   ns.addItemRuleChoices(rootDescription, itemID, link, percent) adds the
--     item rules an item can be given to a right-click menu, and Remove rule
--     when it has one; link may be nil while the client has not loaded the
--     item. percent, or nil: the realised rule the Sales section offers.
--   ns.refreshValues() rebuilds the list if the section is on screen.
--   ns.openValueRule(link) opens the main window on Item rules with the item
--     in the item box and a fixed price chosen, for the price to be typed.

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
-- Taller than ListView's rows, to fit the Remove rule button.
local ROW_HEIGHT = 20
local INPUT_HEIGHT = 20
local BUTTON_HEIGHT = 22
local SECTION_GAP = 8
-- Room for three lines of the intro, which wraps to two or three as the
-- font allows; the "Add a rule" row starts below it.
local INTRO_HEIGHT = 40
local ITEM_BOX_WIDTH = 200
local KIND_WIDTH = 130
local PRICE_BOX_WIDTH = 80
local ADD_WIDTH = 60
local REMOVE_WIDTH = 90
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
-- The item IDs of the rows shown without their item's info, since the
-- last rebuild: { [itemID] = true }.
local waitingFor = {}
-- Item info arriving waits this long, in seconds, before the list is
-- rebuilt, so that a burst of it rebuilds once.
local REBUILD_DELAY = 0.5
local rebuildPending = false

-- The item with this item ID as the player reads it: its link, or its
-- item ID until the client has loaded it.
local function itemText(itemID)
  local _, link = C_Item.GetItemInfo(itemID)
  return link or ("Item %d"):format(itemID)
end

-- A row's item cell: itemText, noting an item shown without its info.
local function itemCellText(rule)
  local _, link = C_Item.GetItemInfo(rule.itemID)
  if link then
    return link
  end
  waitingFor[rule.itemID] = true
  return itemText(rule.itemID)
end

-- The rules list's columns, left to right, as UI/ListView.lua's: heading,
-- width, justification and how a rule's cell reads. Each row also has a
-- Remove rule button at its right end.
local COLUMNS = {
  { heading = "Item", width = 280, justify = "LEFT", text = itemCellText },
  { heading = "Rule", width = 160, justify = "LEFT", text = function(rule) return ns.ruleText(rule) end },
}

local function rebuild()
  waitingFor = {}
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
  return true
end

-- A fixed price needs typing, so that choice opens this section with the
-- item filled in.
function ns.addItemRuleChoices(rootDescription, itemID, link, percent)
  if percent then
    rootDescription:CreateButton(("Value at what it sells for (%d%%)"):format(percent), function()
      ns.setItemRule(itemID, { kind = "realised", percent = percent })
    end)
  end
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
    local copper, reason = ns.Money.parse(priceBox:GetText())
    if not copper then
      ns.print(reason)
      return
    end
    rule.copper = copper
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

-- Fills a list row from one of tracker:itemRules(). The ScrollBox recycles
-- row frames, so a frame gets its widgets the first time it is used.
local function initRow(row, rule)
  if not row.cells then
    ns.addRowHighlight(row)
    row.cells = ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.remove:SetSize(REMOVE_WIDTH, ROW_HEIGHT)
    row.remove:SetPoint("RIGHT")
    row.remove:SetText("Remove rule")
    row.remove:SetScript("OnClick", function(self)
      ns.setItemRule(self:GetParent().itemID, nil)
    end)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", function(self)
      GameTooltip:Hide()
      ns.openItemMenu(self, self.itemID, (select(2, C_Item.GetItemInfo(self.itemID))))
    end)
    row:SetScript("OnEnter", function(self)
      local link = select(2, C_Item.GetItemInfo(self.itemID))
      ns.showItemTooltip(self, not ns.isSecret(link) and link or "item:" .. self.itemID, function(tooltip)
        tooltip:AddLine(" ")
        tooltip:AddLine(ns.ITEM_MENU_HINT, 0.6, 0.6, 0.6, true)
      end, { inBags = true })
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.itemID = rule.itemID
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(rule))
  end
end

local function buildList(y)
  ListView.headings(pane, COLUMNS, y)
  y = y - HEADING_HEIGHT
  scrollBox = ListView.scrollList(pane, y, initRow, ROW_HEIGHT)
  noRules = ListView.emptyText(pane, "No item rules yet.")
  noRules:SetPoint("TOPLEFT", 0, y - 4)
end

function ns.openValueRule(link)
  ns.openMainWindow("values")
  itemBox:SetText(link)
  selectKind("fixed")
  priceBox:SetFocus()
end

ns.addMainWindowSection("values", "Item rules", function(builtPane)
  pane = builtPane
  local intro = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT")
  intro:SetPoint("TOPRIGHT")
  intro:SetHeight(INTRO_HEIGHT)
  intro:SetJustifyH("LEFT")
  intro:SetJustifyV("TOP")
  intro:SetText("An item rule sets how Kezan values an item from now on, in the running session too."
    .. " Stopped sessions keep the values they had. Right-click an item's row anywhere in this window for its rules.")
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

ns.onChange(function(changes)
  if changes.values then
    ns.refreshValues()
  end
end)

-- Item info arriving rebuilds the list only when a row showed that item
-- without it, a moment later: browsing the auction house brings info for
-- hundreds of other items.
ns.on("GET_ITEM_INFO_RECEIVED", function(itemID, success)
  if ns.isSecret(itemID) or ns.isSecret(success) or success == false or not waitingFor[itemID] then
    return
  end
  if pane and pane:IsVisible() and not rebuildPending then
    rebuildPending = true
    C_Timer.After(REBUILD_DELAY, function()
      rebuildPending = false
      ns.refreshValues()
    end)
  end
end)

-- /kz value alone lists the item rules; with an item and a rule word it
-- sets or removes one (see ItemRules.parseCommand): a percent, such as
-- 83%, sets a realised rule; remove, or its alias auto, removes it.
ns.addCommand("value", "list item rules; /kz value <item link or ID> vendor, ignore, a price or a percent"
  .. " such as 83% sets one, remove removes it",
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
