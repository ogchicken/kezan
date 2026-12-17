-- In-game layer: what a session's loot is worth now and what part of it
-- is safe (#75), as two session detail blocks (UI/SessionDetail.lua), under
-- the sold line:
-- - today: a stopped session's loot at today's item values beside its
--   values at stop (tracker:todayValues), "At today's prices: 38g/h (-38%)
--   · biggest faller: Arcane Crystal -53%", hidden while the change is
--   under 1%. Worked out each time the detail is shown and never saved:
--   Re-price keeps today's values, as the player chooses. The current
--   session has no such line: its values are today's.
-- - haul: the session's haul, safe and needing the AH, with the days to
--   sell at TradeSkillMaster's region rates when TSM is loaded
--   (ns.Haul.of), "Haul 120g: 46g safe (coin and vendor) · 74g needs the
--   AH · about 3 days to sell at region rates (slowest: Runecloth)", for a
--   stopped session and the current one.
-- Each line wraps to a second when it is too long for the pane, and
-- hovering it explains it. It reads nothing but the tracker's calls and
-- the session core.

local _, ns = ...

local LINE_HEIGHT = 16

-- The colour of a tooltip line's label, as the client's own labels.
local LABEL = { r = 1, g = 0.82, b = 0 }

-- A line of text across the block, wrapping when it is too long for the
-- pane, and the block's own tooltip, from tooltip(frame) when hovered.
local function buildLine(frame, tooltip)
  frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.text:SetPoint("TOPLEFT")
  frame.text:SetWidth(ns.MAIN_WINDOW_PANE_WIDTH)
  frame.text:SetJustifyH("LEFT")
  frame.text:SetWordWrap(true)
  frame:EnableMouse(true)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    tooltip(self)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Shows `text` in the block's line and gives the block's height: one line,
-- or as many as the text wraps to.
local function fillLine(frame, text)
  frame.text:SetText(text)
  local height = frame.text:GetStringHeight()
  if not height or height <= 0 then
    return LINE_HEIGHT
  end
  return math.max(LINE_HEIGHT, math.ceil(height))
end

-- An item's change for a tooltip line: its link, then "-53%".
local function itemChangeText(item)
  return ns.TodayValues.itemText(item, function(link) return link end)
end

ns.addSessionDetailBlock({
  id = "today",
  build = function(frame)
    buildLine(frame, function(self)
      local today = self.today
      GameTooltip:SetText("At today's prices")
      GameTooltip:AddLine("This session's loot at today's item values, beside its values at stop. Raw gold"
        .. " counts the same. Re-price keeps today's values in the session.", 1, 1, 1, true)
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("At stop", ("%s, %s/h"):format(ns.shortMoneyText(today.thenTotal),
        ns.shortMoneyText(today.thenGph)), LABEL.r, LABEL.g, LABEL.b, 1, 1, 1)
      GameTooltip:AddDoubleLine("Today", ("%s, %s/h"):format(ns.shortMoneyText(today.nowTotal),
        ns.shortMoneyText(today.nowGph)), LABEL.r, LABEL.g, LABEL.b, 1, 1, 1)
      if today.faller then
        GameTooltip:AddDoubleLine("Biggest faller", itemChangeText(today.faller), LABEL.r, LABEL.g, LABEL.b, 1, 1, 1)
      end
      if today.riser then
        GameTooltip:AddDoubleLine("Biggest riser", itemChangeText(today.riser), LABEL.r, LABEL.g, LABEL.b, 1, 1, 1)
      end
      if today.unknown > 0 then
        local text = today.unknown == 1 and "1 item hasn't loaded yet, so it keeps its value from stop."
          or ("%d items haven't loaded yet, so they keep their values from stop."):format(today.unknown)
        GameTooltip:AddLine(text, 0.6, 0.6, 0.6, true)
      end
    end)
  end,
  fill = function(frame, detail)
    if detail.current or not detail.key then
      return 0
    end
    local today = ns.tracker:todayValues(detail.key)
    local text = today and ns.TodayValues.line(today, ns.shortMoneyText)
    if not text then
      return 0
    end
    frame.today = today
    return fillLine(frame, text)
  end,
})

ns.addSessionDetailBlock({
  id = "haul",
  build = function(frame)
    buildLine(frame, function(self)
      local haul = self.haul
      GameTooltip:SetText("Safe versus AH")
      GameTooltip:AddLine("Safe: the raw gold, and the items valued at their vendor value, which a merchant"
        .. " pays. Needs the AH: the items valued at an AH value, a fixed price or a disenchant value.",
        1, 1, 1, true)
      if haul.days then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("Days to sell: the units of each such item over how many sell a day across the"
          .. " region (TSM region), the slowest item's. %s is the slowest."):format(haul.slowest), 1, 1, 1, true)
        GameTooltip:AddLine(ns.priceSourceCredit("tsm"), 0.6, 0.6, 0.6, true)
      end
    end)
  end,
  fill = function(frame, detail)
    local haul = ns.Haul.of(detail)
    local text = ns.Haul.line(haul, ns.shortMoneyText)
    if not text then
      return 0
    end
    frame.haul = haul
    return fillLine(frame, text)
  end,
})
