-- In-game layer: your usual here (the session core's Core/Compare.lua): how
-- a session's net GPH stands against the median of the player's earlier
-- sessions in the same start zone, "+12% on your usual 54g here (9
-- sessions)". A session detail block under the figures
-- (UI/SessionDetail.lua), for the current session as it goes and for a
-- stopped one, and a line of /kz stop (UI/Commands.lua). It is green or
-- red from 5 earlier sessions on, white before; with fewer than 3 there is
-- no line. Hovering it says what it counts.
--
-- For other modules:
--   ns.usualHereText(detail) is the line for a session detail, nil when
--     there is nothing to compare.

local _, ns = ...

local LINE_HEIGHT = 16
local TONES = {
  better = { r = 0.25, g = 0.75, b = 0.25 },
  worse = { r = 0.88, g = 0.25, b = 0.25 },
}
local PLAIN = { r = 1, g = 1, b = 1 }

function ns.usualHereText(detail)
  local usual = ns.tracker:usualHere(detail)
  return usual and ns.Compare.line(usual, ns.shortMoneyText)
end

local function showTooltip(frame)
  local usual = frame.usual
  GameTooltip:SetOwner(frame, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText("Your usual here")
  GameTooltip:AddLine(("The middle net GPH of your %d earlier sessions that started in %s, every character's,"
    .. " each of 10 minutes or more. Raid nights are left out."):format(usual.sessions, frame.zone), 1, 1, 1, true)
  if usual.tooShort then
    GameTooltip:AddLine("This session is compared from 10 minutes of active time on.", 1, 1, 1, true)
  end
  if usual.sessions < ns.Compare.SOLID_SESSIONS then
    GameTooltip:AddLine(("With %d sessions it is a rough guide."):format(usual.sessions), 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

ns.addSessionDetailBlock({
  id = "usual",
  build = function(frame)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.text:SetPoint("LEFT")
    frame.text:SetPoint("RIGHT")
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(false)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", showTooltip)
    frame:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end,
  fill = function(frame, detail)
    local usual = ns.tracker:usualHere(detail)
    if not usual then
      return 0
    end
    frame.usual, frame.zone = usual, detail.startZone
    frame.text:SetText(ns.Compare.line(usual, ns.shortMoneyText))
    local color = TONES[usual.tone] or PLAIN
    frame.text:SetTextColor(color.r, color.g, color.b)
    return LINE_HEIGHT
  end,
})
