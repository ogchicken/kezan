-- Session core (ADR 0003): kills and value per mob. Internal to the
-- session core; only the tracker, the history and re-pricing call it.
--
-- A kill is a corpse the player loots: no combat log, only loot windows.
-- When a loot window opens, the in-game layer reads each slot's sources,
-- the GUIDs the game gives it, and passes them here (Kills.read):
-- - a "Creature-" or "Vehicle-" GUID is a mob, by the NPC ID in it. It is
--   a kill the first time the session sees that GUID, however often the
--   corpse is opened again: a reopened window, a second slot, skinning;
-- - a "GameObject-" GUID is a gathering node (a herb, a vein, a chest), by
--   the object ID in it, counted once per GUID, and never a kill;
-- - any other GUID, such as an opened item's "Item-", is neither.
--
-- The window says how it was opened. A Pick Pocket window comes from a
-- living mob: no kill, and its loot is no mob's, so it never lifts a
-- mob's value per kill. A skinning window ("gathering") adds its loot to
-- the mob only when the session already counted that corpse as a kill:
-- a corpse the player only skins may be anyone's kill.
--
-- What a window holds is not yet loot: the session counts loot when it
-- arrives, from the chat lines (ADR 0004). So reading a window counts the
-- kills and nodes and leaves one pending record per source and item (or
-- coin). Each loot or coin line the session counts then credits its
-- quantity to the pending records of that item, oldest first, and so to
-- the mob or node each came from. Loot that never arrives, such as an
-- item left on the corpse, is never credited, and a line no record
-- matches, such as a won roll, is the session's alone: nothing is counted
-- twice. A record is pending for PENDING_SECONDS; reading the same window
-- again replaces its records rather than adding to them.
--
-- A session keeps, created as needed, so that a session from before has
-- none:
--   session.kills, session.nodes = <n>   -- totals
--   session.hiddenLootWindows = <n>  -- windows whose source the game hid
--   session.lootedGuids = { [guid] = true } -- each counted once; not kept
--     in the history
--   session.mobs = { [npcID] = { kills, coin, items = { [link] = <n> } } }
--   session.objects = { [objectID] = { count, coin, items } } -- nodes
--   session.lastDropSource = { [link] = { kind, id } } -- the mob or node
--     last credited each item; not kept in the history
-- items are keyed by the link session.items holds the item under, so a
-- mob's loot is valued with the session's own item values: re-valued on
-- refresh, frozen at stop, re-valued when the player re-prices. An item
-- opened from the session's loot, as a clam or an item disenchanted,
-- leaves the mob or node that gave it too (Kills.removeItem), so that a
-- mob is never credited more units than the session still holds.

local _, ns = ...

local Kills = {}

-- How long a source's loot waits for its chat line, in seconds. Lines
-- come within a moment of the item leaving the window, even when a
-- fast-loot addon closes the window first.
Kills.PENDING_SECONDS = 10

-- How a loot window was opened, as the in-game layer tells it.
Kills.PICK_POCKET = "pickpocket"
Kills.GATHERING = "gathering"

local MOB_TYPES = { Creature = true, Vehicle = true }
local NODE_TYPES = { GameObject = true }

-- What a GUID names: "mob" and its NPC ID, "node" and its object ID, or
-- nil when it is neither, such as a player's, a pet's or an item's. A
-- unit GUID reads "Creature-0-<server>-<instance>-<zone>-<id>-<spawn>".
function Kills.source(guid)
  if type(guid) ~= "string" then
    return nil
  end
  local guidType, id = guid:match("^(%a+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)%-")
  id = tonumber(id)
  if not id then
    return nil
  elseif MOB_TYPES[guidType] then
    return "mob", id
  elseif NODE_TYPES[guidType] then
    return "node", id
  end
  return nil
end

local function entryOf(list, id, countField)
  local entry = list[id]
  if not entry then
    entry = { [countField] = 0, coin = 0, items = {} }
    list[id] = entry
  end
  return entry
end

-- The tally a source's loot goes to: its mob's or its node's.
local function tallyOf(session, kind, id)
  if kind == "mob" then
    session.mobs = session.mobs or {}
    return entryOf(session.mobs, id, "kills")
  end
  session.objects = session.objects or {}
  return entryOf(session.objects, id, "count")
end

-- Counts a GUID read in a window as a kill or a node, once per session.
-- Returns whether its loot goes to its mob or node.
local function count(session, kind, id, guid, how)
  session.lootedGuids = session.lootedGuids or {}
  local seen = session.lootedGuids[guid]
  if kind == "mob" then
    if how == Kills.PICK_POCKET then
      return false
    elseif how == Kills.GATHERING then
      return seen == true
    end
  end
  if not seen then
    session.lootedGuids[guid] = true
    local tally = tallyOf(session, kind, id)
    if kind == "mob" then
      tally.kills = tally.kills + 1
      session.kills = (session.kills or 0) + 1
    else
      tally.count = tally.count + 1
      session.nodes = (session.nodes or 0) + 1
    end
  end
  return true
end

-- Drops the records of another session, and those waiting too long.
local function prune(pending, session, now)
  for index = #pending, 1, -1 do
    local record = pending[index]
    if record.session ~= session or now - record.at > Kills.PENDING_SECONDS then
      table.remove(pending, index)
    end
  end
end

-- What a record waits for: the item's key (ItemLinks.sameItemKey), or
-- "coin".
local COIN = "coin"

local function findRecord(pending, guid, waitsFor)
  for _, record in ipairs(pending) do
    if record.guid == guid and record.waitsFor == waitsFor then
      return record
    end
  end
  return nil
end

-- A loot window read while `session` runs, at `now`: counts its kills and
-- nodes and leaves its loot pending in `pending`, the tracker's list of
-- records (not saved: a reload drops what is pending). how: nil for a
-- window the player looted, Kills.PICK_POCKET or Kills.GATHERING (see
-- above). sources: one entry per source of each slot, { guid, link,
-- coin, quantity }: link the slot's item link, or nil when it is coin
-- (coin true) or could not be read; quantity the units, or the copper,
-- that source gave, nil when unknown. A window may hold several sources,
-- each slot's credited to its own.
function Kills.read(session, pending, how, sources, now)
  prune(pending, session, now)
  -- The quantities of this read, added up by source and item: a source
  -- may give one item in two slots.
  local read, order = {}, {}
  for _, source in ipairs(sources) do
    local kind, id = Kills.source(source.guid)
    if kind and count(session, kind, id, source.guid, how) then
      local waitsFor = source.coin and COIN or (source.link and ns.ItemLinks.sameItemKey(source.link))
      if waitsFor then
        local key = source.guid .. "\n" .. waitsFor
        local entry = read[key]
        if not entry then
          entry = { guid = source.guid, kind = kind, id = id, waitsFor = waitsFor, quantity = 0 }
          read[key] = entry
          table.insert(order, entry)
        end
        if source.quantity == nil or entry.quantity == nil then
          entry.quantity = nil
        else
          entry.quantity = entry.quantity + source.quantity
        end
      end
    end
  end
  for _, entry in ipairs(order) do
    -- The window as it is now replaces what an earlier read of it left.
    local record = findRecord(pending, entry.guid, entry.waitsFor)
    if record then
      record.quantity, record.at = entry.quantity, now
    else
      entry.session, entry.at = session, now
      table.insert(pending, entry)
    end
  end
end

-- A loot window whose sources the game hid (secret GUIDs): its loot
-- counts, but whose it was can't be told.
function Kills.hiddenWindow(session)
  session.hiddenLootWindows = (session.hiddenLootWindows or 0) + 1
end

-- Credits `amount` to the records waiting for `waitsFor`, oldest first;
-- give(tally, taken, record) adds to the tally. A record of unknown
-- quantity takes all that is left.
local function credit(session, pending, waitsFor, amount, now, give)
  prune(pending, session, now)
  local index = 1
  while amount > 0 and index <= #pending do
    local record = pending[index]
    if record.waitsFor == waitsFor then
      local taken = record.quantity and math.min(record.quantity, amount) or amount
      give(tallyOf(session, record.kind, record.id), taken, record)
      amount = amount - taken
      if record.quantity and record.quantity > taken then
        record.quantity = record.quantity - taken
        index = index + 1
      else
        table.remove(pending, index)
      end
    else
      index = index + 1
    end
  end
end

-- A drop the session counted: `quantity` units of the item with this
-- link, held in session.items under `heldLink`.
function Kills.creditDrop(session, pending, link, heldLink, quantity, now)
  credit(session, pending, ns.ItemLinks.sameItemKey(link), quantity, now, function(tally, taken, record)
    tally.items[heldLink] = (tally.items[heldLink] or 0) + taken
    session.lastDropSource = session.lastDropSource or {}
    session.lastDropSource[heldLink] = { kind = record.kind, id = record.id }
  end)
end

-- The tally of `list` that holds most units of the item held under
-- `link`, equal counts by lowest ID, and how many it holds; nil when none.
local function mostHolding(list, link)
  local found, foundID, most
  for id, tally in pairs(list or {}) do
    local quantity = tally.items[link] or 0
    if quantity > 0 and (not most or quantity > most or (quantity == most and id < foundID)) then
      found, foundID, most = tally, id, quantity
    end
  end
  return found, most
end

-- Units of the item held under `link` that the mobs and nodes of a
-- session were credited, added up.
local function creditedUnits(session, link)
  local units = 0
  for _, list in ipairs({ session.mobs or {}, session.objects or {} }) do
    for _, tally in pairs(list) do
      units = units + (tally.items[link] or 0)
    end
  end
  return units
end

-- A unit of the item the session held under `link` has left it, opened
-- (see Items.remove). While the mobs and nodes were credited more units
-- than the session still holds, one leaves the mob or node last credited
-- the item, else the one holding most units of it, mobs first. A unit no
-- mob or node gave, as a won roll, so leaves none of theirs.
function Kills.removeItem(session, link)
  local held = session.items and session.items[link]
  local excess = creditedUnits(session, link) - (held and held.quantity or 0)
  while excess > 0 do
    local last = session.lastDropSource and session.lastDropSource[link]
    local list = last and (last.kind == "mob" and session.mobs or session.objects)
    local tally = list and list[last.id]
    if not tally or (tally.items[link] or 0) == 0 then
      tally = mostHolding(session.mobs, link) or mostHolding(session.objects, link)
    end
    tally.items[link] = tally.items[link] > 1 and tally.items[link] - 1 or nil
    excess = excess - 1
  end
end

-- Coin the session counted as raw gold.
function Kills.creditCoin(session, pending, copper, now)
  credit(session, pending, COIN, copper, now, function(tally, taken)
    tally.coin = tally.coin + taken
  end)
end

-- The entry `items` (a session's looted items, see Core/Items.lua) hold
-- the item with this link under, or nil: by the link itself, else by any
-- link of the same item.
local function heldEntry(items, link)
  if items[link] then
    return items[link]
  end
  local key = ns.ItemLinks.sameItemKey(link)
  for held, entry in pairs(items) do
    if ns.ItemLinks.sameItemKey(held) == key then
      return entry
    end
  end
  return nil
end

-- What a mob's or node's tally is worth with the session's item values:
-- its coin and, for each item, its units times the item value. An item
-- no longer held, as one opened since, counts 0.
local function valueOf(tally, items)
  local total = tally.coin or 0
  for link, quantity in pairs(tally.items or {}) do
    local entry = heldEntry(items or {}, link)
    if entry then
      total = total + quantity * entry.itemValue
    end
  end
  return total
end

-- Whole copper per kill, nil with no kills.
local function perKill(value, kills)
  if not kills or kills <= 0 then
    return nil
  end
  return math.floor(value / kills)
end

-- The loot value of every mob of a session (or stored session) added up.
local function mobsValue(session)
  local total = 0
  for _, tally in pairs(session.mobs or {}) do
    total = total + valueOf(tally, session.items)
  end
  return total
end

-- Adds the kill figures of `session` over `seconds` of active time to
-- `figures`, and returns them: kills, killsPerHour, valuePerKill (the
-- loot value and coin of the mobs killed, per kill; nil with no kills),
-- nodes and hiddenLootWindows. A session from before kills were counted
-- counts from 0.
function Kills.addFigures(figures, session, seconds)
  local kills = session.kills or 0
  figures.kills = kills
  figures.killsPerHour = ns.Money.perHour(kills, seconds)
  figures.valuePerKill = perKill(mobsValue(session), kills)
  figures.nodes = session.nodes or 0
  figures.hiddenLootWindows = session.hiddenLootWindows or 0
  return figures
end

-- Works out a stored session's value per kill again from its items, as
-- after re-pricing. A session stored before kills were counted has none.
function Kills.revalue(stored)
  if stored.kills ~= nil then
    stored.valuePerKill = perKill(mobsValue(stored), stored.kills)
  end
end

local function copyTallies(tallies, countField)
  local copy = {}
  for id, tally in pairs(tallies or {}) do
    local items = {}
    for link, quantity in pairs(tally.items) do
      items[link] = quantity
    end
    copy[id] = { [countField] = tally[countField], coin = tally.coin, items = items }
  end
  return copy
end

-- What the history keeps of a session's mobs and nodes: copies of its
-- tallies, its GUIDs left out.
function Kills.store(stored, session)
  stored.mobs = copyTallies(session.mobs, "kills")
  stored.objects = copyTallies(session.objects, "count")
end

-- A tally's items as { link, quantity, value }, most valuable first, then
-- by link.
local function dropsOf(tally, items)
  local list = {}
  for link, quantity in pairs(tally.items or {}) do
    local entry = heldEntry(items or {}, link)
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

-- The link of the item a node gave most units of, for naming it; equal
-- counts by link. Nil when it gave only coin.
local function topLink(tally)
  local top, most
  for link, quantity in pairs(tally.items or {}) do
    if not most or quantity > most or (quantity == most and link < top) then
      top, most = link, quantity
    end
  end
  return top
end

local function byValue(countField, idField)
  return function(a, b)
    if a.value ~= b.value then
      return a.value > b.value
    elseif a[countField] ~= b[countField] then
      return a[countField] > b[countField]
    end
    return a[idField] < b[idField]
  end
end

-- A session's (or stored session's) mobs as a list for its detail, most
-- valuable first: { npcID, kills, value, valuePerKill, coin, drops }.
-- A mob with loot but no kill, as from skinning alone, isn't one.
function Kills.mobList(session)
  local list = {}
  for npcID, tally in pairs(session.mobs or {}) do
    if tally.kills > 0 then
      local value = valueOf(tally, session.items)
      table.insert(list, {
        npcID = npcID, kills = tally.kills, value = value, valuePerKill = perKill(value, tally.kills),
        coin = tally.coin, drops = dropsOf(tally, session.items),
      })
    end
  end
  table.sort(list, byValue("kills", "npcID"))
  return list
end

-- Its nodes the same way: { objectID, count, value, valuePerNode, coin,
-- drops, topLink }.
function Kills.nodeList(session)
  local list = {}
  for objectID, tally in pairs(session.objects or {}) do
    local value = valueOf(tally, session.items)
    table.insert(list, {
      objectID = objectID, count = tally.count, value = value, valuePerNode = perKill(value, tally.count),
      coin = tally.coin, drops = dropsOf(tally, session.items), topLink = topLink(tally),
    })
  end
  table.sort(list, byValue("count", "objectID"))
  return list
end

-- The stored sessions of `history` followed by each current session of
-- `currentSessions` ({ ["Name-Realm"] = session }, as saved state keeps
-- them), shaped as far as mobRows and mobTotal read them, in order of
-- character, so that the Mobs section and the mob tooltip count the
-- kills of a session still going.
function Kills.withCurrent(history, currentSessions)
  local list = {}
  for _, stored in ipairs(history) do
    table.insert(list, stored)
  end
  local characters = {}
  for character in pairs(currentSessions or {}) do
    table.insert(characters, character)
  end
  table.sort(characters)
  for _, character in ipairs(characters) do
    local session = currentSessions[character]
    table.insert(list, {
      character = character, startZone = session.startZone, mobs = session.mobs, items = session.items,
    })
  end
  return list
end

-- The grouping key of sessions whose start zone is unknown.
local UNKNOWN = {}

-- Of a mob's zones, the one where a kill was worth most; equal values by
-- more kills, then by name, an unknown zone last.
local function bestZone(zones)
  local best
  for _, zone in pairs(zones) do
    zone.valuePerKill = perKill(zone.value, zone.kills)
    if not best
      or zone.valuePerKill > best.valuePerKill
      or (zone.valuePerKill == best.valuePerKill and (zone.kills > best.kills
        or (zone.kills == best.kills and (best.name == nil
          or (zone.name ~= nil and zone.name < best.name))))) then
      best = zone
    end
  end
  return best
end

-- One row per mob killed in the stored sessions of `history` that belong
-- to `character`, or of every one when it is nil: { npcID, kills,
-- sessions, value, valuePerKill, bestZone, bestValuePerKill }, bestZone
-- being the start zone where its kills were worth most (nil when unknown).
-- Most kills first, then by NPC ID. Sessions stored before kills were
-- counted have no mobs.
function Kills.mobRows(history, character)
  local rows, byNpc = {}, {}
  for _, stored in ipairs(history) do
    if character == nil or stored.character == character then
      for npcID, tally in pairs(stored.mobs or {}) do
        if tally.kills > 0 then
          local row = byNpc[npcID]
          if not row then
            row = { npcID = npcID, kills = 0, sessions = 0, value = 0, zones = {} }
            byNpc[npcID] = row
            table.insert(rows, row)
          end
          local value = valueOf(tally, stored.items)
          row.kills = row.kills + tally.kills
          row.sessions = row.sessions + 1
          row.value = row.value + value
          local key = stored.startZone or UNKNOWN
          local zone = row.zones[key]
          if not zone then
            zone = { name = stored.startZone, kills = 0, value = 0 }
            row.zones[key] = zone
          end
          zone.kills = zone.kills + tally.kills
          zone.value = zone.value + value
        end
      end
    end
  end
  for _, row in ipairs(rows) do
    row.valuePerKill = perKill(row.value, row.kills)
    local best = bestZone(row.zones)
    row.bestZone, row.bestValuePerKill = best.name, best.valuePerKill
    row.zones = nil
  end
  table.sort(rows, function(a, b)
    if a.kills ~= b.kills then
      return a.kills > b.kills
    end
    return a.npcID < b.npcID
  end)
  return rows
end

-- The kills of the mob with this NPC ID over every stored session in
-- `history`, of every character: { kills, value, valuePerKill }, kills 0
-- and valuePerKill nil when the history has none.
function Kills.mobTotal(history, npcID)
  local total = { kills = 0, value = 0 }
  for _, stored in ipairs(history) do
    local tally = stored.mobs and stored.mobs[npcID]
    if tally and tally.kills > 0 then
      total.kills = total.kills + tally.kills
      total.value = total.value + valueOf(tally, stored.items)
    end
  end
  total.valuePerKill = perKill(total.value, total.kills)
  return total
end

ns.Kills = Kills
