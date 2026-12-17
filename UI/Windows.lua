-- In-game layer: the look and the dragging that Kezan's windows share (the
-- frame and the main window), the highlight of their clickable rows, and
-- the selectable buttons of the main window's sidebar and choice rows.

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
-- its background black at `backgroundAlpha`, and lets the player drag it
-- with the left button. `onMoved`, when given, runs after each drag.
-- `isLocked`, when given, is asked at the start of each drag: while it
-- returns true the window stays put.
function ns.styleWindow(window, backgroundAlpha, onMoved, isLocked)
  window:SetBackdrop(BACKDROP)
  window:SetBackdropColor(0, 0, 0, backgroundAlpha)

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
