-- In-game layer: gold goals (#50). It builds the goals (Core/Goals.lua)
-- on the ledger's gold per character and the tracker's sessions, fills
-- the Goals section of the main window, adds /kz goal, and says when a
-- goal is reached.
--
-- The section has, top to bottom: the choice between the goals still open
-- and those reached, with a button that opens the line a goal is added in (a
-- name box, an amount box in gold, a scope dropdown and an Add button), open
-- by itself while there is no goal; and the goals chosen, a card each in a
-- ScrollBox list, with the goal's name, its ETA, a bar that fills, its
-- progress, whose gold it counts and what is left. Beside them are a Pin
-- button, which puts the goal on the frame, and a Remove button, which asks
-- first. On an open goal's card two lines give its plan (#78): the hours its
-- best farms take to make what is left, and the weeks it takes at what its
-- scope farms a week less what raids cost. Hovering a card says its progress,
-- ETA and plan in full, and what the ETA comes from. The list is rebuilt
-- when its pane is shown, after every change of money and, while it is on
-- screen, when anything becomes of a session (Game/Changes.lua) and every
-- few seconds, when what it shows has changed, since a running session
-- moves the ETA.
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
local BUTTON_HEIGHT = 24
local SECTION_GAP = 10
-- A goal's card, one with its plan under it, and what is between two.
local CARD_HEIGHT, PLAN_CARD_HEIGHT, CARD_GAP = 68, 102, 8
local CARD_PADDING = 14
-- Its buttons, one over the other at its right.
local CARD_BUTTON_WIDTH, CARD_BUTTON_HEIGHT = 62, 22
local METER_HEIGHT = 9
-- The line a goal is added in, with the boxes' grounds.
local ADD_ROW_HEIGHT = 22
local NAME_BOX_WIDTH = 200
local AMOUNT_BOX_WIDTH = 80
local SCOPE_WIDTH = 130
local ADD_WIDTH = 60
-- How far a box is from what is before it: its ground reaches past it.
local BOX_INSET = 8
-- How often, in seconds, the list is rebuilt while it is on screen.
local REBUILD_SECONDS = 5

-- The sound a goal reached plays: the quest-complete chime.
local REACHED_SOUND = SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE

-- The scope dropdown's choices, in order.
local SCOPES = {
  { allCharacters = false, text = "This character" },
  { allCharacters = true, text = "All characters" },
}

local pane -- the section's pane, built when it is first shown
local list, scrollBox, noGoals
local viewRow, addRow, openAdd, nameBox, amountBox
local allCharactersSelected = false
-- Which goals are shown, "open" or "reached", and whether the line a goal is
-- added in is open.
local view, isAdding = "open", false

-- Whose gold a goal counts, as the player reads it: the character's name,
-- or "All characters".
local function scopeText(entry)
  if entry.character == nil then
    return "All characters"
  end
  return ns.characterText(entry.character)
end

local function etaShortText(entry)
  if entry.reached then
    return "Reached"
  elseif entry.etaSeconds then
    return Goals.durationText(entry.etaSeconds) .. " to go"
  end
  return "No ETA yet"
end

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
  local shown, reached = {}, 0
  for _, entry in ipairs(goals) do
    reached = reached + (entry.reached and 1 or 0)
    if (entry.reached == true) == (view == "reached") then
      table.insert(shown, entry)
    end
  end
  viewRow:SetChoice(view)
  addRow:SetShown(isAdding or #goals == 0)
  openAdd:SetShown(#goals > 0)
  openAdd:SetText(isAdding and "Close" or "Add a goal")
  local addRoom = addRow:IsShown() and ADD_ROW_HEIGHT + SECTION_GAP or 0
  list:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP - addRoom)
  scrollBox:SetDataProvider(CreateDataProvider(shown), ScrollBoxConstants.RetainScrollPosition)
  noGoals:SetShown(#shown == 0)
  noGoals:SetText(#goals == 0 and "No goals yet. Name one, say how much gold it takes, and press Add."
    or view == "reached" and "No goal reached yet." or "Every goal is reached.")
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
    ns.print(("Goal reached: %s, %s (%s)."):format(entry.name, ns.signedMoneyText(entry.target), scopeText(entry)))
  end
end

ns.addLoginText(function()
  checkReached()
  return Goals.loginText(takeUntold())
end)

-- A goal's plan as two lines, "Farms: 6h in Felwood or 9h in
-- Winterspring" and "Weeks: raids cost you 180g a week · about 3 weeks",
-- or nil for a goal with none, as a reached one. isShort: for a card, whose
-- tooltip has what the farms' rates rest on.
function planLines(entry, isShort)
  local farms = Goals.farmsText(entry, isShort)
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
    local farms, weeks = planLines(entry)
    table.insert(texts, table.concat({
      entry.name, scopeText(entry), tostring(entry.percent), tostring(entry.progress), tostring(entry.target),
      tostring(entry.pinned), tostring(entry.rateFrom),
      farms or "", weeks or "", Goals.etaText(entry, ns.shortMoneyText),
    }, "|"))
  end
  return table.concat(texts, "\n")
end

-- A goal's progress and ETA as one line of chat, for /kz goal.
local function goalLine(entry)
  if entry.reached then
    return ("%s (%s): %s, reached."):format(entry.name, scopeText(entry), ns.signedMoneyText(entry.target))
  end
  return ("%s (%s): %s of %s, %d%%. %s."):format(entry.name, scopeText(entry),
    ns.signedMoneyText(entry.progress), ns.signedMoneyText(entry.target), entry.percent,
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

-- Asks whether to remove a goal, and removes it if the player confirms.
local function confirmRemoveGoal(entry)
  local id = entry.id
  ns.ask({
    id = "removeGoal", accept = "Remove", title = "Remove this goal?",
    text = ("%s, %s.%s"):format(entry.name, ns.signedMoneyText(entry.target),
      entry.inRecords and " It also leaves Records' Goals reached. This can't be undone." or ""),
    run = function()
      removeGoal(id)
    end,
  })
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
    isAdding = false
    rebuild()
  end
end

-- A one-line box with greyed instructions while empty; Enter adds the goal.
local function inputBox(width, instructions)
  local box = ns.inputBox(addRow)
  box:SetSize(width, ADD_ROW_HEIGHT - 2)
  box:SetAutoFocus(false)
  box.Instructions:ClearAllPoints()
  box.Instructions:SetPoint("LEFT")
  box.Instructions:SetPoint("RIGHT")
  box.Instructions:SetText(instructions)
  box:SetScript("OnEnterPressed", addFromRow)
  return box
end

local function buildAddRow()
  addRow = CreateFrame("Frame", nil, pane)
  addRow:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP)
  addRow:SetPoint("TOPRIGHT", 0, -BUTTON_HEIGHT - SECTION_GAP)
  addRow:SetHeight(ADD_ROW_HEIGHT)
  addRow:Hide()
  nameBox = inputBox(NAME_BOX_WIDTH, "Name, such as Epic riding")
  nameBox:SetMaxLetters(Goals.MAX_NAME_LENGTH)
  nameBox:SetPoint("LEFT", BOX_INSET, 0)
  amountBox = inputBox(AMOUNT_BOX_WIDTH, "Gold")
  amountBox:SetPoint("LEFT", nameBox, "RIGHT", 2 * BOX_INSET + 4, 0)

  local scopeDropdown = ns.dropdown(addRow)
  scopeDropdown:SetSize(SCOPE_WIDTH, ADD_ROW_HEIGHT)
  scopeDropdown:SetPoint("LEFT", amountBox, "RIGHT", BOX_INSET + 4, 0)
  scopeDropdown:SetupMenu(function(_, rootDescription)
    for _, choice in ipairs(SCOPES) do
      rootDescription:CreateRadio(choice.text, function(allCharacters)
        return allCharacters == allCharactersSelected
      end, function(allCharacters)
        allCharactersSelected = allCharacters
      end, choice.allCharacters)
    end
  end)

  local add = ns.button(addRow, "main", "Add", addFromRow)
  add:SetSize(ADD_WIDTH, BUTTON_HEIGHT)
  add:SetPoint("LEFT", scopeDropdown, "RIGHT", SECTION_GAP, 0)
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
    GameTooltip:AddLine(("Reached: %s."):format(ns.signedMoneyText(entry.target)), 1, 1, 1, true)
  else
    GameTooltip:AddLine(("%s of %s (%d%%), %s left."):format(ns.signedMoneyText(entry.progress),
      ns.signedMoneyText(entry.target), entry.percent, ns.signedMoneyText(entry.remaining)), 1, 1, 1, true)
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

local function cardText(card, role, justify, y)
  local text = ns.text(card, role)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  if justify == "LEFT" then
    text:SetPoint("LEFT", card, "TOPLEFT", CARD_PADDING, y)
  else
    text:SetPoint("RIGHT", card, "TOPRIGHT", -CARD_BUTTON_WIDTH - 2 * CARD_PADDING, y)
  end
  return text
end

local function cardButton(card, onClick)
  local button = ns.button(card, "normal", "", function()
    onClick(card.entry)
  end)
  button:SetSize(CARD_BUTTON_WIDTH, CARD_BUTTON_HEIGHT)
  return button
end

local function buildCard(card)
  local ground, edge = ns.panel(card, "card")
  ground:around(card, 0, 0, 0, -CARD_GAP)
  edge:around(card, 0, 0, 0, -CARD_GAP)
  card.name, card.eta = cardText(card, "figure", "LEFT", -17), cardText(card, "strong", "RIGHT", -17)
  card.progress, card.left = cardText(card, "value", "LEFT", -51), cardText(card, "dim", "RIGHT", -51)
  card.name:SetPoint("RIGHT", card.eta, "LEFT", -10, 0)
  card.progress:SetPoint("RIGHT", card.left, "LEFT", -10, 0)
  card.meter = ns.meter(card)
  card.meter:SetPoint("TOPLEFT", CARD_PADDING, -30)
  card.meter:SetPoint("TOPRIGHT", -CARD_BUTTON_WIDTH - 2 * CARD_PADDING, -30)
  card.meter:SetHeight(METER_HEIGHT)
  card.farms, card.weeks = cardText(card, "dim", "LEFT", -69), cardText(card, "dim", "LEFT", -84)
  card.farms:SetPoint("RIGHT", card, "TOPRIGHT", -CARD_BUTTON_WIDTH - 2 * CARD_PADDING, -69)
  card.weeks:SetPoint("RIGHT", card, "TOPRIGHT", -CARD_BUTTON_WIDTH - 2 * CARD_PADDING, -84)

  card.pin = cardButton(card, togglePin)
  card.pin:SetPoint("BOTTOMRIGHT", card, "RIGHT", -CARD_PADDING, CARD_GAP / 2 + 2)
  card.pin:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(card.entry.pinned and "Take it off the frame" or "Show it on the frame")
    GameTooltip:Show()
  end)
  card.pin:HookScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  local remove = cardButton(card, confirmRemoveGoal)
  remove:SetText("Remove")
  remove:SetPoint("TOPRIGHT", card, "RIGHT", -CARD_PADDING, CARD_GAP / 2 - 2)
  card:SetScript("OnEnter", showRowTooltip)
  card:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Fills a card from one of ns.goals:list(). The ScrollBox recycles its
-- frames, so a frame gets its parts the first time it is used.
local function initCard(card, entry)
  if not card.name then
    buildCard(card)
  end
  card.entry = entry
  card.name:SetText(entry.name)
  card.eta:SetText(etaShortText(entry))
  card.eta:SetTone(entry.reached and "better" or entry.etaSeconds and "value" or "dim")
  card.meter:SetValue(entry.reached and 1 or entry.percent / 100, entry.reached)
  if entry.reached then
    card.progress:SetText(ns.shortMoneyText(entry.target))
    card.left:SetText(scopeText(entry))
  else
    card.progress:SetText(("%s of %s, %d%%"):format(ns.shortMoneyText(entry.progress),
      ns.shortMoneyText(entry.target), entry.percent))
    card.left:SetText(("%s, %s left"):format(scopeText(entry), ns.shortMoneyText(entry.remaining)))
  end
  card.pin:SetText(entry.pinned and "Unpin" or "Pin")
  local farms, weeks = planLines(entry, true)
  card.farms:SetText(farms or "")
  card.weeks:SetText(weeks or "")
end

-- An open goal has its plan under it.
local function cardHeight(entry)
  return (entry.farms and PLAN_CARD_HEIGHT or CARD_HEIGHT) + CARD_GAP
end

ns.addMainWindowSection("goals", "Goals", function(builtPane)
  pane = builtPane
  viewRow = ns.choiceRow(pane, { { id = "open", label = "Open goals" }, { id = "reached", label = "Reached" } },
    BUTTON_HEIGHT, function(id)
      view = id
      rebuild()
    end)
  viewRow:SetPoint("TOPLEFT")
  openAdd = ns.button(pane, "main", "Add a goal", function()
    isAdding = not isAdding
    rebuild()
    if isAdding then
      nameBox:SetFocus()
    end
  end)
  openAdd:SetSize(92, BUTTON_HEIGHT)
  openAdd:SetPoint("TOPRIGHT")
  buildAddRow()
  list = CreateFrame("Frame", nil, pane)
  list:SetPoint("BOTTOMRIGHT")
  scrollBox = ListView.scrollList(list, 0, initCard, cardHeight, true)
  noGoals = ListView.emptyText(list, "", 0)
  pane:SetScript("OnShow", function()
    rebuild()
  end)
  -- Leaving the section drops the question it asked.
  pane:SetScript("OnHide", function()
    ns.withdrawQuestion("removeGoal")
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
    raidNight = ns.Raid.isRaidNight(ns.tracker:currentSession()), doubtful = ns.tracker:isDoubtful(),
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
    clock = { now = ns.now },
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
