-- Session core (ADR 0003): Reals in a session's value (#77). The tracker,
-- the stored sessions, re-pricing and the copied text call it; the
-- in-game layer reads only its constants, hasReals and its text.
--
-- Tarnished Undermine Reals are Forever currency 3469, looted from
-- dungeon bosses. The game gives no loot line for them, so the session
-- counts the change of the character's quantity instead, read through the
-- tracker's currencies port: the first read of a run is its baseline, and
-- each read after it adds the change since the last. Reads while the
-- session is paused are not counted, and a new run (a resume, or a new
-- run after a reload) reads a new baseline, so a change while paused never
-- counts. The tracker reads once more as a run ends, at pause and as the
-- game unloads, so that a change within the run is not lost. A fall,
-- Reals spent, lowers the net: a crate bought with the session's Reals
-- and opened counts its contents as loot instead, so nothing is counted
-- twice. A rise within BOSS_SECONDS after a boss kill
-- is that boss's.
--
-- A Real is worth the value the player fixed (/kz real), else the
-- player's own crate rate: what the crates Pix Xizzix sells for
-- CRATE_PRICE Reals gave when opened in a session, per Real. With
-- neither, Reals are counted but worth 0, and their value is unknown.
--
-- Saved shapes:
--   session.currencies = { [currencyID] = { net = <n>, earned = <n>,
--     byEncounter = { [encounterID] = { name, n } },
--     seen = <the quantity last read>, run = <the runStartedAt it was read in>,
--     value = <copper per Real, as last refreshed, or nil when unknown>,
--     cratesOpened = <crates whose contents counted> } }
--   session.lastBossKill = { encounterID, name, at }
--   stored.currencies = { [currencyID] = { net, earned, byEncounter } },
--     kept only when the session gained or spent any; and the figures
--     reals, realsEarned, realsPerHour, realsValue and realValue;
--     stopRealsValue, the realsValue it had at stop, kept from its first
--     re-pricing on (Core/Repricing.lua) for today's prices.
--   KezanDB.realRate = { crates = <n>, value = <copper> }: the crate rate.
--   KezanDB.realPrice = <copper>: the value of a Real the player fixed.
-- Every field is optional, made when first needed: a session or a saved
-- state from before Reals were counted reads as having none.

local _, ns = ...

local Currency = {}

-- Tarnished Undermine Reals' currency ID.
Currency.REALS = 3469

-- The currencies the tracker reads.
Currency.WATCHED = { Currency.REALS }

-- What one Damaged Undermine Supply Crate costs at Pix Xizzix, in Reals.
Currency.CRATE_PRICE = 5

-- The item IDs of the crates Pix Xizzix sells (Wowhead, 11 Dec 2026).
local CRATES = { [226405] = true, [236414] = true, [272151] = true, [293714] = true }

-- How long after a boss kill a rise is that boss's, in seconds.
Currency.BOSS_SECONDS = 120

-- How a Real's value was found: fixed by the player, or the crate rate.
Currency.FIXED = "fixed"
Currency.CRATES = "crates"

local function isWholeNumber(value)
  return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- Whether a value is a value of a Real the player can fix: whole copper,
-- 0 or more.
function Currency.isPrice(copper)
  return isWholeNumber(copper)
end

-- The session's entry for a currency, made when first needed.
local function entryOf(session, currencyID)
  session.currencies = session.currencies or {}
  local entry = session.currencies[currencyID]
  if not entry then
    entry = { net = 0, earned = 0 }
    session.currencies[currencyID] = entry
  end
  return entry
end

local function realsOf(session)
  return session.currencies and session.currencies[Currency.REALS]
end

-- Credits a rise of `change` to the boss killed within BOSS_SECONDS
-- before `now`, if any whose encounter is known: by its ID, else as one
-- that already gave some under its name (Runs.isSameBoss).
local function creditBoss(session, entry, change, now)
  local kill = session.lastBossKill
  if not kill or now < kill.at or now - kill.at > Currency.BOSS_SECONDS then
    return
  end
  local encounterID = kill.encounterID
  if encounterID == nil then
    for id, boss in pairs(entry.byEncounter or {}) do
      if ns.Runs.isSameBoss({ encounterID = id, name = boss.name }, nil, kill.name) then
        encounterID = id
      end
    end
    if encounterID == nil then
      return
    end
  end
  entry.byEncounter = entry.byEncounter or {}
  local boss = entry.byEncounter[encounterID]
  if not boss then
    boss = { name = kill.name, n = 0 }
    entry.byEncounter[encounterID] = boss
  end
  boss.n = boss.n + change
end

-- A read of the character's quantity of a currency while the session
-- runs. The first read of a run is its baseline; each later one counts the
-- change since the last into net, and a rise into earned and, after a boss
-- kill, into that boss's. A quantity that is not a whole number, as when
-- the game could not tell it, is ignored and keeps the last one read.
-- With `risesOnly`, a fall is ignored too, for a read the game may answer
-- wrongly, as while it unloads. Returns the change counted, 0 for none.
function Currency.read(session, currencyID, quantity, now, risesOnly)
  if not isWholeNumber(quantity) then
    return 0
  end
  local entry = entryOf(session, currencyID)
  if entry.seen == nil or entry.run ~= session.runStartedAt then
    entry.seen, entry.run = quantity, session.runStartedAt
    return 0
  end
  local change = quantity - entry.seen
  if change == 0 or (risesOnly and change < 0) then
    return 0
  end
  entry.seen = quantity
  entry.net = entry.net + change
  if change > 0 then
    entry.earned = entry.earned + change
    creditBoss(session, entry, change, now)
  end
  return change
end

-- The session's run, which started at `before`, has another start now, as the
-- clock was changed (Tracker:now): what was read in it still is.
function Currency.runMoved(session, before)
  for _, entry in pairs(session.currencies or {}) do
    if entry.run == before then
      entry.run = session.runStartedAt
    end
  end
end

-- The session is set aside: its next read is a baseline, even one in the
-- same second, so that what the character's other session gains or spends
-- meanwhile is never its own.
function Currency.endRun(session)
  for _, entry in pairs(session.currencies or {}) do
    entry.seen, entry.run = nil, nil
  end
end

-- A boss was killed at `now` (ENCOUNTER_END with success): the rises of
-- the next BOSS_SECONDS are its.
function Currency.bossKilled(session, encounterID, name, now)
  session.lastBossKill = { encounterID = encounterID, name = name, at = now }
end

-- Whether the item with this item ID is a crate bought with Reals.
function Currency.isCrate(itemID)
  return CRATES[itemID] == true
end

-- A crate opened while the session runs that the session didn't loot:
-- true, and one crate taken, when the session's Reals spent so far paid
-- for a crate whose contents haven't counted yet. Its contents then count
-- as loot, as the Reals it cost were taken off the net. False for any
-- other item, or when the crate was bought before the session or while
-- it was paused.
function Currency.takeCrate(session, itemID)
  local entry = realsOf(session)
  if not Currency.isCrate(itemID) or not entry then
    return false
  end
  local bought = math.floor((entry.earned - entry.net) / Currency.CRATE_PRICE)
  local opened = entry.cratesOpened or 0
  if bought <= opened then
    return false
  end
  entry.cratesOpened = opened + 1
  return true
end

-- A loot window opened from the item with this item ID, while a session
-- runs: a crate's window, to learn the crate rate from, or nil for any
-- other item. Kept by the tracker, not saved: a reload closes it.
function Currency.crateWindow(itemID)
  if Currency.isCrate(itemID) then
    return { value = 0 }
  end
  return nil
end

-- Adds a line's value, in copper, to a crate's window. doubt: why its price
-- should be checked, nil when it needn't be (Core/PriceDoubt.lua).
function Currency.addCrateLoot(window, copper, doubt)
  window.value = window.value + copper
  window.isDoubtful = window.isDoubtful or doubt ~= nil
end

-- A crate's window closed: what it gave goes into the crate rate, kept in
-- `saved` (KezanDB). A window that gave nothing of value, as when its
-- lines couldn't be read, teaches nothing, nor does one with a price to check:
-- the rate is a sum that one absurd listing would spoil for good.
function Currency.learnCrate(saved, window)
  if window.value <= 0 or window.isDoubtful then
    return
  end
  local rate = saved.realRate or { crates = 0, value = 0 }
  rate.crates = rate.crates + 1
  rate.value = rate.value + window.value
  saved.realRate = rate
end

-- The value of a Real, in whole copper, and how it was found: the one the
-- player fixed ("fixed"), else the crate rate ("crates": what the crates
-- gave, per Real they cost, rounded to the copper), then the crates the
-- rate comes from. Nil when there is neither.
function Currency.realValue(saved)
  local rate = saved.realRate
  local crates = rate and rate.crates or 0
  if saved.realPrice ~= nil then
    return saved.realPrice, Currency.FIXED, crates
  elseif crates > 0 then
    return math.floor(rate.value / (crates * Currency.CRATE_PRICE) + 0.5), Currency.CRATES, crates
  end
  return nil, nil, crates
end

-- Gives the session's Reals the value of a Real now (nil when unknown),
-- as items take their item values at refresh.
function Currency.refresh(session, realValue)
  local entry = realsOf(session)
  if entry then
    entry.value = realValue
  end
end

-- The value of a session's Reals: net Reals times the value of a Real, 0
-- when it has none or their value is unknown. In the session's total.
function Currency.value(session)
  local entry = realsOf(session)
  if not entry then
    return 0
  end
  return entry.net * (entry.value or 0)
end

-- What one of a session's Reals is worth: 0 when it has none or their value
-- is unknown.
function Currency.valueEach(session)
  local entry = realsOf(session)
  return entry and entry.value or 0
end

-- Whether a session's entry for a currency counted any: gained or spent.
local function isActive(entry)
  return entry ~= nil and (entry.earned > 0 or entry.net ~= 0)
end

-- Adds the Reals figures of a session with `seconds` of active time to
-- its figures, when it has gained or spent any: reals (net), realsEarned,
-- realsPerHour (earned per hour of active time, whole Reals), realsValue
-- (Currency.value) and realValue, the value of a Real they were given (nil
-- when unknown). A session with none gets none, so its figures are what
-- they were before Reals were counted.
function Currency.addFigures(figures, session, seconds)
  local entry = realsOf(session)
  if isActive(entry) then
    figures.reals = entry.net
    figures.realsEarned = entry.earned
    figures.realsPerHour = ns.Money.perHour(entry.earned, seconds)
    figures.realsValue = Currency.value(session)
    figures.realValue = entry.value
  end
  return figures
end

-- Whether a session, by its figures or detail, gained or spent any
-- Reals. A session stored before Reals were counted has none.
function Currency.hasReals(figures)
  return (figures.realsEarned or 0) > 0 or (figures.reals or 0) ~= 0
end

local function copyEncounters(byEncounter)
  if not byEncounter then
    return nil
  end
  local copy = {}
  for encounterID, boss in pairs(byEncounter) do
    copy[encounterID] = { name = boss.name, n = boss.n }
  end
  return copy
end

-- What the history keeps of a session's currencies: each it gained or
-- spent any of, with its net, earned and bosses, nothing more.
function Currency.store(stored, session)
  for currencyID, entry in pairs(session.currencies or {}) do
    if isActive(entry) then
      stored.currencies = stored.currencies or {}
      stored.currencies[currencyID] = {
        net = entry.net, earned = entry.earned, byEncounter = copyEncounters(entry.byEncounter),
      }
    end
  end
end

-- Values a stored session's Reals again at `realValue`, as re-pricing does
-- its items. With realValue nil, unknown, they keep the value they had,
-- as an item that has not loaded does. A session with no Reals, as one
-- stored before they were counted, is left as it is.
function Currency.revalue(stored, realValue)
  local entry = realsOf(stored)
  if entry and realValue ~= nil then
    stored.realValue = realValue
    stored.realsValue = entry.net * realValue
  end
end

-- A stored session's Reals at today's prices (Core/TodayValues.lua): their
-- value then and now. Then is their value at stop: stopRealsValue once
-- re-priced, else realsValue, still the one from stop; a session
-- re-priced before stopRealsValue was kept has only its re-priced
-- realsValue. Now is its net Reals at `realValue`, today's value of a Real;
-- with that unknown, or no Reals counted, they keep their value then.
function Currency.thenAndNow(stored, realValue)
  local thenValue = stored.stopRealsValue or stored.realsValue or 0
  local entry = realsOf(stored)
  if entry and realValue ~= nil then
    return thenValue, entry.net * realValue
  end
  return thenValue, thenValue
end

-- The Reals each boss gave, most first, equal ones by name: { name, reals }
-- each, name nil when unknown.
local function bossList(entry)
  local list = {}
  for _, boss in pairs(entry and entry.byEncounter or {}) do
    table.insert(list, { name = boss.name, reals = boss.n })
  end
  table.sort(list, function(a, b)
    if a.reals ~= b.reals then
      return a.reals > b.reals
    end
    return (a.name or "") < (b.name or "")
  end)
  return list
end

-- Adds a stored session's Reals to its session detail, when it has any:
-- the figures as kept and `realsByBoss` (see bossList), a new list. A
-- session with none, as one stored before Reals were counted, gets none.
function Currency.addToDetail(detail, stored)
  if stored.reals == nil then
    return
  end
  detail.reals = stored.reals
  detail.realsEarned = stored.realsEarned
  detail.realsPerHour = stored.realsPerHour
  detail.realsValue = stored.realsValue
  detail.realValue = stored.realValue
  detail.realsByBoss = bossList(realsOf(stored))
end

-- A session's Reals and their value, from its figures or detail: "13
-- (about 17g)", or "13 (value unknown)" when a Real has no value.
-- moneyText(copper) formats the value. "About", not the sign for it,
-- which the game's fonts lack.
function Currency.amountText(figures, moneyText)
  local value = "value unknown"
  if figures.realValue ~= nil then
    value = "about " .. moneyText(figures.realsValue)
  end
  return ("%d (%s)"):format(figures.reals, value)
end

-- A session's Reals as one line: "13 (about 17g) · 9 an hour", the Reals
-- earned per hour last (see Currency.amountText).
function Currency.text(figures, moneyText)
  return ("%s · %s an hour"):format(Currency.amountText(figures, moneyText),
    ns.Money.rateText(figures.realsPerHour, figures.realsEarned))
end

local COPPER_PER_GOLD = 10000
local COPPER_PER_SILVER = 100

-- Money in whole gold from 1 gold up, whole silver under it, as an
-- estimate reads: 17g for 17g 3s 50c.
local function roughText(copper)
  local size = math.abs(copper)
  if size >= COPPER_PER_GOLD then
    size = size - size % COPPER_PER_GOLD
  elseif size >= COPPER_PER_SILVER then
    size = size - size % COPPER_PER_SILVER
  end
  return ns.Money.text(copper < 0 and -size or size)
end

-- The copied session's Reals line, "Reals: 13 (about 17g) · 9 an hour", or
-- nil when the session has none.
function Currency.copyLine(detail)
  if not Currency.hasReals(detail) then
    return nil
  end
  return "Reals: " .. Currency.text(detail, roughText)
end

ns.Currency = Currency
