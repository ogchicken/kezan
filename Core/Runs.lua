-- Session core (ADR 0003): dungeon runs (#82, ADR 0010). While a session
-- is current, each run of a five-player dungeon (instance type "party")
-- keeps what the session counted inside it: active time, coin, items,
-- spending, consumables used, Reals, deaths and bosses. Raids stay raid
-- nights (Core/Raid.lua) and never make a run. Internal to the session
-- core; the tracker, StoredSession and Core/DungeonStats.lua call it.
--
-- A run only repeats what its session holds already: no figure of the
-- session reads it, so a session is worth the same with and without its
-- runs. What the runs don't hold is "between runs", worked out here.
--
-- One record is kept per entry, not per run: going back into the same
-- copy of a dungeon starts a new record with `continues` set, and a run
-- is a record and those that continue it. Joining a run to the one before
-- it, or splitting one, only changes that flag, so neither can lose or
-- double anything.
--
-- The fields a session gains, current and stored alike, none of which a
-- session from before runs has:
--   runs = { {
--     instanceID = <n>, name = <text or nil>, difficultyID = <n or nil>,
--     enteredAt = <s>, endedAt = <s, when the player left, or nil>,
--     activeAt = <the session's active time at the entry>,
--     activeTime = <active time spent inside>,
--     coin = <copper>, items = { [link] = <n> },
--     spending = { [category] = <copper> },
--     consumed = { [link] = { quantity, fromPurchase } },
--     reals = <net Reals>, deaths = <n>,
--     bosses = { { encounterID, name, at, coin, items = { [link] = <n> },
--       reals } }, each with what came in the BOSS_SECONDS after its kill,
--     ended = "reset" | "missed" | "left" | "split" | "stopped" | nil,
--     partial = "started" | "resumed" | "paused" | "logout" | "boss" | nil,
--     continues = true or nil, byHand = true or nil,
--     aside = true once the session was set aside after it (ADR 0011),
--   } }, at most MAX_RECORDS,
--   runsFull = true once an entry found no room,
-- and on the current session only, on the record of the dungeon the
-- player is in, since = <the session's active time when it was last
-- counted>. A copy of the current session's (Runs.copy) has `running`
-- there instead.
-- Also there: runsLateLootOver = true once loot no longer counts in the
-- run left last, as after a login.
--
-- Items and consumables are keyed by the link the session holds them
-- under and take their item value from there, as a boss pull's do, so a
-- session re-priced re-prices its runs.
--
-- ended: "reset", the game said so; "missed", a boss already killed died
-- again, so a reset was not seen; "left", an hour outside, or the session
-- stopped with the player outside; "split", by hand; "stopped", the
-- session stopped inside. partial: why the session can't have seen the
-- whole run, which leaves it out of every median.

local _, ns = ...

local Runs = {}

-- What IsInInstance() says inside a five-player dungeon.
Runs.DUNGEON_INSTANCE = "party"

-- The most records a session keeps, one per entry. Later entries count
-- as between runs.
Runs.MAX_RECORDS = 100

-- How long after leaving a dungeon going back in continues its run.
Runs.HOUR = 60 * 60

-- How long the player may be outside between two runs, with the session set
-- aside, for that time to be the way out, the reset and the way back.
-- Longer, and they did something else.
Runs.ASIDE_SECONDS = 10 * 60

-- How long after leaving a dungeon loot still counts in its run: the last
-- corpse's lines and a won roll can come after the loading screen.
Runs.LATE_LOOT_SECONDS = 60

-- How long after a boss kill loot is that boss's, as its Reals are
-- (Currency.BOSS_SECONDS).
Runs.BOSS_SECONDS = 120

-- Medians take the last SAMPLE complete runs and need MIN_RUNS of them.
-- Runs played one after another give one full cycle fewer than runs.
Runs.SAMPLE = 10
Runs.MIN_RUNS = 3
Runs.MIN_CYCLES = 2

-- The record of the dungeon the player is in, or nil: always the last.
local function insideRecord(session)
  local runs = session.runs
  local last = runs and runs[#runs]
  if last and last.since then
    return last
  end
  return nil
end

-- The record what arrives now counts in: the dungeon the player is in,
-- else the one left within LATE_LOOT_SECONDS, else nil.
local function lootRecord(session, now)
  local runs = session.runs
  local last = runs and runs[#runs]
  if not last or last.since then
    return last
  end
  local since = now - last.endedAt
  if session.runsFull or session.runsLateLootOver or since < 0 or since > Runs.LATE_LOOT_SECONDS then
    return nil
  end
  return last
end

-- The next three are for Core/DungeonHour.lua too, whose entries have the
-- same instanceID, difficultyID and continues as a record.

-- The position of the newest record of the dungeon with this instance ID
-- before position `before`, or nil.
local function newestOf(runs, instanceID, before)
  for index = before - 1, 1, -1 do
    if runs[index].instanceID == instanceID then
      return index
    end
  end
  return nil
end

local function differs(a, b)
  return a ~= nil and b ~= nil and a ~= b
end

-- The difficulty of the run that the record at position `index` is part
-- of, or nil when none of its records knows one. The game may not tell it
-- at every entry.
local function difficultyOf(runs, index)
  local instanceID, first = runs[index].instanceID, index
  while runs[first].continues and newestOf(runs, instanceID, first) do
    first = newestOf(runs, instanceID, first)
  end
  for position = first, #runs do
    local record = runs[position]
    if record.instanceID == instanceID then
      if position > first and not record.continues then
        return nil
      elseif record.difficultyID then
        return record.difficultyID
      end
    end
  end
  return nil
end

Runs.newestOf, Runs.differs, Runs.difficultyOf = newestOf, differs, difficultyOf

-- Whether going into `dungeon` at `now` goes back into the copy that the
-- record at position `index`, the newest of its dungeon, was played in:
-- nothing ended it, and the player left within the hour. Another
-- difficulty is always another copy.
local function isSameCopy(runs, index, dungeon, now)
  local record = runs[index]
  return record.ended == nil and not differs(difficultyOf(runs, index), dungeon.difficultyID)
    and now - record.endedAt <= Runs.HOUR
end

local function markPartial(record, reason)
  record.partial = record.partial or reason
end

-- The player left the dungeon at `now`, the session's active time then
-- `seconds`.
local function leave(record, seconds, now)
  record.activeTime = record.activeTime + math.max(0, seconds - record.since)
  record.since = nil
  record.endedAt = math.max(record.enteredAt, now)
end

local function enter(session, dungeon, seconds, now, partial)
  session.runs = session.runs or {}
  local runs = session.runs
  if #runs >= Runs.MAX_RECORDS then
    session.runsFull = true
    return
  end
  local before = newestOf(runs, dungeon.instanceID, #runs + 1)
  local continues = nil
  if before then
    if isSameCopy(runs, before, dungeon, now) then
      continues = true
    else
      runs[before].ended = runs[before].ended or "left"
    end
  end
  if not continues and dungeon.enteredBefore then
    partial = partial or "started"
  end
  table.insert(runs, {
    instanceID = dungeon.instanceID, name = dungeon.name, difficultyID = dungeon.difficultyID,
    enteredAt = now, activeAt = seconds, since = seconds, activeTime = 0,
    coin = 0, items = {}, spending = {}, consumed = {}, reals = 0, deaths = 0, bosses = {},
    continues = continues, partial = partial,
  })
  session.runsLateLootOver = nil
end

-- Where the player is, as the game last said: `dungeon`, { instanceID,
-- name, difficultyID, enteredBefore }, or nil outside any. enteredBefore:
-- true when the character was in this copy before (DungeonHour.placeSeen),
-- so a run that starts now missed its beginning. Leaves the run of a dungeon
-- the player is no longer in, and starts or continues the run of the one
-- they are in. Told the same place twice, it changes nothing, but that a
-- difficulty told only now can show the copy to be another one than that of
-- the run it went on with. seconds: the
-- session's active time now. partial: why a run entered now can't be
-- whole, nil when it can. A paused session starts no run, as it counts
-- nothing; a run it holds of the dungeon entered meanwhile is partial.
function Runs.placeSeen(session, dungeon, seconds, now, isRunning, partial)
  local record = insideRecord(session)
  if record then
    if dungeon and dungeon.instanceID == record.instanceID then
      record.name = record.name or dungeon.name
      if not record.difficultyID and record.continues
        and differs(difficultyOf(session.runs, #session.runs), dungeon.difficultyID) then
        record.continues = nil
        session.runs[newestOf(session.runs, record.instanceID, #session.runs)].ended = "left"
      end
      record.difficultyID = record.difficultyID or dungeon.difficultyID
      return
    end
    leave(record, seconds, now)
  end
  if not dungeon then
    return
  end
  if isRunning then
    enter(session, dungeon, seconds, now, partial)
    return
  end
  local runs = session.runs or {}
  local before = newestOf(runs, dungeon.instanceID, #runs + 1)
  if before and isSameCopy(runs, before, dungeon, now) then
    markPartial(runs[before], "paused")
  end
end

-- The session was paused: what the player does in the dungeon meanwhile
-- isn't counted.
function Runs.paused(session)
  local record = insideRecord(session)
  if record then
    markPartial(record, "paused")
  end
end

-- The player logged in again after logging out at `savedAt`. A run they
-- logged out in stops there: the copy may have been reset meanwhile, so
-- resuming inside starts a new record (Runs.placeSeen).
function Runs.loggedIn(session, seconds, savedAt)
  local record = insideRecord(session)
  if record then
    markPartial(record, "logout")
    leave(record, seconds, savedAt)
    session.runsLateLootOver = true
  end
end

-- Whether the player is in the dungeon with this instance ID as the
-- session saw it, or left it within the hour.
function Runs.wasIn(session, instanceID, now)
  local runs = session.runs or {}
  local record = runs[newestOf(runs, instanceID, #runs + 1)]
  return record ~= nil and (record.since ~= nil or now - record.endedAt <= Runs.HOUR)
end

-- The session is set aside (ADR 0011). What the player does meanwhile is
-- not in its active time, so the record left last keeps that it was, for
-- the full cycle, and loot that arrives once the session is back isn't that
-- run's.
function Runs.setAside(session)
  local last = session.runs and session.runs[#session.runs]
  if last then
    last.aside = true
  end
  session.runsLateLootOver = true
end

-- The session is no longer current: it stops, or is set aside. Every run
-- still open ends, so that nothing continues it: the one the player is in
-- as `inside`, "stopped" at stop; the others as "left". For a session set
-- aside, pass "left", which makes that run partial, and tell it where the
-- player is again once it is back (Runs.placeSeen, partial "resumed").
function Runs.close(session, seconds, now, inside)
  local record = insideRecord(session)
  if record then
    leave(record, seconds, now)
    record.ended = inside
    if inside ~= "stopped" then
      markPartial(record, "paused")
    end
  end
  for _, each in ipairs(session.runs or {}) do
    each.ended = each.ended or "left"
  end
  session.runsLateLootOver = true
end

-- The game said the dungeon called `name` was reset: its runs end. One
-- the player is in can't have been reset.
function Runs.reset(session, name)
  for _, record in ipairs(session.runs or {}) do
    if record.name == name and not record.since then
      record.ended = record.ended or "reset"
    end
  end
end

-- Whether `boss`, { encounterID, name }, is the one with this encounter ID and
-- name: by the IDs when both are known, else by the names, since the game
-- can leave out either.
function Runs.isSameBoss(boss, encounterID, name)
  if boss.encounterID and encounterID then
    return boss.encounterID == encounterID
  end
  return boss.name ~= nil and boss.name == name
end

-- The entry of the list `bosses` that is the boss with this encounter ID and
-- name, or nil: one with its ID before one that only its name tells.
function Runs.findBoss(bosses, encounterID, name)
  local byName
  for _, boss in ipairs(bosses) do
    if encounterID and boss.encounterID == encounterID then
      return boss
    elseif not byName and Runs.isSameBoss(boss, encounterID, name) then
      byName = boss
    end
  end
  return byName
end

local function hasKilled(record, encounterID, name)
  return Runs.findBoss(record.bosses, encounterID, name) ~= nil
end

-- A boss died at `now` while the session ran. One already killed in the
-- run means a reset was missed, so the run is split at its last entry;
-- when the boss died since that entry, or the player joined it by hand,
-- there is nowhere to split, and the run is partial.
function Runs.bossKilled(session, encounterID, name, now)
  local record = insideRecord(session)
  if not record or (encounterID == nil and name == nil) then
    return
  end
  if hasKilled(record, encounterID, name) then
    markPartial(record, "boss")
  elseif record.continues then
    local runs = session.runs
    local first = #runs
    local killed = false
    while first and runs[first].continues do
      first = newestOf(runs, record.instanceID, first)
      killed = killed or (first ~= nil and hasKilled(runs[first], encounterID, name))
    end
    if killed and record.byHand then
      markPartial(record, "boss")
    elseif killed then
      record.continues = nil
      runs[newestOf(runs, record.instanceID, #runs)].ended = "missed"
    end
  end
  table.insert(record.bosses, { encounterID = encounterID, name = name, at = now, coin = 0, items = {}, reals = 0 })
end

-- The boss of `record` that loot arriving at `now` is credited to, or nil.
local function lootBoss(record, now)
  local boss = record.bosses[#record.bosses]
  if boss and now >= boss.at and now - boss.at <= Runs.BOSS_SECONDS then
    return boss
  end
  return nil
end

-- What the session just counted, for the run it came in, if any.

function Runs.addCoin(session, copper, now)
  local record = lootRecord(session, now)
  if record then
    record.coin = record.coin + copper
    local boss = lootBoss(record, now)
    if boss then
      boss.coin = boss.coin + copper
    end
  end
end

-- link: the one the session holds the item under.
function Runs.addItem(session, link, quantity, now)
  local record = lootRecord(session, now)
  if record then
    record.items[link] = (record.items[link] or 0) + quantity
    local boss = lootBoss(record, now)
    if boss then
      boss.items[link] = (boss.items[link] or 0) + quantity
    end
  end
end

-- A change of the session's net Reals. After leaving, only a rise is the
-- run's: Reals spent outside are not.
function Runs.addReals(session, change, now)
  local record = lootRecord(session, now)
  if record and (record.since or change > 0) then
    record.reals = record.reals + change
    local boss = change > 0 and lootBoss(record, now)
    if boss then
      boss.reals = boss.reals + change
    end
  end
end

-- The index of the record it was spent in, or nil when it was outside.
function Runs.spent(session, category, copper)
  local record = insideRecord(session)
  if record then
    record.spending[category] = (record.spending[category] or 0) + copper
    return #session.runs
  end
  return nil
end

function Runs.consumed(session, link, quantity, fromPurchase)
  local record = insideRecord(session)
  if not record then
    return
  end
  local entry = record.consumed[link]
  if not entry then
    entry = { quantity = 0 }
    record.consumed[link] = entry
  end
  entry.quantity = entry.quantity + quantity
  if fromPurchase and fromPurchase > 0 then
    entry.fromPurchase = (entry.fromPurchase or 0) + fromPurchase
  end
end

function Runs.died(session)
  local record = insideRecord(session)
  if record then
    record.deaths = record.deaths + 1
  end
end

local function takeUnit(items, link)
  items[link] = items[link] > 1 and items[link] - 1 or nil
end

-- A unit of the item the session held under `link` has left it, opened
-- (see Items.remove). While the runs hold more units than the session
-- does, one leaves the newest that has it, as Kills.removeItem does.
function Runs.removeItem(session, link)
  local runs = session.runs or {}
  local entry = session.items and session.items[link]
  local excess = -(entry and entry.quantity or 0)
  for _, record in ipairs(runs) do
    excess = excess + (record.items[link] or 0)
  end
  for index = #runs, 1, -1 do
    local record = runs[index]
    while excess > 0 and record.items[link] do
      takeUnit(record.items, link)
      excess = excess - 1
    end
    local bossExcess = -(record.items[link] or 0)
    for _, boss in ipairs(record.bosses) do
      bossExcess = bossExcess + (boss.items[link] or 0)
    end
    for bossIndex = #record.bosses, 1, -1 do
      while bossExcess > 0 and record.bosses[bossIndex].items[link] do
        takeUnit(record.bosses[bossIndex].items, link)
        bossExcess = bossExcess - 1
      end
    end
  end
end

-- `/kz run new`: the player says a run is a new one. Inside, the run is
-- split at its last entry and "split" returned; outside, the runs still
-- open end, so that the next entry starts a new one, and "ended" is
-- returned. After "split" come the record that starts the new run and the
-- one before it. Nil and a reason when there is nothing to split.
function Runs.startNew(session)
  local runs = session.runs or {}
  local record = insideRecord(session)
  if record then
    if not record.continues then
      return nil, "This run already starts at your last entry."
    end
    local before = runs[newestOf(runs, record.instanceID, #runs)]
    record.continues, record.byHand = nil, true
    before.ended = "split"
    return "split", record, before
  end
  local any = false
  for _, each in ipairs(runs) do
    if each.ended == nil then
      each.ended, any = "split", true
    end
  end
  if not any then
    return nil, "No run is open: the next dungeon you enter starts a new one."
  end
  return "ended"
end

-- Joins the run that starts at position `index` of `runs` to the run of
-- the same dungeon before it, unless the two are known to be of different
-- difficulties: that is never one copy, and a median is of one difficulty.
-- True and the two records, that one first, or nil and a reason.
function Runs.join(runs, index)
  local record = runs and runs[index]
  if not record or record.continues then
    return nil, "That run is not there any more."
  end
  local before = newestOf(runs, record.instanceID, index)
  if not before then
    return nil, "There is no earlier run of this dungeon to join it to."
  elseif differs(difficultyOf(runs, before), difficultyOf(runs, index)) then
    return nil, "The run before it was at another difficulty, so it can't be the same run."
  end
  record.continues, record.byHand = true, true
  return true, record, runs[before]
end

-- Makes the entry at position `index` of `runs`, which continues a run,
-- the start of one of its own. True, its record and the one before it, or
-- nil and a reason.
function Runs.split(runs, index)
  local record = runs and runs[index]
  if not record or not record.continues then
    return nil, "That entry already starts a run of its own."
  end
  record.continues, record.byHand = nil, true
  return true, record, runs[newestOf(runs, record.instanceID, index)]
end

local function copyTable(source)
  local copy = {}
  for key, value in pairs(source) do
    copy[key] = type(value) == "table" and copyTable(value) or value
  end
  return copy
end

-- A session's records for the history or a detail, or nil when it has
-- none. seconds: its active time now, up to which a run still going on is
-- counted; that run's record has `running` true.
function Runs.copy(session, seconds)
  if not session.runs or #session.runs == 0 then
    return nil
  end
  local copy = copyTable(session.runs)
  local last = copy[#copy]
  if last.since then
    last.activeTime = last.activeTime + math.max(0, seconds - last.since)
    last.since, last.running = nil, true
  end
  return copy
end

-- Figures. A run is worth what its session's item values say.

-- The value of a set of items, { [link] = <n> }, at the item values
-- `held`, the session's items, has.
function Runs.itemsValue(items, held)
  local total = 0
  for link, quantity in pairs(items) do
    local entry = held and held[link]
    total = total + quantity * (entry and entry.itemValue or 0)
  end
  return total
end

local function consumedValue(consumed, held)
  local total = 0
  for link, entry in pairs(consumed) do
    local item = held and held[link]
    total = total + ns.Items.valuedQuantity(entry) * (item and item.itemValue or 0)
  end
  return total
end

local function sum(byKey)
  local total = 0
  for _, copper in pairs(byKey or {}) do
    total = total + copper
  end
  return total
end

-- A session's net Reals and the value of one: a stored session keeps the
-- value beside its figures, the current one with its Reals.
function Runs.realsOf(session)
  local entry = session.currencies and session.currencies[ns.Currency.REALS]
  return entry and entry.net or 0, session.realValue or (entry and entry.value) or 0
end

local function newRun(number, index, record)
  return {
    number = number, index = index, parts = {},
    instanceID = record.instanceID, name = record.name, difficultyID = record.difficultyID,
    enteredAt = record.enteredAt, activeAt = record.activeAt,
    activeTime = 0, coin = 0, itemValue = 0, reals = 0, realsValue = 0, loot = 0,
    spent = 0, repairs = 0, consumedValue = 0, deaths = 0, bosses = {},
  }
end

-- Adds a record to the run it is part of.
local function addRecord(run, index, record, session, realValue)
  table.insert(run.parts, { index = index, enteredAt = record.enteredAt })
  local itemValue = Runs.itemsValue(record.items, session.items)
  run.name = run.name or record.name
  run.difficultyID = run.difficultyID or record.difficultyID
  run.endedAt, run.ended = record.endedAt, record.ended
  run.running = record.running
  run.partial = run.partial or record.partial
  run.activeEnd = record.activeAt + record.activeTime
  run.activeTime = run.activeTime + record.activeTime
  run.coin = run.coin + record.coin
  run.itemValue = run.itemValue + itemValue
  run.reals = run.reals + record.reals
  run.realsValue = run.realsValue + record.reals * realValue
  run.loot = run.loot + record.coin + itemValue + record.reals * realValue
  run.spent = run.spent + sum(record.spending)
  run.repairs = run.repairs + (record.spending.repair or 0)
  run.consumedValue = run.consumedValue + consumedValue(record.consumed, session.consumed)
  run.deaths = run.deaths + record.deaths
  for _, boss in ipairs(record.bosses) do
    table.insert(run.bosses, {
      encounterID = boss.encounterID, name = boss.name, at = boss.at, reals = boss.reals,
      value = boss.coin + Runs.itemsValue(boss.items, session.items) + boss.reals * realValue,
    })
  end
end

-- How long the session's active time stood still outside between the records
-- `from` and `to`, as it was set aside there: with the dungeon setting, at
-- every way out. Nil when that can't be told as part of a run: it was set
-- aside inside, or for longer than a reset and the way back take.
local function timeStoodStill(records, from, to)
  local total = 0
  for index = from, to - 1 do
    local record, after = records[index], records[index + 1]
    if record.aside then
      local outside = after.enteredAt - (record.endedAt or 0)
      if record.partial or outside > Runs.ASIDE_SECONDS then
        return nil
      end
      -- What the session did count of it: until it was set aside.
      total = total + outside - (after.activeAt - record.activeAt - record.activeTime)
    end
  end
  return total
end

-- The full cycle of each run: the active time from its entry to the next
-- run's, and by the clock while the session was set aside between them.
-- None for the session's last run, for one gone back to after the next
-- began, or when more than an hour went by between the two, or more than
-- ASIDE_SECONDS set aside.
local function addCycles(list, records)
  for position, run in ipairs(list) do
    local after = list[position + 1]
    if after and run.parts[#run.parts].index < after.index and after.activeAt - run.activeEnd <= Runs.HOUR then
      local stoodStill = timeStoodStill(records, run.index, after.index)
      run.cycle = stoodStill and after.activeAt - run.activeAt + stoodStill
    end
  end
end

-- The runs of a session alone, Runs.summary's `list`, for the Dungeons section,
-- which reads every session's: nil when it has none. Then what the runs add
-- up to, by figure, and the repairs shared out over them.
function Runs.list(session)
  local runs = session.runs
  if not runs or #runs == 0 then
    return nil
  end
  local _, realValue = Runs.realsOf(session)
  local list, latest, earlier = {}, {}, {}
  for index, record in ipairs(runs) do
    local run = record.continues and latest[record.instanceID]
    if not run then
      run = newRun(#list + 1, index, record)
      earlier[run] = latest[record.instanceID]
      latest[record.instanceID] = run
      table.insert(list, run)
    end
    addRecord(run, index, record, session, realValue)
  end
  addCycles(list, runs)
  for run, before in pairs(earlier) do
    run.canJoin = not differs(before.difficultyID, run.difficultyID) or nil
  end

  local inRuns = { activeTime = 0, loot = 0, spent = 0, repairs = 0, consumedValue = 0, deaths = 0 }
  for _, run in ipairs(list) do
    for figure in pairs(inRuns) do
      inRuns[figure] = inRuns[figure] + run[figure]
    end
  end
  local repairsShared = (session.spending and session.spending.repair or 0) - inRuns.repairs
  local each, left = math.floor(repairsShared / #list), repairsShared % #list
  for number, run in ipairs(list) do
    run.repairShare = each + (number <= left and 1 or 0)
    run.costs = run.spent + run.consumedValue + run.repairShare
    run.net = run.loot - run.costs
    run.activeAt, run.activeEnd = nil, nil
  end
  return list, inRuns, repairsShared
end

-- The runs of a session as { list, between, dungeons, full }, or nil when
-- it has none. session: a stored session, or a current one shaped alike,
-- its runs a copy (Runs.copy): items, consumed, spending, rawGold,
-- currencies, deaths and activeTime are read.
--
-- list: its runs in the order entered, each { number, index (its first
-- record's position, for Runs.join), parts = { { index, enteredAt } } (one
-- per entry, for Runs.split), instanceID, name, difficultyID, enteredAt,
-- endedAt, activeTime, coin, itemValue, reals, realsValue, loot, spent,
-- repairs, consumedValue, repairShare, costs, net, deaths, bosses = { {
-- encounterID, name, at, reals, value } }, ended, partial, running,
-- canJoin, cycle }. canJoin is whether Runs.join takes it. loot is coin,
-- items and Reals; costs are what was spent and used inside and
-- repairShare, an equal share of the repairs paid between runs, since the
-- damage was done in them; net is loot less costs.
-- between: the rest of the session, { activeTime, loot, costs, net, deaths,
-- repairsShared }, its costs without the repairs shared out: with the
-- runs it adds up to the session's net gold.
-- dungeons: Runs.stats of each dungeon, in the order first entered, with
-- its instanceID, name and difficultyID.
-- full: true when an entry found no room.
function Runs.summary(session)
  local list, inRuns, repairsShared = Runs.list(session)
  if not list then
    return nil
  end
  local netReals, realValue = Runs.realsOf(session)
  local loot = session.rawGold + ns.Items.value(session.items) + netReals * realValue - inRuns.loot
  local costs = sum(session.spending) + ns.Items.value(session.consumed)
    - inRuns.spent - inRuns.consumedValue - repairsShared
  return {
    list = list,
    between = {
      activeTime = math.max(0, session.activeTime - inRuns.activeTime),
      loot = loot, costs = costs, net = loot - costs, repairsShared = repairsShared,
      deaths = math.max(0, (session.deaths or 0) - inRuns.deaths),
    },
    dungeons = Runs.byDungeon(list),
    full = session.runsFull,
  }
end

-- What runs are grouped by: one dungeon at one difficulty.
function Runs.dungeonKey(run)
  return ("%d:%s"):format(run.instanceID, run.difficultyID or "")
end

local function median(values)
  if #values == 0 then
    return nil
  end
  table.sort(values)
  local middle = math.floor((#values + 1) / 2)
  if #values % 2 == 1 then
    return values[middle]
  end
  return math.floor((values[middle] + values[middle + 1]) / 2 + 0.5)
end

-- The figures of one dungeon's runs, `list`, in the order entered: { runs,
-- complete, toCheck, sample, medianNet, medianTime, cycles, medianCycle, netGph,
-- best }. Complete runs are those the session saw whole and that are
-- over; toCheck how many of them are of a session with a price to check
-- (Core/PriceDoubt.lua), `doubtful` on the run: the other figures leave those
-- out, unless there are no others. The medians are of the last SAMPLE complete runs, `sample` of
-- them, and nil with fewer than MIN_RUNS; medianCycle is of the `cycles`
-- among those whose full cycle is known, nil with fewer than MIN_CYCLES;
-- netGph is the median net per hour of it. best: the complete run with the
-- highest net, or nil.
function Runs.stats(list)
  local complete, sure, best = {}, {}, nil
  for _, run in ipairs(list) do
    if not run.partial and not run.running then
      table.insert(complete, run)
      table.insert(sure, not run.doubtful and run or nil)
    end
  end
  local counted = #sure > 0 and sure or complete
  for _, run in ipairs(counted) do
    if not best or run.net > best.net then
      best = run
    end
  end
  local stats = {
    runs = #list, complete = #complete, toCheck = #complete - #sure, sample = math.min(#counted, Runs.SAMPLE),
    cycles = 0, best = best,
  }
  if #counted < Runs.MIN_RUNS then
    return stats
  end
  local nets, times, cycles = {}, {}, {}
  for position = #counted - stats.sample + 1, #counted do
    local run = counted[position]
    table.insert(nets, run.net)
    table.insert(times, run.activeTime)
    if run.cycle then
      table.insert(cycles, run.cycle)
    end
  end
  stats.medianNet, stats.medianTime, stats.cycles = median(nets), median(times), #cycles
  if #cycles >= Runs.MIN_CYCLES then
    stats.medianCycle = median(cycles)
    stats.netGph = ns.Money.perHour(stats.medianNet, stats.medianCycle)
  end
  return stats
end

-- Runs.stats of each dungeon in `list`, in the order first entered.
function Runs.byDungeon(list)
  local order, groups = {}, {}
  for _, run in ipairs(list) do
    local key = Runs.dungeonKey(run)
    if not groups[key] then
      groups[key] = {}
      table.insert(order, key)
    end
    table.insert(groups[key], run)
  end
  local dungeons = {}
  for _, key in ipairs(order) do
    local group = groups[key]
    local stats = Runs.stats(group)
    stats.key = key
    stats.instanceID, stats.difficultyID = group[1].instanceID, group[1].difficultyID
    for _, run in ipairs(group) do
      stats.name = run.name or stats.name
    end
    table.insert(dungeons, stats)
  end
  return dungeons
end

ns.Runs = Runs
