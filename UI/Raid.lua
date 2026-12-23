-- In-game layer: raid nights (#49). It passes the tracker what a raid
-- night records (Core/Raid.lua), and shows it in every session detail:
-- - boss pulls, from ENCOUNTER_START and ENCOUNTER_END, and the player's
--   deaths, from PLAYER_DEAD. Blizzard's generated API documentation for
--   the Forever build (1.60.1.71346) gives the three events no secret
--   tag; a field that arrives secret all the same is passed as unknown;
-- - each loading screen's instance (PLAYER_ENTERING_WORLD and
--   IsInInstance), for auto-start: with the setting on, entering a raid
--   from outside starts a raid night when no session is current, and
--   leaving it pauses the raid night until the player goes back in
--   (tracker:instanceEntered, Raid.instanceEntered). A session that is
--   current is set aside for it (UI/SetAside.lua). It says what it did.
--
-- A session started inside a raid is a raid night, and so is one started
-- with /kz start raid (UI/Commands.lua). The player marks any session as a
-- raid night, or not, with /kz raid, the Raid night box of the session
-- detail (in the Session section and in the History section's detail),
-- and the frame's right-click menu (ns.openSessionMenu).
--
-- A raid night's detail has a line under the figures: its instance, its
-- pulls, kills, wipes and deaths, its cost per boss, and what it cost in
-- hours of the character's own farming (tracker:farmingRate). Two tabs
-- list its bosses and its pulls, each with its cost, and what fell
-- between pulls.
--
-- For other modules:
--   ns.raidInstance() is the name of the raid instance the player is in,
--     or nil outside a raid.
--   ns.nextWeeklyReset() is the next weekly reset, in seconds since the
--     epoch, or nil when the game doesn't say.
--   ns.openSessionMenu(owner) opens the menu that marks the current session
--     as a raid night, or not, and sets it aside or brings back the one set
--     aside, at `owner`.
--   ns.isRaidAutoStartOn() and ns.setRaidAutoStart(on), for the settings.

local _, ns = ...

local isSecret = ns.isSecret

local ROW_HEIGHT = 16
local CHECKBOX_SIZE = 22
local CHECKBOX_LABEL_WIDTH = 90
local SUMMARY_WIDTH = 440

-- A value from the game, or nil when it arrived secret.
local function readable(value)
  if isSecret(value) then
    return nil
  end
  return value
end

-- The instance the player is in, as IsInInstance() gives its type
-- ("raid", "party", "none" and so on), and its name from
-- GetInstanceInfo(); each nil when it can't be read.
local function instanceNow()
  local _, instanceType = IsInInstance()
  instanceType = readable(instanceType)
  local name
  if instanceType and instanceType ~= "none" then
    name = readable((GetInstanceInfo()))
    if name == "" then
      name = nil
    end
  end
  return instanceType, name
end

function ns.raidInstance()
  local instanceType, name = instanceNow()
  if instanceType == ns.Raid.RAID_INSTANCE then
    return name or ns.currentZone()
  end
  return nil
end

-- The next weekly reset, in seconds since the epoch, or nil when the game
-- doesn't say (C_DateAndTime.GetSecondsUntilWeeklyReset).
function ns.nextWeeklyReset()
  local dateAndTime = C_DateAndTime
  if not dateAndTime or type(dateAndTime.GetSecondsUntilWeeklyReset) ~= "function" then
    return nil
  end
  local ok, seconds = pcall(dateAndTime.GetSecondsUntilWeeklyReset)
  if not ok or isSecret(seconds) or type(seconds) ~= "number" then
    return nil
  end
  return time() + seconds
end

-- Pulls and deaths.
ns.on("ENCOUNTER_START", function(encounterID, encounterName, difficultyID, groupSize)
  if ns.tracker then
    ns.tracker:encounterStarted(readable(encounterID), readable(encounterName), readable(difficultyID),
      readable(groupSize))
  end
end)

-- success is 1 for a kill and 0 for a wipe.
ns.on("ENCOUNTER_END", function(encounterID, encounterName, difficultyID, groupSize, success)
  if not ns.tracker then
    return
  end
  success = readable(success)
  local killed
  if success == 1 or success == true then
    killed = true
  elseif success == 0 or success == false then
    killed = false
  end
  ns.tracker:encounterEnded(readable(encounterID), readable(encounterName), readable(difficultyID),
    readable(groupSize), killed)
end)

ns.on("PLAYER_DEAD", function()
  if ns.tracker then
    ns.tracker:died()
  end
end)

-- Auto-start. Game/Lifecycle.lua handles this event first, so a session found
-- after a login is already paused.
local AUTO_START_MESSAGES = {
  started = "Raid night started: you entered %s.",
  resumed = "Raid night resumed: you are back in %s.",
  restarted = "Raid night started: you entered %s. The last one is stopped and in the history.",
  paused = "Raid night paused: you left the raid. It resumes if you go back into the same raid within 12 hours,"
    .. " in the same raid week.",
  aside = "Raid night started: you entered %s.",
  swapped = "Raid night resumed: you are back in %s.",
}

-- What follows it on the session set aside, or nil: what to do when there
-- was no room for the current one too; and, once the player has left the
-- raid alive, how to go back to it.
local function asideText(did)
  local current, aside = ns.tracker:currentSession(), ns.tracker:sessionAside()
  if not aside then
    return nil
  end
  local name = ns.SetAside.name(aside)
  if did == "busy" then
    local text = "No raid night started: you have a %s, and your %s is set aside already. /kz stop keeps the first in"
      .. " the history, then /kz start starts a raid night; or /kz raid makes the first one the raid night."
    if current.state == "paused" then
      text = "No raid night started, and nothing counts: your %s is paused, and your %s is set aside already. /kz stop"
        .. " keeps the first in the history, then /kz start starts a raid night; or /kz raid makes the first one the"
        .. " raid night, and /kz resume continues it."
    end
    return text:format(ns.SetAside.name(current), ns.SetAside.otherName(aside, current))
  elseif did == "aside" or did == "swapped" then
    return ("Your %s is set aside; /kz back stops the raid night and returns to it."):format(name)
  elseif did == "paused" and not ns.isGhost() then
    return ("Done raiding? /kz back stops the raid night and returns to your %s."):format(name)
  end
  return nil
end

ns.on("PLAYER_ENTERING_WORLD", function()
  if not ns.tracker then
    return
  end
  local instanceType, name = instanceNow()
  local did, stopped = ns.tracker:instanceEntered(instanceType, name, ns.nextWeeklyReset())
  if did == "uncounted" then
    ns.sayRaidUncounted()
  elseif did then
    if did == "aside" and stopped then
      ns.saySessionStopped(stopped)
    end
    local parts = {}
    if AUTO_START_MESSAGES[did] then
      table.insert(parts, (AUTO_START_MESSAGES[did]:format(name or "the raid")))
    end
    table.insert(parts, asideText(did))
    ns.print(table.concat(parts, " "))
    if did == "restarted" and stopped then
      ns.printRecordsBeaten(stopped.key)
    end
  end
end)

-- Whether a raid night starts on entering a raid. Call it after
-- ADDON_LOADED.
function ns.isRaidAutoStartOn()
  return ns.tracker:raidAutoStart()
end

-- Turns auto-start on or off, for the settings. The choice is saved.
-- Call it after ADDON_LOADED.
function ns.setRaidAutoStart(on)
  ns.tracker:setRaidAutoStart(on)
end

-- Marks the current session as a raid night, or not, and says so. Returns
-- true, or prints the tracker's reason and returns nil. `id`: the session
-- it was asked for, or nil for the one current now.
local function markCurrent(isRaidNight, id)
  local ok, reason = ns.tracker:markRaidNight(isRaidNight, ns.raidInstance(), id)
  if not ok then
    ns.print(reason)
    return nil
  end
  ns.print(isRaidNight and "This session is a raid night." or "This session is no longer a raid night.")
  return true
end

-- Marks the session of `detail` as a raid night, or not, and shows its
-- detail again: the current session's in the Session section, a stopped
-- one's in the History section. Returns true, or nil when it could not.
local function markDetail(detail, isRaidNight)
  if detail.current then
    return markCurrent(isRaidNight, detail.id)
  end
  local ok, reason = ns.tracker:markStoredRaidNight(detail.key, isRaidNight)
  if not ok then
    ns.print(reason)
    return nil
  end
  local marked = ns.tracker:sessionDetail(detail.key)
  if marked then
    ns.openSessionDetail(marked)
  end
  return true
end

function ns.openSessionMenu(owner)
  local session = ns.tracker:currentSession()
  if not session and not ns.tracker:sessionAside() then
    return
  end
  local id = ns.tracker:currentId()
  MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
    rootDescription:CreateTitle("Kezan")
    if session then
      rootDescription:CreateCheckbox("Raid night", function()
        return ns.Raid.isRaidNight(session)
      end, function()
        markCurrent(not ns.Raid.isRaidNight(session), id)
      end)
    end
    ns.addSetAsideMenu(rootDescription)
  end)
end

ns.addCommand("raid", "mark the session as a raid night; /kz raid off unmarks it", function(rest)
  local choice = rest:lower()
  if choice == "" or choice == "on" then
    markCurrent(true)
  elseif choice == "off" then
    markCurrent(false)
  else
    ns.print("/kz raid marks the session as a raid night; /kz raid off unmarks it.")
  end
end)

-- The session detail: a block and two tabs (UI/SessionDetail.lua).

local function counted(count, noun)
  return ("%d %s%s"):format(count, noun, count == 1 and "" or "s")
end

-- A count of deaths, "—" when unknown (see Raid.summary).
local function deathsText(row)
  return row.deaths and tostring(row.deaths) or "—"
end

-- A pull's or a boss's time, "2:35", or "1:02:03" from an hour.
local function durationText(seconds)
  if seconds >= 3600 then
    return ns.activeTimeText(seconds)
  end
  return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function bossText(name)
  return name or "Unknown boss"
end

-- The block's first line: the instance (the session's start zone when
-- the night kept none), the pulls, kills, wipes and deaths, and the cost
-- per boss.
local function summaryText(detail)
  local raid = detail.raid
  local parts = {
    raid.instance or ns.startZoneText(detail.startZone),
    ("%s: %s, %s"):format(counted(raid.pulls, "pull"), counted(raid.bossKills, "kill"), counted(raid.wipes, "wipe")),
    raid.deaths and counted(raid.deaths, "death") or "deaths unknown",
  }
  if raid.costPerBoss then
    table.insert(parts, ns.shortMoneyText(raid.costPerBoss) .. " per boss")
  end
  return table.concat(parts, " · ")
end

-- What the night cost in hours of the character's own farming, or nil
-- when it has no farming to go by or cost nothing.
local function farmingText(detail)
  local before = detail.current and time() or detail.stoppedAt
  local rate = ns.tracker:farmingRate(detail.character, before)
  local hours = ns.Raid.farmingHours(detail.raid.cost, rate)
  if not hours then
    return nil
  end
  local template = detail.current and "This night has cost %s of your farming so far, at %s/h net."
    or "This night cost %s of your farming at %s/h net."
  return template:format(ns.Raid.hoursText(hours), ns.shortMoneyText(rate))
end

ns.addSessionDetailBlock({
  id = "raidNight", hasControls = true,
  build = function(frame)
    local box = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    box:SetSize(CHECKBOX_SIZE, CHECKBOX_SIZE)
    box:SetPoint("TOPLEFT", -3, 0)
    box.Text:SetText("Raid night")
    box:SetScript("OnClick", function(self)
      local isRaidNight = self:GetChecked() and true or false
      if not markDetail(frame.detail, isRaidNight) then
        self:SetChecked(not isRaidNight)
      end
    end)
    box:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Raid night")
      GameTooltip:AddLine("A raid night shows its boss pulls, deaths and what each boss cost."
        .. " Sessions started in a raid are raid nights.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    frame.box = box

    frame.summary = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.summary:SetPoint("LEFT", box, "LEFT", CHECKBOX_SIZE + CHECKBOX_LABEL_WIDTH, 0)
    frame.summary:SetWidth(SUMMARY_WIDTH)
    frame.summary:SetJustifyH("LEFT")
    frame.summary:SetWordWrap(false)

    frame.farming = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.farming:SetPoint("TOPLEFT", 0, -CHECKBOX_SIZE)
    frame.farming:SetPoint("TOPRIGHT", 0, -CHECKBOX_SIZE)
    frame.farming:SetJustifyH("LEFT")
    frame.farming:SetWordWrap(false)
  end,
  fill = function(frame, detail)
    frame.detail = detail
    frame.box:SetChecked(detail.raid ~= nil)
    frame.summary:SetText(detail.raid and summaryText(detail) or "")
    local farming = detail.raid and farmingText(detail)
    frame.farming:SetText(farming or "")
    if farming then
      return CHECKBOX_SIZE + ROW_HEIGHT
    end
    return CHECKBOX_SIZE
  end,
})

local RESULT_TEXT = {
  kill = "|cff40ff40Kill|r",
  wipe = "|cffff4040Wipe|r",
}

-- A pull's result as read: Kill, Wipe, Running for the pull running, or
-- "—" when its end was never seen.
local function resultText(pull)
  if pull.running then
    return "Running"
  end
  return RESULT_TEXT[pull.result] or "—"
end

-- What fell between pulls, as a row of either tab.
local function betweenRow(raid)
  local between = raid.betweenPulls
  return {
    between = true, deaths = between.deaths, spent = between.spent, repairs = between.repairs,
    consumedValue = between.consumedValue, cost = between.cost,
  }
end

local function costText(row)
  return row.cost and GetMoneyString(row.cost) or "—"
end

local BOSS_COLUMNS = {
  {
    heading = "Boss", width = 150, justify = "LEFT",
    text = function(row) return row.between and "Between pulls" or bossText(row.name) end,
  },
  {
    heading = "Pulls", width = 40, justify = "RIGHT",
    text = function(row) return row.pulls and tostring(row.pulls) or "" end,
  },
  {
    heading = "Kills", width = 36, justify = "RIGHT",
    text = function(row) return row.kills and tostring(row.kills) or "" end,
  },
  {
    heading = "Wipes", width = 40, justify = "RIGHT",
    text = function(row) return row.wipes and tostring(row.wipes) or "" end,
  },
  {
    heading = "Deaths", width = 44, justify = "RIGHT",
    text = deathsText,
  },
  {
    heading = "Time", width = 56, justify = "RIGHT",
    text = function(row) return row.duration and durationText(row.duration) or "" end,
  },
  { heading = "Cost", width = 92, justify = "RIGHT", text = costText },
}

local PULL_COLUMNS = {
  {
    heading = "#", width = 24, justify = "RIGHT",
    text = function(row) return row.number and tostring(row.number) or "" end,
  },
  {
    heading = "Boss", width = 150, justify = "LEFT",
    text = function(row) return row.between and "Between pulls" or bossText(row.name) end,
  },
  {
    heading = "Pulled", width = 44, justify = "RIGHT",
    text = function(row) return row.startedAt and date("%H:%M", row.startedAt) or "" end,
  },
  {
    heading = "Result", width = 50, justify = "RIGHT",
    text = function(row) return row.between and "" or resultText(row) end,
  },
  {
    heading = "Time", width = 50, justify = "RIGHT",
    text = function(row) return row.duration and durationText(row.duration) or "" end,
  },
  {
    heading = "Deaths", width = 44, justify = "RIGHT",
    text = deathsText,
  },
  { heading = "Cost", width = 92, justify = "RIGHT", text = costText },
}

-- The tooltip of a boss, pull or between-pulls row: what its cost is made
-- of and, for a pull, every consumable used during it.
local function showCostTooltip(owner, row)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(row.between and "Between pulls" or bossText(row.name))
  if row.between then
    GameTooltip:AddLine("Costs outside every boss pull: before, between and after them.", 1, 1, 1, true)
  end
  if row.cost == nil then
    GameTooltip:AddLine("Its costs are unknown: the session was kept before Kezan counted them.", 1, 1, 1, true)
  else
    GameTooltip:AddDoubleLine("Consumables used", GetMoneyString(row.consumedValue), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Repairs", GetMoneyString(row.repairs), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Other spending", GetMoneyString(row.spent - row.repairs), 1, 0.82, 0, 1, 1, 1)
  end
  if row.consumed and #row.consumed > 0 then
    GameTooltip:AddLine(" ")
    for _, item in ipairs(row.consumed) do
      GameTooltip:AddDoubleLine(("%s x%d"):format(item.link, item.quantity), GetMoneyString(item.value),
        1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:Show()
end

-- A row initializer for the tabs: each cell's text, the row's highlight,
-- and the cost tooltip.
local function costRowInit(columns)
  return function(row, element)
    if not row.cells then
      row.cells = ns.ListView.cells(row, columns, "GameFontHighlightSmall")
      ns.addRowHighlight(row)
      row:SetScript("OnEnter", function(self)
        showCostTooltip(self, self.element)
      end)
      row:SetScript("OnLeave", function()
        GameTooltip:Hide()
      end)
    end
    row.element = element
    for index, column in ipairs(columns) do
      row.cells[index]:SetText(column.text(element))
    end
  end
end

-- Rows of a tab: the raid's rows and, when anything fell between pulls,
-- that row last.
local function withBetween(raid, rows)
  local list = {}
  for _, row in ipairs(rows) do
    table.insert(list, row)
  end
  local between = betweenRow(raid)
  if (between.cost or 0) ~= 0 or (between.deaths or 0) > 0 then
    table.insert(list, between)
  end
  return list
end

local function isRaidNight(detail)
  return detail.raid ~= nil
end

ns.addSessionDetailTab({
  id = "bosses", label = "Bosses", columns = BOSS_COLUMNS, initRow = costRowInit(BOSS_COLUMNS),
  shown = isRaidNight,
  empty = function() return "No boss pulled yet." end,
  elements = function(detail) return withBetween(detail.raid, detail.raid.encounters) end,
})

ns.addSessionDetailTab({
  id = "pulls", label = "Pulls", columns = PULL_COLUMNS, initRow = costRowInit(PULL_COLUMNS),
  shown = isRaidNight,
  empty = function() return "No boss pulled yet." end,
  elements = function(detail) return withBetween(detail.raid, detail.raid.pullList) end,
})
