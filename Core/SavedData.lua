-- Session core (ADR 0003): what Kezan reads before anything else of
-- KezanDB. Whether this version can use the save at all, and whether each
-- record in it can be read: a file cut short, edited by hand or written by a
-- faulty version must not break login, a page or a session.
--
-- SavedData.fits says whether a save is this version's to write: one from a
-- newer version is left alone, whole, and Kezan stays off (Kezan.lua). The
-- client writes back at logout what it loaded, so nothing may change in it.
--
-- SavedData.setAside checks the shape of every record once, at load. One that
-- can't be read, such as a session without its items or a posting whose units
-- are text, is moved, never deleted, into
--   KezanDB.unreadable = { { at = <s, when it was moved>, from = <where it
--     was, "sales.postings.3">, data = <what was there> }, ... },
-- an optional table made with the first of them. What is around it stays:
-- a session is one record, and so are a posting, a character's bags as last
-- seen, a day's snapshot and a setting. What Kezan doesn't know in a record,
-- as a field of a later version, is no reason to move it.
--
-- A shape below is a type's name, or a function that says whether a value is
-- right. A number is a finite one. Which fields a record can't do without is
-- what the code reads with no other choice; those the comments of the files
-- that keep them call optional are `optional` here too.

local _, ns = ...

local SavedData = {}

local function isFinite(value)
  return type(value) == "number" and value - value == 0
end

-- Whether a value is of a shape.
local function fits(value, shape)
  if shape == "number" then
    return isFinite(value)
  elseif type(shape) == "string" then
    return type(value) == shape
  end
  return shape(value)
end

-- One of these values.
local function oneOf(...)
  local isOne = {}
  for _, value in ipairs({ ... }) do
    isOne[value] = true
  end
  return function(value)
    return value ~= nil and isOne[value] == true
  end
end

-- Any of these shapes.
local function either(first, second)
  return function(value)
    return fits(value, first) or fits(value, second)
  end
end

-- A table whose every value is of a shape, and every key of a type.
local function map(keyType, shape)
  if shape == "number" then
    -- The shape there is most of: the units of each item.
    return function(value)
      if type(value) ~= "table" then
        return false
      end
      for key, each in pairs(value) do
        if type(key) ~= keyType or type(each) ~= "number" or each - each ~= 0 then
          return false
        end
      end
      return true
    end
  end
  local isFunction = type(shape) == "function"
  return function(value)
    if type(value) ~= "table" then
      return false
    end
    for key, each in pairs(value) do
      if type(key) ~= keyType or not (isFunction and shape(each) or not isFunction and fits(each, shape)) then
        return false
      end
    end
    return true
  end
end

-- A list with no hole, each of a shape.
local function list(shape)
  return function(value)
    if type(value) ~= "table" then
      return false
    end
    local count = 0
    for _, each in pairs(value) do
      count = count + 1
      if value[count] == nil or not fits(each, shape) then
        return false
      end
    end
    return true
  end
end

-- A list with something in it.
local function filled(shape)
  local isList = list(shape)
  return function(value)
    return isList(value) and value[1] ~= nil
  end
end

-- A table with these fields: `required` must be there, and those of
-- `optional` are of their shape where they are.
local function record(required, optional)
  local kinds, checks, needed = {}, {}, 0
  for _, fields in ipairs({ required, optional or {} }) do
    for field, shape in pairs(fields) do
      kinds[field] = type(shape) == "string" and shape or nil
      checks[field] = type(shape) == "function" and shape or nil
    end
  end
  for _ in pairs(required) do
    needed = needed + 1
  end
  return function(value)
    if type(value) ~= "table" then
      return false
    end
    local found = 0
    for field, each in pairs(value) do
      local kind = kinds[field]
      if kind then
        if type(each) ~= kind or kind == "number" and each - each ~= 0 then
          return false
        end
      else
        local check = checks[field]
        if check and not check(each) then
          return false
        end
      end
      if required[field] then
        found = found + 1
      end
    end
    return found == needed
  end
end

-- `shape`, and what `also` says of it.
local function where(shape, also)
  return function(value)
    return shape(value) and also(value)
  end
end

-- Fields of `more` put with those of `fields`, in a new table.
local function with(fields, more)
  local both = {}
  for _, each in ipairs({ fields, more }) do
    for field, shape in pairs(each) do
      both[field] = shape
    end
  end
  return both
end

-- Units by item link, copper by category, and units by item ID.
local units, copperBy, counts = map("string", "number"), map("string", "number"), map("number", "number")

-- Sessions (Core/StoredSession.lua, Core/Items.lua, Core/Kills.lua,
-- Core/SessionTime.lua, Core/Sources.lua, Core/Raid.lua, Core/Runs.lua,
-- Core/Currency.lua).
local item = record({ quantity = "number", itemValue = "number" }, {
  pricing = "string", source = "string", ageDays = "number", rule = "string", fromPurchase = "number",
  slowSeller = "boolean", saleRate = "number", soldPerDay = "number", buyingPrice = "boolean", rulePercent = "number",
  belowVendor = "boolean", doubt = "string", noPrice = "boolean",
})
local used = map("string", record({ quantity = "number" }, { fromPurchase = "number" }))
local income = record({ coin = "number", items = units })
local bucket = record({ kills = "number", coin = "number", corpses = "number", items = units })
local mobBucket = record({ kills = "number", corpses = "number", drops = units })
local TALLY_FIELDS = {
  coin = "number", items = units, drops = units, opened = units, timeBuckets = map("number", mobBucket),
}
local mob, object = record({ kills = "number" }, TALLY_FIELDS), record({ count = "number" }, TALLY_FIELDS)
local pull = record({ startedAt = "number", deaths = "number", spending = copperBy }, {
  encounterID = "number", name = "string", difficultyID = "number", groupSize = "number", endedAt = "number",
  result = "string", consumed = used,
})
local runBoss = record({ coin = "number", items = units, reals = "number" }, {
  encounterID = "number", name = "string", at = "number",
})
local run = record({
  instanceID = "number", enteredAt = "number", activeAt = "number", activeTime = "number", coin = "number",
  items = units, spending = copperBy, consumed = used, reals = "number", deaths = "number", bosses = list(runBoss),
}, {
  name = "string", difficultyID = "number", endedAt = "number", ended = "string", partial = "string",
  continues = "boolean", byHand = "boolean", aside = "boolean", since = "number", running = "boolean",
})
local purchase = record({ copper = "number", at = "number" }, {
  itemID = "number", run = "number", leftOut = "boolean",
})
local currency = record({}, {
  net = "number", earned = "number", seen = "number", run = "number", value = "number", cratesOpened = "number",
  byEncounter = map("number", record({}, { name = "string", n = "number" })),
})

-- What a session has whether it runs or has stopped.
local SESSION_FIELDS = {
  id = "number", startZone = "string", note = "string", items = map("string", item),
  consumed = map("string", item), spending = copperBy,
  otherGold = copperBy, kills = "number", nodes = "number", hiddenLootWindows = "number", deaths = "number",
  mobs = map("number", mob), objects = map("number", object), sources = map("string", income),
  timeBuckets = map("number", bucket), timeBucketsSince = "number", kind = "string", instance = "string",
  pulls = list(pull), runs = filled(run), runsFull = "boolean", currencies = map("number", currency),
  unreadableLines = "number", purchases = list(purchase),
}

local storedSession = record({
  character = "string", startedAt = "number", stoppedAt = "number", activeTime = "number", rawGold = "number",
  lootedItemValue = "number", total = "number", gph = "number", items = map("string", item),
  unreadableLines = "number",
}, with(SESSION_FIELDS, {
  spent = "number", consumedValue = "number", net = "number", netGph = "number", topDropValue = "number",
  gphWithoutTop = "number", repricedAt = "number", killsPerHour = "number", valuePerKill = "number",
  costsPerKill = "number", netPerKill = "number", reals = "number", realsEarned = "number", realsPerHour = "number",
  realsValue = "number", realValue = "number", stopRealsValue = "number", doubtful = "boolean",
  stopValues = map("number", record({ value = "number", quantity = "number" }, { doubtful = "boolean" })),
}))

-- Core/Tracker.lua, and what only a session not stopped yet has.
local slice = record({ coin = "number", paid = "number", reals = "number", items = units, used = units })
local currentSession = where(record({
  state = oneOf("running", "paused"), startedAt = "number", rawGold = "number", unreadableLines = "number",
  accumulatedSeconds = "number",
}, with(SESSION_FIELDS, {
  runStartedAt = "number", lastSavedAt = "number", lootCount = "number",
  lootOrder = units, bought = counts, gaveItems = "table", lootedGuids = "table",
  pausedAt = "number", uncountedSaid = "boolean",
  timeline = record({
    since = "number", minutes = map("number", record({ coin = "number", items = units }, { reals = "number" })),
  }),
  chart = record({ since = "number", step = "number", slices = map("number", slice) }),
  lastDropSource = map("string", "table"), lastMobKill = record({ npcID = "number", at = "number" }),
  lastBossKill = record({ at = "number" }, { encounterID = "number", name = "string" }),
  bossCorpse = record({ at = "number", watches = "table" }), autoPaused = "boolean", autoPausedAt = "number",
  dungeonID = "number", runsLateLootOver = "boolean",
  aside = record({ from = oneOf("running", "paused"), at = "number" }, { by = "string" }),
})), function(session)
  return session.state == "paused" or session.runStartedAt ~= nil
end)

local asideSession = where(currentSession, function(session)
  return session.state == "paused" and session.aside ~= nil
end)

-- Sales and what became of the loot (Core/Sales.lua, Core/Settling.lua,
-- Core/Outcomes.lua).
-- A share without its counters is given them again (Sales:saved).
local share = record({ session = "string", units = "number" }, {
  sold = "number", expired = "number", cancelled = "number", received = "number",
})
local mailKind = oneOf("sold", "expired", "cancelled")
local seenUp = record({ at = "number", auctions = "number" })
local posting = record({
  id = "number", character = "string", itemID = "number", name = "string", quantity = "number", unitPrice = "number",
  postedAt = "number", shares = list(share), sold = "number", expired = "number", cancelled = "number",
  received = "number",
}, {
  link = "string", duration = "number", deposit = "number", estimate = "number", baseEstimate = "number",
  auctionIDs = list("number"), settledAt = "number", seenListedAt = "number", endsAt = "number", auctions = "number",
  auctionPrice = "number", pricedBy = "string", openingBid = "number", seenUp = seenUp, seenBefore = list(seenUp),
  unseenAt = "number", cancels = list(record({ at = "number" }, { id = "number" })),
  mails = list(record({ kind = mailKind, units = "number", at = "number" }, {
    of = "number", last = "number", name = "string", isFull = "boolean", isPart = "boolean",
    bid = "number", buyout = "number", received = "number",
  })),
  guessedReturns = list(record({ kind = mailKind, units = "number" }, { at = "number" })), cancelUnits = "number",
  cancelAskedAt = "number", cancelledAt = "number",
})
local event = record({ kind = mailKind, character = "string", at = "number", quantity = "number" }, {
  name = "string", itemID = "number", link = "string", received = "number", matched = "number",
  unitsUnknown = "boolean",
})
local figures = map("string", either("number", "string"))
local terms = record({}, {
  duration = "number", at = "number", auctionsSold = "number", auctionsExpired = "number", auctionsCancelled = "number",
  auctionsInPart = "number", deposits = map("number", record({ copper = "number", quantity = "number" })),
})
local outcome = record({
  kind = "string", character = "string", itemID = "number", units = "number", at = "number",
  shares = list(record({ session = "string", units = "number" })),
}, { copper = "number", about = "boolean", to = "string" })

-- What characters hold (Core/NetWorth.lua, Core/Ledger.lua).
local group = record({ items = counts }, { bound = counts, seenAt = "number" })
local mailGold = record({ copper = "number", seenAt = "number" }, {
  sales = list(record({ name = "string" }, { units = "number", bid = "number", buyout = "number" })),
  returned = list(record({ kind = "string" }, {
    itemID = "number", name = "string", units = "number", isFull = "boolean",
  })),
  partial = "boolean",
})
local snapshotItems = map("number", record({ count = "number", value = "number" }, {
  bound = "number", boundValue = "number",
}))
local snapshot = record({}, {
  gold = "number", items = snapshotItems, groups = copperBy,
  firstSeen = map("string", record({ value = "number" }, { items = snapshotItems })),
})
local wholeSnapshot = record({}, { worth = "number", gold = "number", items = snapshotItems })
local moneyTotals = map("string", record({ gained = "number", spent = "number" }))

local gained = { startedAt = "number", gained = "number", id = "number" }
local experience = record({ gained = "number" }, with(gained, { aside = record({ gained = "number" }, gained) }))
local copy = record({ instanceID = "number", enteredAt = "number", bosses = "table" }, {
  name = "string", difficultyID = "number", leftAt = "number", continues = "boolean", over = "boolean",
  byHand = "boolean", agreed = "boolean",
})
-- Only the last can be one the character is still inside of.
local copies = where(list(copy), function(value)
  for index = 1, #value - 1 do
    if value[index].leftAt == nil then
      return false
    end
  end
  return true
end)
local watch = record({
  killsSince = "number", longest = "number", streaks = list("number"), encounterKills = "number",
  encounterDrops = "number", sources = record({ mobs = "table", encounters = "table" }),
}, { link = "string", addedAt = "number", lastDropAt = "number", rate = "number", bossCorpses = counts })
local itemRule = record({ kind = oneOf("vendor", "fixed", "ignore", "realised") }, {
  copper = "number", percent = "number",
})
local goal = record({ id = "number", name = "string", target = "number" }, {
  character = "string", addedAt = "number", reachedAt = "number", untold = "boolean",
})

-- KezanDB, as a tree: a `shape` is one record; `each` a table of records by
-- a key of type `key`; `list` a list of them; `fields` a table whose fields
-- are nodes of their own. What is wrong at any of them is moved alone.
local function one(shape)
  return { shape = shape }
end

local function mapOf(key, node)
  return { key = key, each = node }
end

local function listOf(shape)
  return { list = shape }
end

-- Where a window stands, with the switches kept beside it.
local anchor = one(oneOf("TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM",
  "BOTTOMRIGHT"))
local WINDOW = { point = anchor, relativePoint = anchor, x = one("number"), y = one("number") }
local ON_OR_OFF, TEXT, NUMBER = one("boolean"), one("string"), one("number")

local TREE = { fields = {
  history = listOf(storedSession),
  currentSessions = mapOf("string", one(currentSession)),
  setAside = mapOf("string", one(asideSession)),
  currentIds = mapOf("string", one(record({ id = "number" }, { startedAt = "number" }))),
  sessionIds = mapOf("string", NUMBER),
  sales = { fields = {
    nextId = NUMBER, shareCounters = ON_OR_OFF, postings = listOf(posting), events = listOf(event),
    archive = { fields = {
      sessions = mapOf("string", mapOf("number", one(figures))),
      items = mapOf("string", mapOf("string", one(figures))),
      itemsByID = mapOf("string", mapOf("string", mapOf("number", one(figures)))),
      terms = mapOf("number", one(terms)),
    } },
    inbox = mapOf("string", one(record({ mails = map("string", list("number")), readAt = "number" }, {
      fullAt = "number",
    }))),
  } },
  outcomes = { fields = {
    since = NUMBER, records = listOf(outcome),
    archive = mapOf("string", mapOf("number", one(map("string", either("number", "boolean"))))),
  } },
  inventory = { fields = {
    characters = mapOf("string", { fields = { bags = one(group), bank = one(group), mailGold = one(mailGold) } }),
    accountBank = one(group),
  } },
  netWorth = mapOf("string", mapOf("string", one(either("number", wholeSnapshot)))),
  netWorthDetail = mapOf("string", mapOf("string", one(snapshot))),
  ledger = { fields = {
    totals = mapOf("string", mapOf("string", one(moneyTotals))),
    characters = mapOf("string", one(record({}, {
      money = "number", faction = "string", class = "string", seenAt = "number",
    }))),
    leftOut = mapOf("string", ON_OR_OFF),
  } },
  characterKeys = { fields = {
    names = mapOf("string", TEXT), guids = mapOf("string", TEXT), classes = mapOf("string", TEXT),
    former = mapOf("string", ON_OR_OFF),
  } },
  goals = { fields = { list = listOf(goal), nextID = NUMBER, pinned = NUMBER } },
  mailboxes = mapOf("string", one(record({ seenAt = "number" }, {
    expiresAt = "number", expiries = list("number"),
  }))),
  experience = mapOf("string", one(experience)),
  dungeonHour = mapOf("string", one(record({ copies = copies }, { refusedAt = "number", savedAt = "number" }))),
  watched = mapOf("number", one(watch)),
  itemRules = mapOf("number", one(itemRule)),
  keepItems = mapOf("number", ON_OR_OFF),
  mobNames = mapOf("number", TEXT),
  acceptedPrices = mapOf("number", NUMBER),
  realRate = one(record({ crates = "number", value = "number" })),
  frame = { fields = with(WINDOW, { scale = NUMBER, layout = TEXT }) },
  mainWindow = { fields = with(WINDOW, { height = NUMBER, scale = NUMBER }) },
  minimapButton = { fields = { angle = NUMBER, shown = ON_OR_OFF } },
  -- The settings.
  priceSource = TEXT, stalePrices = TEXT, gearValue = TEXT, consumableValue = TEXT, design = TEXT,
  tsmPriceString = TEXT, ahCut = NUMBER, slowSellerThreshold = NUMBER, valuableDropThreshold = NUMBER,
  realPrice = NUMBER, merchantWarningGain = NUMBER, uncountedReminder = ON_OR_OFF,
  -- What was said once.
  toWelcome = ON_OR_OFF, priceAddonTold = ON_OR_OFF, uncountedSaid = ON_OR_OFF,
} }

-- Whether a save is this version's to read and write: `version`, its own
-- schema version, isn't below the save's. A save that names none, or one that
-- can't be read, is taken as this version's: nothing newer writes that.
function SavedData.fits(savedState, version)
  local saved = type(savedState) == "table" and savedState.schemaVersion
  return not isFinite(saved) or saved <= version
end

-- The list's records that can be read, in order, in the same table; the
-- others, and what is under a key that is no place in a list, given to
-- `move(key, value)`.
local function checkList(records, shape, move)
  local places, isWhole = {}, true
  for key, value in pairs(records) do
    if type(key) == "number" and fits(value, shape) then
      table.insert(places, key)
    else
      isWhole = false
      move(key, value)
    end
  end
  table.sort(places)
  if isWhole and (places[#places] or 0) == #places and (places[1] or 1) == 1 then
    return
  end
  local kept = {}
  for index, key in ipairs(places) do
    kept[index] = records[key]
  end
  for key in pairs(records) do
    records[key] = nil
  end
  for index, value in ipairs(kept) do
    records[index] = value
  end
end

local checkNode -- defined below: a node's children are nodes

-- Checks every value of `parent` under `keys` as `node`.
local function checkEach(parent, keyType, node, path, move)
  local wrong = {}
  for key, value in pairs(parent) do
    if type(key) ~= keyType or not checkNode(value, node, path .. tostring(key), move) then
      table.insert(wrong, key)
    end
  end
  for _, key in ipairs(wrong) do
    move(path .. tostring(key), parent[key])
    parent[key] = nil
  end
end

-- Whether a value is as its node says, once what is wrong inside it is moved
-- out of it. `path` names it, as "sales.postings".
function checkNode(value, node, path, move)
  if node.shape then
    return fits(value, node.shape)
  elseif type(value) ~= "table" then
    return false
  elseif node.list then
    checkList(value, node.list, function(key, bad)
      move(path .. "." .. tostring(key), bad)
    end)
  elseif node.each then
    checkEach(value, node.key, node.each, path .. ".", move)
  else
    for field, child in pairs(node.fields) do
      if value[field] ~= nil and not checkNode(value[field], child, path .. "." .. field, move) then
        move(path .. "." .. field, value[field])
        value[field] = nil
      end
    end
  end
  return true
end

-- The next free number for a list whose records have one, when the list's
-- own count can't be read: above every one given.
local function restoreNext(holder, field, records)
  if type(holder) ~= "table" or holder[field] ~= nil or type(records) ~= "table" then
    return
  end
  local last = 0
  for _, entry in ipairs(records) do
    last = math.max(last, entry.id)
  end
  holder[field] = last + 1
end

-- Moves every record of `savedState` that can't be read to its `unreadable`
-- list, at `now`, and returns how many this look moved. Cheap enough for
-- every login: it reads each value once and makes nothing.
function SavedData.setAside(savedState, now)
  local moved = {}
  local function move(path, value)
    table.insert(moved, { at = now, from = path:gsub("^%.", ""), data = value })
  end
  if savedState.unreadable ~= nil and type(savedState.unreadable) ~= "table" then
    move("unreadable", savedState.unreadable)
    savedState.unreadable = nil
  end
  checkNode(savedState, TREE, "", move)
  restoreNext(savedState.sales, "nextId", savedState.sales and savedState.sales.postings)
  restoreNext(savedState.goals, "nextID", savedState.goals and savedState.goals.list)
  if savedState.goals and not savedState.goals.list then
    savedState.goals.list, savedState.goals.nextID = {}, 1
  end
  if moved[1] then
    savedState.unreadable = savedState.unreadable or {}
    for _, each in ipairs(moved) do
      table.insert(savedState.unreadable, each)
    end
  end
  return #moved
end

-- How many records are set aside in a save, from this login or before.
function SavedData.count(savedState)
  return type(savedState.unreadable) == "table" and #savedState.unreadable or 0
end

ns.SavedData = SavedData
