-- Stopped sessions: what the history keeps of each, its key, and what the
-- history list and the session detail show of it. Internal to the session
-- core; only the tracker calls it.
--
-- A stored session, one entry of KezanDB.history, is plain data frozen at
-- stop. Only the player changes it afterwards: its note, and its item
-- values and the figures that follow from them when the player re-prices
-- it (see Core/Repricing.lua):
-- {
--   character = "Name-Realm", startZone = <name or nil>,
--   id = <n>: which of the character's sessions it is (StoredSession.id),
--   startedAt = <s>, stoppedAt = <s>, activeTime = <s>,
--   rawGold = <copper>, lootedItemValue = <copper>, total = <copper>,
--   gph = <copper>, unreadableLines = <n>,
--   spent = <copper>, consumedValue = <copper>, net = <copper>,
--   netGph = <copper>, topDropValue = <copper>, gphWithoutTop = <copper>,
--   items = { [itemLink] = { quantity, itemValue, pricing, source, ageDays, rule,
--     rulePercent, slowSeller, belowVendor, buyingPrice, saleRate, soldPerDay,
--     doubt, noPrice } },
--   consumed = { [itemLink] = <as items, with fromPurchase> },
--   spending = { [category] = <copper> },
--   purchases = { { copper, itemID, at, run, leftOut } } or nil: its
--     largest purchases, one by one (see Core/Purchases.lua),
--   otherGold = { [category] = <copper> } or nil: what quests and trades
--     brought, in none of the figures (see Core/OtherGold.lua),
--   note = <text or nil>, repricedAt = <s or nil>,
--   stopValues = { [itemID] = { value, quantity, doubtful } } or nil: the looted
--     items' values at stop, doubtful true for one that was to be checked, kept from the first re-pricing on (see
--     Core/Repricing.lua); a session re-priced before they were kept
--     (milestone 3) has repricedAt and none, its values at stop unknown
--     (StoredSession.stopValuesKnown),
--   kills = <n>, killsPerHour = <n>, valuePerKill = <copper or nil>,
--   costsPerKill = <copper or nil>, netPerKill = <copper or nil>,
--   nodes = <n>, hiddenLootWindows = <n>,
--   mobs = { [npcID] = { kills, coin, items = { [itemLink] = <n> },
--     drops = { [itemLink] = <n> }, opened = { [itemLink] = <n> },
--     timeBuckets } },
--   timeBuckets = { [i] = { kills, coin, items, corpses } }: its quarter
--     hours of active time, and timeBucketsSince = <s or nil>, the active
--     time they began at when not 0 (see Core/SessionTime.lua),
--   objects = { [objectID] = { count, coin, items, drops, opened } },
--   sources = { [kind] = { coin, items = { [itemLink] = <n> } } }: income
--     by source (see Core/Sources.lua),
--   kind, instance, deaths, pulls: a raid night's (see Core/Raid.lua),
--   runs, runsFull: its dungeon runs, kept only when it has any (see
--     Core/Runs.lua),
--   currencies = { [currencyID] = { net, earned, byEncounter } }: its
--     Reals, and reals, realsEarned, realsPerHour, realsValue, realValue,
--     its Reals figures, kept only when it has any (see Core/Currency.lua),
--     and stopRealsValue, its realsValue at stop, kept from the first
--     re-pricing on (see Core/Repricing.lua),
--   doubtful = true or nil: its figures rest on a price to check (see
--     Core/PriceDoubt.lua),
-- }
--
-- Sessions stored before price detail (spec #34) have no source, ageDays
-- or rule on their items; those read as nil, as for a vendor value. Those
-- stored before sale rates (#52) have no slowSeller, saleRate or
-- soldPerDay, which read as nil, as for an item of unknown sales. Those
-- stored before an AH value gave way to a better vendor value have no
-- belowVendor and keep the AH value; those stored before prices were
-- checked have no doubt, no noPrice and no doubtful: nothing in them is
-- asked about.
-- Sessions stored before spending was counted (spec #37) have none of
-- spent, consumedValue, net, netGph, topDropValue, gphWithoutTop,
-- consumed and spending. Their detail works out the top drop and GPH
-- without it from their items, and gives nil for the rest, which can't be
-- known: no schema change. Sessions stored before notes and re-pricing
-- (spec #47) have neither; those read as nil, no note and never
-- re-priced. Those stored before kills were counted (#48) have no kill
-- figures, mobs or objects: their detail gives nil for the figures and
-- no mobs or nodes (see Core/Kills.lua). Sessions stored before raid nights
-- (#49) have no kind, deaths or pulls: ordinary sessions, their deaths
-- unknown; those stored before buying prices have no buyingPrice on
-- their consumables used. Those stored before realised rules (#75) have
-- no rulePercent, which reads as nil, as for any other rule or none.
-- Those stored before Reals were counted (#77), and those with none,
-- have no currencies and no Reals figures: their total is raw gold and
-- looted item value alone. Those re-priced before stopRealsValue was kept
-- have none: today's prices take their re-priced realsValue as then.
-- Those stored before the corpse counter (#73) have no drops on their
-- mobs and nodes: drop tables count their units instead (see
-- Core/DropTables.lua); and no sources: their detail has none. Those
-- stored before #74 have no costsPerKill or netPerKill, which read as nil
-- until the session is re-priced, and no timeBuckets, on the session or
-- its mobs: their detail has no Over time rows. Those stored before
-- other gold and dungeon runs were kept (#82), and those with none, have
-- no otherGold and no runs, and their detail none. Those started before
-- sessions had an id (#82) have none, and go by their start time.

local _, ns = ...

local StoredSession = {}

-- Which session of its character this is, current, set aside or stopped:
-- a number that no other session of the character has and that the
-- session keeps for good, higher for one started later. It is the time
-- the session was started, in seconds, or the next free number when the
-- one before was started the same second (Tracker:start), so that what
-- names a session by its start, as versions before the id did, finds it
-- all but always. A session, a detail or a row of the sessions port
-- (Tracker:sessionsThatLooted) without one goes by its start time.
function StoredSession.id(session)
  return session.id or session.startedAt
end

-- Keeps the id of the character's current session (nil for none) beside it
-- when its start time isn't it: version 0.5.0 stores a session it stops
-- without its id, and by its start alone it would pass for the one started
-- before it in the same second. In KezanDB.currentIds[character] =
-- { startedAt, id }, an optional table with nothing in it as a rule.
function StoredSession.keepCurrentId(saved, character, session)
  local ids = saved.currentIds or {}
  local isPlain = not session or StoredSession.id(session) == session.startedAt
  ids[character] = not isPlain and { startedAt = session.startedAt, id = session.id } or nil
  saved.currentIds = next(ids) ~= nil and ids or nil
end

-- Gives the sessions that 0.5.0 stopped their ids back, before anything
-- reads the history: each character's kept id whose session is no longer
-- current goes to the last one stored without an id that was started then.
-- There is none when 0.5.0 discarded it.
function StoredSession.restoreIds(saved)
  for character, kept in pairs(saved.currentIds or {}) do
    local current = saved.currentSessions[character]
    if not current or current.id ~= kept.id then
      for index = #saved.history, 1, -1 do
        local stored = saved.history[index]
        if stored.character == character and stored.id == nil and stored.startedAt == kept.startedAt then
          stored.id = kept.id
          break
        end
      end
    end
  end
  saved.currentIds = nil
  for character, session in pairs(saved.currentSessions) do
    StoredSession.keepCurrentId(saved, character, session)
  end
end

-- The stored session's items as a list, most valuable first. Each is
-- { link, quantity, value, fromPurchase }, with its item value, pricing
-- and price detail (Items.copyValue), value being quantity times item
-- value, less the units bought during the session for a consumable used;
-- fromPurchase and the price detail's fields are nil when the item has
-- none (see Core/Items.lua).
-- Items of equal value keep a fixed order, by link.
local function itemsByValue(items)
  local list = {}
  for link, entry in pairs(items or {}) do
    table.insert(list, ns.Items.copyValue(entry, {
      link = link,
      quantity = entry.quantity,
      value = ns.Items.valuedQuantity(entry) * entry.itemValue,
      fromPurchase = entry.fromPurchase,
    }))
  end
  table.sort(list, function(a, b)
    if a.value ~= b.value then
      return a.value > b.value
    end
    return a.link < b.link
  end)
  return list
end

local function copyItems(items)
  local copy = {}
  for link, entry in pairs(items or {}) do
    copy[link] = ns.Items.copyValue(entry, { quantity = entry.quantity, fromPurchase = entry.fromPurchase })
  end
  return copy
end

local function copySpending(spending)
  local copy = {}
  for category, copper in pairs(spending or {}) do
    copy[category] = copper
  end
  return copy
end

-- A stored session's spending as a list, { category, copper } each, most
-- first; equal amounts by category name.
local function spendingByAmount(spending)
  local list = {}
  for category, copper in pairs(spending or {}) do
    table.insert(list, { category = category, copper = copper })
  end
  table.sort(list, function(a, b)
    if a.copper ~= b.copper then
      return a.copper > b.copper
    end
    return a.category < b.category
  end)
  return list
end

-- What there is to say of the prices of a session's items, to its detail:
-- `doubtfulItems`, the items whose price should be checked, most valuable
-- first, when the session is doubtful (Core/PriceDoubt.lua), else nil, and
-- then no item in it is marked; and `withoutPrice`, how many of its items
-- the price source had no price for, though they can be sold on the AH, nil
-- for none, with `withPrice`, how many it had one for.
local function addPriceNotes(detail, stored)
  local doubtful, without, with = {}, 0, 0
  for _, item in ipairs(detail.items) do
    if not stored.doubtful then
      item.doubt = nil
    elseif item.doubt then
      table.insert(doubtful, item)
    end
    if item.noPrice then
      without = without + 1
    elseif item.pricing == "ah" or item.pricing == "stale" then
      with = with + 1
    end
  end
  detail.doubtfulItems = doubtful[1] and doubtful or nil
  if without > 0 then
    detail.withoutPrice, detail.withPrice = without, with
  end
end

-- A stored session's top drop, the GPH without it, and the top drop's
-- link, worked out from its items: a session stored before the top drop
-- was one unit's value kept that of all its units together. The figures
-- it kept, and no link, when its items are no longer there.
function StoredSession.topDrop(stored)
  if stored.topDropValue and next(stored.items or {}) == nil then
    return stored.topDropValue, stored.gphWithoutTop, nil
  end
  local top, link = ns.Items.topDrop(stored.items)
  return top, ns.Money.perHour(stored.total - top, stored.activeTime), link
end

-- What the history keeps of a session stopped at `now`, given its final
-- figures: every figure but `state`, and its note. Its items are copies,
-- so they no longer follow prices.
function StoredSession.new(session, figures, character, now)
  local stored = {
    character = character,
    startZone = session.startZone,
    id = session.id,
    startedAt = session.startedAt,
    stoppedAt = now,
    note = session.note,
    items = copyItems(session.items),
    consumed = copyItems(session.consumed),
    spending = copySpending(session.spending),
    purchases = ns.Purchases.copy(session.purchases),
    otherGold = ns.OtherGold.copy(session.otherGold),
  }
  ns.Kills.store(stored, session)
  stored.timeBuckets = ns.SessionTime.copy(session.timeBuckets)
  stored.timeBucketsSince = ns.SessionTime.since(session)
  stored.sources = ns.Sources.copy(session.sources)
  ns.Raid.copy(session, stored)
  stored.runs = ns.Runs.copy(session, figures.activeTime)
  stored.runsFull = session.runsFull
  ns.Currency.store(stored, session)
  for key, value in pairs(figures) do
    if key ~= "state" then
      stored[key] = value
    end
  end
  ns.PriceDoubt.mark(stored)
  return stored
end

-- A session with nothing in it that lasted less than this, in seconds of
-- active time, isn't kept in the history.
local MIN_KEPT_SECONDS = 60

-- Whether there is something to keep of a session as StoredSession.new gives
-- it: a minute of active time, or anything counted, seen or noted in it.
-- One started by mistake has none.
function StoredSession.isWorthKeeping(stored)
  if stored.activeTime >= MIN_KEPT_SECONDS or stored.note or stored.otherGold or stored.currencies
    or stored.purchases then
    return true
  end
  for _, count in ipairs({ stored.rawGold, stored.unreadableLines, stored.spent, stored.kills, stored.nodes,
    stored.hiddenLootWindows, stored.deaths or 0, stored.pulls and #stored.pulls or 0 }) do
    if count > 0 then
      return true
    end
  end
  return next(stored.items) ~= nil or next(stored.consumed) ~= nil
end

-- The key of a stored session: an opaque string, built from its
-- character, id and stop time, so that it names the same session whatever
-- is deleted around it. Only the
-- session core reads it; the in-game layer passes it back unparsed.
function StoredSession.key(stored)
  return ("%s|%s|%s"):format(stored.character, tostring(StoredSession.id(stored)),
    tostring(stored.stoppedAt))
end

-- Whether a stored session's looted item values at stop are known: its
-- `stopValues` once it was re-priced, else its item values, still the ones
-- from stop. One re-priced before `stopValues` were kept (milestone 3)
-- has neither: its item values are from its re-pricing. Today's prices,
-- the price history and estimated versus sold leave its values at stop
-- out rather than read its re-priced values as them.
function StoredSession.stopValuesKnown(stored)
  return stored.repricedAt == nil or stored.stopValues ~= nil
end

-- A history row: what the history list shows of a stored session, with
-- its key. startZone is nil when it wasn't known, net and netGph when the
-- session was stored before spending was counted, gph and netGph under a
-- minute of active time (Money.withoutEarlyRates), kind for an ordinary
-- session, note when it has none, doubtful when no price needs a check.
function StoredSession.historyRow(stored)
  return ns.Money.withoutEarlyRates({
    key = StoredSession.key(stored),
    character = stored.character,
    startZone = stored.startZone,
    startedAt = stored.startedAt,
    activeTime = stored.activeTime,
    total = stored.total,
    gph = stored.gph,
    net = stored.net,
    netGph = stored.netGph,
    kind = stored.kind,
    note = stored.note,
    doubtful = stored.doubtful,
  })
end

-- The link of the item a stored session earned most by, nil when it looted
-- none worth anything.
function StoredSession.topItem(stored)
  local first = itemsByValue(stored.items)[1]
  return first and first.value > 0 and first.link or nil
end

-- A copy of a stored session's values at stop, or nil when it has none.
local function copyStopValues(stopValues)
  if not stopValues then
    return nil
  end
  local copy = {}
  for itemID, entry in pairs(stopValues) do
    copy[itemID] = { value = entry.value, quantity = entry.quantity }
  end
  return copy
end

-- The session detail of a stored session: its key, its id, character, start
-- zone (nil when it wasn't known), start and stop times, figures, `items` and
-- `consumed`, every item by value (see itemsByValue), one used with
-- `purchaseLeftOut` when units of it were bought during the session and the
-- player left such a purchase out of its costs, `spending` (see
-- spendingByAmount), its `purchases` (Purchases.list), its other gold (see Core/OtherGold.lua), its note,
-- when it was re-priced and its values at stop (each nil when it has
-- none), its kill figures, `mobs`, each mob killed by value, `objects`,
-- each kind of gathering node by value (see Kills.mobList and
-- Kills.nodeList), `sources`, its income by source (Sources.list; nil
-- when it has none), `overTime`, its quarter hours (SessionTime.rows;
-- nil when it has none), a raid night's `kind`, `deaths` and `raid` (see
-- Raid.addToDetail), its dungeon `runs` (Runs.summary; nil when it has
-- none), and its Reals figures and `realsByBoss` (see
-- Currency.addToDetail). Under a minute of active time it has no rates per
-- hour (Money.withoutEarlyRates). New tables throughout, so a caller can't
-- change the history through it.
function StoredSession.detail(stored)
  local topDropValue, gphWithoutTop, topDropLink = StoredSession.topDrop(stored)
  local detail = {
    key = StoredSession.key(stored),
    id = StoredSession.id(stored),
    character = stored.character,
    startZone = stored.startZone,
    startedAt = stored.startedAt,
    stoppedAt = stored.stoppedAt,
    activeTime = stored.activeTime,
    rawGold = stored.rawGold,
    lootedItemValue = stored.lootedItemValue,
    total = stored.total,
    gph = stored.gph,
    unreadableLines = stored.unreadableLines,
    spent = stored.spent,
    consumedValue = stored.consumedValue,
    net = stored.net,
    netGph = stored.netGph,
    topDropValue = topDropValue,
    gphWithoutTop = gphWithoutTop,
    topDropLink = topDropLink,
    items = itemsByValue(stored.items),
    consumed = itemsByValue(stored.consumed),
    spending = spendingByAmount(stored.spending),
    purchases = ns.Purchases.list(stored),
    otherGold = ns.OtherGold.copy(stored.otherGold),
    note = stored.note,
    repricedAt = stored.repricedAt,
    stopValues = copyStopValues(stored.stopValues),
    kills = stored.kills,
    killsPerHour = stored.killsPerHour,
    valuePerKill = stored.valuePerKill,
    costsPerKill = stored.costsPerKill,
    netPerKill = stored.netPerKill,
    nodes = stored.nodes,
    hiddenLootWindows = stored.hiddenLootWindows,
    mobs = ns.Kills.mobList(stored),
    objects = ns.Kills.nodeList(stored),
    sources = ns.Sources.list(stored),
    overTime = ns.SessionTime.rows(stored),
    runs = ns.Runs.summary(stored),
  }
  addPriceNotes(detail, stored)
  for _, item in ipairs(detail.consumed) do
    item.purchaseLeftOut = (item.fromPurchase or 0) > 0
      and ns.Purchases.isAnyLeftOut(stored, ns.ItemLinks.itemID(item.link)) or nil
  end
  ns.Raid.addToDetail(detail, stored)
  ns.Currency.addToDetail(detail, stored)
  return ns.Money.withoutEarlyRates(detail)
end

-- The current session's detail, shaped as a stored session's (see
-- StoredSession.detail), so that one view shows both: what the history
-- would keep of it if it stopped now, given its figures now, with these
-- differences: no key and no stop time, since it has neither yet;
-- `current`, true; `state`, "running" or "paused"; and `lootOrder`, the
-- order its items were last looted in, { [link] = <n> }, a higher n
-- looted later, for the items listed (see Tracker:chatLine).
function StoredSession.currentDetail(session, figures, character)
  local detail = StoredSession.detail(StoredSession.new(session, figures, character, nil))
  detail.key = nil
  detail.current = true
  detail.state = session.state
  detail.lootOrder = {}
  for _, item in ipairs(detail.items) do
    detail.lootOrder[item.link] = session.lootOrder and session.lootOrder[item.link] or 0
  end
  return detail
end

-- A current session detail's items (see currentDetail) newest first: the
-- item looted last first, by `lootOrder`; items of equal order, as those
-- of a session started before the order was kept, by value, then by
-- link. A new list; the items are the same tables.
function StoredSession.newestFirst(items, lootOrder)
  local list = {}
  for index, item in ipairs(items) do
    list[index] = item
  end
  table.sort(list, function(a, b)
    local orderA, orderB = lootOrder[a.link] or 0, lootOrder[b.link] or 0
    if orderA ~= orderB then
      return orderA > orderB
    end
    if a.value ~= b.value then
      return a.value > b.value
    end
    return a.link < b.link
  end)
  return list
end

ns.StoredSession = StoredSession
