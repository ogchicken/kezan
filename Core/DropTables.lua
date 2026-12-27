-- Session core (ADR 0003): drop tables and node yields across sessions.
-- Internal to the session core; only the tracker calls it.
--
-- A session is one as Kills.withCurrent gives it, stored or current, with
-- its character, its items (for their item values), its mobs and nodes
-- (Core/Kills.lua) and its active time. A list has the stored sessions of
-- the history first, then the current ones; a character ("Name-Realm")
-- counts only that character's, nil every one.
--
-- A drop table lists each item a mob (or a kind of node) gave, by item ID,
-- across those sessions: its units looted (Kills.lootedUnits, opened
-- since or not), how many corpses (or nodes) gave it
-- at least once (the tallies' `drops`), its chance per kill as "1 in N",
-- N being the kills over those corpses, and a mark of how far to trust
-- that chance, by the corpses behind it: under 5 "Rough", under 20
-- "Fair", else "Solid". A tally kept before the corpse counter has no
-- drops: its corpses are taken as its units, at most its kills, and the
-- row is `estimated`, its chance read "~1 in N".
--
-- Values are each session's own item values, as the Mobs section's: the
-- current sessions' now, the stopped ones' from stop or re-pricing; and
-- only of the units kept: a unit opened since, as a clam, is worth
-- nothing here, its contents being loot of their own.

local _, ns = ...

local DropTables = {}

-- The marks, by the number of corpses or nodes that gave an item.
DropTables.ROUGH_BELOW = 5
DropTables.FAIR_BELOW = 20

-- How far to trust a chance from `drops` corpses or nodes: "Rough",
-- "Fair" or "Solid".
function DropTables.mark(drops)
  if drops < DropTables.ROUGH_BELOW then
    return "Rough"
  elseif drops < DropTables.FAIR_BELOW then
    return "Fair"
  end
  return "Solid"
end

-- A number of one decimal at most, "2.5", "1" for 1.0; two under 1.1, so
-- that 1.04 (25 corpses of 26) doesn't read as a sure 1 in 1.
local function shortNumber(number)
  if number < 1.1 then
    local text = ("%.2f"):format(number)
    return (text:gsub("%.?0+$", ""))
  end
  local text = ("%.1f"):format(number)
  return (text:gsub("%.0$", ""))
end

-- A drop row's chance as read: "1 in 38", with one decimal under 10 ("1
-- in 2.5"), "~" before it when it is estimated from units. Nil when the
-- row has no chance.
function DropTables.chanceText(row)
  if not row.chance then
    return nil
  end
  local number
  if row.chance < 10 then
    number = shortNumber(row.chance)
  else
    number = ("%d"):format(math.floor(row.chance + 0.5))
  end
  return ("%s1 in %s"):format(row.estimated and "~" or "", number)
end

-- Units per kill (or per node) as read: two decimals, "0.82".
function DropTables.unitsText(unitsEach)
  return ("%.2f"):format(unitsEach)
end

-- Whole copper per kill or node; nil with none.
local function perEach(value, count)
  if not count or count <= 0 then
    return nil
  end
  return math.floor(value / count)
end

-- A drop row with nothing in it. The link first seen names the item, so
-- that it stays the same as sessions are added.
local function newDrop(itemID, link)
  return { itemID = itemID, link = link, units = 0, drops = 0, value = 0, sureUnits = 0, sureValue = 0 }
end

-- Adds to a drop row the `units` a session's tally of `count` kills or
-- nodes gave under `link`; returns the value of those the session keeps.
local function addDrop(row, session, tally, link, units, count)
  local entry = ns.Kills.heldEntry(session.items or {}, link)
  local value = entry and (tally.items and tally.items[link] or 0) * entry.itemValue or 0
  row.units = row.units + units
  row.value = row.value + value
  if not session.doubtful then
    row.sureUnits, row.sureValue = row.sureUnits + units, row.sureValue + value
  end
  local drops = tally.drops and tally.drops[link]
  if drops then
    row.drops = row.drops + drops
  else
    row.drops = row.drops + math.min(units, count)
    row.estimated = true
  end
  return value
end

-- Works out a drop row's figures per kill or node, `count` of them in all and
-- `sureCount` in sessions with no price to check (Core/PriceDoubt.lua), whose
-- values alone make its value each: nil, unknown, when none of them gave it.
-- With no such session all of them do.
local function finishDrop(row, count, sureCount)
  row.unitsEach = row.units / count
  if sureCount == 0 then
    row.valueEach = perEach(row.value, count)
  else
    row.valueEach = row.sureUnits > 0 and perEach(row.sureValue, sureCount) or nil
  end
  row.sureUnits, row.sureValue = nil, nil
  row.chance = row.drops > 0 and count / row.drops or nil
  row.mark = DropTables.mark(row.drops)
end

-- What tallies of one mob or kind of node add up to, with none added yet:
-- { count, sessions, value, coin, activeTime, drops, byItem, toCheck, sure },
-- drops a list of drop rows and byItem the same ones by item ID; toCheck how
-- many of the sessions rest on a price to check (Core/PriceDoubt.lua), and
-- sure, { opened, value }, the count and the value without those.
local function newTotals()
  return {
    count = 0, sessions = 0, value = 0, coin = 0, activeTime = 0, drops = {}, byItem = {}, toCheck = 0,
    sure = { opened = 0, value = 0 },
  }
end

-- Adds a session's tally of it to those totals, `count` being its kills or
-- nodes opened.
local function addTally(totals, session, tally, count)
  totals.count = totals.count + count
  totals.sessions = totals.sessions + 1
  totals.coin = totals.coin + (tally.coin or 0)
  local value = tally.coin or 0
  totals.activeTime = totals.activeTime + (session.activeTime or 0)
  for link, units in pairs(ns.Kills.lootedUnits(tally)) do
    local itemID = ns.HistoryIndex.itemID(link)
    if itemID then
      local row = totals.byItem[itemID]
      if not row then
        row = newDrop(itemID, link)
        totals.byItem[itemID] = row
        table.insert(totals.drops, row)
      end
      value = value + addDrop(row, session, tally, link, units, count)
    end
  end
  totals.value = totals.value + value
  if session.doubtful then
    totals.toCheck = totals.toCheck + 1
  else
    totals.sure.opened, totals.sure.value = totals.sure.opened + count, totals.sure.value + value
  end
end

-- The value per kill or node of some totals: without the sessions with a price
-- to check, unless there are no others.
local function valueEachOf(totals)
  return perEach(totals.sure.value, totals.sure.opened) or perEach(totals.value, totals.count)
end

-- Works out the totals' drop rows and sorts them: most valuable per kill
-- first, those of unknown value last, then most units, then by item ID.
local function finishTotals(totals)
  for _, row in ipairs(totals.drops) do
    finishDrop(row, totals.count, totals.sure.opened)
  end
  table.sort(totals.drops, function(a, b)
    if a.valueEach ~= b.valueEach then
      return (a.valueEach or -1) > (b.valueEach or -1)
    elseif a.units ~= b.units then
      return a.units > b.units
    end
    return a.itemID < b.itemID
  end)
  return totals
end

-- The totals of one tally kind and ID over `sessions`, worked out: field is
-- "mobs" or "objects", countField "kills" or "count". Nil when the sessions
-- counted none.
local function collect(sessions, field, countField, id, character)
  local totals = newTotals()
  for _, session in ipairs(sessions) do
    local tally = session[field] and session[field][id]
    if tally and tally[countField] > 0 and (character == nil or session.character == character) then
      addTally(totals, session, tally, tally[countField])
    end
  end
  return totals.count > 0 and finishTotals(totals) or nil
end

local function shallowCopy(from)
  local copy = {}
  for key, value in pairs(from) do
    copy[key] = value
  end
  return copy
end

-- The drop table of the mob with this NPC ID: { npcID, kills, sessions,
-- value, valuePerKill, coin, drops }, drops a list of { itemID, link,
-- units, drops, estimated, unitsEach, valueEach, chance, mark, value }
-- per item, most valuable per kill first: drops the corpses that gave
-- it, unitsEach its units per kill, valueEach its value per kill in whole
-- copper, chance N of "1 in N" (nil when no corpse gave it), value its
-- value in all; and toCheck, how many of the sessions rest on a price to check
-- (Core/PriceDoubt.lua), 0 for none: valuePerKill and valueEach leave those
-- out, unless there are no others, and valueEach is nil for an item no other
-- session has. Nil when the sessions have no kill of it.
function DropTables.mob(sessions, npcID, character)
  local totals = collect(sessions, "mobs", "kills", npcID, character)
  if not totals then
    return nil
  end
  return {
    npcID = npcID, kills = totals.count, sessions = totals.sessions, value = totals.value,
    toCheck = totals.toCheck, valuePerKill = valueEachOf(totals), coin = totals.coin, drops = totals.drops,
  }
end

-- What a node yields, worked out from its totals: per node and per hour.
local function nodeRow(objectID, totals)
  local row = {
    objectID = objectID, opened = totals.count, sessions = totals.sessions, value = totals.value,
    valuePerNode = valueEachOf(totals), coin = totals.coin, activeTime = totals.activeTime,
    toCheck = totals.toCheck, drops = totals.drops,
  }
  if totals.activeTime > 0 then
    row.secondsPerNode = math.floor(totals.activeTime / totals.count + 0.5)
    row.nodesPerHour = totals.count * 3600 / totals.activeTime
  end
  -- Named by the item it gave most units of, equal units by item ID.
  local top
  for _, drop in ipairs(totals.drops) do
    if not top or drop.units > top.units or (drop.units == top.units and drop.itemID < top.itemID) then
      top = drop
    end
  end
  row.topLink = top and top.link
  return row
end

-- The yields of the kind of node with this object ID: { objectID,
-- opened, sessions, value, valuePerNode, coin, activeTime,
-- secondsPerNode, nodesPerHour, topLink, drops }: activeTime that of the
-- sessions that opened it, secondsPerNode and nodesPerHour the nodes
-- opened over it (nil without active time), topLink the link of the item
-- it gave most units of (nil when it gave only coin), drops and toCheck as in
-- a mob's drop table, per node. Nil when the sessions opened none.
function DropTables.node(sessions, objectID, character)
  local totals = collect(sessions, "objects", "count", objectID, character)
  return totals and nodeRow(objectID, totals)
end

-- Adds the nodes a session opened to `totals`, { [object ID] = <what they add
-- up to> }, empty at first. The tracker keeps the history's between reads
-- (Core/HistoryIndex.lua).
function DropTables.addNodes(totals, session)
  for objectID, tally in pairs(session.objects or {}) do
    if tally.count > 0 then
      totals[objectID] = totals[objectID] or newTotals()
      addTally(totals[objectID], session, tally, tally.count)
    end
  end
end

-- Those totals as the farm list reads them (Core/FarmList.lua): a list of {
-- objectID, opened, value, sure } each, sure { opened, value } without the
-- sessions with a price to check.
function DropTables.nodeCounts(totals)
  local list = {}
  for objectID, each in pairs(totals) do
    table.insert(list, { objectID = objectID, opened = each.count, value = each.value, sure = each.sure })
  end
  return list
end

-- One row per kind of node in those totals and in `sessions`, as
-- DropTables.node gives it, most opened first, then by object ID. The totals
-- stay as they are. isWanted, optional: { [object ID] = true }, only these.
function DropTables.rowsOfNodes(totals, sessions, isWanted)
  local all = {}
  for objectID, kept in pairs(totals) do
    if not isWanted or isWanted[objectID] then
      local copy = shallowCopy(kept)
      copy.drops, copy.byItem, copy.sure = {}, {}, shallowCopy(kept.sure)
      for index, drop in ipairs(kept.drops) do
        drop = shallowCopy(drop)
        copy.drops[index], copy.byItem[drop.itemID] = drop, drop
      end
      all[objectID] = copy
    end
  end
  for _, session in ipairs(sessions) do
    DropTables.addNodes(all, session)
  end
  local rows = {}
  for objectID, each in pairs(all) do
    if not isWanted or isWanted[objectID] then
      table.insert(rows, nodeRow(objectID, finishTotals(each)))
    end
  end
  table.sort(rows, function(a, b)
    if a.opened ~= b.opened then
      return a.opened > b.opened
    end
    return a.objectID < b.objectID
  end)
  return rows
end

-- One row per kind of node the sessions opened (DropTables.rowsOfNodes).
function DropTables.nodeRows(sessions)
  return DropTables.rowsOfNodes({}, sessions)
end

-- What gave one item, with no session added yet: { mobs, nodes }, each {
-- counts, sureCounts, byID }, counts the kills of every mob (or the nodes
-- opened of every kind), whether it gave the item or not, sureCounts those in
-- sessions with no price to check (Core/PriceDoubt.lua), and byID the drop row
-- of each that did.
function DropTables.newItemTotals()
  return {
    mobs = { counts = {}, sureCounts = {}, byID = {} }, nodes = { counts = {}, sureCounts = {}, byID = {} },
  }
end

-- The fields of a tally that name what it gave (Kills.lootedUnits).
local GIVEN = { "items", "opened", "drops" }

-- Whether a tally has the item with this ID among what it gave.
local function gaveItem(tally, itemID)
  for _, field in ipairs(GIVEN) do
    for link in pairs(tally[field] or {}) do
      if ns.HistoryIndex.itemID(link) == itemID then
        return true
      end
    end
  end
  return false
end

local function addItemTallies(totals, session, tallies, countField, itemID)
  for id, tally in pairs(tallies or {}) do
    local count = tally[countField]
    if count > 0 then
      totals.counts[id] = (totals.counts[id] or 0) + count
      if not session.doubtful then
        totals.sureCounts[id] = (totals.sureCounts[id] or 0) + count
      end
      if gaveItem(tally, itemID) then
        for link, units in pairs(ns.Kills.lootedUnits(tally)) do
          if ns.HistoryIndex.itemID(link) == itemID then
            totals.byID[id] = totals.byID[id] or newDrop(itemID, link)
            addDrop(totals.byID[id], session, tally, link, units, count)
          end
        end
      end
    end
  end
end

-- Adds what gave the item with this ID in a session to its totals.
function DropTables.addItem(totals, session, itemID)
  addItemTallies(totals.mobs, session, session.mobs, "kills", itemID)
  addItemTallies(totals.nodes, session, session.objects, "count", itemID)
end

local function itemRows(totals, idField, countName)
  local rows = {}
  for id, row in pairs(totals.byID) do
    local sureCount = totals.sureCounts[id] or 0
    row[idField], row[countName], row.isToCheck = id, totals.counts[id], sureCount == 0
    finishDrop(row, row[countName], sureCount)
    table.insert(rows, row)
  end
  table.sort(rows, function(a, b)
    if a.units ~= b.units then
      return a.units > b.units
    end
    return a[idField] < b[idField]
  end)
  return rows
end

-- What gave the item with this item ID in its totals and in `sessions`: {
-- mobs, nodes }. mobs lists the mobs whose drop tables hold it, each the
-- item's row there (DropTables.mob) with the mob's npcID and kills; nodes the
-- kinds of node that yield it, with objectID and opened. isToCheck on a row:
-- its value rests on sessions with a price to check alone. Most units first,
-- then by ID. The totals stay as they are.
function DropTables.ofItem(totals, sessions, itemID)
  local all = DropTables.newItemTotals()
  for kind, kept in pairs(totals) do
    all[kind].counts, all[kind].sureCounts = shallowCopy(kept.counts), shallowCopy(kept.sureCounts)
    for id, row in pairs(kept.byID) do
      all[kind].byID[id] = shallowCopy(row)
    end
  end
  for _, session in ipairs(sessions) do
    DropTables.addItem(all, session, itemID)
  end
  return { mobs = itemRows(all.mobs, "npcID", "kills"), nodes = itemRows(all.nodes, "objectID", "opened") }
end

-- An item's name from its link, "[Runecloth]" read as "Runecloth".
local function itemName(link)
  return link:match("|h%[(.-)%]|h") or link
end

-- Below this many units per kill an item reads by its chance.
local RARE_BELOW = 0.1

-- How many drops the mob tooltip names.
DropTables.TOOLTIP_DROPS = 3

-- The mob tooltip's line of a mob's drop table (DropTables.mob): its
-- first TOOLTIP_DROPS items, most valuable per kill first, each by its
-- units per kill or, when rarer than RARE_BELOW, its chance: "Runecloth
-- 0.82/kill · Pattern: Runecloth Bag 1 in 413". Nil with no drops.
function DropTables.tooltipText(mobTable)
  local parts = {}
  for index = 1, math.min(DropTables.TOOLTIP_DROPS, #mobTable.drops) do
    local row = mobTable.drops[index]
    local figure
    if row.unitsEach < RARE_BELOW then
      figure = DropTables.chanceText(row)
    else
      figure = DropTables.unitsText(row.unitsEach) .. "/kill"
    end
    table.insert(parts, ("%s %s"):format(itemName(row.link), figure))
  end
  if #parts == 0 then
    return nil
  end
  return table.concat(parts, " · ")
end

ns.DropTables = DropTables
