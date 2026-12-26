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

-- Highest GPH first, but one that says too little after all the
-- others. Zones of equal GPH keep a fixed order: by name, an
-- unknown zone last.
local function byGph(a, b)
  if a.isUnranked ~= b.isUnranked then
    return b.isUnranked
  elseif a.gph ~= b.gph then
    return a.gph > b.gph
  elseif a.zone == nil or b.zone == nil then
    return b.zone == nil and a.zone ~= nil
  end
  return a.zone < b.zone
end

-- What a zone's rates are made of, added up over its sessions.
local function newSums()
  return { total = 0, activeTime = 0, net = 0, netTime = 0, hasNet = false }
end

local function addTo(sums, stored)
  sums.total = sums.total + stored.total
  sums.activeTime = sums.activeTime + stored.activeTime
  if stored.net ~= nil then
    sums.net = sums.net + stored.net
    sums.netTime = sums.netTime + stored.activeTime
    sums.hasNet = true
  end
end

-- One row per start zone of the stored sessions in `history` (KezanDB's
-- history, see Core/StoredSession.lua) that belong to `character`, or of
-- every stored session when `character` is nil. Each row is { zone (nil
-- when unknown), sessions, activeTime, total, gph, bestGph, lastPlayedAt,
-- netGph, deaths, isShort, toCheck, isUnranked }: gph is the zone's total over its
-- active time; toCheck how many of its sessions rest on a price to check
-- (Core/PriceDoubt.lua), 0 for none: gph and netGph leave those out, unless
-- the zone has no others; isUnranked whether its GPH says too little to rank
-- it with the others, for either reason;
-- bestGph the best GPH of a session long enough to set a record
-- (Records.MIN_SECONDS), below 0 when every one lost gold, nil when none
-- was, isShort whether the sessions its GPH counts last less than that together,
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
          deaths = 0,
          toCheck = 0, sure = newSums(), all = newSums(),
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
      addTo(row.all, stored)
      if stored.doubtful then
        row.toCheck = row.toCheck + 1
      else
        addTo(row.sure, stored)
      end
      if not ns.Raid.isRaidNight(stored) then
        row.deaths = row.deaths + (stored.deaths or 0)
      end
    end
  end
  for _, row in ipairs(rows) do
    local sums = row.toCheck < row.sessions and row.sure or row.all
    row.gph = gphOf(sums.total, sums.activeTime)
    row.isShort = sums.activeTime < ns.Records.MIN_SECONDS
    row.isUnranked = row.isShort or row.toCheck == row.sessions
    row.netGph = sums.hasNet and gphOf(sums.net, sums.netTime) or nil
    row.sure, row.all = nil, nil
  end
  table.sort(rows, byGph)
  return rows
end

ns.ZoneStats = ZoneStats
