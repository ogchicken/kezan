-- In-game layer: the farm as it goes, what the GPH frame's Live layout shows
-- under its top line (UI/Frame.lua). Top to bottom:
-- - net GPH in large type and the session's total, then how it stands
--   against your usual here (Core/Compare.lua);
-- - the session chart (UI/ChartView.lua): net GPH over the last 10 minutes,
--   along the session's active time;
-- - two tabs over a list. Mobs & nodes: the farm list (tracker:farmList,
--   Core/FarmList.lua), each mob and node with its count this session and of
--   all time; clicking one opens or closes what Kezan knows of it, its worth
--   per kill, its rank, the watched items that wait on it, its best item this
--   session and a way to its drop table. The first is open until the player
--   opens or closes one. Loot: the items looted, newest first, each with its
--   quantity and value.
--
-- The headline follows the frame's own updates. The chart is drawn again
-- every CHART_SECONDS while the session runs, and with the list whenever
-- what it counts, a value or which session is current changed
-- (Game/Changes.lua, which paces this for a long history). Nothing is worked
-- out while the view isn't on screen. Which tab is open isn't saved.
--
-- For UI/Frame.lua, ns.LiveView:
--   WIDTH, the view's width, and HEIGHT, its height.
--   new(parent, showFigures) builds the view in the frame `parent`, for it to
--     place, and returns it. showFigures(owner) shows every figure in a
--     tooltip, when the headline is hovered.
--   view.frame, the view's frame; view:update(figures) shows
--     tracker:frameFigures().

local _, ns = ...

local ListView = ns.ListView

local WIDTH = 304
local CHART_HEIGHT = 58
local LIST_ROWS = 8
local TAB_HEIGHT = 20

-- Where each part starts, down from the view's top.
local USUAL_TOP = -30
local CHART_TOP = -48
local TABS_TOP = CHART_TOP - CHART_HEIGHT - ns.ChartView.AXIS_HEIGHT - 6
local LIST_TOP = TABS_TOP - TAB_HEIGHT - 4
local LIST_HEIGHT = ListView.HEADING_HEIGHT + LIST_ROWS * ListView.ROW_HEIGHT + 4

local LiveView = { WIDTH = WIDTH, HEIGHT = -LIST_TOP + LIST_HEIGHT }
LiveView.__index = LiveView

-- How often the chart follows the clock, beside what it counts.
local CHART_SECONDS = 5

local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The one view, once the frame has built it.
local built

local function newText(parent, role, justify)
  local text = ns.text(parent, role)
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

local function hideTooltip()
  GameTooltip:Hide()
end

-- A region that answers to the mouse without taking its clicks, so that the
-- frame can still be dragged and right-clicked by it.
local function hoverOnly(frame, onEnter)
  frame:SetMouseMotionEnabled(true)
  frame:SetMouseClickEnabled(false)
  frame:SetScript("OnEnter", onEnter)
  frame:SetScript("OnLeave", hideTooltip)
end

-- Works out your usual here and the chart, and draws both.
function LiveView:refreshChart()
  self.chartReadAt = GetTime()
  local detail = ns.tracker:currentDetail()
  local usual = detail and ns.tracker:usualHere(detail)
  self.usualText:SetText(usual and ns.Compare.line(usual, ns.shortMoneyText) or "")
  self.usualText:SetTone(usual and usual.tone or "value")
  self.chart:refresh(detail, usual)
end

-- The lists. Each tab has { id, label, columns, empty, heading(detail, rows),
-- rows(view, detail), count(detail, rows), init(row, element) }: `count` is
-- the number on its button, and `heading` its first column's heading.

local function rowTooltip(row)
  local item = row.element.item
  if not item then
    GameTooltip:Hide()
  else
    ns.showItemTooltip(row, item.link, function(tooltip)
      tooltip:AddLine(" ")
      if item.pricing then
        local color = ns.PRICING_COLORS[item.pricing]
        tooltip:AddLine(ns.pricedExplanation(item.pricing, item), color.r, color.g, color.b, true)
        ns.addPriceCheckLines(tooltip, item)
        local credit = ns.priceCredit(item.pricing, item)
        if credit and not ns.tooltipHasCredit(tooltip, credit) then
          tooltip:AddLine(credit, 0.6, 0.6, 0.6, true)
        end
      end
      tooltip:AddLine(ns.ITEM_MENU_HINT, 0.6, 0.6, 0.6, true)
    end, { inBags = true })
  end
end

-- A click: an item's menu on a right-click, else what the row does.
local function rowClicked(row, button)
  local element = row.element
  if button == "RightButton" then
    local itemID = element.item and ns.ItemLinks.itemID(element.item.link)
    if itemID then
      ns.openItemMenu(row, itemID, element.item.link,
        { doubtfulValue = element.item.doubt and ns.PriceDoubt.price(element.item) })
    end
  elseif element.onClick then
    element.onClick()
  end
end

-- Fills a row of either list from { cells, tone, picture, item, onClick }: the
-- texts of its cells, the tone of the first, the link of the item it has the
-- picture of, the item its tooltip and menu are of, and what a click does.
local function initRow(columns)
  return function(row, element)
    if not row.cells then
      row.cells = ListView.cells(row, columns)
      row.highlight = ns.addRowHighlight(row)
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      row:SetScript("OnClick", rowClicked)
      row:SetScript("OnEnter", rowTooltip)
      row:SetScript("OnLeave", hideTooltip)
    end
    row.element = element
    row.highlight:SetShown(element.onClick ~= nil or element.item ~= nil)
    ListView.fill(row.cells, columns, element)
    -- A name with nothing after it has that room too.
    ListView.span(row.cells, columns, 1, element.cells[2] and 1 or 2)
    row.cells[1]:SetTone(element.tone or "value")
  end
end

-- The columns of either list: a row's own texts, with its picture before the
-- first, whose place a row with none leaves free.
local function columnsOf(list)
  for index, column in ipairs(list) do
    column.text = function(element)
      return element.cells[index] or ""
    end
  end
  list[1].icon = function(element)
    return ListView.itemIcon(element.picture)
  end
  list.width = function()
    return WIDTH
  end
  return list
end

local FARM_COLUMNS = columnsOf({
  { heading = "", width = 156, justify = "LEFT" },
  { heading = "Session", width = 60, justify = "RIGHT" },
  { heading = "All time", width = 60, justify = "RIGHT" },
})
local LOOT_COLUMNS = columnsOf({
  { heading = "Newest", width = 176, justify = "LEFT" },
  { heading = "Qty", width = 30, justify = "RIGHT" },
  { heading = "Value", width = 72, justify = "RIGHT" },
})

-- An item's value when its price should be checked: its tooltip says why. And
-- what a kill is worth where it counts such a price, in this session, or in
-- every session behind it.
local CHECK_VALUE = "|cffff9933%s" .. ns.CHECK_MARK .. "|r"

local function valueText(copper, isToCheck)
  local text = ns.shortMoneyText(copper)
  return isToCheck and CHECK_VALUE:format(text) or text
end

local EVERYONE = { scopeLabel = "All characters" }

local function farmKey(row)
  return row.kind .. row.id
end

-- The item of a session's detail with this link, or another link of the same
-- item, which says how it is priced.
local function detailItem(detail, link)
  local key, same = ns.ItemLinks.sameItemKey(link), nil
  for _, item in ipairs(detail.items) do
    if item.link == link then
      return item
    elseif ns.ItemLinks.sameItemKey(item.link) == key then
      same = item
    end
  end
  return same
end

-- What Kezan knows of a mob or node, the lines under its row. detail: the
-- session's.
local function addFarmLines(elements, row, detail)
  local isMob = row.kind == "mob"
  local function line(label, session, allTime, more)
    local element = more or {}
    element.cells, element.tone = { label, session, allTime }, element.tone or "label"
    table.insert(elements, element)
  end
  line(isMob and "Worth per kill" or "Worth per node", valueText(row.worth, row.isWorthToCheck),
    valueText(row.allWorth, row.isToCheck))
  if row.place then
    line("Rank by worth", nil, ("#%d of %d"):format(row.place, row.ranked))
  end
  for _, item in ipairs(row.waiting) do
    line("Dry: " .. item.link, nil, ns.countText(item.kills, "kill"), { item = item, picture = item.link })
  end
  if row.best then
    local item = detailItem(detail, row.best.link) or { link = row.best.link }
    line("Best: " .. ns.countedItemText(row.best.link, row.best.quantity, true),
      valueText(row.best.value, item.doubt), nil, { item = item, picture = item.link })
  end
  line("Open its drop table", nil, nil, {
    tone = "link",
    onClick = function()
      if isMob then
        ns.openMobDropTable(row.id, EVERYONE)
      else
        ns.openNodeDropTable(row.id, EVERYONE)
      end
    end,
  })
end

local TABS = {
  {
    id = "farm", label = "Mobs & nodes", columns = FARM_COLUMNS,
    empty = "Nothing yet. A kill counts when you loot it.",
    count = function(detail)
      return #detail.mobs + #detail.objects
    end,
    heading = function(detail)
      local text = ns.countText(detail.kills, "kill")
      return detail.nodes > 0 and ("%s · %s"):format(text, ns.countText(detail.nodes, "node")) or text
    end,
    rows = function(view, detail)
      local elements = {}
      local list = ns.tracker:farmList()
      -- Until the player opens or closes one, the first is open.
      local open = view.openRow
      if open == nil and list[1] then
        open = farmKey(list[1])
      end
      for _, row in ipairs(list) do
        local key = farmKey(row)
        local name = row.kind == "mob" and ns.mobName(row.id) or row.topLink or ("Object %d"):format(row.id)
        table.insert(elements, {
          cells = { name, "+" .. row.count, tostring(row.allCount) },
          picture = row.topLink or row.best and row.best.link,
          onClick = function()
            view.openRow = open ~= key and key or false
            view:refreshList(true)
          end,
        })
        if key == open then
          addFarmLines(elements, row, detail)
        end
      end
      return elements
    end,
  },
  {
    id = "loot", label = "Loot", columns = LOOT_COLUMNS,
    empty = "No items looted yet.",
    count = function(detail)
      return #detail.items
    end,
    rows = function(_, detail)
      local elements = {}
      for _, item in ipairs(ns.StoredSession.newestFirst(detail.items, detail.lootOrder)) do
        table.insert(elements, {
          cells = {
            item.link, tostring(item.quantity), valueText(item.value, item.doubt),
          },
          item = item, picture = item.link,
        })
      end
      return elements
    end,
  },
}

-- Gives each row on screen its new element, so that a tooltip stays up under
-- the mouse, with the new figures, and a click isn't lost.
local function rebind(list, rows)
  for index, slot in ipairs(list.slots) do
    slot.element = rows[index]
  end
  for frame in pairs(list.frames) do
    if frame:IsShown() and frame.slot then
      list.initRow(frame, frame.slot.element)
      if GameTooltip:IsOwned(frame) then
        rowTooltip(frame)
      end
    end
  end
end

-- Fills the tab open, and the counts on both buttons. keepScroll: the same
-- list again, which stays where it was scrolled to.
function LiveView:refreshList(keepScroll)
  local detail = ns.tracker:currentDetail()
  for _, tab in ipairs(TABS) do
    local list = self.lists[tab.id]
    local count = detail and tab.count(detail) or 0
    list.button:SetLabel(count > 0 and ("%s  %d"):format(tab.label, count) or tab.label)
    list.button:SetSelected(tab == self.tab)
    list.frame:SetShown(tab == self.tab)
    if tab == self.tab then
      local rows = detail and tab.rows(self, detail) or {}
      if tab.heading then
        list.headings[1]:SetText(detail and tab.heading(detail) or "")
      end
      list.emptyText:SetShown(#rows == 0)
      if keepScroll and list.slots and #list.slots == #rows then
        rebind(list, rows)
      else
        -- The list view holds slots, not rows, so that a refresh with as many
        -- rows can leave them where they are and give each its new one.
        list.slots = {}
        for index, row in ipairs(rows) do
          list.slots[index] = { element = row }
        end
        list.scrollBox:SetDataProvider(CreateDataProvider(list.slots), keepScroll and RETAIN_SCROLL or nil)
      end
    end
  end
end

local function buildLists(view)
  view.lists = {}
  local before
  for _, tab in ipairs(TABS) do
    local list = { frames = {}, initRow = initRow(tab.columns) }
    list.button = ns.choiceButton(view.frame, tab.label, TAB_HEIGHT, function()
      view.tab = tab
      view:refreshList()
    end)
    if before then
      list.button:SetPoint("LEFT", before, "RIGHT", 4, 0)
    else
      list.button:SetPoint("TOPLEFT", 0, TABS_TOP)
    end
    before = list.button

    list.frame = CreateFrame("Frame", nil, view.frame)
    list.frame:SetPoint("TOPLEFT", 0, LIST_TOP)
    list.frame:SetSize(WIDTH, LIST_HEIGHT)
    local _, headings = ListView.headings(list.frame, tab.columns, 0)
    list.headings = headings
    list.scrollBox = ListView.scrollList(list.frame, -ListView.HEADING_HEIGHT, function(frame, slot)
      list.frames[frame] = true
      frame.slot = slot
      list.initRow(frame, slot.element)
    end)
    list.emptyText = ListView.emptyText(list.frame, tab.empty, -ListView.HEADING_HEIGHT)
    view.lists[tab.id] = list
  end
  view.tab = TABS[1]
end

-- Works out all but the headline again. keepScroll as refreshList's; a
-- session other than the one shown is another list, with its first row open.
function LiveView:refresh(keepScroll)
  -- None when building it failed, as in UI/Frame.lua.
  if not ns.tracker then
    return
  end
  local id = ns.tracker:currentId()
  if id ~= self.shownId then
    self.shownId, self.openRow, keepScroll = id, nil, false
  end
  self:refreshChart()
  self:refreshList(keepScroll)
end

function LiveView:update(figures)
  -- With no session there is nothing to say there: the chart says so.
  local hasSession = figures.state ~= "none"
  -- Marked while they rest on a price to check, as in the compact layout.
  local isToCheck = hasSession and ns.tracker:isDoubtful()
  self.gph:SetText(hasSession and ns.shortMoneyText(figures.netGph) .. (isToCheck and ns.CHECK_MARK or "") or "")
  self.gph:SetTone(isToCheck and "warning" or ns.moneyTone(figures.netGph, "title"))
  self.gphLabel:SetShown(hasSession)
  self.total:SetText(hasSession and ns.shortMoneyText(figures.total) or "")
  self.total:SetTone(isToCheck and "warning" or "value")
  self.totalLabel:SetShown(hasSession)
  if figures.state == "running" and GetTime() - (self.chartReadAt or 0) >= CHART_SECONDS then
    self:refreshChart()
  end
end

function LiveView.new(parent, showFigures)
  local view = setmetatable({}, LiveView)
  view.frame = CreateFrame("Frame", nil, parent)
  view.frame:SetSize(WIDTH, LiveView.HEIGHT)
  view.frame:Hide()

  view.gph = newText(view.frame, "headline")
  view.gph:SetPoint("TOPLEFT", 0, -4)
  view.gphLabel = newText(view.frame, "label")
  view.gphLabel:SetPoint("BOTTOMLEFT", view.gph, "BOTTOMRIGHT", 6, 3)
  view.gphLabel:SetText("net GPH")
  view.total = newText(view.frame, "value", "RIGHT")
  view.total:SetPoint("TOPRIGHT", 0, -11)
  view.totalLabel = newText(view.frame, "label", "RIGHT")
  view.totalLabel:SetPoint("RIGHT", view.total, "LEFT", -4, 0)
  view.totalLabel:SetText("Total")
  view.usualText = newText(view.frame, "value")
  view.usualText:SetPoint("TOPLEFT", 0, USUAL_TOP)
  view.usualText:SetPoint("TOPRIGHT", 0, USUAL_TOP)

  local headline = CreateFrame("Frame", nil, view.frame)
  headline:SetPoint("TOPLEFT")
  headline:SetSize(WIDTH, -CHART_TOP - 2)
  hoverOnly(headline, showFigures)

  view.chart = ns.ChartView.new(view.frame)
  view.chart.frame:SetPoint("TOPLEFT", 0, CHART_TOP)
  view.chart:setSize(WIDTH, CHART_HEIGHT)
  buildLists(view)
  -- The tabs' letters, and so their width, are the design's.
  ns.onDesign(function()
    if view.frame:IsVisible() then
      view:refresh(true)
    end
  end)
  view.frame:SetScript("OnShow", function()
    view:refresh()
  end)
  built = view
  return view
end

ns.onChange(function(changes)
  if built and built.frame:IsVisible()
    and (changes.farm or changes.values or changes.sessions or changes.names) then
    built:refresh(true)
  end
end)

ns.LiveView = LiveView
