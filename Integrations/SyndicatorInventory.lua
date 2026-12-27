-- In-game layer: other characters' inventories from Syndicator, for net
-- worth (ADR 0001's rules: an optional addon, read through its public API
-- only, every call checked and wrapped in pcall, none of its code here).
--
-- Kezan calls Syndicator.API.GetAllCharacters() for the characters it
-- knows, and Syndicator.API.GetByCharacterFullName(name) (GetCharacter on
-- older versions) for each one's record, and asks IsReady() first where
-- it exists. Syndicator.CallbackRegistry tells Kezan when its bags or
-- mail change ("BagCacheUpdate", "MailCacheUpdate", "Ready"). The record
-- is read defensively, as anything Syndicator gives may be missing or
-- shaped otherwise: its `details` (faction, className, hidden), its
-- `money`, its `bags` and `bank` as lists of containers of slots, its
-- `bankTabs` as a list of tabs with `slots`, and its `mail` as a list of
-- items. A slot gives `itemID`, `itemCount`, `itemLink` and `isBound`.
-- Something that can't be read is left out, never an error. Syndicator
-- makes every character with an empty bank, bank tabs and mail, so a
-- group with no slot at all is no data, and Kezan's own reading of it
-- stands. A character the player hid in Syndicator (details.hidden, or
-- details.show.inventory false in newer versions) is left out.
--
-- For other modules:
--   ns.syndicatorCharacters() returns the characters Syndicator knows, as
--     Core/NetWorth.lua's report takes them, or nil when Syndicator is
--     not loaded or not ready.

local _, ns = ...

local CALLBACK_EVENTS = { "Ready", "BagCacheUpdate", "MailCacheUpdate" }

-- Syndicator's API table and the function that reads one character, or
-- nil when either is missing.
local function api()
  local syndicator = Syndicator
  if type(syndicator) ~= "table" or type(syndicator.API) ~= "table" then
    return nil
  end
  local syndicatorApi = syndicator.API
  local getCharacter = syndicatorApi.GetByCharacterFullName or syndicatorApi.GetCharacter
  if type(syndicatorApi.GetAllCharacters) ~= "function" or type(getCharacter) ~= "function" then
    return nil
  end
  return syndicatorApi, getCharacter
end

local function isReady(syndicatorApi)
  if type(syndicatorApi.IsReady) ~= "function" then
    return true
  end
  local ok, ready = pcall(syndicatorApi.IsReady)
  return ok and ready == true
end

-- Whether this is a number to count with: not nan, nor endless.
local function isFinite(value)
  return type(value) == "number" and value - value == 0
end

-- Adds a list of slots to a holding.
local function addSlots(holding, slots)
  if type(slots) ~= "table" then
    return
  end
  for _, slot in pairs(slots) do
    if type(slot) == "table" and isFinite(slot.itemID) then
      local count = isFinite(slot.itemCount) and slot.itemCount or 1
      local link = type(slot.itemLink) == "string" and slot.itemLink or nil
      ns.NetWorth.addStack(holding, slot.itemID, count, slot.isBound == true, link)
    end
  end
end

-- Whether a list of slots has any slot, empty or not: a container
-- Syndicator has seen.
local function hasSlots(slots)
  return type(slots) == "table" and next(slots) ~= nil
end

-- A holding of every slot in a list of containers, each a list of slots,
-- or of tabs, each with its `slots`; nil when no container or tab has a
-- slot, as for a bank Syndicator never saw.
local function holdingOf(containers, tabs)
  local holding, seen = ns.NetWorth.newHolding(), false
  for _, container in pairs(type(containers) == "table" and containers or {}) do
    seen = seen or hasSlots(container)
    addSlots(holding, container)
  end
  for _, tab in pairs(type(tabs) == "table" and tabs or {}) do
    if type(tab) == "table" then
      seen = seen or hasSlots(tab.slots)
      addSlots(holding, tab.slots)
    end
  end
  return seen and holding or nil
end

-- The mail's holding, nil with no mail item: an empty list can't tell a
-- mailbox seen empty from one never seen.
local function mailHolding(mail)
  if not hasSlots(mail) then
    return nil
  end
  local holding = ns.NetWorth.newHolding()
  addSlots(holding, mail)
  return holding
end

-- Whether the player hid this character in Syndicator.
local function isHidden(details)
  local show = details.show
  return details.hidden == true or (type(show) == "table" and show.inventory == false)
end

-- One character's record as the report takes it, or nil.
local function characterOf(getCharacter, name)
  local ok, record = pcall(getCharacter, name)
  if not ok or type(record) ~= "table" then
    return nil
  end
  local details = type(record.details) == "table" and record.details or {}
  if isHidden(details) then
    return nil
  end
  return {
    name = name,
    money = isFinite(record.money) and record.money or nil,
    faction = type(details.faction) == "string" and details.faction or nil,
    class = type(details.className) == "string" and details.className or nil,
    bags = holdingOf(record.bags),
    bank = holdingOf(record.bank, record.bankTabs),
    mail = mailHolding(record.mail),
  }
end

function ns.syndicatorCharacters()
  local syndicatorApi, getCharacter = api()
  if not syndicatorApi or not isReady(syndicatorApi) then
    return nil
  end
  local ok, names = pcall(syndicatorApi.GetAllCharacters)
  if not ok or type(names) ~= "table" then
    return nil
  end
  local characters = {}
  for _, name in ipairs(names) do
    if type(name) == "string" then
      local character = characterOf(getCharacter, name)
      if character then
        table.insert(characters, character)
      end
    end
  end
  return characters
end

-- Syndicator loads before Kezan where it is installed (## OptionalDeps),
-- so its callback registry is there by PLAYER_LOGIN.
ns.on("PLAYER_LOGIN", function()
  local registry = type(Syndicator) == "table" and Syndicator.CallbackRegistry
  if type(registry) ~= "table" or type(registry.RegisterCallback) ~= "function" then
    return
  end
  for _, event in ipairs(CALLBACK_EVENTS) do
    pcall(registry.RegisterCallback, registry, event, ns.inventoryChanged, ns)
  end
end)
