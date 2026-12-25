-- In-game layer: what a session's loot is worth now (#75), a session detail
-- block (UI/SessionDetail.lua) under the sold line: a stopped session's loot
-- at today's item values beside its values at stop (tracker:todayValues),
-- "At today's prices: 38g/h (-38%) · biggest faller: Arcane Crystal -53%",
-- hidden while the change is under 1%. Worked out each time the detail is
-- shown and never saved: Re-price keeps today's values, as the player
-- chooses. The current session has no such line: its values are today's.
-- The line wraps to a second when it is too long for the pane, and hovering
-- it explains it. It reads nothing but the tracker's calls and the session
-- core.

local _, ns = ...

-- The colour of a tooltip line's label, as the client's own labels.
local LABEL = { r = 1, g = 0.82, b = 0 }

-- The block's line, and its tooltip, from tooltip(frame) when hovered.
local function buildLine(frame, tooltip)
  frame.line = ns.labelledLine(frame, 1, "At today's prices")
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
    return ns.fillLine(frame.line, text)
  end,
})
