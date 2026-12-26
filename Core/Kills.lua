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
-- mob's value per kill. A skinning window adds its loot to the mob only
-- when the session already counted that corpse as a kill: a corpse the
-- player only skins may be anyone's kill. A fishing window counts no kill
-- and no node, whatever its sources: the bobber is no node.
--
-- Each window's loot also goes to its income source (Core/Sources.lua):
-- corpse loot to "mobs", a Pick Pocket to "pickpocket", a skinning
-- window to "skinning" (a counted kill's or not), a node to "herbalism"
-- or "mining" by the gathering cast that opened it, else to "nodes", and
-- a fishing window to "fishing".
--
-- What a window holds is not yet loot: the session counts loot when it
-- arrives, from the chat lines (ADR 0004). So reading a window counts the
-- kills and nodes and leaves one pending record per source and item (or
-- coin). Each loot or coin line the session counts then credits its
-- quantity to the pending records of that item, oldest first, and so to
-- the mob or node each came from; a coin line credits one read's coin
-- records only, split in proportion when it is a group share
-- (Kills.creditCoin). In a group that share can't be tied to its corpse:
-- the coin of a corpse a groupmate loots reaches the player as the same
-- "Your share of the loot is ..." line (LOOT_MONEY_SPLIT) as the coin of
-- the player's own, and the line names no corpse. So a groupmate's share
-- that arrives while a read of the player's waits for coin is credited
-- to that read's mobs or nodes, and the player's own share, coming after,
-- to the next read waiting or to the session alone. The session's raw
-- gold is right either way; only which mob or node has the coin can be
-- off, in a group. Loot that never arrives, such as an item left on the
-- corpse, credits nothing itself; but while its record waits, a line of
-- the same item from elsewhere, such as a won roll, is credited to it as
-- any other, so its mob or node may be given that unit. A line no record
-- matches is the session's alone: nothing is counted twice. A record
-- is pending for PENDING_SECONDS; reading the same window again replaces
-- its records rather than adding to them. A record all of whose loot
-- arrived stays until then, empty, so that a corpse opened again finds
-- it.
--
-- The corpse counter: a record is one source and one item, so the first
-- credit of a record is one more corpse, or node, that gave the item at
-- least once, whatever its quantity and however many slots held it. Each
-- tally keeps that count per item, `drops`, beside its units, `items`.
--
-- A session keeps, created as needed, so that a session from before has
-- none:
--   session.kills, session.nodes = <n>   -- totals
--   session.hiddenLootWindows = <n>  -- windows whose source the game hid
--   session.lootedGuids = { [guid] = { at, gave, seconds } } -- each
--     counted once; at the time it was last read, gave true once a corpse
--     gave its first item, so that a corpse with any drop is counted once,
--     seconds the active time it was counted at (nil in entries kept
--     before), so that its corpse goes in its quarter hour
--   session.gaveItems = { [guid .. "\n" .. item key] = <time> } -- each mob
--     or node that gave each item, so that a corpse looted again after its
--     record expired is no second drop
--   session.mobs = { [npcID] = { kills, coin, items = { [link] = <n> },
--     drops = { [link] = <n> }, opened = { [link] = <n> } } }
--   session.objects = { [objectID] = { count, coin, items, drops, opened } }
--     -- nodes
--   session.lastDropSource = { [link] = { kind, id, source } } -- the mob
--     or node (kind and id nil when none) and the income source last
--     credited each item; not kept in the history
-- and each mob tally its kills and drops per quarter hour of active
-- time, timeBuckets (Core/SessionTime.lua), which the tracker adds from
-- what Kills.read and Kills.creditDrop return.
-- lootedGuids and gaveItems are kept only for LOOTABLE_SECONDS after
-- the time they hold, as long as a corpse or node can still be looted,
-- and forgotten when a window is read, so that a long session's saved
-- state stays small; neither is kept in the history. An entry saved
-- before they held a time (true or "gave") takes the time of the next
-- read, so that a corpse looted just before the upgrade still counts
-- once.
-- A tally made before the corpse counter has no drops, and gets none:
-- readers count its units instead (Core/DropTables.lua).
-- items are keyed by the link session.items holds the item under, so a
-- mob's loot is valued with the session's own item values: re-valued on
-- refresh, frozen at stop, re-valued when the player re-prices. An item
-- opened from the session's loot, as a clam or an item disenchanted,
-- leaves the units the mob or node that gave it holds, `items`, for its
-- units opened, `opened` (Kills.removeItem), so that a mob's value never
-- counts more units than the session still holds, while the units it
-- gave (Kills.lootedUnits) and the corpses that gave them, `drops`, stay
-- what was looted. A tally made before `opened` was kept has none: its
-- units opened were lost.

local _, ns = ...

local Kills = {}

-- How long a source's loot waits for its chat line, in seconds. Lines
-- come within a moment of the item leaving the window, even when a
-- fast-loot addon closes the window first.
Kills.PENDING_SECONDS = 10

-- How long a corpse or node looted may still be looted again, in seconds:
-- the GUIDs looted and the items each gave are kept as long.
Kills.LOOTABLE_SECONDS = 30 * 60

-- How a loot window was opened, as the in-game layer tells it: by a
-- Pick Pocket, Skinning, Herb Gathering, Mining or Fishing cast. GATHERING
-- is a gathering cast of unknown profession, read as Skinning on a corpse.
Kills.PICK_POCKET = "pickpocket"
Kills.GATHERING = "gathering"
Kills.SKINNING = "skinning"
Kills.HERBALISM = "herbalism"
Kills.MINING = "mining"
Kills.FISHING = "fishing"

-- The income source (Core/Sources.lua) of a gathering window on a corpse,
-- and on a node, by how it was opened. A node opened otherwise is "nodes".
local GATHERED_FROM_MOB = {
  [Kills.GATHERING] = "skinning",
  [Kills.SKINNING] = "skinning",
  [Kills.HERBALISM] = "herbalism",
  [Kills.MINING] = "mining",
}
local GATHERED_FROM_NODE = {
  [Kills.HERBALISM] = "herbalism",
  [Kills.MINING] = "mining",
}

-- The key of a fishing window's records: its loot is one source's,
-- whatever GUIDs the game gives.
local FISHING_KEY = "fishing"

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
    entry = { [countField] = 0, coin = 0, items = {}, drops = {} }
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

-- Forgets the GUIDs looted, and the items each gave, longer than
-- LOOTABLE_SECONDS before `now`. An entry saved before they held a time
-- is given `now`.
local function forgetOld(session, now)
  local looted = session.lootedGuids or {}
  for guid, entry in pairs(looted) do
    if type(entry) ~= "table" then
      looted[guid] = { at = now, gave = entry == "gave" or nil }
    elseif type(entry.at) ~= "number" or now - entry.at > Kills.LOOTABLE_SECONDS then
      looted[guid] = nil
    end
  end
  local gave = session.gaveItems or {}
  for key, at in pairs(gave) do
    if type(at) ~= "number" then
      gave[key] = now
    elseif now - at > Kills.LOOTABLE_SECONDS then
      gave[key] = nil
    end
  end
end

-- Counts a GUID read in a window at `now` as a kill or a node, once per
-- session; a new kill's NPC ID goes on `killed`, and the session's active
-- time then (`seconds`, nil when not given) is kept with it, so that its
-- corpse goes in the kill's quarter hour. Returns the kind of tally its
-- loot goes to, "mob", "node" or nil when none, and its income source.
local function count(session, kind, id, guid, how, killed, now, seconds)
  session.lootedGuids = session.lootedGuids or {}
  local seen = session.lootedGuids[guid]
  if kind == "mob" then
    if how == Kills.PICK_POCKET then
      return nil, "pickpocket"
    elseif GATHERED_FROM_MOB[how] then
      if seen then
        seen.at = now
      end
      return seen and "mob" or nil, GATHERED_FROM_MOB[how]
    end
  end
  if seen then
    seen.at = now
  else
    session.lootedGuids[guid] = { at = now, seconds = seconds }
    local tally = tallyOf(session, kind, id)
    if kind == "mob" then
      tally.kills = tally.kills + 1
      session.kills = (session.kills or 0) + 1
      table.insert(killed, id)
    else
      tally.count = tally.count + 1
      session.nodes = (session.nodes or 0) + 1
    end
  end
  if kind == "mob" then
    return "mob", "mobs"
  end
  return "node", GATHERED_FROM_NODE[how] or "nodes"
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

-- The record of this source, item (or coin) and income source: a Pick
-- Pocket's records and the corpse's are not the same.
local function findRecord(pending, guid, waitsFor, income)
  for _, record in ipairs(pending) do
    if record.guid == guid and record.waitsFor == waitsFor and record.source == income then
      return record
    end
  end
  return nil
end

-- The income source of a window a cast opened, whatever its source:
-- Pick Pocket, Skinning, Herb Gathering and Mining tell it themselves.
local INCOME_BY_CAST = {
  [Kills.PICK_POCKET] = "pickpocket",
  [Kills.SKINNING] = "skinning",
  [Kills.HERBALISM] = "herbalism",
  [Kills.MINING] = "mining",
}

-- Where a source read in a window gives its loot: the key of its records
-- (its GUID), the kind and ID of its tally (kind nil when none) and its
-- income source; nil when it gives none, as an opened item's. A source the
-- game hid (guid nil) in a window one of those casts opened gives its
-- loot to the cast's income source, with no tally.
local function sortOut(session, how, source, killed, now, seconds)
  if how == Kills.FISHING then
    return FISHING_KEY, nil, nil, "fishing"
  end
  local kind, id = Kills.source(source.guid)
  if not kind then
    if source.guid == nil and INCOME_BY_CAST[how] then
      return "hidden\n" .. how, nil, nil, INCOME_BY_CAST[how]
    end
    return nil
  end
  local tallyKind, income = count(session, kind, id, source.guid, how, killed, now, seconds)
  return source.guid, tallyKind, tallyKind and id, income
end

-- A loot window read while `session` runs, at `now`: counts its kills and
-- nodes and leaves its loot pending in `pending`, the tracker's list of
-- records (not saved: a reload drops what is pending). how: nil for a
-- window the player looted, or one of Kills.PICK_POCKET, GATHERING,
-- SKINNING, HERBALISM, MINING and FISHING (see above). sources: one entry
-- per source of each slot, { guid, link, coin, quantity }: guid nil when
-- the slot's source could not be read; link the slot's item link, or nil
-- when it is coin (coin true) or could not be read; quantity the units,
-- or the copper, that source gave, nil when unknown. A window may hold
-- several sources, each slot's credited to its own; a fishing window's
-- are one. seconds, optional: the session's active time now, kept with
-- each kill (see count). Returns the NPC IDs of the kills it counted, one
-- per kill, in the order read.
function Kills.read(session, pending, how, sources, now, seconds)
  prune(pending, session, now)
  forgetOld(session, now)
  local killed = {}
  -- The quantities of this read, added up by source and item: a source
  -- may give one item in two slots.
  local read, order = {}, {}
  -- Which read each record was last left by, for the coin line that
  -- credits the read's coin as one (Kills.creditCoin).
  local token = {}
  for _, source in ipairs(sources) do
    local guid, kind, id, income = sortOut(session, how, source, killed, now, seconds)
    if guid then
      local waitsFor = source.coin and COIN or (source.link and ns.ItemLinks.sameItemKey(source.link))
      if waitsFor then
        local key = guid .. "\n" .. waitsFor
        local entry = read[key]
        if not entry then
          entry = { guid = guid, kind = kind, id = id, source = income, waitsFor = waitsFor, quantity = 0 }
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
    local record = findRecord(pending, entry.guid, entry.waitsFor, entry.source)
    if record then
      record.quantity, record.at, record.read = entry.quantity, now, token
    else
      entry.session, entry.at, entry.read = session, now, token
      table.insert(pending, entry)
    end
  end
  return killed
end

-- A loot window whose sources the game hid (secret GUIDs): its loot
-- counts, but whose it was can't be told.
function Kills.hiddenWindow(session)
  session.hiddenLootWindows = (session.hiddenLootWindows or 0) + 1
end

-- Credits `amount` to the records waiting for `waitsFor`, oldest first;
-- give(record, tally, taken) adds to the record's tally (nil when it has
-- none) and its source. A record of unknown quantity takes all that is
-- left. A record emptied stays, with quantity 0, until pruned.
local function credit(session, pending, waitsFor, amount, now, give)
  prune(pending, session, now)
  for _, record in ipairs(pending) do
    if amount <= 0 then
      break
    end
    if record.waitsFor == waitsFor and record.quantity ~= 0 then
      local taken = record.quantity and math.min(record.quantity, amount) or amount
      give(record, record.kind and tallyOf(session, record.kind, record.id), taken)
      record.credited = true
      amount = amount - taken
      record.quantity = (record.quantity or taken) - taken
    end
  end
end

-- A drop the session counted: `quantity` units of the item with this
-- link, held in session.items under `heldLink`. The first credit of a
-- record is one more corpse or node that gave the item, unless that
-- source gave it before, its record since expired; only loot that goes to
-- a mob's or node's tally counts here, so a Pick Pocket's never does. Returns what it
-- credited, a list, empty when no record waited for the item: { kind,
-- id, source, newDrop, newCorpse } per record, kind and id its tally's
-- (nil when none), source its income source, newDrop true on the
-- record's first credit, newCorpse true when a corpse killed gave its
-- first item (from its own loot, income source "mobs"), and killedAt the
-- active time its kill was counted at, when kept.
function Kills.creditDrop(session, pending, link, heldLink, quantity, now)
  local credits = {}
  local itemKey = ns.ItemLinks.sameItemKey(link)
  credit(session, pending, itemKey, quantity, now, function(record, tally, taken)
    local newDrop = not record.credited
    -- Only a record whose loot goes to a tally counts drops: a Pick
    -- Pocket's item is no drop of the corpse looted later.
    if newDrop and record.guid and record.kind then
      local key = record.guid .. "\n" .. itemKey
      session.gaveItems = session.gaveItems or {}
      newDrop = not session.gaveItems[key]
      session.gaveItems[key] = now
    end
    local newCorpse = false
    local looted = session.lootedGuids and record.guid and session.lootedGuids[record.guid]
    if record.kind == "mob" and record.source == "mobs" and type(looted) == "table" and not looted.gave then
      looted.gave = true
      newCorpse = true
    end
    table.insert(credits, {
      kind = record.kind, id = record.id, source = record.source, newDrop = newDrop,
      newCorpse = newCorpse, killedAt = type(looted) == "table" and looted.seconds or nil,
    })
    if tally then
      tally.items[heldLink] = (tally.items[heldLink] or 0) + taken
      if tally.drops and newDrop then
        tally.drops[heldLink] = (tally.drops[heldLink] or 0) + 1
      end
    end
    ns.Sources.addItem(session, record.source, heldLink, taken)
    session.lastDropSource = session.lastDropSource or {}
    session.lastDropSource[heldLink] = { kind = record.kind, id = record.id, source = record.source }
  end)
  return credits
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

-- Moves one unit of the item held under `link` from a tally's units held
-- to its units opened. The corpses that gave it, its drops, stay.
local function takeUnit(tally, link)
  tally.items[link] = tally.items[link] > 1 and tally.items[link] - 1 or nil
  tally.opened = tally.opened or {}
  tally.opened[link] = (tally.opened[link] or 0) + 1
end

-- The units of each item a mob's or node's tally gave, opened since or
-- not: { [link] = <n> }, by the link the session holds it under, each
-- item its corpses gave listed even when its units are unknown (0).
function Kills.lootedUnits(tally)
  local units = {}
  for link, quantity in pairs(tally.items or {}) do
    units[link] = quantity
  end
  for link, quantity in pairs(tally.opened or {}) do
    units[link] = (units[link] or 0) + quantity
  end
  for link in pairs(tally.drops or {}) do
    units[link] = units[link] or 0
  end
  return units
end

-- A unit of the item the session held under `link` has left it, opened
-- (see Items.remove). While the mobs and nodes were credited more units
-- than the session still holds, one leaves the mob or node last credited
-- the item, else the one holding most units of it, mobs first. A unit no
-- mob or node gave, as a won roll, so leaves none of theirs. The income
-- sources are kept the same way (Sources.removeItem).
function Kills.removeItem(session, link)
  local held = session.items and session.items[link]
  local quantity = held and held.quantity or 0
  local last = session.lastDropSource and session.lastDropSource[link]
  local excess = creditedUnits(session, link) - quantity
  while excess > 0 do
    local list
    if last and last.kind == "mob" then
      list = session.mobs
    elseif last and last.kind == "node" then
      list = session.objects
    end
    local tally = list and list[last.id]
    if not tally or (tally.items[link] or 0) == 0 then
      tally = mostHolding(session.mobs, link) or mostHolding(session.objects, link)
    end
    takeUnit(tally, link)
    excess = excess - 1
  end
  ns.Sources.removeItem(session, link, quantity, last and last.source)
end

-- The coin records of the oldest read still waiting for coin, the
-- copper they wait for added up, and whether any waits for an unknown
-- amount.
local function oldestCoinRead(pending)
  local records, total, unknown = {}, 0, false
  local read
  for _, record in ipairs(pending) do
    if record.waitsFor == COIN and record.quantity ~= 0 then
      read = read or record.read
      if record.read == read then
        table.insert(records, record)
        if record.quantity == nil then
          unknown = true
        else
          total = total + record.quantity
        end
      end
    end
  end
  return records, total, unknown
end

-- Coin the session counted as raw gold. A window's coin comes in one
-- line, its corpses' together, so the line credits the coin records of
-- the oldest read still waiting for coin and empties them all: in a
-- group the line is only the player's share, and the rest never comes.
-- A share smaller than the read's coin is split between its records in
-- proportion, in whole copper that adds up to the line; otherwise each
-- record takes its own, oldest first, one of unknown amount all that is
-- left. Copper left over, as from a line no read waited for, is the
-- session's alone.
function Kills.creditCoin(session, pending, copper, now)
  prune(pending, session, now)
  local records, total, unknown = oldestCoinRead(pending)
  local proportional = not unknown and copper < total
  local left, before = copper, 0
  for _, record in ipairs(records) do
    local taken
    if proportional then
      local upTo = before + record.quantity
      taken = math.floor(copper * upTo / total) - math.floor(copper * before / total)
      before = upTo
    else
      taken = record.quantity and math.min(record.quantity, left) or left
      left = left - taken
    end
    if taken > 0 then
      if record.kind then
        local tally = tallyOf(session, record.kind, record.id)
        tally.coin = tally.coin + taken
      end
      ns.Sources.addCoin(session, record.source, taken)
    end
    record.credited = true
    record.quantity = 0
  end
end

-- The entry `items` (a session's looted items, see Core/Items.lua) hold
-- the item with this link under, or nil: by the link itself, else by any
-- link of the same item. Also read by Core/Sources.lua and
-- Core/DropTables.lua.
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

-- The costs per kill and net per kill of figures holding kills,
-- valuePerKill, spent and consumedValue: the session's costs (spending
-- and consumables used) over its kills, in whole copper, and the value
-- per kill less them. Both nil with no kills, or when the costs are
-- unknown, as for a session stored before spending was counted.
local function netFigures(figures)
  if not figures.valuePerKill or (figures.spent == nil and figures.consumedValue == nil) then
    return nil, nil
  end
  local costsPerKill = perKill((figures.spent or 0) + (figures.consumedValue or 0), figures.kills)
  return costsPerKill, figures.valuePerKill - costsPerKill
end

-- Adds the kill figures of `session` over `seconds` of active time to
-- `figures`, which hold its spent and consumedValue already, and returns
-- them: kills, killsPerHour, valuePerKill (the loot value and coin of
-- the mobs killed, per kill; nil with no kills), costsPerKill and
-- netPerKill (see netFigures), nodes and hiddenLootWindows. A session
-- from before kills were counted counts from 0.
function Kills.addFigures(figures, session, seconds)
  local kills = session.kills or 0
  figures.kills = kills
  figures.killsPerHour = ns.Money.perHour(kills, seconds)
  figures.valuePerKill = perKill(mobsValue(session), kills)
  figures.costsPerKill, figures.netPerKill = netFigures(figures)
  figures.nodes = session.nodes or 0
  figures.hiddenLootWindows = session.hiddenLootWindows or 0
  return figures
end

-- Works out a stored session's value per kill, costs per kill and net
-- per kill again from its items and costs, as after re-pricing. A
-- session stored before kills were counted has none; one stored before
-- net per kill (#74) gains it here.
function Kills.revalue(stored)
  if stored.kills ~= nil then
    stored.valuePerKill = perKill(mobsValue(stored), stored.kills)
    stored.costsPerKill, stored.netPerKill = netFigures(stored)
  end
end

local function copyCounts(counts)
  if not counts then
    return nil
  end
  local copy = {}
  for link, quantity in pairs(counts) do
    copy[link] = quantity
  end
  return copy
end

local function copyTallies(tallies, countField)
  local copy = {}
  for id, tally in pairs(tallies or {}) do
    copy[id] = {
      [countField] = tally[countField], coin = tally.coin, items = copyCounts(tally.items),
      drops = copyCounts(tally.drops), opened = copyCounts(tally.opened),
      timeBuckets = ns.SessionTime.copy(tally.timeBuckets),
    }
  end
  return copy
end

-- What the history keeps of a session's mobs and nodes: copies of its
-- tallies, drops, units opened and time buckets included (none for a
-- tally made before them), its GUIDs left out.
function Kills.store(stored, session)
  stored.mobs = copyTallies(session.mobs, "kills")
  stored.objects = copyTallies(session.objects, "count")
end

-- A tally's items as { link, quantity, value, doubt }, most valuable first,
-- then by link. doubt: why the price needs a check (Core/PriceDoubt.lua), nil
-- when it doesn't.
local function dropsOf(tally, items)
  local list = {}
  for link, quantity in pairs(tally.items or {}) do
    local entry = heldEntry(items or {}, link)
    table.insert(list, {
      link = link, quantity = quantity, value = entry and quantity * entry.itemValue or 0,
      doubt = entry and entry.doubt,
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

-- The link of the item a node gave most units of, opened since or not
-- (Kills.lootedUnits), for naming it; equal counts by link. Nil when it
-- gave only coin.
local function topLink(tally)
  local top, most
  for link, quantity in pairs(Kills.lootedUnits(tally)) do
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

-- The value per kill of one of a session's mobs, as mobList has it, without
-- working out the others; nil when it has no kill.
function Kills.valuePerKill(session, npcID)
  local tally = session.mobs and session.mobs[npcID]
  if not tally or tally.kills <= 0 then
    return nil
  end
  return perKill(valueOf(tally, session.items), tally.kills)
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
-- them) and each one set aside (`setAside`, kept the same way, optional;
-- see Core/SetAside.lua), shaped as far as mobRows, mobTotal,
-- Core/DropTables.lua, Core/SessionTime.lua and Core/Watch.lua read them,
-- in order of character, the current one first, so that the Mobs and Nodes
-- sections and the mob tooltip count the kills and nodes of a session that
-- has not stopped: its kills, its spending and the value of its
-- consumables used now among them. activeTimeOf(session), optional, gives
-- such a session's active time now; without it, it has none.
function Kills.withCurrent(history, currentSessions, activeTimeOf, setAside)
  local list = {}
  for _, stored in ipairs(history) do
    table.insert(list, stored)
  end
  local unstopped = {}
  for place, sessions in ipairs({ currentSessions or {}, setAside or {} }) do
    for character, session in pairs(sessions) do
      table.insert(unstopped, { character = character, session = session, place = place })
    end
  end
  table.sort(unstopped, function(a, b)
    if a.character ~= b.character then
      return a.character < b.character
    end
    return a.place < b.place
  end)
  for _, each in ipairs(unstopped) do
    local character, session = each.character, each.session
    local spent = 0
    for _, copper in pairs(session.spending or {}) do
      spent = spent + copper
    end
    table.insert(list, {
      character = character, startZone = session.startZone, startedAt = session.startedAt,
      mobs = session.mobs, objects = session.objects, sources = session.sources,
      items = session.items, activeTime = activeTimeOf and activeTimeOf(session) or 0,
      kills = session.kills, spent = spent, consumedValue = ns.Items.value(session.consumed),
      doubtful = ns.PriceDoubt.isInDoubt(session) or nil,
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

-- The share of a session's costs (spending and consumables used) a tally
-- of `kills` carries: the costs times its kills over the session's kills.
-- Not rounded, so that shares add up exactly. 0 when the session has no
-- costs or no kills counted; nil when its costs are unknown, as for a
-- session stored before spending was counted.
local function costsShare(stored, kills)
  if stored.spent == nil and stored.consumedValue == nil then
    return nil
  end
  local sessionKills = stored.kills
  if not sessionKills or sessionKills <= 0 then
    return 0
  end
  return ((stored.spent or 0) + (stored.consumedValue or 0)) * kills / sessionKills
end

-- Adds what a tally's items are worth to `gave`, by item. Returns what the
-- tally is worth, as valueOf does.
local function addGiven(gave, tally, items)
  local total = tally.coin or 0
  items = items or {}
  for link, quantity in pairs(tally.items or {}) do
    local entry = items[link] or heldEntry(items, link)
    local value = entry and quantity * entry.itemValue or 0
    gave[link] = (gave[link] or 0) + value
    total = total + value
  end
  return total
end

-- The item of `gave` worth most, equal ones by link; nil with none worth
-- anything.
local function mostGiven(gave)
  local best, most = nil, 0
  for link, value in pairs(gave) do
    if value > most or value == most and best and link < best then
      best, most = link, value
    end
  end
  return best
end

-- What sessions add up to for each mob they killed, with none added yet:
-- { list, byNpc }, the same totals in both, each { npcID, kills, sessions,
-- value, toCheck, sure, unsure }: toCheck how many of the sessions rest on a
-- price to check (Core/PriceDoubt.lua), 0 for none; sure what the rates per
-- kill are made of (newSums), without those sessions; and unsure the same of
-- those alone, nil with none, for a mob no other session killed. Read as one
-- row per mob by Kills.rowsOfMobs. The tracker keeps the history's between
-- reads (Core/HistoryIndex.lua).
function Kills.newMobTotals()
  return { list = {}, byNpc = {} }
end

local function newSums()
  return { kills = 0, value = 0, costs = 0, costedKills = 0, zones = {}, gave = {} }
end

-- Adds a session's tally of a mob to such sums. Returns what it is worth.
local function addToSums(sums, session, tally)
  local value = addGiven(sums.gave, tally, session.items)
  sums.kills = sums.kills + tally.kills
  sums.value = sums.value + value
  local share = costsShare(session, tally.kills)
  if share then
    sums.costs = sums.costs + share
    sums.costedKills = sums.costedKills + tally.kills
  end
  local key = session.startZone or UNKNOWN
  local zone = sums.zones[key]
  if not zone then
    zone = { name = session.startZone, kills = 0, value = 0 }
    sums.zones[key] = zone
  end
  zone.kills = zone.kills + tally.kills
  zone.value = zone.value + value
  return value
end

-- Adds a session's mobs, stored or as withCurrent gives it, to mob totals.
function Kills.addMobs(totals, session)
  for npcID, tally in pairs(session.mobs or {}) do
    if tally.kills > 0 then
      local total = totals.byNpc[npcID]
      if not total then
        total = { npcID = npcID, kills = 0, sessions = 0, value = 0, toCheck = 0, sure = newSums() }
        totals.byNpc[npcID] = total
        table.insert(totals.list, total)
      end
      total.kills = total.kills + tally.kills
      total.sessions = total.sessions + 1
      if session.doubtful then
        total.toCheck = total.toCheck + 1
        total.unsure = total.unsure or newSums()
      end
      total.value = total.value + addToSums(session.doubtful and total.unsure or total.sure, session, tally)
      total.row = nil
    end
  end
end

local function shallowCopy(from)
  local copy = {}
  for key, value in pairs(from) do
    copy[key] = value
  end
  return copy
end

local function copySums(sums)
  local copy = shallowCopy(sums)
  copy.gave, copy.zones = shallowCopy(sums.gave), {}
  for key, zone in pairs(sums.zones) do
    copy.zones[key] = shallowCopy(zone)
  end
  return copy
end

-- Mob totals with those of `sessions` added, `totals` staying as it is: only
-- the mobs these sessions killed are copied, the others are the same.
function Kills.withMobsOf(totals, sessions)
  local isTheirs = {}
  for _, session in ipairs(sessions) do
    for npcID in pairs(session.mobs or {}) do
      isTheirs[npcID] = true
    end
  end
  local all = Kills.newMobTotals()
  for index, total in ipairs(totals.list) do
    if isTheirs[total.npcID] then
      total = shallowCopy(total)
      total.sure, total.unsure = copySums(total.sure), total.unsure and copySums(total.unsure)
    end
    all.list[index], all.byNpc[total.npcID] = total, total
  end
  for _, session in ipairs(sessions) do
    Kills.addMobs(all, session)
  end
  return all
end

-- A mob's total as its row, worked out once until more is added to it.
local function rowOfMob(total)
  if not total.row then
    local sums = total.sure.kills > 0 and total.sure or total.unsure
    local best = bestZone(sums.zones)
    local valuePerKill = perKill(sums.value, sums.kills)
    total.row = {
      npcID = total.npcID, kills = total.kills, sessions = total.sessions, value = total.value,
      toCheck = total.toCheck,
      valuePerKill = valuePerKill, bestZone = best.name, bestValuePerKill = best.valuePerKill,
      bestLink = mostGiven(sums.gave),
      netPerKill = sums.costedKills > 0 and valuePerKill - math.floor(sums.costs / sums.costedKills) or nil,
    }
  end
  return shallowCopy(total.row)
end

-- Mob totals as one row per mob: { npcID, kills, sessions, value,
-- valuePerKill, netPerKill, bestZone, bestValuePerKill, bestLink, toCheck },
-- toCheck how many of the sessions rest on a price to check, 0 for none: the
-- figures per kill and the best ones leave those out, unless no other session
-- killed it; bestLink being the item it gave most value of (nil when it
-- gave none worth anything), bestZone the start zone where its kills were worth most (nil
-- when unknown), netPerKill the value per kill less the costs per kill
-- it carries: each session's costs shared out over its kills (see
-- costsShare), over the kills of the sessions whose costs are known; nil
-- when none of its sessions' are, as netFigures. Most kills first, then
-- by NPC ID.
function Kills.rowsOfMobs(totals)
  local rows = {}
  for index, total in ipairs(totals.list) do
    rows[index] = rowOfMob(total)
  end
  table.sort(rows, function(a, b)
    if a.kills ~= b.kills then
      return a.kills > b.kills
    end
    return a.npcID < b.npcID
  end)
  return rows
end

-- One row per mob killed (Kills.rowsOfMobs) in the stored sessions of
-- `history`. Sessions stored before kills were counted have no mobs.
function Kills.mobRows(history)
  local totals = Kills.newMobTotals()
  for _, stored in ipairs(history) do
    Kills.addMobs(totals, stored)
  end
  return Kills.rowsOfMobs(totals)
end

-- The kills of the mob with this NPC ID over every stored session in
-- `history`, of every character: { kills, value, valuePerKill, isToCheck },
-- kills 0 and valuePerKill nil when the history has none. The value per kill
-- leaves out sessions with a price to check, as a row's (Kills.rowsOfMobs);
-- isToCheck when they are all there is.
function Kills.mobTotal(history, npcID)
  local total = { kills = 0, value = 0 }
  local sureKills, sureValue = 0, 0
  for _, stored in ipairs(history) do
    local tally = stored.mobs and stored.mobs[npcID]
    if tally and tally.kills > 0 then
      local value = valueOf(tally, stored.items)
      total.kills = total.kills + tally.kills
      total.value = total.value + value
      if not stored.doubtful then
        sureKills, sureValue = sureKills + tally.kills, sureValue + value
      end
    end
  end
  total.valuePerKill = perKill(sureValue, sureKills) or perKill(total.value, total.kills)
  total.isToCheck = total.kills > 0 and sureKills == 0
  return total
end

Kills.heldEntry = heldEntry

ns.Kills = Kills
