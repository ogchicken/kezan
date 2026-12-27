-- In-game layer: text the player takes out of the game. An addon can't
-- write to the clipboard, so the text is shown selected in an edit box, and
-- Ctrl+C copies it.
--
-- For other modules:
--   ns.copyField(parent, onEscape) makes that edit box in a well filling
--     `parent`'s lower part, for a window with a title of its own: it returns
--     the well, to be placed, with well:setText(text), which selects the text
--     and takes the keyboard. Escape gives the keyboard back and calls
--     onEscape().
--   ns.openCopyBox(title, text) shows a text in a small window of its own.
--     Another takes its place.

local _, ns = ...

local WIDTH, HEIGHT = 460, 330
local PADDING, GAP = 16, 8
local BUTTON_WIDTH, BUTTON_HEIGHT = 80, 22
local HINT = "Ctrl+C copies the selected text; Escape closes."

local copyBox -- built when first opened

function ns.copyField(parent, onEscape)
  local well = CreateFrame("Frame", nil, parent)
  ns.panel(well, "well")
  local editBox = CreateFrame("Frame", nil, parent, "ScrollingEditBoxTemplate")
  editBox:SetPoint("TOPLEFT", well, "TOPLEFT", 6, -6)
  editBox:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -6, 6)
  -- It is there to be copied, not changed: any change, typed or the
  -- template's newline on Enter, is undone.
  local shown
  editBox:RegisterCallback("OnTextChanged", function(_, box)
    if shown and box:GetText() ~= shown then
      editBox:SetText(shown)
      box:HighlightText()
    end
  end, well)
  -- The template clears the focus on Escape too.
  editBox:RegisterCallback("OnEscapePressed", onEscape, well)
  ns.typedText(editBox:GetEditBox(), editBox)

  function well.setText(_, text)
    shown = text
    editBox:SetText(text)
    editBox:SetFocus()
    editBox:GetEditBox():HighlightText()
  end
  return well
end

-- The title, the hint and the Close button along the top of `box`, a
-- window that shows a copy field. Returns the title and how far down the
-- field starts.
function ns.copyHeading(box, close)
  local button = ns.button(box, "normal", "Close", close)
  button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  button:SetPoint("TOPRIGHT", -PADDING, -PADDING)
  local title = ns.text(box, "heading")
  title:SetPoint("LEFT", box, "TOPLEFT", PADDING, -PADDING - BUTTON_HEIGHT / 2)
  return title, PADDING + BUTTON_HEIGHT + GAP
end

local function build()
  copyBox = CreateFrame("Frame", nil, UIParent)
  copyBox:SetSize(WIDTH, HEIGHT)
  copyBox:SetPoint("CENTER", 0, 60)
  copyBox:SetFrameStrata("DIALOG")
  copyBox:SetClampedToScreen(true)
  copyBox:Hide()
  ns.makeMovable(copyBox)
  ns.panel(copyBox, "popup")
  local function close()
    copyBox:Hide()
  end
  local title, top = ns.copyHeading(copyBox, close)
  local hint = ns.text(copyBox, "dim")
  hint:SetPoint("BOTTOMLEFT", PADDING, PADDING - 2)
  hint:SetText(HINT)
  local field = ns.copyField(copyBox, close)
  field:SetPoint("TOPLEFT", PADDING, -top)
  field:SetPoint("BOTTOMRIGHT", -PADDING, PADDING + 18)
  copyBox.title, copyBox.field = title, field
end

function ns.openCopyBox(title, text)
  if not copyBox then
    build()
  end
  copyBox.title:SetText(title)
  copyBox:Show()
  copyBox:Raise()
  copyBox.field:setText(text)
end

ns.COPY_HINT = HINT
