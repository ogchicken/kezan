-- In-game layer: gold goals (#50). It builds the goals (Core/Goals.lua)
-- on the ledger's gold per character and the tracker's sessions, fills
-- the Goals section of the main window, adds /kz goal, and says when a
-- goal is reached.
--
-- The section has, top to bottom: a line saying how the ETA is found, an
-- "Add a goal" row (a name box, an amount box in gold, a scope dropdown
-- and an Add button), and every goal in a ScrollBox list, one row each
-- with its name, its scope, a progress bar with its percentage, what is
-- left and its ETA, then a Pin and a Remove button; Remove asks first, in
-- a dialog. Under a goal not yet reached, two grey lines give its plan
-- (#78): the hours its best farms take to make what is left, and the
-- weeks it takes at what its scope farms a week less what raids cost.
-- Hovering a row says its progress, ETA and plan in full. The list is
-- rebuilt when its pane is shown, after every change of money and, while
-- it is on screen, when anything becomes of a session (Game/Changes.lua)
-- and every few seconds, when what it shows has changed, since a running
-- session moves the ETA.
--
-- A goal reached for the first time prints a message and plays a sound,
-- once: checked after every change of money, at login and when a goal is
-- added. It counts as reached at once; one found so at login, as by gold
-- made on another character, is told in a sentence of the one line then
-- (Game/Lifecycle.lua), or of the next login's after a logout before it.
--
-- For other modules:
--   ns.goals, the goals, nil until the saved variables load.
--   ns.pinnedGoal() gives the pinned goal with its progress (see
--     Goals:list), or nil when none is pinned or before ADDON_LOADED. The
--     frame shows it as one line (UI/Frame.lua).
--   ns.refreshGoals() rebuilds the list if the section is on screen.
--   ns.checkGoals() says which goals are reached now and rebuilds the
--     list, for a change of the gold goals count other than a change of
--     money, as a character left out of net worth or brought back.

local addonName, ns = ...

local Goals = ns.Goals
local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
-- Taller than ListView's rows, to fit the Pin and Remove buttons.
local ROW_HEIGHT = 20
-- A goal not yet reached: its row, then its plan's two lines under it.
local PLAN_LINE_HEIGHT = 12
local PLAN_ROW_HEIGHT = ROW_HEIGHT + 2 * PLAN_LINE_HEIGHT + 2
-- The plan's lines start under the Goal column's text.
local PLAN_X = 8
local INPUT_HEIGHT = 20
local BUTTON_HEIGHT = 22
local SECTION_GAP = 8
-- Room for three lines of the intro, which wraps to two or three as the
-- font allows; the "Add a goal" row starts below it.
local INTRO_HEIGHT = 40
local NAME_BOX_WIDTH = 170
local AMOUNT_BOX_WIDTH = 80
local SCOPE_WIDTH = 130
local ADD_WIDTH = 60
local PIN_WIDTH = 50
local REMOVE_WIDTH = 60
local BAR_HEIGHT = 12
-- InputBoxTemplate draws its border 5 pixels outside the box, so a box
-- sits this far in from what it lines up with.
local INPUT_INSET = 6
-- How often, in seconds, the list is rebuilt while it is on screen.
local REBUILD_SECONDS = 5

-- The sound a goal reached plays: the quest-complete chime.
local REACHED_SOUND = SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE

-- The progress bar's colours: gold while saving, green once reached.
local BAR_COLOR = { r = 0.83, g = 0.69, b = 0.22 }
local REACHED_COLOR = { r = 0.25, g = 0.75, b = 0.25 }

-- The scope dropdown's choices, in order.
local SCOPES = {
  { allCharacters = false, text = "This character" },
  { allCharacters = true, text = "All characters" },
}

local pane -- the section's pane, built with the main window
local scrollBox, noGoals
local nameBox, amountBox, scopeDropdown
local allCharactersSelected = false

-- Whose gold a goal counts, as the player reads it: the character's name,
-- or "All characters".
local function scopeText(entry)
  if entry.character == nil then
    return "All characters"
  end
  return ns.characterText(entry.character)
end

local function etaCellText(entry)
  if entry.reached then
    return "Reached"
  elseif entry.etaSeconds then
    return Goals.durationText(entry.etaSeconds)
  end
  return "—"
end

-- The list's columns, left to right, as UI/ListView.lua's: heading, width,
-- justification and how a goal's cell reads. The Progress cell is empty:
-- a progress bar covers it. Each row also has Pin and Remove buttons at
-- its right end.
local COLUMNS = {
  { heading = "Goal", width = 100, justify = "LEFT", text = function(entry) return entry.name end },
  {
    heading = "Scope", width = 76, justify = "LEFT",
    text = function(entry) return entry.character and scopeText(entry) or "All" end,
  },
  { heading = "Progress", width = 80, justify = "LEFT", text = function() return "" end },
  {
    heading = "Left", width = 70, justify = "RIGHT",
    text = function(entry) return entry.reached and "—" or ns.shortMoneyText(entry.remaining) end,
  },
  { heading = "ETA", width = 70, justify = "RIGHT", text = etaCellText },
}
local PROGRESS_COLUMN = 3

-- The plan lines and listText are defined further down.
local planLines, listText
-- The list's text when it was last rebuilt (listText).
local shownText

-- Rebuilds the list. A timed rebuild (unlessSame) that would show the
-- same text leaves the rows as they are, so that a row's tooltip and a
-- click on its buttons are not lost.
local function rebuild(unlessSame)
  if not ns.goals then
    return
  end
  local goals = ns.goals:list()
  local text = listText(goals)
  if unlessSame and text == shownText then
    return
  end
  shownText = text
  scrollBox:SetDataProvider(CreateDataProvider(goals), ScrollBoxConstants.RetainScrollPosition)
  noGoals:SetShown(#goals == 0)
end

function ns.refreshGoals()
  if pane and pane:IsVisible() then
    rebuild()
  end
end

function ns.pinnedGoal()
  return ns.goals and ns.goals:pinned()
end

-- Marks the goals reached since the last check, for the pages on screen
-- too.
local function checkReached()
  if ns.goals and #ns.goals:checkReached() > 0 then
    ns.refreshGoals()
    ns.changed("goals")
  end
end

-- The goals reached that the player is to be told of now, once each, with a
-- sound if there is one. The caller says which.
local function takeUntold()
  local reached = ns.goals and ns.goals:takeUntold() or {}
  if #reached > 0 and REACHED_SOUND and C_Sound and C_Sound.PlaySound then
    C_Sound.PlaySound(REACHED_SOUND)
  end
  return reached
end

-- Marks the goals reached and prints a message for each; until the line at
-- login is said, the messages wait for that.
local function announceReached()
  checkReached()
  if ns.isLoginLineToCome() then
    return
  end
  for _, entry in ipairs(takeUntold()) do
    ns.print(("Goal reached: %s, %s (%s)."):format(entry.name, GetMoneyString(entry.target), scopeText(entry)))
  end
end

ns.addLoginText(function()
  checkReached()
  return Goals.loginText(takeUntold())
end)

-- A goal's plan as two lines, "Farms: 6h in Felwood or 9h in
-- Winterspring" and "Weeks: raids cost you 180g a week · about 3 weeks",
-- or nil for a goal with none, as a reached one.
function planLines(entry)
  local farms = Goals.farmsText(entry)
  if not farms then
    return nil
  end
  return "Farms: " .. farms, "Weeks: " .. Goals.weeksText(entry, ns.shortMoneyText)
end

-- Everything the list's rows and their tooltips read, goal by goal, as
-- one string: what is on screen.
function listText(goals)
  local texts = {}
  for _, entry in ipairs(goals) do
    for _, column in ipairs(COLUMNS) do
      table.insert(texts, column.text(entry))
    end
    local farms, weeks = planLines(entry)
    table.insert(texts, table.concat({
      tostring(entry.percent), tostring(entry.progress), tostring(entry.target), tostring(entry.pinned),
      tostring(entry.rateFrom),
      farms or "", weeks or "", Goals.etaText(entry, ns.shortMoneyText),
    }, "|"))
  end
  return table.concat(texts, "\n")
end

-- A goal's progress and ETA as one line of chat, for /kz goal.
local function goalLine(entry)
  if entry.reached then
    return ("%s (%s): %s, reached."):format(entry.name, scopeText(entry), GetMoneyString(entry.target))
  end
  return ("%s (%s): %s of %s, %d%%. %s."):format(entry.name, scopeText(entry),
    GetMoneyString(entry.progress), GetMoneyString(entry.target), entry.percent,
    Goals.etaText(entry, ns.shortMoneyText))
end

-- Adds a goal, says so with its ETA, and checks whether it is reached
-- already. Returns true, or prints the reason and returns nil.
local function addGoal(name, target, allCharacters)
  local goal, reason = ns.goals:add({ name = name, target = target, allCharacters = allCharacters })
  if not goal then
    ns.print(reason)
    return nil
  end
  for _, entry in ipairs(ns.goals:list()) do
    if entry.id == goal.id and not entry.reached then
      ns.print("Goal added: " .. goalLine(entry))
    end
  end
  announceReached()
  ns.refreshGoals()
  return true
end

local function removeGoal(id)
  local goal, reason = ns.goals:remove(id)
  if not goal then
    ns.print(reason)
    return
  end
  ns.print(("Goal removed: %s."):format(goal.name))
  ns.refreshGoals()
end

-- The dialog's text names the goal (%s) and, for a goal reached, what
-- else it removes (%s); its data is the goal's id.
StaticPopupDialogs.KEZAN_REMOVE_GOAL = {
  text = "Remove the goal %s?%s",
  button1 = "Remove",
  button2 = "Cancel",
  OnAccept = function(_, id)
    removeGoal(id)
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

-- Asks whether to remove a goal, and removes it if the player confirms.
local function confirmRemoveGoal(entry)
  local also = entry.inRecords and " It also leaves Records' Goals reached. This can't be undone." or ""
  StaticPopup_Show("KEZAN_REMOVE_GOAL", entry.name, also, entry.id)
end

-- Pins the goal to the frame, or unpins it when it is the pinned one.
local function togglePin(entry)
  ns.goals:pin(not entry.pinned and entry.id or nil)
  ns.refreshGoals()
end

-- Adds the goal the "Add a goal" row describes, then empties the row. An
-- amount that can't be read is said in chat, and the row is kept.
local function addFromRow()
  local target, reason = Goals.parseTarget(amountBox:GetText())
  if not target then
    ns.print(reason)
    return
  end
  if addGoal(nameBox:GetText(), target, allCharactersSelected) then
    nameBox:SetText("")
    amountBox:SetText("")
    nameBox:ClearFocus()
    amountBox:ClearFocus()
  end
end

-- A one-line box with greyed instructions while empty; Enter adds the goal.
local function inputBox(parent, width, instructions)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxInstructionsTemplate")
  box:SetSize(width, INPUT_HEIGHT)
  box:SetAutoFocus(false)
  box.Instructions:ClearAllPoints()
  box.Instructions:SetPoint("TOPLEFT")
  box.Instructions:SetPoint("BOTTOMRIGHT")
  box.Instructions:SetText(instructions)
  box:SetScript("OnEnterPressed", addFromRow)
  return box
end

local function buildAddRow(y)
  local title = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 0, y)
  title:SetText("Add a goal")

  y = y - HEADING_HEIGHT
  nameBox = inputBox(pane, NAME_BOX_WIDTH, "Name, such as Epic riding")
  nameBox:SetMaxLetters(Goals.MAX_NAME_LENGTH)
  nameBox:SetPoint("TOPLEFT", INPUT_INSET, y)

  amountBox = inputBox(pane, AMOUNT_BOX_WIDTH, "Gold")
  amountBox:SetPoint("LEFT", nameBox, "RIGHT", SECTION_GAP + INPUT_INSET, 0)

  scopeDropdown = CreateFrame("DropdownButton", nil, pane, "WowStyle1DropdownTemplate")
  scopeDropdown:SetWidth(SCOPE_WIDTH)
  scopeDropdown:SetPoint("LEFT", amountBox, "RIGHT", SECTION_GAP, 0)
  scopeDropdown:SetupMenu(function(_, rootDescription)
    for _, choice in ipairs(SCOPES) do
      rootDescription:CreateRadio(choice.text, function(allCharacters)
        return allCharacters == allCharactersSelected
      end, function(allCharacters)
        allCharactersSelected = allCharacters
      end, choice.allCharacters)
    end
  end)

  local add = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
  add:SetSize(ADD_WIDTH, BUTTON_HEIGHT)
  add:SetPoint("LEFT", scopeDropdown, "RIGHT", SECTION_GAP, 0)
  add:SetText("Add")
  add:SetScript("OnClick", addFromRow)
end

-- A row's tooltip: the goal's progress and ETA in full, and what the ETA
-- comes from.
local function showRowTooltip(row)
  local entry = row.entry
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(entry.name)
  local whose = entry.character and ("%s's gold"):format(ns.characterText(entry.character))
    or "Every character's gold"
  GameTooltip:AddLine(whose, 1, 1, 1, true)
  if entry.reached then
    GameTooltip:AddLine(("Reached: %s."):format(GetMoneyString(entry.target)), 1, 1, 1, true)
  else
    GameTooltip:AddLine(("%s of %s (%d%%), %s left."):format(GetMoneyString(entry.progress),
      GetMoneyString(entry.target), entry.percent, GetMoneyString(entry.remaining)), 1, 1, 1, true)
    GameTooltip:AddLine(Goals.etaText(entry, ns.shortMoneyText) .. ".", 1, 1, 1, true)
    if entry.rateFrom == "session" then
      GameTooltip:AddLine("At the running session's net GPH.", 0.6, 0.6, 0.6, true)
    elseif entry.rateFrom == "history" then
      GameTooltip:AddLine(("At the net GPH of the sessions of the last %d days."):format(Goals.RECENT_DAYS),
        0.6, 0.6, 0.6, true)
    end
    local farms, weeks = planLines(entry)
    if farms then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(farms .. ".", 1, 1, 1, true)
      GameTooltip:AddLine(("At the net GPH of each start zone farmed %d minutes or more in the last %d days,"
        .. " raid nights left out."):format(Goals.FARM_MIN_SECONDS / 60, Goals.FARM_DAYS), 0.6, 0.6, 0.6, true)
      GameTooltip:AddLine(weeks .. ".", 1, 1, 1, true)
      GameTooltip:AddLine(("At what your sessions netted a week over the last %d days, less what raid nights"
        .. " cost a week."):format(Goals.WEEK_DAYS), 0.6, 0.6, 0.6, true)
    end
  end
  GameTooltip:Show()
end

local function progressBar(row)
  local bar = CreateFrame("StatusBar", nil, row)
  bar:SetSize(COLUMNS[PROGRESS_COLUMN].width, BAR_HEIGHT)
  bar:SetPoint("LEFT", row.cells[PROGRESS_COLUMN], "LEFT")
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetMinMaxValues(0, 100)
  -- Hover passes through to the row, for its tooltip.
  bar:EnableMouse(false)
  local background = bar:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0, 0, 0, 0.5)
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER")
  return bar
end

local function rowButton(row, width, onClick)
  local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  button:SetSize(width, ROW_HEIGHT)
  button:SetScript("OnClick", function(self)
    onClick(self:GetParent().entry)
  end)
  return button
end

-- One grey line of a goal's plan, under `anchor`: the goal's own row or
-- the line before.
local function planLine(row, anchor)
  local line = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  line:SetHeight(PLAN_LINE_HEIGHT)
  line:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", anchor == row.band and PLAN_X or 0, 0)
  line:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT")
  line:SetJustifyH("LEFT")
  line:SetWordWrap(false)
  return line
end

-- Fills a list row from one of ns.goals:list(). The ScrollBox recycles
-- row frames, so a frame gets its widgets the first time it is used.
local function initRow(row, entry)
  if not row.cells then
    ns.addRowHighlight(row)
    -- The goal's own row, at the top whatever the row's height: its plan
    -- goes under it.
    row.band = CreateFrame("Frame", nil, row)
    row.band:SetPoint("TOPLEFT")
    row.band:SetPoint("TOPRIGHT")
    row.band:SetHeight(ROW_HEIGHT)
    row.cells = ListView.cells(row.band, COLUMNS, "GameFontHighlightSmall")
    row.bar = progressBar(row)
    row.remove = rowButton(row, REMOVE_WIDTH, confirmRemoveGoal)
    row.remove:SetPoint("RIGHT", row.band, "RIGHT")
    row.remove:SetText("Remove")
    row.pin = rowButton(row, PIN_WIDTH, togglePin)
    row.pin:SetPoint("RIGHT", row.remove, "LEFT", -ListView.COLUMN_GAP, 0)
    row.farms = planLine(row, row.band)
    row.weeks = planLine(row, row.farms)
    row:SetScript("OnEnter", showRowTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry = entry
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
  local color = entry.reached and REACHED_COLOR or BAR_COLOR
  row.bar:SetStatusBarColor(color.r, color.g, color.b)
  row.bar:SetValue(entry.percent)
  row.bar.text:SetText(("%d%%"):format(entry.percent))
  row.pin:SetText(entry.pinned and "Unpin" or "Pin")
  local farms, weeks = planLines(entry)
  row.farms:SetText(farms or "")
  row.weeks:SetText(weeks or "")
  row.farms:SetShown(farms ~= nil)
  row.weeks:SetShown(farms ~= nil)
end

-- A goal not yet reached has its plan under it.
local function rowHeight(entry)
  return entry.farms and PLAN_ROW_HEIGHT or ROW_HEIGHT
end

local function buildList(y)
  ListView.headings(pane, COLUMNS, y)
  y = y - HEADING_HEIGHT
  scrollBox = ListView.scrollList(pane, y, initRow, rowHeight)
  noGoals = ListView.emptyText(pane, "No goals yet.")
  noGoals:SetPoint("TOPLEFT", 0, y - 4)
end

ns.addMainWindowSection("goals", "Goals", function(builtPane)
  pane = builtPane
  local intro = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT")
  intro:SetPoint("TOPRIGHT")
  intro:SetHeight(INTRO_HEIGHT)
  intro:SetJustifyH("LEFT")
  intro:SetJustifyV("TOP")
  intro:SetText(("A goal's ETA uses your net GPH: the running session's after %d minutes, else your sessions'"
    .. " of the last %d days, raid nights left out. Pin a goal to show it on the frame."):format(
    Goals.MIN_SESSION_SECONDS / 60, Goals.RECENT_DAYS))
  buildAddRow(-INTRO_HEIGHT - SECTION_GAP)
  buildList(-INTRO_HEIGHT - SECTION_GAP - HEADING_HEIGHT - INPUT_HEIGHT - 2 * SECTION_GAP)
  pane:SetScript("OnShow", function()
    rebuild()
  end)
  -- Leaving the section drops the question it asked.
  pane:SetScript("OnHide", function()
    StaticPopup_Hide("KEZAN_REMOVE_GOAL")
  end)
  -- OnUpdate runs only while the pane is shown.
  local sinceRebuild = 0
  pane:SetScript("OnUpdate", function(_, elapsed)
    sinceRebuild = sinceRebuild + elapsed
    if sinceRebuild >= REBUILD_SECONDS then
      sinceRebuild = 0
      rebuild(true)
    end
  end)
end)

-- The gold of a character as the ledger last saw it, or of every
-- character when character is nil, those left out of net worth aside
-- (Ledger:characters); nil for a character never seen.
local function money(character)
  local characters = ns.ledger:characters()
  if character == nil then
    return characters.total
  end
  for _, entry in ipairs(characters.characters) do
    if entry.character == character then
      return entry.money
    end
  end
  return nil
end

-- The running session's active time and net gold, or nil when none runs.
local function runningSession()
  if not ns.tracker:runningSession() then
    return nil
  end
  local figures = ns.tracker:frameFigures()
  return {
    character = ns.characterKey(), activeTime = figures.activeTime, net = figures.net,
    raidNight = ns.Raid.isRaidNight(ns.tracker:currentSession()),
  }
end

-- Built after Kezan.lua has built the tracker and the ledger, since its
-- ADDON_LOADED handler was registered first.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  ns.goals = Goals.new({
    savedState = ns.db,
    clock = { now = time },
    character = ns.tracker.character,
    money = money,
    history = function()
      return ns.db.history
    end,
    -- A session set aside is farming too (UI/SetAside.lua).
    setAside = function()
      return ns.tracker:setAsideAsStored()
    end,
    runningSession = runningSession,
  })
end)

function ns.checkGoals()
  announceReached()
  ns.refreshGoals()
end

ns.onMoneyChange(ns.checkGoals)

ns.onChange(function(changes)
  if changes.sessions and pane and pane:IsVisible() then
    rebuild(true)
  end
end)

-- At a loading screen, once Game/Money.lua has noted the character's gold: a
-- goal can be reached by gold made on another character, or before Kezan
-- counted. The character's key is settled by then (Kezan.lua).
ns.on("PLAYER_ENTERING_WORLD", function()
  if ns.goals then
    ns.goals:playAs(ns.characterKey())
  end
  announceReached()
end)

-- /kz goal alone lists the goals; with an amount of gold and an optional
-- name it adds one for this character.
ns.addCommand("goal", "list your gold goals; /kz goal <gold> [name] adds one for this character", function(rest)
  if rest == "" then
    local goals = ns.goals:list()
    if #goals == 0 then
      ns.print("No goals yet. /kz goal 1000 Epic riding adds one.")
      return
    end
    ns.print("Gold goals:")
    for _, entry in ipairs(goals) do
      print("  " .. goalLine(entry))
      local farms, weeks = planLines(entry)
      if farms then
        print("    " .. farms .. ".")
        print("    " .. weeks .. ".")
      end
    end
    return
  end
  local target, name = Goals.parseCommand(rest)
  if not target then
    ns.print(name)
    return
  end
  addGoal(name, target, false)
end)
