-- In-game layer: the main window. A movable window with a sidebar of
-- sections and, beside it, the content pane of the section selected. The
-- sidebar knows only what each section registers: an id, a label and a
-- function that fills its pane. A Settings button at the sidebar's foot
-- opens Kezan's category in the game's Settings (Settings.lua).
--
-- The window is built on first open, not at load. Its position is saved in
-- KezanDB.mainWindow. /kz open toggles it.
--
-- For other modules:
--   ns.addMainWindowSection(id, label, buildPane) adds a section, at file
--     load; the sidebar lists sections in the order they were added, and
--     the first is selected until another is opened. buildPane(pane), when
--     given, runs once, when the window is built.
--   ns.toggleMainWindow() opens the window on the selected section, or
--     closes it.
--   ns.openMainWindow(id) opens the window on section `id`, or on the
--     selected section when `id` is nil.
--   ns.mainWindowPane(id) returns section `id`'s content pane, building the
--     window (hidden) if it isn't built yet.

local _, ns = ...

local WIDTH = 720
local HEIGHT = 460
local PADDING = 10
local TITLE_HEIGHT = 24
local SIDEBAR_WIDTH = 140
local SECTION_HEIGHT = 22
local BUTTON_HEIGHT = 22

local DEFAULT_POSITION = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }

-- KezanDB.mainWindow: { point, relativePoint, x, y }. An optional table,
-- filled with defaults on first use; no schema change.
local function windowLayout()
  local saved = ns.db.mainWindow
  if not saved then
    saved = {}
    for key, value in pairs(DEFAULT_POSITION) do
      saved[key] = value
    end
    ns.db.mainWindow = saved
  end
  return saved
end

-- Each section: { id, label, buildPane, button, pane }; button and pane
-- exist once the window is built.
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
    section.button.selectedTexture:SetShown(isSelected)
  end
end

local function selectSection(id)
  selected = id
  showSelected()
end

local function buildSection(section, index)
  local button = CreateFrame("Button", nil, sidebar)
  button:SetSize(SIDEBAR_WIDTH, SECTION_HEIGHT)
  button:SetPoint("TOPLEFT", 0, -(index - 1) * SECTION_HEIGHT)

  local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  label:SetPoint("LEFT", 8, 0)
  label:SetText(section.label)

  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.1)

  button.selectedTexture = button:CreateTexture(nil, "BACKGROUND")
  button.selectedTexture:SetAllPoints()
  button.selectedTexture:SetColorTexture(0.83, 0.69, 0.22, 0.3)

  button:SetScript("OnClick", function()
    selectSection(section.id)
  end)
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

local function build()
  -- Named, because UISpecialFrames lists frames by name; Escape closes it.
  window = CreateFrame("Frame", "KezanMainWindow", UIParent, "BackdropTemplate")
  window:SetSize(WIDTH, HEIGHT)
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

local function ensureBuilt()
  if not window then
    build()
  end
end

function ns.addMainWindowSection(id, label, buildPane)
  local section = { id = id, label = label, buildPane = buildPane }
  table.insert(sections, section)
  selected = selected or id
  if window then
    buildSection(section, #sections)
    showSelected()
  end
end

function ns.openMainWindow(id)
  ensureBuilt()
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

function ns.mainWindowPane(id)
  ensureBuilt()
  local section = findSection(id)
  return section and section.pane
end

ns.addCommand("open", "open or close Kezan's main window", ns.toggleMainWindow)
