-- Session core (ADR 0003): drop tables and node yields across sessions.
-- Internal to the session core; only the tracker calls it.
--
-- Each function reads a list of sessions as Kills.withCurrent gives it:
-- the stored sessions of the history, then the current sessions, each
-- with its character, its items (for their item values), its mobs and
-- nodes (Core/Kills.lua) and its active time; and a character
-- ("Name-Realm") to count only that character's sessions, or nil for
-- every one.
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
  return { itemID = itemID, link = link, units = 0, drops = 0, value = 0 }
end

-- Adds to a drop row the `units` a session's tally of `count` kills or
-- nodes gave under `link`; returns the value of those the session keeps.
local function addDrop(row, session, tally, link, units, count)
  local entry = ns.Kills.heldEntry(session.items or {}, link)
  local value = entry and (tally.items and tally.items[link] or 0) * entry.itemValue or 0
  row.units = row.units + units
  row.value = row.value + value
  local drops = tally.drops and tally.drops[link]
  if drops then
    row.drops = row.drops + drops
  else
    row.drops = row.drops + math.min(units, count)
    row.estimated = true
  end
  return value
end

-- Works out a drop row's figures per kill or node, `count` of them in all.
local function finishDrop(row, count)
  row.unitsEach = row.units / count
  row.valueEach = perEach(row.value, count)
  row.chance = row.drops > 0 and count / row.drops or nil
  row.mark = DropTables.mark(row.drops)
end

-- The drop rows of one tally kind and ID over `sessions`: field is
-- "mobs" or "objects", countField "kills" or "count". Returns the totals,
-- { count, sessions, value, coin, activeTime, drops }, drops a list of
-- rows; nil when the sessions counted none.
local function collect(sessions, field, countField, id, character)
  local totals = { count = 0, sessions = 0, value = 0, coin = 0, activeTime = 0, drops = {} }
  local byItem = {}
  for _, session in ipairs(sessions) do
    local tally = session[field] and session[field][id]
    if tally and tally[countField] > 0 and (character == nil or session.character == character) then
      totals.count = totals.count + tally[countField]
      totals.sessions = totals.sessions + 1
      totals.coin = totals.coin + (tally.coin or 0)
      totals.value = totals.value + (tally.coin or 0)
      totals.activeTime = totals.activeTime + (session.activeTime or 0)
      for link, units in pairs(ns.Kills.lootedUnits(tally)) do
        local itemID = ns.ItemLinks.itemID(link)
        if itemID then
          local row = byItem[itemID]
          if not row then
            row = newDrop(itemID, link)
            byItem[itemID] = row
            table.insert(totals.drops, row)
          end
          totals.value = totals.value + addDrop(row, session, tally, link, units, tally[countField])
        end
      end
    end
  end
  if totals.count == 0 then
    return nil
  end
  for _, row in ipairs(totals.drops) do
    finishDrop(row, totals.count)
  end
  -- Most valuable per kill first, then most units, then by item ID.
  table.sort(totals.drops, function(a, b)
    if a.valueEach ~= b.valueEach then
      return a.valueEach > b.valueEach
    elseif a.units ~= b.units then
      return a.units > b.units
    end
    return a.itemID < b.itemID
  end)
  return totals
end

-- The drop table of the mob with this NPC ID: { npcID, kills, sessions,
-- value, valuePerKill, coin, drops }, drops a list of { itemID, link,
-- units, drops, estimated, unitsEach, valueEach, chance, mark, value }
-- per item, most valuable per kill first: drops the corpses that gave
-- it, unitsEach its units per kill, valueEach its value per kill in whole
-- copper, chance N of "1 in N" (nil when no corpse gave it), value its
-- value in all. Nil when the sessions have no kill of it.
function DropTables.mob(sessions, npcID, character)
  local totals = collect(sessions, "mobs", "kills", npcID, character)
  if not totals then
    return nil
  end
  return {
    npcID = npcID, kills = totals.count, sessions = totals.sessions, value = totals.value,
    valuePerKill = perEach(totals.value, totals.count), coin = totals.coin, drops = totals.drops,
  }
end

-- What a node yields, worked out from its totals: per node and per hour.
local function nodeRow(objectID, totals)
  local row = {
    objectID = objectID, opened = totals.count, sessions = totals.sessions, value = totals.value,
    valuePerNode = perEach(totals.value, totals.count), coin = totals.coin, activeTime = totals.activeTime,
    drops = totals.drops,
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
-- it gave most units of (nil when it gave only coin), drops as in a mob's
-- drop table, per node. Nil when the sessions opened none.
function DropTables.node(sessions, objectID, character)
  local totals = collect(sessions, "objects", "count", objectID, character)
  return totals and nodeRow(objectID, totals)
end

-- One row per kind of node the sessions opened, as DropTables.node gives
-- it, most opened first, then by object ID.
function DropTables.nodeRows(sessions, character)
  local seen, ids = {}, {}
  for _, session in ipairs(sessions) do
    if character == nil or session.character == character then
      for objectID in pairs(session.objects or {}) do
        if not seen[objectID] then
          seen[objectID] = true
          table.insert(ids, objectID)
        end
      end
    end
  end
  local rows = {}
  for _, objectID in ipairs(ids) do
    local row = DropTables.node(sessions, objectID, character)
    if row then
      table.insert(rows, row)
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

-- What gave the item with this item ID over `sessions`: { mobs, nodes }.
-- mobs lists the mobs whose drop tables hold it, each the item's row
-- there (DropTables.mob) with the mob's npcID and kills; nodes the kinds
-- of node that yield it, with objectID and opened. Most units first, then
-- by ID. One pass for them all: a common item can have come from a
-- hundred mobs.
function DropTables.ofItem(sessions, itemID, character)
  local isItem = {}
  local function holds(link)
    if isItem[link] == nil then
      isItem[link] = ns.ItemLinks.itemID(link) == itemID
    end
    return isItem[link]
  end
  local function rowsOf(field, countField, idField, countName)
    local counts, byID, rows = {}, {}, {}
    for _, session in ipairs(sessions) do
      if character == nil or session.character == character then
        for id, tally in pairs(session[field] or {}) do
          if tally[countField] > 0 then
            counts[id] = (counts[id] or 0) + tally[countField]
            for link, units in pairs(ns.Kills.lootedUnits(tally)) do
              if holds(link) then
                if not byID[id] then
                  byID[id] = newDrop(itemID, link)
                  byID[id][idField] = id
                  table.insert(rows, byID[id])
                end
                addDrop(byID[id], session, tally, link, units, tally[countField])
              end
            end
          end
        end
      end
    end
    for _, row in ipairs(rows) do
      row[countName] = counts[row[idField]]
      finishDrop(row, row[countName])
    end
    table.sort(rows, function(a, b)
      if a.units ~= b.units then
        return a.units > b.units
      end
      return a[idField] < b[idField]
    end)
    return rows
  end
  return { mobs = rowsOf("mobs", "kills", "npcID", "kills"), nodes = rowsOf("objects", "count", "objectID", "opened") }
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
