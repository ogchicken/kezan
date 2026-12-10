-- In-game layer: the Ledger section of the main window. It shows
-- ledger:summary(): income and spending by money category, with gained,
-- spent and net, and a total line, over a period the player picks (Today,
-- Last 7 days, Last 30 days or All time), for the logged-in character or
-- every character. The two choices are rows of buttons above the table,
-- styled as the main window's sidebar; they last until the UI reloads.
--
-- The table has a fixed row per category, in Ledger.CATEGORIES order, so
-- it needs no scrolling; a category with no money is greyed. It is
-- rebuilt whenever its pane is shown, a choice changes, and, while it is
-- on screen, after every change of money.

local _, ns = ...

local ROW_HEIGHT = 18
local HEADING_HEIGHT = 20
local COLUMN_GAP = 4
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

local SCOPES = {
  { id = "character", label = "This character" },
  { id = "all", label = "All characters" },
}
local SCOPE_BUTTON_WIDTH = 120

-- Signed money: a loss reads with a minus sign, since GetMoneyString
-- takes no negative amount.
local function signedMoney(copper)
  if copper < 0 then
    return "-" .. GetMoneyString(-copper)
  end
  return GetMoneyString(copper)
end

-- The table's columns, left to right: heading, width, justification and
-- how a summary row's cell reads.
local COLUMNS = {
  { heading = "Category", width = 140, justify = "LEFT", text = function(row) return row.label end },
  { heading = "Gained", width = 120, justify = "RIGHT", text = function(row) return GetMoneyString(row.gained) end },
  { heading = "Spent", width = 120, justify = "RIGHT", text = function(row) return GetMoneyString(row.spent) end },
  { heading = "Net", width = 120, justify = "RIGHT", text = function(row) return signedMoney(row.net) end },
}
local NET_COLUMN = #COLUMNS
local TABLE_WIDTH = -COLUMN_GAP
for _, column in ipairs(COLUMNS) do
  TABLE_WIDTH = TABLE_WIDTH + column.width + COLUMN_GAP
end

local pane -- the section's pane, built with the main window
local periodButtons, scopeButtons = {}, {}
local categoryRows, totalRow -- each a list of cells
local period = "week"
local scope = "character"

-- The day `daysBack` days before today, as the ledger keys days. Noon
-- keeps a daylight saving change from moving it to another day.
local function dayBefore(daysBack)
  local now = date("*t")
  return date("%Y-%m-%d", time({ year = now.year, month = now.month, day = now.day - daysBack, hour = 12 }))
end

local function filter()
  local chosen = { character = scope == "character" and ns.characterKey() or nil }
  for _, entry in ipairs(PERIODS) do
    if entry.id == period and entry.daysBack then
      chosen.fromDay = dayBefore(entry.daysBack)
    end
  end
  return chosen
end

-- One cell per column across a row at `y` below the pane's top.
local function cells(y, template)
  local list = {}
  local x = 0
  for index, column in ipairs(COLUMNS) do
    local cell = pane:CreateFontString(nil, "OVERLAY", template)
    cell:SetWidth(column.width)
    cell:SetJustifyH(column.justify)
    cell:SetWordWrap(false)
    cell:SetPoint("TOPLEFT", x, y)
    list[index] = cell
    x = x + column.width + COLUMN_GAP
  end
  return list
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
    button.selectedTexture:SetShown(id == selectedId)
  end
end

local function rebuild()
  markSelected(periodButtons, period)
  markSelected(scopeButtons, scope)
  local summary = ns.ledger:summary(filter())
  for index, row in ipairs(summary.categories) do
    row.label = CATEGORY_TEXT[row.category]
    fillRow(categoryRows[index], row, (row.gained == 0 and row.spent == 0) and GREY or WHITE)
  end
  fillRow(totalRow, { label = "Total", gained = summary.gained, spent = summary.spent, net = summary.net }, GOLD)
end

-- A button that is one of a row of choices, styled as the main window's
-- sidebar entries: highlighted under the mouse, marked while chosen.
local function choiceButton(label, width, onClick)
  local button = CreateFrame("Button", nil, pane)
  button:SetSize(width, BUTTON_HEIGHT)
  local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("CENTER")
  text:SetText(label)
  ns.addRowHighlight(button)
  button.selectedTexture = button:CreateTexture(nil, "BACKGROUND")
  button.selectedTexture:SetAllPoints()
  button.selectedTexture:SetColorTexture(0.83, 0.69, 0.22, 0.3)
  button.selectedTexture:Hide()
  button:SetScript("OnClick", onClick)
  return button
end

-- A row of choice buttons at `y` below the pane's top, one per entry;
-- choosing one sets it with `choose(id)` and rebuilds the table.
local function choiceRow(entries, width, y, buttons, choose)
  for index, entry in ipairs(entries) do
    local button = choiceButton(entry.label, width, function()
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
  for index, cell in ipairs(cells(y, "GameFontNormalSmall")) do
    cell:SetText(COLUMNS[index].heading)
  end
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
