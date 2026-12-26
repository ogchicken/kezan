-- In-game layer: the Ledger section of the main window. It shows
-- ledger:summary(): income, spending and net by money category, and a
-- total line, over a period the player picks (Today, Last 7 days, Last 30
-- days or All time), for the logged-in character, the characters of its
-- faction, or every character (the default). The two choices are rows of
-- choices above the table; they last
-- until the UI reloads. A greyed line above the table says since when the
-- ledger has counted.
--
-- The table has a fixed row per category, in Ledger.CATEGORIES order, so
-- it needs no scrolling; a category with no money is greyed. Hovering a
-- category whose name doesn't say what falls in it tells. It is
-- rebuilt whenever its pane is shown, a choice changes, and, while it is
-- on screen, after every change of money.

local _, ns = ...

local ListView = ns.ListView
local ROW_HEIGHT = ListView.ROW_HEIGHT
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local BUTTON_HEIGHT = 24
local BUTTON_GAP = 4
local SECTION_GAP = 10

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

-- What falls in a category, for those whose name doesn't say it: all of
-- MoneyContext's windows and notes but these (ADR 0006).
local CATEGORY_EXPLANATION = {
  merchant = "What you sell to vendors, and what you buy from them. An item bought back takes its sale off"
    .. " the income, and a purchase given back its price off the spending.",
  auction = "AH sales taken from the mail, against purchases, bids and deposits. A bid that was beaten comes"
    .. " back here where Kezan can tell its mail, else under Mail.",
  mail = "Money and cash on delivery from mail that isn't an AH sale, against postage and what you send.",
  other = "Money that moved with none of the windows above open: resetting talents, bank tabs, stable slots,"
    .. " the guild bank, guild charters, the barber, crafting orders and duel wagers, and any change Kezan"
    .. " couldn't place.",
}

-- The periods, each with how many days before today it starts; All time
-- has no start.
local PERIODS = {
  { id = "today", label = "Today", daysBack = 0 },
  { id = "week", label = "Last 7 days", daysBack = 6 },
  { id = "month", label = "Last 30 days", daysBack = 29 },
  { id = "all", label = "All time" },
}

-- Each faction has its own auction house, so a faction's characters are
-- a scope of their own.
local SCOPES = {
  { id = "character", label = "This character" },
  { id = "faction", label = "This faction" },
  { id = "all", label = "All characters" },
}

-- The table's columns, left to right, as UI/ListView.lua's: heading, width,
-- justification and how a summary row's cell reads. The total, which has no
-- category, has no bar.
local COLUMNS = {
  { heading = "Category", width = 140, justify = "LEFT", text = function(row) return row.label end },
  {
    heading = "Income", width = 120, justify = "RIGHT", text = function(row) return ns.shortMoneyText(row.gained) end,
    barValue = function(row) return row.category and row.gained end,
  },
  {
    heading = "Spending", width = 120, justify = "RIGHT", text = function(row) return ns.shortMoneyText(row.spent) end,
    barValue = function(row) return row.category and row.spent end,
  },
  { heading = "Net", width = 120, justify = "RIGHT", text = function(row) return ns.shortMoneyText(row.net) end },
}
local NET_COLUMN = #COLUMNS

local pane -- the section's pane, built when it is first shown
local periodRow, scopeRow -- the two choices
local categoryRows, totalRow -- each a list of cells
local countingSince -- the greyed line above the table
local period = "week"
local scope = "all"

-- The day `daysBack` days before today, as the ledger keys days. Noon
-- keeps a daylight saving change from moving it to another day.
local function dayBefore(daysBack)
  local now = date("*t", ns.now())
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

-- A row's sums in full, and what falls in its category where the name
-- doesn't say.
local function showTooltip(frame)
  local row = frame.shown
  GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
  GameTooltip:SetText(row.label)
  GameTooltip:AddDoubleLine("Income", ns.signedMoneyText(row.gained), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("Spending", ns.signedMoneyText(row.spent), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("Net", ns.signedMoneyText(row.net), 1, 0.82, 0, 1, 1, 1)
  local explanation = CATEGORY_EXPLANATION[row.category]
  if explanation then
    GameTooltip:AddLine(explanation, 1, 1, 1, true)
  end
  GameTooltip:Show()
end

-- One cell per column across a row at `y` below the pane's top.
local function newRow(y)
  local frame = CreateFrame("Frame", nil, pane)
  frame:SetPoint("TOPLEFT", 0, y)
  frame:SetPoint("TOPRIGHT", 0, y)
  frame:SetHeight(ROW_HEIGHT)
  -- Hover only, so that the window can still be dragged by it.
  frame:SetMouseMotionEnabled(true)
  frame:SetMouseClickEnabled(false)
  frame:SetScript("OnEnter", showTooltip)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  local row = ListView.cells(frame, COLUMNS)
  row.frame = frame
  return row
end

-- Shows a summary row, its texts in the tone named and a loss as one.
local function fillRow(cells, row, tone)
  cells.frame.shown = row
  ListView.fill(cells, COLUMNS, row)
  for _, cell in ipairs(cells) do
    cell:SetTone(tone)
  end
  if row.net < 0 then
    cells[NET_COLUMN]:SetTone("worse")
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
  periodRow:SetChoice(period)
  scopeRow:SetChoice(scope)
  countingSince:SetText(countingSinceText())
  local summary = ns.ledger:summary(filter())
  ListView.compare(COLUMNS, summary.categories)
  for index, row in ipairs(summary.categories) do
    row.label = CATEGORY_TEXT[row.category]
    fillRow(categoryRows[index], row, (row.gained == 0 and row.spent == 0) and "dim" or "value")
  end
  fillRow(totalRow, { label = "Total", gained = summary.gained, spent = summary.spent, net = summary.net }, "title")
end

local function build()
  periodRow = ns.choiceRow(pane, PERIODS, BUTTON_HEIGHT, function(id)
    period = id
    rebuild()
  end)
  periodRow:SetPoint("TOPLEFT")
  scopeRow = ns.choiceRow(pane, SCOPES, BUTTON_HEIGHT, function(id)
    scope = id
    rebuild()
  end)
  scopeRow:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - BUTTON_GAP)

  local y = -2 * BUTTON_HEIGHT - BUTTON_GAP - SECTION_GAP
  countingSince = ns.text(pane, "dim")
  countingSince:SetPoint("TOPLEFT", 0, y)
  y = y - ROW_HEIGHT
  ListView.headings(pane, COLUMNS, y)
  y = y - HEADING_HEIGHT

  categoryRows = {}
  for index = 1, #ns.Ledger.CATEGORIES do
    categoryRows[index] = newRow(y - (index - 1) * ROW_HEIGHT)
  end
  y = y - #ns.Ledger.CATEGORIES * ROW_HEIGHT

  totalRow = newRow(y)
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
