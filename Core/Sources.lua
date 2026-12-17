-- Session core (ADR 0003): income by source, where a session's loot came
-- from. Internal to the session core; only Core/Kills.lua, the tracker and
-- the history call it.
--
-- Each loot or coin line the session counts is credited to the window it
-- came from (Core/Kills.lua), and so to that window's source:
-- - "mobs": corpse loot, from a mob the session counts as a kill;
-- - "skinning": a skinning window on a corpse, whoever killed it;
-- - "pickpocket": a Pick Pocket window;
-- - "herbalism", "mining": a node opened with Herb Gathering or Mining;
-- - "nodes": any other gathering object, such as a chest, or a node
--   opened with no gathering cast;
-- - "fishing": a fishing window.
-- What the session counted that no source was credited, such as won
-- rolls, opened items' contents and windows whose sources the game hid,
-- is "other": the session's raw gold and looted items less every
-- source's, worked out when read, never kept.
--
-- A session keeps, made at start (a session started before has none
-- until its first credit, and one stored before has none at all):
--   session.sources = { [kind] = { coin = <copper>, items = { [link] = <n> } } }
-- items keyed by the link session.items holds the item under, so that a
-- source is valued with the session's own item values, as a mob's tally
-- is: re-valued on refresh, frozen at stop, re-valued when re-priced. An
-- item opened from the session's loot leaves its source too
-- (Sources.removeItem). The history keeps a copy (Sources.copy).

local _, ns = ...

local Sources = {}

-- The sources, in the order the session detail lists equal values and
-- the copied text names them, "other" last.
Sources.KINDS = { "mobs", "skinning", "pickpocket", "herbalism", "mining", "nodes", "fishing" }
Sources.OTHER = "other"

local PLACE = {}
for place, kind in ipairs(Sources.KINDS) do
  PLACE[kind] = place
end
PLACE[Sources.OTHER] = #Sources.KINDS + 1

local function totalsOf(session, kind)
  session.sources = session.sources or {}
  local totals = session.sources[kind]
  if not totals then
    totals = { coin = 0, items = {} }
    session.sources[kind] = totals
  end
  return totals
end

-- `quantity` units of the item held under `link` came from `kind`.
function Sources.addItem(session, kind, link, quantity)
  local items = totalsOf(session, kind).items
  items[link] = (items[link] or 0) + quantity
end

-- `copper` of coin came from `kind`.
function Sources.addCoin(session, kind, copper)
  local totals = totalsOf(session, kind)
  totals.coin = totals.coin + copper
end

-- Units of the item held under `link` that the sources were credited.
local function creditedUnits(sources, link)
  local units = 0
  for _, totals in pairs(sources) do
    units = units + (totals.items[link] or 0)
  end
  return units
end

-- The source holding most units of the item, equal counts in KINDS order.
local function mostHolding(sources, link)
  local found, foundKind, most
  for kind, totals in pairs(sources) do
    local quantity = totals.items[link] or 0
    if quantity > 0 and (not most or quantity > most
      or (quantity == most and (PLACE[kind] or 0) < (PLACE[foundKind] or 0))) then
      found, foundKind, most = totals, kind, quantity
    end
  end
  return found
end

-- A unit of the item held under `link` has left the session, opened, and
-- it now holds `held` units. While the sources were credited more than
-- that, a unit leaves `lastKind`, the source last credited the item (nil
-- when unknown), else the source holding most.
function Sources.removeItem(session, link, held, lastKind)
  local sources = session.sources
  if not sources then
    return
  end
  local excess = creditedUnits(sources, link) - held
  while excess > 0 do
    local totals = lastKind and sources[lastKind]
    if not totals or (totals.items[link] or 0) == 0 then
      totals = mostHolding(sources, link)
    end
    totals.items[link] = totals.items[link] > 1 and totals.items[link] - 1 or nil
    excess = excess - 1
  end
end

-- A copy of a session's sources for the history, or nil when it has none.
function Sources.copy(sources)
  if not sources then
    return nil
  end
  local copy = {}
  for kind, totals in pairs(sources) do
    local items = {}
    for link, quantity in pairs(totals.items) do
      items[link] = quantity
    end
    copy[kind] = { coin = totals.coin, items = items }
  end
  return copy
end

-- A source's items as { link, quantity, value }, most valuable first, then
-- by link; an item no longer held counts 0.
local function itemList(items, held)
  local list = {}
  for link, quantity in pairs(items) do
    local entry = ns.Kills.heldEntry(held, link)
    table.insert(list, { link = link, quantity = quantity, value = entry and quantity * entry.itemValue or 0 })
  end
  table.sort(list, function(a, b)
    if a.value ~= b.value then
      return a.value > b.value
    end
    return a.link < b.link
  end)
  return list
end

local function row(kind, coin, items)
  local itemValue = 0
  for _, item in ipairs(items) do
    itemValue = itemValue + item.value
  end
  return { kind = kind, coin = coin, itemValue = itemValue, value = coin + itemValue, items = items }
end

-- What no source was credited: the session's raw gold and, per item, the
-- units it holds, less every source's.
local function otherRow(session, rows)
  local coin = session.rawGold or 0
  for _, sourceRow in ipairs(rows) do
    coin = coin - sourceRow.coin
  end
  local units = {}
  for link, entry in pairs(session.items or {}) do
    local left = entry.quantity - creditedUnits(session.sources, link)
    if left > 0 then
      units[link] = left
    end
  end
  return row(Sources.OTHER, math.max(0, coin), itemList(units, session.items))
end

-- A session's (or stored session's) income by source, for its detail:
-- one row per source that gave anything, then "other" when the rest is
-- anything, most valuable first, equal values in KINDS order, "other"
-- always last. Each row is { kind, value, coin, itemValue, share, items }:
-- value is coin plus itemValue, its items valued with the session's item
-- values; share its part of the session's loot, raw gold and looted item
-- value (Reals, with figures of their own, left out), from 0 to 1, nil
-- when there is none; items { link, quantity,
-- value } as itemList. Nil for a session with no sources, as one stored
-- before they were kept.
function Sources.list(session)
  if not session.sources then
    return nil
  end
  local rows = {}
  for kind, totals in pairs(session.sources) do
    local sourceRow = row(kind, totals.coin, itemList(totals.items, session.items))
    if sourceRow.coin > 0 or #sourceRow.items > 0 then
      table.insert(rows, sourceRow)
    end
  end
  table.sort(rows, function(a, b)
    if a.value ~= b.value then
      return a.value > b.value
    end
    return (PLACE[a.kind] or 0) < (PLACE[b.kind] or 0)
  end)
  local other = otherRow(session, rows)
  if other.coin > 0 or #other.items > 0 then
    table.insert(rows, other)
  end
  local total = 0
  for _, sourceRow in ipairs(rows) do
    total = total + sourceRow.value
  end
  for _, sourceRow in ipairs(rows) do
    sourceRow.share = total > 0 and sourceRow.value / total or nil
  end
  return rows
end

ns.Sources = Sources
