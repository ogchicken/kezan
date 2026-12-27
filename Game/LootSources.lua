-- In-game layer: tells the tracker where each loot window's loot comes
-- from, so that a session counts its kills, its gathering nodes and what
-- each mob was worth (Core/Kills.lua), and learns mobs' names.
--
-- On LOOT_READY it reads every slot: its item link, or that it is coin,
-- and its sources, the GUID and quantity pairs GetLootSourceInfo gives,
-- and passes them to tracker:lootSources. LOOT_READY can fire more than
-- once for one window, the first time before its slots arrive; the core
-- reads the same window again without counting anything twice. How the
-- window was opened is settled at its first read and kept until it
-- closes:
-- - fishing loot, "fishing": by IsFishingLoot where the client has it and
--   its answer is not secret, else by the player's Fishing cast within
--   FISHING_WINDOW_SECONDS, the bobber's life, when no mob is among the
--   window's sources. It counts
--   no node and no kill, the bobber being neither, and goes to the
--   session's fishing income;
-- - within a moment of the player's Pick Pocket cast, "pickpocket": its
--   loot counts but no kill, since the mob is still alive;
-- - within a moment of a Skinning, Mining or Herb Gathering cast,
--   "skinning", "mining" or "herbalism": a skinned corpse is no new kill,
--   and the session credits the loot to that profession (Core/Sources.lua).
-- Casts are told by spell name, so that every rank of a spell is one. A
-- slot whose source can't be read is passed with no GUID, so that a
-- fishing window's loot is credited whatever the game gives. A window
-- whose sources the game hid (secret GUIDs, as inside instances) is
-- reported once with tracker:hiddenLootWindow when it can be a corpse's:
-- not when a cast opened it, nor when it came from an item the player
-- just opened (Game/OpenedItems.lua).
--
-- Mob names: when the player targets or mouses over a mob, its name is
-- kept by NPC ID in KezanDB.mobNames, an optional table made on first use
-- (no schema change), unless the GUID or the name is secret.
--
-- For other modules:
--   ns.mobName(npcID) is the mob's name as last seen, or "NPC <id>" until
--     one is seen.

local _, ns = ...

local isSecret = ns.isSecret

-- How long after a cast its loot window can open, in seconds.
local CAST_WINDOW_SECONDS = 3
-- How long after a Fishing cast its window can open: the bobber lasts
-- about 20 seconds before it is clicked.
local FISHING_WINDOW_SECONDS = 30
-- How long after an item is opened a hidden window can be its loot.
local ITEM_WINDOW_SECONDS = 5

-- The spells whose cast marks the next window, by the ID of their first
-- rank, and how each marks it.
local MARKING_SPELLS = {
  { id = 921, how = ns.Kills.PICK_POCKET }, -- Pick Pocket
  { id = 8613, how = ns.Kills.SKINNING }, -- Skinning
  { id = 2575, how = ns.Kills.MINING }, -- Mining
  { id = 2366, how = ns.Kills.HERBALISM }, -- Herb Gathering
  { id = 7620, how = ns.Kills.FISHING }, -- Fishing
}

-- KezanDB.mobNames: { [npcID] = name }. Call it after ADDON_LOADED.
local function mobNames()
  return ns.savedTable("mobNames", {})
end

function ns.mobName(npcID)
  local name = ns.db and ns.db.mobNames and ns.db.mobNames[npcID]
  return name or ("NPC %d"):format(npcID)
end

-- Keeps the name of the mob `unit` is, when it is one and neither its
-- GUID nor its name is secret.
local function learnName(unit)
  if not ns.db then
    return
  end
  local guid = UnitGUID(unit)
  if isSecret(guid) or guid == nil then
    return
  end
  local kind, npcID = ns.Kills.source(guid)
  if kind ~= "mob" then
    return
  end
  local name = UnitName(unit)
  if isSecret(name) or name == nil or name == "" or name == UNKNOWNOBJECT then
    return
  end
  local names = mobNames()
  if names[npcID] ~= name then
    names[npcID] = name
    ns.changed("names")
  end
end

ns.on("PLAYER_TARGET_CHANGED", function()
  learnName("target")
end)

ns.on("UPDATE_MOUSEOVER_UNIT", function()
  learnName("mouseover")
end)

-- A spell's name, or nil when the client has no such spell or it came
-- back secret.
local function spellName(spellID)
  local name = C_Spell.GetSpellName(spellID)
  if isSecret(name) then
    return nil
  end
  return name
end

-- How a cast of each marking spell's name marks the next window:
-- { [name] = how }. A name is kept once the client gives it, since it can
-- load late; until then the spell is told by its ID alone.
local kindByName = {}

local function learnMarkingNames()
  for _, spell in ipairs(MARKING_SPELLS) do
    if not spell.name then
      spell.name = spellName(spell.id)
      if spell.name then
        kindByName[spell.name] = spell.how
      end
    end
  end
end

-- How a cast of this spell marks the next window (MARKING_SPELLS), or
-- nil. By name, so that a later rank counts, and by ID when the client
-- has no name for it.
local function castKind(spellID)
  learnMarkingNames()
  for _, spell in ipairs(MARKING_SPELLS) do
    if spellID == spell.id then
      return spell.how
    end
  end
  local name = spellName(spellID)
  return name and kindByName[name]
end

local lastCast -- { how, at }, the last cast that marks a window

ns.onPlayerSpellcast(function(_, spellID)
  if isSecret(spellID) then
    return
  end
  local how = castKind(spellID)
  if how then
    lastCast = { how = how, at = GetTime() }
  end
end)

local lastItemOpenedAt
ns.onItemOpened(function()
  lastItemOpenedAt = GetTime()
end)

-- Whether a mob is among `guids`, a set of readable GUIDs.
local function hasMob(guids)
  for guid in pairs(guids) do
    if ns.Kills.source(guid) == "mob" then
      return true
    end
  end
  return false
end

-- Whether the window opening now is fishing loot (see above).
local function isFishing(cast, guids)
  if IsFishingLoot then
    local fishing = IsFishingLoot()
    -- A secret answer tells nothing: the cast decides, as without it.
    if not isSecret(fishing) then
      return fishing == true
    end
  end
  return cast ~= nil and cast.how == ns.Kills.FISHING and GetTime() - cast.at <= FISHING_WINDOW_SECONDS
    and not hasMob(guids)
end

-- How the window opening now was opened (see above), nil when by no cast.
-- guids: the readable GUIDs of its first read.
local function windowHow(guids)
  local cast = lastCast
  if isFishing(cast, guids) then
    lastCast = nil
    return ns.Kills.FISHING
  end
  if cast and cast.how ~= ns.Kills.FISHING and GetTime() - cast.at <= CAST_WINDOW_SECONDS then
    lastCast = nil
    return cast.how
  end
  return nil
end

-- A number from the game, or nil when it is secret or no number.
local function readableNumber(value)
  if isSecret(value) or type(value) ~= "number" then
    return nil
  end
  return value
end

-- Adds a slot's sources, GetLootSourceInfo's GUID and quantity pairs, to
-- `sources`, and the readable GUIDs to `guids`; a slot none of whose
-- sources can be read, one source with no GUID. Returns whether any GUID
-- was secret.
local function addSources(sources, guids, link, isCoin, ...)
  local hidden, added = false, false
  for i = 1, select("#", ...), 2 do
    local guid, quantity = select(i, ...)
    if isSecret(guid) then
      hidden = true
    elseif type(guid) == "string" then
      guids[guid] = true
      added = true
      table.insert(sources, { guid = guid, link = link, coin = isCoin, quantity = readableNumber(quantity) })
    end
  end
  if not added and (link or isCoin) then
    table.insert(sources, { link = link, coin = isCoin })
  end
  return hidden
end

-- The open window's slots as sources, the set of GUIDs read, and whether
-- the game hid any source. Nil when the window has no slot yet.
local function readWindow()
  local slots = GetNumLootItems()
  if isSecret(slots) then
    return {}, {}, true
  elseif slots == 0 then
    return nil
  end
  local sources, guids, hidden = {}, {}, false
  for slot = 1, slots do
    local slotType = GetLootSlotType(slot)
    local link, isCoin
    if not isSecret(slotType) then
      if slotType == Enum.LootSlotType.Money then
        isCoin = true
      elseif slotType == Enum.LootSlotType.Item then
        local slotLink = GetLootSlotLink(slot)
        if type(slotLink) == "string" and not isSecret(slotLink) then
          link = slotLink
        end
      end
    end
    hidden = addSources(sources, guids, link, isCoin, GetLootSourceInfo(slot)) or hidden
  end
  return sources, guids, hidden
end

-- Whether two sets of GUIDs share one.
local function overlaps(a, b)
  for guid in pairs(a) do
    if b[guid] then
      return true
    end
  end
  return false
end

-- The open window: { how, decided, cast, guids, fromItem, at,
-- hiddenReported }, nil when none. A new window can open before
-- LOOT_CLOSED, so a read none of whose GUIDs the last one had starts a new
-- window; one whose reads gave no GUID yet is kept only for a moment, and
-- not past a newer marking cast.
local window

-- Whether the open window stands for the read now, its GUIDs `guids`.
local function isSameWindow(guids)
  if next(window.guids) ~= nil then
    return guids == nil or next(guids) == nil or overlaps(guids, window.guids)
  end
  local newerCast = lastCast ~= nil and lastCast.at > window.at
  return not newerCast and GetTime() - window.at <= CAST_WINDOW_SECONDS
end

-- A new window takes the item opened just before it, and a cast other
-- than Fishing made just before it, even while it is empty, so that
-- neither marks a later window. Fishing, which needs the window's GUIDs,
-- is told at its first read with slots.
local function newWindow()
  local fromItem = lastItemOpenedAt ~= nil and GetTime() - lastItemOpenedAt <= ITEM_WINDOW_SECONDS
  lastItemOpenedAt = nil
  local cast = lastCast
  if cast and cast.how ~= ns.Kills.FISHING and GetTime() - cast.at <= CAST_WINDOW_SECONDS then
    lastCast = nil
  else
    cast = nil
  end
  return { guids = {}, cast = cast, fromItem = fromItem, at = GetTime() }
end

ns.on("LOOT_READY", function()
  local tracker = ns.tracker
  if not tracker then
    return
  end
  local sources, guids, hidden = readWindow()
  if window and not isSameWindow(guids) then
    window = nil
  end
  if not window then
    window = newWindow()
  end
  if not sources then
    return
  end
  if not window.decided then
    window.decided = true
    window.how = window.cast and window.cast.how or windowHow(guids)
  end
  for guid in pairs(guids) do
    window.guids[guid] = true
  end
  local uncounted = tracker:lootSources(window.how, sources)
  -- Only a corpse's window can hide a kill: a window a cast opened, or an
  -- opened item's, holds none.
  if hidden and not window.hiddenReported and window.how == nil and not window.fromItem then
    window.hiddenReported = true
    uncounted = tracker:hiddenLootWindow() or uncounted
  end
  -- With no session running nothing counts, which the player is told at the
  -- third window or so (Core/Uncounted.lua, UI/Uncounted.lua).
  if uncounted then
    ns.sayLootUncounted()
  end
end)

ns.on("LOOT_CLOSED", function()
  window = nil
end)
