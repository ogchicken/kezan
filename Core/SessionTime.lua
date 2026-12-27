-- Session core (ADR 0003): drops across session time (#74). A session
-- keeps its kills, coin and drops per quarter hour of active time, and
-- each mob tally its kills and drops the same way, so that the history
-- can test "loot stops after long farming". Internal to the session
-- core; only the tracker, the history and Core/DropTables.lua call it.
--
-- A bucket is 15 minutes of active time: bucket i holds what came at
-- active seconds from (i - 1) * 900 to i * 900, i = floor(seconds / 900)
-- + 1. Paused time and time logged out are not active time, so they fall
-- in no bucket; a reload carries on in the bucket it left. Each session
-- and tally makes its buckets as needed, so a session from before has
-- none, and is kept in the history with them:
--   session.timeBucketsSince = <s>  -- the active time the buckets began
--     at: 0 for a session started with them, else its active time when
--     the game loaded with it (SessionTime.ensure); nil, read as 0, for a
--     session that has buckets from before it was kept
--   session.timeBuckets = { [i] = {
--     kills = <n>, coin = <copper>,
--     items = { [itemLink] = <n> },  -- units, by the link session.items
--                                    -- holds the item under
--     corpses = <n>,  -- corpses killed that gave at least one item
--   } }
--   tally.timeBuckets = { [i] = {    -- on each mob of session.mobs
--     kills = <n>,
--     drops = { [itemLink] = <n> },  -- corpses that gave each item
--     corpses = <n>,                 -- corpses that gave any item
--   } }
-- A session keeps at most MAX_BUCKETS buckets, 12 hours; whatever comes
-- later goes in the last. A mob tally keeps MAX_MOB_BUCKETS, the fifth
-- holding every quarter hour from 60 minutes on: the drill-down's bands
-- need no more, and the saved size stays small.
--
-- Corpses and drops count only a corpse's own loot (income source
-- "mobs", Core/Sources.lua): skinning a corpse or picking its pockets is
-- not a drop of it. Corpses are counted, not value, so that a price move
-- can't fake a decline. Drops are kept by link and quantity and valued
-- when read, at the session's item values, as the recent rate's are
-- (Core/Timeline.lua). An opened item leaves the newest session bucket
-- that holds a unit of it (SessionTime.removeItem); the corpse that gave
-- it still gave it, so the mob's buckets keep it.

local _, ns = ...

local SessionTime = {}

-- A bucket's span of active time, in seconds.
SessionTime.BUCKET_SECONDS = 900

SessionTime.MAX_BUCKETS = 48
SessionTime.MAX_MOB_BUCKETS = 5

-- The verdicts of the drill-down's test, and fewer kills than this in
-- either band compared is too few to tell.
SessionTime.MIN_KILLS = 50
SessionTime.TOO_FEW = "tooFew"
SessionTime.NO_CHANGE = "noChange"
SessionTime.FEWER_LATE = "fewerLate"
SessionTime.MORE_LATE = "moreLate"

-- |z| below this is no sign of a change.
local Z_THRESHOLD = 2
-- The fewest corpses with, or without, a drop either band must expect
-- for the z-test to be trusted; under it the exact test decides (see
-- SessionTime.test).
local MIN_EXPECTED = 5
-- The exact test's two-sided p under which it calls a change: that of
-- |z| = 2.
local P_THRESHOLD = 0.0455

-- log(n!), kept as it is worked out.
local logFactorials = { [0] = 0 }
local logFactorialsUpTo = 0

local function logFactorial(n)
  for k = logFactorialsUpTo + 1, n do
    logFactorials[k] = logFactorials[k - 1] + math.log(k)
  end
  if n > logFactorialsUpTo then
    logFactorialsUpTo = n
  end
  return logFactorials[n]
end

-- Fisher's exact test, two-sided, of `first` against `last`: the chance,
-- were drops as likely in both, of corpses with a drop split between them
-- no more likely than they are.
local function fisherP(first, last)
  local n1, total = first.kills, first.kills + last.kills
  local withDrop = first.corpses + last.corpses
  local base = logFactorial(withDrop) + logFactorial(total - withDrop) + logFactorial(n1)
    + logFactorial(total - n1) - logFactorial(total)
  local function logP(a)
    return base - logFactorial(a) - logFactorial(withDrop - a) - logFactorial(n1 - a)
      - logFactorial(total - withDrop - n1 + a)
  end
  local observed = logP(first.corpses)
  local p = 0
  for a = math.max(0, n1 - (total - withDrop)), math.min(n1, withDrop) do
    local logA = logP(a)
    if logA <= observed + 1e-7 then
      p = p + math.exp(logA)
    end
  end
  return math.min(1, p)
end

local VERDICT_TEXT = {
  [SessionTime.TOO_FEW] = "too few kills to tell",
  [SessionTime.NO_CHANGE] = "no sign of a change",
  [SessionTime.FEWER_LATE] = "fewer drops late in sessions",
  [SessionTime.MORE_LATE] = "more drops late in sessions",
}

-- Marks where a session's buckets begin, as Timeline.ensure does: at
-- its active time now, for a session that has no buckets and no mark,
-- such as one started before they were kept; 0 for a new session. The
-- tracker calls it at start and when the game loads.
function SessionTime.ensure(session)
  if session.timeBuckets == nil and session.timeBucketsSince == nil then
    session.timeBucketsSince = session.accumulatedSeconds or 0
  end
end

-- The active time a session's buckets began at, for the history: nil
-- when 0.
function SessionTime.since(session)
  local since = session.timeBucketsSince
  if since and since > 0 then
    return since
  end
  return nil
end

-- The bucket active time `seconds` falls in, at most `cap`.
function SessionTime.index(seconds, cap)
  return math.min(math.floor(math.max(0, seconds) / SessionTime.BUCKET_SECONDS) + 1,
    cap or SessionTime.MAX_BUCKETS)
end

local function sessionBucket(session, seconds)
  session.timeBuckets = session.timeBuckets or {}
  local index = SessionTime.index(seconds, SessionTime.MAX_BUCKETS)
  local bucket = session.timeBuckets[index]
  if not bucket then
    bucket = { kills = 0, coin = 0, items = {}, corpses = 0 }
    session.timeBuckets[index] = bucket
  end
  return bucket
end

local function mobBucket(tally, seconds)
  tally.timeBuckets = tally.timeBuckets or {}
  local index = SessionTime.index(seconds, SessionTime.MAX_MOB_BUCKETS)
  local bucket = tally.timeBuckets[index]
  if not bucket then
    bucket = { kills = 0, drops = {}, corpses = 0 }
    tally.timeBuckets[index] = bucket
  end
  return bucket
end

-- A kill of the mob whose tally is `tally`, at active time `seconds`.
function SessionTime.addKill(session, tally, seconds)
  local bucket = sessionBucket(session, seconds)
  bucket.kills = bucket.kills + 1
  if tally then
    local own = mobBucket(tally, seconds)
    own.kills = own.kills + 1
  end
end

-- Raw gold: `copper` received at active time `seconds`.
function SessionTime.addCoin(session, seconds, copper)
  local bucket = sessionBucket(session, seconds)
  bucket.coin = bucket.coin + copper
end

-- A drop: `quantity` units of the item the session holds under `link`,
-- received at active time `seconds`.
function SessionTime.addItem(session, seconds, link, quantity)
  local items = sessionBucket(session, seconds).items
  items[link] = (items[link] or 0) + quantity
end

-- A corpse of the mob whose tally is `tally` gave the item held under
-- `link`, at active time `seconds`: newDrop when it is the first time
-- that corpse gave that item, newCorpse when it is the first item that
-- corpse gave.
function SessionTime.addCorpseDrop(session, tally, seconds, link, newDrop, newCorpse)
  if not newDrop and not newCorpse then
    return
  end
  local own = mobBucket(tally, seconds)
  if newDrop then
    own.drops[link] = (own.drops[link] or 0) + 1
  end
  if newCorpse then
    own.corpses = own.corpses + 1
    local bucket = sessionBucket(session, seconds)
    bucket.corpses = bucket.corpses + 1
  end
end

-- An opened item: one unit of the item the session held under `link` has
-- left it (Items.remove). It leaves the newest bucket that holds one.
function SessionTime.removeItem(session, link)
  local newest
  for index, bucket in pairs(session.timeBuckets or {}) do
    if (bucket.items[link] or 0) > 0 and (newest == nil or index > newest) then
      newest = index
    end
  end
  if newest then
    local items = session.timeBuckets[newest].items
    items[link] = items[link] > 1 and items[link] - 1 or nil
  end
end

local function copyTable(source)
  local copy = {}
  for key, value in pairs(source) do
    copy[key] = type(value) == "table" and copyTable(value) or value
  end
  return copy
end

-- A copy of a session's or a tally's buckets, for the history; nil when
-- it has none.
function SessionTime.copy(buckets)
  return buckets and copyTable(buckets)
end

-- A span of minutes as read: "0–15 min", "60+ min" when it has no end.
local function minutesText(from, to)
  if not to then
    return ("%d+ min"):format(from)
  end
  return ("%d–%d min"):format(from, to)
end

-- The label of session bucket `index`: "0–15 min", "15–30 min"; the last
-- a session keeps, "705+ min".
function SessionTime.label(index)
  local from = (index - 1) * SessionTime.BUCKET_SECONDS / 60
  if index >= SessionTime.MAX_BUCKETS then
    return minutesText(from)
  end
  return minutesText(from, from + SessionTime.BUCKET_SECONDS / 60)
end

-- Corpses with any drop per 100 kills; nil with no kills.
local function per100(corpses, kills)
  if kills <= 0 then
    return nil
  end
  return math.min(corpses, kills) * 100 / kills
end

-- A rate per 100 kills as read: "62.5"; "—" with no kills.
function SessionTime.per100Text(rate)
  if not rate then
    return "—"
  end
  return ("%.1f"):format(rate)
end

-- A stored session's quarter hours, or the current session's as the
-- history would keep it (StoredSession.new), for its Over time tab: one
-- row per bucket from the one its buckets began in (timeBucketsSince) to
-- the one its active time ends in, empty ones included, each { index,
-- label, activeTime, kills, coin, value, gph, corpses, corpsesPer100 }:
-- activeTime the seconds of the bucket the buckets cover, 900 for a whole
-- quarter hour, less for the first when they began part way through it,
-- and for the last what the session's active time holds of it: less
-- than 900, or, for the last bucket a session keeps (MAX_BUCKETS), every
-- second from 705 minutes on, which can be far more. value is its coin
-- and its items at the session's item values (an item opened since
-- counts 0), gph that over the bucket's active time (nil under a minute of
-- it, Money.withoutEarlyRates), corpsesPer100 its
-- corpses with any drop per 100 kills (nil with no kills). Nil for a
-- session with no buckets, as one from before them.
function SessionTime.rows(stored)
  local buckets = stored.timeBuckets
  if not buckets then
    return nil
  end
  local activeTime = stored.activeTime or 0
  local since = math.min(stored.timeBucketsSince or 0, activeTime)
  local first = SessionTime.index(since, SessionTime.MAX_BUCKETS)
  local last = SessionTime.index(activeTime, SessionTime.MAX_BUCKETS)
  for index in pairs(buckets) do
    first, last = math.min(first, index), math.max(last, index)
  end
  local rows = {}
  for index = first, last do
    local bucket = buckets[index] or { kills = 0, coin = 0, items = {}, corpses = 0 }
    local start = math.max((index - 1) * SessionTime.BUCKET_SECONDS, since)
    local seconds
    if index == last then
      seconds = math.max(0, activeTime - start)
    else
      seconds = math.max(0, index * SessionTime.BUCKET_SECONDS - start)
    end
    local value = bucket.coin or 0
    for link, quantity in pairs(bucket.items or {}) do
      local entry = ns.Kills.heldEntry(stored.items or {}, link)
      value = value + quantity * (entry and entry.itemValue or 0)
    end
    local empty = (bucket.kills or 0) == 0 and value == 0 and next(bucket.items or {}) == nil
    -- A last bucket with no time in it, as when the session stopped on
    -- the quarter hour, is no row.
    if not (index == last and seconds == 0 and empty and index > first) then
      table.insert(rows, ns.Money.withoutEarlyRates({
        index = index,
        label = SessionTime.label(index),
        activeTime = seconds,
        kills = bucket.kills or 0,
        coin = bucket.coin or 0,
        value = value,
        gph = ns.Money.perHour(value, seconds),
        corpses = bucket.corpses or 0,
        corpsesPer100 = per100(bucket.corpses or 0, bucket.kills or 0),
      }))
    end
  end
  return rows
end

-- The drill-down's bands, by the mob buckets they gather: 0–15, 15–30,
-- 30–60 and 60+ minutes of a session.
local BANDS = {
  { from = 0, to = 15, first = 1, last = 1 },
  { from = 15, to = 30, first = 2, last = 2 },
  { from = 30, to = 60, first = 3, last = 4 },
  { from = 60, first = 5, last = SessionTime.MAX_MOB_BUCKETS },
}

local function bandOf(index)
  for place, band in ipairs(BANDS) do
    if index >= band.first and index <= band.last then
      return place
    end
  end
  return #BANDS
end

-- The test of `first` against `last`, each { kills, corpses }: the
-- verdict and z (nil when too few kills to tell). Too few when either has
-- under MIN_KILLS kills. A two-proportion z-test, |z| of Z_THRESHOLD or
-- more calling a change; when either band would expect under
-- MIN_EXPECTED corpses with a drop, or without one, at the rate of both
-- together, the z-test can't be trusted (4 of 50 against 0 of 50 gives
-- |z| over 2), so Fisher's exact test decides instead, at the p of
-- |z| = 2. A positive z means more corpses with a drop in `last`.
function SessionTime.test(first, last)
  if not first or not last or first.kills < SessionTime.MIN_KILLS or last.kills < SessionTime.MIN_KILLS then
    return SessionTime.TOO_FEW, nil
  end
  -- A band can hold a corpse whose kill fell in the band before: sessions
  -- kept before corpses went with their kills filed one when its chat
  -- line came. No band counts more corpses than kills.
  first = { kills = first.kills, corpses = math.min(first.corpses, first.kills) }
  last = { kills = last.kills, corpses = math.min(last.corpses, last.kills) }
  local p1, p2 = first.corpses / first.kills, last.corpses / last.kills
  local pooled = (first.corpses + last.corpses) / (first.kills + last.kills)
  local variance = pooled * (1 - pooled) * (1 / first.kills + 1 / last.kills)
  if variance <= 0 then
    return SessionTime.NO_CHANGE, 0
  end
  local z = (p2 - p1) / math.sqrt(variance)
  -- Both limits are compared in kills and corpses, whole numbers, since the
  -- shares are rounded: 50 kills at 45 corpses in 50 expect 5 without a
  -- drop, and 50 x (1 - 0.9) comes to just under.
  local kills, corpses = first.kills + last.kills, first.corpses + last.corpses
  local changed
  if math.min(first.kills, last.kills) * math.min(corpses, kills - corpses) < MIN_EXPECTED * kills then
    changed = fisherP(first, last) < P_THRESHOLD
  else
    local apart = last.corpses * first.kills - first.corpses * last.kills
    changed = apart * apart * kills
      >= Z_THRESHOLD * Z_THRESHOLD * corpses * (kills - corpses) * first.kills * last.kills
  end
  if not changed then
    return SessionTime.NO_CHANGE, z
  elseif z < 0 then
    return SessionTime.FEWER_LATE, z
  end
  return SessionTime.MORE_LATE, z
end

-- What the drill-down says of a verdict.
function SessionTime.verdictText(verdict)
  return VERDICT_TEXT[verdict]
end

-- The mob with this NPC ID over session time, across `sessions` as
-- Kills.withCurrent gives them, of `character` or of every one when nil:
-- { bands, verdict, z, compared }, bands four rows { label, kills,
-- corpses, per100 } for 0–15, 15–30, 30–60 and 60+ minutes of a session,
-- per100 its corpses with any drop per 100 kills (nil with no kills);
-- the verdict of the first band against the last band with at least
-- MIN_KILLS kills, else the last with any (see SessionTime.test), compared
-- the place of that band (nil when there is none), so that a short stint
-- past an hour doesn't hide what the earlier bands tell. Nil when no
-- session kept its kills over time, as before #74.
function SessionTime.mobBands(sessions, npcID, character)
  local bands = {}
  for place, band in ipairs(BANDS) do
    bands[place] = { label = minutesText(band.from, band.to), kills = 0, corpses = 0 }
  end
  local any = false
  for _, session in ipairs(sessions) do
    local tally = session.mobs and session.mobs[npcID]
    if tally and tally.timeBuckets and (character == nil or session.character == character) then
      for index, bucket in pairs(tally.timeBuckets) do
        local band = bands[bandOf(index)]
        band.kills = band.kills + (bucket.kills or 0)
        band.corpses = band.corpses + (bucket.corpses or 0)
        any = true
      end
    end
  end
  if not any then
    return nil
  end
  local compared
  for place = #bands, 2, -1 do
    if bands[place].kills >= SessionTime.MIN_KILLS then
      compared = place
      break
    end
  end
  for place = #bands, 2, -1 do
    if compared then
      break
    elseif bands[place].kills > 0 then
      compared = place
    end
  end
  for _, band in ipairs(bands) do
    band.per100 = per100(band.corpses, band.kills)
  end
  local verdict, z = SessionTime.test(bands[1], compared and bands[compared])
  return { bands = bands, verdict = verdict, z = z, compared = compared }
end

ns.SessionTime = SessionTime
