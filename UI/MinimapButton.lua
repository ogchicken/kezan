-- In-game layer: the minimap button and the addon compartment entry. Both
-- open Kezan the same way: left-click toggles the main window, right-click
-- opens Kezan's Settings category, and hovering shows the current session.
--
-- The button is hand-rolled, not LibDBIcon (ADR 0005). Minimap button
-- collectors such as EllesmereUI's dropdown gather named Button children of
-- Minimap, re-parent them, clear their points and turn off their drag. So
-- the button keeps its global name and its 31 px size, and it sets its
-- anchor only when it is created and during its own drag: never on show, on
-- a setting change or on a refresh.
--
-- The button sits on the minimap's edge at an angle saved in
-- KezanDB.minimapButton. It rides a square edge when GetMinimapShape()
-- returns "SQUARE", and a circle otherwise. Kezan never defines
-- GetMinimapShape, and treats a missing one as round.
--
-- For other modules:
--   ns.setMinimapButtonShown(shown) shows or hides the button and saves
--     the choice, for the settings checkbox. Call it after ADDON_LOADED.
--   ns.isMinimapButtonShown() is whether the button is set to be shown.
--     Call it after ADDON_LOADED.
--   ns.kezanIcon, ns.onKezanClick(mouseButton) and
--     ns.fillKezanTooltip(tooltip) are the button's icon, clicks and
--     tooltip, for anything else that opens Kezan the same way, such as
--     the LibDataBroker feed (Integrations/DataBroker.lua); ns.addKezanClickLines(tooltip)
--     adds only the tooltip's lines on the clicks, for the frame's open
--     button (UI/Frame.lua). Call the functions after ADDON_LOADED.

local addonName, ns = ...

local SIZE = 31
-- Kezan's icon, the K coin in its frame (Media/Kezan.tga), and the coin
-- alone (Media/KezanCoin.tga) for the round minimap button, whose border
-- the frame's corners would stick out of. Both are drawn from the SVGs in
-- Media/source.
local ICON = ("Interface\\AddOns\\%s\\Media\\Kezan"):format(addonName)
local COIN = ("Interface\\AddOns\\%s\\Media\\KezanCoin"):format(addonName)
ns.kezanIcon = ICON
-- Shown, at an angle in degrees anticlockwise from the minimap's right, as
-- math.atan2 gives: 225 is the lower left.
local DEFAULT_LAYOUT = { shown = true, angle = 225 }
-- How far outside the minimap's edge the button's centre sits, and the
-- minimap's width when it can't be read: that of the game's own.
local EDGE_OFFSET = 5
local MINIMAP_WIDTH = 198

local STATE_LABELS = {
  running = "Running",
  paused = "Paused",
}

-- KezanDB.minimapButton: { shown, angle }. An optional table, filled with
-- defaults on first use; no schema change.
local function buttonLayout()
  return ns.savedTable("minimapButton", DEFAULT_LAYOUT)
end

local button -- built at ADDON_LOADED

-- The button's offset from the minimap's centre at `angle` degrees: on a
-- circle, or, for a square minimap, on the square's edge.
local function edgeOffset(angle)
  local radians = math.rad(angle)
  local x, y = math.cos(radians), math.sin(radians)
  local radius = (ns.readFrame(Minimap, "GetWidth") or MINIMAP_WIDTH) / 2 + EDGE_OFFSET
  if GetMinimapShape and GetMinimapShape() == "SQUARE" then
    -- Stretch the unit vector until its longer side reaches the edge.
    local stretch = 1 / math.max(math.abs(x), math.abs(y))
    x, y = x * stretch, y * stretch
  end
  return x * radius, y * radius
end

-- One of the two places the button is anchored: at creation and during its
-- own drag (ADR 0005).
local function anchorAt(angle)
  local x, y = edgeOffset(angle)
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- During a drag: the angle from the minimap's centre to the cursor. The
-- cursor position is in screen pixels, so it is divided by the minimap's
-- effective scale to compare it with the minimap's centre. The button stays
-- where it is while either can't be read.
local function followCursor()
  local centreX, centreY = ns.readFrame(Minimap, "GetCenter")
  local scale = ns.readFrame(Minimap, "GetEffectiveScale")
  if not centreX or not scale then
    return
  end
  local cursorX, cursorY = GetCursorPosition()
  cursorX, cursorY = cursorX / scale, cursorY / scale
  local angle = math.deg(math.atan2(cursorY - centreY, cursorX - centreX)) % 360
  buttonLayout().angle = angle
  anchorAt(angle)
end

-- Left-click toggles the main window; right-click opens the settings.
function ns.onKezanClick(mouseButton)
  if mouseButton == "RightButton" then
    ns.openSettings()
  else
    ns.toggleMainWindow()
  end
end

-- What ns.onKezanClick's clicks do, as two tooltip lines.
function ns.addKezanClickLines(tooltip)
  tooltip:AddLine("Left-click: open or close Kezan", 0.7, 0.7, 0.7)
  tooltip:AddLine("Right-click: settings", 0.7, 0.7, 0.7)
end

-- "Kezan", the current session from the tracker's frame figures, and what
-- the clicks do.
function ns.fillKezanTooltip(tooltip)
  tooltip:SetText("Kezan")
  local tracker = ns.tracker
  if not tracker then
    -- Kezan didn't start; /kz says why.
    tooltip:AddLine("Not started. Type /kz to see why.", 1, 1, 1)
    return
  end
  ns.refreshTracker()
  local figures = tracker:frameFigures()
  local stateLabel = STATE_LABELS[figures.state]
  if stateLabel then
    tooltip:AddLine(stateLabel, 1, 1, 1)
    tooltip:AddDoubleLine("Total", ns.signedMoneyText(figures.total), nil, nil, nil, 1, 1, 1)
    tooltip:AddDoubleLine("GPH", ns.signedMoneyText(figures.gph), nil, nil, nil, 1, 1, 1)
    tooltip:AddDoubleLine("Net GPH", ns.signedMoneyText(figures.netGph), nil, nil, nil, 1, 1, 1)
    if tracker:isDoubtful() then
      local color = ns.PRICING_COLORS.stale
      tooltip:AddLine("It has a price to check: see Kezan's window.", color.r, color.g, color.b)
    end
  else
    tooltip:AddLine("No session", 1, 1, 1)
  end
  if tracker:sessionAside() then
    tooltip:AddDoubleLine(ns.setAsideLabel(), ns.setAsideText(), nil, nil, nil, 1, 1, 1)
  end
  ns.addKezanClickLines(tooltip)
end

local function showTooltip(owner, anchor)
  GameTooltip:SetOwner(owner, anchor)
  ns.fillKezanTooltip(GameTooltip)
  GameTooltip:Show()
end

local function hideTooltip()
  GameTooltip:Hide()
end

-- True while the button is dragged, and the frame time its last drag
-- stopped: the mouse-up that ends a drag is not a click, whichever of
-- OnDragStop and OnClick the game calls first.
local dragging = false
local dragStoppedAt

local function build()
  -- Named and parented to Minimap, so that collectors find it (ADR 0005).
  button = CreateFrame("Button", "KezanMinimapButton", Minimap)
  button:SetSize(SIZE, SIZE)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local background = button:CreateTexture(nil, "BACKGROUND")
  background:SetSize(24, 24)
  background:SetPoint("CENTER")
  background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  icon:SetTexture(COIN)

  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(50, 50)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

  button:SetScript("OnClick", function(_, mouseButton)
    if dragging or dragStoppedAt == GetTime() then
      return
    end
    ns.onKezanClick(mouseButton)
  end)
  button:SetScript("OnEnter", function(self)
    if not dragging then
      showTooltip(self, "ANCHOR_LEFT")
    end
  end)
  button:SetScript("OnLeave", hideTooltip)

  button:SetScript("OnDragStart", function(self)
    dragging = true
    hideTooltip()
    self:SetScript("OnUpdate", followCursor)
  end)
  button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    dragging = false
    dragStoppedAt = GetTime()
  end)

  anchorAt(buttonLayout().angle)
end

-- The compartment entry, when the client has the compartment. It is always
-- on: the game offers no per-addon toggle. Registered from Lua, so it needs
-- no global functions, as the TOC's AddonCompartmentFunc* fields would.
local function registerCompartment()
  if not (AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon) then
    return
  end
  AddonCompartmentFrame:RegisterAddon({
    text = "Kezan",
    icon = ICON,
    notCheckable = true,
    registerForAnyClick = true,
    -- The newer menu passes the mouse button in a table, as buttonName;
    -- the older dropdown menu passes it as the fifth argument.
    func = function(_, inputData, _, _, mouseButton)
      if type(inputData) == "table" then
        mouseButton = inputData.buttonName
      end
      ns.onKezanClick(mouseButton)
    end,
    funcOnEnter = function(owner)
      showTooltip(owner, "ANCHOR_LEFT")
    end,
    funcOnLeave = hideTooltip,
  })
end

function ns.setMinimapButtonShown(shown)
  buttonLayout().shown = shown and true or false
  if button then
    -- Show() and Hide() only: showing it again never re-anchors it.
    button:SetShown(shown)
  end
end

function ns.isMinimapButtonShown()
  return buttonLayout().shown
end

-- After Kezan.lua has handled ADDON_LOADED: this file loads after it, so
-- the saved variables and the tracker exist.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  build()
  ns.setMinimapButtonShown(ns.isMinimapButtonShown())
  registerCompartment()
end)
