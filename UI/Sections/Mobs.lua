-- In-game layer: kills and value per mob as the player sees them
-- (Core/Kills.lua):
-- - in every session detail (UI/SessionDetail.lua), the current one in the
--   Session section and each stopped one: a grey note when the game hid
--   where some loot came from (but not on a raid night, where the game hides
--   it from every boss), and a Mobs & nodes tab: each
--   mob killed with its kills, loot value and value per kill, then, when
--   the session gathered any, each kind of node. A session stored before
--   kills were counted shows neither;
-- - the Mobs section of the main window: tracker:mobStats(), the history
--   and the current sessions grouped by mob, one row per mob, for this
--   character or all, sorted by any column as the Zones section's table
--   is; Net/kill is the value per kill less each session's costs shared
--   out over its kills, "—" (sorted last) when no session kept its costs.
--   Neither choice is saved: it opens on all
--   characters, most kills first, after a reload. A second choice counts
--   only the sessions since the last hotfix (UI/PatchFilter.lua).
--   Clicking a row opens the mob's drill-down (UI/DropTable.lua): its drop
--   table over the same sessions, tracker:mobDropTable(); Back returns
--   to the list;
-- - unit tooltips: hovering a mob the history or a current session knows
--   adds "Kezan: 1g 20s per kill (48 kills)" and, when it gave items, a
--   line of its three most valuable per kill ("Runecloth 0.82/kill ·
--   Pattern: Runecloth Bag 1 in 413", DropTables.tooltipText), while
--   "Show value per kill in mob tooltips" is ticked, as it is by default.
--   A mob whose GUID is secret, as inside instances, gets no line.
-- Mobs are named by ns.mobName (Game/LootSources.lua); a node by the item it
-- gave most of. The Mobs table, and the drill-down when it is open, is
-- rebuilt when its pane is shown, whenever the Zones table is
-- (ns.refreshZones: anything became of a session), as the current session
-- counts kills, loot and costs, when a mob's name is learned
-- (Game/Changes.lua), and through ns.refreshMobs.
--
-- For other modules:
--   ns.areMobTooltipsShown() and ns.setMobTooltipsShown(shown), for the
--     setting (UI/Settings.lua). Call them after ADDON_LOADED.
--   ns.openMobDropTable(npcID, view) opens a mob's drop table from a row
--     of another view, where Back returns; view: { character, since,
--     scopeLabel }, whose sessions it counts and from when.
--   ns.refreshMobs() rebuilds the table, and the drill-down when it is
--     open, if the section is on screen, as after a watch changes.

local _, ns = ...

local ListView = ns.ListView
local LINE_HEIGHT = 16
local BUTTON_HEIGHT = 24
local SECTION_GAP = 10
-- How many of a mob's drops its row tooltip lists.
local TOOLTIP_DROPS = 5

-- Whether unit tooltips show value per kill: KezanDB.mobTooltips, on
-- until the player unticks it.
function ns.areMobTooltipsShown()
  return ns.db.mobTooltips ~= false
end

function ns.setMobTooltipsShown(shown)
  ns.db.mobTooltips = shown
end

local function killsText(kills)
  return kills == 1 and "1 kill" or ("%d kills"):format(kills)
end

-- A node's name: the item it gave most of, or its object ID when it gave
-- only coin.
local function nodeName(node)
  return node.topLink or ("Object %d"):format(node.objectID)
end

ns.addSessionDetailBlock({
  id = "hiddenLoot",
  build = function(frame)
    frame.text = ns.text(frame, "dim")
    frame.text:SetPoint("LEFT")
    frame.text:SetPoint("RIGHT")
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(false)
  end,
  fill = function(frame, detail)
    local hidden = detail.hiddenLootWindows or 0
    if hidden == 0 or detail.raid then
      return 0
    end
    frame.text:SetText(hidden == 1
      and "The game didn't say which mob 1 loot window came from, as in instances, so that kill isn't counted."
      or ("The game didn't say which mob %d loot windows came from, as in instances, so those kills"
        .. " aren't counted."):format(hidden))
    return LINE_HEIGHT
  end,
})

-- The Mobs & nodes tab: each mob, then a heading row and each node. Its
-- columns read a mob, a node or the heading row.
local KILL_COLUMNS = {
  {
    heading = "Mob", width = 190, justify = "LEFT",
    text = function(e)
      if e.heading then
        return "Gathering node"
      end
      return e.npcID and ns.mobName(e.npcID) or nodeName(e)
    end,
    -- A mob has no picture of its own, so it has its best drop's; the
    -- heading row starts where the table's own heading does.
    icon = function(e)
      if e.heading then
        return false
      end
      return e.drops[1] and ListView.itemIcon(e.drops[1].link) or nil
    end,
  },
  {
    heading = "Kills", width = 50, justify = "RIGHT",
    text = function(e) return e.heading and "Opened" or tostring(e.kills or e.count) end,
  },
  {
    heading = "Loot value", width = 100, justify = "RIGHT",
    text = function(e) return e.heading and "Loot value" or ns.shortMoneyText(e.value) end,
    barValue = function(e) return e.value end,
  },
  {
    heading = "Value/kill", width = 100, justify = "RIGHT",
    text = function(e)
      if e.heading then
        return "Value/node"
      end
      return ns.shortMoneyText(e.valuePerKill or e.valuePerNode or 0)
    end,
  },
}

-- The tooltip of a mob's or a node's row: its name, then its drops by
-- value and its coin.
local function showKillTooltip(row)
  local shown = row.element
  if not shown or shown.heading then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if shown.npcID then
    GameTooltip:SetText(ns.mobName(shown.npcID))
    GameTooltip:AddLine(("%s, %s per kill"):format(killsText(shown.kills), ns.signedMoneyText(shown.valuePerKill)),
      1, 1, 1)
  else
    GameTooltip:SetText(nodeName(shown))
    GameTooltip:AddLine(("Opened %d, %s each"):format(shown.count, ns.signedMoneyText(shown.valuePerNode)), 1, 1, 1)
  end
  for index = 1, math.min(TOOLTIP_DROPS, #shown.drops) do
    local drop = shown.drops[index]
    GameTooltip:AddDoubleLine(("%s x%d"):format(drop.link, drop.quantity), ns.signedMoneyText(drop.value),
      1, 1, 1, 1, 1, 1)
  end
  if #shown.drops > TOOLTIP_DROPS then
    GameTooltip:AddLine(("and %d more"):format(#shown.drops - TOOLTIP_DROPS), 0.6, 0.6, 0.6)
  end
  if shown.coin > 0 then
    GameTooltip:AddDoubleLine("Coin", ns.signedMoneyText(shown.coin), 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:Show()
end

local function initKillRow(row, element)
  if not row.cells then
    row.cells = ListView.cells(row, KILL_COLUMNS)
    row.highlight = ns.addRowHighlight(row)
    row:SetScript("OnEnter", showKillTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.element = element
  -- The heading row does nothing under the mouse.
  row.highlight:SetShown(not element.heading)
  ListView.fill(row.cells, KILL_COLUMNS, element)
  -- The heading row reads as the table's own headings.
  for _, cell in ipairs(row.cells) do
    cell:SetTone(element.heading and "label" or "value")
  end
end

ns.addSessionDetailTab({
  id = "mobs", label = "Mobs & nodes",
  columns = KILL_COLUMNS,
  initRow = initKillRow,
  shown = function(detail) return detail.kills ~= nil end,
  empty = function(detail)
    if detail.current then
      return "No kills yet. A kill counts when you loot its corpse."
    end
    return "No kills or nodes in this session."
  end,
  elements = function(detail)
    local elements = {}
    for _, mob in ipairs(detail.mobs) do
      table.insert(elements, mob)
    end
    if #detail.objects > 0 then
      table.insert(elements, { heading = true })
      for _, node in ipairs(detail.objects) do
        table.insert(elements, node)
      end
    end
    return elements
  end,
})

-- Unit tooltips. The post call runs several times a second while a unit
-- is hovered, so a mob's totals are kept for a moment.
local CACHE_SECONDS = 1
local cached -- { npcID, at, total, dropsText }

local function mobTotal(npcID)
  local now = GetTime()
  if not cached or cached.npcID ~= npcID or now - cached.at > CACHE_SECONDS then
    local total = ns.tracker:mobTotal(npcID)
    -- Most units hovered were never killed: their drop table, a second
    -- pass over the history, is read only for a mob killed.
    local dropTable = total.kills > 0 and ns.tracker:mobDropTable(npcID) or nil
    cached = {
      npcID = npcID, at = now, total = total,
      dropsText = dropTable and ns.DropTables.tooltipText(dropTable),
    }
  end
  return cached.total, cached.dropsText
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
  if not ns.tracker or tooltip ~= GameTooltip or not ns.areMobTooltipsShown() or type(data) ~= "table" then
    return
  end
  local guid = data.guid
  if ns.isSecret(guid) or guid == nil then
    return
  end
  local kind, npcID = ns.Kills.source(guid)
  if kind ~= "mob" then
    return
  end
  local total, dropsText = mobTotal(npcID)
  if total.kills > 0 then
    tooltip:AddLine(("Kezan: %s per kill (%s%s)"):format(ns.signedMoneyText(total.valuePerKill),
      killsText(total.kills), total.isToCheck and ", check the price" or ""))
    if dropsText then
      tooltip:AddLine(dropsText, 1, 1, 1, true)
    end
  end
end)

-- The Mobs section. Its columns, as UI/ListView.lua's, with sortValue: what
-- the column sorts a mob row by; ascendingFirst as the Zones section's.
local COLUMNS = {
  {
    heading = "Mob", width = 140, justify = "LEFT", ascendingFirst = true,
    text = function(row) return ns.mobName(row.npcID) end,
    -- That of the item it gave most value of: a mob has none of its own.
    icon = function(row) return ListView.itemIcon(row.bestLink) end,
    sortValue = function(row) return ns.mobName(row.npcID) end,
  },
  {
    heading = "Kills", width = 44, justify = "RIGHT",
    text = function(row) return tostring(row.kills) end,
    sortValue = function(row) return row.kills end,
  },
  {
    heading = "Sessions", width = 52, justify = "RIGHT",
    text = function(row) return tostring(row.sessions) end,
    sortValue = function(row) return row.sessions end,
  },
  {
    heading = "Value/kill", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.valuePerKill) end,
    sortValue = function(row) return row.valuePerKill end,
    barValue = function(row) return row.valuePerKill end,
  },
  {
    heading = "Net/kill", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.netPerKill) end,
    tone = function(row) return ns.moneyTone(row.netPerKill) end,
    sortValue = function(row) return row.netPerKill end,
  },
  {
    heading = "Best zone", width = 130, justify = "LEFT", ascendingFirst = true,
    text = function(row) return ns.startZoneText(row.bestZone) end,
    sortValue = function(row) return ns.startZoneText(row.bestZone) end,
  },
}
local KILLS_COLUMN = 2

-- The scopes, in button order, as the Zones section's.
local SCOPES = {
  {
    id = "character", label = "This character",
    character = function() return ns.tracker.character end,
    empty = "No kills on this character yet. A kill counts when you loot its corpse during a session.",
  },
  {
    id = "all", label = "All characters",
    character = function() return nil end,
    empty = "No kills yet. A kill counts when you loot its corpse during a session.",
  },
}

local pane -- the section's pane, built when it is first shown
local listView, dropDetail -- the list, and the drill-down of one mob
local shownMob -- { npcID, character, since, scopeLabel } while the drill-down is open
local patchFilter -- the choice of all time or since a hotfix (UI/PatchFilter.lua)
local mobTable -- the SortableTable of mobs, which keeps the sort order
local scopeRow -- the choice of scope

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
  shownMob = nil
  dropDetail.frame:Hide()
  listView:Show()
end

-- Fills the drill-down from the tracker, or goes back to the list when
-- the mob has no kills left in it, as after its sessions were deleted.
local function fillDrillDown(retainScroll)
  local entry = ns.tracker:mobDropTable(shownMob.npcID, shownMob.character, shownMob.since)
  if not entry then
    showList()
    return
  end
  dropDetail:show(entry, ("%s · %s"):format(ns.mobName(shownMob.npcID), shownMob.scopeLabel), retainScroll)
end

-- Opens the drill-down of one mob, over the sessions of `view`: {
-- character, since, scopeLabel }.
local function openDrillDown(npcID, view)
  shownMob = { npcID = npcID, character = view.character, since = view.since, scopeLabel = view.scopeLabel }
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
  if shownMob then
    fillDrillDown(retainScroll)
  end
  local chosen = chosenScope()
  local rows = ns.tracker:mobStats(chosen.character(), patchFilter.since)
  mobTable:setRows(rows, retainScroll)
  mobTable.emptyText:SetText(patchFilter:emptyText("kills", chosen.empty))
  mobTable.emptyText:SetShown(#rows == 0)
  scopeRow:SetChoice(scope)
end

-- Hovering a row shows the mob's loot value in all and its best zone.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ListView.cells(row, COLUMNS)
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", function(self)
      local shown = self.entry
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.mobName(shown.npcID))
      GameTooltip:AddLine(("Loot worth %s over %s"):format(ns.signedMoneyText(shown.value), killsText(shown.kills)),
        1, 1, 1)
      if shown.netPerKill then
        GameTooltip:AddLine(("%s per kill net of costs: each session's spending and consumables used, shared"
          .. " out over its kills."):format(ns.signedMoneyText(shown.netPerKill)), 1, 1, 1, true)
      else
        GameTooltip:AddLine("Net per kill unknown: its sessions were stored before costs were counted.",
          1, 1, 1, true)
      end
      GameTooltip:AddLine(("Best in %s, %s per kill"):format(ns.startZoneText(shown.bestZone),
        ns.signedMoneyText(shown.bestValuePerKill)), 1, 1, 1)
      ns.addRateCheckLine(GameTooltip, shown.toCheck, shown.sessions, "session", "kill")
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("Click for its drop table.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
      ns.clearTrail()
      openDrillDown(self.entry.npcID, chosenView())
    end)
  end
  row.entry = entry
  ListView.fill(row.cells, COLUMNS, entry)
end

local function build()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  dropDetail = ns.DropDetail.new(pane, "mob", function()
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

  mobTable = ns.SortableTable.new(listView, COLUMNS, -BUTTON_HEIGHT - SECTION_GAP, initRow, KILLS_COLUMN, true)
end

-- Opens the drop table of one mob from a row of another view, over the
-- sessions of `view`, as openDrillDown takes it; Back returns there.
function ns.openMobDropTable(npcID, view)
  ns.followLink(function()
    ns.openMainWindow("mobs")
    openDrillDown(npcID, view)
  end)
end

-- Returning here by Back opens the same drop table again, or the list.
ns.addTrailPlace("mobs", function()
  local shown = shownMob
  return function()
    ns.openMainWindow("mobs")
    if shown then
      openDrillDown(shown.npcID, shown)
    else
      showList()
    end
  end
end)

function ns.refreshMobs()
  if pane and pane:IsVisible() then
    rebuild(true)
  end
end

-- Whenever the Zones table would be rebuilt, a session having stopped or
-- been deleted, so is this one if it is on screen.
hooksecurefunc(ns, "refreshZones", function()
  ns.refreshMobs()
end)

ns.onChange(function(changes)
  if changes.farm or changes.names then
    ns.refreshMobs()
  end
end)

ns.addMainWindowSection("mobs", "Mobs", function(builtPane)
  pane = builtPane
  build()
  pane:SetScript("OnShow", function()
    rebuild()
  end)
end)
