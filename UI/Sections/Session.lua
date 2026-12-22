-- In-game layer: the Session section of the main window, first in its
-- sidebar. It shows the character's current session, running or paused,
-- as it goes: tracker:currentDetail() in the session detail view
-- (UI/SessionDetail.lua), the same view the History section shows a stopped
-- session in, so that the two look the same. Its items can be listed
-- newest looted first or by value.
--
-- A header above it says whether the session is running or paused and has
-- the buttons that apply: Pause or Resume, Set aside, Stop and Discard, and
-- Copy. With no session it says so and offers Start. While a session is set
-- aside (UI/SetAside.lua), a line under it names that one and has a button
-- that goes back to it. Under that a line has the free bag slots and the bags' worth, while their setting is on
-- (Game/Bags.lua). Stop and Discard ask first, in a dialog: Stop then
-- stops the session and opens its detail in the History section, as /kz
-- stop does; Discard ends it without keeping it
-- (ns.confirmDiscardSession, UI/Commands.lua).
--
-- While the section is on screen it redraws every UPDATE_SECONDS, asking
-- for a refresh of the tracker (ns.refreshTracker, which re-values every
-- item at most every 10 seconds), keeping the table's scroll
-- position, and at once after one of its buttons, a change of value or
-- anything that becomes of the session (Game/Changes.lua). It reads nothing
-- but the tracker's calls, and what of the session's loot was posted and
-- sold (ns.addSalesToDetail, UI/Sections/Sales.lua), for its sold line.
--
-- For other modules:
--   ns.refreshSessionSection() redraws the section if it is on screen.

local _, ns = ...

-- Plan section 5 and spec #47 ask for at least every 5 seconds.
local UPDATE_SECONDS = 2

-- Five buttons with their gaps, 374, leave the title and the state 176 of
-- the pane's 550.
local BUTTON_WIDTH = 70
local BUTTON_GAP = 6
local BUTTON_HEIGHT = 22
local BACK_BUTTON_WIDTH = 80
local SECTION_GAP = 8
-- Where the header ends, from the pane's top, and the bags line's height.
local HEADER_BOTTOM = -BUTTON_HEIGHT - SECTION_GAP
local BAGS_LINE_HEIGHT = 16
local ASIDE_LINE_HEIGHT = BUTTON_HEIGHT + 4

local STATE_TEXT = {
  none = "No session",
  running = "Running",
  paused = "Paused",
}

local pane -- the section's pane, built with the main window
local stateText, bagsText, noSession, sessionDetail
local asideLine -- the line of the session set aside: a frame with `text`
local buttons = {}

-- The buttons that apply in each state, left to right, at the header's
-- right end.
local SHOWN_BUTTONS = {
  none = { "start" },
  running = { "copy", "pause", "aside", "stop", "discard" },
  paused = { "copy", "resume", "aside", "stop", "discard" },
}

local update -- defined below

-- The header's buttons: label and what each does. A session command
-- prints what happened, or the tracker's reason (UI/Commands.lua).
local BUTTONS = {
  start = { label = "Start", run = function() ns.sessionCommands.start() end },
  pause = { label = "Pause", run = function() ns.sessionCommands.pause() end },
  resume = { label = "Resume", run = function() ns.sessionCommands.resume() end },
  aside = { label = "Set aside", run = function() ns.setSessionAside() end },
  stop = {
    label = "Stop",
    run = function() StaticPopup_Show("KEZAN_STOP_SESSION", nil, nil, ns.tracker:currentId()) end,
  },
  discard = { label = "Discard", run = function() ns.confirmDiscardSession() end },
  copy = { label = "Copy", run = function() sessionDetail:copy() end },
}

-- Its data is the id of the session it asks about.
StaticPopupDialogs.KEZAN_STOP_SESSION = {
  text = "Stop the session and keep it in the history?",
  button1 = "Stop",
  button2 = "Cancel",
  OnAccept = function(_, id)
    ns.stopSessionAndShowDetail(id)
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

-- Shows the named buttons side by side at the header's right end, hiding
-- the rest, and Set aside while another session is.
local function showButtons(names)
  for _, button in pairs(buttons) do
    button:Hide()
  end
  local x = 0
  for index = #names, 1, -1 do
    if names[index] ~= "aside" or ns.canSetAside() then
      local button = buttons[names[index]]
      button:SetPoint("TOPRIGHT", -x, 0)
      button:Show()
      x = x + BUTTON_WIDTH + BUTTON_GAP
    end
  end
end

-- Shows the line of the session set aside and the bags line, each while
-- there is one, and starts what is under them below them.
local function updateLines()
  local top = HEADER_BOTTOM
  local isAside = ns.tracker:sessionAside() ~= nil
  asideLine:SetShown(isAside)
  if isAside then
    asideLine.text:SetText(("%s · %s"):format(ns.setAsideLabel(), ns.setAsideText()))
    top = top - ASIDE_LINE_HEIGHT
  end
  local line = ns.bagsLine()
  bagsText:SetText(line or "")
  bagsText:SetPoint("TOPLEFT", 0, top + 4)
  top = top - (line and BAGS_LINE_HEIGHT or 0)
  noSession:SetPoint("TOPLEFT", 0, top)
  sessionDetail.frame:SetPoint("TOPLEFT", 0, top)
end

function update()
  local tracker = ns.tracker
  ns.refreshTracker()
  local detail = tracker:currentDetail()
  local state = detail and detail.state or "none"
  stateText:SetText(STATE_TEXT[state])
  showButtons(SHOWN_BUTTONS[state])
  updateLines()
  noSession:SetShown(detail == nil)
  sessionDetail.frame:SetShown(detail ~= nil)
  if detail then
    -- What of its loot was posted and sold so far (UI/Sections/Sales.lua),
    -- and what else became of it (UI/Outcomes.lua).
    ns.addSalesToDetail(detail)
    ns.addOutcomesToDetail(detail)
    sessionDetail:show(detail, true)
  end
end

local function build()
  local title = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", pane, "TOPLEFT", 0, -BUTTON_HEIGHT / 2)
  title:SetText("Current session")

  stateText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  stateText:SetPoint("LEFT", title, "RIGHT", SECTION_GAP, 0)

  for name, entry in pairs(BUTTONS) do
    local button = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
    button:SetText(entry.label)
    button:SetScript("OnClick", function()
      entry.run()
      update()
    end)
    buttons[name] = button
  end

  asideLine = CreateFrame("Frame", nil, pane)
  asideLine:SetPoint("TOPLEFT", 0, HEADER_BOTTOM + 4)
  asideLine:SetPoint("TOPRIGHT", 0, HEADER_BOTTOM + 4)
  asideLine:SetHeight(BUTTON_HEIGHT)
  local back = CreateFrame("Button", nil, asideLine, "UIPanelButtonTemplate")
  back:SetSize(BACK_BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetPoint("RIGHT")
  back:SetText("Go back")
  back:SetScript("OnClick", function()
    ns.confirmBringBack()
    update()
  end)
  asideLine.text = asideLine:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  asideLine.text:SetPoint("LEFT")
  asideLine.text:SetPoint("RIGHT", back, "LEFT", -SECTION_GAP, 0)
  asideLine.text:SetJustifyH("LEFT")
  asideLine.text:SetWordWrap(false)
  asideLine:EnableMouse(true)
  asideLine:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(ns.setAsideLabel())
    ns.addSetAsideLines(GameTooltip)
    GameTooltip:Show()
  end)
  asideLine:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  bagsText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")

  noSession = ns.ListView.emptyText(pane, "No session. Type /kz start or press Start.")
  sessionDetail = ns.SessionDetail.new(pane, HEADER_BOTTOM)

  -- OnUpdate runs only while the pane is shown, so the section costs
  -- nothing in another section or with the window closed.
  local sinceUpdate = 0
  pane:SetScript("OnUpdate", function(_, elapsed)
    sinceUpdate = sinceUpdate + elapsed
    if sinceUpdate >= UPDATE_SECONDS then
      sinceUpdate = 0
      update()
    end
  end)
  pane:SetScript("OnShow", function()
    sinceUpdate = 0
    update()
  end)
  -- Leaving the section drops a question it asked.
  pane:SetScript("OnHide", function()
    StaticPopup_Hide("KEZAN_STOP_SESSION")
  end)
end

function ns.refreshSessionSection()
  if pane and pane:IsVisible() then
    update()
  end
end

ns.onChange(function(changes)
  if changes.values or changes.sessions then
    ns.refreshSessionSection()
  end
end)

ns.addMainWindowSection("session", "Session", function(builtPane)
  pane = builtPane
  build()
end)
