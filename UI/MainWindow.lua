-- In-game layer: the main window. A movable window with a sidebar of
-- sections and, beside it, the content pane of the section selected. The
-- sidebar knows only what each section registers: an id, a label and a
-- function that fills its pane. A Settings button at the sidebar's foot
-- opens Kezan's category in the game's Settings (UI/Settings.lua).
--
-- The window is built on first open, not at load. Its position is saved in
-- KezanDB.mainWindow. /kz open toggles it. The grip in its bottom right
-- corner drags it taller, never narrower or wider, since the sections'
-- columns are laid out for the pane's width; the height is saved too, and
-- Reset positions puts it back to HEIGHT.
--
-- For other modules:
--   ns.addMainWindowSection(id, label, buildPane) adds a section. Call it
--     at file load, before the window is built. The sidebar lists sections
--     in SECTION_ORDER's order, whatever the file load order; a section not
--     in it comes after, in the order added. The first is selected until
--     another is opened. buildPane(pane), when given, runs once, when the
--     window is built.
--   ns.toggleMainWindow() opens the window on the selected section, or
--     closes it.
--   ns.openMainWindow(id) opens the window on section `id`, or on the
--     selected section when `id` is nil.
--   ns.mainWindowSection() is the id of the section selected, nil before
--     the window is built.
--   ns.MAIN_WINDOW_PANE_WIDTH, the width of a section's pane in pixels.
--   ns.resetPositions() puts the frame and the main window back at their
--     default places, for the settings' Reset positions and /kz reset.

local _, ns = ...

local WIDTH = 720
-- The default and least height: enough for a session detail's figures,
-- its blocks and a few rows of items under them. A raid night's detail,
-- with every block, has room for more once the window is dragged taller.
local HEIGHT = 560
local MAX_HEIGHT = 1200
local PADDING = 10
local TITLE_HEIGHT = 24
local SIDEBAR_WIDTH = 140
local SECTION_HEIGHT = 22
local BUTTON_HEIGHT = 22

-- The content pane: the window less the sidebar and three paddings, at
-- the window's left and right edges and after the sidebar.
ns.MAIN_WINDOW_PANE_WIDTH = WIDTH - SIDEBAR_WIDTH - 3 * PADDING

local DEFAULT_POSITION = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }

-- KezanDB.mainWindow: { point, relativePoint, x, y, height = <px or
-- nil> }. An optional table, filled with defaults on first use; height,
-- absent until the window is first resized, is HEIGHT; no schema
-- change.
local function windowLayout()
  return ns.savedTable("mainWindow", DEFAULT_POSITION)
end

-- The sidebar's order, top to bottom, by section id.
local SECTION_ORDER = {
  "session", "bags", "history", "zones", "dungeons", "mobs", "nodes", "items", "raids", "sales", "ledger",
  "gold", "goals", "records", "values",
}

-- Each section: { id, label, buildPane, added, button, pane }; button and
-- pane exist once the window is built.
local sections = {}
local selected -- the selected section's id; the first section's until changed

local window, sidebar, content -- built on first open

local function findSection(id)
  for _, section in ipairs(sections) do
    if section.id == id then
      return section
    end
  end
  return nil
end

-- Shows the selected section's pane and marks its sidebar entry.
local function showSelected()
  for _, section in ipairs(sections) do
    local isSelected = section.id == selected
    section.pane:SetShown(isSelected)
    section.button:SetSelected(isSelected)
  end
end

local function selectSection(id)
  selected = id
  showSelected()
end

local function buildSection(section, index)
  local button = ns.selectableButton(sidebar, SIDEBAR_WIDTH, SECTION_HEIGHT, section.label, function()
    ns.clearTrail()
    selectSection(section.id)
  end)
  button:SetPoint("TOPLEFT", 0, -(index - 1) * SECTION_HEIGHT)
  section.button = button

  local pane = CreateFrame("Frame", nil, content)
  pane:SetAllPoints()
  pane:Hide()
  section.pane = pane
  if section.buildPane then
    section.buildPane(pane)
  end
end

local function savePosition()
  local point, _, relativePoint, x, y = window:GetPoint()
  local saved = windowLayout()
  saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

local function savedHeight()
  local height = tonumber(windowLayout().height)
  if not height then
    return HEIGHT
  end
  return math.max(HEIGHT, math.min(MAX_HEIGHT, height))
end

-- The grip in the bottom right corner, as the chat frames have: dragging
-- it changes the window's height only, and saves it with the position.
local function addResizeGrip()
  window:SetResizable(true)
  if window.SetResizeBounds then
    window:SetResizeBounds(WIDTH, HEIGHT, WIDTH, MAX_HEIGHT)
  end
  local grip = CreateFrame("Button", nil, window)
  grip:SetSize(12, 12)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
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
    window:SetWidth(WIDTH)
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

-- Where a section goes in the sidebar: its place in SECTION_ORDER, or
-- after every listed one.
local function sectionPlace(section)
  for place, id in ipairs(SECTION_ORDER) do
    if id == section.id then
      return place
    end
  end
  return #SECTION_ORDER + section.added
end

local function build()
  table.sort(sections, function(a, b)
    return sectionPlace(a) < sectionPlace(b)
  end)
  selected = selected or sections[1].id

  -- Named, because UISpecialFrames lists frames by name; Escape closes it.
  window = CreateFrame("Frame", "KezanMainWindow", UIParent, "BackdropTemplate")
  window:SetSize(WIDTH, savedHeight())
  window:SetFrameStrata("MEDIUM")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  -- KezanDB.mainWindow keeps the position, not the game's layout cache.
  window:SetDontSavePosition(true)
  ns.styleWindow(window, 0.9, savePosition)
  window:Hide()
  table.insert(UISpecialFrames, window:GetName())

  local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", PADDING, -PADDING)
  title:SetText("Kezan")

  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)

  addResizeGrip()

  sidebar = CreateFrame("Frame", nil, window)
  sidebar:SetPoint("TOPLEFT", PADDING, -PADDING - TITLE_HEIGHT)
  sidebar:SetPoint("BOTTOMLEFT", PADDING, PADDING)
  sidebar:SetWidth(SIDEBAR_WIDTH)

  local settingsButton = CreateFrame("Button", nil, sidebar, "UIPanelButtonTemplate")
  settingsButton:SetSize(SIDEBAR_WIDTH, BUTTON_HEIGHT)
  settingsButton:SetPoint("BOTTOMLEFT")
  settingsButton:SetText("Settings")
  settingsButton:SetScript("OnClick", function()
    ns.openSettings()
  end)

  local divider = window:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(1, 1, 1, 0.15)
  divider:SetWidth(1)
  divider:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", PADDING / 2, 0)
  divider:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMRIGHT", PADDING / 2, 0)

  content = CreateFrame("Frame", nil, window)
  content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", PADDING, 0)
  content:SetPoint("BOTTOMRIGHT", -PADDING, PADDING)

  for index, section in ipairs(sections) do
    buildSection(section, index)
  end

  local saved = windowLayout()
  window:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
end

-- Puts the main window back at its default place and height: the saved
-- layout now, so that a window not yet built opens there, and the window
-- itself if it is built.
local function resetWindowPosition()
  local saved = windowLayout()
  saved.point, saved.relativePoint = DEFAULT_POSITION.point, DEFAULT_POSITION.relativePoint
  saved.x, saved.y = DEFAULT_POSITION.x, DEFAULT_POSITION.y
  saved.height = nil
  if window then
    window:ClearAllPoints()
    window:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
    window:SetHeight(HEIGHT)
  end
end

function ns.addMainWindowSection(id, label, buildPane)
  table.insert(sections, { id = id, label = label, buildPane = buildPane, added = #sections + 1 })
end

function ns.mainWindowSection()
  return window and selected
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
  ns.print("The frame and the main window are back in their default places.")
end

ns.addCommand("open", "open or close Kezan's main window", ns.toggleMainWindow)
ns.addCommand("reset", "put the frame and the main window back in their default places, and the main window"
  .. " to its default height", function()
  ns.resetPositions()
end)
