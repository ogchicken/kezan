-- In-game layer: dungeon runs as the player sees them (#82, Core/Runs.lua):
-- - in every session detail with runs (UI/SessionDetail.lua): a line per
--   dungeon above the tabs, with its complete runs and their medians, and
--   a Runs tab, each run's time, loot, costs, net and bosses, newest first,
--   then what fell between runs. Clicking a run joins it to the one before
--   or splits it at one of its entries, which changes no figure of the
--   session;
-- - /kz run new, which says a run is a new one when Kezan missed a reset;
-- - the GPH frame's row on the copies of a dungeon entered this hour,
--   "ZF this hour 4 of 5" (UI/Frame.lua). It says how many were entered,
--   never how many are left, as Blizzard hasn't said how it counts.
--
-- For other modules:
--   ns.dungeonName(run) is the name of a run's or a row's dungeon;
--     ns.difficultyName(difficultyID) its difficulty's, or nil.
--   ns.runTimeText(seconds) is a run's time: "11m 40s", "1h 05m".
--   ns.runStatsText(stats) is a dungeon's figures (Runs.stats) as one line.
--   ns.addRunLines(tooltip, run) adds a run's figures to a tooltip.
--   ns.addMedianLines(tooltip) says there what the medians are of.
--   ns.dungeonHourLabel(), ns.dungeonHourText() and
--     ns.addDungeonHourLines(tooltip) are the frame row's.

local _, ns = ...

local Runs = ns.Runs

local LINE_HEIGHT = 16
local LABEL_WIDTH = 110
-- The dungeons the block above the tabs has a line for.
local MAX_LINES = 3

-- The names players use for the dungeons whose own is too long for the
-- frame, by instance ID. Any other dungeon has its name in full.
local SHORT_NAMES = {
  [33] = "SFK", [43] = "WC", [47] = "RFK", [48] = "BFD", [109] = "ST", [129] = "RFD", [189] = "SM", [209] = "ZF",
  [229] = "BRS", [230] = "BRD", [389] = "RFC",
}

local PARTIAL_TEXT = {
  started = "The session started inside, or after the player had been in.",
  resumed = "The session was resumed inside.",
  paused = "The session was paused inside.",
  logout = "You logged out inside.",
  boss = "A boss died twice in it, so it may be two runs.",
}

local ENDED_TEXT = {
  reset = "Ended by a reset.",
  missed = "Split here: a boss it had killed died again, so a reset was missed.",
  split = "Split by hand.",
  stopped = "The session stopped inside.",
}

function ns.dungeonName(run)
  return run.name or ("Dungeon %d"):format(run.instanceID)
end

function ns.difficultyName(difficultyID)
  if not difficultyID or not GetDifficultyInfo then
    return nil
  end
  local name = GetDifficultyInfo(difficultyID)
  if ns.isSecret(name) or name == "" then
    return nil
  end
  return name
end

function ns.runTimeText(seconds)
  return ns.SessionText.runTime(seconds)
end

function ns.runStatsText(stats)
  local parts = { ("%d of %d complete"):format(stats.complete, stats.runs) }
  if not stats.medianNet then
    table.insert(parts, ("medians need %d"):format(Runs.MIN_RUNS))
    return table.concat(parts, " · ")
  end
  table.insert(parts, ("median %s net in %s"):format(ns.shortMoneyText(stats.medianNet),
    ns.runTimeText(stats.medianTime)))
  if stats.medianCycle then
    table.insert(parts, ("%s with resets"):format(ns.runTimeText(stats.medianCycle)))
    table.insert(parts, ("%s/h"):format(ns.wholeMoneyText(stats.netGph)))
  end
  return table.concat(parts, " · ")
end

function ns.addMedianLines(tooltip)
  tooltip:AddLine(("Medians are of the last %d complete runs, and need %d. Complete: the session saw the whole"
    .. " run."):format(Runs.SAMPLE, Runs.MIN_RUNS), 0.6, 0.6, 0.6, true)
  tooltip:AddLine(("With resets: from one entry to the next run's, once %d runs had another after them. The net gold"
    .. " an hour is over that time."):format(Runs.MIN_CYCLES), 0.6, 0.6, 0.6, true)
  -- The one case a player farming run after run would miss it in.
  if ns.tracker:dungeonAside() then
    tooltip:AddLine(("A dungeon has its own session, as you set, so a run followed by more than %d minutes outside"
      .. " has none."):format(Runs.ASIDE_SECONDS / 60), 0.6, 0.6, 0.6, true)
  end
end

function ns.addRunLines(tooltip, run)
  local function line(label, text)
    tooltip:AddDoubleLine(label, text, 1, 0.82, 0, 1, 1, 1)
  end
  line("Coin", GetMoneyString(run.coin))
  line("Items", GetMoneyString(run.itemValue))
  if run.reals ~= 0 then
    line("Reals", ("%d, about %s"):format(run.reals, ns.signedMoneyText(run.realsValue)))
  end
  if run.spent > 0 then
    line("Spent inside", GetMoneyString(run.spent))
  end
  if run.consumedValue > 0 then
    line("Consumables used", GetMoneyString(run.consumedValue))
  end
  if run.repairShare > 0 then
    line("Share of the repairs between runs", GetMoneyString(run.repairShare))
  end
  line("Net", ns.signedMoneyText(run.net))
  line("Deaths", tostring(run.deaths))
  if run.cycle then
    line("Until the next run", ns.runTimeText(run.cycle))
  end
  if #run.bosses > 0 then
    tooltip:AddLine(" ")
    for _, boss in ipairs(run.bosses) do
      line(boss.name or "Unknown boss", "about " .. ns.signedMoneyText(boss.value))
    end
    tooltip:AddLine("A boss's value is what came in the two minutes after its kill.", 0.6, 0.6, 0.6, true)
  end
  local note = ENDED_TEXT[run.ended]
  if run.running then
    note = "Still going on."
  end
  if note then
    tooltip:AddLine(note, 0.6, 0.6, 0.6, true)
  end
  if run.partial then
    tooltip:AddLine(("Partial, so left out of the medians. %s"):format(PARTIAL_TEXT[run.partial] or ""),
      1, 0.6, 0.2, true)
  end
end

-- The session detail's lines above the tabs.

-- What the block says, { label, text } a line, at most MAX_LINES: the
-- dungeons with most runs, and how many more there are.
local function blockLines(dungeons)
  local ordered = {}
  for index, stats in ipairs(dungeons) do
    ordered[index] = { stats = stats, place = index }
  end
  table.sort(ordered, function(a, b)
    if a.stats.runs ~= b.stats.runs then
      return a.stats.runs > b.stats.runs
    end
    return a.place < b.place
  end)
  local shown = #ordered > MAX_LINES and MAX_LINES - 1 or #ordered
  local lines = {}
  for index = 1, shown do
    local stats = ordered[index].stats
    table.insert(lines, { label = ns.dungeonName(stats), text = ns.runStatsText(stats) })
  end
  if #ordered > shown then
    table.insert(lines, { label = "", text = ("and %d more dungeons"):format(#ordered - shown) })
  end
  return lines
end

ns.addSessionDetailBlock({
  id = "runs",
  build = function(frame)
    frame.lines = {}
    for index = 1, MAX_LINES do
      local y = -(index - 1) * LINE_HEIGHT
      local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      label:SetPoint("TOPLEFT", 0, y)
      label:SetWidth(LABEL_WIDTH - 4)
      label:SetJustifyH("LEFT")
      label:SetWordWrap(false)
      local value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      value:SetPoint("TOPLEFT", LABEL_WIDTH, y)
      value:SetWidth(ns.MAIN_WINDOW_PANE_WIDTH - LABEL_WIDTH)
      value:SetJustifyH("LEFT")
      value:SetWordWrap(false)
      frame.lines[index] = { label = label, value = value }
    end
    -- Hover only, so that the window can still be dragged by the lines.
    frame:SetMouseMotionEnabled(true)
    frame:SetMouseClickEnabled(false)
    frame:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
      GameTooltip:SetText("Dungeon runs")
      ns.addMedianLines(GameTooltip)
      GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end,
  fill = function(frame, detail)
    if not detail.runs then
      return 0
    end
    local lines = blockLines(detail.runs.dungeons)
    for index, shown in ipairs(frame.lines) do
      local line = lines[index]
      shown.label:SetText(line and line.label or "")
      shown.value:SetText(line and line.text or "")
    end
    return #lines * LINE_HEIGHT
  end,
})

-- The Runs tab. A row is { run, detail }, or { between, detail } for what
-- fell between runs. The columns take 530 of the 536 pixels beside the
-- scroll bar.
local COLUMNS = {
  {
    heading = "#", width = 28, justify = "RIGHT",
    text = function(row) return row.run and row.run.number .. (row.run.partial and "*" or "") or "" end,
  },
  {
    heading = "Dungeon", width = 128, justify = "LEFT",
    text = function(row) return row.run and ns.dungeonName(row.run) or "Between runs" end,
  },
  {
    heading = "Entered", width = 44, justify = "RIGHT",
    text = function(row) return row.run and date("%H:%M", row.run.enteredAt) or "" end,
  },
  {
    heading = "Time", width = 52, justify = "RIGHT",
    text = function(row) return ns.runTimeText((row.run or row.between).activeTime) end,
  },
  {
    heading = "Loot", width = 72, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText((row.run or row.between).loot) end,
  },
  {
    heading = "Costs", width = 62, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText((row.run or row.between).costs) end,
  },
  {
    heading = "Net", width = 72, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText((row.run or row.between).net) end,
  },
  {
    heading = "Bosses", width = 44, justify = "RIGHT",
    text = function(row) return row.run and tostring(#row.run.bosses) or "" end,
  },
}

local function showRunTooltip(owner)
  local row = owner.element
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if row.between then
    GameTooltip:SetText("Between runs")
    GameTooltip:AddLine("Everything the session counted outside its dungeon runs.", 1, 1, 1, true)
    if row.between.repairsShared > 0 then
      GameTooltip:AddLine(("The repairs paid there, %s, are shared out over the runs."):format(
        GetMoneyString(row.between.repairsShared)), 1, 1, 1, true)
    end
    if row.detail.runs.full then
      GameTooltip:AddLine(("A session keeps its first %d entries. Later ones count here."):format(Runs.MAX_RECORDS),
        1, 0.6, 0.2, true)
    end
  else
    GameTooltip:SetText(("Run %d: %s"):format(row.run.number, ns.dungeonName(row.run)))
    ns.addRunLines(GameTooltip, row.run)
    if row.run.canJoin or #row.run.parts > 1 then
      GameTooltip:AddLine("Click to join it to the run before, or to split it.", 0.6, 0.6, 0.6, true)
    end
  end
  GameTooltip:Show()
end

-- Joins or splits a run of the session `detail` shows, through the
-- tracker's method of that name, and shows the session again.
local function changeRuns(method, detail, index)
  local current = ns.tracker:currentSession()
  if detail.current and (not current or current.startedAt ~= detail.startedAt) then
    ns.print("That session is not there any more.")
    return
  end
  local ok, reason = ns.tracker[method](ns.tracker, detail.key, index)
  if not ok then
    ns.print(reason)
    return
  end
  if detail.current then
    ns.refreshSessionSection()
  else
    ns.openSessionDetail(ns.tracker:sessionDetail(detail.key))
  end
  ns.refreshDungeons()
end

local function openRunMenu(owner)
  local run, detail = owner.element.run, owner.element.detail
  if not run or not (run.canJoin or #run.parts > 1) then
    return
  end
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
    rootDescription:CreateTitle(("Run %d: %s"):format(run.number, ns.dungeonName(run)))
    if run.canJoin then
      rootDescription:CreateButton("Join to the run before", function()
        changeRuns("joinRun", detail, run.index)
      end)
    end
    for position = 2, #run.parts do
      local part = run.parts[position]
      rootDescription:CreateButton(("New run from the entry at %s"):format(date("%H:%M", part.enteredAt)), function()
        changeRuns("splitRun", detail, part.index)
      end)
    end
  end)
end

local function initRow(row, element)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", openRunMenu)
    row:SetScript("OnEnter", showRunTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.element = element
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(element))
  end
end

ns.addSessionDetailTab({
  id = "runs", label = "Runs", columns = COLUMNS, initRow = initRow,
  shown = function(detail) return detail.runs ~= nil end,
  empty = function() return "No dungeon runs in this session." end,
  elements = function(detail)
    local rows = {}
    if detail.runs then
      for index = #detail.runs.list, 1, -1 do
        table.insert(rows, { run = detail.runs.list[index], detail = detail })
      end
      table.insert(rows, { between = detail.runs.between, detail = detail })
    end
    return rows
  end,
})

ns.addCommand("run", "count a new dungeon run when Kezan missed a reset, with /kz run new", function(rest)
  if rest:lower() ~= "new" then
    ns.print("/kz run new counts a new dungeon run: from your last entry while you are inside, from the next"
      .. " one while you are outside.")
    return
  end
  local did, reason = ns.tracker:startNewRun()
  if not did then
    ns.print(reason)
    return
  end
  ns.print(did == "split" and "A new run is counted from your last entry."
    or "The next dungeon you enter counts as a new run.")
  ns.refreshSessionSection()
  ns.refreshDungeons()
end)

-- The frame's row (UI/Frame.lua), from tracker:dungeonHour().

function ns.dungeonHourLabel()
  local status = ns.tracker and ns.tracker:dungeonHour()
  if not status or not status.instanceID then
    return "Dungeons this hour"
  end
  return (SHORT_NAMES[status.instanceID] or ns.dungeonName(status)) .. " this hour"
end

function ns.dungeonHourText()
  local status = ns.tracker and ns.tracker:dungeonHour()
  if not status then
    return ""
  elseif status.refusedAt then
    return "refused " .. date("%H:%M", status.refusedAt)
  elseif status.count > ns.DungeonHour.LIMIT then
    return ("%d, limit %d"):format(status.count, ns.DungeonHour.LIMIT)
  end
  return ("%d of %d"):format(status.count, ns.DungeonHour.LIMIT)
end

function ns.addDungeonHourLines(tooltip)
  local status = ns.tracker and ns.tracker:dungeonHour()
  if not status then
    return
  end
  if status.instanceID then
    tooltip:AddLine(("%s: this character entered %s in the last 60 minutes."):format(ns.dungeonName(status),
      ns.countText(status.count, "copy", "copies")), 1, 1, 1, true)
    if status.oldestAt then
      tooltip:AddLine(("The first of them at %s."):format(date("%H:%M", status.oldestAt)), 1, 1, 1, true)
    end
  end
  if status.refusedAt then
    tooltip:AddLine(("The game refused an entry at %s: too many dungeons entered."):format(
      date("%H:%M", status.refusedAt)), 1, 0.6, 0.2, true)
  end
  tooltip:AddLine(("Blizzard's limit is %d times an hour for each dungeon. It hasn't said whether your other"
    .. " characters count, or when the hour starts."):format(ns.DungeonHour.LIMIT), 0.6, 0.6, 0.6, true)
end
