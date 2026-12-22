-- In-game layer: the look and the dragging that Kezan's windows share (the
-- frame and the main window), the highlight of their clickable rows, the
-- selectable buttons of the main window's sidebar and choice rows, and the
-- placing of a small frame beside one of the game's windows.
--
-- For other modules, beside what each function below says:
--   ns.readFrame(frame, method) asks a frame that isn't Kezan's for its
--     place, size, scale, alpha or whether it shows. Every such read goes
--     through it: the client may keep any of them secret.

local _, ns = ...

local BACKDROP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true,
  tileSize = 16,
  edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

-- Gives a frame built from BackdropTemplate the tooltip-style backdrop,
-- its background black at `backgroundAlpha`.
function ns.addBackdrop(frame, backgroundAlpha)
  frame:SetBackdrop(BACKDROP)
  frame:SetBackdropColor(0, 0, 0, backgroundAlpha)
end

-- Gives a window that backdrop (ns.addBackdrop), and lets the player drag it
-- with the left button. `onMoved`, when given, runs after each drag.
-- `isLocked`, when given, is asked at the start of each drag: while it
-- returns true the window stays put.
function ns.styleWindow(window, backgroundAlpha, onMoved, isLocked)
  ns.addBackdrop(window, backgroundAlpha)

  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", function()
    if not (isLocked and isLocked()) then
      window:StartMoving()
    end
  end)
  window:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    if onMoved then
      onMoved()
    end
  end)
end

-- Lights `row`, a button, faintly while the mouse is over it. Returns
-- the highlight texture, which a row that does nothing hides.
function ns.addRowHighlight(row)
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.1)
  return highlight
end

-- A flat button that is one of a set of choices, as the main window's
-- sidebar entries are: highlighted under the mouse and marked while
-- selected. Its label sits 8 pixels in from the left, as button.label;
-- button:SetSelected(isSelected) marks it or clears the mark. It starts
-- unselected.
function ns.selectableButton(parent, width, height, label, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)

  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  button.label:SetPoint("LEFT", 8, 0)
  button.label:SetText(label)

  ns.addRowHighlight(button)

  local selectedTexture = button:CreateTexture(nil, "BACKGROUND")
  selectedTexture:SetAllPoints()
  selectedTexture:SetColorTexture(0.83, 0.69, 0.22, 0.3)
  selectedTexture:Hide()
  function button:SetSelected(isSelected)
    selectedTexture:SetShown(isSelected)
  end

  button:SetScript("OnClick", onClick)
  return button
end

-- A selectable button that is one of a row of choices, such as a period
-- or a view, its label centred.
function ns.choiceButton(parent, label, width, height, onClick)
  local button = ns.selectableButton(parent, width, height, label, onClick)
  button.label:ClearAllPoints()
  button.label:SetPoint("CENTER")
  return button
end

-- What a frame answers to `method`, one of its getters that takes nothing,
-- such as "GetEffectiveScale" or "GetCenter": its first two results, or nil
-- when either is secret.
function ns.readFrame(frame, method)
  local first, second = frame[method](frame)
  if ns.isSecret(first) or ns.isSecret(second) then
    return nil
  end
  return first, second
end

local readFrame = ns.readFrame

-- The sides a frame can sit on beside another: its point, the other's
-- point, and the way the gap goes.
local SIDES = {
  right = { "TOPLEFT", "TOPRIGHT", 1, 0 },
  left = { "TOPRIGHT", "TOPLEFT", -1, 0 },
  above = { "BOTTOMLEFT", "TOPLEFT", 0, 1 },
  below = { "TOPLEFT", "BOTTOMLEFT", 0, -1 },
}

-- The edges of a frame in the screen's pixels, left, right, bottom and top,
-- then the screen's width and height; nil when it is hidden, see-through,
-- tiny or off the screen, as another addon leaves a window of the game's
-- that it replaces, and when any of it can't be read.
local function shownEdges(frame)
  if type(frame) ~= "table" or not readFrame(frame, "IsVisible") then
    return nil
  end
  local alpha, scale = readFrame(frame, "GetEffectiveAlpha"), readFrame(frame, "GetEffectiveScale")
  local left, right = readFrame(frame, "GetLeft"), readFrame(frame, "GetRight")
  local bottom, top = readFrame(frame, "GetBottom"), readFrame(frame, "GetTop")
  local screenScale = readFrame(UIParent, "GetEffectiveScale")
  local width, height = readFrame(UIParent, "GetWidth"), readFrame(UIParent, "GetHeight")
  if not (alpha and scale and left and right and bottom and top and screenScale and width and height)
    or alpha < 0.1 then
    return nil
  end
  left, right, bottom, top = left * scale, right * scale, bottom * scale, top * scale
  width, height = width * screenScale, height * screenScale
  if right - left < 50 or top - bottom < 50 or right <= 0 or left >= width or top <= 0 or bottom >= height then
    return nil
  end
  return left, right, bottom, top, width, height
end

-- Puts one of Kezan's frames beside a window of the game's, on the first of
-- `sides` ("right", "left", "above" or "below") with room for it, `gap`
-- pixels away; when there is none, or that window isn't to be seen or its
-- place can't be read, `fallback`'s x and y from the top of the screen. The
-- game's window is only read and anchored to, never changed.
function ns.placeBeside(frame, window, sides, gap, fallback)
  local left, right, bottom, top, screenWidth, screenHeight = shownEdges(window)
  frame:ClearAllPoints()
  -- Kezan's own frame takes its scale from the screen's.
  local scale = left and readFrame(frame, "GetEffectiveScale")
  if scale then
    local width, height = (frame:GetWidth() + gap) * scale, (frame:GetHeight() + gap) * scale
    local hasRoom = {
      right = right + width <= screenWidth,
      left = left - width >= 0,
      above = top + height <= screenHeight,
      below = bottom - height >= 0,
    }
    for _, name in ipairs(sides) do
      if hasRoom[name] then
        local side = SIDES[name]
        frame:SetPoint(side[1], window, side[2], side[3] * gap, side[4] * gap)
        return
      end
    end
  end
  frame:SetPoint("TOP", UIParent, "TOP", fallback.x, fallback.y)
end
