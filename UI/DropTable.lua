-- In-game layer: the drop table drill-down, shared by the Mobs section
-- (UI/Sections/Mobs.lua), for one mob, and the Nodes section (UI/Sections/Nodes.lua), for one
-- kind of gathering node. It shows what the tracker gives,
-- tracker:mobDropTable or tracker:nodeDropTable (Core/DropTables.lua),
-- over the history and the current sessions, for this character or all,
-- as the section's choice is. Top to bottom:
-- - a Back button, which returns to the section's list, and a title;
-- - the drop detail blocks, each only when it has something to show, in
--   BLOCK_ORDER's order: the figures (a mob's kills, sessions, value per
--   kill and loot value; a node's opened, sessions, nodes per hour, value
--   per node, time per node and loot value), a line when they mix both
--   sides of a hotfix (UI/PatchFilter.lua), a grey note when a chance
--   was worked out from units, and a mob's drops over session time
--   (UI/OverTime.lua);
-- - the drop table, one row per item, sorted by any column, most
--   valuable per kill (or node) first until the player picks another:
--   the item, its units per kill, its chance per kill ("1 in 38", "~1 in
--   38" from units), its mark (Rough, Fair or Solid) and its value per
--   kill, in COLUMN_ORDER's order, then a mob's Dry column (UI/Watch.lua).
--   Hovering a row shows the item and its figures in full; right-clicking
--   it opens ns.openDropRowMenu(row, element, entry) (UI/Watch.lua): the
--   item's page and, for a mob, watching the item from that mob.
-- It reads nothing but what it is given.
--
-- Extension points, for files that add to the drill-down (call them at
-- file load, before the main window is built). Blocks and columns show
-- in BLOCK_ORDER's and COLUMN_ORDER's order, by id, whatever the file
-- load order; one not listed comes after, in the order added. `kinds`
-- limits one to "mob" or "node" drill-downs: { mob = true }; every kind
-- when nil.
--   ns.addDropDetailBlock(block) adds a block under the title. block =
--     { id, kinds, build, fill }: build(frame) runs once per view, given
--     the block's own frame, as wide as the view; fill(frame, entry,
--     kind) runs each time the view shows an entry (a mob's or a node's
--     drop table, kind "mob" or "node") and returns the block's height in
--     pixels: 0 hides it.
--   ns.addDropDetailColumn(column) adds a column to the drop table.
--     column = { id, kinds, heading, width, justify, text, sortValue,
--     ascendingFirst }, as UI/SortableTable.lua's: heading a string, or
--     { mob = ..., node = ... } by kind; text(row, entry, kind) and
--     sortValue(row, entry, kind) read a row of entry.drops, { itemID,
--     link, units, drops, estimated, unitsEach, valueEach, chance, mark,
--     value }, itemID and link the same for an item however its sessions
--     linked it. The built-in columns take 444 of the table's 536 pixels
--     beside the scroll bar, and the Dry column 44 more with its gap: an
--     added column fits in the rest, each column taking
--     ListView.COLUMN_GAP more.
--
-- For the sections:
--   ns.DropDetail.new(host, kind, onBack) builds a view of `kind` over
--     the whole of `host`, hidden; onBack() runs when Back is clicked.
--     It returns the view:
--     view.frame, the view's frame;
--     view:show(entry, title, retainScroll) fills it from `entry`, under
--       `title`; retainScroll keeps the table's scroll position, for a
--       refresh of the same entry.

local _, ns = ...

local ListView = ns.ListView
local FIGURE_HEIGHT = 16
local LABEL_WIDTH = 110
local FIGURE_COLUMN_WIDTH = 270
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local SECTION_GAP = 8

local BLOCK_ORDER = { "figures", "patch", "estimated", "overTime" }
local COLUMN_ORDER = { "item", "units", "chance", "mark", "value", "dry" }

-- The colour of each mark: how far to trust a chance. The item page
-- (UI/ItemPage.lua) uses them too.
local MARK_COLORS = {
  Rough = { r = 0.6, g = 0.6, b = 0.6 },
  Fair = { r = 1, g = 0.82, b = 0 },
  Solid = { r = 0.25, g = 0.75, b = 0.25 },
}

ns.MARK_COLORS = MARK_COLORS

-- What one kill or node is called, by kind.
local EACH = { mob = "kill", node = "node" }

local blocks, columns = {}, {}

function ns.addDropDetailBlock(block)
  block.added = #blocks + 1
  table.insert(blocks, block)
end

function ns.addDropDetailColumn(column)
  column.added = #columns + 1
  table.insert(columns, column)
end

-- Sorts `list`, blocks or columns, by their place in `order`; one not in
-- it goes after, in the order added.
local function sortByOrder(list, order)
  local places = {}
  for place, id in ipairs(order) do
    places[id] = place
  end
  table.sort(list, function(a, b)
    return (places[a.id] or #order + a.added) < (places[b.id] or #order + b.added)
  end)
end

local function applies(entry, kind)
  return entry.kinds == nil or entry.kinds[kind]
end

local function fontString(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- A span of time per node: "45s", "7m 30s", "1h 5m"; "—" when unknown.
function ns.perNodeTimeText(seconds)
  if not seconds then
    return "—"
  elseif seconds < 60 then
    return ("%ds"):format(seconds)
  elseif seconds < 3600 then
    return ("%dm %02ds"):format(math.floor(seconds / 60), seconds % 60)
  end
  return ("%dh %dm"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

-- Nodes per hour, one decimal: "8.0"; "—" when unknown.
function ns.nodesPerHourText(nodesPerHour)
  if not nodesPerHour then
    return "—"
  end
  return ("%.1f"):format(nodesPerHour)
end

-- The figures block: two columns of label and value, by kind.
local FIGURES = {
  mob = {
    {
      { label = "Kills", text = function(e) return tostring(e.kills) end },
      { label = "Sessions", text = function(e) return tostring(e.sessions) end },
    },
    {
      { label = "Value per kill", text = function(e) return ns.signedMoneyText(e.valuePerKill) end },
      { label = "Loot value", text = function(e) return GetMoneyString(e.value) end },
    },
  },
  node = {
    {
      { label = "Opened", text = function(e) return tostring(e.opened) end },
      { label = "Sessions", text = function(e) return tostring(e.sessions) end },
      { label = "Nodes/h", text = function(e) return ns.nodesPerHourText(e.nodesPerHour) end },
    },
    {
      { label = "Value per node", text = function(e) return ns.signedMoneyText(e.valuePerNode) end },
      { label = "Time per node", text = function(e) return ns.perNodeTimeText(e.secondsPerNode) end },
      { label = "Loot value", text = function(e) return GetMoneyString(e.value) end },
    },
  },
}

ns.addDropDetailBlock({
  id = "figures",
  build = function(frame)
    frame.values = {}
    for kind, figureColumns in pairs(FIGURES) do
      frame.values[kind] = {}
      for columnIndex, column in ipairs(figureColumns) do
        local x = (columnIndex - 1) * FIGURE_COLUMN_WIDTH
        for rowIndex, figure in ipairs(column) do
          local y = -(rowIndex - 1) * FIGURE_HEIGHT
          local label = fontString(frame, "GameFontNormalSmall", LABEL_WIDTH)
          label:SetPoint("TOPLEFT", x, y)
          label:SetText(figure.label)
          local value = fontString(frame, "GameFontHighlightSmall", FIGURE_COLUMN_WIDTH - LABEL_WIDTH)
          value:SetPoint("TOPLEFT", x + LABEL_WIDTH, y)
          table.insert(frame.values[kind], { label = label, value = value, figure = figure })
        end
      end
    end
  end,
  fill = function(frame, entry, kind)
    local rows = 0
    for shownKind, figures in pairs(frame.values) do
      for _, shown in ipairs(figures) do
        shown.label:SetShown(shownKind == kind)
        shown.value:SetShown(shownKind == kind)
        if shownKind == kind then
          shown.value:SetText(shown.figure.text(entry))
        end
      end
    end
    for _, column in ipairs(FIGURES[kind]) do
      rows = math.max(rows, #column)
    end
    return rows * FIGURE_HEIGHT
  end,
})

ns.addDropDetailBlock({
  id = "estimated",
  build = function(frame)
    frame.text = fontString(frame, "GameFontDisableSmall", 2 * FIGURE_COLUMN_WIDTH)
    frame.text:SetPoint("LEFT")
  end,
  fill = function(frame, entry, kind)
    for _, row in ipairs(entry.drops) do
      if row.estimated then
        frame.text:SetText(("~ marks a chance worked out from units: sessions from before Kezan counted each"
          .. " %s that gave an item."):format(kind == "mob" and "corpse" or "node"))
        return FIGURE_HEIGHT
      end
    end
    return 0
  end,
})

-- The built-in columns, reading a row of entry.drops.
ns.addDropDetailColumn({
  id = "item", heading = "Item", width = 170, justify = "LEFT", ascendingFirst = true,
  text = function(row) return row.link end,
  sortValue = function(row) return row.link:match("|h%[(.-)%]|h") or row.link end,
})
ns.addDropDetailColumn({
  id = "units", heading = { mob = "Units/kill", node = "Units/node" }, width = 64, justify = "RIGHT",
  text = function(row) return ns.DropTables.unitsText(row.unitsEach) end,
  sortValue = function(row) return row.unitsEach end,
})
ns.addDropDetailColumn({
  id = "chance", heading = "Chance", width = 70, justify = "RIGHT",
  text = function(row) return ns.DropTables.chanceText(row) or "—" end,
  -- The likelier first: 1 in 2 before 1 in 40.
  sortValue = function(row) return row.chance and -row.chance or -math.huge end,
})
ns.addDropDetailColumn({
  id = "mark", heading = "Mark", width = 44, justify = "LEFT",
  text = function(row) return row.mark end,
  sortValue = function(row) return row.drops end,
})
ns.addDropDetailColumn({
  id = "value", heading = { mob = "Value/kill", node = "Value/node" }, width = 80, justify = "RIGHT",
  text = function(row) return ns.shortMoneyText(row.valueEach) end,
  sortValue = function(row) return row.valueEach end,
})

local DropDetail = {}
DropDetail.__index = DropDetail

-- The tooltip of a drop row: the item, then its figures in full.
function DropDetail:showRowTooltip(row)
  local shown, entry, each = row.element, self.entry, EACH[self.kind]
  local count = self.kind == "mob" and entry.kills or entry.opened
  local kind = self.kind
  ns.showItemTooltip(row, shown.link, function(tooltip)
    tooltip:AddLine(" ")
    tooltip:AddLine(("%d looted from %d of %s (%s per %s)"):format(shown.units, shown.drops,
      ns.countText(count, each), ns.DropTables.unitsText(shown.unitsEach), each), 1, 1, 1)
    local chance = ns.DropTables.chanceText(shown)
    if chance then
      local color = MARK_COLORS[shown.mark]
      tooltip:AddLine(("Chance per %s: %s (%s)"):format(each, chance, shown.mark), color.r, color.g, color.b)
    end
    tooltip:AddLine(("Worth %s per %s, %s in all"):format(GetMoneyString(shown.valueEach), each,
      GetMoneyString(shown.value)), 1, 1, 1)
    if shown.estimated then
      tooltip:AddLine("Some sessions are from before Kezan counted each one that gave it: their units"
        .. " stand in.", 0.6, 0.6, 0.6, true)
    end
    local hint = "Right-click for its page."
    if kind == "mob" then
      hint = ns.tracker:isWatched(shown.itemID) and "Right-click for its page, or to stop watching it."
        or "Right-click for its page, or to watch it: count the kills since it last dropped."
    end
    tooltip:AddLine(hint, 0.6, 0.6, 0.6, true)
  end)
end

function DropDetail:initRow(row, element)
  if not row.cells then
    row.cells = ListView.cells(row, self.columns, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", function(shownRow)
      self:showRowTooltip(shownRow)
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", function(shownRow)
      ns.openDropRowMenu(shownRow, shownRow.element, self.entry)
    end)
  end
  row.element = element
  for index, column in ipairs(self.columns) do
    row.cells[index]:SetText(column.text(element))
    if column.id == "mark" then
      local color = MARK_COLORS[element.mark] or MARK_COLORS.Rough
      row.cells[index]:SetTextColor(color.r, color.g, color.b)
    end
  end
end

-- The columns of a view of `kind`, each reading the view's entry now.
function DropDetail:buildColumns()
  self.columns = {}
  for _, column in ipairs(columns) do
    if applies(column, self.kind) then
      local heading = column.heading
      if type(heading) == "table" then
        heading = heading[self.kind]
      end
      table.insert(self.columns, {
        id = column.id, heading = heading, width = column.width, justify = column.justify,
        ascendingFirst = column.ascendingFirst,
        text = function(row) return column.text(row, self.entry, self.kind) end,
        sortValue = column.sortValue and function(row) return column.sortValue(row, self.entry, self.kind) end,
      })
    end
  end
end

-- The place of the built-in value column, which the table opens sorted by.
function DropDetail:valueColumn()
  for index, column in ipairs(self.columns) do
    if column.id == "value" then
      return index
    end
  end
  return 1
end

function DropDetail:show(entry, title, retainScroll)
  self.entry = entry
  self.title:SetText(title)
  local top = BUTTON_HEIGHT + SECTION_GAP
  for _, block in ipairs(self.blocks) do
    local height = block.fill(block.frame, entry, self.kind)
    block.frame:SetShown(height > 0)
    if height > 0 then
      block.frame:ClearAllPoints()
      block.frame:SetPoint("TOPLEFT", 0, -top)
      block.frame:SetPoint("RIGHT")
      block.frame:SetHeight(height)
      top = top + height + SECTION_GAP
    end
  end
  self.tableBlock:SetPoint("TOPLEFT", 0, -top)
  self.table:setRows(entry.drops, retainScroll)
  self.table.emptyText:SetText(("No items yet: every %s gave only coin."):format(EACH[self.kind]))
  self.table.emptyText:SetShown(#entry.drops == 0)
end

ns.DropDetail = {}

function ns.DropDetail.new(host, kind, onBack)
  sortByOrder(blocks, BLOCK_ORDER)
  sortByOrder(columns, COLUMN_ORDER)
  local view = setmetatable({ kind = kind, blocks = {} }, DropDetail)
  view.frame = CreateFrame("Frame", nil, host)
  view.frame:SetAllPoints()
  view.frame:Hide()

  local back = CreateFrame("Button", nil, view.frame, "UIPanelButtonTemplate")
  back:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetText("Back")
  back:SetScript("OnClick", onBack)
  back:SetPoint("TOPLEFT")
  view.title = fontString(view.frame, "GameFontNormal", ns.MAIN_WINDOW_PANE_WIDTH - BUTTON_WIDTH - SECTION_GAP)
  view.title:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)

  for _, block in ipairs(blocks) do
    if applies(block, kind) then
      local frame = CreateFrame("Frame", nil, view.frame)
      block.build(frame)
      table.insert(view.blocks, { frame = frame, fill = block.fill })
    end
  end

  view:buildColumns()
  view.tableBlock = CreateFrame("Frame", nil, view.frame)
  view.tableBlock:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP)
  view.tableBlock:SetPoint("BOTTOMRIGHT")
  view.table = ns.SortableTable.new(view.tableBlock, view.columns, 0, function(row, element)
    view:initRow(row, element)
  end, view:valueColumn(), true)
  return view
end
