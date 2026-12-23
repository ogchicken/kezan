-- In-game layer: the Dungeons section of the main window (#82). It compares
-- dungeons by what a run of each brings: tracker:dungeonStats(), the runs
-- of the history and the current sessions, one row per dungeon and
-- difficulty in a table its headings sort (UI/SortableTable.lua), for this
-- character or all, as the Zones section's.
--
-- Medians are of the last 10 complete runs and need 3 (Core/Runs.lua);
-- until then the row has "—", and Runs says how many of its runs are
-- complete. Net GPH is the median net over the median full cycle, from
-- one entry to the next run's.
--
-- Clicking a row opens the dungeon (tracker:dungeonDetail): its figures over
-- two tables, its runs, newest first, and its bosses with about what each
-- gave. Clicking a run opens its session, unless that is set aside, as no
-- view shows one; Back returns to the list. Like
-- the Mobs section's, the scope and the order are not saved.
--
-- The table is rebuilt whenever the pane is shown and, through
-- ns.refreshZones, whenever anything becomes of a session or its runs, as
-- the player going in or out. While a session not stopped has a run, it
-- follows what is counted too, as loot and a repair go to the last run for
-- a while after the player left (Game/Changes.lua). It values every run, so
-- nothing else rebuilds it.

local _, ns = ...

local ListView = ns.ListView
local SCOPE_BUTTON_WIDTH = 120
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8
local LINE_HEIGHT = 16

-- A row's dungeon, with its difficulty when the table has it at more than
-- one.
local function rowName(row)
  local name = ns.dungeonName(row)
  local difficulty = row.severalDifficulties and ns.difficultyName(row.difficultyID)
  return difficulty and ("%s (%s)"):format(name, difficulty) or name
end

local function timeText(seconds)
  return seconds and ns.runTimeText(seconds) or "—"
end

-- They take 536 of the 536 pixels beside the scroll bar.
local COLUMNS = {
  {
    heading = "Dungeon", width = 110, justify = "LEFT", ascendingFirst = true,
    text = rowName, sortValue = rowName,
  },
  {
    heading = "Runs", width = 48, justify = "RIGHT",
    text = function(row) return ("%d of %d"):format(row.complete, row.runs) end,
    sortValue = function(row) return row.runs end,
  },
  {
    heading = "Median net", width = 76, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.medianNet) end,
    sortValue = function(row) return row.medianNet end,
  },
  {
    heading = "Median time", width = 74, justify = "RIGHT", ascendingFirst = true,
    text = function(row) return timeText(row.medianTime) end,
    sortValue = function(row) return row.medianTime end,
  },
  {
    heading = "With resets", width = 72, justify = "RIGHT", ascendingFirst = true,
    text = function(row) return timeText(row.medianCycle) end,
    sortValue = function(row) return row.medianCycle end,
  },
  {
    heading = "Net GPH", width = 64, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.netGph) end,
    sortValue = function(row) return row.netGph end,
  },
  {
    heading = "Best run", width = 68, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.best and row.best.net) end,
    sortValue = function(row) return row.best and row.best.net end,
  },
}
local MEDIAN_NET_COLUMN = 3

-- A dungeon's runs. They take 502 of the 536 pixels.
local RUN_COLUMNS = {
  {
    heading = "Entered", width = 86, justify = "LEFT",
    text = function(run) return ns.shortTimestampText(run.enteredAt) .. (run.partial and " *" or "") end,
    sortValue = function(run) return run.enteredAt end,
  },
  {
    heading = "Character", width = 90, justify = "LEFT", ascendingFirst = true,
    text = function(run) return ns.characterText(run.character) end,
    sortValue = function(run) return ns.characterText(run.character) end,
  },
  {
    heading = "Time", width = 52, justify = "RIGHT",
    text = function(run) return ns.runTimeText(run.activeTime) end,
    sortValue = function(run) return run.activeTime end,
  },
  {
    heading = "Loot", width = 72, justify = "RIGHT",
    text = function(run) return ns.shortMoneyText(run.loot) end,
    sortValue = function(run) return run.loot end,
  },
  {
    heading = "Costs", width = 62, justify = "RIGHT",
    text = function(run) return ns.shortMoneyText(run.costs) end,
    sortValue = function(run) return run.costs end,
  },
  {
    heading = "Net", width = 72, justify = "RIGHT",
    text = function(run) return ns.shortMoneyText(run.net) end,
    sortValue = function(run) return run.net end,
  },
  {
    heading = "Bosses", width = 44, justify = "RIGHT",
    text = function(run) return tostring(#run.bosses) end,
    sortValue = function(run) return #run.bosses end,
  },
}
local ENTERED_COLUMN = 1

-- How often the time of a run going on is read again.
local RUN_TIME_SECONDS = 5

-- Its bosses. They take 436 of the 536 pixels.
local BOSS_COLUMNS = {
  {
    heading = "Boss", width = 180, justify = "LEFT", ascendingFirst = true,
    text = function(boss) return boss.name or "Unknown boss" end,
    sortValue = function(boss) return boss.name or "Unknown boss" end,
  },
  {
    heading = "Kills", width = 44, justify = "RIGHT",
    text = function(boss) return tostring(boss.kills) end,
    sortValue = function(boss) return boss.kills end,
  },
  {
    heading = "About a kill", width = 82, justify = "RIGHT",
    text = function(boss) return ns.shortMoneyText(boss.valuePerKill) end,
    sortValue = function(boss) return boss.valuePerKill end,
  },
  {
    heading = "In all", width = 72, justify = "RIGHT",
    text = function(boss) return ns.shortMoneyText(boss.value) end,
    sortValue = function(boss) return boss.value end,
  },
  {
    heading = "Reals", width = 42, justify = "RIGHT",
    text = function(boss) return tostring(boss.reals) end,
    sortValue = function(boss) return boss.reals end,
  },
}
local PER_KILL_COLUMN = 3

local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No dungeon runs on this character yet. A run counts while a session runs.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No dungeon runs yet. A run counts while a session runs.",
  },
}

-- The drill-down's tables, in button order.
local TABLES = {
  { id = "runs", label = "Runs" },
  { id = "bosses", label = "Bosses" },
}

local pane -- the section's pane, built with the main window
local listView, dungeonTable
local scopeButtons = {}
local scope = "all"

-- The drill-down: its frame, title, figures and per table of TABLES its
-- frame, SortableTable and button, by id.
local drillDown = { tables = {}, buttons = {} }
local shownTable = "runs"
local shownDungeon -- { key, name, character, scopeLabel } while it is open
local sinceRefresh = 0 -- seconds since the drill-down was last filled

local function chosenScope()
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      return entry
    end
  end
end

local function showList()
  ns.clearTrail()
  shownDungeon = nil
  drillDown.frame:Hide()
  listView:Show()
end

local function showTable()
  for _, entry in ipairs(TABLES) do
    drillDown.tables[entry.id].frame:SetShown(entry.id == shownTable)
    drillDown.buttons[entry.id]:SetSelected(entry.id == shownTable)
  end
end

-- Fills the drill-down from the tracker, or goes back to the list when
-- the dungeon has no run left, as after its sessions were deleted.
local function fillDrillDown(retainScroll)
  sinceRefresh = 0
  local entry = ns.tracker:dungeonDetail(shownDungeon.key, shownDungeon.character)
  if not entry then
    showList()
    return
  end
  drillDown.title:SetText(("%s · %s"):format(shownDungeon.name, shownDungeon.scopeLabel))
  drillDown.figures:SetText(ns.runStatsText(entry))
  local runs, bosses = drillDown.tables.runs.table, drillDown.tables.bosses.table
  runs:setRows(entry.runList, retainScroll)
  bosses:setRows(entry.bosses, retainScroll)
  bosses.emptyText:SetShown(#entry.bosses == 0)
  showTable()
end

local function openDungeon(row)
  ns.clearTrail()
  local chosen = chosenScope()
  shownDungeon = {
    key = row.key, name = rowName(row), character = chosen.character(), scopeLabel = chosen.label,
  }
  shownTable = "runs"
  listView:Hide()
  drillDown.frame:Show()
  fillDrillDown(false)
end

-- Marks the rows of a dungeon run at more than one difficulty, so that
-- each says its own.
local function markDifficulties(rows)
  local count = {}
  for _, row in ipairs(rows) do
    count[row.instanceID] = (count[row.instanceID] or 0) + 1
  end
  for _, row in ipairs(rows) do
    row.severalDifficulties = count[row.instanceID] > 1
  end
end

local function rebuild(retainScroll)
  if shownDungeon then
    fillDrillDown(retainScroll)
  end
  local chosen = chosenScope()
  local rows = ns.tracker:dungeonStats(chosen.character())
  markDifficulties(rows)
  dungeonTable:setRows(rows, retainScroll)
  dungeonTable.emptyText:SetText(chosen.empty)
  dungeonTable.emptyText:SetShown(#rows == 0)
  for id, button in pairs(scopeButtons) do
    button:SetSelected(id == scope)
  end
end

-- Whether a click on a run opens the session it is in.
local function canOpen(run)
  return run.sessionKey ~= nil or (run.character == ns.tracker.character and not run.isAside)
end

-- Opens the session a run is in: a stopped one in the History section, the
-- character's current one where it is by now.
local function openRun(run)
  if run.sessionKey then
    local detail, reason = ns.tracker:sessionDetail(run.sessionKey)
    if detail then
      ns.openSessionDetail(detail, "dungeons")
    else
      ns.print(reason)
      rebuild(true)
    end
  elseif canOpen(run) then
    ns.openOwnSession(run.sessionId)
  end
end

-- A row initializer: each cell's text, `onEnter`(tooltip, element) for its
-- tooltip and, when given, `onClick`(element). opens(element), optional,
-- is whether that opens anything: only then the row lights up.
local function rowInit(columns, onEnter, onClick, opens)
  return function(row, element)
    if not row.cells then
      row.cells = ListView.cells(row, columns, "GameFontHighlightSmall")
      row.highlight = ns.addRowHighlight(row)
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        onEnter(GameTooltip, self.element)
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", function()
        GameTooltip:Hide()
      end)
      if onClick then
        row:SetScript("OnClick", function(self)
          onClick(self.element)
        end)
      end
    end
    row.element = element
    row.highlight:SetShown(not opens or opens(element))
    for index, column in ipairs(columns) do
      row.cells[index]:SetText(column.text(element))
    end
  end
end

local function dungeonTooltip(tooltip, row)
  tooltip:SetText(rowName(row))
  tooltip:AddLine(ns.runStatsText(row), 1, 1, 1, true)
  if row.best then
    tooltip:AddLine(("Best run: %s net, %s."):format(ns.signedMoneyText(row.best.net),
      ns.timestampText(row.best.enteredAt)), 1, 1, 1, true)
  end
  ns.addMedianLines(tooltip)
  tooltip:AddLine("Wings the game counts as one dungeon, such as Scarlet Monastery's, count together.",
    0.6, 0.6, 0.6, true)
  tooltip:AddLine("Click for its runs and bosses.", 0.6, 0.6, 0.6)
end

local function runTooltip(tooltip, run)
  tooltip:SetText(("%s · %s"):format(ns.dungeonName(run), ns.timestampText(run.enteredAt)))
  ns.addRunLines(tooltip, run)
  if canOpen(run) then
    tooltip:AddLine("Click for its session.", 0.6, 0.6, 0.6)
  elseif run.character == ns.tracker.character then
    tooltip:AddLine("Its session is set aside: /kz back returns to it.", 0.6, 0.6, 0.6, true)
  end
end

local function bossTooltip(tooltip, boss)
  tooltip:SetText(boss.name or "Unknown boss")
  tooltip:AddLine(("About %s a kill over %s."):format(ns.signedMoneyText(boss.valuePerKill),
    ns.countText(boss.kills, "kill")), 1, 1, 1, true)
  tooltip:AddLine("A boss's value is what came in the two minutes after its kill, at its sessions' item values.",
    0.6, 0.6, 0.6, true)
end

local function buildDrillDown()
  local frame = CreateFrame("Frame", nil, pane)
  frame:SetAllPoints()
  frame:Hide()
  drillDown.frame = frame

  local back = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  back:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetText("Back")
  back:SetScript("OnClick", showList)
  back:SetPoint("TOPLEFT")

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)
  title:SetWidth(ns.MAIN_WINDOW_PANE_WIDTH - BUTTON_WIDTH - SECTION_GAP)
  title:SetJustifyH("LEFT")
  title:SetWordWrap(false)
  drillDown.title = title

  local y = -BUTTON_HEIGHT - SECTION_GAP
  local figures = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  figures:SetPoint("TOPLEFT", 0, y)
  figures:SetWidth(ns.MAIN_WINDOW_PANE_WIDTH)
  figures:SetJustifyH("LEFT")
  figures:SetWordWrap(false)
  drillDown.figures = figures

  y = y - LINE_HEIGHT - SECTION_GAP
  for index, entry in ipairs(TABLES) do
    local button = ns.choiceButton(frame, entry.label, BUTTON_WIDTH, BUTTON_HEIGHT, function()
      shownTable = entry.id
      showTable()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (BUTTON_WIDTH + BUTTON_GAP), y)
    drillDown.buttons[entry.id] = button
    local tableFrame = CreateFrame("Frame", nil, frame)
    tableFrame:SetPoint("TOPLEFT", 0, y - BUTTON_HEIGHT - BUTTON_GAP)
    tableFrame:SetPoint("BOTTOMRIGHT")
    drillDown.tables[entry.id] = { frame = tableFrame }
  end
  local tables = drillDown.tables
  tables.runs.table = ns.SortableTable.new(tables.runs.frame, RUN_COLUMNS, 0,
    rowInit(RUN_COLUMNS, runTooltip, openRun, canOpen), ENTERED_COLUMN, true)
  tables.bosses.table = ns.SortableTable.new(tables.bosses.frame, BOSS_COLUMNS, 0,
    rowInit(BOSS_COLUMNS, bossTooltip), PER_KILL_COLUMN, true)
  tables.bosses.table.emptyText:SetText("No boss killed in these runs.")
end

local function build()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(listView, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuild()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + BUTTON_GAP), 0)
    scopeButtons[entry.id] = button
  end
  dungeonTable = ns.SortableTable.new(listView, COLUMNS, -BUTTON_HEIGHT - SECTION_GAP,
    rowInit(COLUMNS, dungeonTooltip, openDungeon), MEDIAN_NET_COLUMN, true)
  buildDrillDown()
end

local function refreshDungeons()
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

hooksecurefunc(ns, "refreshZones", refreshDungeons)

local function hasRun(session)
  return session ~= nil and #(session.runs or {}) > 0
end

ns.onChange(function(changes)
  if changes.farm and (hasRun(ns.tracker:currentSession()) or hasRun(ns.tracker:sessionAside())) then
    refreshDungeons()
  end
end)

ns.addMainWindowSection("dungeons", "Dungeons", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild()
  end)
  -- The time of a run going on moves with no change to follow. OnUpdate runs
  -- only while the pane is shown.
  pane:SetScript("OnUpdate", function(_, elapsed)
    sinceRefresh = sinceRefresh + elapsed
    if sinceRefresh >= RUN_TIME_SECONDS then
      sinceRefresh = 0
      if shownDungeon and shownTable == "runs" and hasRun(ns.tracker:runningSession()) then
        fillDrillDown(true)
      end
    end
  end)
end)
