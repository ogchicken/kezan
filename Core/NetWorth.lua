-- Session core (ADR 0003): net worth. What each character holds, valued at
-- Kezan's item values: its gold, its bags, its bank, the gold its mail
-- held when Kezan last saw it and, where Kezan has them, its mail's items,
-- its AH listings and its auctions that ended; and a daily snapshot of each
-- character's net worth, for its change over 7 and 30 days, split into
-- its gold, new goods and price moves, what was first seen since left out
-- (NetWorth:comparable). Plain Lua 5.1
-- that reads no WoW global: Game/Inventory.lua tells it what the bags and the
-- bank hold, and the Net worth section asks it for a report.
--
-- Its state is two optional tables of KezanDB, each made on first write,
-- so it needs no schema change:
-- - KezanDB.inventory, the inventory snapshots Kezan took itself:
--   {
--     characters = { [character] = { bags = <group>, bank = <group>,
--       mailGold = { copper = <copper>, seenAt = <s>, sales = { { name,
--         units, bid, buyout }, ... } or nil, returned = { { kind, itemID,
--         name, units, isFull }, ... } or nil, partial = true or nil } } },
--     accountBank = <group>, -- only where the client shows an account bank
--   }
--   where <group> = { items = { [itemID] = count }, bound = { [itemID] =
--   count }, seenAt = <s> }: how many of each item the group held when it
--   was last seen, how many of those were bound to the character, and
--   when, in seconds since the epoch; mailGold the gold the character's
--   inbox held the last time Kezan saw it open, sales' money included,
--   less what was taken since: `sales` the sales whose money it holds, as
--   their invoices say, `returned` the auctions that came back that it
--   holds, `kind` "expired" or "cancelled", `partial` true when the inbox showed only some
--   of its mails (a key of its own, which 0.4.0 doesn't read);
-- - KezanDB.netWorth = { [character] = { [day] = <copper> } }: each
--   character's net worth, once a day, the day as "YYYY-MM-DD", kept for
--   KEEP_DAYS days, in the shape 0.4.0 keeps and reads;
-- - KezanDB.netWorthDetail = { [character] = { [day] = { gold = <copper>,
--   items = { [itemID] = { count = <units>, value = <copper>,
--   bound = <units>, boundValue = <copper> } } } } }, optional: the same
--   snapshot's gold, on the character and in its mail, and each item it held across its groups with the
--   value of all its units together, and of those bound to the character,
--   which take their vendor value (bound and boundValue only when some
--   are; a snapshot kept before they were has none, and reads as none
--   bound); and
--   - groups = { [group] = <copper> }: the groups of SEEN_GROUPS Kezan knew
--     then, with what each was worth. A snapshot kept before they were has
--     none: which groups it counts can't be told;
--   - firstSeen = { [group] = { value = <copper>, items = <as above, nil
--     for mailGold> } }, optional: of those, the ones the snapshot before it
--     didn't know.
--   Items, firstSeen's too, are dropped DETAIL_DAYS days on, so the saved size stays
--   bounded; a snapshot kept before Kezan noted gold and items has no
--   detail. A build of 0.5.0 before its release kept the detail in the
--   snapshot itself, { worth, gold, items }, which 0.4.0 can't read:
--   NetWorth:prune splits such a snapshot in two.
--
-- An inventory's values are never stored: it is valued when a report is
-- asked for, at the item values of that moment, so that item rules, the
-- price source and the AH cut always apply. Only a snapshot keeps the
-- values of its day, to tell price moves from goods gained or lost.

local _, ns = ...

local NetWorth = {}
NetWorth.__index = NetWorth

-- The groups a character's items are held in, in the order the Net worth
-- section shows them. Kezan sees the bags and the bank itself; mail comes
-- from Syndicator only, listings and ended auctions from the sales store:
-- "ended" are the units whose auction is over and whose mail Kezan has not
-- seen yet, at their item value, and, where Syndicator has no mail, those
-- that came back and wait in the mailbox (ADR 0007).
NetWorth.GROUPS = { "bags", "bank", "mail", "listings", "ended" }

-- What a snapshot can have been kept without, in the order it is told: the
-- groups, and the gold in the mail. The money itself is always known.
local SEEN_GROUPS = { "bags", "bank", "mail", "listings", "ended", "mailGold" }

-- How long a mail is kept, in days. Mail gold seen longer ago than this has
-- run out or been taken elsewhere.
NetWorth.MAIL_DAYS = 30
local SECONDS_PER_DAY = 86400

-- The groups Kezan records itself, for a character and for the account.
local OWN_GROUPS = { bags = true, bank = true }

-- How many days of snapshots are kept, and the periods a report gives the
-- change over.
NetWorth.KEEP_DAYS = 90
NetWorth.PERIODS = { 7, 30 }

-- How many days a snapshot keeps its items: enough for the 30-day change
-- to be split on a day the player logs in every day.
NetWorth.DETAIL_DAYS = 31

-- The parts a change splits into, as NetWorth.splitChange gives them.
local SPLIT_PARTS = { "gold", "goods", "priceMoves", "newGoods" }

-- ports: savedState, the table the in-game layer stores as KezanDB, and
-- mayPrune(), optional: whether the day it is told is sure enough to drop old
-- snapshots by; always when it is left out. A net worth built later on the same
-- table carries on where this one left off.
function NetWorth.new(ports)
  local netWorth = setmetatable({}, NetWorth)
  netWorth.savedState = ports.savedState
  netWorth.mayPrune = ports.mayPrune
  -- The inbox indexes whose gold was taken since each character's inbox
  -- was last read, so that a take asked for twice comes off once. Not
  -- saved: a reload reads the inbox again before anything is taken.
  netWorth.takenSinceRead = {}
  return netWorth
end

-- An empty holding: what one group holds, as the report takes it.
-- { items = { [itemID] = count }, bound = { [itemID] = count }, links =
-- { [itemID] = itemLink }, versions = { [itemID] = list } }; links are
-- optional and only ever used to value the item, never stored. versions
-- lists { name, link, count, bound } for each name an item's links have, as
-- "of the Owl" and "of the Bear": each has a price of its own.
function NetWorth.newHolding()
  return { items = {}, bound = {}, links = {}, versions = {} }
end

-- Adds a stack to its version of the item.
local function addToVersion(holding, itemID, count, isBound, link)
  local list = holding.versions[itemID] or {}
  holding.versions[itemID] = list
  local name = ns.ItemIndex.linkName(link) or link
  local version
  for _, each in ipairs(list) do
    version = each.name == name and each or version
  end
  if not version then
    version = { name = name, link = link, count = 0, bound = 0 }
    table.insert(list, version)
  end
  version.count = version.count + count
  version.bound = version.bound + (isBound and count or 0)
end

-- Adds one stack to a holding: `count` units of the item, bound to the
-- character when `isBound` is true, with its item link when known. A
-- stack with no item ID or no positive count is ignored.
function NetWorth.addStack(holding, itemID, count, isBound, link)
  if type(itemID) ~= "number" or type(count) ~= "number" or count <= 0 then
    return
  end
  holding.items[itemID] = (holding.items[itemID] or 0) + count
  if isBound then
    holding.bound[itemID] = (holding.bound[itemID] or 0) + count
  end
  if link then
    holding.links[itemID] = holding.links[itemID] or link
    addToVersion(holding, itemID, count, isBound, link)
  end
end

local function copyCounts(counts)
  local copy = {}
  for itemID, count in pairs(counts or {}) do
    copy[itemID] = count
  end
  return copy
end

-- A holding as stored: its counts and when it was seen, no links.
local function storedGroup(holding, seenAt)
  return { items = copyCounts(holding.items), bound = copyCounts(holding.bound), seenAt = seenAt }
end

-- KezanDB.inventory, made on first use when `create` is true.
function NetWorth:inventory(create)
  local inventory = self.savedState.inventory
  if not inventory and create then
    inventory = {}
    self.savedState.inventory = inventory
  end
  if inventory and create then
    inventory.characters = inventory.characters or {}
  end
  return inventory
end

-- Whether Kezan has seen this of the character itself: "bags", "bank" or
-- "mailGold".
function NetWorth:hasSeen(character, group)
  local inventory = self:inventory()
  local groups = inventory and inventory.characters and inventory.characters[character]
  return groups ~= nil and groups[group] ~= nil
end

-- Notes what one of a character's own groups, "bags" or "bank", holds now,
-- replacing what was seen before. `seenAt`: seconds since the epoch. Any
-- other group is ignored, since Kezan doesn't see it.
function NetWorth:seen(character, group, holding, seenAt)
  if not OWN_GROUPS[group] then
    return
  end
  local characters = self:inventory(true).characters
  local groups = characters[character] or {}
  characters[character] = groups
  groups[group] = storedGroup(holding, seenAt)
end

-- What the character itself holds as last seen, in its bags and its bank
-- together: { items = { [itemID] = <count> }, bagsAt, bankAt = <s or nil>,
-- accountBank }, or nil when its bags were never seen. For telling what of
-- a session's loot is still held (Core/Outcomes.lua). Worn gear and the
-- mailbox are in none of them. The account bank's units, { [itemID] =
-- <count> } or nil, stand apart: they belong to every character and so to
-- none, as in NetWorth:report and ItemPage.held, or each would count them.
function NetWorth:held(character)
  local inventory = self:inventory()
  local groups = inventory and inventory.characters and inventory.characters[character]
  if not groups or not groups.bags then
    return nil
  end
  local items = {}
  local function add(group)
    for itemID, count in pairs(group and group.items or {}) do
      items[itemID] = (items[itemID] or 0) + count
    end
  end
  add(groups.bags)
  add(groups.bank)
  return {
    items = items, bagsAt = groups.bags.seenAt, bankAt = groups.bank and groups.bank.seenAt,
    accountBank = inventory.accountBank and inventory.accountBank.items,
  }
end

local function isWholeCopper(copper)
  return type(copper) == "number" and copper >= 0 and copper % 1 == 0
end

-- A sale whose money a mail holds, as kept: { name, units, bid, buyout },
-- or nil when it can't be read.
local function keptSale(sale)
  if type(sale) ~= "table" or type(sale.name) ~= "string" then
    return nil
  end
  local units = type(sale.units) == "number" and sale.units > 0 and sale.units or 1
  return {
    name = sale.name, units = units,
    bid = isWholeCopper(sale.bid) and sale.bid or nil, buyout = isWholeCopper(sale.buyout) and sale.buyout or nil,
  }
end

-- Notes the gold a character's inbox holds now, `copper`, seen with the
-- mailbox open: `sales`, optional, the sales whose money it holds, {
-- name, units, bid, buyout } each as the seller's invoices say, which are
-- sold and no longer listed; `partial` true when the inbox showed only
-- some of its mails; `returned`, optional, the auctions that came back in
-- it, { kind, itemID, name, units, isFull } each, no longer listed either. A count
-- that isn't a whole amount of copper is ignored.
function NetWorth:seenMailGold(character, copper, seenAt, sales, partial, returned)
  if not isWholeCopper(copper) then
    return
  end
  local kept = {}
  for _, sale in ipairs(sales or {}) do
    local one = keptSale(sale)
    if one then
      table.insert(kept, one)
    end
  end
  local characters = self:inventory(true).characters
  local groups = characters[character] or {}
  characters[character] = groups
  groups.mailGold = {
    copper = copper, seenAt = seenAt, sales = kept[1] and kept or nil, partial = partial or nil,
    returned = returned and returned[1] and returned or nil,
  }
end

-- Notes the inbox as the in-game layer read it with the mailbox open:
-- `mails[index]`, for index 1 to `count`, is { copper, sale } for a mail
-- holding gold (`sale` as seenMailGold takes it, optional), { returned }
-- for an auction that came back (as seenMailGold takes each), nil for one
-- holding neither, or false for one whose gold came back unreadable, in
-- which case the whole read is dropped and the mail gold seen before
-- stays. Returns true when the read was kept. A kept read starts the
-- takes over: every index can come off once again.
function NetWorth:seenInbox(character, mails, count, seenAt, partial)
  if type(mails) ~= "table" or type(count) ~= "number" then
    return false
  end
  local copper, sales, returned = 0, {}, {}
  for index = 1, count do
    local mail = mails[index]
    if mail == false then
      return false
    elseif type(mail) == "table" and isWholeCopper(mail.copper) and mail.copper > 0 then
      copper = copper + mail.copper
      table.insert(sales, mail.sale)
    elseif type(mail) == "table" then
      table.insert(returned, mail.returned)
    end
  end
  self.takenSinceRead[character] = {}
  self:seenMailGold(character, copper, seenAt, sales, partial, returned)
  return true
end

-- The character's mail gold as saved, or nil.
local function mailGoldOf(netWorth, character)
  local inventory = netWorth:inventory(false)
  local groups = inventory and inventory.characters and inventory.characters[character]
  local record = groups and groups.mailGold
  return type(record) == "table" and isWholeCopper(record.copper) and record or nil
end

local function sameSale(a, b)
  return a.name == b.name and a.units == b.units and a.bid == b.bid and a.buyout == b.buyout
end

-- A mail's gold taken, `copper`, and `sale`, optional, the sale its money
-- was, as seenMailGold takes them: the mail gold seen drops by as much,
-- and loses that sale, so that it holds true should the mailbox close
-- before the inbox is read again.
function NetWorth:mailGoldTaken(character, copper, sale)
  local record = mailGoldOf(self, character)
  if not record then
    return
  end
  if isWholeCopper(copper) then
    record.copper = math.max(0, record.copper - copper)
  end
  local taken = keptSale(sale)
  if taken and type(record.sales) == "table" then
    for index, kept in ipairs(record.sales) do
      if type(kept) == "table" and sameSale(kept, taken) then
        table.remove(record.sales, index)
        break
      end
    end
    if not record.sales[1] then
      record.sales = nil
    end
  end
end

-- The gold of the inbox mail at `index` taken, `copper`, and `sale`,
-- optional, the sale its money was: it comes off as mailGoldTaken says,
-- once per index until the inbox is read again, as the client may be
-- asked to take the same mail twice before the server answers. Returns
-- true when it came off.
function NetWorth:inboxTaken(character, index, copper, sale)
  local taken = self.takenSinceRead[character] or {}
  self.takenSinceRead[character] = taken
  if index == nil or taken[index] or not isWholeCopper(copper) or copper <= 0 then
    return false
  end
  taken[index] = true
  self:mailGoldTaken(character, copper, sale)
  return true
end

-- A character's AH listings still up (Sales:openListings), { itemID,
-- quantity, link } each, as a holding, or nil when there are none.
function NetWorth.listingsHolding(listings)
  local holding = NetWorth.newHolding()
  for _, listing in ipairs(listings) do
    local link = listing.link
    NetWorth.addStack(holding, listing.itemID, listing.quantity, false, type(link) == "string" and link or nil)
  end
  return next(holding.items) ~= nil and holding or nil
end

-- A character's ended auctions as a holding, or nil when there are none:
-- `unseen`, the units whose mail Kezan has not seen (Sales:endedUnseen), {
-- itemID, link, quantity } each, and those `returned` to its mailbox
-- (mailGold's). Where Syndicator has the mail, `mail`, a holding, the units
-- that came back are in it, and units of the same item it holds can be the
-- ones not seen: neither is counted twice.
function NetWorth.endedHolding(unseen, returned, mail)
  local list, inMail = {}, {}
  for _, entry in ipairs(unseen) do
    local itemID, units = entry.itemID, entry.quantity
    if mail and itemID then
      inMail[itemID] = inMail[itemID] or mail.items[itemID] or 0
      local both = math.min(units, inMail[itemID])
      units, inMail[itemID] = units - both, inMail[itemID] - both
    end
    table.insert(list, { itemID = itemID, link = entry.link, quantity = units })
  end
  for _, back in ipairs(not mail and type(returned) == "table" and returned or {}) do
    if type(back) == "table" then
      table.insert(list, { itemID = back.itemID, quantity = back.units })
    end
  end
  return NetWorth.listingsHolding(list)
end

-- The auctions' mails the character's inbox held when Kezan last saw it,
-- less the sales taken since, whose units are listed no more
-- (Sales:openListings): { kind = "sold", name, units, bid, buyout, at } and
-- { kind = "expired" | "cancelled", itemID, name, units, at } each, `at`
-- when it was seen. Copies.
function NetWorth:mailSeen(character)
  local record, mails = mailGoldOf(self, character) or {}, {}
  for _, sale in ipairs(type(record.sales) == "table" and record.sales or {}) do
    local one = keptSale(sale)
    if one then
      one.kind, one.at = "sold", record.seenAt
      table.insert(mails, one)
    end
  end
  for _, mail in ipairs(type(record.returned) == "table" and record.returned or {}) do
    table.insert(mails, {
      kind = mail.kind, itemID = mail.itemID, name = mail.name, units = mail.units, isFull = mail.isFull,
      at = record.seenAt,
    })
  end
  return mails
end

-- Notes what the account bank holds now, for a client that shows one.
function NetWorth:seenAccountBank(holding, seenAt)
  self:inventory(true).accountBank = storedGroup(holding, seenAt)
end

-- A stored group as a holding: valued by item ID alone.
local function storedHolding(group)
  return { items = group.items or {}, bound = group.bound or {}, links = {} }
end

-- The parts of an item in a holding that are valued apart, { units, bound,
-- link } each: every version of it, and the units of no known link, by the
-- first link known; of each the bound units and the others.
local function partsOf(holding, itemID, count)
  local link = holding.links and holding.links[itemID]
  local bound = math.min(holding.bound and holding.bound[itemID] or 0, count)
  local parts, restUnits, restBound = {}, count, bound
  local function add(units, boundUnits, partLink)
    table.insert(parts, { units = units - boundUnits, bound = false, link = partLink })
    table.insert(parts, { units = boundUnits, bound = true, link = partLink })
  end
  for _, version in ipairs(holding.versions and holding.versions[itemID] or {}) do
    add(version.count, version.bound, version.link)
    restUnits, restBound = restUnits - version.count, restBound - version.bound
  end
  add(restUnits, restBound, link)
  return parts, link, bound
end

-- Values a holding. itemValue(itemID, link, bound) is the value port: the
-- per-unit item value in whole copper, or nil while the item's info has
-- not reached the client; `link` may be nil, and `bound` is true for the
-- units bound to the character, which can't be sold on the AH. A second value
-- of its says that the item's price should be checked and why
-- (Core/PriceDoubt.lua): the value is then what a vendor pays. Returns {
-- value, pending, items }: pending counts the items not valued yet (at 0
-- meanwhile), and items lists { itemID, link, versions, count, value, bound,
-- boundValue, doubt } each, bound being how many of its units are bound and
-- boundValue their part of its value; versions as the holding's, nil
-- when no link is known; doubt true when some of its units have a price to
-- check, else nil.
function NetWorth.valueHolding(holding, itemValue)
  local valued = { value = 0, pending = 0, items = {} }
  for itemID, count in pairs(holding.items) do
    local parts, link, bound = partsOf(holding, itemID, count)
    local value, boundValue, pending, isDoubtful = 0, 0, false, nil
    for _, part in ipairs(parts) do
      if part.units > 0 then
        local unitValue, doubt = itemValue(itemID, part.link, part.bound)
        isDoubtful = isDoubtful or doubt ~= nil or nil
        if unitValue == nil then
          pending = true
        else
          value = value + unitValue * part.units
          if part.bound then
            boundValue = boundValue + unitValue * part.units
          end
        end
      end
    end
    if pending then
      valued.pending = valued.pending + 1
    end
    valued.value = valued.value + value
    table.insert(valued.items, {
      itemID = itemID, link = link, versions = holding.versions and holding.versions[itemID], count = count,
      value = value, bound = bound, boundValue = boundValue, doubt = isDoubtful,
    })
  end
  return valued
end

-- The part of a character's name or key before its hyphen, "Name" of
-- "Name-Realm".
local function namePart(character)
  return (character:match("^([^-]*)")) or character
end

-- Which of `keys`, Kezan's own character keys, a character Syndicator
-- knows by `name` is. On Forever Syndicator names one by its full name
-- and its kind of realm, "Name Surname-PvE", while a key is only an id
-- (Core/Characters.lua). `fullNames`, optional: the full names Kezan
-- knows, { [fullName] = key }. In this order:
-- - "fullName": the key of its full name;
-- - "key": the key that equals the name;
-- - "name": the only key with the same name before the hyphen;
-- - "firstName": the only key of its first name, as a character not played
--   since Kezan began to keep full names. That is a guess.
-- By all but the first, only a key whose full name isn't known: one that
-- is known is another's, as a renamed character keeps the key made of its
-- old name (Core/Characters.lua). Returns the key and the rule, or nil
-- when none matches, or more than one does by name alone.
function NetWorth.matchCharacter(keys, name, fullNames)
  fullNames = fullNames or {}
  local part = namePart(name)
  local ofFullName = fullNames[name] or fullNames[part]
  local isNamed = {}
  for _, key in pairs(fullNames) do
    isNamed[key] = true
  end
  local firstName = part:match("^(%S+)%s")
  local found = {}
  for _, key in ipairs(keys) do
    local rule = key == ofFullName and "fullName"
      or not isNamed[key] and (key == name and "key"
        or namePart(key) == part and "name"
        or namePart(key) == firstName and "firstName")
    if rule then
      found[rule] = found[rule] == nil and key or false
    end
  end
  for _, rule in ipairs({ "fullName", "key", "name" }) do
    if found[rule] ~= nil then
      return found[rule] or nil, found[rule] and rule or nil
    end
  end
  if found.firstName and not ofFullName then
    return found.firstName, "firstName"
  end
  return nil
end

-- Pairs Syndicator's records with Kezan's characters: { [record] = key }
-- for each that is one of `keys`. A key takes one record at most: the one
-- matched by the first rule of NetWorth.matchCharacter, and of several by
-- one rule the first by name, so that the order the records come in never
-- matters. A second one stands as a character of its own. A guess by first
-- name alone counts only when one record makes it and `rows`, the report's
-- by key, has no other class for the character.
local function pairRecords(records, keys, rows, fullNames)
  local paired, taken, matched = {}, {}, { fullName = {}, key = {}, name = {}, firstName = {} }
  for _, record in ipairs(records) do
    if type(record.name) == "string" then
      local key, rule = NetWorth.matchCharacter(keys, record.name, fullNames)
      if key then
        matched[rule][key] = matched[rule][key] or {}
        table.insert(matched[rule][key], record)
      end
    end
  end
  for _, rule in ipairs({ "fullName", "key", "name", "firstName" }) do
    for key, itsRecords in pairs(matched[rule]) do
      table.sort(itsRecords, function(a, b)
        return a.name < b.name
      end)
      local record, class = itsRecords[1], rows[key].class
      local isWrong = rule == "firstName" and (#itsRecords > 1 or class and record.class and class ~= record.class)
      if not taken[key] and not isWrong then
        paired[record], taken[key] = key, true
      end
    end
  end
  return paired
end

-- What the report calls a character that only Syndicator knows: its name
-- there, told apart from a Kezan character's key.
local function syndicatorName(name, rows)
  return rows[name] and name .. " (Syndicator)" or name
end

-- "YYYY-MM-DD" as a count of days since 1970-01-01, by the proleptic
-- Gregorian calendar, so that days can be counted without the os library.
local function dayNumber(day)
  local y, m, d = day:match("^(%d+)-(%d+)-(%d+)$")
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not y then
    return nil
  end
  if m <= 2 then
    y = y - 1
  end
  local era = math.floor(y / 400)
  local yearOfEra = y - era * 400
  local dayOfYear = math.floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
  local dayOfEra = yearOfEra * 365 + math.floor(yearOfEra / 4) - math.floor(yearOfEra / 100) + dayOfYear
  return era * 146097 + dayOfEra - 719468
end
NetWorth.dayNumber = dayNumber

-- A character's days in one of the saved tables, made on first use.
local function daysOf(savedState, key, character)
  local saved = savedState[key] or {}
  savedState[key] = saved
  local days = saved[character] or {}
  saved[character] = days
  return days
end

-- Keeps a character's snapshot for `day`, "YYYY-MM-DD", unless one is
-- kept for that day already: the first of the day stands. `worth` and
-- `gold` in copper; `items` as a snapshot keeps them, NetWorth.itemTotals
-- of the report's items; `groups`, optional, as a snapshot keeps them.
-- Returns true when it kept this one.
function NetWorth:snapshot(character, day, worth, gold, items, groups)
  local days = daysOf(self.savedState, "netWorth", character)
  if days[day] ~= nil then
    return false
  end
  days[day] = worth
  if gold ~= nil or items ~= nil then
    daysOf(self.savedState, "netWorthDetail", character)[day] = { gold = gold, items = items, groups = groups }
  end
  return true
end

-- A snapshot's net worth, in either shape; nil when it has none.
local function snapshotWorth(snapshot)
  if type(snapshot) == "table" then
    return snapshot.worth
  end
  return snapshot
end

-- A character's items, as a snapshot keeps them: { [itemID] = { count,
-- value, bound, boundValue } }, each item's units and value added up
-- across its groups, bound and boundValue those of its bound units, which
-- take their vendor value, nil when none is bound. `items` lists {
-- itemID, count, value, bound, boundValue } each, as a report row's items.
function NetWorth.itemTotals(items)
  local totals = {}
  for _, item in ipairs(items) do
    local held = totals[item.itemID] or { count = 0, value = 0 }
    totals[item.itemID] = held
    held.count = held.count + item.count
    held.value = held.value + item.value
    if (item.bound or 0) > 0 then
      held.bound = (held.bound or 0) + item.bound
      held.boundValue = (held.boundValue or 0) + (item.boundValue or 0)
    end
  end
  return totals
end

-- Whole copper, the nearest.
local function round(copper)
  return math.floor(copper + 0.5)
end

-- An item's units and value then and now, { countThen, valueThen,
-- countNow, valueNow }, for the units not bound and then for the bound
-- ones. A snapshot's item kept before bound units were kept apart counts
-- them all as not bound.
local function heldParts(held, current)
  local function bound(item)
    local units = type(item.bound) == "number" and item.bound or 0
    local value = type(item.boundValue) == "number" and item.boundValue or 0
    return units, value
  end
  local boundThen, boundValueThen = bound(held)
  local boundNow, boundValueNow = bound(current)
  return {
    { held.count - boundThen, held.value - boundValueThen, current.count - boundNow, current.value - boundValueNow },
    { boundThen, boundValueThen, boundNow, boundValueNow },
  }
end

-- The change from `base`, a snapshot in either shape, to `now`, { worth,
-- gold, items } as a snapshot keeps them. Returns the change of net
-- worth, nil when `base` has none, and its split, nil unless `base` has
-- its gold and items: { gold, goods, priceMoves, newGoods }, in copper.
-- - gold: gold now less gold then;
-- - goods: the rest of the change, what the items held are worth now less
--   what they were worth then;
-- - priceMoves, of the goods: for each item held both then and now, its
--   units then times the change of its value per unit, its bound units
--   and the others apart, since the two are valued apart (a snapshot kept
--   before bound units were kept apart has them all as the others);
-- - newGoods: the goods less the price moves, what was gained or lost in
--   goods themselves, items sold off included, at today's values.
function NetWorth.splitChange(base, now)
  local worthThen = snapshotWorth(base)
  if type(worthThen) ~= "number" then
    return nil, nil
  end
  local change = now.worth - worthThen
  if type(base) ~= "table" or type(base.gold) ~= "number" or type(base.items) ~= "table" then
    return change, nil
  end
  local split = { gold = now.gold - base.gold }
  split.goods = change - split.gold
  local priceMoves = 0
  for itemID, held in pairs(base.items) do
    local current = now.items[itemID]
    if current and type(held) == "table" and type(held.count) == "number" and type(held.value) == "number" then
      for _, part in ipairs(heldParts(held, current)) do
        local thenCount, thenValue, nowCount, nowValue = part[1], part[2], part[3], part[4]
        if thenCount > 0 and nowCount > 0 then
          priceMoves = priceMoves + round(thenCount * (nowValue / nowCount - thenValue / thenCount))
        end
      end
    end
  end
  split.priceMoves = priceMoves
  split.newGoods = split.goods - priceMoves
  return change, split
end

-- The items of `group` alone, as a snapshot keeps them, of a report row's
-- items; nil for the mail gold, which has none.
local function itemsOfGroup(items, group)
  if group == "mailGold" then
    return nil
  end
  local own = {}
  for _, item in ipairs(items) do
    table.insert(own, item.group == group and item or nil)
  end
  return NetWorth.itemTotals(own)
end

-- `items` and `more`, both as a snapshot keeps them, added up in a new
-- table; `sign` -1 takes `more` off instead.
local function addedItems(items, more, sign)
  local sum = {}
  for itemID, held in pairs(items) do
    sum[itemID] = held
  end
  for itemID, other in pairs(more) do
    local held = sum[itemID] or { count = 0, value = 0 }
    local both = { count = held.count + sign * other.count, value = held.value + sign * other.value }
    local bound = (held.bound or 0) + sign * (other.bound or 0)
    if bound > 0 then
      both.bound, both.boundValue = bound, (held.boundValue or 0) + sign * (other.boundValue or 0)
    end
    sum[itemID] = both.count > 0 and both or nil
  end
  return sum
end

-- What `group` held when Kezan first knew it, by the character's first
-- snapshot after `day` that says so (firstSeen), or nil.
local function firstSeenAfter(netWorth, character, day, group)
  local detail = netWorth.savedState.netWorthDetail
  local first, firstNumber
  for each, kept in pairs(detail and detail[character] or {}) do
    local number = dayNumber(each)
    local seen = type(kept) == "table" and type(kept.firstSeen) == "table" and kept.firstSeen[group]
    if seen and number > dayNumber(day) and (not first or number < firstNumber) then
      first, firstNumber = seen, number
    end
  end
  return first
end

-- A character's snapshot and its net worth now as they can be compared: `base`
-- as NetWorth:baseSnapshot gives it and `now`, { worth, gold, items, groups,
-- list, hasSyndicator }, list its report row's items. Each group known now
-- that the snapshot lacks counts in it too, as it was when Kezan first knew
-- it: what the bank held all along is no gain, and what was moved between it
-- and the bags since is none either. Where no snapshot says what it held
-- then, it is left out of now. A group known then and no more, as the mail
-- with Syndicator gone, is left out of the snapshot. Returns both, new, and
-- { lacked, gone, unsure }: the groups of each kind in SEEN_GROUPS' order, and
-- true for a snapshot that doesn't say which groups it knew.
function NetWorth:comparable(character, base, now)
  local notes = { lacked = {}, gone = {} }
  if type(base) ~= "table" then
    base = { worth = base }
  end
  local known = type(base.groups) == "table" and base.groups or nil
  local before = { worth = base.worth, gold = base.gold, items = base.items }
  local after = { worth = now.worth, gold = now.gold, items = now.items }
  for _, group in ipairs(SEEN_GROUPS) do
    local value, isGold = now.groups[group], group == "mailGold"
    if value ~= nil and not (known and known[group]) then
      local first = base.day and firstSeenAfter(self, character, base.day, group)
      if first then
        before.worth = before.worth + first.value
        if isGold then
          before.gold = before.gold and before.gold + first.value
        else
          before.items = before.items and first.items and addedItems(before.items, first.items, 1)
        end
      elseif known then
        after.worth = after.worth - value
        if isGold then
          after.gold = after.gold - value
        else
          after.items = addedItems(after.items, itemsOfGroup(now.list, group), -1)
        end
      end
      if (first or known) and (value > 0 or first and first.value > 0) then
        table.insert(notes.lacked, group)
      end
    elseif value == nil and known and known[group] and not (group == "mail" and now.hasSyndicator) then
      before.worth = before.worth - known[group]
      if isGold then
        before.gold = before.gold and before.gold - known[group]
      elseif known[group] > 0 then
        before.items = nil
      end
      table.insert(notes.gone, known[group] > 0 and group or nil)
    end
  end
  notes.unsure = not known and (now.groups.bank or now.groups.mail or now.groups.mailGold) ~= nil or nil
  return before, after, notes
end

-- Splits each snapshot an early build of 0.5.0 kept whole, { worth,
-- gold, items }, into its net worth and its detail, so that 0.4.0 can
-- read it again. One with no net worth is dropped.
local function splitWholeSnapshots(savedState)
  for character, days in pairs(savedState.netWorth or {}) do
    for day, snapshot in pairs(days) do
      if type(snapshot) == "table" then
        days[day] = type(snapshot.worth) == "number" and snapshot.worth or nil
        if days[day] and (snapshot.gold ~= nil or snapshot.items ~= nil) then
          daysOf(savedState, "netWorthDetail", character)[day] = { gold = snapshot.gold, items = snapshot.items }
        end
      end
    end
  end
end

-- Drops every snapshot more than KEEP_DAYS days before `today`, and the
-- characters left with none; the items of every snapshot more than
-- DETAIL_DAYS days before it; and any detail left with no snapshot. None
-- while the clock can't be trusted (ports.mayPrune).
function NetWorth:prune(today)
  local todayNumber = dayNumber(today)
  if not todayNumber then
    return
  end
  splitWholeSnapshots(self.savedState)
  if self.mayPrune and not self.mayPrune() then
    return
  end
  local saved, detail = self.savedState.netWorth or {}, self.savedState.netWorthDetail or {}
  for character, days in pairs(saved) do
    for day in pairs(days) do
      local number = dayNumber(day)
      if not number or todayNumber - number > NetWorth.KEEP_DAYS then
        days[day] = nil
      end
    end
    if next(days) == nil then
      saved[character] = nil
    end
  end
  for character, days in pairs(detail) do
    for day, kept in pairs(days) do
      if not (saved[character] and saved[character][day]) or type(kept) ~= "table" then
        days[day] = nil
      elseif todayNumber - dayNumber(day) > NetWorth.DETAIL_DAYS then
        kept.items = nil
        for _, first in pairs(type(kept.firstSeen) == "table" and kept.firstSeen or {}) do
          first.items = nil
        end
      end
    end
    if next(days) == nil then
      detail[character] = nil
    end
  end
end

-- A character's snapshot to read its change over `days` days from: its
-- snapshot of `days` days before `today`. A day with no snapshot, as when
-- the player didn't log in, takes the latest snapshot before it, up to
-- `days` days earlier still; so a 7-day change reads from a snapshot 7 to
-- 14 days old. { worth, gold, items, groups, day } where its detail was kept,
-- else its net worth alone; nil when there is none.
function NetWorth:baseSnapshot(character, today, days)
  local saved = self.savedState.netWorth
  local snapshots = saved and saved[character]
  local todayNumber = dayNumber(today)
  if not snapshots or not todayNumber then
    return nil
  end
  local newest, oldest = todayNumber - days, todayNumber - 2 * days
  local baseNumber, base, baseDay
  for day, snapshot in pairs(snapshots) do
    local number = dayNumber(day)
    if number and number <= newest and number >= oldest and snapshotWorth(snapshot) ~= nil
      and (not baseNumber or number > baseNumber) then
      baseNumber, base, baseDay = number, snapshot, day
    end
  end
  local detail = self.savedState.netWorthDetail
  local kept = detail and detail[character] and detail[character][baseDay]
  if type(base) == "number" and type(kept) == "table" then
    return { worth = base, gold = kept.gold, items = kept.items, groups = kept.groups, day = baseDay }
  end
  return base
end

-- The change of a character's net worth over `days` days: `copper`, its
-- net worth now, less its net worth in NetWorth:baseSnapshot. Nil when
-- there is no snapshot from then.
function NetWorth:change(character, today, copper, days)
  local base = self:baseSnapshot(character, today, days)
  if base == nil then
    return nil
  end
  return copper - snapshotWorth(base)
end

-- Totals of the report, per faction or overall: change, split and
-- loading by period, as a row's; counted by period, how many characters
-- the change adds up; notes by period as a row's, a group once. `unsplit`
-- marks a period some character could not split, `noDetail` one some character could not split for want of items
-- from then; both are dropped once the report is built.
local function newTotals(totals)
  totals.money, totals.mailGold, totals.worth, totals.characters = 0, 0, 0, 0
  totals.change, totals.split, totals.counted, totals.loading, totals.notes = {}, {}, {}, {}, {}
  totals.unsplit, totals.noDetail = {}, {}
  return totals
end

-- Adds a row's notes on a change to those of the totals: every group either
-- has, in SEEN_GROUPS' order.
local function addNotes(notes, more)
  local sum = { unsure = notes.unsure or more.unsure }
  for _, kind in ipairs({ "lacked", "gone" }) do
    local has = {}
    for _, list in ipairs({ notes[kind] or {}, more[kind] }) do
      for _, group in ipairs(list) do
        has[group] = true
      end
    end
    sum[kind] = {}
    for _, group in ipairs(SEEN_GROUPS) do
      table.insert(sum[kind], has[group] and group or nil)
    end
  end
  return sum
end

-- Adds a character's change to totals, by period. The totals' split adds
-- up the characters' splits, and is only given when every character with
-- a change has one.
local function addChange(totals, entry)
  for _, days in ipairs(NetWorth.PERIODS) do
    local change = entry.change[days]
    if change ~= nil then
      totals.change[days] = (totals.change[days] or 0) + change
      totals.counted[days] = (totals.counted[days] or 0) + 1
      totals.notes[days] = addNotes(totals.notes[days] or {}, entry.notes[days])
      local split = entry.split[days]
      if not split then
        totals.unsplit[days] = true
        if not entry.loading[days] then
          totals.noDetail[days] = true
        end
      else
        local sum = totals.split[days] or {}
        totals.split[days] = sum
        for _, part in ipairs(SPLIT_PARTS) do
          sum[part] = (sum[part] or 0) + split[part]
        end
      end
    end
  end
end

local function finishTotals(totals)
  for days in pairs(totals.unsplit) do
    totals.split[days] = nil
    totals.loading[days] = not totals.noDetail[days] or nil
  end
  totals.unsplit, totals.noDetail = nil, nil
end

-- A character's row of the report, before its groups are valued.
local function newRow(character)
  return { character = character, money = 0, groups = {}, items = {}, worth = 0, pending = 0 }
end

-- Fills a row's facts from Kezan's own: money, faction, class, and when
-- its money was seen.
local function fillKnown(row, known)
  row.money = known.money or 0
  row.moneySeenAt = known.seenAt
  row.faction = known.faction
  row.class = known.class
  row.known = true
end

-- Fills a row's facts from Syndicator where Kezan has none.
local function fillSyndicator(row, record)
  if not row.known then
    row.money = record.money or 0
    row.faction = record.faction
    row.class = record.class
  end
  row.syndicator = record
end

-- Values one group into the row: { value, seenAt, fromSyndicator, pending }.
local function addGroup(row, group, holding, seenAt, fromSyndicator, itemValue)
  local valued = NetWorth.valueHolding(holding, itemValue)
  row.groups[group] = {
    value = valued.value, seenAt = seenAt, fromSyndicator = fromSyndicator,
    pending = valued.pending > 0 and valued.pending or nil,
  }
  row.worth = row.worth + valued.value
  row.pending = row.pending + valued.pending
  for _, item in ipairs(valued.items) do
    item.group = group
    table.insert(row.items, item)
  end
end

-- The oldest thing Kezan saw itself of a row: { group, seenAt }, "gold"
-- for its money; nil when everything came from Syndicator.
local function oldestSeen(row)
  local oldest
  if row.known and row.moneySeenAt and not row.syndicator then
    oldest = { group = "gold", seenAt = row.moneySeenAt }
  end
  if row.mailGold and (not oldest or row.mailGold.seenAt < oldest.seenAt) then
    oldest = { group = "mailGold", seenAt = row.mailGold.seenAt }
  end
  for _, group in ipairs(NetWorth.GROUPS) do
    local valued = row.groups[group]
    if valued and valued.seenAt and (not oldest or valued.seenAt < oldest.seenAt) then
      oldest = { group = group, seenAt = valued.seenAt }
    end
  end
  return oldest
end

-- A report row's gold as a snapshot keeps it: on the character and in
-- its mail, so that taking the mail's gold moves nothing between gold and
-- goods in the change split.
local function goldOf(entry)
  return entry.money + (entry.mailGold and entry.mailGold.value or 0)
end

-- What each of SEEN_GROUPS a report row's figures count is worth, { [group] =
-- <copper> }, 0 for one known to be empty; nil for one Kezan doesn't know. The
-- listings and the ended auctions are always known where the report has them:
-- Kezan sees each post. Syndicator's list of mail items can't tell a mailbox
-- seen empty from one never seen, so none is known to be empty only where
-- Kezan has seen the mailbox itself. `mailGold` is what it saw there, nil too
-- once that is so long ago that what became of the gold isn't known.
local function knownGroups(entry, mailGold, input)
  local known = {}
  for _, group in ipairs(NetWorth.GROUPS) do
    known[group] = entry.groups[group] and entry.groups[group].value
  end
  known.listings = known.listings or input.listings and 0 or nil
  known.ended = known.ended or input.ended and 0 or nil
  if mailGold then
    known.mailGold = entry.mailGold and entry.mailGold.value or 0
    known.mail = known.mail or entry.syndicator and 0 or nil
  end
  return known
end

local function byValue(a, b)
  if a.value ~= b.value then
    return a.value > b.value
  end
  if a.itemID ~= b.itemID then
    return a.itemID < b.itemID
  end
  return a.group < b.group
end

-- The value port, asked once for each item, link and binding: a report
-- holds the same items many times over, across groups and characters.
-- An item not valued yet stays so for the rest of the report.
local function valuedOnce(itemValue)
  local values = {}
  return function(itemID, link, bound)
    local key = ("%s|%s|%s"):format(tostring(itemID), tostring(link), tostring(bound))
    local known = values[key]
    if not known then
      known = {}
      known.value, known.doubt = itemValue(itemID, link, bound)
      values[key] = known
    end
    return known.value, known.doubt
  end
end

-- Every character's net worth, for the Net worth section. input:
-- - known: Kezan's own characters, as ledger:characters().characters gives
--   them: { character, money, faction, class, seenAt, leftOut } each;
-- - syndicator, optional: the characters Syndicator knows, { name, money,
--   faction, class, bags, bank, mail } each, the groups as holdings (nil
--   when Syndicator has none of that group);
-- - listings, optional: listings(character), the character's AH listings
--   still up as a holding, or nil when it has none. Without it the report
--   has no listings at all;
-- - ended, optional: ended(character), the character's units whose auction is
--   over and whose mail Kezan has not seen (Sales:endedUnseen). Without it
--   the report has no ended auctions;
-- - now, optional: the time, in seconds since the epoch. Mail gold last seen
--   more than MAIL_DAYS days before it counts no more;
-- - itemValue: the value port, as NetWorth.valueHolding's, asked once
--   for each item, link and binding in a report;
-- - fullNames, optional: the full names Kezan knows, { [fullName] = key }
--   (Characters.fullNames), to match Syndicator's characters by;
-- - today, optional: "YYYY-MM-DD", for the change over each of PERIODS.
--   Old snapshots are pruned first (NetWorth:prune), so that every report
--   of a day reads the same ones.
--
-- Syndicator's data wins over Kezan's own for a character it knows: its
-- bags, bank and mail replace what Kezan last saw, group by group, where
-- it has them. Kezan's money, faction and class stand where Kezan knows
-- the character, since the ledger notes them at every change of money.
--
-- A character left out of net worth (Ledger:leaveOut), by its key here,
-- Kezan's or Syndicator's, is in none of the figures and gets no
-- snapshot: a known one's flag, or `input.leftOut`, { [character] = true },
-- says so. Syndicator's data of a Kezan character left out goes with it.
--
-- Returns { characters, factions, total, accountBank, hasMail,
-- hasListings, pending, leftOut }:
-- - characters: each { character, faction, class, money, groups, worth,
--   oldest, fromSyndicator, pending, items, change, split, loading, notes,
--   mailGold, mailGoldOver, seen }, the richest first:
--   groups by group name as { value, seenAt, fromSyndicator, pending }; mailGold
--   { value, seenAt, partial }, the gold its inbox held when Kezan last
--   saw it, less what was taken since, partial when the inbox showed only
--   some of its mails, nil when Kezan never saw it or it held none;
--   mailGoldOver, when Kezan last saw gold there, where that is too long ago
--   for the mail to be there still, and nothing of it counts; seen the
--   groups the figures count, as a snapshot keeps them; worth its money plus its
--   mail gold and every group's value; oldest as { group, seenAt }, the
--   oldest data Kezan saw itself ("mailGold" for the mail gold), nil when
--   all of it is Syndicator's;
--   items every item it holds, each { itemID, link, count, value, bound,
--   boundValue, doubt, group } (see NetWorth.valueHolding), most valuable first;
--   change by period, nil where unknown; split by
--   period as NetWorth.splitChange's, nil where its snapshot from then
--   has no items, or while some of its items are still loading; loading
--   true by period where only the items still loading keep it from a
--   split; notes by period, where there is a change, as NetWorth:comparable's:
--   what the change leaves out;
-- - factions: { faction, money, mailGold, worth, characters, change,
--   split, counted, loading, notes } each, by faction tag; a character whose faction is
--   unknown is in none. change and split by period add up the
--   characters', of those with a change, `counted` by period; split is nil
--   unless each of them has one, and loading true where each of them
--   without one has its items still loading;
-- - total: the same as a faction's over every character, without the
--   faction, the account bank's value in worth but in no change;
-- - accountBank: { value, seenAt }, or nil when Kezan never saw one;
-- - pending: how many items were not valued yet, across the report;
-- - leftOut: { character, class } of each character left out, by key.
function NetWorth:report(input)
  if input.today then
    self:prune(input.today)
  end
  local itemValue = valuedOnce(input.itemValue)
  local inventory = self:inventory(false) or {}
  local ownGroups = inventory.characters or {}
  local rows, order = {}, {}
  local function row(character)
    if not rows[character] then
      rows[character] = newRow(character)
      table.insert(order, character)
    end
    return rows[character]
  end

  local leftOut = {}
  for character in pairs(input.leftOut or {}) do
    leftOut[character] = true
  end
  for _, known in ipairs(input.known or {}) do
    fillKnown(row(known.character), known)
    if known.leftOut then
      leftOut[known.character] = true
    end
  end
  for character in pairs(ownGroups) do
    row(character)
  end
  local keys = {}
  for _, character in ipairs(order) do
    table.insert(keys, character)
  end
  table.sort(keys)
  table.sort(order)
  local paired, names = pairRecords(input.syndicator or {}, keys, rows, input.fullNames), {}
  for _, record in ipairs(input.syndicator or {}) do
    if type(record.name) == "string" then
      names[record] = paired[record] or syndicatorName(record.name, rows)
    end
  end
  for record, name in pairs(names) do
    fillSyndicator(row(name), record)
  end

  local report = {
    characters = {}, factions = {}, total = newTotals({}),
    hasMail = false, hasListings = false, pending = 0, leftOut = {},
  }
  local counted = {}
  for _, character in ipairs(order) do
    if leftOut[character] then
      table.insert(report.leftOut, { character = character, class = rows[character].class })
    else
      table.insert(counted, character)
    end
  end
  table.sort(report.leftOut, function(a, b)
    return a.character < b.character
  end)
  local byFaction = {}
  for _, character in ipairs(counted) do
    local entry = rows[character]
    local syndicator = entry.syndicator
    local own = ownGroups[character] or {}
    local mailGold = type(own.mailGold) == "table" and type(own.mailGold.copper) == "number"
      and type(own.mailGold.seenAt) == "number" and own.mailGold or nil
    local isMailOver = mailGold ~= nil and input.now ~= nil
      and input.now - mailGold.seenAt > NetWorth.MAIL_DAYS * SECONDS_PER_DAY
    for _, group in ipairs(NetWorth.GROUPS) do
      if syndicator and syndicator[group] then
        addGroup(entry, group, syndicator[group], nil, true, itemValue)
        entry.fromSyndicator = true
        report.hasMail = report.hasMail or group == "mail"
      elseif own[group] then
        addGroup(entry, group, storedHolding(own[group]), own[group].seenAt, false, itemValue)
      elseif group == "listings" and input.listings then
        local listings = input.listings(character)
        if listings then
          addGroup(entry, group, listings, nil, false, itemValue)
          report.hasListings = true
        end
      elseif group == "ended" and input.ended then
        local ended = NetWorth.endedHolding(input.ended(character),
          not isMailOver and mailGold and mailGold.returned, syndicator and syndicator.mail)
        if ended then
          addGroup(entry, group, ended, nil, false, itemValue)
          report.hasMail = true
        end
      end
    end
    if mailGold and isMailOver then
      entry.mailGoldOver = mailGold.copper > 0 and mailGold.seenAt or nil
    elseif mailGold and mailGold.copper > 0 then
      entry.mailGold = { value = mailGold.copper, seenAt = mailGold.seenAt, partial = mailGold.partial == true }
      entry.worth = entry.worth + mailGold.copper
      report.hasMail = true
    end
    entry.worth = entry.worth + entry.money
    entry.oldest = oldestSeen(entry)
    table.sort(entry.items, byValue)
    entry.change, entry.split, entry.loading, entry.notes = {}, {}, {}, {}
    entry.seen = knownGroups(entry, not isMailOver and mailGold or nil, input)
    if input.today then
      local now = {
        worth = entry.worth, gold = goldOf(entry), items = NetWorth.itemTotals(entry.items), groups = entry.seen,
        list = entry.items, hasSyndicator = syndicator ~= nil,
      }
      -- A character Kezan has come to know since Syndicator alone did was
      -- snapshotted under Syndicator's name for it until then.
      local otherName = entry.syndicator and entry.syndicator.name ~= character and entry.syndicator.name
      for _, days in ipairs(NetWorth.PERIODS) do
        local base = self:baseSnapshot(character, input.today, days)
          or otherName and self:baseSnapshot(otherName, input.today, days)
        local change, split
        if type(snapshotWorth(base)) == "number" then
          local before, after, notes = self:comparable(character, base, now)
          change, split = NetWorth.splitChange(before, after)
          entry.notes[days] = notes
        end
        entry.change[days] = change
        if entry.pending == 0 then
          entry.split[days] = split
        elseif split then
          entry.loading[days] = true
        end
      end
    end
    entry.known, entry.syndicator, entry.moneySeenAt = nil, nil, nil
    table.insert(report.characters, entry)

    local inMail = entry.mailGold and entry.mailGold.value or 0
    report.total.money = report.total.money + entry.money
    report.total.mailGold = report.total.mailGold + inMail
    report.total.worth = report.total.worth + entry.worth
    report.total.characters = report.total.characters + 1
    addChange(report.total, entry)
    report.pending = report.pending + entry.pending
    if entry.faction then
      local faction = byFaction[entry.faction] or newTotals({ faction = entry.faction })
      byFaction[entry.faction] = faction
      faction.money = faction.money + entry.money
      faction.mailGold = faction.mailGold + inMail
      faction.worth = faction.worth + entry.worth
      faction.characters = faction.characters + 1
      addChange(faction, entry)
    end
  end

  if inventory.accountBank then
    local valued = NetWorth.valueHolding(storedHolding(inventory.accountBank), itemValue)
    report.accountBank = { value = valued.value, seenAt = inventory.accountBank.seenAt }
    report.total.worth = report.total.worth + valued.value
    report.pending = report.pending + valued.pending
  end

  table.sort(report.characters, function(a, b)
    if a.worth ~= b.worth then
      return a.worth > b.worth
    end
    return a.character < b.character
  end)
  finishTotals(report.total)
  for _, faction in pairs(byFaction) do
    finishTotals(faction)
    table.insert(report.factions, faction)
  end
  table.sort(report.factions, function(a, b)
    return a.faction < b.faction
  end)
  return report
end

-- The last snapshot of a character's before `today` that says which groups it
-- knew, or nil when its last one before today doesn't.
local function groupsBefore(savedState, character, today)
  local last, lastDay
  for day in pairs(savedState.netWorth[character] or {}) do
    if dayNumber(day) and dayNumber(day) < dayNumber(today) and (not lastDay or day > lastDay) then
      lastDay = day
    end
  end
  local detail = savedState.netWorthDetail and savedState.netWorthDetail[character]
  last = lastDay and detail and detail[lastDay]
  return type(last) == "table" and type(last.groups) == "table" and last.groups or nil
end

-- Notes on today's snapshot what each group held that the one before didn't
-- know (firstSeen). A group Kezan came to know since today's was kept is added
-- to it as it is now, once its items are valued: the bank opened for the first
-- time an hour after login. What was already known then stands.
local function addFirstSeen(savedState, entry, today)
  local kept = savedState.netWorthDetail and savedState.netWorthDetail[entry.character]
  kept = kept and kept[today]
  if type(kept) ~= "table" or type(kept.groups) ~= "table" or type(kept.items) ~= "table" then
    return
  end
  local before = groupsBefore(savedState, entry.character, today)
  for _, group in ipairs(SEEN_GROUPS) do
    local value, valued = entry.seen[group], entry.groups[group]
    local isNew = value ~= nil and kept.groups[group] == nil and (not valued or not valued.pending)
    local items = itemsOfGroup(entry.items, group)
    if isNew then
      local days = savedState.netWorth[entry.character]
      kept.groups[group], days[today] = value, days[today] + value
      if group == "mailGold" then
        kept.gold = kept.gold + value
      else
        kept.items = addedItems(kept.items, items, 1)
      end
    end
    if before and before[group] == nil and kept.groups[group] ~= nil
      and not (kept.firstSeen and kept.firstSeen[group]) then
      kept.firstSeen = kept.firstSeen or {}
      kept.firstSeen[group] = { value = value or 0, items = items }
    end
  end
end

-- Keeps today's snapshot of every character in a report whose items were
-- all valued, with its gold, items and groups, the first of the day standing
-- but for what was first seen since (addFirstSeen), then prunes old ones. A
-- character with items still loading is left for a later report, so that a
-- snapshot never counts them at 0. Returns how many it kept.
function NetWorth:keepSnapshots(report, today)
  local kept = 0
  for _, entry in ipairs(report.characters) do
    if entry.pending == 0 and self:snapshot(entry.character, today, entry.worth, goldOf(entry),
      NetWorth.itemTotals(entry.items), entry.seen) then
      kept = kept + 1
    end
    addFirstSeen(self.savedState, entry, today)
  end
  self:prune(today)
  return kept
end

ns.NetWorth = NetWorth
