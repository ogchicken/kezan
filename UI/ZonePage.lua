-- In-game layer: the zone page, which a row of the Zones section
-- (UI/Sections/Zones.lua) opens: tracker:zonePage as the lines of a page
-- (UI/PageView.lua). Top to bottom:
-- - its figures, those of its row: sessions, active time, total, deaths,
--   GPH, net GPH, best GPH, GPH at today's prices, and when it was last
--   played;
-- - its latest sessions, each opening its detail;
-- - its best mobs and nodes, the ones worth most in all first (what has a
--   price to check left out), each opening its drop table over the same
--   sessions' character and time;
-- - its income by source, each opening the page of the item it gave most
--   value of.
-- Each list shows its first few, and a line under it shows them all. Like
-- the Zones table it leaves out the current session.
--
-- For the Zones section:
--   ns.bestGphText() says what a zone's best GPH is of.
--   ns.zonePageLines(page, view) gives the page's lines. view: {
--     character, scopeLabel, since, expanded, refresh }: whose sessions it
--     counts and from when, as the drop tables it opens take them, and
--     what ns.PageView.addRows needs.

local _, ns = ...

local SHOWN_SESSIONS = 5
local SHOWN_ROWS = 5
local TOOLTIP_FALLER = "Biggest faller"
local TOOLTIP_RISER = "Biggest riser"

-- What a zone's best GPH is of.
function ns.bestGphText()
  return ("Best GPH: of one session of %d minutes or more. GPH counts the shorter ones too, so it can be"
    .. " higher."):format(ns.Records.MIN_SECONDS / 60)
end

local function figureLines(page)
  local figures, today = page.figures, page.today
  local sessions = tostring(figures.sessions)
  if page.raidNights > 0 then
    sessions = ("%s (%s)"):format(sessions, ns.countText(page.raidNights, "raid night"))
  end
  return {
    {
      figures = { { "Sessions", sessions }, { "GPH", ns.shortMoneyText(figures.gph) } },
      tooltip = figures.toCheck > 0 and function(tooltip)
        tooltip:SetText("GPH")
        tooltip:AddLine(ns.zonePriceCheckText(figures), 1, 1, 1, true)
      end or nil,
    },
    {
      figures = {
        { "Active time", ns.activeTimeText(figures.activeTime) },
        { "Net GPH", ns.shortMoneyText(figures.netGph), ns.moneyTone(figures.netGph) },
      },
    },
    {
      figures = {
        { "Total", ns.shortMoneyText(figures.total) .. (figures.toCheck > 0 and ns.CHECK_MARK or "") },
        { "Best GPH", ns.shortMoneyText(figures.bestGph) },
      },
      tooltip = function(tooltip)
        tooltip:AddLine(ns.bestGphText(), 1, 1, 1, true)
        if figures.toCheck > 0 then
          tooltip:AddLine(ns.zonePriceCheckText(figures), 1, 1, 1, true)
        end
      end,
    },
    {
      figures = {
        { "Deaths", tostring(figures.deaths) },
        { "GPH today", ns.shortMoneyText(today and today.todayGph) },
      },
      tooltip = function(tooltip)
        tooltip:SetText("GPH today")
        tooltip:AddLine("The GPH of these sessions at today's item values, not today's own GPH.", 1, 1, 1, true)
        for _, change in ipairs({ { TOOLTIP_FALLER, today and today.faller },
          { TOOLTIP_RISER, today and today.riser } }) do
          if change[2] then
            tooltip:AddDoubleLine(change[1], ns.TodayValues.itemText(change[2], function(link) return link end),
              1, 0.82, 0, 1, 1, 1)
          end
        end
      end,
    },
    { figures = { { "Last played", ns.timestampText(figures.lastPlayedAt) } } },
  }
end

-- "20 Dec 18:05 · Farmer", and " · Raid night" on one.
local function sessionLine(row)
  local text = ("%s · %s"):format(ns.shortTimestampText(row.startedAt), ns.characterText(row.character))
  if row.raidNight then
    text = text .. " · Raid night"
  end
  return {
    text = text,
    cells = {
      ns.activeTimeText(row.activeTime), ns.shortMoneyText(row.total), ns.shortMoneyText(row.gph),
      ns.shortMoneyText(row.netGph) .. (row.doubtful and ns.CHECK_MARK or ""),
    },
    colors = row.doubtful and { [2] = "warning", [3] = "warning", [4] = "warning" }
      or { [4] = ns.moneyTone(row.netGph) },
    tooltip = function(tooltip)
      tooltip:SetText(ns.timestampText(row.startedAt))
      ns.addSessionCheckLine(tooltip, row)
      if row.note then
        tooltip:AddLine(row.note, 1, 1, 1, true)
      end
    end,
    hint = "Click for the session's detail.",
    onClick = function()
      ns.openLinkedSession(row.key)
    end,
  }
end

-- All a mob or node brought, marked when a price in it is to be checked: what
-- one is worth leaves that out.
local function valueText(row)
  return ns.shortMoneyText(row.value) .. (row.toCheck > 0 and ns.CHECK_MARK or "")
end

local function mobLine(view)
  return function(row)
    return {
      text = ns.mobName(row.npcID),
      cells = { tostring(row.kills), ns.shortMoneyText(row.valuePerKill), valueText(row) },
      tooltip = function(tooltip)
        tooltip:SetText(ns.mobName(row.npcID))
        ns.addRateCheckLine(tooltip, row.toCheck, row.sessions, "session", "kill")
      end,
      hint = "Click for its drop table, over every zone.",
      onClick = function()
        ns.openMobDropTable(row.npcID, view)
      end,
    }
  end
end

local function nodeLine(view)
  return function(row)
    return {
      text = ns.nodeName(row),
      cells = { tostring(row.opened), ns.shortMoneyText(row.valuePerNode), valueText(row) },
      tooltip = function(tooltip)
        tooltip:SetText(ns.nodeName(row))
        ns.addRateCheckLine(tooltip, row.toCheck, row.sessions, "session", "node")
      end,
      hint = "Click for what it gives, over every zone.",
      onClick = function()
        ns.openNodeDropTable(row.objectID, view)
      end,
    }
  end
end

local function sourceLine(source)
  local best = source.items[1]
  return {
    text = ns.incomeSourceText(source.kind),
    cells = { ns.incomeShareText(source.share), ns.shortMoneyText(source.coin), ns.shortMoneyText(source.value) },
    tooltip = function(tooltip)
      ns.addIncomeSourceLines(tooltip, source)
    end,
    hint = best and ("Click for the page of %s. Right-click to keep it, value it or watch it."):format(best.link)
      or nil,
    onClick = best and function()
      ns.openItemPage(best.itemID, best.link)
    end or nil,
    onRightClick = best and function(row)
      ns.openItemMenu(row, best.itemID, best.link)
    end or nil,
  }
end

function ns.zonePageLines(page, view)
  local lines = figureLines(page)
  local function rows(key, list, limit, lineOf, noun)
    ns.PageView.addRows(lines, list, limit, lineOf, {
      key = key, noun = noun, expanded = view.expanded, refresh = view.refresh,
    })
  end
  local function add(line)
    table.insert(lines, line)
  end

  add({})
  add({ heading = "Sessions", cells = { "Active", "Total", "GPH", "Net GPH" } })
  rows("sessions", page.sessions, SHOWN_SESSIONS, sessionLine, "sessions")

  add({})
  add({ heading = "Best mobs", cells = { "Kills", "Value/kill", "Value" } })
  rows("mobs", page.mobs, SHOWN_ROWS, mobLine(view), "mobs")
  if #page.mobs == 0 then
    add({ text = "No kills here. A kill counts when you loot its corpse.", grey = true })
  end

  add({})
  add({ heading = "Best nodes", cells = { "Opened", "Value/node", "Value" } })
  rows("nodes", page.nodes, SHOWN_ROWS, nodeLine(view), "nodes")
  if #page.nodes == 0 then
    add({ text = "No herbs, veins or chests opened here.", grey = true })
  end

  add({})
  add({ heading = "Income by source", cells = { "Share", "Coin", "Value" } })
  rows("sources", page.sources, #page.sources, sourceLine, "sources")
  if page.withSources == 0 then
    add({ text = "Unknown: these sessions are from before Kezan kept sources.", grey = true })
  elseif #page.sources == 0 then
    add({ text = "No loot in these sessions.", grey = true })
  elseif page.withSources < page.figures.sessions then
    add({
      text = ("From %d of the %d sessions: the others are from before Kezan kept sources."):format(
        page.withSources, page.figures.sessions),
      grey = true,
    })
  end
  return lines
end
