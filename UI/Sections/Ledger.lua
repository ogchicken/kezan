-- In-game layer: the Ledger section of the main window. It shows
-- ledger:summary(): income, spending and net by money category, and a
-- total line, over a period the player picks (Today, Last 7 days, Last 30
-- days or All time), for the logged-in character, the characters of its
-- faction, or every character (the default). The two choices are rows of
-- buttons above the table, styled as the main window's sidebar; they last
-- until the UI reloads. A greyed line above the table says since when the
-- ledger has counted.
--
-- The table has a fixed row per category, in Ledger.CATEGORIES order, so
-- it needs no scrolling; a category with no money is greyed. It is
-- rebuilt whenever its pane is shown, a choice changes, and, while it is
-- on screen, after every change of money.

local _, ns = ...

local ListView = ns.ListView
local ROW_HEIGHT = ListView.ROW_HEIGHT
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local COLUMN_GAP = ListView.COLUMN_GAP
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8

-- How each money category reads.
local CATEGORY_TEXT = {
  loot = "Loot",
  merchant = "Vendor",
  repair = "Repairs",
  flight = "Flights",
  auction = "Auction house",
  mail = "Mail",
  quest = "Quests",
  trade = "Trades",
  training = "Training",
  other = "Other",
}

-- The periods, each with how many days before today it starts; All time
-- has no start.
local PERIODS = {
  { id = "today", label = "Today", daysBack = 0 },
  { id = "week", label = "Last 7 days", daysBack = 6 },
  { id = "month", label = "Last 30 days", daysBack = 29 },
  { id = "all", label = "All time" },
}
local PERIOD_BUTTON_WIDTH = 100

-- Each faction has its own auction house, so a faction's characters are
-- a scope of their own.
local SCOPES = {
  { id = "character", label = "This character" },
  { id = "faction", label = "This faction" },
  { id = "all", label = "All characters" },
}
local SCOPE_BUTTON_WIDTH = 120

-- The table's columns, left to right, as UI/ListView.lua's: heading, width,
-- justification and how a summary row's cell reads.
local COLUMNS = {
  { heading = "Category", width = 140, justify = "LEFT", text = function(row) return row.label end },
  { heading = "Income", width = 120, justify = "RIGHT", text = function(row) return GetMoneyString(row.gained) end },
  { heading = "Spending", width = 120, justify = "RIGHT", text = function(row) return GetMoneyString(row.spent) end },
  { heading = "Net", width = 120, justify = "RIGHT", text = function(row) return ns.signedMoneyText(row.net) end },
}
local NET_COLUMN = #COLUMNS
local TABLE_WIDTH = -COLUMN_GAP
for _, column in ipairs(COLUMNS) do
  TABLE_WIDTH = TABLE_WIDTH + column.width + COLUMN_GAP
end

local pane -- the section's pane, built with the main window
local periodButtons, scopeButtons = {}, {}
local categoryRows, totalRow -- each a list of cells
local countingSince -- the greyed line above the table
local period = "week"
local scope = "all"

-- The day `daysBack` days before today, as the ledger keys days. Noon
-- keeps a daylight saving change from moving it to another day.
local function dayBefore(daysBack)
  local now = date("*t")
  return date("%Y-%m-%d", time({ year = now.year, month = now.month, day = now.day - daysBack, hour = 12 }))
end

-- The logged-in character's faction tag, or nil when it can't be read.
local function playerFaction()
  local faction = UnitFactionGroup("player")
  if ns.isSecret(faction) then
    return nil
  end
  return faction
end

-- The summary filter for the choices made. "This faction" keeps to the
-- logged-in character when its faction can't be read, rather than show
-- every character's.
local function filter()
  local chosen = {}
  local faction = scope == "faction" and playerFaction()
  if faction then
    chosen.faction = faction
  elseif scope ~= "all" then
    chosen.character = ns.characterKey()
  end
  for _, entry in ipairs(PERIODS) do
    if entry.id == period and entry.daysBack then
      chosen.fromDay = dayBefore(entry.daysBack)
    end
  end
  return chosen
end

-- One cell per column across a row at `y` below the pane's top.
local function cells(y, template)
  local row = CreateFrame("Frame", nil, pane)
  row:SetPoint("TOPLEFT", 0, y)
  row:SetPoint("TOPRIGHT", 0, y)
  row:SetHeight(ROW_HEIGHT)
  return ListView.cells(row, COLUMNS, template)
end

-- Text colours: a category's line, a category with no money, the total
-- line, and a loss in the Net column.
local WHITE = { 1, 1, 1 }
local GREY = { 0.5, 0.5, 0.5 }
local GOLD = { 1, 0.82, 0 }
local RED = { 1, 0.3, 0.3 }

local function fillRow(rowCells, row, color)
  for index, column in ipairs(COLUMNS) do
    rowCells[index]:SetText(column.text(row))
    rowCells[index]:SetTextColor(unpack(color))
  end
  if row.net < 0 then
    rowCells[NET_COLUMN]:SetTextColor(unpack(RED))
  end
end

local function markSelected(buttons, selectedId)
  for id, button in pairs(buttons) do
    button:SetSelected(id == selectedId)
  end
end

-- "Counting since 2026-12-03", from the ledger's earliest day, or
-- "Counting from today" before it has counted another day.
local function countingSinceText()
  local first = ns.ledger:firstDay()
  if first == nil or first >= dayBefore(0) then
    return "Counting from today"
  end
  return "Counting since " .. first
end

local function rebuild()
  markSelected(periodButtons, period)
  markSelected(scopeButtons, scope)
  countingSince:SetText(countingSinceText())
  local summary = ns.ledger:summary(filter())
  for index, row in ipairs(summary.categories) do
    row.label = CATEGORY_TEXT[row.category]
    fillRow(categoryRows[index], row, (row.gained == 0 and row.spent == 0) and GREY or WHITE)
  end
  fillRow(totalRow, { label = "Total", gained = summary.gained, spent = summary.spent, net = summary.net }, GOLD)
end

-- A row of choice buttons at `y` below the pane's top, one per entry;
-- choosing one sets it with `choose(id)` and rebuilds the table.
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
  choiceRow(PERIODS, PERIOD_BUTTON_WIDTH, 0, periodButtons, function(id) period = id end)
  choiceRow(SCOPES, SCOPE_BUTTON_WIDTH, -BUTTON_HEIGHT - BUTTON_GAP, scopeButtons, function(id) scope = id end)

  local y = -2 * BUTTON_HEIGHT - BUTTON_GAP - SECTION_GAP
  countingSince = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  countingSince:SetPoint("TOPLEFT", 0, y)
  y = y - ROW_HEIGHT
  ListView.headings(pane, COLUMNS, y)
  y = y - HEADING_HEIGHT

  categoryRows = {}
  for index = 1, #ns.Ledger.CATEGORIES do
    categoryRows[index] = cells(y - (index - 1) * ROW_HEIGHT, "GameFontHighlightSmall")
  end
  y = y - #ns.Ledger.CATEGORIES * ROW_HEIGHT

  local divider = pane:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(1, 1, 1, 0.15)
  divider:SetHeight(1)
  divider:SetPoint("TOPLEFT", 0, y - 2)
  divider:SetWidth(TABLE_WIDTH)
  totalRow = cells(y - SECTION_GAP, "GameFontNormalSmall")
end

ns.onMoneyChange(function()
  if pane and pane:IsVisible() then
    rebuild()
  end
end)

ns.addMainWindowSection("ledger", "Ledger", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", rebuild)
end)
