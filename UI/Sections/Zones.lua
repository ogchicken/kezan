-- In-game layer: the Zones section of the main window. It compares farms
-- by place: tracker:zoneStats(), the history grouped by start zone, one row
-- per zone in a table its headings sort (UI/SortableTable.lua). It reads
-- nothing but the tracker.
--
-- Clicking a column heading sorts the rows by that column, and clicking it
-- again reverses the order; an arrow beside the heading shows which column
-- and which way. Numbers sort highest first, the zone A to Z, and the rows
-- start by average GPH, the order the tracker gives them in. A row of
-- choice buttons above the table, This character and All characters, as
-- the Ledger's, picks whose sessions it counts. Neither choice is saved:
-- the section opens on all characters, by GPH, after a reload. Money cells
-- show whole gold from 1 gold up (ns.wholeMoneyText), so that nine
-- columns fit.
--
-- A zone whose sessions, those its GPH counts, last under 15 minutes in all
-- (`isShort`) has a "*"
-- beside its GPH and comes after the others whichever rate the table is
-- sorted by, since a few lucky minutes would lead it. So does a zone all of
-- whose sessions have a price to check (`isUnranked`; Core/PriceDoubt.lua).
-- Best GPH is "—" for a
-- zone with no session that long.
--
-- Net GPH is the net gold of the zone's sessions over their active time,
-- those stored before spending was counted left out ("—" when every one
-- was); Deaths the player's deaths in its sessions, raid nights left out
-- (#74).
--
-- A second choice beside the scope, All time or since the last hotfix
-- (UI/PatchFilter.lua), counts only the sessions started since; it isn't
-- saved either. Clicking a row opens the zone's page (UI/ZonePage.lua),
-- which keeps both choices; Back returns to the table.
--
-- The Today column is the GPH of the zone's sessions at today's item
-- values (tracker:zoneTodayValues, #75), worked out when the pane is shown
-- and kept while the player sorts or changes scope, and worked out again
-- when what items are worth changes or their info arrives
-- (Game/Changes.lua). Hovering a row
-- shows when the zone was last played and, beside Today, the items that
-- fell and rose most in value since those sessions stopped.
--
-- The table is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, while the window is open, whenever a session
-- stops, is deleted or re-priced or anything else becomes of one, a value
-- changes, item info arrives or a mob's name is learned
-- (Game/Changes.lua). The sections made from the same
-- sessions, such as Mobs and Items, hook ns.refreshZones and so follow the
-- sessions and values too.
--
-- For other modules:
--   ns.refreshZones() rebuilds the table if the section is on screen.

local _, ns = ...

local BUTTON_HEIGHT = 24
local SECTION_GAP = 10
local SHORT_MARK = "*"

-- A rate a zone is sorted by; none for one that isn't ranked, so that it
-- comes last either way.
local function ranked(rate)
  return function(row)
    if row.isUnranked then
      return nil
    end
    return rate(row)
  end
end

-- The table's columns, left to right, as UI/ListView.lua's, with sortValue:
-- what the column sorts a zone row by. A column with ascendingFirst sorts
-- lowest first on its first click; the others sort highest first.
local COLUMNS = {
  {
    heading = "Zone", width = 108, justify = "LEFT", ascendingFirst = true,
    text = function(row) return ns.startZoneText(row.zone) end,
    sortValue = function(row) return ns.startZoneText(row.zone) end,
  },
  {
    heading = "Sessions", width = 44, justify = "RIGHT",
    text = function(row) return tostring(row.sessions) end,
    sortValue = function(row) return row.sessions end,
  },
  {
    heading = "Active", width = 48, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
    sortValue = function(row) return row.activeTime end,
  },
  {
    heading = "Total", width = 56, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.total) .. (row.toCheck > 0 and ns.CHECK_MARK or "") end,
    sortValue = function(row) return row.total end,
  },
  {
    heading = "GPH", width = 52, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.gph) .. (row.isUnranked and SHORT_MARK or "") end,
    sortValue = ranked(function(row) return row.gph end),
    barValue = ranked(function(row) return row.gph end),
  },
  {
    heading = "Best GPH", width = 52, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.bestGph) end,
    sortValue = ranked(function(row) return row.bestGph end),
  },
  {
    heading = "Net GPH", width = 52, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.netGph) end,
    tone = function(row) return ns.moneyTone(row.netGph) end,
    -- A zone with no net GPH, its sessions from before spending was
    -- counted, comes last.
    sortValue = ranked(function(row) return row.netGph end),
  },
  {
    heading = "Today", width = 52, justify = "RIGHT",
    text = function(row) return ns.wholeMoneyText(row.todayGph) end,
    sortValue = ranked(function(row) return row.todayGph end),
  },
  {
    heading = "Deaths", width = 38, justify = "RIGHT",
    text = function(row) return tostring(row.deaths) end,
    sortValue = function(row) return row.deaths end,
  },
}
local GPH_COLUMN = 5

-- The scopes, in button order: the character to ask the tracker for (nil
-- for every character), and what the table says with no sessions.
local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No sessions on this character yet.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No sessions yet. Press Start on the frame, or type /kz start where you farm.",
  },
}

local pane -- the section's pane, built when it is first shown
local zoneTable -- the SortableTable of zones, which keeps the sort order
local scopeRow -- the choice of scope

-- The scope on screen.
local scope = "all"

-- Each scope's zones at today's values, by scope id and side of the
-- hotfix chosen, until the pane is shown again or a session stops: valuing
-- the whole history is the slowest part of a rebuild.
local todayByScope = {}

local listView -- the choices and the table
local pageView -- the page of one zone (UI/PageView.lua)
local patchFilter
-- The zone whose page is open, nil while the table is shown: { zone,
-- character, since, scopeLabel, expanded, refresh }, zone nil when unknown
-- and the rest as ns.zonePageLines takes it.
local shownZone

local function chosenScope()
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      return entry
    end
  end
end

local function showList()
  ns.clearTrail()
  shownZone = nil
  pageView.frame:Hide()
  listView:Show()
end

-- Fills the zone's page, or goes back to the table when no session is left
-- there, as after they were deleted.
local function fillPage(retainScroll)
  local page = ns.tracker:zonePage(shownZone.zone, shownZone.character, shownZone.since)
  if not page then
    showList()
    return
  end
  pageView:show(("%s · %s"):format(ns.startZoneText(shownZone.zone), shownZone.scopeLabel),
    ns.zonePageLines(page, shownZone), retainScroll)
end

local function openPage(view)
  shownZone = view
  listView:Hide()
  pageView.frame:Show()
  fillPage(false)
end

-- Rebuilds the table, and the page when it is open. `retainScroll` keeps
-- the scroll position, for a refresh of the same view; a new order or
-- scope starts at the top.
local function rebuild(retainScroll)
  if shownZone then
    fillPage(true)
  end
  local chosen = chosenScope()
  local key = ("%s|%s"):format(scope, tostring(patchFilter.since))
  todayByScope[key] = todayByScope[key] or ns.tracker:zoneTodayValues(chosen.character(), patchFilter.since)
  local rows = ns.tracker:zoneStats(chosen.character(), patchFilter.since)
  for _, row in ipairs(rows) do
    local today = todayByScope[key][row.zone or false]
    row.todayGph = today and today.todayGph
    row.faller, row.riser = today and today.faller, today and today.riser
  end
  zoneTable:setRows(rows, retainScroll)
  zoneTable.emptyText:SetText(patchFilter:emptyText("sessions", chosen.empty))
  zoneTable.emptyText:SetShown(#rows == 0)
  scopeRow:SetChoice(scope)
end

-- An item as the tooltip names it: its link.
local function linkText(link)
  return link
end

-- Fills a table row from a zone row. The ScrollBox recycles row frames, so
-- a frame gets its cells and tooltip the first time it is used.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS)
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.startZoneText(self.zone))
      GameTooltip:AddLine("Last played " .. ns.timestampText(self.lastPlayedAt), 1, 1, 1)
      GameTooltip:AddDoubleLine("GPH", ns.signedMoneyText(self.entry.gph), 1, 0.82, 0, 1, 1, 1)
      GameTooltip:AddDoubleLine("Net GPH", ns.signedMoneyText(self.entry.netGph), 1, 0.82, 0, 1, 1, 1)
      if self.entry.isShort then
        GameTooltip:AddLine((SHORT_MARK .. " Under %d minutes %s: too little to rank, so it comes after the"
          .. " others."):format(ns.Records.MIN_SECONDS / 60,
          self.entry.toCheck > 0 and self.entry.toCheck < self.entry.sessions and "without what is to check"
            or "in all"), 1, 1, 1, true)
      end
      if self.entry.toCheck > 0 then
        GameTooltip:AddLine(ns.zonePriceCheckText(self.entry), 1, 0.6, 0.2, true)
      end
      GameTooltip:AddLine(ns.bestGphText(), 0.6, 0.6, 0.6, true)
      GameTooltip:AddLine("Net GPH: net gold, after spending and consumables used, per hour. Deaths leave"
        .. " out raid nights.", 0.6, 0.6, 0.6, true)
      GameTooltip:AddLine("Today: the GPH of these sessions at today's item values, not today's own GPH.",
        0.6, 0.6, 0.6, true)
      if self.faller or self.riser then
        GameTooltip:AddLine(" ")
        for _, change in ipairs({ { label = "Biggest faller", item = self.faller },
          { label = "Biggest riser", item = self.riser } }) do
          if change.item then
            GameTooltip:AddDoubleLine(change.label, ns.TodayValues.itemText(change.item, linkText),
              1, 0.82, 0, 1, 1, 1)
          end
        end
      end
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("Click for the zone's page.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
      GameTooltip:Hide()
      ns.clearTrail()
      local chosen = chosenScope()
      openPage({
        zone = self.zone, character = chosen.character(), since = patchFilter.since,
        scopeLabel = patchFilter:withLabel(chosen.label), expanded = {},
        refresh = function()
          fillPage(true)
        end,
      })
    end)
  end
  row.entry, row.zone, row.lastPlayedAt = entry, entry.zone, entry.lastPlayedAt
  row.faller, row.riser = entry.faller, entry.riser
  ns.ListView.fill(row.cells, COLUMNS, entry)
end

local function build()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  pageView = ns.PageView.new(pane, function()
    if not ns.goBack() then
      showList()
    end
  end)
  scopeRow = ns.choiceRow(listView, SCOPES, BUTTON_HEIGHT, function(id)
    scope = id
    rebuild()
  end)
  scopeRow:SetPoint("TOPLEFT")
  patchFilter = ns.PatchFilter.new(listView, scopeRow, function()
    rebuild()
  end)

  zoneTable = ns.SortableTable.new(listView, COLUMNS, -BUTTON_HEIGHT - SECTION_GAP, initRow, GPH_COLUMN, true)
end

local function refresh()
  todayByScope = {}
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

function ns.refreshZones()
  refresh()
end

ns.onChange(function(changes)
  if changes.values or changes.sessions then
    ns.refreshZones()
  elseif changes.info or changes.names then
    refresh()
  end
end)

-- Returning here by Back opens the same zone's page again, or the table.
ns.addTrailPlace("zones", function()
  local shown = shownZone
  return function()
    ns.openMainWindow("zones")
    if shown == nil then
      showList()
    elseif shown ~= shownZone then
      openPage(shown)
    end
  end
end)

ns.addMainWindowSection("zones", "Zones", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    todayByScope = {}
    rebuild()
  end)
end)
