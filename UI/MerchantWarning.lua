-- In-game layer: the warning before vendoring (Core/BagPlan.lua, ADR 0009).
-- While a merchant is open, a small panel beside the merchant window names
-- what in the bags is worth clearly more elsewhere, the most first. It only
-- warns: it stops no sale and presses no button.
--
-- The panel is Kezan's own frame, a child of UIParent. It sits beside
-- MerchantFrame, or, when another addon shows a merchant window of its own,
-- at a fixed place near the top of the screen. Only its close button takes
-- clicks, which closes it until the merchant is next opened; clicks
-- anywhere else on it go through to what is under it. It fills again a
-- moment after the bags change, and is hidden when it has nothing to name.
--
-- For the settings:
--   ns.isMerchantWarningOn() and ns.setMerchantWarning(on);
--   ns.merchantWarningGain() and ns.setMerchantWarningGain(copper), the
--     least a stack gains elsewhere to be named.

local _, ns = ...

local BagPlan = ns.BagPlan

local WIDTH = 290
local PADDING = 10
local TITLE_HEIGHT = 22
local ROW_GAP = 6
local GAP = 4 -- from the merchant window
local FALLBACK = { x = 0, y = -120 }

local panel -- built the first time there is something to name
local rows = {}
local moreText
local merchantOpen = false
-- Whether the player closed the panel for this visit to the merchant.
local closedForVisit = false

-- KezanDB.merchantWarning is false while the player has it off, and
-- KezanDB.merchantWarningGain the least gain chosen, in copper; each
-- absent until changed.
function ns.isMerchantWarningOn()
  return ns.db.merchantWarning ~= false
end

function ns.merchantWarningGain()
  return ns.db.merchantWarningGain or BagPlan.DEFAULT_MIN_GAIN
end

-- One warning's row: the item, then what it pays elsewhere and what can't
-- be undone. Its tooltip is the item's, with all that is behind the
-- answer.
local function newRow(index)
  local row = CreateFrame("Frame", nil, panel)
  row:SetWidth(WIDTH - 2 * PADDING)
  row.item = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.item:SetPoint("TOPLEFT")
  row.item:SetWidth(WIDTH - 2 * PADDING)
  row.item:SetJustifyH("LEFT")
  row.item:SetWordWrap(false)
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  row.text:SetPoint("TOPLEFT", row.item, "BOTTOMLEFT", 0, -2)
  row.text:SetWidth(WIDTH - 2 * PADDING)
  row.text:SetJustifyH("LEFT")
  if index == 1 then
    row:SetPoint("TOPLEFT", PADDING, -PADDING - TITLE_HEIGHT)
  else
    row:SetPoint("TOPLEFT", rows[index - 1], "BOTTOMLEFT", 0, -ROW_GAP)
  end
  row:SetScript("OnEnter", function(self)
    ns.showBagRowTooltip(self, self.planRow)
  end)
  row:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  -- The mouse shows the tooltip, and its clicks go through.
  row:SetMouseClickEnabled(false)
  row:SetMouseMotionEnabled(true)
  rows[index] = row
  return row
end

local function build()
  panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  panel:SetWidth(WIDTH)
  panel:SetFrameStrata("MEDIUM")
  panel:SetClampedToScreen(true)
  ns.addBackdrop(panel, 0.9)
  panel:EnableMouse(false)
  panel:Hide()

  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", PADDING, -PADDING)
  title:SetText("Worth more elsewhere")

  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function()
    closedForVisit = true
    panel:Hide()
  end)

  moreText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
end

-- Fills the panel with `warnings` and sizes it to them.
local function fill(warnings, more)
  local height = PADDING + TITLE_HEIGHT
  for index, warning in ipairs(warnings) do
    local row = rows[index] or newRow(index)
    local count = warning.row.count
    row.planRow = warning.row
    row.item:SetText(count > 1 and ("%s x%d"):format(warning.row.link, count) or warning.row.link)
    row.text:SetText(table.concat(BagPlan.warningLines(warning, ns.shortMoneyText), "\n"))
    row:SetHeight(row.item:GetStringHeight() + 2 + row.text:GetStringHeight())
    row:Show()
    height = height + row:GetHeight() + (index > 1 and ROW_GAP or 0)
  end
  for index = #warnings + 1, #rows do
    rows[index]:Hide()
  end
  moreText:SetShown(more > 0)
  if more > 0 then
    moreText:ClearAllPoints()
    moreText:SetPoint("TOPLEFT", rows[#warnings], "BOTTOMLEFT", 0, -ROW_GAP)
    moreText:SetText(("and %d more in the bag plan"):format(more))
    height = height + ROW_GAP + moreText:GetStringHeight()
  end
  panel:SetHeight(height + PADDING)
end

local function update()
  local plan = merchantOpen and not closedForVisit and ns.db and ns.isMerchantWarningOn() and ns.bagPlan() or nil
  local warnings, more = {}, 0
  if plan then
    warnings, more = BagPlan.warnings(plan, ns.merchantWarningGain(), BagPlan.MAX_WARNINGS)
  end
  if #warnings == 0 then
    if panel then
      panel:Hide()
    end
    return
  end
  if not panel then
    build()
  end
  -- Shown first: a hidden frame's text may not know its height.
  panel:Show()
  fill(warnings, more)
  ns.placeBeside(panel, MerchantFrame, { "right", "left" }, GAP, FALLBACK)
end

function ns.setMerchantWarning(on)
  ns.db.merchantWarning = on and true or false
  update()
end

function ns.setMerchantWarningGain(copper)
  ns.db.merchantWarningGain = copper
  update()
end

ns.onWindow(function(window, isOpen)
  if window ~= "merchant" then
    return
  end
  merchantOpen = isOpen
  closedForVisit = false
  if isOpen then
    -- A frame later, once the merchant window has its place.
    C_Timer.After(0, update)
  else
    update()
  end
end)

ns.onBagPlanChange(function()
  if merchantOpen then
    update()
  end
end)
