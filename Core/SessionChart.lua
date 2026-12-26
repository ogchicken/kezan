-- Session core (ADR 0003): the session chart, a current session's net GPH
-- over its active time, for the Session section and the GPH frame's Live
-- layout. Internal to the session core; only the tracker calls it.
--
-- A point of the chart is the session's net gold over the 10 minutes of
-- active time before it, per hour: the recent rate (Core/Timeline.lua), but
-- with Reals counted and costs taken off, so that it can be read against
-- your usual here, which is a net GPH (Core/Compare.lua). Once a twelfth of
-- the chart's time is more than 10 minutes, from 2 hours on, a point is that
-- twelfth: over a long session every single drop would be a tooth of its
-- own, and what the player looks for is how the hours went.
--
-- What it is drawn from is kept on the current session, so that it survives
-- a reload, and never in the history (see Core/StoredSession.lua):
-- session.chart = {
--   since = <s>,  -- the active time the chart began at
--   step = <s>,   -- the active time one slice spans
--   slices = { [i] = {       -- active seconds i * step to (i + 1) * step
--     coin = <copper>,       -- raw gold received in it
--     paid = <copper>,       -- spending
--     reals = <n>,           -- Reals gained less spent
--     items = { [itemLink] = <n> },  -- units looted
--     used = { [itemLink] = <n> },   -- consumables used, those bought
--                                    -- during the session left out
--   } },
-- }
-- A slice is a minute to begin with. When a session outgrows MAX_SLICES of
-- them, each two become one twice as long, so that the saved size and the
-- points to draw stay bounded however long it runs.
--
-- As in the recent rate, items are kept by link and quantity and valued
-- when the chart is read, at the values the session gives them then, and an
-- opened item leaves the newest slice that holds a unit of it.

local _, ns = ...

local SessionChart = {}

SessionChart.FIRST_STEP = 60
SessionChart.MAX_SLICES = 120

-- The active time a point looks back over, and the share of the chart's time
-- it is when that is more, in whole minutes. With slices that don't divide
-- it, it is as many whole ones as cover it.
SessionChart.WINDOW_SECONDS = 600
SessionChart.WINDOW_SHARE = 1 / 12

-- The first point comes after this much active time: a rate over less says
-- little, and one lucky drop would make it huge.
SessionChart.MIN_SECONDS = 180

-- The chart's top is at most this many times the highest of its middle
-- point, its last point and your usual here, so that ten minutes with one
-- great drop in them don't press the rest flat.
SessionChart.MAX_TOP = 4

-- The least quality of an item the chart marks (Enum.ItemQuality): uncommon.
SessionChart.MARKED_QUALITY = 2

-- The most items it marks: over hours of farming a dot for each would hide
-- the line and say nothing.
SessionChart.MOST_MARKS = 8

-- Begins the session's chart if it has none, at the active time it had at
-- its last pause or reload, as Timeline.ensure does and for the same reason.
function SessionChart.ensure(session)
  if not session.chart then
    session.chart = { since = session.accumulatedSeconds or 0, step = SessionChart.FIRST_STEP, slices = {} }
  end
  return session.chart
end

local function newSlice()
  return { coin = 0, paid = 0, reals = 0, items = {}, used = {} }
end

local function addCounts(into, from)
  for link, quantity in pairs(from) do
    into[link] = (into[link] or 0) + quantity
  end
end

-- Makes each two slices one, twice as long.
local function fold(chart)
  local folded = {}
  for index, slice in pairs(chart.slices) do
    local place = math.floor(index / 2)
    local into = folded[place]
    if not into then
      into = newSlice()
      folded[place] = into
    end
    into.coin = into.coin + slice.coin
    into.paid = into.paid + slice.paid
    into.reals = into.reals + slice.reals
    addCounts(into.items, slice.items)
    addCounts(into.used, slice.used)
  end
  chart.slices, chart.step = folded, chart.step * 2
end

-- The slice of active time `seconds`, made if need be.
local function sliceAt(session, seconds)
  local chart = SessionChart.ensure(session)
  while math.floor(seconds / chart.step) >= SessionChart.MAX_SLICES do
    fold(chart)
  end
  local index = math.floor(seconds / chart.step)
  local slice = chart.slices[index]
  if not slice then
    slice = newSlice()
    chart.slices[index] = slice
  end
  return slice
end

-- Raw gold: `copper` received at active time `seconds`.
function SessionChart.addCoin(session, seconds, copper)
  local slice = sliceAt(session, seconds)
  slice.coin = slice.coin + copper
end

-- A drop: `quantity` units of the item the session holds under `link`.
function SessionChart.addItem(session, seconds, link, quantity)
  local items = sliceAt(session, seconds).items
  items[link] = (items[link] or 0) + quantity
end

-- An opened item: one unit of the item the session held under `link` has
-- left it (Items.remove).
function SessionChart.removeItem(session, link)
  local newest
  for index, slice in pairs(session.chart and session.chart.slices or {}) do
    if (slice.items[link] or 0) > 0 and (newest == nil or index > newest) then
      newest = index
    end
  end
  if newest then
    local items = session.chart.slices[newest].items
    items[link] = items[link] > 1 and items[link] - 1 or nil
  end
end

-- Spending: `copper` paid at active time `seconds`.
function SessionChart.addSpending(session, seconds, copper)
  local slice = sliceAt(session, seconds)
  slice.paid = slice.paid + copper
end

-- Spending taken back: `copper` of what was paid from active time `seconds`
-- on, as a purchase left out may have been made in several goes. No slice
-- is left with less than nothing paid.
function SessionChart.takeSpending(session, seconds, copper)
  local chart = SessionChart.ensure(session)
  local last = 0
  for index in pairs(chart.slices) do
    last = math.max(last, index)
  end
  for index = math.floor(seconds / chart.step), last do
    local slice = chart.slices[index]
    if slice then
      local taken = math.min(copper, slice.paid)
      slice.paid, copper = slice.paid - taken, copper - taken
    end
  end
end

-- Consumables used: `quantity` units of the item session.consumed holds
-- under `link`, those whose cost is already spending left out.
function SessionChart.addUsed(session, seconds, link, quantity)
  if quantity > 0 then
    local used = sliceAt(session, seconds).used
    used[link] = (used[link] or 0) + quantity
  end
end

-- Reals: `change` gained, or spent when negative.
function SessionChart.addReals(session, seconds, change)
  local slice = sliceAt(session, seconds)
  slice.reals = slice.reals + change
end

local function valueOf(counts, entries)
  local value = 0
  for link, quantity in pairs(counts) do
    local entry = entries and entries[link]
    value = value + quantity * (entry and entry.itemValue or 0)
  end
  return value
end

-- The item of a slice worth a mark: of the highest quality from
-- MARKED_QUALITY up, then the most valuable, then by link; nil when none is.
local function markOf(slice, session, qualityOf)
  local best
  for link, quantity in pairs(slice.items) do
    local quality = qualityOf(link)
    if quality and quality >= SessionChart.MARKED_QUALITY then
      local entry = session.items and session.items[link]
      local mark = { link = link, quantity = quantity, quality = quality,
        value = quantity * (entry and entry.itemValue or 0) }
      if not best or mark.quality > best.quality
        or (mark.quality == best.quality and (mark.value > best.value
          or (mark.value == best.value and mark.link < best.link))) then
        best = mark
      end
    end
  end
  return best
end

-- The net GPH of the line at active time `at`, between the points beside it.
function SessionChart.gphAt(points, at)
  local before = points[1]
  for _, point in ipairs(points) do
    if point.at >= at then
      if point.at == before.at then
        return point.gph
      end
      return before.gph + (point.gph - before.gph) * (at - before.at) / (point.at - before.at)
    end
    before = point
  end
  return before.gph
end

local function windowOf(span)
  return math.max(SessionChart.WINDOW_SECONDS, math.floor(span * SessionChart.WINDOW_SHARE / 60 + 0.5) * 60)
end

-- The chart of a session at active time `seconds`: { from, to, window,
-- points, marks }, from and to the active time it spans, and window how much
-- of it a point looks back over; points, { at, gph }, in
-- order, one at the end of each slice and one now, after one at `from` that
-- holds the first's rate, as that is the average since; marks, { at, gph,
-- link, quantity, quality, value }, in order, the best item of each slice
-- that has one worth a mark (markOf), on the line at the slice's end. Nil
-- for a session with no chart, and before MIN_SECONDS of it.
-- qualityOf(link): the item's quality, nil when unknown.
function SessionChart.read(session, seconds, qualityOf)
  local chart = session.chart
  if not chart or seconds - chart.since < SessionChart.MIN_SECONDS then
    return nil
  end
  local step, since = chart.step, chart.since
  local first, last = math.floor(since / step), math.floor(seconds / step)
  local window = windowOf(seconds - since)
  local across = math.ceil(window / step)
  local realValue = ns.Currency.valueEach(session)
  local net, points, marks = {}, {}, {}
  local sum = 0
  for index = first, last do
    local slice = chart.slices[index]
    net[index] = slice and slice.coin - slice.paid + slice.reals * realValue
      + valueOf(slice.items, session.items) - valueOf(slice.used, session.consumed) or 0
    sum = sum + net[index] - (net[index - across] or 0)
    local at = math.min((index + 1) * step, seconds)
    if slice then
      local mark = markOf(slice, session, qualityOf)
      if mark then
        mark.at = at
        table.insert(marks, mark)
      end
    end
    if at - since >= SessionChart.MIN_SECONDS then
      local span = at - math.max(since, (index - across + 1) * step)
      -- At the very second a slice begins, its point is the one before's,
      -- with what has come in that second.
      local place = #points > 0 and points[#points].at == at and #points or #points + 1
      points[place] = { at = at, gph = ns.Money.perHour(sum, span) }
    end
  end
  table.insert(points, 1, { at = since, gph = points[1].gph })
  for _, mark in ipairs(marks) do
    mark.gph = SessionChart.gphAt(points, mark.at)
  end
  return { from = since, to = seconds, window = window, points = points, marks = marks }
end

-- The net GPH at the top of the chart, 1 copper or more, and whether a
-- point lies above it (see MAX_TOP). usual: your usual here, nil when there
-- is none to compare with. The chart's foot is 0: a loss lies on it.
function SessionChart.top(chart, usual)
  local rates = {}
  for index, point in ipairs(chart.points) do
    rates[index] = point.gph
  end
  local current = rates[#rates]
  table.sort(rates)
  local highest = math.max(rates[#rates], usual or 0, 1)
  local steady = math.max(rates[math.ceil(#rates / 2)], current, usual or 0)
  if steady > 0 and highest > steady * SessionChart.MAX_TOP then
    return steady * SessionChart.MAX_TOP, true
  end
  return highest, false
end

-- The line as it is drawn: `points` with each rate brought to between 0 and
-- `top`, so that what lies along it, its shading, is worked out from the same
-- line the eye sees and not from peaks and losses that aren't on it.
function SessionChart.drawn(points, top)
  local drawn = {}
  for index, point in ipairs(points) do
    drawn[index] = { at = point.at, gph = math.max(0, math.min(top, point.gph)) }
  end
  return drawn
end

local function isMoreNotable(a, b)
  if a.quality ~= b.quality then
    return a.quality > b.quality
  end
  return a.value > b.value
end

-- The notable ones of the marks, in order: all of up to MOST_MARKS, and of
-- more the best that many, by quality and then by value. One no better than
-- the best left out goes with it, so that among many alike none is singled
-- out for having come first.
function SessionChart.notable(marks)
  if #marks <= SessionChart.MOST_MARKS then
    return marks
  end
  local ranked = {}
  for index, mark in ipairs(marks) do
    ranked[index] = mark
  end
  table.sort(ranked, isMoreNotable)
  local bestLeftOut = ranked[SessionChart.MOST_MARKS + 1]
  local kept = {}
  for _, mark in ipairs(marks) do
    if isMoreNotable(mark, bestLeftOut) then
      table.insert(kept, mark)
    end
  end
  return kept
end

-- The marks at least `apart` seconds from each other, in order: of two
-- closer, the one of higher quality, then of higher value, then the earlier.
function SessionChart.spaced(marks, apart)
  local kept = {}
  for _, mark in ipairs(marks) do
    local before = kept[#kept]
    if not before or mark.at - before.at >= apart then
      table.insert(kept, mark)
    elseif isMoreNotable(mark, before) then
      kept[#kept] = mark
    end
  end
  return kept
end

ns.SessionChart = SessionChart
