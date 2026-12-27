-- Session core (ADR 0003): one start zone opened from the Zones section:
-- its row of the comparison, its sessions, the mobs and the nodes that
-- brought most, and its income by source. Worked out when it is read from
-- the stored sessions the Zones row counts, so that the page and the row
-- agree: raid nights are in it as they are in the row, and the current
-- session is in neither. Internal to the session core; only the tracker
-- calls it.

local _, ns = ...

local ZonePage = {}

-- Most value first, then by ID, so that equal rows keep their order.
local function byValue(idField)
  return function(a, b)
    if a.value ~= b.value then
      return a.value > b.value
    end
    return a[idField] < b[idField]
  end
end

-- As byValue, but of a mob or node some of whose sessions have a price to check:
-- what one is worth without those (row[eachField]), times how many there were.
local function bySureValue(idField, eachField, countField)
  local function sureValue(row)
    return row.toCheck > 0 and row[eachField] and row[eachField] * row[countField] or row.value
  end
  return function(a, b)
    local first, second = sureValue(a), sureValue(b)
    if first ~= second then
      return first > second
    end
    return a[idField] < b[idField]
  end
end

-- Newest start first; two started in the same second by key.
local function byStart(a, b)
  if a.startedAt ~= b.startedAt then
    return a.startedAt > b.startedAt
  end
  return a.key < b.key
end

-- Adds one session's income by source (Sources.list) to the totals.
local function addSources(totals, list)
  for _, source in ipairs(list) do
    local total = totals[source.kind]
    if not total then
      total = { kind = source.kind, value = 0, coin = 0, items = {} }
      totals[source.kind] = total
    end
    total.value = total.value + source.value
    total.coin = total.coin + source.coin
    for _, item in ipairs(source.items) do
      local itemID = ns.ItemLinks.itemID(item.link)
      if itemID then
        local sum = total.items[itemID] or { itemID = itemID, link = item.link, quantity = 0, value = 0 }
        total.items[itemID] = sum
        sum.quantity = sum.quantity + item.quantity
        sum.value = sum.value + item.value
      end
    end
  end
end

-- The sources' totals as a list, most value first, "other" last, each
-- with its share of them all and its items by value.
local function sourceList(totals)
  local list, sum = {}, 0
  for _, total in pairs(totals) do
    local items = {}
    for _, item in pairs(total.items) do
      table.insert(items, item)
    end
    table.sort(items, byValue("itemID"))
    total.items = items
    sum = sum + total.value
    table.insert(list, total)
  end
  table.sort(list, function(a, b)
    if (a.kind == ns.Sources.OTHER) ~= (b.kind == ns.Sources.OTHER) then
      return b.kind == ns.Sources.OTHER
    elseif a.value ~= b.value then
      return a.value > b.value
    end
    return a.kind < b.kind
  end)
  for _, total in ipairs(list) do
    total.share = sum > 0 and total.value / sum or nil
  end
  return list
end

-- The page of the zone named `zone`, or of the sessions whose start zone
-- is unknown when it is nil, over `history` (stored sessions), of
-- `character` or of every one when it is nil. Nil when no session is left
-- there. Returns:
-- - zone, and figures: its row of ZoneStats.rows;
-- - sessions: its history rows (StoredSession.historyRow), newest start
--   first, each with raidNight, true for a raid night;
-- - raidNights: how many of them are;
-- - mobs: its rows of Kills.mobRows, and nodes: of DropTables.nodeRows,
--   the ones worth most in all first;
-- - sources: its income by source, { kind, value, coin, share, items }
--   each, items { itemID, link, quantity, value } by value, added up over
--   the sessions that kept it; and withSources, how many did.
function ZonePage.page(history, zone, character)
  local stored = {}
  for _, session in ipairs(history) do
    if session.startZone == zone and (character == nil or session.character == character) then
      table.insert(stored, session)
    end
  end
  if #stored == 0 then
    return nil
  end
  local page = {
    zone = zone, figures = ns.ZoneStats.rows(stored)[1], sessions = {}, raidNights = 0,
    mobs = ns.Kills.mobRows(stored), nodes = ns.DropTables.nodeRows(stored), withSources = 0,
  }
  local totals = {}
  for _, session in ipairs(stored) do
    local row = ns.StoredSession.historyRow(session)
    if ns.Raid.isRaidNight(session) then
      row.raidNight = true
      page.raidNights = page.raidNights + 1
    end
    table.insert(page.sessions, row)
    local sources = ns.Sources.list(session)
    if sources then
      page.withSources = page.withSources + 1
      addSources(totals, sources)
    end
  end
  table.sort(page.sessions, byStart)
  table.sort(page.mobs, bySureValue("npcID", "valuePerKill", "kills"))
  table.sort(page.nodes, bySureValue("objectID", "valuePerNode", "opened"))
  page.sources = sourceList(totals)
  return page
end

ns.ZonePage = ZonePage
