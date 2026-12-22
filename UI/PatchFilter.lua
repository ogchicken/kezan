-- In-game layer: patch markers as the player sees them (the session core's
-- Core/PatchMarkers.lua): the choice "All time" or "Since 17 Dec" beside
-- the character filter of the Zones, Mobs and Nodes sections, and the line
-- a mob's or a node's drill-down (UI/DropTable.lua) says when its figures
-- mix sessions from both sides of a hotfix. The choice is each section's
-- own and isn't saved: it opens on All time after a reload.
--
-- For the sections, ns.PatchFilter.new(parent, x, onChange) builds the two
-- buttons in the row at `parent`'s top, from `x` in; onChange() runs when
-- the player picks the other one. It returns the filter:
--   filter.since, what the tracker's calls take: nil for all time;
--   filter:withLabel(text): `text`, with " · Since 17 Dec" after it when
--     that is chosen;
--   filter:emptyText(noun, text): what an empty list says: `text`, or,
--     while older ones are left out, "No sessions since 17 Dec. ...".

local _, ns = ...

local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local ALL_WIDTH = 80
local SINCE_WIDTH = 100
local LINE_HEIGHT = 16

-- What a marker changed, for a tooltip: `parts`, its texts for mobs or
-- for nodes, or both.
local function changesText(marker, parts)
  return ("The %s hotfix: %s."):format(marker.label, table.concat(parts, "; "))
end

local function sidesText(marker)
  return ("Sessions started on %s count as before it, since its hour isn't known."):format(marker.label)
end

local PatchFilter = {}
PatchFilter.__index = PatchFilter

function PatchFilter:mark()
  self.allButton:SetSelected(self.since == nil)
  self.sinceButton:SetSelected(self.since ~= nil)
end

function PatchFilter:withLabel(text)
  if self.since == nil then
    return text
  end
  return ("%s · %s"):format(text, ns.PatchMarkers.sinceText(self.marker))
end

function PatchFilter:emptyText(noun, text)
  if self.since == nil then
    return text
  end
  return ("No %s since %s. Pick All time for the earlier ones."):format(noun, self.marker.label)
end

ns.PatchFilter = {}

function ns.PatchFilter.new(parent, x, onChange)
  local marker = ns.PatchMarkers.latest()
  local filter = setmetatable({ marker = marker }, PatchFilter)
  local function choose(since)
    return function()
      filter.since = since
      filter:mark()
      onChange()
    end
  end
  filter.allButton = ns.choiceButton(parent, "All time", ALL_WIDTH, BUTTON_HEIGHT, choose(nil))
  filter.allButton:SetPoint("TOPLEFT", x, 0)
  filter.sinceButton = ns.choiceButton(parent, ns.PatchMarkers.sinceText(marker), SINCE_WIDTH, BUTTON_HEIGHT,
    choose(marker.at))
  filter.sinceButton:SetPoint("TOPLEFT", x + ALL_WIDTH + BUTTON_GAP, 0)
  filter.sinceButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(ns.PatchMarkers.sinceText(marker))
    local parts = {}
    for _, field in ipairs({ "mobs", "nodes" }) do
      table.insert(parts, marker[field])
    end
    GameTooltip:AddLine(changesText(marker, parts), 1, 1, 1, true)
    GameTooltip:AddLine(sidesText(marker), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  filter.sinceButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  filter:mark()
  return filter
end

ns.addDropDetailBlock({
  id = "patch",
  build = function(frame)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.text:SetPoint("LEFT")
    frame.text:SetPoint("RIGHT")
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(false)
    frame.text:SetTextColor(1, 0.6, 0.2)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self)
      local sides = self.sides
      local change = sides.marker[sides.field == "mobs" and "mobs" or "nodes"]
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
      GameTooltip:SetText("Before and since a hotfix")
      if change then
        GameTooltip:AddLine(changesText(sides.marker, { change }), 1, 1, 1, true)
      end
      GameTooltip:AddLine(("Its figures average both. Go back to the list and pick %s for what it gives now."):format(
        ns.PatchMarkers.sinceText(ns.PatchMarkers.latest())), 1, 1, 1, true)
      GameTooltip:AddLine(sidesText(sides.marker), 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end,
  fill = function(frame, entry)
    if not entry.patch then
      return 0
    end
    frame.sides = entry.patch
    frame.text:SetText(ns.PatchMarkers.sidesText(entry.patch))
    return LINE_HEIGHT
  end,
})
