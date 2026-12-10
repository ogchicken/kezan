-- In-game layer: the look and the dragging that Kezan's windows share (the
-- frame and the main window), the highlight of their clickable rows, and
-- the buttons a section offers a choice with.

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
function ns.styleWindow(window, backgroundAlpha, onMoved)
  window:SetBackdrop(BACKDROP)
  window:SetBackdropColor(0, 0, 0, backgroundAlpha)

  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    if onMoved then
      onMoved()
    end
  end)
end

-- Lights `row`, a button, faintly while the mouse is over it.
function ns.addRowHighlight(row)
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.1)
end

-- A button that is one of a row of choices, styled as the main window's
-- sidebar entries: highlighted under the mouse, and marked while chosen
-- by showing its `selectedTexture`, hidden at first.
function ns.choiceButton(parent, label, width, height, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("CENTER")
  text:SetText(label)
  ns.addRowHighlight(button)
  button.selectedTexture = button:CreateTexture(nil, "BACKGROUND")
  button.selectedTexture:SetAllPoints()
  button.selectedTexture:SetColorTexture(0.83, 0.69, 0.22, 0.3)
  button.selectedTexture:Hide()
  button:SetScript("OnClick", onClick)
  return button
end
