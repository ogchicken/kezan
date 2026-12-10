-- In-game layer: the Gold section of the main window. It answers "what am
-- I worth": the net worth report (Inventory.lua, Core/NetWorth.lua) of
-- every character Kezan or Syndicator knows, totalled per faction and
-- overall, then every character in a ScrollBox list, the richest first:
-- its gold, the value of its bags, its bank and, when Kezan has them, its
-- mail (from Syndicator) and its AH listings (from the sales store), its
-- net worth, and how that changed over 7 and 30 days. Totals per faction
-- are kept apart: each faction has its own auction house, and a total
-- that lumped them together would mislead. The account bank, where the
-- client has one, is in the overall total only.
--
-- It has two views, sibling frames of the section's pane, one shown at a
-- time, as the History section's:
-- - the list view: the totals and the list. The Mail and Listings columns
--   show only when some character has mail or listings. Hovering a row
--   shows each of the character's groups with when Kezan saw it, and the
--   oldest; clicking it opens
-- - the detail view: the character's figures, then every item it holds,
--   the most valuable first, with where it is. Back returns to the list.
--
-- Values are Kezan's item values now, computed whenever the section is
-- rebuilt: when its pane is shown and, while it is on screen, after every
-- change of money or inventory and when item info arrives.

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local COLUMN_GAP = ListView.COLUMN_GAP
local FIGURE_HEIGHT = 16
local LABEL_WIDTH = 140
local DETAIL_LABEL_WIDTH = 80
local FIGURE_COLUMN_WIDTH = 270
local SECTION_GAP = 8
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local REBUILD_DELAY = 0.5

local SECONDS_PER_MINUTE = 60
local SECONDS_PER_HOUR = 3600
local SECONDS_PER_DAY = 86400

local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- How a faction's tag reads; a tag not listed reads as given.
local FACTION_TEXT = { Alliance = "Alliance", Horde = "Horde" }

-- How each group, and the gold, reads.
local GROUP_TEXT = { gold = "Gold", bags = "Bags", bank = "Bank", mail = "Mail", listings = "Listings" }

local function factionText(faction)
  if not faction then
    return "Unknown"
  end
  return FACTION_TEXT[faction] or faction
end

-- A character's name in its class colour, when the class is known.
local function characterName(entry)
  local text = ns.characterText(entry.character)
  local color = entry.class and C_ClassColor and C_ClassColor.GetClassColor(entry.class)
  if color then
    return color:WrapTextInColorCode(text)
  end
  return text
end

-- How long ago a moment was: "now", "5 min ago", "3 h ago", "2 days ago".
local function agoText(seconds)
  local age = math.max(0, time() - seconds)
  if age < 2 * SECONDS_PER_MINUTE then
    return "now"
  elseif age < SECONDS_PER_HOUR then
    return ("%d min ago"):format(math.floor(age / SECONDS_PER_MINUTE))
  elseif age < SECONDS_PER_DAY then
    return ("%d h ago"):format(math.floor(age / SECONDS_PER_HOUR))
  end
  local days = math.floor(age / SECONDS_PER_DAY)
  if days == 1 then
    return "1 day ago"
  end
  return ("%d days ago"):format(days)
end

-- Where a group's value comes from: when Kezan saw it, or Syndicator.
local function seenText(valued)
  if valued.fromSyndicator then
    return "from Syndicator"
  elseif valued.seenAt then
    return "seen " .. agoText(valued.seenAt)
  end
  return ""
end

-- The oldest data of a character, as "Bank seen 3 days ago".
local function oldestText(entry)
  if entry.oldest then
    return ("%s seen %s"):format(GROUP_TEXT[entry.oldest.group], agoText(entry.oldest.seenAt))
  elseif entry.fromSyndicator then
    return "From Syndicator"
  end
  return "Not seen yet"
end

-- A change of net worth: green with a plus for a gain, red for a loss,
-- "—" when it is not known yet.
local function changeText(copper)
  if copper == nil then
    return "—"
  elseif copper > 0 then
    return "|cff40c040+" .. ns.shortMoneyText(copper) .. "|r"
  elseif copper < 0 then
    return "|cffe04040" .. ns.shortMoneyText(copper) .. "|r"
  end
  return ns.shortMoneyText(0)
end

-- A group's cell: its value, or "—" when the character has none of it.
local function groupCell(group)
  return function(entry)
    local valued = entry.groups[group]
    return valued and ns.shortMoneyText(valued.value) or "—"
  end
end

-- The list's columns, left to right, as ListView.lua's, and `shownIf`: a
-- report field that must be true for the column to show. The cells are
-- compact, to fit the pane's 550 pixels.
local COLUMNS = {
  { heading = "Character", width = 80, justify = "LEFT", text = characterName },
  {
    heading = "Gold", width = 52, justify = "RIGHT",
    text = function(entry) return ns.shortMoneyText(entry.money) end,
  },
  { heading = "Bags", width = 52, justify = "RIGHT", text = groupCell("bags") },
  { heading = "Bank", width = 52, justify = "RIGHT", text = groupCell("bank") },
  { heading = "Mail", width = 48, justify = "RIGHT", text = groupCell("mail"), shownIf = "hasMail" },
  { heading = "Listings", width = 52, justify = "RIGHT", text = groupCell("listings"), shownIf = "hasListings" },
  {
    heading = "Net worth", width = 60, justify = "RIGHT",
    text = function(entry) return ns.shortMoneyText(entry.worth) end,
  },
  { heading = "7 days", width = 50, justify = "RIGHT", text = function(entry) return changeText(entry.change[7]) end },
  {
    heading = "30 days", width = 50, justify = "RIGHT",
    text = function(entry) return changeText(entry.change[30]) end,
  },
}

-- The item table's columns.
local ITEM_COLUMNS = {
  { heading = "Item", width = 240, justify = "LEFT", text = function(item) return item.text end },
  { heading = "Qty", width = 50, justify = "RIGHT", text = function(item) return tostring(item.count) end },
  { heading = "Where", width = 70, justify = "LEFT", text = function(item) return GROUP_TEXT[item.group] end },
  { heading = "Value", width = 90, justify = "RIGHT", text = function(item) return ns.shortMoneyText(item.value) end },
}

local pane -- the section's pane, built with the main window
local report -- the report shown, rebuilt with the section
local shownCharacter -- the character whose detail is shown, or nil
local listView, listBlock, headingCells, scrollBox, noCharacters
local totalLines = {} -- { label, value } font strings, made as needed
local detailView, detailTitle, detailFigures, itemScrollBox, noItems
local rebuildPending = false

-- Which columns show for the report: a list of booleans by column.
local function visibleColumns()
  local visible = {}
  for index, column in ipairs(COLUMNS) do
    visible[index] = not column.shownIf or (report ~= nil and report[column.shownIf] == true)
  end
  return visible
end

-- Lays cells out left to right, leaving hidden columns out.
local function placeCells(cells, visible)
  local x = 0
  for index, column in ipairs(COLUMNS) do
    local cell = cells[index]
    cell:ClearAllPoints()
    cell:SetShown(visible[index])
    if visible[index] then
      cell:SetPoint("LEFT", x, 0)
      x = x + column.width + COLUMN_GAP
    end
  end
end

-- The row's tooltip: each group's value and where it came from, the
-- character's net worth and its oldest data.
local function showRowTooltip(row)
  local entry = row.entry
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(characterName(entry))
  GameTooltip:AddDoubleLine("Gold", GetMoneyString(entry.money), nil, nil, nil, 1, 1, 1)
  for _, group in ipairs(ns.NetWorth.GROUPS) do
    local valued = entry.groups[group]
    if valued then
      GameTooltip:AddDoubleLine(("%s (%s)"):format(GROUP_TEXT[group], seenText(valued)),
        GetMoneyString(valued.value), nil, nil, nil, 1, 1, 1)
    end
  end
  GameTooltip:AddDoubleLine("Net worth", GetMoneyString(entry.worth), nil, nil, nil, 1, 1, 1)
  GameTooltip:AddLine(oldestText(entry), 0.6, 0.6, 0.6)
  GameTooltip:AddLine("Click for its most valuable items.", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local showDetail -- defined below; a row click opens it

-- Fills a list row from a character. The ScrollBox recycles row frames,
-- so a frame gets its cells and scripts the first time it is used, and is
-- laid out again each time, since the columns shown can change.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnClick", function(self)
      showDetail(self.entry.character)
    end)
    row:SetScript("OnEnter", showRowTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry = entry
  placeCells(row.cells, visibleColumns())
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
end

-- An item of the detail as its row shows it: the item's link, from the
-- report or the client, or "Item <ID>" while the client loads it.
local function itemElement(item)
  local link = item.link or select(2, C_Item.GetItemInfo(item.itemID))
  if ns.isSecret(link) then
    link = nil
  end
  return {
    itemID = item.itemID, link = link, count = item.count, value = item.value, group = item.group,
    text = link or ("Item %d"):format(item.itemID),
  }
end

local function initItemRow(row, item)
  if not row.cells then
    row.cells = ListView.cells(row, ITEM_COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.item.link or ("item:%d"):format(self.item.itemID))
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
end

local function fontString(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  if width then
    text:SetWidth(width)
  end
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- The total line at `index`, made the first time it is wanted. Its value
-- reaches the pane's right edge: money with coin icons and a count of
-- characters is wider than a column.
local function totalLine(index)
  local line = totalLines[index]
  if not line then
    local y = -(index - 1) * FIGURE_HEIGHT
    line = {
      label = fontString(listView, "GameFontNormalSmall", LABEL_WIDTH),
      value = fontString(listView, "GameFontHighlightSmall"),
    }
    line.label:SetPoint("TOPLEFT", 0, y)
    line.value:SetPoint("TOPLEFT", LABEL_WIDTH, y)
    line.value:SetPoint("TOPRIGHT", 0, y)
    totalLines[index] = line
  end
  line.label:Show()
  line.value:Show()
  return line
end

local function characterCount(count)
  if count == 1 then
    return "1 character"
  end
  return ("%d characters"):format(count)
end

local function worthLine(label, totals)
  return {
    label = label,
    value = ("%s  (%s gold, %s)"):format(
      GetMoneyString(totals.worth), GetMoneyString(totals.money), characterCount(totals.characters)),
  }
end

-- Shows a line per faction, one for the account bank where there is one,
-- one for every character and a note while items load. Returns how far
-- below the top the list goes.
local function showTotals()
  local lines = {}
  for _, faction in ipairs(report.factions) do
    table.insert(lines, worthLine(factionText(faction.faction), faction))
  end
  if report.accountBank then
    table.insert(lines, {
      label = "Account bank",
      value = ("%s  (seen %s)"):format(GetMoneyString(report.accountBank.value), agoText(report.accountBank.seenAt)),
    })
  end
  table.insert(lines, worthLine("All characters", report.total))
  if report.pending > 0 then
    table.insert(lines, { label = "", value = "|cff999999Some items are still loading; they count 0 for now.|r" })
  end
  for index, text in ipairs(lines) do
    local line = totalLine(index)
    line.label:SetText(text.label)
    line.value:SetText(text.value)
  end
  for index = #lines + 1, #totalLines do
    totalLines[index].label:Hide()
    totalLines[index].value:Hide()
  end
  return #lines * FIGURE_HEIGHT + SECTION_GAP
end

-- The figures of the detail: a label and a value each, in two columns.
local DETAIL_FIGURES = {
  { "gold", "bags", "bank", "mail", "listings" },
  { "worth", "change7", "change30", "oldest" },
}
local FIGURE_LABELS = {
  worth = "Net worth", change7 = "7 days", change30 = "30 days", oldest = "Oldest",
}

local function figureText(entry, figure)
  if figure == "gold" then
    return GetMoneyString(entry.money)
  elseif figure == "worth" then
    return GetMoneyString(entry.worth)
  elseif figure == "change7" then
    return changeText(entry.change[7])
  elseif figure == "change30" then
    return changeText(entry.change[30])
  elseif figure == "oldest" then
    return oldestText(entry)
  end
  local valued = entry.groups[figure]
  if not valued then
    return "—"
  end
  local seen = seenText(valued)
  if seen == "" then
    return GetMoneyString(valued.value)
  end
  return ("%s  |cff999999%s|r"):format(GetMoneyString(valued.value), seen)
end

local function findEntry(character)
  for _, entry in ipairs(report.characters) do
    if entry.character == character then
      return entry
    end
  end
  return nil
end

local function showList()
  shownCharacter = nil
  detailView:Hide()
  listView:Show()
end

-- Fills the detail view from the report, or goes back to the list when
-- the character is no longer in it.
local function fillDetail(startAtTop)
  local entry = findEntry(shownCharacter)
  if not entry then
    showList()
    return
  end
  detailTitle:SetText(characterName(entry))
  for _, figure in ipairs(detailFigures) do
    figure.value:SetText(figureText(entry, figure.id))
  end
  local elements = {}
  for _, item in ipairs(entry.items) do
    table.insert(elements, itemElement(item))
  end
  itemScrollBox:SetDataProvider(CreateDataProvider(elements), not startAtTop and RETAIN_SCROLL or nil)
  noItems:SetShown(#elements == 0)
end

function showDetail(character)
  shownCharacter = character
  listView:Hide()
  detailView:Show()
  fillDetail(true)
end

-- The list keeps its scroll position, since it is rebuilt at every change
-- of money or inventory while the player may be scrolling it.
local function rebuild()
  rebuildPending = false
  report = ns.netWorthReport()
  if not report then
    return
  end
  listBlock:SetPoint("TOPLEFT", 0, -showTotals())
  placeCells(headingCells, visibleColumns())
  scrollBox:SetDataProvider(CreateDataProvider(report.characters), RETAIN_SCROLL)
  noCharacters:SetShown(#report.characters == 0)
  if shownCharacter then
    fillDetail(false)
  end
end

-- Rebuilds a moment later, gathering a burst of changes into one, while
-- the section is on screen.
local function rebuildSoon()
  if pane and pane:IsVisible() and not rebuildPending then
    rebuildPending = true
    C_Timer.After(REBUILD_DELAY, function()
      if pane:IsVisible() then
        rebuild()
      else
        rebuildPending = false
      end
    end)
  end
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()

  listBlock = CreateFrame("Frame", nil, listView)
  listBlock:SetPoint("TOPLEFT")
  listBlock:SetPoint("BOTTOMRIGHT")

  headingCells = select(2, ListView.headings(listBlock, COLUMNS, 0))
  scrollBox = ListView.scrollList(listBlock, -HEADING_HEIGHT, initRow)
  noCharacters = ListView.emptyText(listBlock, "No characters seen yet.")
  noCharacters:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
end

local function buildDetail()
  detailView = CreateFrame("Frame", nil, pane)
  detailView:SetAllPoints()
  detailView:Hide()

  local back = CreateFrame("Button", nil, detailView, "UIPanelButtonTemplate")
  back:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetText("Back")
  back:SetScript("OnClick", showList)
  back:SetPoint("TOPLEFT")

  detailTitle = fontString(detailView, "GameFontNormal")
  detailTitle:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)

  detailFigures = {}
  local rows = 0
  for columnIndex, column in ipairs(DETAIL_FIGURES) do
    local x = (columnIndex - 1) * FIGURE_COLUMN_WIDTH
    for rowIndex, id in ipairs(column) do
      local y = -BUTTON_HEIGHT - SECTION_GAP - (rowIndex - 1) * FIGURE_HEIGHT
      local label = fontString(detailView, "GameFontNormalSmall", DETAIL_LABEL_WIDTH)
      label:SetPoint("TOPLEFT", x, y)
      label:SetText(FIGURE_LABELS[id] or GROUP_TEXT[id])
      local value = fontString(detailView, "GameFontHighlightSmall", FIGURE_COLUMN_WIDTH - DETAIL_LABEL_WIDTH)
      value:SetPoint("TOPLEFT", x + DETAIL_LABEL_WIDTH, y)
      table.insert(detailFigures, { id = id, value = value })
    end
    rows = math.max(rows, #column)
  end

  local itemsBlock = CreateFrame("Frame", nil, detailView)
  itemsBlock:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP - rows * FIGURE_HEIGHT - SECTION_GAP)
  itemsBlock:SetPoint("BOTTOMRIGHT")
  ListView.headings(itemsBlock, ITEM_COLUMNS, 0)
  itemScrollBox = ListView.scrollList(itemsBlock, -HEADING_HEIGHT, initItemRow)
  noItems = ListView.emptyText(itemsBlock, "No items seen yet.")
  noItems:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
end

ns.onMoneyChange(rebuildSoon)
ns.onInventoryChange(rebuildSoon)
-- Item info arriving rebuilds only when the report waited for that item:
-- browsing the auction house brings it for hundreds of others.
ns.on("GET_ITEM_INFO_RECEIVED", function(itemID, success)
  if success ~= false and not ns.isSecret(itemID) and ns.netWorthWaitsFor(itemID) then
    rebuildSoon()
  end
end)

ns.addMainWindowSection("gold", "Gold", function(builtPane)
  pane = builtPane
  buildList()
  buildDetail()
  pane:SetScript("OnShow", rebuild)
end)
