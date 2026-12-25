-- In-game layer: the full-bags line (Core/BagPlan.lua, ADR 0009). While a
-- loot window is open and no ordinary bag slot is free, a small line beside
-- it names the least valuable stack that may go, with its count when the
-- bags hold a stack of another size too, and none that a copy that may not
-- go could be taken for. It deletes nothing: a click on it opens the Bag
-- plan section.
--
-- It waits a moment before it shows, so that auto-looting, which opens and
-- closes the window at once, never flashes it. It goes above the loot
-- window, or below it when there is no room, or near the top of the screen
-- when another addon shows a loot window of its own.
--
-- For the settings: ns.isFullBagsLineOn() and ns.setFullBagsLine(on).

local _, ns = ...

local BagPlan = ns.BagPlan

local SHOW_DELAY = 0.3 -- seconds from the loot window's opening
local WIDTH = 280
local PADDING = 13
local GAP = 4 -- from the loot window
local FALLBACK = { x = 0, y = -120 }

local line -- built the first time it is needed
local lootOpen = false
-- Whether the loot window has been open for SHOW_DELAY.
local isWaitOver = false
-- Counts the loot windows opened, so that a wait started for one doesn't
-- show the line for the next too early.
local opened = 0

-- KezanDB.fullBagsLine is false while the player has it off, else absent
-- or true.
function ns.isFullBagsLineOn()
  return ns.db.fullBagsLine ~= false
end

local function build()
  line = CreateFrame("Button", nil, UIParent)
  -- As high as its text needs, which can only be measured in a frame that
  -- has a place and a height already.
  line:SetPoint("CENTER")
  line:SetSize(WIDTH, 2 * PADDING)
  -- As the loot window's own.
  line:SetFrameStrata("HIGH")
  line:SetClampedToScreen(true)
  ns.panel(line, "popup")
  local light = ns.addRowHighlight(line)
  light:ClearAllPoints()
  light:SetPoint("TOPLEFT", 6, -6)
  light:SetPoint("BOTTOMRIGHT", -6, 6)
  line.text = ns.text(line, "value")
  line.text:SetPoint("TOPLEFT", PADDING, -PADDING)
  line.text:SetWidth(WIDTH - 2 * PADDING)
  line.text:SetJustifyH("LEFT")
  line:SetScript("OnClick", function()
    ns.openMainWindow("bags")
  end)
  line:SetScript("OnEnter", function(self)
    ns.showBagRowTooltip(self, self.planRow, "Click to open the bag plan.")
  end)
  line:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  line:Hide()
end

local function update()
  local least
  if lootOpen and isWaitOver and ns.db and ns.isFullBagsLineOn() and ns.freeBagSlots() == 0 then
    local plan = ns.bagPlan()
    least = plan and BagPlan.leastValuable(plan)
  end
  if not least then
    if line then
      line:Hide()
    end
    return
  end
  if not line then
    build()
  end
  line.planRow = least.stack
  line:Show()
  local count = least.slot.count
  line.text:SetText(("Bags full. Worth least: %s%s, about %s"):format(least.row.link,
    (count > 1 or least.others) and (" x%d"):format(count) or "", ns.shortMoneyText(least.value)))
  line:SetHeight(line.text:GetStringHeight() + 2 * PADDING)
  ns.placeBeside(line, LootFrame, { "above", "below" }, GAP, FALLBACK)
end

function ns.setFullBagsLine(on)
  ns.db.fullBagsLine = on and true or false
  update()
end

ns.onWindow(function(window, isOpen)
  if window ~= "loot" then
    return
  end
  lootOpen, isWaitOver = isOpen, false
  update()
  if isOpen then
    opened = opened + 1
    local this = opened
    C_Timer.After(SHOW_DELAY, function()
      if this == opened and lootOpen then
        isWaitOver = true
        update()
      end
    end)
  end
end)

ns.onBagPlanChange(function()
  if lootOpen then
    update()
  end
end)
