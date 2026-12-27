-- In-game layer: the session chart (tracker:sessionChart, Core/SessionChart.lua)
-- as the player sees it: the current session's net GPH along its active time,
-- a shaded line, with a dashed one at your usual here and a dot, in the
-- colour of its quality, where an uncommon or better item dropped, the most
-- notable alone once there are many. Hovering a dot shows the item, hovering
-- the chart says how to read it. At its left stand what its top and its foot
-- are, under it where it starts and ends. The Session section
-- (UI/SessionFigures.lua) and the GPH frame's Live layout (UI/LiveView.lua)
-- show it, in the colours of the design chosen (UI/Design.lua).
--
-- ns.ChartView.new(parent) builds one, for the caller to place by its
-- frame's top left corner:
--   view.frame, its frame;
--   view:setSize(width, height), its size, what stands at its left
--     included: AXIS_HEIGHT more is under it;
--   view:refresh(detail, usual) draws the current session's chart again.
--     detail: its session detail, nil with no session; usual: your usual
--     here (tracker:usualHere), nil when there is none.

local _, ns = ...

local Art = ns.Art

-- The shading is columns side by side, each about this wide, fainter to the
-- chart's foot.
local COLUMN_WIDTH = 2.5
local SHADE_FOOT, SHADE_TOP = 0.05, 0.5
-- The line's drawing is soft at its edges, which this includes.
local LINE_THICKNESS = 4
-- Your usual here: dashes this long, one every so many units.
local DASH_WIDTH, DASH_EVERY = 5, 9
-- A dot, the region its tooltip answers to, and how close two may be.
local MARK_SIZE, MARK_HOVER, MARK_APART = 10, 14, 9
local AXIS_GAP = 3
-- What keeps the chart from the amounts at its left.
local SCALE_GAP = 5

local NO_SESSION = "No session. Press Start where you farm."
local TOO_SOON = "The chart starts after 3 minutes."

local ChartView = { AXIS_HEIGHT = 15 }
ChartView.__index = ChartView

local function newText(parent, role, justify)
  local text = ns.text(parent, role)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  return text
end

-- A region that answers to the mouse without taking its clicks, so that the
-- window can still be dragged by it.
local function hoverOnly(frame, onEnter)
  frame:SetMouseMotionEnabled(true)
  frame:SetMouseClickEnabled(false)
  frame:SetScript("OnEnter", onEnter)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- A moment of active time on the chart's foot, in whole minutes: "53 min",
-- "5h 53m".
local function momentText(seconds)
  local minutes = math.floor(seconds / 60)
  if minutes < 60 then
    return ("%d min"):format(minutes)
  end
  return ("%dh %dm"):format(math.floor(minutes / 60), minutes % 60)
end

local function hasLoss(points)
  for _, point in ipairs(points) do
    if point.gph < 0 then
      return true
    end
  end
  return false
end

local function showChartTooltip(plot)
  local view = plot.view
  GameTooltip:SetOwner(plot, "ANCHOR_TOP")
  GameTooltip:SetText("Net GPH across the session")
  local window = view.chart and view.chart.window or ns.SessionChart.WINDOW_SECONDS
  GameTooltip:AddLine(("Each point is the %d minutes of active time before it, costs taken off. Paused time"
    .. " isn't on it."):format(window / 60), 1, 1, 1, true)
  if view.usual then
    GameTooltip:AddLine(("The dashed line is your usual here, %s an hour: the middle net GPH of your %d earlier"
      .. " sessions that started in this zone."):format(ns.signedMoneyText(view.usual.median), view.usual.sessions),
      1, 1, 1, true)
  end
  local most = ns.SessionChart.MOST_MARKS
  GameTooltip:AddLine(view.chart and #view.chart.marks > most
    and ("A dot is one of the best items, %d at most, by quality and then by worth: hover it."):format(most)
    or "A dot is an uncommon or better item: hover it.", 1, 1, 1, true)
  if view.chart and hasLoss(view.chart.points) then
    GameTooltip:AddLine("Where the session ran at a loss, the line lies on 0.", 0.6, 0.6, 0.6, true)
  end
  if view.chart and view.chart.isCut then
    GameTooltip:AddLine("What goes past the top is cut off, so that the rest can be read.", 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

local function showMarkTooltip(hover)
  local mark = hover.mark
  ns.showItemTooltip(hover, mark.link, function(tooltip)
    tooltip:AddLine(" ")
    tooltip:AddLine(("%s by %s of the session, worth %s."):format(
      mark.quantity == 1 and "Looted" or ("%d looted"):format(mark.quantity), momentText(mark.at),
      ns.signedMoneyText(mark.value)), 1, 1, 1, true)
  end)
end

-- The line's next piece, the next column or dot: made as needed, and used
-- again each time the chart is drawn.
local function pooled(pool, index, make)
  if not pool[index] then
    pool[index] = make()
  end
  return pool[index]
end

local function hideFrom(pool, index)
  for place = index, #pool do
    pool[place]:Hide()
  end
end

function ChartView:showMessage(message)
  for _, pool in ipairs({ self.pieces, self.shades, self.dashes, self.marks }) do
    hideFrom(pool, 1)
  end
  self.message:SetText(message)
  self.message:Show()
  for _, text in ipairs({ self.fromText, self.toText, self.topText, self.footText }) do
    text:SetText("")
  end
  self.legend:Hide()
  self:placePlot(0)
end

-- Gives the chart the view's width but for `scaleWidth` at its left.
function ChartView:placePlot(scaleWidth)
  self.scaleWidth = scaleWidth
  if self.width then
    self.plotWidth = self.width - scaleWidth
    self.plot:SetPoint("TOPLEFT", scaleWidth, 0)
    self.plot:SetSize(self.plotWidth, self.height)
  end
end

function ChartView:drawLine(points, xOf, yOf)
  local plot, tone = self.plot, ns.color("accent")
  for index = 2, #points do
    local piece = pooled(self.pieces, index - 1, function()
      local line = plot:CreateLine(nil, "ARTWORK")
      line:SetTexture(Art.FOLDER .. "Line")
      line:SetThickness(LINE_THICKNESS)
      return line
    end)
    local before, point = points[index - 1], points[index]
    piece:SetVertexColor(tone.r, tone.g, tone.b)
    piece:SetStartPoint("BOTTOMLEFT", plot, xOf(before.at), yOf(before.gph))
    piece:SetEndPoint("BOTTOMLEFT", plot, xOf(point.at), yOf(point.gph))
    piece:Show()
  end
  hideFrom(self.pieces, #points)
end

function ChartView:drawShade(chart, points, yOf)
  local tone = ns.color("accent")
  local count = math.floor(self.plotWidth / COLUMN_WIDTH + 0.5)
  local width = self.plotWidth / count
  for index = 1, count do
    local shade = pooled(self.shades, index, function()
      return self.plot:CreateTexture(nil, "BORDER")
    end)
    local at = chart.from + (chart.to - chart.from) * (index - 0.5) / count
    local height = yOf(ns.SessionChart.gphAt(points, at))
    shade:SetShown(height > 0)
    if height > 0 then
      shade:SetPoint("BOTTOMLEFT", (index - 1) * width, 0)
      shade:SetSize(width, height)
      Art.gradient(shade,
        { r = tone.r, g = tone.g, b = tone.b, a = SHADE_FOOT + (SHADE_TOP - SHADE_FOOT) * height / self.height },
        { r = tone.r, g = tone.g, b = tone.b, a = SHADE_FOOT })
    end
  end
  hideFrom(self.shades, count + 1)
end

function ChartView:drawUsual(yOf)
  local usual, tone = self.usual, ns.color("dim")
  self.legend:SetShown(usual ~= nil)
  local count = usual and math.floor(self.plotWidth / DASH_EVERY) or 0
  for index = 1, count do
    local dash = pooled(self.dashes, index, function()
      local texture = self.plot:CreateTexture(nil, "ARTWORK")
      texture:SetSize(DASH_WIDTH, 1)
      return texture
    end)
    dash:SetColorTexture(tone.r, tone.g, tone.b, 0.9)
    dash:SetPoint("BOTTOMLEFT", (index - 1) * DASH_EVERY, yOf(usual.median))
    dash:Show()
  end
  hideFrom(self.dashes, count + 1)
end

function ChartView:drawMarks(chart, xOf, yOf)
  local plot = self.plot
  local marks = ns.SessionChart.spaced(ns.SessionChart.notable(chart.marks),
    MARK_APART * (chart.to - chart.from) / self.plotWidth)
  for index, mark in ipairs(marks) do
    local hover = pooled(self.marks, index, function()
      local frame = CreateFrame("Frame", nil, plot)
      frame:SetSize(MARK_HOVER, MARK_HOVER)
      frame.dot = Art.picture(frame, "Mark", "OVERLAY")
      frame.dot:SetSize(MARK_SIZE, MARK_SIZE)
      frame.dot:SetPoint("CENTER")
      hoverOnly(frame, showMarkTooltip)
      return frame
    end)
    hover.mark = mark
    local color = ns.qualityColor(mark.quality)
    color = ns.toneOf(color.r, color.g, color.b)
    hover.dot:SetVertexColor(color.r, color.g, color.b)
    hover:ClearAllPoints()
    hover:SetPoint("CENTER", plot, "BOTTOMLEFT", xOf(mark.at), yOf(mark.gph))
    hover:Show()
  end
  hideFrom(self.marks, #marks + 1)
end

function ChartView:draw()
  local chart = self.chart
  if not chart or not self.width then
    self:showMessage(self.hasSession and TOO_SOON or NO_SESSION)
    return
  end
  self.message:Hide()
  self.topText:SetText(ns.wholeMoneyText(chart.top))
  self.footText:SetText("0")
  self:placePlot(math.ceil(self.topText:GetStringWidth()) + SCALE_GAP)
  local function xOf(at)
    return (at - chart.from) / (chart.to - chart.from) * self.plotWidth
  end
  -- A loss lies on the chart's foot, and a cut peak on its top.
  local function yOf(gph)
    return math.max(0, math.min(1, gph / chart.top)) * self.height
  end
  local points = ns.SessionChart.drawn(chart.points, chart.top)
  self:drawShade(chart, points, yOf)
  self:drawLine(points, xOf, yOf)
  self:drawUsual(yOf)
  self:drawMarks(chart, xOf, yOf)
  self.fromText:SetText(chart.from == 0 and "Start" or momentText(chart.from))
  self.toText:SetText(momentText(chart.to))
end

function ChartView:refresh(detail, usual)
  self.hasSession, self.usual = detail ~= nil, usual
  self.chart = ns.tracker:sessionChart(usual and usual.median)
  self:draw()
end

function ChartView:setSize(width, height)
  self.width, self.height = width, height
  self.frame:SetSize(width, height + ChartView.AXIS_HEIGHT)
  self:placePlot(self.scaleWidth or 0)
end

function ChartView.new(parent)
  local view = setmetatable({ pieces = {}, shades = {}, dashes = {}, marks = {} }, ChartView)
  view.frame = CreateFrame("Frame", nil, parent)
  view.plot = CreateFrame("Frame", nil, view.frame)
  view.plot:SetPoint("TOPLEFT")
  view.plot.view = view
  hoverOnly(view.plot, showChartTooltip)
  local foot = ns.rule(view.plot)
  foot:SetPoint("BOTTOMLEFT")
  foot:SetPoint("BOTTOMRIGHT")

  view.message = newText(view.plot, "dim", "CENTER")
  view.message:SetPoint("CENTER")
  view.fromText = newText(view.frame, "small", "LEFT")
  view.fromText:SetPoint("TOPLEFT", view.plot, "BOTTOMLEFT", 0, -AXIS_GAP)
  view.toText = newText(view.frame, "small", "RIGHT")
  view.toText:SetPoint("TOPRIGHT", view.plot, "BOTTOMRIGHT", 0, -AXIS_GAP)
  view.topText = newText(view.frame, "small", "RIGHT")
  view.topText:SetPoint("TOPRIGHT", view.plot, "TOPLEFT", -SCALE_GAP, 2)
  view.footText = newText(view.frame, "small", "RIGHT")
  view.footText:SetPoint("BOTTOMRIGHT", view.plot, "BOTTOMLEFT", -SCALE_GAP, -2)
  view.legend = newText(view.frame, "small", "CENTER")
  view.legend:SetPoint("TOP", view.plot, "BOTTOM", 0, -AXIS_GAP)
  view.legend:SetText("- - your usual here")
  ns.onDesign(function()
    view:draw()
  end)
  return view
end

ns.ChartView = ChartView
