-- In-game layer: the Items section of the main window. It has two views,
-- one shown at a time:
-- - the search: a box over a list of every item Kezan knows, from the
--   history, the current sessions, net worth, the sales, the watched items,
--   the item rules and the keep list (tracker:searchItems). It finds any part of a name,
--   or a whole item ID, the best match first; with nothing typed it lists
--   the items looted last. An item has one row whatever its versions, as "of
--   the Owl" and "of the Bear": one that only one of them matches is named
--   and valued as it, and one of several says from what they are worth. At most SHOWN_ITEMS are listed, and the line
--   beside the box says of how many;
-- - an item's page (UI/ItemPage.lua), opened by clicking a row, or from the
--   right-click menu of an item in a session detail, the Bag plan, Net
--   worth, Sales or a drop table. Back returns to the view it was opened from.
--
-- The tracker keeps its index of the history's items, built when the
-- section is first opened. What the characters hold, the sales, the
-- watched items, the item rules and the keep list are read again each time the pane is
-- shown and after a change of theirs while it is on screen. An item known
-- by its ID alone is named once the client has loaded it. The page on
-- screen follows a session stopping, a value or a rule changing, the
-- sales, what is held, item info arriving, the name of a mob and what the
-- running session counts, as a kill that didn't drop the item changes its
-- chance: every few seconds at most, since it is put together whole each time
-- (Game/Changes.lua).
--
-- For other modules:
--   ns.openItemPage(itemID, link) opens an item's page, whatever view is on
--     screen, and Back returns there. link may be nil.
--   ns.openItemMenu(row, itemID, link, options) opens the one right-click
--     menu every item row has: its page, the keep list, a price to accept
--     when it should be checked, the item rules,
--     then the watch list, always in this order. link may be nil, and then
--     an item not watched can't be. options, or nil: percent, a realised
--     rule to offer (Sales); npcID, the mob whose kills Watch counts (a
--     drop table); doubtfulValue, the AH value to accept of an item whose
--     price should be checked, as the session listing it holds it
--     (PriceDoubt.price), where the item's
--     value now is not the one meant (UI/PriceChecks.lua); onPage, true on the item's own page, whose menu needs no
--     way there.
--   ns.ITEM_MENU_HINT is what the tooltip of a row with that menu ends on.
--   ns.refreshItems() rebuilds the view if the section is on screen, as
--     after a watch changes.

local _, ns = ...

local ListView = ns.ListView
local BUTTON_HEIGHT = 22
local SEARCH_WIDTH = 260
local SEARCH_HEIGHT = 20
local SECTION_GAP = 8
local SHOWN_ITEMS = 100
local SHOWN_SESSIONS = 10
-- Changes not told by Game/Changes.lua are gathered for this long, in
-- seconds.
local REBUILD_DELAY = 0.5

local pane -- the section's pane, built with the main window
local listView, pageView, searchBox, scrollBox, statusText, emptyText
-- The item whose page is open, nil while the search is shown: { itemID,
-- link, expanded }.
local shownItem
-- What the page on screen was filled from, but for what is held and the
-- item's versions: kept so that a change of what is held doesn't read the history again.
local shownPage
-- Whether the view about to show is another than the last one shown, and
-- so starts at its top.
local startsAtTop = true
local rebuildPending = false

local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- A search row's link: the one it was looted under, or the client's.
local function linkOf(row)
  return row.link or select(2, ns.itemInfo(row.itemID))
end

-- A search row's item: its link, by the name of the row when its versions
-- have several, or "Item <ID>" while its name loads.
local function itemText(row)
  local link = linkOf(row)
  if link and ns.ItemIndex.linkName(link) == row.name then
    return link
  end
  return row.name or ("Item %d"):format(row.itemID)
end

-- A search row's item value now, "from" the lowest where its versions'
-- differ, "—" while unknown or with no price. Marked when its price should be
-- checked, which the item's page says.
local function valueText(row)
  local lowest, highest, isToCheck = ns.tracker:searchValue(row, linkOf(row))
  if not lowest then
    return "—"
  end
  return (lowest < highest and "from " or "") .. ns.shortMoneyText(lowest) .. (isToCheck and ns.CHECK_MARK or "")
end

-- The search's columns, as UI/ListView.lua's.
local COLUMNS = {
  {
    heading = "Item", width = 220, justify = "LEFT", text = itemText,
    icon = function(row) return ns.ListView.itemIcon(row.itemID) end,
  },
  { heading = "Value now", width = 100, justify = "RIGHT", text = valueText },
  {
    heading = "Sessions", width = 56, justify = "RIGHT",
    text = function(row) return row.sessions > 0 and tostring(row.sessions) or "—" end,
  },
  {
    heading = "Held", width = 48, justify = "RIGHT",
    text = function(row) return row.held > 0 and tostring(row.held) or "—" end,
  },
  {
    heading = "Last looted", width = 80, justify = "RIGHT",
    text = function(row)
      if row.current then
        return "Now"
      elseif row.aside then
        return "Set aside"
      end
      return row.lastAt and ns.shortTimestampText(row.lastAt) or "—"
    end,
  },
}

-- What the characters hold, as tracker:readItems takes it, with the net
-- worth report it is from; empty before net worth is ready. Kezan keeps
-- what is in the bags by item ID alone, so the links of this character's,
-- which tell an item's versions apart, are the bag plan's.
local function heldItems()
  local report = ns.netWorthReport()
  local list, isHeld = {}, {}
  for _, character in ipairs(report and report.characters or {}) do
    for _, item in ipairs(character.items) do
      table.insert(list, { itemID = item.itemID, link = item.link, count = item.count })
      for _, version in ipairs(item.versions or {}) do
        table.insert(list, { itemID = item.itemID, link = version.link })
      end
      isHeld[item.itemID] = true
    end
  end
  local plan = ns.bagPlan()
  for _, row in ipairs(plan and plan.rows or {}) do
    if row.link and isHeld[row.itemID] then
      table.insert(list, { itemID = row.itemID, link = row.link })
    end
  end
  local inventory = report and ns.netWorth:inventory()
  local accountBank = inventory and inventory.accountBank
  for itemID, count in pairs(accountBank and accountBank.items or {}) do
    table.insert(list, { itemID = itemID, count = count })
  end
  return list, report, accountBank
end

-- What was sold, as tracker:readItems takes it, with the sales' totals by item
-- ID it is from.
local function soldItems()
  local list, totals = {}, ns.sales and ns.sales:itemTotalsByID() or {}
  for _, row in ipairs(totals) do
    if row.itemID then
      table.insert(list, { itemID = row.itemID, link = row.link, name = row.name })
    end
    for itemID in pairs(row.itemIDs or {}) do
      if itemID ~= row.itemID then
        table.insert(list, { itemID = itemID, name = row.name })
      end
    end
  end
  return list, totals
end

-- Has the tracker read the items again. Returns what an item's page shows of
-- them too: the net worth report, the account bank and the sales' totals.
local function readItems()
  local held, report, accountBank = heldItems()
  local sold, totals = soldItems()
  ns.tracker:readItems(held, sold, ns.itemInfo)
  return report, accountBank, totals
end

-- The row of the item meant by a typed name (ItemIndex.meant), with the
-- item's link once the client has it; or nil and a reason.
function ns.itemNamed(name)
  readItems()
  local result = ns.tracker:searchItems(name, SHOWN_ITEMS)
  local row, reason = ns.ItemIndex.meant(result.rows, name, result.more)
  if not row then
    return nil, reason
  end
  return { itemID = row.itemID, name = row.name, link = linkOf(row) }
end

-- Fills the list from the search box; startAtTop drops the scroll
-- position, for a new search.
local function fillList(startAtTop)
  local result = ns.tracker:searchItems(searchBox:GetText(), SHOWN_ITEMS)
  scrollBox:SetDataProvider(CreateDataProvider(result.rows), not startAtTop and RETAIN_SCROLL or nil)
  local status = ns.countText(#result.rows, "item")
  if result.more > 0 then
    status = ("%d of %d items. Type more to narrow it."):format(#result.rows, #result.rows + result.more)
  elseif #result.unnamed > 0 then
    status = ("%s · %s still loading"):format(status, ns.countText(#result.unnamed, "name"))
  end
  statusText:SetText(status)
  if result.items == 0 then
    emptyText:SetText("No items yet. What you loot in a session, hold or sell shows here.")
  elseif #result.unnamed > 0 then
    emptyText:SetText("No item has that name so far. Some names are still loading.")
  else
    emptyText:SetText("No item Kezan knows has that name. Try a shorter part of it.")
  end
  emptyText:SetShown(#result.rows == 0)
end

local rebuild -- defined below

-- Fills the page of the item shown. heldOnly: only what is held changed.
local function fillPage(retainScroll, heldOnly)
  local item = shownItem
  -- Its versions are from the sales and what is held too.
  local report, accountBank, totals = readItems()
  local limit = item.expanded.sessions and math.huge or SHOWN_SESSIONS
  if not heldOnly or not shownPage then
    local _, link = ns.itemInfo(item.itemID)
    item.link = item.link or link
    shownPage = ns.tracker:itemPage(item.itemID, item.link, limit)
  else
    shownPage.versions = ns.tracker:itemVersions(item.itemID, item.link)
  end
  local page = shownPage
  local held = report and ns.ItemPage.held(report, accountBank, item.itemID, ns.heldItemValue) or nil
  local sold = ns.ItemPage.sold(totals, item.itemID)
  -- With several versions the title is the client's name for them all.
  local clientName = ns.itemInfo(item.itemID)
  local only = page.versions[1]
  local name = #page.versions == 1 and only.name or clientName or only and only.name
    or ("Item %d"):format(item.itemID)
  local title = #page.versions == 1 and only.link or name
  pageView:show(title, ns.itemPageLines(page, held, sold, {
    name = name, link = item.link or only and only.link, someLeftOut = report and #report.leftOut > 0,
    expanded = item.expanded,
    refresh = function()
      rebuild(true)
    end,
  }), retainScroll)
end

function rebuild(retainScroll, heldOnly)
  listView:SetShown(shownItem == nil)
  pageView.frame:SetShown(shownItem ~= nil)
  if shownItem then
    fillPage(retainScroll, heldOnly)
  else
    readItems()
    fillList(not retainScroll)
  end
end

-- Rebuilds a moment later, while the section is on screen, gathering a
-- burst of changes into one.
local onlyHeldChanged = true

local function rebuildSoon(heldOnly)
  if not pane or not pane:IsVisible() then
    return
  end
  onlyHeldChanged = onlyHeldChanged and heldOnly
  if rebuildPending then
    return
  end
  rebuildPending = true
  C_Timer.After(REBUILD_DELAY, function()
    rebuildPending = false
    local held = onlyHeldChanged
    onlyHeldChanged = true
    if pane:IsVisible() then
      rebuild(true, held)
    end
  end)
end

function ns.refreshItems()
  rebuildSoon(false)
end

-- Shows the page of an item, or the search when `item` is nil.
local function show(item)
  startsAtTop = item ~= shownItem
  shownItem, shownPage = item, nil
  if pane and pane:IsVisible() then
    rebuild(not startsAtTop)
  else
    ns.openMainWindow("items")
  end
end

local function showList()
  ns.clearTrail()
  show(nil)
end

function ns.openItemPage(itemID, link)
  ns.followLink(function()
    show({ itemID = itemID, link = link, expanded = {} })
  end)
end

ns.ITEM_MENU_HINT = "Right-click for its page, to keep it, value it or watch it."

function ns.openItemMenu(row, itemID, link, options)
  options = options or {}
  MenuUtil.CreateContextMenu(row, function(_, rootDescription)
    rootDescription:CreateTitle(link and ns.ItemIndex.linkName(link) or ns.itemInfo(itemID)
      or ("Item %d"):format(itemID))
    if not options.onPage then
      rootDescription:CreateButton("Open its page", function()
        ns.openItemPage(itemID, link)
      end)
    end
    local isKept = ns.isItemKept(itemID)
    rootDescription:CreateButton(isKept and "Stop keeping it" or "Always keep this item", function()
      ns.setItemKept(itemID, not isKept)
    end)
    ns.addAcceptPriceButton(rootDescription, itemID, link, options.doubtfulValue)
    ns.addItemRuleChoices(rootDescription, itemID, link, options.percent)
    ns.addWatchButton(rootDescription, itemID, link, options.npcID)
  end)
end

local function initRow(row, entry)
  if not row.cells then
    row.cells = ListView.cells(row, COLUMNS)
    ns.addRowHighlight(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
      GameTooltip:Hide()
      if button == "RightButton" then
        ns.openItemMenu(self, self.entry.itemID, linkOf(self.entry))
        return
      end
      ns.clearTrail()
      show({ itemID = self.entry.itemID, link = linkOf(self.entry), expanded = {} })
    end)
    row:SetScript("OnEnter", function(self)
      ns.showItemTooltip(self, linkOf(self.entry) or ("item:%d"):format(self.entry.itemID), function(tooltip)
        tooltip:AddLine(" ")
        if self.entry.isVersion then
          tooltip:AddLine("The sessions, what is held and when it was last looted count every version of it.",
            1, 1, 1, true)
        elseif #self.entry.versions > 1 then
          tooltip:AddLine(("It has %d versions, each with a price of its own: its page lists them."):format(
            #self.entry.versions), 1, 1, 1, true)
        end
        tooltip:AddLine("Click for its page. Right-click to keep it, value it or watch it.", 0.6, 0.6, 0.6, true)
      end, { inBags = true })
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry = entry
  ListView.fill(row.cells, COLUMNS, entry)
end

local function build()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  searchBox = ns.inputBox(listView, "SearchBoxTemplate")
  searchBox:SetSize(SEARCH_WIDTH, SEARCH_HEIGHT)
  -- The box is drawn a little past what is typed in it.
  searchBox:SetPoint("TOPLEFT", 7, -(BUTTON_HEIGHT - SEARCH_HEIGHT) / 2)
  searchBox:SetMaxLetters(ns.SessionNote.MAX_CHARACTERS)
  searchBox.Instructions:SetText("Part of an item's name")
  searchBox:HookScript("OnTextChanged", function()
    if scrollBox then
      fillList(true)
    end
  end)

  statusText = ns.text(listView, "dim")
  statusText:SetPoint("LEFT", searchBox, "RIGHT", SECTION_GAP, 0)
  statusText:SetPoint("RIGHT", listView, "RIGHT")
  statusText:SetJustifyH("RIGHT")
  statusText:SetWordWrap(false)

  local y = -BUTTON_HEIGHT - SECTION_GAP
  ListView.headings(listView, COLUMNS, y)
  y = y - ListView.HEADING_HEIGHT
  scrollBox = ListView.scrollList(listView, y, initRow)
  emptyText = ListView.emptyText(listView, "", y)

  pageView = ns.PageView.new(pane, function()
    if not ns.goBack() then
      showList()
    end
  end)
end

ns.addTrailPlace("items", function()
  local item = shownItem
  return function()
    show(item)
  end
end)

-- Whenever the Zones table would be rebuilt: anything became of a session,
-- or a value changed.
hooksecurefunc(ns, "refreshZones", ns.refreshItems)
ns.onChange(function(changes)
  local more = changes.sales or changes.kept or changes.farm or changes.info or changes.names
  if not more and not changes.holdings then
    return
  end
  if rebuildPending then
    rebuildSoon(not more)
  elseif pane and pane:IsVisible() then
    rebuild(true, not more)
  end
end)

ns.addMainWindowSection("items", "Items", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    shownPage = nil
    rebuild(not startsAtTop)
    startsAtTop = false
  end)
end)
