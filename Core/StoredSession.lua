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
--   items = { [itemLink] = { quantity, itemValue, pricing, source, ageDays, rule } },
-- }
--
-- Sessions stored before price detail (spec #34) have no source, ageDays
-- or rule on their items; those read as nil, as for a vendor value.

local _, ns = ...

local StoredSession = {}

-- The stored session's items as a list, most valuable first. Each is
-- { link, quantity, itemValue, value, pricing, source, ageDays, rule },
-- value being quantity times item value, and the last three nil when the
-- item has none (see Core/Items.lua). Items of equal value keep a fixed order, by link.
local function itemsByValue(items)
  local list = {}
  for link, entry in pairs(items or {}) do
    table.insert(list, {
      link = link,
      quantity = entry.quantity,
      itemValue = entry.itemValue,
      value = entry.quantity * entry.itemValue,
      pricing = entry.pricing,
      source = entry.source,
      ageDays = entry.ageDays,
      rule = entry.rule,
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
    }
  end
  return copy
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
-- its key. startZone is nil when it wasn't known.
function StoredSession.historyRow(stored)
  return {
    key = StoredSession.key(stored),
    character = stored.character,
    startZone = stored.startZone,
    startedAt = stored.startedAt,
    activeTime = stored.activeTime,
    total = stored.total,
    gph = stored.gph,
  }
end

-- The session detail of a stored session: its key, character, start zone
-- (nil when it wasn't known), start and stop times, figures, and `items`,
-- every item by value (see itemsByValue). New tables throughout, so a
-- caller can't change the history through it.
function StoredSession.detail(stored)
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
    items = itemsByValue(stored.items),
  }
end

ns.StoredSession = StoredSession
