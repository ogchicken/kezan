-- Stopped sessions: what the history keeps of each, its key, and what the
-- history list and the session detail show of it. Internal to the session
-- core; only the tracker calls it.
--
-- A stored session, one entry of KezanDB.history, is plain data frozen at
-- stop; nothing changes it afterwards:
-- {
--   character = "Name-Realm", startZone = <name or nil>,
--   startedAt = <s>, stoppedAt = <s>, activeTime = <s>,
--   rawGold = <copper>, lootedItemValue = <copper>, total = <copper>,
--   gph = <copper>, unreadableLines = <n>,
--   spent = <copper>, consumedValue = <copper>, net = <copper>,
--   netGph = <copper>, topDropValue = <copper>, gphWithoutTop = <copper>,
--   items = { [itemLink] = { quantity, itemValue, pricing, source, ageDays, rule,
--     slowSeller, saleRate, soldPerDay } },
--   consumed = { [itemLink] = <as items, with fromPurchase> },
--   spending = { [category] = <copper> },
-- }
--
-- Sessions stored before price detail (spec #34) have no source, ageDays
-- or rule on their items; those read as nil, as for a vendor value. Those
-- stored before sale rates (#52) have no slowSeller, saleRate or
-- soldPerDay, which read as nil, as for an item of unknown sales.
-- Sessions stored before spending was counted (spec #37) have none of
-- spent, consumedValue, net, netGph, topDropValue, gphWithoutTop,
-- consumed and spending. Their detail works out the top drop and GPH
-- without it from their items, and gives nil for the rest, which can't be
-- known: no schema change.

local _, ns = ...

local StoredSession = {}

-- The stored session's items as a list, most valuable first. Each is
-- { link, quantity, itemValue, value, pricing, source, ageDays, rule,
-- fromPurchase, slowSeller, saleRate, soldPerDay }, value being quantity
-- times item value, less the units bought during the session for a
-- consumable used; the fields after pricing are nil when the item has
-- none (see Core/Items.lua).
-- Items of equal value keep a fixed order, by link.
local function itemsByValue(items)
  local list = {}
  for link, entry in pairs(items or {}) do
    table.insert(list, {
      link = link,
      quantity = entry.quantity,
      itemValue = entry.itemValue,
      value = ns.Items.valuedQuantity(entry) * entry.itemValue,
      pricing = entry.pricing,
      source = entry.source,
      ageDays = entry.ageDays,
      rule = entry.rule,
      fromPurchase = entry.fromPurchase,
      slowSeller = entry.slowSeller,
      saleRate = entry.saleRate,
      soldPerDay = entry.soldPerDay,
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

local function copyItems(items)
  local copy = {}
  for link, entry in pairs(items or {}) do
    copy[link] = {
      quantity = entry.quantity,
      itemValue = entry.itemValue,
      pricing = entry.pricing,
      source = entry.source,
      ageDays = entry.ageDays,
      rule = entry.rule,
      fromPurchase = entry.fromPurchase,
      slowSeller = entry.slowSeller,
      saleRate = entry.saleRate,
      soldPerDay = entry.soldPerDay,
    }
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

-- The top drop and GPH without it, as kept at stop or, for a session
-- stored before they were, worked out from its items.
local function topDropFigures(stored)
  if stored.topDropValue then
    return stored.topDropValue, stored.gphWithoutTop
  end
  local top = ns.Items.topValue(stored.items)
  return top, ns.Money.perHour(stored.total - top, stored.activeTime)
end

-- What the history keeps of a session stopped at `now`, given its final
-- figures: every figure but `state`. Its items are copies, so they no
-- longer follow prices.
function StoredSession.new(session, figures, character, now)
  local stored = {
    character = character,
    startZone = session.startZone,
    startedAt = session.startedAt,
    stoppedAt = now,
    items = copyItems(session.items),
    consumed = copyItems(session.consumed),
    spending = copySpending(session.spending),
  }
  for key, value in pairs(figures) do
    if key ~= "state" then
      stored[key] = value
    end
  end
  return stored
end

-- The key of a stored session: an opaque string, built from its
-- character, start time and stop time, so that it needs no stored field
-- and names the same session whatever is deleted around it. Only the
-- session core reads it; the in-game layer passes it back unparsed.
function StoredSession.key(stored)
  return ("%s|%s|%s"):format(stored.character, tostring(stored.startedAt), tostring(stored.stoppedAt))
end

-- A history row: what the history list shows of a stored session, with
-- its key. startZone is nil when it wasn't known, netGph when the session
-- was stored before spending was counted.
function StoredSession.historyRow(stored)
  return {
    key = StoredSession.key(stored),
    character = stored.character,
    startZone = stored.startZone,
    startedAt = stored.startedAt,
    activeTime = stored.activeTime,
    total = stored.total,
    gph = stored.gph,
    netGph = stored.netGph,
  }
end

-- The session detail of a stored session: its key, character, start zone
-- (nil when it wasn't known), start and stop times, figures, `items` and
-- `consumed`, every item by value (see itemsByValue), and `spending` (see
-- spendingByAmount). New tables throughout, so a caller can't change the
-- history through it.
function StoredSession.detail(stored)
  local topDropValue, gphWithoutTop = topDropFigures(stored)
  return {
    key = StoredSession.key(stored),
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
    items = itemsByValue(stored.items),
    consumed = itemsByValue(stored.consumed),
    spending = spendingByAmount(stored.spending),
  }
end

ns.StoredSession = StoredSession
