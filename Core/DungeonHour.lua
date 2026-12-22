-- Session core (ADR 0003): how many copies of a dungeon a character
-- entered in the last hour (#82, ADR 0010), whether or not a session
-- runs. Only the tracker calls it.
--
-- Blizzard says each dungeon can be reset and entered at most 5 times an
-- hour. It has not said whether that counts per character or account, nor
-- when the hour starts, so this keeps only what was seen: the copies
-- entered, and when the game itself refused an entry. Nothing here says
-- how many are left.
--
-- Going back into a dungeon enters the same copy again under the rules a
-- run continues by (Core/Runs.lua): no reset seen, and within an hour.
--
-- Kept in KezanDB, made at the first entry:
--   dungeonHour = { ["Name-Realm"] = {
--     copies = { { instanceID, name, difficultyID, enteredAt,
--       lastEnteredAt, leftAt (nil while inside), over = true once reset,
--       bosses = { [key] = true }, entryBosses = the same for those that
--       died since the last entry, optional } },
--     refusedAt = <s or nil>,
--     savedAt = <s, when the game last unloaded, or nil> } }
-- Whatever is older than KEPT_SECONDS is dropped.

local _, ns = ...

local DungeonHour = {}

DungeonHour.LIMIT = 5
DungeonHour.HOUR = 60 * 60

local KEPT_SECONDS = 2 * DungeonHour.HOUR

local function logOf(saved, character)
  return saved.dungeonHour and saved.dungeonHour[character]
end

local function insideCopy(log)
  local last = log and log.copies[#log.copies]
  if last and last.leftAt == nil then
    return last
  end
  return nil
end

-- Drops what is too old to count, of every character.
local function prune(saved, now)
  for character, log in pairs(saved.dungeonHour) do
    local kept = {}
    for _, copy in ipairs(log.copies) do
      if copy.leftAt == nil or now - copy.leftAt <= KEPT_SECONDS then
        table.insert(kept, copy)
      end
    end
    log.copies = kept
    if log.refusedAt and now - log.refusedAt > KEPT_SECONDS then
      log.refusedAt = nil
    end
    if #kept == 0 and not log.refusedAt then
      saved.dungeonHour[character] = nil
    end
  end
end

local function ensure(saved, character, now)
  saved.dungeonHour = saved.dungeonHour or {}
  prune(saved, now)
  local log = saved.dungeonHour[character]
  if not log then
    log = { copies = {} }
    saved.dungeonHour[character] = log
  end
  return log
end

local function isSameDifficulty(a, b)
  return a.difficultyID == nil or b.difficultyID == nil or a.difficultyID == b.difficultyID
end

-- Where the character is at `now`: `dungeon`, { instanceID, name,
-- difficultyID }, or nil outside any. Told the same place twice, it changes
-- nothing, but that a difficulty told only now can show that the copy is
-- another one than was gone back into. Returns true when the copy the
-- character is in was entered before.
function DungeonHour.placeSeen(saved, character, dungeon, now)
  local copy = insideCopy(logOf(saved, character))
  if copy then
    if dungeon and dungeon.instanceID == copy.instanceID then
      copy.name = copy.name or dungeon.name
      if copy.lastEnteredAt ~= copy.enteredAt and not isSameDifficulty(copy, dungeon) then
        DungeonHour.split(saved, character)
        copy.difficultyID = dungeon.difficultyID
      end
      copy.difficultyID = copy.difficultyID or dungeon.difficultyID
      return copy.lastEnteredAt ~= copy.enteredAt
    end
    copy.leftAt = math.max(copy.lastEnteredAt, now)
  end
  if not dungeon then
    return false
  end
  local log = ensure(saved, character, now)
  for index = #log.copies, 1, -1 do
    local before = log.copies[index]
    if before.instanceID == dungeon.instanceID then
      if not before.over and now - before.leftAt <= DungeonHour.HOUR and isSameDifficulty(before, dungeon) then
        -- Last again, as the copy the character is in always is.
        table.insert(log.copies, table.remove(log.copies, index))
        before.lastEnteredAt, before.leftAt, before.entryBosses = now, nil, nil
        return true
      end
      break
    end
  end
  -- Being let into a new copy answers the refusal.
  log.refusedAt = nil
  table.insert(log.copies, {
    instanceID = dungeon.instanceID, name = dungeon.name, difficultyID = dungeon.difficultyID,
    enteredAt = now, lastEnteredAt = now, bosses = {},
  })
  return false
end

-- The game unloads at `now`, for DungeonHour.loggedIn.
function DungeonHour.unloading(saved, character, now)
  local log = logOf(saved, character)
  if log then
    log.savedAt = now
  end
end

-- The character logged in again: a copy they logged out in was left then,
-- and may have been reset since.
function DungeonHour.loggedIn(saved, character, now)
  local log = logOf(saved, character)
  local copy = insideCopy(log)
  if copy then
    copy.leftAt = math.max(copy.lastEnteredAt, log.savedAt or now)
  end
end

-- The dungeon called `name` was reset, or with name nil every one the
-- player says is new: the next entry is another copy.
function DungeonHour.reset(saved, character, name)
  local log = logOf(saved, character)
  for _, copy in ipairs(log and log.copies or {}) do
    if copy.leftAt ~= nil and (name == nil or copy.name == name) then
      copy.over = true
    end
  end
end

-- The copy the character is in is another one since they last went in, as
-- a missed reset shows. The bosses that died since then died in this one.
function DungeonHour.split(saved, character)
  local log = logOf(saved, character)
  local copy = insideCopy(log)
  if copy and copy.lastEnteredAt ~= copy.enteredAt then
    table.insert(log.copies, #log.copies, {
      instanceID = copy.instanceID, name = copy.name, difficultyID = copy.difficultyID,
      enteredAt = copy.enteredAt, lastEnteredAt = copy.enteredAt, leftAt = copy.lastEnteredAt,
      over = true, bosses = copy.bosses,
    })
    copy.enteredAt, copy.bosses = copy.lastEnteredAt, {}
    for key in pairs(copy.entryBosses or {}) do
      copy.bosses[key] = true
    end
  end
end

-- A boss died in the copy the character is in. One already killed there
-- before they last went in means a reset was missed, as for a run
-- (Runs.bossKilled).
function DungeonHour.bossKilled(saved, character, encounterID, name)
  local copy = insideCopy(logOf(saved, character))
  local key = encounterID or name
  if not copy or key == nil then
    return
  end
  copy.entryBosses = copy.entryBosses or {}
  if copy.bosses[key] and not copy.entryBosses[key] then
    DungeonHour.split(saved, character)
  end
  copy.bosses[key], copy.entryBosses[key] = true, true
end

-- The game refused an entry at `now`: too many dungeons entered.
function DungeonHour.refused(saved, character, now)
  ensure(saved, character, now).refusedAt = now
end

-- What the GPH frame's row says at `now`, or nil when the character has
-- been out of dungeons for an hour: the dungeon they are in, or left last,
-- as { instanceID, name, count, oldestAt, refusedAt }: how many copies of it
-- were entered in the last hour, when the oldest of those was, and when
-- the game last refused an entry since. A refusal with no dungeon seen
-- has no instanceID or name and a count of 0.
function DungeonHour.status(saved, character, now)
  local log = logOf(saved, character)
  if not log then
    return nil
  end
  local since = now - DungeonHour.HOUR
  local refusedAt = log.refusedAt and log.refusedAt > since and log.refusedAt or nil
  local last = insideCopy(log)
  if not last then
    for _, copy in ipairs(log.copies) do
      if copy.leftAt > since and (not last or copy.leftAt >= last.leftAt) then
        last = copy
      end
    end
  end
  if not last then
    return refusedAt and { count = 0, refusedAt = refusedAt } or nil
  end
  local status = { instanceID = last.instanceID, name = last.name, count = 0, refusedAt = refusedAt }
  for _, copy in ipairs(log.copies) do
    if copy.instanceID == last.instanceID and copy.enteredAt > since then
      status.count = status.count + 1
      status.oldestAt = math.min(status.oldestAt or copy.enteredAt, copy.enteredAt)
    end
  end
  return status
end

ns.DungeonHour = DungeonHour
