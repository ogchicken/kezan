-- In-game layer: the questions Kezan asks before it stops, discards, deletes
-- or changes something, in a small window of its own in the design chosen.
-- One is asked at a time: another takes its place, and the first counts as
-- not agreed to. Cancel, the cross and Escape all leave things as they are;
-- Escape closes the question alone, the main window behind it stays.
--
-- For other modules:
--   ns.ask(question) asks { id, title, text, accept, run }: `title` is the
--     question, `text` what follows from it, `accept` the button that agrees,
--     which calls run(). id: a name of the caller's for it.
--   ns.withdrawQuestion(id) takes that question back, if it is being asked.

local _, ns = ...

local WIDTH = 330
local PADDING = 18
local BUTTON_WIDTH, BUTTON_HEIGHT = 92, 25
local GAP = 8
-- What the cross takes of the title's line.
local CLOSE_ROOM = 14

local dialog -- built on the first question

-- Escape hides every window in the game's list at once. While a question is
-- asked the main window is off the list, and back on it a moment after, once
-- that press of Escape is over.
local MAIN_WINDOW = "KezanMainWindow"
local isHeld = false

local function holdMainWindow()
  for index, name in ipairs(UISpecialFrames) do
    if name == MAIN_WINDOW then
      table.remove(UISpecialFrames, index)
      isHeld = true
      return
    end
  end
end

local function releaseMainWindow()
  C_Timer.After(0, function()
    if isHeld and not dialog:IsShown() then
      isHeld = false
      table.insert(UISpecialFrames, MAIN_WINDOW)
    end
  end)
end

local function build()
  -- Named, because UISpecialFrames lists frames by name; Escape closes it.
  dialog = CreateFrame("Frame", "KezanDialog", UIParent)
  -- As high as each question needs (ns.ask); its texts can only be measured
  -- in a window that has a height already.
  dialog:SetSize(WIDTH, BUTTON_HEIGHT)
  dialog:SetPoint("TOP", UIParent, "TOP", 0, -190)
  dialog:SetFrameStrata("DIALOG")
  dialog:SetClampedToScreen(true)
  dialog:EnableMouse(true)
  dialog:Hide()
  ns.panel(dialog, "popup")
  table.insert(UISpecialFrames, dialog:GetName())

  dialog.title = ns.text(dialog, "title")
  dialog.title:SetPoint("TOPLEFT", PADDING, -PADDING)
  dialog.title:SetWidth(WIDTH - 2 * PADDING - CLOSE_ROOM)
  dialog.title:SetJustifyH("LEFT")
  dialog.title:SetWordWrap(true)
  dialog.text = ns.text(dialog, "value")
  dialog.text:SetPoint("TOPLEFT", dialog.title, "BOTTOMLEFT", 0, -GAP)
  dialog.text:SetWidth(WIDTH - 2 * PADDING)
  dialog.text:SetJustifyH("LEFT")
  dialog.text:SetWordWrap(true)
  dialog.text:SetSpacing(2)
  ns.closeButton(dialog):SetPoint("TOPRIGHT", -9, -9)

  local cancel = ns.button(dialog, "normal", "Cancel", function()
    dialog:Hide()
  end)
  cancel:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  cancel:SetPoint("BOTTOMRIGHT", -PADDING, PADDING - 2)
  dialog.accept = ns.button(dialog, "main", "", function()
    local run = dialog.question.run
    dialog:Hide()
    run()
  end)
  dialog.accept:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  dialog.accept:SetPoint("RIGHT", cancel, "LEFT", -GAP, 0)

  dialog:SetScript("OnShow", holdMainWindow)
  dialog:SetScript("OnHide", function()
    GameTooltip:Hide()
    releaseMainWindow()
  end)
end

function ns.ask(question)
  if not dialog then
    build()
  end
  dialog.question = question
  dialog.title:SetText(question.title)
  dialog.text:SetText(question.text)
  dialog.accept:SetText(question.accept)
  ns.scaleWithMainWindow(dialog)
  dialog:Show()
  dialog:SetHeight(PADDING + dialog.title:GetStringHeight() + GAP + dialog.text:GetStringHeight() + 2 * GAP
    + BUTTON_HEIGHT + PADDING)
  dialog:Raise()
end

function ns.withdrawQuestion(id)
  if dialog and dialog:IsShown() and dialog.question.id == id then
    dialog:Hide()
  end
end
