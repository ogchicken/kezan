-- In-game layer: a session's other gold, what quests and trades brought
-- while it ran (Core/OtherGold.lua). Every change of money that
-- Game/Money.lua puts in a money category goes to the tracker, which
-- keeps those of quests and trades while a session runs; and the session
-- detail (UI/SessionDetail.lua) shows them on a line of their own, when
-- there are any, as they are in none of its figures.
--
-- For other modules:
--   ns.otherGoldText(detail) reads a session detail's other gold for the
--     stop summary: "quests 3g 20s · trades 15g (not in GPH)", or nil.

local _, ns = ...

local FIGURE_HEIGHT = 16
-- The session detail's figure columns (UI/SessionDetail.lua), so that the
-- line is under them.
local LABEL_WIDTH = 110
local FIGURE_COLUMN_WIDTH = 270

ns.onMoneyChange(function(category, delta, owner)
  if ns.tracker then
    ns.tracker:otherMoney(category, delta, owner)
  end
end)

function ns.otherGoldText(detail)
  return ns.OtherGold.text(detail.otherGold, ns.signedMoneyText)
end

local function showTooltip(frame)
  GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
  GameTooltip:SetText("Other gold")
  GameTooltip:AddLine("Money from quests, and from trades less what you gave, while the session ran. You didn't"
    .. " farm it, so it is in no total and in no GPH.", 1, 1, 1, true)
  GameTooltip:Show()
end

local function fontString(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

ns.addSessionDetailBlock({
  id = "otherGold",
  build = function(frame)
    local label = fontString(frame, "GameFontNormalSmall", LABEL_WIDTH)
    label:SetPoint("TOPLEFT")
    label:SetText("Other gold")
    frame.value = fontString(frame, "GameFontHighlightSmall", 2 * FIGURE_COLUMN_WIDTH - LABEL_WIDTH)
    frame.value:SetPoint("TOPLEFT", LABEL_WIDTH, 0)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", showTooltip)
    frame:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end,
  fill = function(frame, detail)
    local text = ns.otherGoldText(detail)
    if not text then
      return 0
    end
    frame.value:SetText(text)
    return FIGURE_HEIGHT
  end,
})
