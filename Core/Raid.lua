-- Session core (ADR 0003): raid nights (#49). A raid night is a session
-- like any other, with `kind = "raid"` and the raid instance it was
-- played in: it still counts loot, spending and consumables used. What it
-- adds is where its costs went: each boss pull, from the encounter's
-- start to its end, keeps the deaths, spending and consumables used that
-- happened during it; whatever happened outside a pull is "between
-- pulls". Internal to the session core; the tracker and StoredSession
-- call it.
--
-- A running session records its pulls and deaths whether or not it is a
-- raid night, so that a session marked as one after the first boss still
-- has that boss. Only a raid night's detail shows them, and only a raid
-- night keeps its pulls in the history: an ordinary session, such as a
-- dungeon farmed, drops them at stop.
--
-- The fields a session gains, current and stored alike, none of which a
-- session from before raid nights has (it is then an ordinary session,
-- with no deaths counted):
--   kind = "raid" or nil,
--   instance = <the raid instance's name, or nil when not yet known>,
--   deaths = <n or nil>, the player's deaths while it ran: 0 from its
--     start since 0.5.0; before, nil until the first death,
--   pulls = { {
--     encounterID = <n or nil>, name = <text or nil>,
--     difficultyID = <n or nil>, groupSize = <n or nil>,
--     startedAt = <s>, endedAt = <s, or nil while the pull runs>,
--     result = "kill" | "wipe" | nil (unknown),
--     deaths = <n>,
--     spending = { [category] = <copper> },
--     consumed = { [link] = { quantity, fromPurchase } },
--   } },
-- and on the current session only, while it is paused because the player
-- left the raid (see Raid.instanceEntered), autoPaused = true and
-- autoPausedAt = <s>, when it was paused.
--
-- A pull's consumables used are keyed by the link the session's own
-- consumables used hold the item under (Items.add), and take their item
-- value from there: re-pricing the session re-prices its pulls, and a
-- stored session's pulls keep the values frozen at stop. Whatever the
-- pulls don't hold is between pulls, so it needs no field of its own.

local _, ns = ...

local Raid = {}

Raid.RAID = "raid"
Raid.KILL = "kill"
Raid.WIPE = "wipe"

-- What IsInInstance() says inside a raid.
Raid.RAID_INSTANCE = "raid"

local DAY = 24 * 60 * 60
local WEEK = 7 * DAY

-- How far back the farming that prices a raid night goes.
local FARMING_DAYS = 30

-- How long a raid night paused on leaving the raid waits for the player
-- to go back in: it resumes within that time, in the same raid week, and
-- counts spending meanwhile.
Raid.RESUME_SECONDS = 12 * 60 * 60

-- Whether a session, current or stored, is a raid night.
function Raid.isRaidNight(session)
  return session.kind == Raid.RAID
end

-- Makes a session a raid night. instance: the raid instance's name, kept
-- when given; nil leaves the one it has.
function Raid.mark(session, instance)
  session.kind = Raid.RAID
  session.instance = instance or session.instance
end

-- Makes a raid night an ordinary session again. Its pulls and deaths stay,
-- should it be marked again before it stops.
function Raid.unmark(session)
  session.kind = nil
end

-- The pull running now, or nil.
local function openPull(session)
  local pulls = session.pulls
  local last = pulls and pulls[#pulls]
  if last and last.endedAt == nil then
    return last
  end
  return nil
end

-- A pull's encounter: each field as the game gave it, or nil when it was
-- secret or missing.
local function readable(value, kind)
  if type(value) == kind then
    return value
  end
  return nil
end

-- Ends the pull running, if any, at `now`, its result unknown: a pull
-- whose end was never seen, as when a new one starts, the player logs out
-- or the session stops.
function Raid.endOpenPull(session, now)
  local pull = openPull(session)
  if pull then
    pull.endedAt = math.max(pull.startedAt, now)
  end
end

-- A boss pull started at `now`. encounter: { encounterID, name,
-- difficultyID, groupSize }, each nil when unknown. A pull already
-- running ends there, its result unknown.
function Raid.encounterStarted(session, now, encounter)
  Raid.endOpenPull(session, now)
  session.pulls = session.pulls or {}
  table.insert(session.pulls, {
    encounterID = readable(encounter.encounterID, "number"),
    name = readable(encounter.name, "string"),
    difficultyID = readable(encounter.difficultyID, "number"),
    groupSize = readable(encounter.groupSize, "number"),
    startedAt = now,
    deaths = 0,
    spending = {},
    consumed = {},
  })
end

-- The pull running ended at `now`: a kill when `success` is true, a wipe
-- when it is false, unknown when nil. The encounter fills in what its
-- start didn't know. With no pull running, as when the session started
-- mid-fight, nothing is kept.
function Raid.encounterEnded(session, now, encounter, success)
  local pull = openPull(session)
  if not pull then
    return
  end
  pull.endedAt = math.max(pull.startedAt, now)
  if success == true then
    pull.result = Raid.KILL
  elseif success == false then
    pull.result = Raid.WIPE
  end
  pull.encounterID = pull.encounterID or readable(encounter.encounterID, "number")
  pull.name = pull.name or readable(encounter.name, "string")
  pull.difficultyID = pull.difficultyID or readable(encounter.difficultyID, "number")
  pull.groupSize = pull.groupSize or readable(encounter.groupSize, "number")
end

-- The player died: one death for the session and for the pull running.
function Raid.died(session)
  session.deaths = (session.deaths or 0) + 1
  local pull = openPull(session)
  if pull then
    pull.deaths = pull.deaths + 1
  end
end

-- Spending of `copper` in `category`, already added to the session: the
-- pull running keeps it too. True when one does.
function Raid.spent(session, category, copper)
  local pull = openPull(session)
  if pull then
    pull.spending[category] = (pull.spending[category] or 0) + copper
  end
  return pull ~= nil
end

-- `quantity` units of the consumable the session holds under `link` used,
-- `fromPurchase` of them bought during the session, already added to the
-- session: the pull running keeps them too.
function Raid.consumed(session, link, quantity, fromPurchase)
  local pull = openPull(session)
  if not pull then
    return
  end
  local entry = pull.consumed[link]
  if not entry then
    entry = { quantity = 0 }
    pull.consumed[link] = entry
  end
  entry.quantity = entry.quantity + quantity
  if fromPurchase and fromPurchase > 0 then
    entry.fromPurchase = (entry.fromPurchase or 0) + fromPurchase
  end
end

local function copyTable(source)
  local copy = {}
  for key, value in pairs(source or {}) do
    copy[key] = type(value) == "table" and copyTable(value) or value
  end
  return copy
end

-- Copies a session's raid night fields into `stored`, what the history
-- keeps of it (see StoredSession.new), so that they no longer change. An
-- ordinary session's pulls are left out: only a raid night shows them.
function Raid.copy(session, stored)
  stored.kind = session.kind
  stored.instance = session.instance
  stored.deaths = session.deaths
  stored.pulls = Raid.isRaidNight(session) and session.pulls and copyTable(session.pulls) or nil
end

local function sum(byKey)
  local total = 0
  for _, copper in pairs(byKey or {}) do
    total = total + copper
  end
  return total
end

-- The value of a pull's consumables used, at the item values the session
-- holds them at, units bought during the session counting 0.
local function consumedValue(pullConsumed, sessionConsumed)
  local total = 0
  for link, entry in pairs(pullConsumed or {}) do
    local held = sessionConsumed and sessionConsumed[link]
    if held then
      total = total + (entry.quantity - (entry.fromPurchase or 0)) * held.itemValue
    end
  end
  return total
end

-- A pull's consumables used as a list, most valuable first, then by link:
-- { link, quantity, fromPurchase, itemValue, value }.
local function consumedList(pullConsumed, sessionConsumed)
  local list = {}
  for link, entry in pairs(pullConsumed or {}) do
    local held = sessionConsumed and sessionConsumed[link]
    local itemValue = held and held.itemValue or 0
    table.insert(list, {
      link = link,
      quantity = entry.quantity,
      fromPurchase = entry.fromPurchase,
      itemValue = itemValue,
      value = (entry.quantity - (entry.fromPurchase or 0)) * itemValue,
    })
  end
  table.sort(list, function(a, b)
    if a.value ~= b.value then
      return a.value > b.value
    end
    return a.link < b.link
  end)
  return list
end

-- The entry of `encounters` a pull is of, or nil: by the encounter's ID, else
-- its name (Runs.findBoss), else the one of every encounter the game told
-- nothing of.
local function encounterOf(encounters, pull)
  if pull.encounterID or pull.name then
    return ns.Runs.findBoss(encounters, pull.encounterID, pull.name)
  end
  for _, encounter in ipairs(encounters) do
    if not encounter.encounterID and not encounter.name then
      return encounter
    end
  end
  return nil
end

-- A raid night's figures and pulls, for its session detail, from `stored`
-- (a stored session, or what the history would keep of the current one):
-- {
--   instance = <name or nil>, pulls = <n>, bossKills = <n>, wipes = <n>,
--   deaths = <n>, cost = <copper>, costPerBoss = <copper, or nil with no
--     kill>,
--   pullList = { { number, encounterID, name, difficultyID, groupSize,
--     startedAt, endedAt, duration (nil while running), result, deaths,
--     spent, repairs, consumedValue, cost, consumed (see consumedList),
--     running (true while it runs) } }, in the order pulled,
--   encounters = { { encounterID, name, pulls, kills, wipes, deaths,
--     duration, spent, repairs, consumedValue, cost } }, in the order
--     first pulled,
--   betweenPulls = { deaths, spent, repairs, consumedValue, cost },
-- }
-- Costs are spending and the value of consumables used, as a session's
-- (GLOSSARY.md, costs); `repairs` is the part of spending that went on
-- repairs. A session stored before deaths were counted (#49), then marked
-- a raid night, has deaths nil, the night's and between pulls'; one
-- stored before spending was counted (#37) has its costs nil. A night
-- with pulls was played since both pulls and deaths were counted, so no
-- deaths stored there means none died.
function Raid.summary(stored)
  local costsKnown = type(stored.spent) == "number"
  local summary = {
    instance = stored.instance,
    pulls = 0, bossKills = 0, wipes = 0,
    deaths = stored.deaths or (stored.pulls ~= nil and 0 or nil),
    cost = costsKnown and stored.spent + (stored.consumedValue or 0) or nil,
    pullList = {},
    encounters = {},
  }
  local inPulls = { deaths = 0, spent = 0, repairs = 0, consumedValue = 0 }
  for number, pull in ipairs(stored.pulls or {}) do
    local spent = sum(pull.spending)
    local repairs = pull.spending.repair or 0
    local consumed = consumedValue(pull.consumed, stored.consumed)
    local row = {
      number = number,
      encounterID = pull.encounterID, name = pull.name,
      difficultyID = pull.difficultyID, groupSize = pull.groupSize,
      startedAt = pull.startedAt, endedAt = pull.endedAt,
      duration = pull.endedAt and pull.endedAt - pull.startedAt,
      running = pull.endedAt == nil or nil,
      result = pull.result,
      deaths = pull.deaths,
      spent = spent, repairs = repairs, consumedValue = consumed, cost = spent + consumed,
      consumed = consumedList(pull.consumed, stored.consumed),
    }
    table.insert(summary.pullList, row)
    summary.pulls = summary.pulls + 1
    summary.bossKills = summary.bossKills + (pull.result == Raid.KILL and 1 or 0)
    summary.wipes = summary.wipes + (pull.result == Raid.WIPE and 1 or 0)
    inPulls.deaths = inPulls.deaths + pull.deaths
    inPulls.spent = inPulls.spent + spent
    inPulls.repairs = inPulls.repairs + repairs
    inPulls.consumedValue = inPulls.consumedValue + consumed

    local encounter = encounterOf(summary.encounters, pull)
    if not encounter then
      encounter = {
        encounterID = pull.encounterID, name = pull.name,
        pulls = 0, kills = 0, wipes = 0, deaths = 0, duration = 0,
        spent = 0, repairs = 0, consumedValue = 0, cost = 0,
      }
      table.insert(summary.encounters, encounter)
    end
    encounter.encounterID = encounter.encounterID or pull.encounterID
    encounter.name = encounter.name or pull.name
    encounter.pulls = encounter.pulls + 1
    encounter.kills = encounter.kills + (pull.result == Raid.KILL and 1 or 0)
    encounter.wipes = encounter.wipes + (pull.result == Raid.WIPE and 1 or 0)
    encounter.deaths = encounter.deaths + pull.deaths
    encounter.duration = encounter.duration + (row.duration or 0)
    encounter.spent = encounter.spent + spent
    encounter.repairs = encounter.repairs + repairs
    encounter.consumedValue = encounter.consumedValue + consumed
    encounter.cost = encounter.cost + spent + consumed
  end
  local between = { deaths = summary.deaths and math.max(0, summary.deaths - inPulls.deaths) }
  if costsKnown then
    between.spent = stored.spent - inPulls.spent
    between.repairs = (stored.spending and stored.spending.repair or 0) - inPulls.repairs
    between.consumedValue = (stored.consumedValue or 0) - inPulls.consumedValue
    between.cost = between.spent + between.consumedValue
  end
  summary.betweenPulls = between
  if summary.bossKills > 0 and summary.cost then
    summary.costPerBoss = math.floor(summary.cost / summary.bossKills)
  end
  return summary
end

-- Adds a raid night's fields to `detail`, the session detail of `stored`
-- (see StoredSession.detail): `kind` and `deaths` for every session that
-- has them, and for a raid night `raid`, its summary (see Raid.summary).
function Raid.addToDetail(detail, stored)
  detail.kind = stored.kind
  detail.deaths = stored.deaths
  if Raid.isRaidNight(stored) then
    detail.raid = Raid.summary(stored)
  end
end

-- The character's farming rate: total net gold over total active time,
-- per hour, of its sessions that are not raid nights and stopped in the
-- 30 days up to `before`. Sessions stored before spending was counted
-- have no net gold and are left out. Nil when there are none, or when
-- their net GPH is not above 0, since a night's cost can't then be put in
-- hours of farming.
function Raid.farmingRate(history, character, before)
  local net, seconds = 0, 0
  for _, stored in ipairs(history) do
    if stored.character == character and not Raid.isRaidNight(stored) and stored.net ~= nil and not stored.doubtful
      and stored.stoppedAt <= before and stored.stoppedAt > before - FARMING_DAYS * DAY then
      net = net + stored.net
      seconds = seconds + stored.activeTime
    end
  end
  local rate = ns.Money.perHour(net, seconds)
  if rate <= 0 then
    return nil
  end
  return rate
end

-- `cost` in hours of farming at `rate` (copper per hour), or nil when
-- there is no rate or nothing to pay.
function Raid.farmingHours(cost, rate)
  if not rate or rate <= 0 or not cost or cost <= 0 then
    return nil
  end
  return cost / rate
end

-- Hours of farming as read, as every estimate reads: "4h 12m", "35m"
-- (SessionText.duration).
function Raid.hoursText(hours)
  return ns.SessionText.duration(math.floor(hours * 3600 + 0.5))
end

-- The start of the raid week holding the moment `at`: the weekly reset
-- before it, given `nextReset`, the next weekly reset as the game tells
-- it. With no reset known, weeks start every 7 days from the epoch.
function Raid.weekStart(at, nextReset)
  local anchor = nextReset or 0
  return anchor + WEEK * math.floor((at - anchor) / WEEK)
end

-- The raid nights of the history, of `character` or of every character
-- when it is nil, grouped by raid week (see Raid.weekStart), newest week
-- first. Each week is { weekStart, nights (a count), pulls, bossKills,
-- wipes, deaths, consumedValue, repairs, otherSpending, cost, and
-- nightList }; each night of nightList, newest first, is { key,
-- character, instance (nil when unknown), startedAt, pulls, bossKills,
-- wipes, deaths, consumedValue, repairs, otherSpending, cost }. A night
-- belongs to the week it started in. A night's deaths or costs are nil
-- when unknown (see Raid.summary), and so is a week's when one of its
-- nights' is.
function Raid.weeks(history, character, nextReset)
  local weekByStart, weeks = {}, {}
  for _, stored in ipairs(history) do
    if Raid.isRaidNight(stored) and (character == nil or stored.character == character) then
      local summary = Raid.summary(stored)
      local costsKnown = summary.cost ~= nil
      local repairs = costsKnown and (stored.spending and stored.spending.repair or 0) or nil
      local night = {
        key = ns.StoredSession.key(stored),
        character = stored.character,
        instance = stored.instance or stored.startZone,
        startedAt = stored.startedAt,
        pulls = summary.pulls, bossKills = summary.bossKills, wipes = summary.wipes,
        deaths = summary.deaths,
        consumedValue = costsKnown and (stored.consumedValue or 0) or nil,
        repairs = repairs,
        otherSpending = costsKnown and stored.spent - repairs or nil,
        cost = summary.cost,
      }
      local start = Raid.weekStart(stored.startedAt, nextReset)
      local week = weekByStart[start]
      if not week then
        week = {
          weekStart = start, nights = 0, pulls = 0, bossKills = 0, wipes = 0, deaths = 0,
          consumedValue = 0, repairs = 0, otherSpending = 0, cost = 0, nightList = {},
        }
        weekByStart[start] = week
        table.insert(weeks, week)
      end
      week.nights = week.nights + 1
      for _, field in ipairs({ "pulls", "bossKills", "wipes", "deaths", "consumedValue", "repairs",
        "otherSpending", "cost" }) do
        week[field] = week[field] and night[field] and week[field] + night[field]
      end
      table.insert(week.nightList, night)
    end
  end
  table.sort(weeks, function(a, b)
    return a.weekStart > b.weekStart
  end)
  for _, week in ipairs(weeks) do
    table.sort(week.nightList, function(a, b)
      if a.startedAt ~= b.startedAt then
        return a.startedAt > b.startedAt
      end
      return a.key < b.key
    end)
  end
  return weeks
end

-- Whether `session` is a raid night paused on leaving the raid that may
-- still resume at `now` (see Raid.RESUME_SECONDS). Its spending counts
-- meanwhile: a repair after the raid is part of the night's cost.
function Raid.isAwaitingReturn(session, now)
  return session.state == "paused" and session.autoPaused == true and Raid.isRaidNight(session)
    and type(session.autoPausedAt) == "number" and now - session.autoPausedAt <= Raid.RESUME_SECONDS
end

-- Whether a raid night paused on leaving the raid resumes on entering
-- the raid `name` at `now`: within RESUME_SECONDS of the pause, in the
-- same raid week (when the reset is known; see Raid.weekStart) and the
-- same instance (when both are known).
local function resumesIn(session, name, now, nextReset)
  if not Raid.isAwaitingReturn(session, now) then
    return false
  elseif nextReset and Raid.weekStart(session.autoPausedAt, nextReset) ~= Raid.weekStart(now, nextReset) then
    return false
  end
  return name == nil or session.instance == nil or session.instance == name
end

-- The player entered a new zone or instance (after a loading screen) at
-- `now`: instanceType as IsInInstance() gives it ("raid" inside a raid;
-- nil when unknown), and the instance's name (nil when unknown). Leaving
-- a raid ends the pull running, if any. A raid night that doesn't know
-- its instance yet, as one started outside, takes the first raid's name.
-- With auto-start on:
-- - entering a raid from outside one, with no current session, starts a
--   raid night there. A raid night paused on leaving the raid resumes, so
--   that a corpse run or a trip out to repair doesn't split the night,
--   if it may (see resumesIn); else it stops, kept in the history, and a
--   new one starts;
-- - entering one with another session current, running or paused, sets that
--   session aside (Core/SetAside.lua) and starts a raid night. When the one
--   set aside already is the raid night paused on leaving this raid, the two
--   swap and it resumes; when it is one that can't resume, or a dungeon's
--   that waits for the player, it stops to make room; any other stays, and
--   nothing starts;
-- - leaving a raid for anywhere else pauses a running raid night.
-- Only a real entry starts or resumes one: a loading screen inside the
-- raid, or the first after a login or reload, does nothing, so that a
-- night the player stopped or discarded there doesn't start again before
-- they leave. A session the player paused is never resumed. tracker: the
-- tracker, whose start, pause, resume and stop this calls, and what sets a
-- session aside; wasInRaid: whether the player was in a raid before, nil
-- when unknown, as after a login or reload; nextReset: the next weekly
-- reset, nil when unknown. Returns what it did:
-- "started", "resumed", "restarted" (a new night after stopping the old
-- one), "aside" (a new night, the other session set aside), "swapped" (the
-- night resumed, the other session set aside), "paused", "busy" (entering a
-- raid with a session current and another set aside, so none started) or
-- nil; and, after "restarted" and "aside", the detail of a session it
-- stopped, as Tracker:stop gives it, or nil.
function Raid.instanceEntered(tracker, instanceType, name, wasInRaid, now, nextReset)
  local session = tracker:currentSession()
  local inRaid = instanceType == Raid.RAID_INSTANCE
  if session and wasInRaid and not inRaid then
    -- Its end was not seen, so its result stays unknown.
    Raid.endOpenPull(session, now)
  end
  if inRaid and session and Raid.isRaidNight(session) and not session.instance then
    session.instance = name
  end
  if not tracker:raidAutoStart() then
    return nil
  end
  if not inRaid then
    if wasInRaid and session and session.state == "running" and Raid.isRaidNight(session) then
      tracker:pause()
      session.autoPaused = true
      session.autoPausedAt = now
      return "paused"
    end
    return nil
  elseif wasInRaid ~= false then
    return nil
  end
  local aside = tracker:sessionAside()
  local isNightAside = aside ~= nil and Raid.isRaidNight(aside) and aside.autoPaused == true
  if isNightAside and resumesIn(aside, name, now, nextReset) and not (session and Raid.isRaidNight(session)) then
    tracker:swapAside(ns.SetAside.RAID)
    tracker:resume()
    return session and "swapped" or "resumed"
  elseif not session then
    tracker:start(name, Raid.RAID, name)
    return "started"
  elseif not Raid.isRaidNight(session) then
    local stopped
    if aside and session.dungeonID then
      -- Straight from a dungeon, whose session is over: the player's own
      -- stays set aside.
      stopped = tracker:stop()
      tracker:start(name, Raid.RAID, name)
      return "aside", stopped
    elseif aside and (isNightAside or ns.SetAside.isWaiting(aside)) then
      stopped = tracker:stopAside()
    elseif aside then
      return "busy"
    end
    tracker:putAside(ns.SetAside.RAID)
    tracker:start(name, Raid.RAID, name)
    return "aside", stopped
  elseif session.state == "paused" and session.autoPaused then
    if resumesIn(session, name, now, nextReset) then
      tracker:resume()
      return "resumed"
    end
    local stopped = tracker:stop()
    tracker:start(name, Raid.RAID, name)
    return "restarted", stopped
  end
  return nil
end

ns.Raid = Raid
