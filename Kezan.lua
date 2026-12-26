-- In-game layer: the entry point. It builds the tracker from the game's
-- ports, and the ledger, once the saved variables are loaded, and gives
-- the other in-game files four registries, ns.on for events,
-- ns.onPlayerSpellcast for the player's own casts, ns.addCommand for /kz
-- and ns.registerPriceSource for price addons, as well as ns.savedTable
-- for the tables they keep in KezanDB and ns.refreshTracker for the
-- displays' periodic refreshes. ns.now is the one clock of what is saved.
--
-- When Kezan can't start, ns.notStarted says why, for the player, and nothing
-- else of it runs: no event reaches a file, and KezanDB is left as it is (see
-- stayOff).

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

-- The time, in whole seconds since the epoch: the clock of everything Kezan
-- saves or compares with what it saved. The server's (GetServerTime,
-- SystemTimeDocumentation.lua), so that a computer whose clock is wrong for a
-- day neither ages the records nor stretches a session; the computer's where
-- the client gives none. date() takes it as it takes time().
local function serverTime()
  local now = GetServerTime and GetServerTime()
  return not ns.isSecret(now) and type(now) == "number" and now > 0 and now or nil
end

function ns.now()
  return serverTime() or time()
end

-- Whether the clock can be trusted with what can't be undone, the folding of
-- old records (Sales:prune, Outcomes:prune, NetWorth:prune): only the server's
-- can, and only where the computer's agrees to a day. Which of the two is
-- wrong else can't be told, and a record kept too long does no harm.
local SECONDS_PER_DAY = 86400

function ns.isClockSure()
  local now = serverTime()
  return now ~= nil and math.abs(now - time()) <= SECONDS_PER_DAY
end

-- Events. ns.on(event, handler) registers the event on first use and calls
-- each handler with the event's payload. Register only events seen to fire
-- on Forever (CODING_STANDARDS.md). One that the client has no more after a
-- patch raises as it is registered: it is noted in ns.missingEvents, a list
-- of names, and the rest of the file that asked for it runs on.
local eventFrame = CreateFrame("Frame")
local handlers = {}
ns.missingEvents = {}

local function register(event, call)
  if not pcall(call) then
    table.insert(ns.missingEvents, event)
  end
end

function ns.on(event, handler)
  if not handlers[event] then
    handlers[event] = {}
    register(event, function()
      eventFrame:RegisterEvent(event)
    end)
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
  -- One by one: the first handler of ADDON_LOADED can say that Kezan stays
  -- off, and the others must not run then.
  for _, handler in ipairs(handlers[event]) do
    if ns.notStarted then
      return
    end
    xpcall(handler, geterrorhandler(), ...)
  end
end)

-- The player's own casts. ns.onPlayerSpellcast(handler) calls
-- handler(castGUID, spellID) when one of the player's spellcasts succeeds.
-- A frame of its own registers UNIT_SPELLCAST_SUCCEEDED for the player
-- alone, so that a raid's casts don't run the handlers.
local spellcastFrame = CreateFrame("Frame")
local spellcastHandlers = {}

function ns.onPlayerSpellcast(handler)
  if #spellcastHandlers == 0 then
    register("UNIT_SPELLCAST_SUCCEEDED", function()
      spellcastFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    end)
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
  now = ns.now, -- a wall clock, so that time survives reloads and logouts
  steady = GetTime, -- one that nothing sets, for what a change of the first would stretch
}

-- A text of the client's own, or nil when this client doesn't have it, as
-- after a patch renamed it: what goes by it is then not recognised, and
-- everything else is.
local function clientString(value)
  return type(value) == "string" and value ~= "" and value or nil
end

local lootStrings = {
  LOOT_ITEM_SELF = clientString(LOOT_ITEM_SELF),
  LOOT_ITEM_SELF_MULTIPLE = clientString(LOOT_ITEM_SELF_MULTIPLE),
  YOU_LOOT_MONEY = clientString(YOU_LOOT_MONEY),
  YOU_LOOT_MONEY_GUILD = clientString(YOU_LOOT_MONEY_GUILD),
  YOU_LOOT_MONEY_MOD = clientString(YOU_LOOT_MONEY_MOD),
  LOOT_MONEY_SPLIT = clientString(LOOT_MONEY_SPLIT),
  LOOT_MONEY_SPLIT_GUILD = clientString(LOOT_MONEY_SPLIT_GUILD),
  LOOT_MONEY_SPLIT_MOD = clientString(LOOT_MONEY_SPLIT_MOD),
  GOLD_AMOUNT = clientString(GOLD_AMOUNT),
  SILVER_AMOUNT = clientString(SILVER_AMOUNT),
  COPPER_AMOUNT = clientString(COPPER_AMOUNT),
  ERR_QUEST_REWARD_MONEY_S = clientString(ERR_QUEST_REWARD_MONEY_S),
}

-- The client's lines on dungeons (Tracker:systemLine).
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
-- first use, with a default for each field it lacks, so it needs no schema
-- change. The default comes back whenever a field is nil, so one whose
-- absence means something can have none. Call it after ADDON_LOADED.
function ns.savedTable(key, defaults)
  local saved = ns.db[key]
  if not saved then
    saved = {}
    ns.db[key] = saved
  end
  for field, value in pairs(defaults) do
    if saved[field] == nil then
      saved[field] = value
    end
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

-- Keeps Kezan off until the next login: `reason`, whole sentences for the
-- player, is said once the game has loaded and by /kz. No event reaches any
-- file from here on, and ns.db and what is built on it are nil, so nothing
-- changes in KezanDB; the client writes back at logout what it loaded.
local function stayOff(reason)
  ns.notStarted = reason
  eventFrame:UnregisterAllEvents()
  spellcastFrame:UnregisterAllEvents()
  ns.db, ns.tracker, ns.ledger = nil, nil, nil
  local sayer = CreateFrame("Frame")
  sayer:RegisterEvent("PLAYER_ENTERING_WORLD")
  sayer:SetScript("OnEvent", function()
    sayer:UnregisterAllEvents()
    ns.print(reason)
  end)
end

-- Opens KezanDB: made at the first login, its records checked at every one
-- (Core/SavedData.lua). Returns false for one of a newer version, untouched.
local movedNow = 0 -- how many records this login set aside

-- A save made afresh. It starts with the faction auction houses' cut; one
-- made before that keeps what it has: none until the player chooses.
-- toWelcome: a new player is still to be welcomed (UI/Welcome.lua).
-- frame: the GPH frame starts with the figures a farm is judged by. The
-- total's two parts are in its tooltip, and two more rates are for those who
-- ask; the settings show them. They are set here alone, never as a default of
-- ns.savedTable, which would hide them again: a row shown has no field.
local function newSave()
  return {
    schemaVersion = DB_SCHEMA_VERSION, ahCut = ns.Valuation.DEFAULT_PLAN_CUT, toWelcome = true,
    frame = { hideParts = true, hideRecent = true, hideWithoutTop = true },
  }
end

local function openSaved()
  if KezanDB ~= nil and type(KezanDB) ~= "table" then
    local moved = { at = ns.now(), from = "KezanDB", data = KezanDB }
    KezanDB = newSave()
    KezanDB.toWelcome = nil
    KezanDB.unreadable = { moved }
    movedNow = 1
  end
  KezanDB = KezanDB or newSave()
  if not ns.SavedData.fits(KezanDB, DB_SCHEMA_VERSION) then
    return false
  end
  KezanDB.schemaVersion = DB_SCHEMA_VERSION
  movedNow = movedNow + ns.SavedData.setAside(KezanDB, ns.now())
  return true
end

-- How many damaged records are set aside in KezanDB, 0 before it loads.
function ns.damagedRecords()
  return ns.db and ns.SavedData.count(ns.db) or 0
end

local build -- defined below: makes the tracker and the ledger

-- ns.tracker and ns.ledger are nil until the saved variables load;
-- handlers check them.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  local failure
  local ok, isOurs = xpcall(function()
    return openSaved() and build()
  end, function(message)
    failure = tostring(message):match("^[^\n]*")
    return geterrorhandler()(message)
  end)
  if not ok then
    stayOff(("Could not start: %s. Your saved data is kept. Please report this text, and look for a newer version of"
      .. " Kezan."):format(failure))
  elseif not isOurs then
    stayOff("Your saved data was written by a newer version of Kezan than this one, so Kezan stays off and leaves it"
      .. " as it is. Update Kezan to go on.")
  end
end)

function build()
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
  return true
end

-- Registered before every other file's, so that they find the key settled.
ns.on("PLAYER_ENTERING_WORLD", function()
  if ns.tracker then
    characterKey()
  end
  if movedNow > 0 then
    ns.print(("%s of your saved data could not be read. Kezan set %s aside: nothing was deleted, and %s in no"
      .. " figure."):format(movedNow == 1 and "1 record" or movedNow .. " records", movedNow == 1 and "it" or "them",
      movedNow == 1 and "it counts" or "they count"))
    movedNow = 0
  end
end)

-- Slash commands. ns.addCommand(name, help, run) adds `/kz <name>`, help
-- being what `/kz help` lists for it; run(rest) gets the rest of the line
-- after the name, trimmed, or "" when there is none. `/kz` alone opens the
-- main window. `/kz help` lists the everyday commands and `/kz help all` the
-- rest, in HELP_ORDER's order, whatever the file load order; a command not
-- in it comes after, in the order added.
local commands = {}

-- The everyday commands, then the rest; within each, a session's first.
local HELP_ORDER = {
  "start", "pause", "resume", "stop", "note", "last",
  "open", "show", "hide", "settings",
  "aside", "back", "discard", "zone", "raid", "run", "report",
  "watch", "unwatch", "goal",
  "value", "cut", "alert", "real", "tsm",
  "design", "reset", "info",
}

-- The groups help shows, each from the command `first` up to the next one's.
local HELP_GROUPS = {
  { label = "Your session", first = "start", isEveryday = true },
  { label = "What you see", first = "open", isEveryday = true },
  { label = "More for sessions", first = "aside" },
  { label = "What you are after", first = "watch" },
  { label = "What items are worth", first = "value" },
  { label = "Kezan itself", first = "design" },
}

-- Other words for a command.
local ALIASES = { config = "settings", options = "settings" }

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

-- The group a command is in: the last whose first command it doesn't come
-- before.
local function helpGroup(command)
  local group
  for _, candidate in ipairs(HELP_GROUPS) do
    if helpPlaces[candidate.first] <= helpPlace(command) then
      group = candidate
    end
  end
  return group
end

-- Prints the everyday commands, or, with isRest true, the others.
local function printHelp(isRest)
  local sorted = {}
  for index, command in ipairs(commands) do
    sorted[index] = command
  end
  table.sort(sorted, function(a, b)
    return helpPlace(a) < helpPlace(b)
  end)
  if isRest then
    ns.print(ns.version .. ". The other commands; /kz help has the everyday ones.")
  else
    ns.print(ns.version .. ". /kz opens the window. The everyday commands:")
  end
  local shown
  for _, command in ipairs(sorted) do
    local group = helpGroup(command)
    if (group.isEveryday or false) ~= isRest then
      if group ~= shown then
        shown = group
        print(("|cffffd100%s|r"):format(group.label))
      end
      print(("  /kz %s: %s"):format(command.name, command.help))
    end
  end
  if not isRest then
    print("/kz help all lists the rest.")
  end
end

-- The command called `name`, or by one of its other words; nil for none.
local function findCommand(name)
  for _, command in ipairs(commands) do
    if command.name == (ALIASES[name] or name) then
      return command
    end
  end
  return nil
end

-- One line for a command that isn't there, with the one it was likely meant to
-- be.
local function sayUnknown(name)
  local words = { "help" }
  for _, word in ipairs(HELP_ORDER) do
    table.insert(words, word)
  end
  for word in pairs(ALIASES) do
    table.insert(words, word)
  end
  local meant = ns.Spelling.nearest(name, words)
  -- Typed text can hold a link, which a chat line would show as one.
  ns.print(("There is no /kz %s. %s"):format((name:gsub("|", "||")),
    meant and ("Did you mean /kz %s?"):format(ALIASES[meant] or meant) or "/kz help lists the commands."))
end

SLASH_KEZAN1 = "/kezan"
SLASH_KEZAN2 = "/kz"
SlashCmdList.KEZAN = function(message)
  local name, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
  name = ns.Letters.lower(name)
  -- /kz info works all the same, for the report of what went wrong.
  if not ns.tracker and name ~= "info" then
    ns.print(ns.notStarted or "Kezan could not start. Please report the first error, with what /kz info shows.")
  elseif name == "" then
    ns.toggleMainWindow()
  elseif name == "help" then
    printHelp(rest:lower() == "all")
  elseif findCommand(name) then
    findCommand(name).run(rest)
  else
    sayUnknown(name)
  end
end
