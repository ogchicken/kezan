-- In-game layer: the GPH frame. A small movable frame that shows the
-- tracker's frame figures and one button per command they offer. Stop asks
-- for confirmation first; /kz stop doesn't. Under its title, a line says
-- how its number is priced: the price source, the AH cut and how many of
-- the session's items have a price to check, no price or a stale one, in the
-- stale colour when any do or when there is no price source. Its position,
-- its scale, whether it is shown, whether it is locked in place and which
-- optional rows it hides are saved in KezanDB.frame. /kz show and /kz hide,
-- and the settings toggle, all go through ns.setFrameShown; the settings' row
-- toggles go through ns.setFrameRowsShown.
--
-- The frame's height follows what it shows, and it grows and shrinks at its
-- foot: it is placed by a top corner, which stays where it is. With no
-- session it is small, as it has no figures: its title, Start, what warns
-- about prices, and what matters with no session too, the pinned goal, a
-- session set aside and the dungeon's copies this hour. Hovering a row says
-- what it is.
--
-- It has three layouts (#54), saved in KezanDB.frame too: Full, the rows
-- and buttons above; Compact, two lines, one with the state, the active
-- time and small buttons, the other with the total and GPH (net GPH while
-- the costs rows are shown); and Live, Compact's top line over the farm as
-- it goes, a chart and the lists of UI/LiveView.lua. Hovering the compact
-- frame, or the live one's headline, shows every row in a tooltip. The
-- settings switch layouts through ns.setFrameLayout.
--
-- In its top right corner, in every layout, Kezan's icon opens Kezan as
-- the minimap button does (ns.onKezanClick): left-click toggles the main
-- window, right-click opens the settings. The compact frame is wider by
-- the icon, so that its top line keeps the room it had.

local addonName, ns = ...

-- The frame redraws this often while shown, and asks for a refresh of
-- the tracker, which re-values every item at most every 10 seconds
-- (ns.refreshTracker); plan section 5 asks for at least every 5 seconds.
local UPDATE_SECONDS = 1

local WIDTH = 252
local PADDING = 14
local ROW_HEIGHT = 16
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 6
-- A label that changes gets this much of a row's 224 units.
local LABEL_WIDTH = 145

-- Where the frame is until the player moves it: left of the minimap and the
-- objective tracker, below the buffs and debuffs. The game's own layout
-- (EditModePresetLayouts.lua) puts those at fixed distances from the
-- screen's top right corner, so this is one too, and clears them at any
-- screen size and scale: the tracker's text begins 370 in from the edge, and
-- the debuffs' first row ends 205 down. On the narrowest screen, 1365 wide, the
-- target's frame ends the room at the left of it, 383 in.
local DEFAULT_LAYOUT = { shown = true, point = "TOPRIGHT", relativePoint = "TOPRIGHT", x = -390, y = -215 }

-- The compact layout: its padding, and its small buttons, along the
-- right of the top line. The live layout has the same top line.
local COMPACT_PADDING = 12
local COMPACT_BUTTON_WIDTH = 52
local COMPACT_BUTTON_HEIGHT = 18
local COMPACT_BUTTON_GAP = 4

-- The open button: Kezan's icon, square, a row high in Full and as high
-- as the small buttons in Compact.
local OPEN_BUTTON_SIZE = ROW_HEIGHT
local COMPACT_OPEN_BUTTON_SIZE = COMPACT_BUTTON_HEIGHT
-- The room the open button takes along the compact top line, gap included.
local COMPACT_OPEN_BUTTON_ROOM = COMPACT_OPEN_BUTTON_SIZE + COMPACT_BUTTON_GAP
local COMPACT_WIDTH = WIDTH + COMPACT_OPEN_BUTTON_ROOM

local COMPACT, LIVE = "compact", "live"

local STATE_LABELS = {
  none = "No session",
  running = "Running",
  paused = "Paused",
}
local STATE_TONES = { none = "dim", running = "better", paused = "warning" }

local BUTTON_LABELS = {
  start = "Start",
  pause = "Pause",
  resume = "Resume",
  stop = "Stop",
  confirmStop = "Stop",
  cancelStop = "Cancel",
}

-- The buttons that get a session going, in gold.
local MAIN_BUTTONS = { start = true, resume = true }

-- The figures shown, one row each, top to bottom: label, and the figure's
-- copper(figures) or its text(figures), from the frame figures. A row with a
-- `group` is shown only while that group is (see ns.setFrameRowsShown), and
-- one with `available` only while available(figures) is true, given the
-- figures last shown (nil before the first). With no session a row is left
-- out, unless it is `withoutSession`: every other figure would be 0. Every
-- row's text is read, shown or not. A row with `labelText` has a label that
-- changes, cut short to `labelWidth` or else LABEL_WIDTH. Hovering a row says
-- its amount in full and what it is, `about`, or what its tooltip(GameTooltip,
-- figures) adds. The compact and live layouts show only rows with `compact`
-- set, under the rest; their tooltip shows them all.
local ROWS = {
  {
    label = "Active time", text = function(f) return ns.activeTimeText(f.activeTime) end,
    about = "How long the session has run, pauses left out. Every figure per hour goes by it.",
  },
  {
    label = "Raw gold", group = "parts", copper = function(f) return f.rawGold end,
    about = "The coin you looted.",
  },
  {
    label = "Looted item value", group = "parts", copper = function(f) return f.lootedItemValue end,
    about = "The items you looted, at Kezan's item values.",
  },
  -- Reals (UI/Reals.lua), in the total, only while the session has any.
  {
    label = "Reals", group = "reals",
    available = function(f) return f ~= nil and ns.Currency.hasReals(f) end,
    text = function(f) return ns.Currency.hasReals(f) and ns.realsText(f) or "" end,
    about = "The Reals the session brought, at your crate rate or the value you gave one. The total counts them.",
  },
  {
    label = "Total", copper = function(f) return f.total end,
    about = "Everything the session brought, before costs.",
    tooltip = function(tooltip, f)
      tooltip:AddDoubleLine("Raw gold", ns.signedMoneyText(f.rawGold), 1, 0.82, 0, 1, 1, 1)
      tooltip:AddDoubleLine("Looted item value", ns.signedMoneyText(f.lootedItemValue), 1, 0.82, 0, 1, 1, 1)
    end,
  },
  {
    label = "GPH", copper = function(f) return f.gph end, isRate = true,
    about = "Gold per hour: the total over the active time, before costs.",
  },
  -- The recent rate: GPH over the last 10 minutes of active time.
  {
    label = "Last 10 min", group = "recent", copper = function(f) return f.recentGph end, isRate = true,
    about = "GPH over the last 10 minutes of active time: how the farm goes now.",
  },
  {
    label = "GPH w/o top drop", group = "withoutTop", copper = function(f) return f.gphWithoutTop end, isRate = true,
    about = "GPH without its most valuable single drop, so that one lucky drop doesn't hide what the farm pays.",
  },
  -- Costs: spending and consumables used, so that Total less Costs is
  -- net gold.
  {
    label = "Costs", group = "costs", copper = function(f) return f.spent + f.consumedValue end,
    about = "What you spent and the consumables you used, taken off the total for net gold.",
    tooltip = function(tooltip, f)
      tooltip:AddDoubleLine("Spending", ns.signedMoneyText(f.spent), 1, 0.82, 0, 1, 1, 1)
      tooltip:AddDoubleLine("Consumables used", ns.signedMoneyText(f.consumedValue), 1, 0.82, 0, 1, 1, 1)
    end,
  },
  {
    label = "Net GPH", group = "costs", copper = function(f) return f.netGph end, isRate = true,
    about = "Gold per hour after costs: what the farm really pays.",
  },
  -- XP per hour (Game/Experience.lua), below the level cap only.
  {
    label = "XP per hour", group = "xp",
    available = function() return ns.isGainingExperience() end,
    text = function(f) return ns.experienceText(f.activeTime) end,
    about = "The experience gained over the active time, and how long the next level takes at that rate.",
  },
  -- The first watched item's dry streak (UI/Watch.lua), only while an item
  -- is watched; cut short to the frame's width.
  {
    label = "Watched", group = "watched", fitted = true,
    available = function() return ns.tracker ~= nil and ns.tracker:hasWatched() end,
    text = function() return ns.watchedFrameText() end,
    about = "The first item you watch, and how long you have gone without it. Mobs, Nodes and Items have the rest.",
  },
  -- The copies of a dungeon entered this hour (UI/Runs.lua), only in a
  -- dungeon and up to an hour after.
  {
    label = "Dungeons this hour", group = "dungeonHour", withoutSession = true,
    labelText = function() return ns.dungeonHourLabel() end,
    available = function() return ns.tracker ~= nil and ns.tracker:dungeonHour() ~= nil end,
    text = function() return ns.dungeonHourText() end,
    tooltip = function(tooltip) ns.addDungeonHourLines(tooltip) end,
  },
  -- The session set aside (UI/SetAside.lua), only while there is one. It
  -- has no setting and is in every layout, so that it isn't forgotten.
  {
    label = "Set aside", compact = true, labelWidth = 130, withoutSession = true,
    labelText = function() return ns.setAsideLabel() end,
    available = function() return ns.tracker ~= nil and ns.tracker:sessionAside() ~= nil end,
    text = function() return ns.setAsideText() end,
    tooltip = function(tooltip) ns.addSetAsideLines(tooltip) end,
  },
}

-- A row's figure as text, short: a rate is marked while the session has a
-- price to check, which the line under the title says.
local function textOf(row, figures)
  if row.copper then
    local isMarked = row.isRate and ns.tracker and ns.tracker:isDoubtful()
    return ns.shortMoneyText(row.copper(figures)) .. (isMarked and ns.CHECK_MARK or "")
  end
  return row.text(figures)
end

-- A row's label now: its own, or what labelText() gives when it has one.
local function labelOf(row)
  return row.labelText and row.labelText() or row.label
end

-- The optional row groups, each with the KezanDB.frame key that hides it.
-- The costs rows keep the key they had when the row was called Spent.
local ROW_GROUPS = {
  parts = "hideParts",
  costs = "hideSpending",
  withoutTop = "hideWithoutTop",
  recent = "hideRecent",
  xp = "hideExperience",
  reals = "hideReals",
  watched = "hideWatched",
  dungeonHour = "hideDungeonHour",
}

-- KezanDB.frame: { shown, point, relativePoint, x, y, and hideSpending
-- (the costs rows), hideParts (raw gold and looted item value),
-- hideWithoutTop, hideRecent, hideExperience, hideReals, hideWatched and
-- hideDungeonHour, true when those rows are hidden, locked, true when the
-- frame can't be dragged, layout, "compact" or "live" for those layouts, and
-- scale, absent for 1 (UI/Windows.lua) }. An optional table, filled with
-- defaults on first use; no schema change. A table saved before the row
-- toggles, the lock, the layouts or the scale has none of those keys, so
-- every row shows, the frame moves, its layout is Full and its scale is 1.
-- A new save starts with some rows hidden (newSave, Kezan.lua).
local function frameLayout()
  return ns.savedTable("frame", DEFAULT_LAYOUT)
end

local frame -- built at ADDON_LOADED
local stateText, warning, pricedBy, openButton
-- Per row, in ROWS order: { label, value, shown } font strings, and
-- whether the row is shown.
local rowTexts = {}
-- The buttons of each layout, by command: buttons.full and
-- buttons.compact, which the live layout shares.
local buttons = { full = {}, compact = {} }
-- The regions not every layout shows: Full's, the top line Compact and Live
-- share, and Compact's second line.
local fullRegions, topLineRegions, compactRegions = {}, {}, {}
-- The font strings of the compact layout's two lines.
local compact = {}
-- What the live layout shows under its top line (UI/LiveView.lua).
local liveView
-- While the frame asks whether to stop: the id of the session it asks
-- about (tracker:currentId); false otherwise.
local confirmingStop = false
-- The figures last shown, for the compact layout's tooltip.
local lastFigures
-- What the regions were last laid out for: whether there was a session, and
-- whether the priced-by line warned.
local laidOutFor = {}

local function isCompact()
  return frameLayout().layout == COMPACT
end

local function isLive()
  return frameLayout().layout == LIVE
end

-- Whether the layout has Compact's top line and small buttons.
local function hasTopLine()
  return isCompact() or isLive()
end

-- Shows the named buttons of the layout shown, hiding the rest: side by
-- side along the bottom in Full, small along the right of the top line
-- in Compact and Live, left of the open button.
local function showButtons(names)
  for _, set in pairs(buttons) do
    for _, button in pairs(set) do
      button:Hide()
    end
  end
  if hasTopLine() then
    for index, name in ipairs(names) do
      local button = buttons.compact[name]
      local fromRight = (#names - index) * (COMPACT_BUTTON_WIDTH + COMPACT_BUTTON_GAP)
        + COMPACT_OPEN_BUTTON_ROOM
      button:ClearAllPoints()
      button:SetPoint("TOPRIGHT", -COMPACT_PADDING - fromRight, -COMPACT_PADDING)
      button:Show()
    end
    return
  end
  local width = (WIDTH - 2 * PADDING - BUTTON_GAP * (#names - 1)) / #names
  for index, name in ipairs(names) do
    local button = buttons.full[name]
    button:SetWidth(width)
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", PADDING + (index - 1) * (width + BUTTON_GAP), PADDING)
    button:Show()
  end
end

-- The priced-by line's colour: grey, as a note, unless it warns.
local PRICED_BY_COLOR = { r = 0.6, g = 0.6, b = 0.6 }

-- True while the frame is laid out only to learn how high it is with a
-- session (heightWithSession).
local isMeasuring = false

local function hasSession()
  return isMeasuring or lastFigures ~= nil and lastFigures.state ~= "none"
end

-- Fills the priced-by line, in the stale colour when it warns, and returns
-- whether it does.
local function updatePricedBy()
  local text, isWarning = ns.pricedByText()
  local color = isWarning and ns.PRICING_COLORS.stale or PRICED_BY_COLOR
  pricedBy.text:SetText(text)
  pricedBy.text:SetTextColor(color.r, color.g, color.b)
  return isWarning == true
end

local function isGroupShown(group)
  return group == nil or not frameLayout()[ROW_GROUPS[group]]
end

-- Whether a row applies now, whatever the layout: its group is shown, it is
-- available, and there is a session or it needs none.
local function isRowOn(row)
  return isGroupShown(row.group) and (row.available == nil or row.available(lastFigures))
    and (row.withoutSession or hasSession())
end

-- Whether a row is shown in the layout shown.
local function isRowShown(row)
  return isRowOn(row) and (row.compact or not hasTopLine())
end

-- Fills the top line of Compact and Live: the state and active time.
local function updateTopLine(figures)
  if confirmingStop then
    compact.state:SetText("Stop the session?")
    compact.state:SetTone("value")
    compact.time:SetText("")
  else
    compact.state:SetText(STATE_LABELS[figures.state])
    compact.state:SetTone(STATE_TONES[figures.state])
    compact.time:SetText(figures.state == "none" and "" or ns.activeTimeText(figures.activeTime))
  end
end

-- Fills the compact layout's second line: the total and GPH, net GPH while
-- the costs rows are shown, shortened to fit. Marked while they rest on a
-- price to check, which its tooltip and the main window name.
local function updateCompact(figures)
  local isNet = isGroupShown("costs")
  local rate = figures.gph
  if isNet then
    rate = figures.netGph
  end
  compact.totalValue:SetText(ns.shortMoneyText(figures.total))
  local isToCheck = ns.tracker:isDoubtful()
  compact.totalValue:SetTone(isToCheck and "warning" or ns.moneyTone(figures.total))
  compact.gphLabel:SetText(isNet and "Net GPH" or "GPH")
  compact.gphValue:SetText(ns.shortMoneyText(rate) .. (isToCheck and ns.CHECK_MARK or ""))
  compact.gphValue:SetTone(isToCheck and "warning" or ns.moneyTone(rate))
end

-- The free bag slots and the bags' worth, while their setting is on
-- (Game/Bags.lua), on the frame's tooltips.
local function addBagsLine()
  local line = ns.bagsLine()
  if line then
    GameTooltip:AddLine(line, 1, 1, 1)
  end
end

-- The tooltip of the compact frame and of the live one's headline, `owner`:
-- what the full layout shows, every row on.
local function showFiguresTooltip(owner)
  if not lastFigures then
    return
  end
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:SetText("Kezan")
  local text, isWarning = ns.pricedByText()
  local color = isWarning and ns.PRICING_COLORS.stale or PRICED_BY_COLOR
  GameTooltip:AddLine(text, color.r, color.g, color.b, true)
  for _, row in ipairs(ROWS) do
    if isRowOn(row) then
      GameTooltip:AddDoubleLine(labelOf(row), textOf(row, lastFigures), 1, 0.82, 0, 1, 1, 1)
    end
  end
  addBagsLine()
  GameTooltip:Show()
end

-- The pinned goal's line (UI/Sections/Goals.lua), at the foot of the frame: above
-- the buttons in Full, under the rows in the others. It has the goal's name,
-- and "640g / 1000g · 6h 20m" at the right, in whole gold. With no goal pinned there is no
-- line, and no room is kept for it.
local goalLine -- { label, value, shown }, made by buildGoalLine

local function buildGoalLine()
  local label = ns.text(frame, "label")
  local value = ns.text(frame, "value")
  value:SetJustifyH("RIGHT")
  label:SetJustifyH("LEFT")
  label:SetWordWrap(false)
  label:Hide()
  value:Hide()
  goalLine = { label = label, value = value, shown = false }
end

-- Puts the goal line at the foot of the layout shown.
local function placeGoalLine()
  local padding = hasTopLine() and COMPACT_PADDING or PADDING
  local y = hasTopLine() and COMPACT_PADDING or PADDING + BUTTON_HEIGHT + 6
  goalLine.value:ClearAllPoints()
  goalLine.value:SetPoint("BOTTOMRIGHT", -padding, y)
  goalLine.label:ClearAllPoints()
  goalLine.label:SetPoint("BOTTOMLEFT", padding, y)
  goalLine.label:SetPoint("BOTTOMRIGHT", goalLine.value, "BOTTOMLEFT", -6, 0)
end

-- Fills the goal line from the pinned goal and shows or hides it, making
-- the frame a row taller or shorter as the line comes or goes. laidOut is
-- true right after layOutRows has sized the frame without the line.
local function updateGoalLine(laidOut)
  local entry = ns.pinnedGoal and ns.pinnedGoal()
  local shown = entry ~= nil
  if entry then
    goalLine.label:SetText(entry.name)
    goalLine.value:SetText(ns.Goals.progressText(entry, ns.wholeMoneyText))
  end
  goalLine.label:SetShown(shown)
  goalLine.value:SetShown(shown)
  if laidOut then
    placeGoalLine()
    if shown then
      frame:SetHeight(frame:GetHeight() + ROW_HEIGHT)
    end
  elseif shown ~= goalLine.shown then
    frame:SetHeight(frame:GetHeight() + (shown and ROW_HEIGHT or -ROW_HEIGHT))
  end
  goalLine.shown = shown
end

local layOutRows, applyLayout

local function update()
  local tracker = ns.tracker
  -- No tracker when building it failed: that error was reported once, and
  -- the frame doesn't repeat it at every update.
  if not tracker then
    return
  end
  ns.refreshTracker()
  local figures = tracker:frameFigures()
  lastFigures = figures
  local isWarning = updatePricedBy()
  if laidOutFor.session ~= hasSession() or laidOutFor.warning ~= isWarning then
    laidOutFor.warning = isWarning
    applyLayout()
  end
  if tracker:currentId() ~= confirmingStop then
    -- The session asked about was stopped some other way, such as
    -- /kz stop, maybe with another started since: the question is not
    -- about that one.
    confirmingStop = false
  end
  for index, row in ipairs(ROWS) do
    -- A row that has become available or unavailable, such as XP per hour
    -- at the level cap, lays the rows out again.
    if isRowShown(row) ~= rowTexts[index].shown then
      layOutRows()
    end
    rowTexts[index].value:SetText(textOf(row, figures))
    if row.copper then
      rowTexts[index].value:SetTone(ns.moneyTone(row.copper(figures)))
    end
    if row.labelText then
      rowTexts[index].label:SetText(labelOf(row))
    end
  end
  warning.unreadableLines = figures.unreadableLines
  warning:SetShown(figures.unreadableLines > 0)
  if confirmingStop then
    stateText:SetText("Stop the session?")
    stateText:SetTone("value")
    showButtons({ "confirmStop", "cancelStop" })
  else
    stateText:SetText(STATE_LABELS[figures.state])
    stateText:SetTone(STATE_TONES[figures.state])
    showButtons(figures.commands)
  end
  if hasTopLine() then
    updateTopLine(figures)
  end
  if isCompact() then
    updateCompact(figures)
    if GameTooltip:GetOwner() == frame then
      showFiguresTooltip(frame)
    end
  elseif isLive() then
    liveView:update(figures)
  end
  updateGoalLine()
end

local function onButton(name)
  if name == "stop" then
    confirmingStop = ns.tracker:currentId() or false
  elseif name == "confirmStop" then
    -- Only the session asked about, should another have started since
    -- the frame last updated.
    local asked = confirmingStop
    confirmingStop = false
    if asked then
      ns.stopSessionAndShowDetail(asked)
    end
  elseif name == "cancelStop" then
    confirmingStop = false
  else
    ns.sessionCommands[name]()
  end
  update()
end

-- Places the rows shown one under another, hides the rest, and sizes the
-- frame to fit them: in Full, below the title row and the priced-by line
-- and above the buttons; in Compact, below its two lines; in Live, below
-- the live view. With no session, Full has no priced-by line unless it warns,
-- and the other two have their top line alone.
function layOutRows()
  local isSmall = hasTopLine()
  local padding = isSmall and COMPACT_PADDING or PADDING
  local shown = 0
  -- The first row's top, and what is under the last row.
  local hasPricedBy = hasSession() or laidOutFor.warning == true
  local rowsTop, foot = PADDING + (hasPricedBy and 2 or 1) * ROW_HEIGHT + 4, 6 + BUTTON_HEIGHT + PADDING
  if isSmall then
    rowsTop = COMPACT_PADDING + COMPACT_BUTTON_HEIGHT + 2
    if hasSession() then
      rowsTop = rowsTop + (isLive() and ns.LiveView.HEIGHT + 4 or ROW_HEIGHT)
    end
    foot = COMPACT_PADDING
  end
  pricedBy:SetShown(hasPricedBy and not isSmall)
  for index, row in ipairs(ROWS) do
    local texts = rowTexts[index]
    local isShown = isRowShown(row)
    texts.shown = isShown
    texts.label:SetShown(isShown)
    texts.value:SetShown(isShown)
    texts.hover:SetShown(isShown)
    if isShown then
      local top = -rowsTop - ROW_HEIGHT * shown
      shown = shown + 1
      texts.label:SetPoint("TOPLEFT", padding, top)
      texts.value:SetPoint("TOPRIGHT", -padding, top)
    end
  end
  frame:SetHeight(rowsTop + ROW_HEIGHT * shown + foot)
  updateGoalLine(true)
end

-- Shows the regions of the layout chosen, hides the others', sizes the
-- frame and the open button for it, and lays the rows out for it.
function applyLayout()
  laidOutFor.session = hasSession()
  local isCompactShown, isSmall = isCompact(), hasTopLine()
  local width = isCompactShown and COMPACT_WIDTH or WIDTH
  if isLive() then
    width = ns.LiveView.WIDTH + 2 * COMPACT_PADDING
  end
  frame:SetWidth(width)
  local openSize = isSmall and COMPACT_OPEN_BUTTON_SIZE or OPEN_BUTTON_SIZE
  local padding = isSmall and COMPACT_PADDING or PADDING
  openButton:SetSize(openSize, openSize)
  openButton:ClearAllPoints()
  openButton:SetPoint("TOPRIGHT", -padding, -padding)
  for _, region in ipairs(fullRegions) do
    region:SetShown(not isSmall)
  end
  for _, region in ipairs(topLineRegions) do
    region:SetShown(isSmall)
  end
  for _, region in ipairs(compactRegions) do
    region:SetShown(isCompactShown and hasSession())
  end
  liveView.frame:SetShown(isLive() and hasSession())
  warning:ClearAllPoints()
  if isSmall then
    warning:SetPoint("LEFT", compact.time, "RIGHT", 4, 0)
  else
    warning:SetPoint("RIGHT", stateText, "LEFT", -4, 0)
  end
  if not isCompactShown and GameTooltip:GetOwner() == frame then
    GameTooltip:Hide()
  end
  layOutRows()
end

local function isLocked()
  return frameLayout().locked == true
end

-- Puts the frame at its saved place and in its saved scale. One saved by
-- another point than a top corner, as Kezan 0.7 and earlier did, was saved for
-- the frame with its rows: `height` is that height, in the frame's units.
local function placeAtSaved(height)
  local saved = frameLayout()
  local scale = ns.savedScale(saved)
  if saved.point ~= "TOPLEFT" and saved.point ~= "TOPRIGHT" then
    ns.placeByTopCorner(saved, frame:GetWidth() * scale, height * scale)
  end
  ns.placeWindow(frame, saved, scale)
end

-- How high the frame is while a session runs: what it is now, or would be.
local function heightWithSession()
  isMeasuring = true
  layOutRows()
  local height = frame:GetHeight()
  isMeasuring = false
  layOutRows()
  return height
end

-- Saves where the frame was dragged to.
local function savePosition()
  ns.savePlace(frame, frameLayout())
  placeAtSaved(frame:GetHeight())
end

-- The priced-by line's tooltip: the line in full, should it be cut short,
-- and what it means.
local function showPricedByTooltip(owner)
  local tracker = ns.tracker
  local priceSource, noPriceAddon = tracker:priceSource()
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:SetText(owner.text:GetText())
  if priceSource == "none" then
    GameTooltip:AddLine(noPriceAddon and ("%s Kezan reads %s."):format(noPriceAddon, ns.priceAddonNames())
      or "The price source is set to None.", 1, 1, 1, true)
    GameTooltip:AddLine("Every item takes its vendor value.", 1, 1, 1, true)
  else
    local source, cut = ns.priceSourceLabel(priceSource), tracker:ahCut()
    local text = ("AH values come from %s, with no AH cut taken."):format(source)
    if cut > 0 then
      text = ("AH values come from %s, net of the %d%% AH cut"):format(source, cut)
      if tracker:consumableValue() == ns.Valuation.BUYING_PRICE then
        text = text .. "; consumables used are valued at their buying price, with no cut"
      end
      text = text .. "."
    end
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:AddLine(ns.staleText, 1, 1, 1, true)
    local counts, toCheck = tracker:pricingCounts()
    if toCheck > 0 then
      GameTooltip:AddLine("To check: a price that looks like one absurd listing. The session's detail names it.",
        1, 1, 1, true)
    end
    if (counts.noPrice or 0) > 0 then
      GameTooltip:AddLine(ns.withoutPriceText(counts.noPrice, (counts.ah or 0) + (counts.stale or 0)), 1, 1, 1, true)
    end
    local credit = ns.priceSourceCredit(priceSource)
    if credit then
      GameTooltip:AddLine(credit, 0.6, 0.6, 0.6, true)
    end
  end
  GameTooltip:Show()
end

-- A row's tooltip: its amount in full, what it is made of and what it is.
local function showRowTooltip(owner, row)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:SetText(labelOf(row))
  if row.copper and lastFigures then
    local copper = row.copper(lastFigures)
    if copper then
      GameTooltip:AddLine(ns.signedMoneyText(copper), 1, 1, 1)
    elseif row.isRate then
      GameTooltip:AddLine("From a minute of active time on.", 1, 1, 1, true)
    end
  end
  if row.tooltip then
    row.tooltip(GameTooltip, lastFigures)
  end
  if row.about then
    GameTooltip:AddLine(row.about, 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

-- The region over a row that shows its tooltip. Hover only, as the
-- priced-by line's.
local function rowHover(row, label, value)
  local hover = CreateFrame("Frame", nil, frame)
  hover:SetPoint("TOPLEFT", label)
  hover:SetPoint("BOTTOMRIGHT", value)
  hover:SetMouseMotionEnabled(true)
  hover:SetMouseClickEnabled(false)
  hover:SetScript("OnEnter", function(self)
    showRowTooltip(self, row)
  end)
  hover:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return hover
end

local function build()
  frame = CreateFrame("Frame", nil, UIParent)
  frame:SetWidth(WIDTH)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  ns.panel(frame, "popup")
  ns.makeMovable(frame, savePosition, isLocked)
  -- Right-clicking the frame marks the session as a raid night, or not, and
  -- sets it aside or brings back the one set aside (UI/Raid.lua).
  frame:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" then
      ns.openSessionMenu(self)
    end
  end)

  local title = ns.text(frame, "heading")
  title:SetPoint("TOPLEFT", PADDING, -PADDING)
  title:SetText("Kezan")

  -- The open button, placed and sized for the layout by applyLayout. A
  -- button takes its own clicks, so right-clicking it opens the settings,
  -- not the frame's session menu. Its tooltip leaves out the minimap
  -- button's session figures, which the frame already shows.
  openButton = CreateFrame("Button", nil, frame)
  openButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  openButton:SetNormalTexture(ns.kezanIcon)
  openButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  openButton:SetScript("OnClick", function(_, mouseButton)
    ns.onKezanClick(mouseButton)
  end)
  openButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Kezan")
    addBagsLine()
    ns.addKezanClickLines(GameTooltip)
    GameTooltip:Show()
  end)
  openButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  stateText = ns.text(frame, "value")
  stateText:SetPoint("TOPRIGHT", openButton, "TOPLEFT", -4, -2)

  -- The warning mark: some loot lines arrived unreadable, so the totals
  -- may be low. Its tooltip says how many.
  warning = CreateFrame("Frame", nil, frame)
  warning:SetSize(14, ROW_HEIGHT)
  warning:SetPoint("RIGHT", stateText, "LEFT", -4, 0)
  local mark = ns.text(warning, "heading")
  mark:SetAllPoints()
  mark:SetText("!")
  mark:SetTextColor(1, 0.2, 0.2)
  warning:EnableMouse(true)
  warning:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(("%s couldn't be read."):format(ns.countText(self.unreadableLines or 0, "loot line")))
    GameTooltip:AddLine("The totals may be low.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  warning:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  -- The priced-by line, under the title, its tooltip on hover.
  pricedBy = CreateFrame("Frame", nil, frame)
  pricedBy:SetPoint("TOPLEFT", PADDING, -PADDING - ROW_HEIGHT - 2)
  pricedBy:SetSize(WIDTH - 2 * PADDING, ROW_HEIGHT)
  pricedBy.text = ns.text(pricedBy, "value")
  pricedBy.text:SetAllPoints()
  pricedBy.text:SetJustifyH("LEFT")
  pricedBy.text:SetWordWrap(false)
  -- Hover only: clicks pass through to the frame, so that it can still be
  -- dragged by the line.
  pricedBy:SetMouseMotionEnabled(true)
  pricedBy:SetMouseClickEnabled(false)
  pricedBy:SetScript("OnEnter", showPricedByTooltip)
  pricedBy:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  fullRegions = { title, stateText }

  -- The compact layout's top line, the state and the active time, level
  -- with its buttons, and its second line, the total on the left and GPH
  -- on the right.
  local lineTop = -COMPACT_PADDING - (COMPACT_BUTTON_HEIGHT - ROW_HEIGHT) / 2
  compact.state = ns.text(frame, "label")
  compact.state:SetPoint("TOPLEFT", COMPACT_PADDING, lineTop - 2)
  compact.time = ns.text(frame, "value")
  compact.time:SetPoint("LEFT", compact.state, "RIGHT", 6, 0)
  local secondTop = -COMPACT_PADDING - COMPACT_BUTTON_HEIGHT - 2
  compact.totalLabel = ns.text(frame, "label")
  compact.totalLabel:SetPoint("TOPLEFT", COMPACT_PADDING, secondTop)
  compact.totalLabel:SetText("Total")
  compact.totalValue = ns.text(frame, "value")
  compact.totalValue:SetPoint("LEFT", compact.totalLabel, "RIGHT", 4, 0)
  compact.gphValue = ns.text(frame, "value")
  compact.gphValue:SetPoint("TOPRIGHT", -COMPACT_PADDING, secondTop)
  compact.gphValue:SetJustifyH("RIGHT")
  compact.gphLabel = ns.text(frame, "label")
  compact.gphLabel:SetPoint("RIGHT", compact.gphValue, "LEFT", -4, 0)
  topLineRegions = { compact.state, compact.time }
  compactRegions = { compact.totalLabel, compact.totalValue, compact.gphLabel, compact.gphValue }

  liveView = ns.LiveView.new(frame, showFiguresTooltip)
  liveView.frame:SetPoint("TOPLEFT", COMPACT_PADDING, -COMPACT_PADDING - COMPACT_BUTTON_HEIGHT - 2)

  for index, row in ipairs(ROWS) do
    local label = ns.text(frame, "label")
    label:SetText(row.label)
    local value = ns.text(frame, "value")
    value:SetJustifyH("RIGHT")
    -- A fitted row's text ends in "..." rather than run over its label.
    if row.fitted then
      value:SetWidth(WIDTH - 2 * PADDING - label:GetStringWidth() - 6)
      value:SetWordWrap(false)
    end
    if row.labelText then
      label:SetWidth(row.labelWidth or LABEL_WIDTH)
      label:SetJustifyH("LEFT")
      label:SetWordWrap(false)
    end
    rowTexts[index] = { label = label, value = value, hover = rowHover(row, label, value) }
  end

  for name, label in pairs(BUTTON_LABELS) do
    local kind = MAIN_BUTTONS[name] and "main" or "normal"
    local button = ns.button(frame, kind)
    button:SetHeight(BUTTON_HEIGHT)
    button:SetText(label)
    button:SetScript("OnClick", function()
      onButton(name)
    end)
    buttons.full[name] = button

    local small = ns.button(frame, kind)
    small:SetSize(COMPACT_BUTTON_WIDTH, COMPACT_BUTTON_HEIGHT)
    small:SetText(label)
    small:SetScript("OnClick", function()
      onButton(name)
    end)
    buttons.compact[name] = small
  end
  buildGoalLine()
  applyLayout()

  -- Hovering the compact frame shows every figure.
  frame:SetScript("OnEnter", function()
    if isCompact() then
      showFiguresTooltip(frame)
    end
  end)
  frame:SetScript("OnLeave", function()
    if GameTooltip:GetOwner() == frame then
      GameTooltip:Hide()
    end
  end)

  -- OnUpdate runs only while the frame is shown, so a hidden frame costs
  -- nothing.
  local sinceUpdate = 0
  frame:SetScript("OnUpdate", function(_, elapsed)
    sinceUpdate = sinceUpdate + elapsed
    if sinceUpdate >= UPDATE_SECONDS then
      sinceUpdate = 0
      update()
    end
  end)
  frame:SetScript("OnShow", update)

  placeAtSaved(heightWithSession())
  frame:Hide()
end

-- The one way to show or hide the frame, for /kz show and hide and the
-- settings toggle. The choice is saved. Call it after ADDON_LOADED.
function ns.setFrameShown(shown)
  frameLayout().shown = shown and true or false
  if frame then
    frame:SetShown(shown)
  end
end

-- Whether the frame is set to be shown. Call it after ADDON_LOADED.
function ns.isFrameShown()
  return frameLayout().shown
end

-- Shows or hides a group of the frame's optional rows, for the settings:
-- "costs" (Costs and Net GPH), "parts" (Raw gold and Looted item value),
-- "withoutTop" (GPH w/o top drop), "recent"
-- (Last 10 min), "xp" (XP per hour), "reals" (Reals), "watched"
-- (Watched) or "dungeonHour" (the dungeon's copies this hour). The choice
-- is saved. Call it after ADDON_LOADED.
function ns.setFrameRowsShown(group, shown)
  frameLayout()[ROW_GROUPS[group]] = not shown or nil
  if frame then
    layOutRows()
  end
end

-- Whether a group of the frame's optional rows is shown. Call it after
-- ADDON_LOADED.
function ns.areFrameRowsShown(group)
  return isGroupShown(group)
end

-- Switches the frame's layout, "full", "compact" or "live", for the settings.
-- The choice is saved. Call it after ADDON_LOADED.
function ns.setFrameLayout(layout)
  frameLayout().layout = (layout == COMPACT or layout == LIVE) and layout or nil
  if frame then
    applyLayout()
    if frame:IsShown() then
      update()
    end
  end
end

-- The frame's layout: "full", "compact" or "live". Call it after
-- ADDON_LOADED.
function ns.frameLayoutChoice()
  return hasTopLine() and frameLayout().layout or "full"
end

-- Locks the frame in place, so that it can't be dragged, or frees it, for
-- the settings. The choice is saved. Call it after ADDON_LOADED.
function ns.setFrameLocked(locked)
  frameLayout().locked = locked and true or nil
end

-- Whether the frame is locked in place. Call it after ADDON_LOADED.
function ns.isFrameLocked()
  return isLocked()
end

-- Sizes the frame, for the settings: percent, 100 for its own size. The
-- choice is saved. Call it after ADDON_LOADED.
function ns.setFrameScale(percent)
  ns.saveScale(frameLayout(), percent)
  if frame then
    placeAtSaved(heightWithSession())
  end
end

-- The frame's scale, as a share. Call it after ADDON_LOADED.
function ns.frameScale()
  return ns.savedScale(frameLayout())
end

-- Puts the frame back at its default place and scale, locked or not, and
-- saves it there. Call it after ADDON_LOADED.
function ns.resetFramePosition()
  local saved = frameLayout()
  saved.point, saved.relativePoint = DEFAULT_LAYOUT.point, DEFAULT_LAYOUT.relativePoint
  saved.x, saved.y, saved.scale = DEFAULT_LAYOUT.x, DEFAULT_LAYOUT.y, nil
  if frame then
    placeAtSaved(heightWithSession())
  end
end

ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  build()
  ns.setFrameShown(ns.isFrameShown())
end)

ns.addCommand("show", "show the small frame on screen", function()
  ns.setFrameShown(true)
end)

ns.addCommand("hide", "hide it", function()
  ns.setFrameShown(false)
  ns.print("Frame hidden. /kz show brings it back.")
end)
