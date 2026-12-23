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
-- run continues by (Core/Runs.lua): no reset seen, and within an hour. As
-- for a run, one record is kept per entry, and a copy is a record and those
-- of its dungeon that continue it, so that a run joined or split by hand
-- changes one flag here too (DungeonHour.corrected).
--
-- Kept in KezanDB, made at the first entry:
--   dungeonHour = { ["Name-Realm"] = {
--     copies = { <entry>, ... }, oldest first,
--     refusedAt = <s or nil>,
--     savedAt = <s, when the game last unloaded, or nil> } }
-- An entry is { instanceID, name, difficultyID, enteredAt,
--   leftAt (nil while inside), bosses = { [encounterID] = <name, or true
--   when unknown>, or [name] = true for one with no known ID }, those that
--   died since it,
--   continues = true when it went back into the copy of the entry before,
--   over = true once that copy was reset,
--   byHand = true when the player said that it continues,
--   agreed = true when the entry was already what the player last said of
--     its run, so that taking it back changes nothing here either }.
-- Whatever is older than KEPT_SECONDS is dropped.

local _, ns = ...

local DungeonHour = {}

DungeonHour.LIMIT = 5
DungeonHour.HOUR = 60 * 60

local KEPT_SECONDS = 2 * DungeonHour.HOUR

local function logOf(saved, character)
  return saved.dungeonHour and saved.dungeonHour[character]
end

-- The entry the character is still inside of, or nil: always the last.
local function insideEntry(log)
  local last = log and log.copies[#log.copies]
  if last and last.leftAt == nil then
    return last
  end
  return nil
end

-- The entry is the first of a copy of its own.
local function startCopy(entry)
  entry.continues, entry.byHand, entry.agreed = nil, nil, nil
end

-- Drops what is too old to count, of every character.
local function prune(saved, now)
  for character, log in pairs(saved.dungeonHour) do
    local kept = {}
    for _, entry in ipairs(log.copies) do
      if entry.leftAt == nil or now - entry.leftAt <= KEPT_SECONDS then
        table.insert(kept, entry)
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

-- Where the character is at `now`: `dungeon`, { instanceID, name,
-- difficultyID }, or nil outside any. Told the same place twice, it changes
-- nothing, but that a difficulty told only now can show that the copy is
-- another one than was gone back into. Returns true when the copy the
-- character is in was entered before.
function DungeonHour.placeSeen(saved, character, dungeon, now)
  local log = logOf(saved, character)
  local entry = insideEntry(log)
  if entry then
    if dungeon and dungeon.instanceID == entry.instanceID then
      entry.name = entry.name or dungeon.name
      if not entry.difficultyID and entry.continues
        and ns.Runs.differs(ns.Runs.difficultyOf(log.copies, #log.copies), dungeon.difficultyID) then
        startCopy(entry)
      end
      entry.difficultyID = entry.difficultyID or dungeon.difficultyID
      return entry.continues == true
    end
    entry.leftAt = math.max(entry.enteredAt, now)
  end
  if not dungeon then
    return false
  end
  log = ensure(saved, character, now)
  local index = ns.Runs.newestOf(log.copies, dungeon.instanceID, #log.copies + 1)
  local before = log.copies[index]
  local continues = before ~= nil and not before.over and now - before.leftAt <= DungeonHour.HOUR
    and not ns.Runs.differs(ns.Runs.difficultyOf(log.copies, index), dungeon.difficultyID)
  if not continues then
    -- Being let into a new copy answers the refusal.
    log.refusedAt = nil
  end
  table.insert(log.copies, {
    instanceID = dungeon.instanceID, name = dungeon.name, difficultyID = dungeon.difficultyID,
    enteredAt = now, bosses = {}, continues = continues or nil,
  })
  return continues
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
  local entry = insideEntry(log)
  if entry then
    entry.leftAt = math.max(entry.enteredAt, log.savedAt or now)
  end
end

-- The dungeon called `name` was reset, or with name nil every one the
-- player says is new: the next entry is another copy.
function DungeonHour.reset(saved, character, name)
  local log = logOf(saved, character)
  for _, entry in ipairs(log and log.copies or {}) do
    if entry.leftAt ~= nil and (name == nil or entry.name == name) then
      entry.over = true
    end
  end
end

-- The entry of `log` into the dungeon with this instance ID that the
-- character was in at `at`, or nil.
local function entryAt(log, instanceID, at)
  for index = #log.copies, 1, -1 do
    local entry = log.copies[index]
    if entry.instanceID == instanceID and entry.enteredAt <= at and (entry.leftAt == nil or at <= entry.leftAt) then
      return entry
    end
  end
  return nil
end

-- The player said, of a run of any of the character's sessions, that its
-- record `record` continues the one before it, `before`, or with
-- `continues` false that it starts a new run (Runs.join, Runs.split,
-- Runs.startNew). The entry it was made in is then the same. An older one is
-- no longer here, and two records of one entry, as when the session was set
-- aside inside, say nothing about copies.
function DungeonHour.corrected(saved, character, record, before, continues)
  local log = logOf(saved, character)
  local entry = log and entryAt(log, record.instanceID, record.enteredAt)
  if not entry or (before and entry == entryAt(log, before.instanceID, before.enteredAt)) then
    return
  end
  if entry.agreed then
    entry.agreed = nil
  elseif (entry.continues == true) == continues then
    entry.agreed = true
  else
    entry.continues = continues or nil
  end
  entry.byHand = continues or nil
end

-- Whether the boss died since the entry (Runs.isSameBoss).
local function hasKilled(entry, encounterID, name)
  for key, value in pairs(entry.bosses) do
    local boss = { name = key }
    if type(key) == "number" then
      boss = { encounterID = key, name = type(value) == "string" and value or nil }
    end
    if ns.Runs.isSameBoss(boss, encounterID, name) then
      return true
    end
  end
  return false
end

-- A boss died in the copy the character is in. One already killed there
-- before they last went in means a reset was missed, unless the player
-- said it is the same copy, as for a run (Runs.bossKilled).
function DungeonHour.bossKilled(saved, character, encounterID, name)
  local log = logOf(saved, character)
  local entry = insideEntry(log)
  local key = encounterID or name
  if not entry or key == nil then
    return
  end
  local index = #log.copies
  while not hasKilled(entry, encounterID, name) and entry.continues and not entry.byHand
    and index and log.copies[index].continues do
    index = ns.Runs.newestOf(log.copies, entry.instanceID, index)
    if index and hasKilled(log.copies[index], encounterID, name) then
      startCopy(entry)
    end
  end
  entry.bosses[key] = encounterID and name or entry.bosses[key] or true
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
  local last = insideEntry(log)
  if not last then
    for _, entry in ipairs(log.copies) do
      if entry.leftAt > since and (not last or entry.leftAt >= last.leftAt) then
        last = entry
      end
    end
  end
  if not last then
    return refusedAt and { count = 0, refusedAt = refusedAt } or nil
  end
  local status = { instanceID = last.instanceID, name = last.name, count = 0, refusedAt = refusedAt }
  for _, entry in ipairs(log.copies) do
    if entry.instanceID == last.instanceID and not entry.continues and entry.enteredAt > since then
      status.count = status.count + 1
      status.oldestAt = math.min(status.oldestAt or entry.enteredAt, entry.enteredAt)
    end
  end
  return status
end

ns.DungeonHour = DungeonHour
