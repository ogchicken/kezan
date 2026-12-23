-- In-game layer: personal records (#78; Core/Records.lua). It fills the
-- Records section of the main window and says, when a session stops,
-- which records it beat.
--
-- The section lists tracker:records(), in one ScrollBox list view, under
-- a heading row per group: Overall (best GPH, best net GPH, most kills,
-- biggest top drop, longest session), Zones (each start zone's best GPH
-- and best net GPH), Mobs (the best value per kill of the mobs killed
-- most) and Goals reached. A record's row shows its value, the day and
-- start zone of the session that set it; a goal's row reads as one line,
-- "Epic riding reached in 11 days, 23h farmed", with the day it was
-- reached. A row of choice buttons above the table, This character and
-- All characters, as the Zones section's, picks whose records it shows;
-- the choice is not saved. Hovering a row shows the record in full and
-- whose it is; clicking a session's record opens that session's detail in
-- the History section, and Back there returns here. Money cells drop their
-- smaller coins (ns.shortMoneyText), in full in the row's tooltip.
--
-- The table is rebuilt whenever the pane is shown (the section selected
-- or the window opened) and, while it is on screen, when a session stops
-- or is deleted or anything else becomes of one, when a gold goal is
-- reached and when a mob's name is learned (Game/Changes.lua). It reads nothing but the tracker's calls.
--
-- For other modules:
--   ns.printRecordsBeaten(key) prints a line for each record the stopped
--     session with this key beat, at most three, such as "New record: best
--     net GPH in Felwood, 74g/h (was 61g/h)"; nothing when it beat none.
--     UI/Commands.lua calls it at stop, and UI/Raid.lua when a raid restarts
--     the session.

local _, ns = ...

local Records = ns.Records
local HEADING_HEIGHT = ns.ListView.HEADING_HEIGHT
local COLUMN_GAP = ns.ListView.COLUMN_GAP
local SCOPE_BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8
-- A record's label is indented under its group's heading.
local INDENT = "   "

-- The group headings' colour, the game's normal (gold) text, as the
-- Raids section's weeks.
local HEADING_COLOR = { r = 1, g = 0.82, b = 0 }

-- The groups, in the order Records.list gives them, with their headings.
local GROUP_HEADINGS = {
  overall = "Overall",
  zones = "Zones",
  mobs = "Mobs",
  goals = "Goals reached",
}

-- Money as a cell reads it, a loss with its sign.
local function cellMoney(copper)
  return ns.shortMoneyText(copper)
end

-- The columns, left to right, as UI/ListView.lua's, reading a record or a
-- group's heading row (`heading`). The Record column is the widest, for
-- labels such as "Best net GPH in Eastern Plaguelands"; all fit the
-- pane's 536 pixels beside the scroll bar.
local COLUMNS = {
  {
    heading = "Record", width = 210, justify = "LEFT",
    text = function(row)
      if row.heading then
        return row.heading
      elseif row.kind == Records.GOAL then
        return INDENT .. Records.goalText(row)
      end
      return INDENT .. Records.label(row, ns.mobName)
    end,
  },
  {
    heading = "Value", width = 90, justify = "RIGHT",
    text = function(row)
      if row.heading or row.kind == Records.GOAL then
        return ""
      end
      return Records.valueText(row, cellMoney)
    end,
  },
  {
    heading = "Date", width = 84, justify = "LEFT",
    text = function(row)
      if row.heading then
        return ""
      end
      -- As the History list's Started column, so that a record's session
      -- is easy to find there.
      return ns.shortTimestampText(row.kind == Records.GOAL and row.reachedAt or row.startedAt)
    end,
  },
  {
    heading = "Zone", width = 120, justify = "LEFT",
    text = function(row)
      if row.heading or row.kind == Records.GOAL then
        return ""
      end
      return ns.startZoneText(row.startZone)
    end,
  },
}
local RECORD_COLUMN, VALUE_COLUMN = 1, 2

local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No records on this character yet. A session of 15 minutes or more sets the first ones.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No records yet. A session of 15 minutes or more sets the first ones.",
  },
}

local pane -- the section's pane, built with the main window
local scrollBox, noRecords
local scopeButtons = {}
local scope = "all"

local function chosenScope()
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      return entry
    end
  end
end

-- The records as one list, each group's heading before its first record.
local function rows()
  local list, group = {}, nil
  for _, record in ipairs(ns.tracker:records(chosenScope().character())) do
    if record.group ~= group then
      group = record.group
      table.insert(list, { heading = GROUP_HEADINGS[group] or group })
    end
    table.insert(list, record)
  end
  return list
end

-- Rebuilds the table. `retainScroll` keeps the scroll position, for a
-- refresh of the same view; a new scope starts at the top.
local function rebuild(retainScroll)
  local list = rows()
  scrollBox:SetDataProvider(CreateDataProvider(list), retainScroll and ScrollBoxConstants.RetainScrollPosition)
  noRecords:SetText(chosenScope().empty)
  noRecords:SetShown(#list == 0)
  for id, button in pairs(scopeButtons) do
    button:SetSelected(id == scope)
  end
end

-- Whose a record is: a character's name, or "All characters" for a goal
-- of every character's gold.
local function whoseText(record)
  if record.character == nil then
    return "All characters"
  end
  return ns.characterText(record.character)
end

local function showTooltip(owner)
  local row = owner.entry
  if row.heading then
    return
  end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if row.kind == Records.GOAL then
    GameTooltip:SetText(row.name or "Gold goal")
    GameTooltip:AddLine(("%s, %s"):format(whoseText(row), GetMoneyString(row.target or 0)), 1, 1, 1)
    GameTooltip:AddLine(Records.goalText(row) .. ".", 1, 1, 1, true)
    GameTooltip:AddLine(("Added %s, reached %s."):format(ns.timestampText(row.addedAt),
      ns.timestampText(row.reachedAt)), 1, 1, 1, true)
    GameTooltip:AddLine("Farmed: the active time of the sessions started meanwhile, raid nights left out.",
      0.6, 0.6, 0.6, true)
    GameTooltip:Show()
    return
  end
  GameTooltip:SetText(Records.label(row, ns.mobName))
  GameTooltip:AddLine(Records.valueText(row, ns.signedMoneyText), 1, 1, 1)
  if row.kind == Records.TOP_DROP then
    GameTooltip:AddLine(row.link, 1, 1, 1)
  elseif row.kind == Records.MOB then
    GameTooltip:AddLine(("%d kills in that session, %d over your sessions of 15 minutes or more."):format(
      row.kills, row.totalKills), 1, 1, 1, true)
  end
  GameTooltip:AddLine(("%s, %s, %s"):format(ns.characterText(row.character), ns.startZoneText(row.startZone),
    ns.timestampText(row.startedAt)), 1, 1, 1, true)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Click for the session's detail.", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- Opens a record's session detail in the History section; a session
-- deleted since the table was built is gone from it, so the table is
-- rebuilt.
local function openRecord(row)
  local detail, reason = ns.tracker:sessionDetail(row.key)
  if not detail then
    ns.print(reason)
    rebuild(true)
    return
  end
  ns.openSessionDetail(detail, "records")
end

-- Fills a table row from a record or a heading. The ScrollBox recycles
-- row frames, so a frame gets its cells and handlers the first time it is
-- used. A goal's line spans the Record and Value columns.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    row.highlight = ns.addRowHighlight(row)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
      if self.entry.key then
        openRecord(self.entry)
      end
    end)
  end
  row.entry = entry
  -- Only a session's record opens anything: a heading or a goal's row
  -- shows no highlight under the mouse.
  row.highlight:SetShown(entry.key ~= nil)
  local recordWidth = COLUMNS[RECORD_COLUMN].width
  if entry.kind == Records.GOAL then
    recordWidth = recordWidth + COLUMN_GAP + COLUMNS[VALUE_COLUMN].width
  end
  row.cells[RECORD_COLUMN]:SetWidth(recordWidth)
  for index, column in ipairs(COLUMNS) do
    local cell = row.cells[index]
    cell:SetText(column.text(entry))
    if entry.heading then
      cell:SetTextColor(HEADING_COLOR.r, HEADING_COLOR.g, HEADING_COLOR.b)
    else
      cell:SetTextColor(1, 1, 1)
    end
  end
end

local function build()
  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(pane, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuild()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + BUTTON_GAP), 0)
    scopeButtons[entry.id] = button
  end

  local y = -BUTTON_HEIGHT - SECTION_GAP
  ns.ListView.headings(pane, COLUMNS, y)
  scrollBox = ns.ListView.scrollList(pane, y - HEADING_HEIGHT, initRow)
  noRecords = ns.ListView.emptyText(pane, "")
  noRecords:SetPoint("TOPLEFT", 0, y - HEADING_HEIGHT - 4)
end

-- Whether a record's new value and its old one read apart in moneyText.
local function readApart(record, moneyText)
  return Records.valueText(record, moneyText) ~= Records.valueText(record, moneyText, record.previous)
end

-- Each record the stopped session with this key beat, a line each, its
-- money short, or in full where short it would read the same, so that
-- 120g 10s beaten by 120g 90s doesn't read as 120g against 120g; a record
-- whose old and new values still read the same, such as a longest
-- session longer by seconds, says nothing.
function ns.printRecordsBeaten(key)
  for _, record in ipairs(ns.tracker:recordsBeaten(key)) do
    local moneyText = ns.shortMoneyText
    if not readApart(record, moneyText) then
      moneyText = ns.signedMoneyText
    end
    if readApart(record, moneyText) then
      ns.print(Records.beatenText(record, moneyText, ns.mobName))
    end
  end
end

ns.onChange(function(changes)
  if (changes.sessions or changes.goals or changes.names) and pane and pane:IsVisible() then
    rebuild(true)
  end
end)

ns.addMainWindowSection("records", "Records", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild()
  end)
end)
