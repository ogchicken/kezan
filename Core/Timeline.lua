-- The recent rate (#54): a light timeline of a running session's income,
-- per minute of active time, and the GPH it gives over the last 10
-- minutes of active time. Internal to the session core; only the tracker
-- calls it.
--
-- The timeline is kept on the current session, so that it survives a
-- reload, and is never stored in the history (see Core/StoredSession.lua):
-- session.timeline = {
--   since = <s>,  -- the active time the timeline began at
--   minutes = {
--     [minute] = {         -- the minute of active time, from 0
--       coin = <copper>,   -- raw gold received in it
--       items = { [itemLink] = <quantity> },  -- drops received in it
--       reals = <n or nil>,  -- Reals gained in it, less those spent; nil
--                            -- for none, or before they were kept here
--     },
--   },
-- }
--
-- Minutes are counted in active time, so paused time and time logged out
-- never fall in the window. Drops are kept by link and quantity, not
-- value: they are valued when the rate is read, at the item value the
-- session gives the item then, so that an item whose info or price
-- arrives late counts at its value once known. Minutes that have left the
-- window are dropped as income arrives.

local _, ns = ...

local Timeline = {}

-- The recent rate's window: the last 10 minutes of active time.
Timeline.WINDOW_SECONDS = 600

local SECONDS_PER_MINUTE = 60

-- The session's timeline, begun now if it has none. A session from before
-- the recent rate has none: its timeline begins at the active time the
-- session had at its last pause or reload (accumulatedSeconds). The
-- tracker begins it as the game loads, once the last run is added, when
-- that is its active time now; it is never later, so the window only ever
-- counts time whose income the timeline holds.
function Timeline.ensure(session)
  if not session.timeline then
    session.timeline = { since = session.accumulatedSeconds or 0, minutes = {} }
  end
  return session.timeline
end

-- The first minute in the window at active time `seconds`.
local function firstMinute(seconds)
  return math.floor(math.max(0, seconds - Timeline.WINDOW_SECONDS) / SECONDS_PER_MINUTE)
end

-- The bucket of the minute of active time `seconds`, made if need be.
-- Drops the minutes that have left the window.
local function bucketAt(session, seconds)
  local minutes = Timeline.ensure(session).minutes
  local first = firstMinute(seconds)
  for minute in pairs(minutes) do
    if minute < first then
      minutes[minute] = nil
    end
  end
  local minute = math.floor(seconds / SECONDS_PER_MINUTE)
  local bucket = minutes[minute]
  if not bucket then
    bucket = { coin = 0, items = {} }
    minutes[minute] = bucket
  end
  return bucket
end

-- Raw gold: `copper` received at active time `seconds`.
function Timeline.addCoin(session, seconds, copper)
  local bucket = bucketAt(session, seconds)
  bucket.coin = bucket.coin + copper
end

-- A drop: `quantity` units of the item the session holds under `link`
-- (see Items.add), received at active time `seconds`.
function Timeline.addItem(session, seconds, link, quantity)
  local items = bucketAt(session, seconds).items
  items[link] = (items[link] or 0) + quantity
end

-- Reals: `change` gained at active time `seconds`, or spent when negative.
function Timeline.addReals(session, seconds, change)
  local bucket = bucketAt(session, seconds)
  bucket.reals = (bucket.reals or 0) + change
end

-- An opened item: one unit of the item the session held under `link` has
-- left it (see Items.remove). The unit leaves the newest minute that holds
-- one, if any minute in the window does; an older one was never in the
-- window.
function Timeline.removeItem(session, link)
  local newest
  for minute, bucket in pairs(session.timeline and session.timeline.minutes or {}) do
    if (bucket.items[link] or 0) > 0 and (newest == nil or minute > newest) then
      newest = minute
    end
  end
  if newest then
    local items = session.timeline.minutes[newest].items
    items[link] = items[link] > 1 and items[link] - 1 or nil
  end
end

-- The session's income over the window at active time `seconds`, and the
-- active time the window spans, in seconds: from the start of the first
-- minute in it, or from where the timeline began if later, to `seconds`.
-- So the window is 10 minutes and up to a minute more, all of whose
-- income it holds. Drops are valued at their item value in session.items
-- now; an item no longer there (opened) is worth 0. Reals count at what
-- the session values one at now, as in its total. 0 and 0 for a session
-- with no timeline, such as no session at all.
function Timeline.recent(session, seconds)
  local timeline = session.timeline
  if not timeline then
    return 0, 0
  end
  local first = firstMinute(seconds)
  local income, realValue = 0, ns.Currency.valueEach(session)
  for minute, bucket in pairs(timeline.minutes) do
    if minute >= first then
      income = income + bucket.coin + (bucket.reals or 0) * realValue
      for link, quantity in pairs(bucket.items) do
        local entry = session.items and session.items[link]
        income = income + quantity * (entry and entry.itemValue or 0)
      end
    end
  end
  local windowStart = math.max(timeline.since, first * SECONDS_PER_MINUTE)
  return income, math.max(0, seconds - windowStart)
end

ns.Timeline = Timeline
