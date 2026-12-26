-- In-game layer: the entry point. It builds the tracker from the game's
-- ports, and the ledger, once the saved variables are loaded, and gives
-- the other in-game files four registries, ns.on for events,
-- ns.onPlayerSpellcast for the player's own casts, ns.addCommand for /kz
-- and ns.registerPriceSource for price addons, as well as ns.savedTable
-- for the tables they keep in KezanDB and ns.refreshTracker for the
-- displays' periodic refreshes.

local addonName, ns = ...

Kezan = ns
ns.version = C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"

local DB_SCHEMA_VERSION = 1

function ns.print(message)
  print("|cffd4af37Kezan|r " .. message)
end

-- Whether a value from the game arrived secret, so it can't be read or
-- compared (research/2026-11-27-loot-and-money-events.md). A client
-- without secret values has none.
function ns.isSecret(value)
  return issecretvalue ~= nil and issecretvalue(value)
end

-- Events. ns.on(event, handler) registers the event on first use and calls
-- each handler with the event's payload. Register only events seen to fire
-- on Forever (CODING_STANDARDS.md).
local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.on(event, handler)
  if not handlers[event] then
    handlers[event] = {}
    eventFrame:RegisterEvent(event)
  end
  table.insert(handlers[event], handler)
end

-- Calls each handler in `list` with the payload. A handler that raises an
-- error has it reported by the game's error handler, and the rest still run.
-- Other files call their own listeners through it too.
local function callEach(list, ...)
  for _, handler in ipairs(list) do
    xpcall(handler, geterrorhandler(), ...)
  end
end
ns.callEach = callEach

eventFrame:SetScript("OnEvent", function(_, event, ...)
  callEach(handlers[event], ...)
end)

-- The player's own casts. ns.onPlayerSpellcast(handler) calls
-- handler(castGUID, spellID) when one of the player's spellcasts succeeds.
-- A frame of its own registers UNIT_SPELLCAST_SUCCEEDED for the player
-- alone, so that a raid's casts don't run the handlers.
local spellcastFrame = CreateFrame("Frame")
local spellcastHandlers = {}

function ns.onPlayerSpellcast(handler)
  if #spellcastHandlers == 0 then
    spellcastFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  end
  table.insert(spellcastHandlers, handler)
end

spellcastFrame:SetScript("OnEvent", function(_, _, _, castGUID, spellID)
  callEach(spellcastHandlers, castGUID, spellID)
end)

-- Refreshes the tracker's values, unless a refresh ran within the last
-- REFRESH_SECONDS: the frame, the Session section, the broker feed and the
-- minimap tooltip each refresh on their own timers, and one refresh every
-- REFRESH_SECONDS serves them all. A refresh re-values every item the
-- session holds, which with a price addon costs a few calls an item, so
-- it runs no oftener: an item is valued when it is looted, and what
-- changes an item's value later (an AH scan, item info arriving) can
-- wait a few seconds. `force` refreshes whatever the time, for a change
-- of prices. Call it after ADDON_LOADED.
local REFRESH_SECONDS = 10
local lastRefreshAt
-- How many items the last refresh left waiting for item info, and drops
-- counted since that wait for it.
local waitingForInfo = 0

function ns.refreshTracker(force)
  local now = GetTime()
  if force or not lastRefreshAt or now - lastRefreshAt >= REFRESH_SECONDS then
    lastRefreshAt = now
    local waited = waitingForInfo
    waitingForInfo = ns.tracker:refresh() or 0
    if waitingForInfo < waited then
      -- What waited has a value now, in the session's figures too, whoever
      -- asked for the refresh that gave it.
      ns.changed("farm")
    end
  end
end

-- A drop the session counted before its value could be known (a drop's
-- `pending`, Tracker:chatLine): the next item info to arrive refreshes
-- the tracker at once.
function ns.dropWaitsForInfo()
  waitingForInfo = waitingForInfo + 1
end

-- Item info has arrived: the tracker is refreshed at once when its last
-- refresh left items waiting for item info, or a drop has waited for it
-- since, and in its own time else. Browsing the auction house brings item
-- info in bursts that matter nothing to the session; an item that loaded
-- with no value, such as a quest item, waits for nothing.
function ns.itemInfoArrived()
  ns.refreshTracker(waitingForInfo > 0)
end

-- Ports for the session core (ADR 0003).
local clock = {
  -- The wall clock, so that time survives reloads and logouts.
  now = function()
    return time()
  end,
}

local lootStrings = {
  LOOT_ITEM_SELF = LOOT_ITEM_SELF,
  LOOT_ITEM_SELF_MULTIPLE = LOOT_ITEM_SELF_MULTIPLE,
  YOU_LOOT_MONEY = YOU_LOOT_MONEY,
  YOU_LOOT_MONEY_GUILD = YOU_LOOT_MONEY_GUILD,
  YOU_LOOT_MONEY_MOD = YOU_LOOT_MONEY_MOD,
  LOOT_MONEY_SPLIT = LOOT_MONEY_SPLIT,
  LOOT_MONEY_SPLIT_GUILD = LOOT_MONEY_SPLIT_GUILD,
  LOOT_MONEY_SPLIT_MOD = LOOT_MONEY_SPLIT_MOD,
  GOLD_AMOUNT = GOLD_AMOUNT,
  SILVER_AMOUNT = SILVER_AMOUNT,
  COPPER_AMOUNT = COPPER_AMOUNT,
}

-- The client's lines on dungeons (Tracker:systemLine). Neither is in
-- Blizzard's UI source, which carries no strings, so one that is missing
-- is left out, and the tracker then never recognises it.
local function clientString(value)
  return type(value) == "string" and value or nil
end

local dungeonStrings = {
  reset = clientString(INSTANCE_RESET_SUCCESS),
  refused = clientString(TRANSFER_ABORT_TOO_MANY_INSTANCES),
}

-- A value from the game, or nil when it arrived secret.
local function readable(value)
  if ns.isSecret(value) then
    return nil
  end
  return value
end

-- The key of the character logged in (Core/Characters.lua, ADR 0008), by
-- its first name and surname, which UnitName gives apart on Forever, and
-- by its class and GUID. What the client told once in this load counts
-- when it is asked again. `mayWait`: see Characters.resolve.
local characterSeen = {}

local function resolveCharacter(mayWait)
  local name, surname = UnitName("player")
  name, surname = readable(name), readable(surname)
  if name == UNKNOWNOBJECT then
    name, surname = nil, nil -- the client doesn't know the name yet
  end
  local _, class = UnitClass("player")
  ns.Characters.learn(characterSeen, {
    name = name, surname = surname, realm = readable(GetRealmName()),
    class = readable(class), guid = readable(UnitGUID("player")),
  })
  return ns.Characters.resolve(ns.db, characterSeen, mayWait)
end

-- Whether the key is settled for this load. The tracker is built with
-- what the client says at ADDON_LOADED, when a surname can still be
-- missing; the key is asked for once more when the player enters the
-- world, or before that when something is about to be saved under it.
-- From then on it stays the same until the UI reloads.
local isCharacterSettled = false

-- The key of the character logged in, which the tracker, the ledger and
-- everything else saved per character goes by. Call it after ADDON_LOADED,
-- and from there on only to read or save the character's data; a file that
-- builds something at ADDON_LOADED takes ns.tracker.character.
local function characterKey()
  if not isCharacterSettled then
    isCharacterSettled = true
    local character = resolveCharacter(false)
    if character ~= ns.tracker.character then
      ns.tracker:playAs(character)
    end
  end
  return ns.tracker.character
end
ns.characterKey = characterKey

-- KezanDB[key], an optional table an in-game file keeps there: made on
-- first use as a copy of `defaults`, so it needs no schema change. Call it
-- after ADDON_LOADED.
function ns.savedTable(key, defaults)
  local saved = ns.db[key]
  if not saved then
    saved = {}
    for field, value in pairs(defaults) do
      saved[field] = value
    end
    ns.db[key] = saved
  end
  return saved
end

-- Price sources. ns.registerPriceSource(id, source) adds a price addon
-- Kezan can read, at file load. `source` is a price source port (see
-- Core/Tracker.lua) with:
-- - label: the name the settings panel shows, or a function returning it;
-- - shortLabel, optional: the name shown beside an item, in the session
--   detail's Priced column and in item tooltips, or a function returning
--   it; the label when there is none;
-- - isLoaded(): whether the addon's public API can be called now;
-- - ahValue(itemLink): the AH value in copper or nil, its age in days or
--   nil, true when the source can't tell this value's age (a session then
--   never marks it stale), and true after that when the source does tell
--   ages and only this one couldn't be had, which advice counts as stale;
-- - credit, optional: a line the settings panel shows under the choice,
--   or a function returning it, for sources whose terms ask for credit.
-- Sources are preferred in the order they register (the TOC order).
ns.priceSources = {}
ns.priceSourceOrder = {}

function ns.registerPriceSource(id, source)
  ns.priceSources[id] = source
  table.insert(ns.priceSourceOrder, id)
end

-- A label a price source gives, read from a string or a function.
local function labelOf(label)
  if type(label) == "function" then
    return label()
  end
  return label
end

-- What a stale price is, for the settings and the frame's tooltips.
ns.staleText = ("An AH value is stale when last seen more than %d days ago, or when the price source"
  .. " could tell its age and has none."):format(ns.Valuation.FRESH_DAYS)

-- The label of a price source, or "None".
function ns.priceSourceLabel(id)
  local source = ns.priceSources[id]
  if not source then
    return "None"
  end
  return labelOf(source.label)
end

-- The price addons Kezan reads, by label, as "A, B or C", for when none
-- is loaded.
function ns.priceAddonNames()
  local names = {}
  for _, id in ipairs(ns.priceSourceOrder) do
    table.insert(names, ns.priceSourceLabel(id))
  end
  if #names < 2 then
    return names[1] or ""
  end
  return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

-- The short label of a price source: its shortLabel, else its label.
function ns.priceSourceShortLabel(id)
  local source = ns.priceSources[id]
  if source and source.shortLabel then
    return labelOf(source.shortLabel)
  end
  return ns.priceSourceLabel(id)
end

-- The credit line of a price source, or nil when it has none.
function ns.priceSourceCredit(id)
  local source = ns.priceSources[id]
  local credit = source and source.credit
  if type(credit) == "function" then
    return credit()
  end
  return credit
end

-- ns.tracker and ns.ledger are nil until the saved variables load;
-- handlers check them.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  -- A new save starts with the faction auction houses' cut. One made before
  -- that keeps what it has: none until the player chooses.
  KezanDB = KezanDB or { schemaVersion = DB_SCHEMA_VERSION, ahCut = ns.Valuation.DEFAULT_PLAN_CUT }
  ns.db = KezanDB
  ns.Design.load()
  ns.tracker = ns.Tracker.new({
    clock = clock,
    itemFacts = ns.itemFacts, -- Game/ItemFacts.lua, loaded before ADDON_LOADED fires
    -- Every registered price source; the tracker asks each whether it is
    -- loaded when it needs a price, so an addon that loads late counts.
    priceSources = ns.priceSources,
    priceSourceOrder = ns.priceSourceOrder,
    -- Sale rates from TradeSkillMaster's region data (Integrations/TsmPrices.lua),
    -- whatever the price source.
    saleRates = ns.tsmSaleRates,
    -- The character's Reals (UI/Reals.lua), for the session's value.
    currencies = ns.currencies,
    lootStrings = lootStrings,
    dungeonStrings = dungeonStrings,
    savedState = KezanDB,
    character = resolveCharacter(true),
  })
  ns.ledger = ns.Ledger.new({ savedState = KezanDB })
end)

-- Registered before every other file's, so that they find the key settled.
ns.on("PLAYER_ENTERING_WORLD", function()
  if ns.tracker then
    characterKey()
  end
end)

-- Slash commands. ns.addCommand(name, help, run) adds `/kz <name>`, help
-- being what `/kz` alone lists for it; run(rest) gets the rest of the line
-- after the name, trimmed, or "" when there is none. `/kz` alone, or
-- `/kz help`, prints the version and the commands in HELP_ORDER's order,
-- whatever the file load order; a command not in it comes after, in the
-- order added.
local commands = {}

-- The session commands, then the windows', then the settings', with
-- /kz tsm, for some players only, last.
local HELP_ORDER = {
  "start", "pause", "resume", "stop", "aside", "back", "discard", "note", "raid", "run", "last", "report",
  "watch", "unwatch",
  "show", "hide", "open", "design", "reset",
  "goal", "value", "cut", "alert", "real", "tsm",
}

local helpPlaces = {}
for place, name in ipairs(HELP_ORDER) do
  helpPlaces[name] = place
end

function ns.addCommand(name, help, run)
  table.insert(commands, { name = name, help = help, run = run, added = #commands + 1 })
end

local function helpPlace(command)
  return helpPlaces[command.name] or #HELP_ORDER + command.added
end

local function printHelp()
  local sorted = {}
  for index, command in ipairs(commands) do
    sorted[index] = command
  end
  table.sort(sorted, function(a, b)
    return helpPlace(a) < helpPlace(b)
  end)
  ns.print(ns.version .. ". Commands:")
  for _, command in ipairs(sorted) do
    print(("  /kz %s: %s"):format(command.name, command.help))
  end
end

SLASH_KEZAN1 = "/kezan"
SLASH_KEZAN2 = "/kz"
SlashCmdList.KEZAN = function(message)
  local name, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
  name = name:lower()
  if name == "" or name == "help" then
    printHelp()
    return
  end
  for _, command in ipairs(commands) do
    if command.name == name then
      if ns.tracker then
        command.run(rest)
      end
      return
    end
  end
  ns.print(("Unknown command %q."):format(name))
  printHelp()
end
