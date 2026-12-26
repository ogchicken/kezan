-- In-game layer: the main window. A movable window of sections, one of them
-- shown at a time in its content pane, and the way to pick between them
-- (UI/Navigation.lua). The window knows only what each section registers: an
-- id, a label and a function that fills its pane. Its title bar names the
-- section, or what the section says of itself, and has the buttons the
-- section puts there, one that opens Kezan's category in the game's Settings
-- (UI/Settings.lua) and the coin, whose menu has the designs. What it looks
-- like and where each part is comes from the design chosen (UI/Design.lua),
-- and changes with it at once.
--
-- The window is built on first open, not at load, and each section's pane when
-- the section is first shown: all of them at once would hold the game up for a
-- moment, as at the first Stop. The window's position is saved in
-- KezanDB.mainWindow. /kz, or /kz open, toggles it. The grip in its bottom right
-- corner drags it taller, never narrower or wider, since a design lays its
-- tables out for one width; the height is saved too, and Reset positions puts
-- it back to the design's. The settings have a scale for it. The window is
-- never higher than the screen, nor larger than fits on it, whatever is saved,
-- so that its foot and the grip can be reached; what is saved stays, for a
-- larger screen.
--
-- For other modules:
--   ns.addMainWindowSection(id, label, buildPane) adds a section. Call it
--     at file load, before the window is built. The sections are listed
--     in SECTION_ORDER's order, whatever the file load order; a section not
--     in it comes after, in the order added. The first is selected until
--     another is opened. buildPane(pane), when given, runs once, when the
--     section is first shown.
--   ns.toggleMainWindow() opens the window on the selected section, or
--     closes it.
--   ns.openMainWindow(id) opens the window on section `id`, or on the
--     selected section when `id` is nil.
--   ns.mainWindowSection() is the id of the section selected, nil before
--     the window is built.
--   ns.setMainWindowTitle(id, text, state, tone, time) has the title bar read
--     `text` while section `id` is shown, then `time`, then `state` in the
--     tone named (UI/Design.lua), the last two nil for none; a nil text puts
--     its label back. A long text is cut short, never the time or the state.
--   ns.setMainWindowFoot(id, text) has the window's foot say `text`, nil for
--     nothing, while section `id` is shown. False in a design with no foot:
--     the section then finds room for it itself.
--   ns.placeActions(buttons) puts a section's buttons, those of the list that
--     are shown, side by side where the design has room for them: in the
--     title bar, or in the window's foot. In the foot they are left to right.
--   ns.resetPositions() puts the frame and the main window back at their
--     default places and scales, for the settings' Reset positions and
--     /kz reset.
--   ns.setMainWindowScale(percent) sizes the window, for the settings, and
--     saves it; ns.mainWindowScale() is the scale chosen, as a share.
--   ns.scaleWithMainWindow(frame) gives a small window that belongs to the
--     main one the scale that one is shown in.

local _, ns = ...

local Art = ns.Art

local MAX_HEIGHT = 1200
-- What the window leaves free of the screen's height, and of its width.
local SCREEN_MARGIN = 8
local BUTTON_HEIGHT = 24
local SETTINGS_WIDTH = 70
local BUTTON_GAP = 6
-- Between the title and what the section's state is.
local STATE_GAP = 14
-- Between the title's text and its time. A title in slanted or curled
-- letters may reach past its measured width.
local TIME_GAP = 8
-- What the coin's side, the Settings button and the cross take of the title
-- bar; and the title's room beside the tabs in it.
local TITLE_MARGINS, TABS_TITLE_ROOM = 140, 330
-- The foot of a design with room for buttons there.
local FOOT_HEIGHT = 44

-- The light on the title bar.
local BAND_TOP = { r = 0.42, g = 0.26, b = 0.1, a = 0.75 }
local BAND_FOOT = { r = 0.42, g = 0.26, b = 0.1, a = 0 }

local DEFAULT_POSITION = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }

-- KezanDB.mainWindow: { point, relativePoint, x, y, height = <px or nil>,
-- scale = <share or nil> }. An optional table, filled with defaults on first
-- use; height, absent until the window is first resized, is the design's, and
-- scale, absent until the player picks one, is 1 (UI/Windows.lua); no schema
-- change.
local function windowLayout()
  return ns.savedTable("mainWindow", DEFAULT_POSITION)
end

-- The sections' order, top to bottom, by id.
local SECTION_ORDER = {
  "session", "bags", "history", "zones", "dungeons", "mobs", "nodes", "items", "raids", "sales", "ledger",
  "gold", "goals", "records", "values",
}

-- Each section: { id, label, buildPane, added, pane, title, time, state, tone,
-- foot, actionsWidth };
-- pane exists once the section was first shown.
local sections = {}
local selected -- the selected section's id; the first section's until changed

local window, content, nav -- built on first open
local titleText, timeText, stateText, footText, settingsButton, closeButton

local function findSection(id)
  for _, section in ipairs(sections) do
    if section.id == id then
      return section
    end
  end
  return nil
end

-- How wide the title can be with no buttons of the section's beside it.
local function titleRoom()
  local design = ns.design()
  if design.nav == "tabs" then
    return TABS_TITLE_ROOM
  end
  return design.window.width - TITLE_MARGINS - math.max(design.coin, design.nav == "rail" and design.navWidth or 0)
end

local function showTitle()
  local section = findSection(selected)
  -- With tabs in the title bar, the tab names the section already.
  local label = ns.design().nav ~= "tabs" and section.label or ""
  titleText:SetText(section.title or label)
  local time, state = section.title and section.time, section.title and section.state
  timeText:SetText(time or "")
  stateText:SetText(state or "")
  stateText:SetTone(section.tone or "dim")
  footText:SetText(section.foot or "")
  -- What the buttons, the time and the state leave a long title.
  local room = titleRoom() - (section.actionsWidth or 0)
    - (time and timeText:GetStringWidth() + TIME_GAP or 0) - (state and stateText:GetStringWidth() + STATE_GAP or 0)
  titleText:SetWidth(0)
  titleText:SetWidth(math.max(40, math.min(titleText:GetStringWidth() + 1, room)))
end

local function buildPane(section)
  local pane = CreateFrame("Frame", nil, content)
  pane:SetAllPoints()
  pane:Hide()
  section.pane = pane
  if section.buildPane then
    section.buildPane(pane)
  end
end

-- Shows the selected section's pane and marks its entry.
local function showSelected()
  for _, section in ipairs(sections) do
    if section.id == selected and not section.pane then
      buildPane(section)
    end
    if section.pane then
      section.pane:SetShown(section.id == selected)
    end
  end
  nav:select(selected)
  showTitle()
end

local function selectSection(id)
  selected = id
  showSelected()
end

local function savePosition()
  ns.savePlace(window, windowLayout())
end

-- The scale the window is shown in: the one chosen, or less when its width or
-- the design's least height wouldn't fit on the screen.
local function shownScale(design)
  local width, height = ns.readFrame(UIParent, "GetSize")
  local scale = ns.savedScale(windowLayout())
  if not width then
    return scale
  end
  return math.min(scale, width / (design.window.width + SCREEN_MARGIN),
    height / (design.window.minHeight + SCREEN_MARGIN))
end

-- The most the window's height can be on this screen, in its own units.
local function mostHeight(design)
  local _, height = ns.readFrame(UIParent, "GetSize")
  if not height then
    return MAX_HEIGHT
  end
  local room = math.floor(height / shownScale(design)) - SCREEN_MARGIN
  return math.max(design.window.minHeight, math.min(MAX_HEIGHT, room))
end

local function shownHeight(design)
  local height = tonumber(windowLayout().height) or design.window.height
  return math.max(design.window.minHeight, math.min(mostHeight(design), height))
end

-- Gives the window its size and its place, as saved and as fits on the screen.
local function placeOnScreen(design)
  window:SetSize(design.window.width, shownHeight(design))
  window:SetResizeBounds(design.window.width, design.window.minHeight, design.window.width, mostHeight(design))
  ns.placeWindow(window, windowLayout(), shownScale(design))
end

-- The grip in the bottom right corner, as the chat frames have: dragging
-- it changes the window's height only, and saves it with the position.
local function addResizeGrip()
  window:SetResizable(true)
  local grip = CreateFrame("Button", nil, window)
  grip:SetSize(12, 12)
  grip:SetPoint("BOTTOMRIGHT", -4, 4)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      window:StartSizing("BOTTOMRIGHT")
    end
  end)
  grip:SetScript("OnMouseUp", function()
    window:StopMovingOrSizing()
    window:SetWidth(ns.design().window.width)
    windowLayout().height = math.floor(window:GetHeight() + 0.5)
    savePosition()
  end)
  grip:SetScript("OnEnter", function()
    GameTooltip:SetOwner(grip, "ANCHOR_RIGHT")
    GameTooltip:SetText("Drag to make the window taller")
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Where a section goes in the list: its place in SECTION_ORDER, or
-- after every listed one.
local function sectionPlace(section)
  for place, id in ipairs(SECTION_ORDER) do
    if id == section.id then
      return place
    end
  end
  return #SECTION_ORDER + section.added
end

-- The coin in the corner: its menu has the designs and the settings.
local function buildCoin()
  local coin = CreateFrame("Button", nil, window)
  local picture = coin:CreateTexture(nil, "ARTWORK")
  picture:SetTexture("Interface\\AddOns\\Kezan\\Media\\KezanCoin")
  picture:SetAllPoints()
  coin:SetScript("OnClick", function(self)
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(self, function(_, rootDescription)
      rootDescription:CreateTitle("Design")
      for _, design in ipairs(ns.Design.LIST) do
        rootDescription:CreateRadio(design.label, function()
          return ns.design() == design
        end, function()
          ns.Design.choose(design.id)
        end)
      end
      rootDescription:CreateDivider()
      rootDescription:CreateButton("Settings", function()
        ns.openSettings()
      end)
    end)
  end)
  coin:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Kezan " .. ns.version)
    GameTooltip:AddLine("Click to choose another design.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  coin:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return coin
end

-- The lines and lights of the title bar and the foot.
local function buildBars()
  local band = CreateFrame("Frame", nil, window)
  band:SetFrameLevel(window:GetFrameLevel())
  band:SetPoint("TOPLEFT", 3, -3)
  band:SetPoint("TOPRIGHT", -3, -3)
  Art.nine(band, "BORDER"):set("TabTop", { color = BAND_TOP, bottom = BAND_FOOT })
  local titleRule, footRule = ns.rule(window, "cover"), ns.rule(window, "cover")
  footRule:SetPoint("BOTTOMLEFT", 10, FOOT_HEIGHT + 8)
  footRule:SetPoint("BOTTOMRIGHT", -10, FOOT_HEIGHT + 8)
  ns.onDesign(function(design)
    band:SetShown(design.hasBand == true)
    band:SetHeight(design.window.title - 3)
    footRule:SetShown(design.nav == "tabs")
    titleRule:SetShown(design.nav == "list" or design.nav == "rail")
    titleRule:SetPoint("TOPLEFT", 3, -design.window.title)
    titleRule:SetPoint("TOPRIGHT", -3, -design.window.title)
  end)
end

-- Puts the window's own parts where the design has them.
local function layOut(design)
  placeOnScreen(design)
  local pane, middle = design.pane, -design.window.title / 2
  content:SetPoint("TOPLEFT", pane.left, -pane.top)
  content:SetPoint("BOTTOMRIGHT", -pane.right, pane.bottom)

  local hasFoot = design.nav == "tabs"
  if hasFoot then
    middle = middle - 8
  end
  window.coin:SetSize(design.coin, design.coin)
  local coinX = design.nav == "rail" and design.navWidth / 2 or design.coin / 2 + 10
  window.coin:SetPoint("CENTER", window, "TOPLEFT", coinX, middle - (design.coin > 50 and 6 or 0))

  closeButton:SetPoint("RIGHT", window, "TOPRIGHT", hasFoot and -14 or -10, middle)
  settingsButton:ClearAllPoints()
  titleText:ClearAllPoints()
  timeText:ClearAllPoints()
  stateText:ClearAllPoints()
  footText:SetShown(hasFoot)
  if hasFoot then
    settingsButton:SetPoint("RIGHT", window, "BOTTOMRIGHT", -22, FOOT_HEIGHT / 2 + 8)
    timeText:SetPoint("RIGHT", closeButton, "LEFT", -8, 0)
    titleText:SetPoint("RIGHT", timeText, "LEFT", -TIME_GAP, 0)
    stateText:SetPoint("RIGHT", titleText, "LEFT", -STATE_GAP, 0)
    footText:SetPoint("RIGHT", settingsButton, "LEFT", -12, 0)
  else
    settingsButton:SetPoint("RIGHT", closeButton, "LEFT", -6, 0)
    titleText:SetPoint("LEFT", window.coin, "RIGHT", design.nav == "rail" and 14 or 10, design.coin > 50 and 6 or 0)
    timeText:SetPoint("LEFT", titleText, "RIGHT", TIME_GAP, 0)
    stateText:SetPoint("LEFT", timeText, "RIGHT", STATE_GAP, 0)
  end
end

local function build()
  table.sort(sections, function(a, b)
    return sectionPlace(a) < sectionPlace(b)
  end)
  selected = selected or sections[1].id

  -- Named, because UISpecialFrames lists frames by name; Escape closes it.
  window = CreateFrame("Frame", "KezanMainWindow", UIParent)
  window:SetFrameStrata("MEDIUM")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  -- KezanDB.mainWindow keeps the position, not the game's layout cache.
  window:SetDontSavePosition(true)
  ns.panel(window, "window")
  ns.makeMovable(window, savePosition)
  -- A window just opened is over the frame and the other windows.
  window:HookScript("OnShow", window.Raise)
  window:Hide()
  table.insert(UISpecialFrames, window:GetName())

  buildBars()
  window.coin = buildCoin()
  titleText = ns.text(window, "title", "cover")
  titleText:SetWordWrap(false)
  titleText:SetJustifyH("LEFT")
  timeText = ns.text(window, "strong", "cover")
  timeText:SetWordWrap(false)
  stateText = ns.text(window, "strong", "cover")
  footText = ns.text(window, "dim", "cover")
  closeButton = ns.closeButton(window, "cover")
  settingsButton = ns.button(window, "normal", "Settings", function()
    ns.openSettings()
  end)
  settingsButton:SetSize(SETTINGS_WIDTH, BUTTON_HEIGHT)
  addResizeGrip()

  -- The page the pane is on, in a design that has one: it lies at the
  -- window's own level, under every other part.
  local page = CreateFrame("Frame", nil, window)
  page:SetFrameLevel(window:GetFrameLevel())
  ns.sheet(page, 0)
  ns.onDesign(function(design)
    page:SetPoint("TOPLEFT", (design.navWidth or 0) + 8, -design.window.title)
    page:SetPoint("BOTTOMRIGHT", -10, 10)
  end)

  content = CreateFrame("Frame", nil, window)
  ns.onDesign(layOut)
  nav = ns.Navigation.new(window, sections, function(id)
    ns.clearTrail()
    selectSection(id)
  end)
  ns.onDesign(showTitle)
  ns.onScreenChange(function()
    placeOnScreen(ns.design())
  end)
end

-- Puts the main window back at its default place, height and scale: the saved
-- layout now, so that a window not yet built opens there, and the window
-- itself if it is built.
local function resetWindowPosition()
  local saved = windowLayout()
  saved.point, saved.relativePoint = DEFAULT_POSITION.point, DEFAULT_POSITION.relativePoint
  saved.x, saved.y = DEFAULT_POSITION.x, DEFAULT_POSITION.y
  saved.height, saved.scale = nil, nil
  if window then
    placeOnScreen(ns.design())
  end
end

function ns.setMainWindowScale(percent)
  ns.saveScale(windowLayout(), percent)
  if window then
    placeOnScreen(ns.design())
  end
end

function ns.mainWindowScale()
  return ns.savedScale(windowLayout())
end

function ns.scaleWithMainWindow(frame)
  frame:SetScale(window and window:GetScale() or 1)
end

function ns.addMainWindowSection(id, label, buildPaneOf)
  table.insert(sections, { id = id, label = label, buildPane = buildPaneOf, added = #sections + 1 })
end

function ns.mainWindowSection()
  return window and selected
end

function ns.setMainWindowTitle(id, text, state, tone, time)
  local section = findSection(id)
  section.title, section.state, section.tone, section.time = text, state, tone, time
  if window and selected == id then
    showTitle()
  end
end

function ns.setMainWindowFoot(id, text)
  findSection(id).foot = text
  if window and selected == id then
    footText:SetText(text or "")
  end
  return ns.design().nav == "tabs"
end

function ns.placeActions(buttons)
  local hasFoot = ns.design().nav == "tabs"
  local from, to, step, before = 1, #buttons, 1, nil
  if not hasFoot then
    from, to, step, before = #buttons, 1, -1, settingsButton
  end
  local width = 0
  for index = from, to, step do
    local button = buttons[index]
    if button:IsShown() then
      width = width + button:GetWidth() + BUTTON_GAP
      button:ClearAllPoints()
      if not hasFoot then
        button:SetPoint("RIGHT", before, "LEFT", -BUTTON_GAP, 0)
      elseif before then
        button:SetPoint("LEFT", before, "RIGHT", BUTTON_GAP, 0)
      else
        button:SetPoint("LEFT", window, "BOTTOMLEFT", 22, FOOT_HEIGHT / 2 + 8)
      end
      before = button
    end
  end
  findSection(selected).actionsWidth = hasFoot and 0 or width
  showTitle()
end

function ns.openMainWindow(id)
  if not window then
    build()
  end
  if id and findSection(id) then
    selected = id
  end
  showSelected()
  window:Show()
  window:Raise()
end

function ns.toggleMainWindow()
  if window and window:IsShown() then
    window:Hide()
  else
    ns.openMainWindow()
  end
end

-- Call it after ADDON_LOADED.
function ns.resetPositions()
  ns.resetFramePosition()
  resetWindowPosition()
  ns.print("The frame and the main window are back in their default places and sizes.")
end

ns.addCommand("open", "open or close the main window, as /kz alone does", ns.toggleMainWindow)
ns.addCommand("reset", "put the frame and the main window back in their default places, and the main window"
  .. " to its default height, both at 100%", function()
  ns.resetPositions()
end)
