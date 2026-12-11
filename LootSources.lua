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
-- - within a moment of the player's Pick Pocket cast, "pickpocket": its
--   loot counts but no kill, since the mob is still alive;
-- - within a moment of a Skinning, Mining or Herb Gathering cast,
--   "gathering": a skinned corpse is no new kill;
-- - fishing loot is left out: the bobber is no node.
-- Casts are told by spell name, so that every rank of a spell is one. A
-- window whose sources the game hid (secret GUIDs, as inside instances)
-- is reported once with tracker:hiddenLootWindow, unless it was a Pick
-- Pocket or came from an item the player just opened (OpenedItems.lua).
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
-- How long after an item is opened a hidden window can be its loot.
local ITEM_WINDOW_SECONDS = 5

-- The spells whose cast marks the next window, by the ID of their first
-- rank: Pick Pocket, then the gathering professions.
local PICK_POCKET_SPELL_ID = 921
local GATHERING_SPELL_IDS = {
  8613, -- Skinning
  2575, -- Mining
  2366, -- Herb Gathering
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
  mobNames()[npcID] = name
end

ns.on("PLAYER_TARGET_CHANGED", function()
  learnName("target")
end)

ns.on("UPDATE_MOUSEOVER_UNIT", function()
  learnName("mouseover")
end)

-- A spell's name, or nil when the client has no such spell.
local function spellName(spellID)
  local name = C_Spell.GetSpellName(spellID)
  if isSecret(name) then
    return nil
  end
  return name
end

-- How a cast of this spell marks the next window: "pickpocket",
-- "gathering", or nil. By name, so that a later rank counts, and by ID
-- when the client has no name for it.
local function castKind(spellID)
  local name = spellName(spellID)
  local function isSpell(id)
    return spellID == id or (name ~= nil and name == spellName(id))
  end
  if isSpell(PICK_POCKET_SPELL_ID) then
    return ns.Kills.PICK_POCKET
  end
  for _, id in ipairs(GATHERING_SPELL_IDS) do
    if isSpell(id) then
      return ns.Kills.GATHERING
    end
  end
  return nil
end

local lastCast -- { how, at }, the last cast that marks a window

ns.on("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
  if isSecret(unit) or isSecret(spellID) or unit ~= "player" then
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

-- How the window opening now was opened (see above), or "fishing".
local function windowHow()
  local fishing = IsFishingLoot()
  if not isSecret(fishing) and fishing then
    return "fishing"
  end
  local cast = lastCast
  if cast and GetTime() - cast.at <= CAST_WINDOW_SECONDS then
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
-- `sources`, and the readable GUIDs to `guids`. Returns whether any GUID
-- was secret.
local function addSources(sources, guids, link, isCoin, ...)
  local hidden = false
  for i = 1, select("#", ...), 2 do
    local guid, quantity = select(i, ...)
    if isSecret(guid) then
      hidden = true
    elseif type(guid) == "string" then
      guids[guid] = true
      table.insert(sources, { guid = guid, link = link, coin = isCoin, quantity = readableNumber(quantity) })
    end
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

-- The open window: { how, guids, hiddenReported }, nil when none. A new
-- window can open before LOOT_CLOSED, so a read none of whose GUIDs the
-- last one had starts a new window.
local window

ns.on("LOOT_READY", function()
  local tracker = ns.tracker
  if not tracker then
    return
  end
  local sources, guids, hidden = readWindow()
  if not sources then
    return
  end
  if window and next(guids) ~= nil and next(window.guids) ~= nil and not overlaps(guids, window.guids) then
    window = nil
  end
  if not window then
    window = { how = windowHow(), guids = {} }
  end
  for guid in pairs(guids) do
    window.guids[guid] = true
  end
  if window.how == "fishing" then
    return
  end
  tracker:lootSources(window.how, sources)
  local fromItem = lastItemOpenedAt and GetTime() - lastItemOpenedAt <= ITEM_WINDOW_SECONDS
  if hidden and not window.hiddenReported and window.how ~= ns.Kills.PICK_POCKET and not fromItem then
    window.hiddenReported = true
    tracker:hiddenLootWindow()
  end
end)

ns.on("LOOT_CLOSED", function()
  window = nil
end)
