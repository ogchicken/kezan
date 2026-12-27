-- In-game layer: the Session section of the main window, the first of its
-- sections. It shows the character's current session, running or paused, as
-- it goes: tracker:currentDetail() in the session detail view
-- (UI/SessionDetail.lua), the same view the History section shows a stopped
-- session in, so that the two look the same. Its items can be listed newest
-- looted first or by value.
--
-- The window's title says where the session started, its active time and
-- whether it is running or paused. The buttons that apply are where the
-- design chosen has them (UI/Design.lua): Copy, Set aside and Discard in the
-- title bar or the window's foot, and Pause or Resume and Stop with them or
-- beside the session's first figure. With no session the section says so and
-- offers Start. While a session is set aside (UI/SetAside.lua), a line names
-- that one and has a button that goes back to it. Another has the free bag
-- slots and the bags' worth, while their setting is on (Game/Bags.lua). Stop
-- and Discard ask first: Stop then stops the session and opens its detail in
-- the History section, as /kz stop does; Discard ends it without keeping it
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

local BUTTON_HEIGHT = 24
local BUTTON_GAP = 6
local BACK_BUTTON_WIDTH = 80
local START_WIDTH, START_HEIGHT = 120, 30
local SECTION_GAP = 8
local BAGS_LINE_HEIGHT = 20
local ASIDE_LINE_HEIGHT = BUTTON_HEIGHT + SECTION_GAP

local STATE = {
  running = { text = "Running", tone = "better" },
  paused = { text = "Paused", tone = "warning" },
}

local pane -- the section's pane, built when it is first shown
local bagsText, noSession, sessionDetail
local asideLine -- the line of the session set aside: a frame with `text`
local buttons = {}

-- The buttons of a session, left to right: in the title bar, beside the first
-- figure, and in the window's foot, where those pressed most come first.
local TITLE_BUTTONS = { "copy", "aside", "discard" }
local HERO_BUTTONS = { "pause", "resume", "stop" }
local ALL_BUTTONS = { "copy", "aside", "discard", "pause", "resume", "stop" }
local FOOT_BUTTONS = { "pause", "resume", "stop", "copy", "aside", "discard" }

local update -- defined below

local function askStop()
  local id = ns.tracker:currentId()
  ns.ask({
    id = "stopSession", accept = "Stop", title = "Stop the session?",
    text = "It is kept in the history, where you can delete it later.",
    run = function()
      ns.stopSessionAndShowDetail(id)
    end,
  })
end

-- The buttons: label, width and what each does. As on the frame, only one
-- that gets a session going is gold. A session command prints what happened,
-- or the tracker's reason (UI/Commands.lua).
local BUTTONS = {
  pause = { label = "Pause", width = 70, run = function() ns.sessionCommands.pause() end },
  resume = { label = "Resume", width = 70, kind = "main", run = function() ns.sessionCommands.resume() end },
  aside = { label = "Set aside", width = 76, run = function() ns.setSessionAside() end },
  stop = { label = "Stop", width = 64, run = askStop },
  discard = { label = "Discard", width = 68, run = function() ns.confirmDiscardSession() end },
  copy = { label = "Copy", width = 56, run = function() sessionDetail:copy() end },
}

local function buttonsNamed(names)
  local list = {}
  for index, name in ipairs(names) do
    list[index] = buttons[name]
  end
  return list
end

-- Shows the buttons that apply to a session in `state`, where the design has
-- them.
local function showButtons(state)
  local hasSession = state ~= nil
  for name, button in pairs(buttons) do
    button:SetShown(hasSession and not (name == "pause" and state ~= "running")
      and not (name == "resume" and state ~= "paused") and not (name == "aside" and not ns.canSetAside()))
  end
  if not hasSession then
    return
  end
  local design = ns.design()
  if not design.heroActions then
    ns.placeActions(buttonsNamed(design.nav == "tabs" and FOOT_BUTTONS or ALL_BUTTONS))
    return
  end
  ns.placeActions(buttonsNamed(TITLE_BUTTONS))
  local actions, x = sessionDetail.figures.actions, 0
  for index = #HERO_BUTTONS, 1, -1 do
    local button = buttons[HERO_BUTTONS[index]]
    if button:IsShown() then
      button:ClearAllPoints()
      button:SetPoint("RIGHT", actions, "RIGHT", -x, 0)
      -- Over the figures, which are not its parents.
      button:SetFrameLevel(actions:GetFrameLevel() + 10)
      x = x + button:GetWidth() + BUTTON_GAP
    end
  end
end

-- Shows the line of the session set aside and the bags line, each while
-- there is one, and starts what is under them below them.
local function updateLines()
  local top = 0
  local isAside = ns.tracker:sessionAside() ~= nil
  asideLine:SetShown(isAside)
  if isAside then
    asideLine.text:SetText(("%s · %s"):format(ns.setAsideLabel(), ns.setAsideText()))
    top = top - ASIDE_LINE_HEIGHT
  end
  local line = ns.bagsLine()
  -- A window with a foot has it there.
  local isInFoot = ns.setMainWindowFoot("session", line)
  bagsText:SetText(line or "")
  bagsText:SetShown(not isInFoot)
  bagsText:SetPoint("TOPLEFT", 0, top)
  top = top - (line and not isInFoot and BAGS_LINE_HEIGHT or 0)
  noSession:SetPoint("TOPLEFT", 0, top)
  sessionDetail.frame:SetPoint("TOPLEFT", 0, top)
end

function update()
  local tracker = ns.tracker
  ns.refreshTracker()
  local detail = tracker:currentDetail()
  updateLines()
  noSession:SetShown(detail == nil)
  sessionDetail.frame:SetShown(detail ~= nil)
  if detail then
    local state = STATE[detail.state]
    ns.setMainWindowTitle("session", ns.startZoneText(detail.startZone), state.text, state.tone,
      ns.activeTimeText(detail.activeTime))
    -- What of its loot was posted and sold so far (UI/Sections/Sales.lua),
    -- and what else became of it (UI/Outcomes.lua).
    ns.addSalesToDetail(detail)
    ns.addOutcomesToDetail(detail)
    sessionDetail:show(detail, true)
  else
    ns.setMainWindowTitle("session", nil)
  end
  showButtons(detail and detail.state)
end

local function buildAsideLine()
  asideLine = CreateFrame("Frame", nil, pane)
  asideLine:SetPoint("TOPLEFT")
  asideLine:SetPoint("TOPRIGHT")
  asideLine:SetHeight(BUTTON_HEIGHT)
  local back = ns.button(asideLine, "normal", "Go back", function()
    ns.confirmBringBack()
    update()
  end)
  back:SetSize(BACK_BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetPoint("RIGHT")
  asideLine.text = ns.text(asideLine, "value")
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
end

-- What the section says with no session: how one starts, and the button that
-- starts it.
local function buildNoSession()
  noSession = CreateFrame("Frame", nil, pane)
  noSession:SetPoint("BOTTOMRIGHT")
  local coin = ns.Art.picture(noSession, "NavCoin", "ARTWORK")
  coin:SetSize(64, 64)
  coin:SetPoint("CENTER", 0, 86)
  local glyph = ns.Art.glyph(noSession, "session", 34, "OVERLAY")
  glyph:SetPoint("CENTER", coin)
  glyph:SetVertexColor(0.17, 0.1, 0.01)
  local heading = ns.text(noSession, "title")
  heading:SetPoint("TOP", coin, "BOTTOM", 0, -10)
  heading:SetText("No session")
  local text = ns.text(noSession, "value")
  text:SetPoint("TOP", heading, "BOTTOM", 0, -6)
  text:SetWidth(380)
  text:SetJustifyH("CENTER")
  text:SetText("Go where you farm and press Start, or type /kz start. Kezan then counts what you loot, what it is"
    .. " worth and what it costs you.")
  local start = ns.button(noSession, "main", "Start", function()
    ns.sessionCommands.start()
    update()
  end)
  start:SetSize(START_WIDTH, START_HEIGHT)
  start:SetPoint("TOP", text, "BOTTOM", 0, -14)
end

local function build()
  buildAsideLine()
  bagsText = ns.text(pane, "dim")
  buildNoSession()
  sessionDetail = ns.SessionDetail.new(pane, 0)

  for name, entry in pairs(BUTTONS) do
    local button = ns.button(pane, entry.kind or "normal", entry.label, function()
      entry.run()
      update()
    end)
    button:SetSize(entry.width, BUTTON_HEIGHT)
    buttons[name] = button
  end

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
    ns.withdrawQuestion("stopSession")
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
  ns.onDesign(ns.refreshSessionSection)
end)
