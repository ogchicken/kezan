-- Session core (ADR 0003): dungeon runs over the whole history (#82), for
-- the Dungeons section. Nothing is stored: each run is read from the
-- sessions that hold it (Core/Runs.lua). Only the tracker calls it.
--
-- sessions: stored sessions, and current ones shaped alike as far as
-- Runs.summary reads them, each with its character and, when stored, its
-- key's fields. Sessions from before runs were kept have none.

local _, ns = ...

local DungeonStats = {}

-- Every run of `character`'s sessions, or of every one's when it is nil,
-- oldest first, each with its session's character, key (nil for one that
-- hasn't stopped), id and start, and isAside for one set aside.
local function runsOf(sessions, character)
  local list = {}
  for _, session in ipairs(sessions) do
    if session.runs and (character == nil or session.character == character) then
      for _, run in ipairs(ns.Runs.summary(session).list) do
        run.character = session.character
        run.sessionKey = session.stoppedAt and ns.StoredSession.key(session) or nil
        run.sessionId, run.isAside = ns.StoredSession.id(session), session.isAside
        run.sessionStartedAt = session.startedAt
        table.insert(list, run)
      end
    end
  end
  table.sort(list, function(a, b)
    if a.enteredAt ~= b.enteredAt then
      return a.enteredAt < b.enteredAt
    elseif a.character ~= b.character then
      return a.character < b.character
    end
    return a.number < b.number
  end)
  return list
end

-- One row per dungeon and difficulty, as Runs.stats gives it with its key,
-- instanceID, name and difficultyID: highest median net first, then those
-- with none, by most runs, then by key.
function DungeonStats.rows(sessions, character)
  local rows = ns.Runs.byDungeon(runsOf(sessions, character))
  table.sort(rows, function(a, b)
    if a.medianNet ~= b.medianNet then
      return b.medianNet == nil or (a.medianNet ~= nil and a.medianNet > b.medianNet)
    elseif a.runs ~= b.runs then
      return a.runs > b.runs
    end
    return a.key < b.key
  end)
  return rows
end

-- The bosses killed in `list`, runs of one dungeon, most value a kill
-- first, then by name: { encounterID, name, kills, value, valuePerKill,
-- reals }, value being what came in the two minutes after each kill.
local function bossesOf(list)
  local bosses, byKey = {}, {}
  for _, run in ipairs(list) do
    for _, kill in ipairs(run.bosses) do
      local key = kill.encounterID or kill.name
      local boss = byKey[key]
      if not boss then
        boss = { encounterID = kill.encounterID, kills = 0, value = 0, reals = 0 }
        byKey[key] = boss
        table.insert(bosses, boss)
      end
      boss.name = kill.name or boss.name
      boss.kills = boss.kills + 1
      boss.value = boss.value + kill.value
      boss.reals = boss.reals + kill.reals
    end
  end
  for _, boss in ipairs(bosses) do
    boss.valuePerKill = math.floor(boss.value / boss.kills + 0.5)
  end
  table.sort(bosses, function(a, b)
    if a.valuePerKill ~= b.valuePerKill then
      return a.valuePerKill > b.valuePerKill
    end
    return (a.name or "") < (b.name or "")
  end)
  return bosses
end

-- The row of the dungeon with this key, with `runList`, its runs newest
-- first (see Runs.summary; each with its session's fields as runsOf gives
-- them), and `bosses` (see bossesOf). Nil when it has no run.
function DungeonStats.dungeon(sessions, key, character)
  local list = {}
  for _, run in ipairs(runsOf(sessions, character)) do
    if ns.Runs.dungeonKey(run) == key then
      table.insert(list, run)
    end
  end
  local entry = ns.Runs.byDungeon(list)[1]
  if not entry then
    return nil
  end
  entry.bosses = bossesOf(list)
  entry.runList = {}
  for index = #list, 1, -1 do
    table.insert(entry.runList, list[index])
  end
  return entry
end

ns.DungeonStats = DungeonStats
