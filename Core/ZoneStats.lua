-- The per-zone comparison: the history grouped by start zone. Internal to
-- the session core; only the tracker calls it.

local _, ns = ...

local ZoneStats = {}

-- The grouping key of sessions whose start zone is unknown, since nil
-- can't key a table.
local UNKNOWN = {}

-- GPH as a session's is computed (Money.perHour).
local function gphOf(total, seconds)
  return ns.Money.perHour(total, seconds)
end

-- Highest GPH first, but a zone played too little to rank after all the
-- others. Zones of equal GPH keep a fixed order: by name, an
-- unknown zone last.
local function byGph(a, b)
  if a.isShort ~= b.isShort then
    return b.isShort
  elseif a.gph ~= b.gph then
    return a.gph > b.gph
  elseif a.zone == nil or b.zone == nil then
    return b.zone == nil and a.zone ~= nil
  end
  return a.zone < b.zone
end

-- One row per start zone of the stored sessions in `history` (KezanDB's
-- history, see Core/StoredSession.lua) that belong to `character`, or of
-- every stored session when `character` is nil. Each row is { zone (nil
-- when unknown), sessions, activeTime, total, gph, bestGph, lastPlayedAt,
-- netGph, deaths, isShort }: gph is the zone's total over its active time,
-- bestGph the best GPH of a session long enough to set a record
-- (Records.MIN_SECONDS), below 0 when every one lost gold, nil when none
-- was, isShort whether its sessions together last less than that,
-- lastPlayedAt the newest start, netGph the net gold of its sessions that
-- have it over their active time (nil when none has, as sessions stored
-- before spending was counted), deaths the player's deaths in its
-- sessions, raid nights left out. Sorted by byGph.
function ZoneStats.rows(history, character)
  local rowsByZone = {}
  local rows = {}
  for _, stored in ipairs(history) do
    if character == nil or stored.character == character then
      local key = stored.startZone or UNKNOWN
      local row = rowsByZone[key]
      if not row then
        row = {
          zone = stored.startZone, sessions = 0, activeTime = 0, total = 0, lastPlayedAt = 0,
          net = 0, netTime = 0, hasNet = false, deaths = 0,
        }
        rowsByZone[key] = row
        table.insert(rows, row)
      end
      row.sessions = row.sessions + 1
      row.activeTime = row.activeTime + stored.activeTime
      row.total = row.total + stored.total
      if ns.Records.isEligible(stored) then
        row.bestGph = math.max(row.bestGph or stored.gph, stored.gph)
      end
      row.lastPlayedAt = math.max(row.lastPlayedAt, stored.startedAt)
      if stored.net ~= nil then
        row.net = row.net + stored.net
        row.netTime = row.netTime + stored.activeTime
        row.hasNet = true
      end
      if not ns.Raid.isRaidNight(stored) then
        row.deaths = row.deaths + (stored.deaths or 0)
      end
    end
  end
  for _, row in ipairs(rows) do
    row.gph = gphOf(row.total, row.activeTime)
    row.isShort = row.activeTime < ns.Records.MIN_SECONDS
    row.netGph = row.hasNet and gphOf(row.net, row.netTime) or nil
    row.net, row.netTime, row.hasNet = nil, nil, nil
  end
  table.sort(rows, byGph)
  return rows
end

ns.ZoneStats = ZoneStats
