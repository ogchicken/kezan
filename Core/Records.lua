-- Session core (ADR 0003): personal records (#78). The best a character,
-- or every character, has done, worked out from the history whenever it
-- is read and never stored:
-- - overall: best GPH, best net GPH, most kills in a session, biggest top
--   drop (the most valuable single unit looted) and longest session;
-- - per start zone: best GPH and best net GPH;
-- - per mob: best value per kill in one session, over sessions with at
--   least MOB_MIN_KILLS kills of it, for the MOB_COUNT mobs killed most
--   in the sessions that can set records;
-- - each gold goal reached after its adding: how long it took, and the
--   active time of the sessions played meanwhile, raid nights left out
--   (Raid.isRaidNight).
-- A session under MIN_SECONDS of active time never sets a record: a few
-- lucky minutes would hold it for good. Of sessions that reach the same
-- value, the first keeps the record; a later one has to beat it.
--
-- Stopping a session that beats a record of its character, one that was
-- set before (not the first of its kind), by MIN_GAIN or more, says so, at
-- most MAX_BEATEN lines (Records.beaten).
--
-- A session's figures are read as the history keeps them: a session the
-- player re-priced (Core/Repricing.lua) sets records with its figures as
-- re-priced, its GPH, net GPH, top drop and value per kill alike, since
-- re-pricing is the player's choice of the values it is judged by.
--
-- Sessions stored before a figure was counted have none of it: before
-- spending (#37) no net GPH, before kills (#48) no kills or mobs. They
-- set the records they can.
--
-- A record is { id, group, kind, value, ... }:
-- - id names what the record is of, the same across reads: its kind, with
--   the zone, the NPC ID or the goal's id;
-- - group: "overall", "zones", "mobs" or "goals", the order they are
--   listed in;
-- - a session's record has key (StoredSession.key), character, startZone,
--   startedAt and stoppedAt of the session that set it; a zone's has
--   zone; a mob's has npcID, kills (in that session) and totalKills (over
--   the scope's sessions that can set records, of MIN_SECONDS or more);
--   the top drop has link;
-- - a goal's has goalID, name, target, character (nil for all
--   characters), addedAt, reachedAt, farmedSeconds and sessions, value
--   being the seconds from adding to reaching.

local _, ns = ...

local Records = {}

-- The active time a session needs to set a record, or a start zone's best
-- GPH, and a zone's sessions together to be ranked with the others
-- (Core/ZoneStats.lua).
Records.MIN_SECONDS = 15 * 60

-- A mob's record counts only sessions with this many kills of it, and
-- only the mobs most killed are listed.
Records.MOB_MIN_KILLS = 20
Records.MOB_COUNT = 10

-- The most records one stop says it beat.
Records.MAX_BEATEN = 3

-- The share by which a record has to be beaten to be worth a line.
Records.MIN_GAIN = 0.01

-- The kinds of record.
Records.GPH = "gph"
Records.NET_GPH = "netGph"
Records.KILLS = "kills"
Records.TOP_DROP = "topDrop"
Records.LONGEST = "longest"
Records.ZONE_GPH = "zoneGph"
Records.ZONE_NET_GPH = "zoneNetGph"
Records.MOB = "mob"
Records.GOAL = "goal"

-- The overall kinds, in the order listed; then each zone's, in its order.
local OVERALL = { Records.GPH, Records.NET_GPH, Records.KILLS, Records.TOP_DROP, Records.LONGEST }
local PER_ZONE = { Records.ZONE_GPH, Records.ZONE_NET_GPH }

local SECONDS_PER_DAY = 86400

local function isNumber(value)
  return type(value) == "number" and value == value
end

-- Whether a stored session can set a record: one long enough, with the
-- figures every session has. One edited into nonsense can't, nor one whose
-- figures rest on a price to check (Core/PriceDoubt.lua).
function Records.isEligible(stored)
  return type(stored) == "table" and isNumber(stored.activeTime) and stored.activeTime >= Records.MIN_SECONDS
    and not stored.doubtful
end

local function inScope(stored, character)
  return character == nil or stored.character == character
end

-- The records one stored session would set alone, each { id, group, kind,
-- value, zone, npcID, kills, link }: every figure it has.
local function candidates(stored)
  local list = {}
  local function add(candidate)
    table.insert(list, candidate)
  end
  if isNumber(stored.gph) then
    add({ id = Records.GPH, group = "overall", kind = Records.GPH, value = stored.gph })
  end
  if isNumber(stored.netGph) then
    add({ id = Records.NET_GPH, group = "overall", kind = Records.NET_GPH, value = stored.netGph })
  end
  if isNumber(stored.kills) and stored.kills > 0 then
    add({ id = Records.KILLS, group = "overall", kind = Records.KILLS, value = stored.kills })
  end
  local value, link = ns.Items.topDrop(stored.items)
  if link then
    add({ id = Records.TOP_DROP, group = "overall", kind = Records.TOP_DROP, value = value, link = link })
  end
  add({ id = Records.LONGEST, group = "overall", kind = Records.LONGEST, value = stored.activeTime })
  if type(stored.startZone) == "string" then
    if isNumber(stored.gph) then
      add({ id = Records.ZONE_GPH .. "|" .. stored.startZone, group = "zones", kind = Records.ZONE_GPH,
        value = stored.gph, zone = stored.startZone })
    end
    if isNumber(stored.netGph) then
      add({ id = Records.ZONE_NET_GPH .. "|" .. stored.startZone, group = "zones", kind = Records.ZONE_NET_GPH,
        value = stored.netGph, zone = stored.startZone })
    end
  end
  if type(stored.mobs) == "table" then
    for npcID, tally in pairs(stored.mobs) do
      -- Only a mob that can set one is valued: a long history has thousands.
      local perKill = tally.kills >= Records.MOB_MIN_KILLS and ns.Kills.valuePerKill(stored, npcID)
      if perKill then
        add({ id = Records.MOB .. "|" .. npcID, group = "mobs", kind = Records.MOB, value = perKill,
          npcID = npcID, kills = tally.kills })
      end
    end
  end
  return list
end

-- Makes a candidate the record of the session that set it.
local function recordOf(candidate, stored)
  candidate.key = ns.StoredSession.key(stored)
  candidate.character = stored.character
  candidate.startZone = stored.startZone
  candidate.startedAt = stored.startedAt
  candidate.stoppedAt = stored.stoppedAt
end

-- Each kill of every mob over the sessions that can set records, by NPC
-- ID, so that the mobs most killed are listed.
local function addKills(totals, stored)
  for npcID, tally in pairs(type(stored.mobs) == "table" and stored.mobs or {}) do
    if type(tally) == "table" and isNumber(tally.kills) then
      totals[npcID] = (totals[npcID] or 0) + tally.kills
    end
  end
end

-- The active time and number of the sessions, not raid nights, of a
-- goal's scope started from its adding to its reaching.
local function farmedFor(history, goal)
  local seconds, sessions = 0, 0
  for _, stored in ipairs(history) do
    if type(stored) == "table" and inScope(stored, goal.character) and not ns.Raid.isRaidNight(stored)
        and isNumber(stored.startedAt) and isNumber(stored.activeTime)
        and stored.startedAt >= goal.addedAt and stored.startedAt <= goal.reachedAt then
      seconds = seconds + stored.activeTime
      sessions = sessions + 1
    end
  end
  return seconds, sessions
end

-- The records of the goals reached, of `character` or of every character
-- when it is nil, in the order reached. A goal reached as it was added,
-- its gold there already, took nothing and sets none.
local function goalRecords(history, character, goals)
  local list = {}
  for _, goal in ipairs(goals or {}) do
    if type(goal) == "table" and isNumber(goal.reachedAt) and isNumber(goal.addedAt)
        and goal.reachedAt > goal.addedAt and (character == nil or goal.character == character) then
      local seconds, sessions = farmedFor(history, goal)
      table.insert(list, {
        id = Records.GOAL .. "|" .. tostring(goal.id), group = "goals", kind = Records.GOAL,
        value = math.max(0, goal.reachedAt - goal.addedAt),
        goalID = goal.id, name = goal.name, target = goal.target, character = goal.character,
        addedAt = goal.addedAt, reachedAt = goal.reachedAt, farmedSeconds = seconds, sessions = sessions,
      })
    end
  end
  table.sort(list, function(a, b)
    if a.reachedAt ~= b.reachedAt then
      return a.reachedAt < b.reachedAt
    end
    return a.id < b.id
  end)
  return list
end

-- What the sessions of a scope have set, with none added yet: { best,
-- kills }, best the record of each id and kills those of each mob. The
-- tracker keeps the history's between reads (Core/HistoryIndex.lua).
function Records.newStanding()
  return { best = {}, kills = {} }
end

-- Adds a stored session to the standing of `character`, or of every one when
-- it is nil: the records it sets, in the history's order. known, optional: {
-- [stored] = its records alone }, filled as sessions are added and read when
-- one is added again, as to another standing or once one before it was
-- deleted; most of the work is to find them. The caller forgets a session's
-- when it is edited.
function Records.addTo(standing, stored, character, known)
  if not Records.isEligible(stored) or not inScope(stored, character) then
    return
  end
  addKills(standing.kills, stored)
  local own = known and known[stored]
  if not own then
    own = candidates(stored)
    for _, candidate in ipairs(own) do
      recordOf(candidate, stored)
    end
    if known then
      known[stored] = own
    end
  end
  for _, candidate in ipairs(own) do
    local held = standing.best[candidate.id]
    if not held or candidate.value > held.value then
      standing.best[candidate.id] = candidate
    end
  end
end

-- The records of a standing, new tables, in order: the overall
-- records, each zone's (zones A to Z), each mob's (most kills first, then
-- by NPC ID, at most MOB_COUNT).
function Records.ofStanding(standing)
  local best = {}
  for id, held in pairs(standing.best) do
    local record = {}
    for field, value in pairs(held) do
      record[field] = value
    end
    best[id] = record
  end

  local list = {}
  for _, kind in ipairs(OVERALL) do
    if best[kind] then
      table.insert(list, best[kind])
    end
  end

  local zones, zoneSeen, mobs = {}, {}, {}
  for _, record in pairs(best) do
    if record.zone and not zoneSeen[record.zone] then
      zoneSeen[record.zone] = true
      table.insert(zones, record.zone)
    elseif record.kind == Records.MOB then
      record.totalKills = standing.kills[record.npcID] or 0
      table.insert(mobs, record)
    end
  end
  table.sort(zones)
  for _, zone in ipairs(zones) do
    for _, kind in ipairs(PER_ZONE) do
      local record = best[kind .. "|" .. zone]
      if record then
        table.insert(list, record)
      end
    end
  end

  table.sort(mobs, function(a, b)
    if a.totalKills ~= b.totalKills then
      return a.totalKills > b.totalKills
    end
    return a.npcID < b.npcID
  end)
  for index = 1, math.min(#mobs, Records.MOB_COUNT) do
    table.insert(list, mobs[index])
  end
  return list
end

-- The records of a list of stored sessions (KezanDB's history,
-- see Core/StoredSession.lua) that belong to `character`, or of every one
-- when it is nil (Records.ofStanding), then of its goals reached, `goals`
-- being the saved goals' list (Core/Goals.lua), nil for none, in the order
-- reached. standing, optional: that of these sessions and `character`, when
-- the caller has it.
function Records.list(history, character, goals, standing)
  if not standing then
    standing = Records.newStanding()
    for _, stored in ipairs(history) do
      Records.addTo(standing, stored, character)
    end
  end
  local list = Records.ofStanding(standing)
  for _, record in ipairs(goalRecords(history, character, goals)) do
    table.insert(list, record)
  end
  return list
end

-- The overall kind a zone's kind is of, and the net GPH kind that goes with
-- a GPH one.
local OVERALL_OF = { [Records.ZONE_GPH] = Records.GPH, [Records.ZONE_NET_GPH] = Records.NET_GPH }
local NET_OF = { [Records.GPH] = Records.NET_GPH, [Records.ZONE_GPH] = Records.ZONE_NET_GPH }

-- Whether `value` beats `previous` by enough to say so.
local function isWorthSaying(value, previous)
  return value > previous and value - previous >= math.abs(previous) * Records.MIN_GAIN
end

-- The records the stored session with this key beat when it stopped: of
-- its character's records over the sessions stopped before it, those it
-- beat by MIN_GAIN or more, each with `previous`, the value it beat, in the
-- order Records.list gives, at most MAX_BEATEN. One figure is said once: a
-- zone's record is left out when the same figure is the best overall too,
-- and a GPH beaten together with its net GPH has it as `net`, the net GPH's
-- record. A record set for the
-- first time, such as a zone's first session, is not beaten; nor is one
-- the session only equals. An empty list when no session has that key.
-- standingBefore(character, count), optional, gives the standing of the
-- character's sessions among the first `count` of the history.
function Records.beaten(history, key, standingBefore)
  local stored, index
  for position, candidate in ipairs(history) do
    if type(candidate) == "table" and ns.StoredSession.key(candidate) == key then
      stored, index = candidate, position
    end
  end
  if not stored then
    return {}
  end
  local before = standingBefore and standingBefore(stored.character, index - 1)
  if not before then
    before = Records.newStanding()
    for position = 1, index - 1 do
      Records.addTo(before, history[position], stored.character)
    end
  end
  -- Of the mobs, only those listed: see MOB_COUNT.
  local held = {}
  for _, record in ipairs(Records.ofStanding(before)) do
    held[record.id] = record
  end
  local won, byKind = {}, {}
  for _, record in ipairs(Records.list({ stored }, stored.character)) do
    local previous = held[record.id]
    if previous and isWorthSaying(record.value, previous.value) and not byKind[OVERALL_OF[record.kind]] then
      record.previous = previous.value
      byKind[record.kind] = record
      table.insert(won, record)
    end
  end
  local beaten, isSaid = {}, {}
  for _, record in ipairs(won) do
    if #beaten < Records.MAX_BEATEN and not isSaid[record] then
      record.net = byKind[NET_OF[record.kind]]
      if record.net then
        isSaid[record.net] = true
      end
      table.insert(beaten, record)
    end
  end
  return beaten
end

-- What a record is of, as listed: "Best GPH", "Best net GPH in Felwood",
-- "Most kills in a session", "Best value per kill: Ghoul", "Epic riding
-- reached". mobName(npcID) names a mob, as the in-game layer knows it.
function Records.label(record, mobName)
  local kind = record.kind
  if kind == Records.GPH then
    return "Best GPH"
  elseif kind == Records.NET_GPH then
    return "Best net GPH"
  elseif kind == Records.KILLS then
    return "Most kills in a session"
  elseif kind == Records.TOP_DROP then
    return "Biggest top drop"
  elseif kind == Records.LONGEST then
    return "Longest session"
  elseif kind == Records.ZONE_GPH then
    return "Best GPH in " .. record.zone
  elseif kind == Records.ZONE_NET_GPH then
    return "Best net GPH in " .. record.zone
  elseif kind == Records.MOB then
    return "Best value per kill: " .. mobName(record.npcID)
  end
  return (record.name or "Gold goal") .. " reached"
end

-- How long a goal took, as read: "11 days", "1 day", or under a day its
-- duration, "5h 20m".
local function daysText(seconds)
  local days = math.floor(seconds / SECONDS_PER_DAY)
  if days >= 1 then
    return ("%d day%s"):format(days, days == 1 and "" or "s")
  end
  return ns.SessionText.duration(seconds)
end

-- A record's value, as listed: "74g/h", "212 kills", "1 kill", "6h 20m", "85g", and
-- for a goal "11 days". moneyText(copper) formats money, as the in-game
-- layer shows it; `value` is the value to read, the record's own when nil,
-- as for the value it beat.
function Records.valueText(record, moneyText, value)
  value = value or record.value
  local kind = record.kind
  if kind == Records.GPH or kind == Records.NET_GPH or kind == Records.ZONE_GPH or kind == Records.ZONE_NET_GPH then
    return moneyText(value) .. "/h"
  elseif kind == Records.KILLS then
    return ("%d kill%s"):format(value, value == 1 and "" or "s")
  elseif kind == Records.LONGEST then
    return ns.SessionText.duration(value)
  elseif kind == Records.GOAL then
    return daysText(value)
  end
  return moneyText(value)
end

-- A goal's record as a sentence: "Epic riding reached in 11 days, 23h
-- farmed", or "..., nothing farmed" when no session was played meanwhile.
function Records.goalText(record)
  local farmed = record.farmedSeconds > 0 and ns.SessionText.duration(record.farmedSeconds) .. " farmed"
    or "nothing farmed"
  return ("%s in %s, %s"):format(Records.label(record), daysText(record.value), farmed)
end

-- A record beaten, as the line said at stop: "New record: best net GPH in
-- Felwood, 74g/h (was 61g/h)", or, for GPH and net GPH together, "New
-- record: best GPH in Felwood, 80g/h (was 65g/h), and net GPH, 74g/h (was
-- 61g/h)".
function Records.beatenText(record, moneyText, mobName)
  local label = Records.label(record, mobName)
  local text = ("New record: %s%s, %s (was %s)"):format(label:sub(1, 1):lower(), label:sub(2),
    Records.valueText(record, moneyText), Records.valueText(record, moneyText, record.previous))
  if record.net then
    text = ("%s, and net GPH, %s (was %s)"):format(text, Records.valueText(record.net, moneyText),
      Records.valueText(record.net, moneyText, record.net.previous))
  end
  return text
end

ns.Records = Records
