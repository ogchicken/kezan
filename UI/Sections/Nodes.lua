-- In-game layer: the Nodes section of the main window, node yields across
-- sessions (Core/DropTables.lua). tracker:nodeStats() groups the history
-- and the current sessions by kind of gathering node, one row per object
-- ID: its name (the item it gave most units of, as the session detail
-- names nodes), how many were opened, in how many sessions, the value per
-- node, the time per node and nodes per hour (the nodes opened over the
-- active time of the sessions that opened them), for this character or
-- all, and for all time or since the last hotfix (UI/PatchFilter.lua),
-- sorted by any column. No choice is saved: it opens on all characters
-- and all time, most opened first, after a reload.
--
-- Clicking a row opens the node's drill-down (UI/DropTable.lua): per item,
-- its units per node, its chance per node and its mark,
-- tracker:nodeDropTable(); Back returns to the list.
--
-- The table, and the drill-down when it is open, is rebuilt when its pane
-- is shown and whenever the Zones table is (ns.refreshZones: a session
-- stopped, discarded or deleted). Since it counts the current session,
-- it is also rebuilt, with the Mobs section, a second after a loot window
-- closes, once for a burst of windows. It reads nothing but the tracker's
-- calls.
--
-- For other modules:
--   ns.openNodeDropTable(objectID, view) opens a node's drill-down from a
--     row of another view, as ns.openMobDropTable (UI/Sections/Mobs.lua).
--   ns.nodeName(row) names a node: the item it gave most of.

local _, ns = ...

local SCOPE_BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 4
local SECTION_GAP = 8

-- A node's name: the item it gave most of, or its object ID when it gave
-- only coin.
local function nodeName(row)
  return row.topLink or ("Object %d"):format(row.objectID)
end

ns.nodeName = nodeName

-- What a node's name sorts by: the item's name, not its link's colour.
local function nodeSortName(row)
  return row.topLink and (row.topLink:match("|h%[(.-)%]|h") or row.topLink) or nodeName(row)
end

-- The columns, as UI/SortableTable.lua's. They take 452 of the 536 pixels
-- beside the scroll bar.
local COLUMNS = {
  {
    heading = "Node", width = 150, justify = "LEFT", ascendingFirst = true,
    text = nodeName, sortValue = nodeSortName,
  },
  {
    heading = "Opened", width = 48, justify = "RIGHT",
    text = function(row) return tostring(row.opened) end,
    sortValue = function(row) return row.opened end,
  },
  {
    heading = "Sessions", width = 52, justify = "RIGHT",
    text = function(row) return tostring(row.sessions) end,
    sortValue = function(row) return row.sessions end,
  },
  {
    heading = "Value/node", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.valuePerNode) end,
    sortValue = function(row) return row.valuePerNode end,
  },
  {
    heading = "Time/node", width = 60, justify = "RIGHT",
    text = function(row) return ns.perNodeTimeText(row.secondsPerNode) end,
    -- The quickest first; unknown last.
    sortValue = function(row) return row.secondsPerNode and -row.secondsPerNode or -math.huge end,
  },
  {
    heading = "Nodes/h", width = 52, justify = "RIGHT",
    text = function(row) return ns.nodesPerHourText(row.nodesPerHour) end,
    sortValue = function(row) return row.nodesPerHour or -1 end,
  },
}
local OPENED_COLUMN = 2

-- The scopes, in button order, as the Mobs section's.
local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No nodes on this character yet. A node counts when you loot it during a session.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No nodes yet. A herb, a vein or a chest counts when you loot it during a session.",
  },
}

local pane -- the section's pane, built with the main window
local listView, nodeTable, dropDetail
local shownNode -- { objectID, character, since, scopeLabel } while the drill-down is open
local patchFilter -- the choice of all time or since a hotfix (UI/PatchFilter.lua)
local scopeButtons = {}
local scope = "all"

local function chosenScope()
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      return entry
    end
  end
end

local function showList()
  ns.clearTrail()
  shownNode = nil
  dropDetail.frame:Hide()
  listView:Show()
end

-- Fills the drill-down from the tracker, or goes back to the list when
-- no session opens the node any more, as after its sessions were deleted.
local function fillDrillDown(retainScroll)
  local entry = ns.tracker:nodeDropTable(shownNode.objectID, shownNode.character, shownNode.since)
  if not entry then
    showList()
    return
  end
  dropDetail:show(entry, ("%s · %s"):format(nodeName(entry), shownNode.scopeLabel), retainScroll)
end

-- Opens the drill-down of one kind of node, over the sessions of `view`: {
-- character, since, scopeLabel }.
local function openDrillDown(objectID, view)
  shownNode = { objectID = objectID, character = view.character, since = view.since, scopeLabel = view.scopeLabel }
  listView:Hide()
  dropDetail.frame:Show()
  fillDrillDown(false)
end

-- What the section's choices are, as openDrillDown takes them.
local function chosenView()
  local chosen = chosenScope()
  return {
    character = chosen.character(), since = patchFilter.since, scopeLabel = patchFilter:withLabel(chosen.label),
  }
end

local function rebuild(retainScroll)
  if shownNode then
    fillDrillDown(retainScroll)
  end
  local chosen = chosenScope()
  local rows = ns.tracker:nodeStats(chosen.character(), patchFilter.since)
  nodeTable:setRows(rows, retainScroll)
  nodeTable.emptyText:SetText(patchFilter:emptyText("nodes", chosen.empty))
  nodeTable.emptyText:SetShown(#rows == 0)
  for id, button in pairs(scopeButtons) do
    button:SetSelected(id == scope)
  end
end

local function showTooltip(row)
  local shown = row.entry
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(nodeName(shown))
  GameTooltip:AddLine(("Opened %d in %d session%s, %s each"):format(shown.opened, shown.sessions,
    shown.sessions == 1 and "" or "s", GetMoneyString(shown.valuePerNode)), 1, 1, 1)
  if shown.secondsPerNode then
    GameTooltip:AddLine(("One every %s of active time, %s an hour"):format(ns.perNodeTimeText(shown.secondsPerNode),
      ns.nodesPerHourText(shown.nodesPerHour)), 1, 1, 1)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Click for what it gives.", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function initRow(row, entry)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
      ns.clearTrail()
      openDrillDown(self.entry.objectID, chosenView())
    end)
  end
  row.entry = entry
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
end

local function build()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  dropDetail = ns.DropDetail.new(pane, "node", function()
    if not ns.goBack() then
      showList()
    end
  end)

  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(listView, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuild()
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + BUTTON_GAP), 0)
    scopeButtons[entry.id] = button
  end
  patchFilter = ns.PatchFilter.new(listView, #SCOPES * (SCOPE_BUTTON_WIDTH + BUTTON_GAP) + SECTION_GAP, function()
    rebuild()
  end)
  nodeTable = ns.SortableTable.new(listView, COLUMNS, -BUTTON_HEIGHT - SECTION_GAP, initRow, OPENED_COLUMN, true)
end

-- Opens the drop table of one kind of node from a row of another view, over
-- the sessions of `view`, as openDrillDown takes it; Back returns there.
function ns.openNodeDropTable(objectID, view)
  ns.followLink(function()
    ns.openMainWindow("nodes")
    openDrillDown(objectID, view)
  end)
end

-- Returning here by Back opens the same drop table again, or the list.
ns.addTrailPlace("nodes", function()
  local shown = shownNode
  return function()
    ns.openMainWindow("nodes")
    if shown then
      openDrillDown(shown.objectID, shown)
    else
      showList()
    end
  end
end)

local function refreshNodes()
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

-- Whenever the Zones table would be rebuilt, a session having stopped or
-- been deleted, so is this one if it is on screen.
hooksecurefunc(ns, "refreshZones", refreshNodes)

-- The current session's kills and drops arrive with its loot windows: a
-- second after one closes, the Mobs and Nodes sections on screen follow,
-- once however many windows close meanwhile.
local refreshPending = false
ns.on("LOOT_CLOSED", function()
  if refreshPending then
    return
  end
  refreshPending = true
  C_Timer.After(1, function()
    refreshPending = false
    ns.refreshMobs()
    refreshNodes()
  end)
end)

ns.addMainWindowSection("nodes", "Nodes", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild()
  end)
end)
