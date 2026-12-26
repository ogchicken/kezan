-- Session core (ADR 0003): the item index behind the Items section's
-- search: every item Kezan knows, by item ID. Read, never saved.
--
-- The history's items are indexed in one pass when the index is first
-- asked for (ItemIndex:sync) and kept: a session that stops is added on
-- the next ask, and only a deleted one has it built again. What changes
-- more often, and is small, is handed over whole whenever it is read
-- again (ItemIndex:setOthers): the current sessions, those set aside, what
-- the characters hold, the sales, the watched items, the item rules and the
-- keep list.
--
-- An item is one item ID. Links of one ID with other names, as "of the
-- Owl" and "of the Bear", are versions of it, each with a price of its own.
-- Any of their names finds the item, and a search that only one of them
-- matches gives that one. An item known by its ID alone, as from a bag's snapshot or an
-- item rule, takes its name from the client, and can be found by its ID
-- until the client has loaded it.

local _, ns = ...

local ItemIndex = {}
ItemIndex.__index = ItemIndex

-- The kinds of other items an index takes.
ItemIndex.KINDS = { "current", "aside", "held", "sales", "watched", "rules", "kept" }

-- How well a name matches a search, best first: the whole name, its
-- start, the start of a word in it, anywhere in it.
local EXACT, START, WORD, WITHIN = 1, 2, 3, 4

-- The item name in a link, "[Runecloth]" read as "Runecloth"; nil when it
-- holds none, as a link made before the client had loaded the item.
function ItemIndex.linkName(link)
  return link:match("|h%[(.+)%]|h")
end

-- An empty index. nameOf(itemID): an item's name, or nil while the client
-- has not loaded it.
function ItemIndex.new(nameOf)
  return setmetatable({ nameOf = nameOf, others = {}, items = {}, count = 0 }, ItemIndex)
end

-- The item's entry in `items`, made on first use: { itemID, link, names,
-- sessions, lastAt }: link the one seen last; names { [name] = link },
-- each version's name with the link seen last under it; sessions the
-- stored sessions that hold it, oldest first.
local function entryOf(items, itemID)
  local entry = items[itemID]
  if not entry then
    entry = { itemID = itemID, names = {}, sessions = {} }
    items[itemID] = entry
  end
  return entry
end

local function addLink(entry, link)
  entry.link = link
  local name = ItemIndex.linkName(link)
  if name then
    entry.names[name] = link
  end
end

-- Calls add(link) for each item a session, stopped or not, knows of without
-- having looted it: its consumables used and the items it opened, as a clam.
function ItemIndex.eachOtherLink(session, add)
  for link in pairs(session.consumed or {}) do
    add(link)
  end
  for _, tallies in ipairs({ session.mobs or {}, session.objects or {} }) do
    for _, tally in pairs(tallies) do
      for link in pairs(tally.opened or {}) do
        add(link)
      end
    end
  end
end

-- Adds a stored session's items: the looted ones count the session, its
-- consumables used and the items it opened, as a clam, only the name.
local function addSession(self, stored)
  local seen = {}
  local items = self.items
  for link, item in pairs(stored.items or {}) do
    local itemID = ns.HistoryIndex.itemID(link)
    if itemID then
      local entry = entryOf(items, itemID)
      addLink(entry, link)
      if not seen[itemID] and (item.quantity or 0) > 0 then
        seen[itemID] = true
        table.insert(entry.sessions, stored)
        entry.lastAt = math.max(entry.lastAt or 0, stored.stoppedAt or stored.startedAt)
      end
    end
  end
  ItemIndex.eachOtherLink(stored, function(link)
    local itemID = ns.HistoryIndex.itemID(link)
    if itemID then
      addLink(entryOf(items, itemID), link)
    end
  end)
end

-- Brings the index up to `history` (KezanDB's history). A session joins
-- the history at its end, or just before one stopped since, and one deleted
-- shortens it, so the
-- history's length and its newest session tell what changed: nothing, one
-- stopped, which is added, or anything else, which has it built again.
function ItemIndex:sync(history)
  local count = #history
  local newest = history[count]
  if count == self.count and newest == self.newest then
    return
  elseif count == self.count + 1 and history[count - 1] == self.newest then
    addSession(self, newest)
  else
    self.items = {}
    for _, stored in ipairs(history) do
      addSession(self, stored)
    end
  end
  self.count, self.newest = count, newest
  self.merged = nil
end

-- Replaces the other items of one of ItemIndex.KINDS: a list of { itemID,
-- link, name, count, looted, sessions } each; link and name nil when
-- unknown, count, how many are held, only for "held". Only for "current" and
-- "aside": looted, false when the session holds none any more or only used
-- or opened it, and sessions,
-- 1 at the first of the item's versions a session looted. An item listed
-- twice adds up.
function ItemIndex:setOthers(kind, list)
  self.others[kind] = list
  self.merged = nil
end

-- Adds the name of `other`, one of setOthers' entries, to `names`, {
-- [name] = link or false }: its link's own name, or the name it is known by
-- alone.
local function addName(names, other)
  local linkName = other.link and ItemIndex.linkName(other.link)
  local name = linkName or other.name
  if name and not names[name] then
    names[name] = linkName and other.link or false
  end
end

-- Every item of the history and the others as one list, kept until either
-- changes: { itemID, link, names, sessions (how many looted it, those not
-- stopped yet too), lastAt, held, and current, sales, watched, rules and
-- kept, true where it is one }. names is { [name] = a link of that name, or
-- false while none is known }.
local function mergedItems(self)
  if self.merged then
    return self.merged
  end
  local list, byID = {}, {}
  local function mergedOf(itemID)
    local item = byID[itemID]
    if not item then
      item = { itemID = itemID, names = {}, sessions = 0, held = 0 }
      byID[itemID] = item
      table.insert(list, item)
    end
    return item
  end
  for itemID, entry in pairs(self.items) do
    local item = mergedOf(itemID)
    item.link, item.sessions, item.lastAt = entry.link, #entry.sessions, entry.lastAt
    for name, link in pairs(entry.names) do
      item.names[name] = link
    end
  end
  for _, kind in ipairs(ItemIndex.KINDS) do
    for _, other in ipairs(self.others[kind] or {}) do
      local item = mergedOf(other.itemID)
      item.link = item.link or other.link
      if kind == "held" then
        item.held = item.held + (other.count or 0)
      elseif other.looted ~= false then
        item.sessions = item.sessions + (other.sessions or 0)
        item[kind] = true
      end
      addName(item.names, other)
    end
  end
  self.merged = list
  return list
end

-- An item's name to show: its only one, or, with none or several versions,
-- the client's name of its ID, else its first by the alphabet. Nil when
-- none is known. Kept with the item once known.
local function nameToShow(self, item)
  if item.name then
    return item.name
  end
  local first = next(item.names)
  if first and next(item.names, first) == nil then
    item.name = first
    return first
  end
  local loaded = self.nameOf and self.nameOf(item.itemID)
  if loaded then
    item.name = loaded
    item.names[loaded] = item.names[loaded] or false
    return loaded
  end
  for name in pairs(item.names) do
    if name < first then
      first = name
    end
  end
  return first
end

-- How `name` matches `query`, both lower case: EXACT to WITHIN, nil when
-- it doesn't.
local function nameMatch(name, query)
  if name == query then
    return EXACT
  end
  local at = name:find(query, 1, true)
  if not at then
    return nil
  elseif at == 1 then
    return START
  end
  while at do
    if name:sub(at - 1, at - 1):find("[%s%p]") then
      return WORD
    end
    at = name:find(query, at + 1, true)
  end
  return WITHIN
end

-- How an item matches `query`: its best name's match, or its item ID typed
-- in full. Then the names that match, { [name] = its match }, or nil when
-- it is no name that does.
local function itemMatch(item, query)
  if tostring(item.itemID) == query then
    return EXACT
  end
  local best, matches = nil, {}
  item.lowerNames = item.lowerNames or {}
  for name in pairs(item.names) do
    local lower = item.lowerNames[name] or ns.Letters.lower(name)
    item.lowerNames[name] = lower
    local match = nameMatch(lower, query)
    matches[name] = match
    if match and (not best or match < best) then
      best = match
    end
  end
  return best, matches
end

-- The versions among `names`, { [name] = link or false }, as a list of {
-- name, link } by name: those with a link, and where one of the links names
-- a version, not the client's own for the item ID, which is none.
local function versionList(names)
  local list, named = {}, {}
  for name, link in pairs(names) do
    if link then
      local version = { name = name, link = link }
      table.insert(list, version)
      if ns.ItemLinks.namesVersion(link) then
        table.insert(named, version)
      end
    end
  end
  list = #named > 0 and named or list
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  return list
end

-- The versions of an item a search found, as versionList's: of `matches`,
-- itemMatch's, the only one typed in full, else each that matches; every one
-- when the search was for none by name.
local function versionsFound(item, matches)
  local versions = versionList(item.names)
  local found = {}
  for _, version in ipairs(versions) do
    local match = matches and matches[version.name]
    if match == EXACT then
      return { version }, versions
    elseif match then
      table.insert(found, version)
    end
  end
  return #found > 0 and found or versions, versions
end

-- By name, an item without one last, then by item ID.
local function byName(a, b)
  if a.name ~= b.name then
    if a.name == nil or b.name == nil then
      return b.name == nil
    end
    return a.name < b.name
  end
  return a.itemID < b.itemID
end

-- Searched for: the better match first, then the item more sessions
-- looted, then the one held more of.
local function byMatch(a, b)
  if a.match ~= b.match then
    return a.match < b.match
  elseif a.sessions ~= b.sessions then
    return a.sessions > b.sessions
  elseif a.held ~= b.held then
    return a.held > b.held
  end
  return byName(a, b)
end

-- With nothing searched for: what the current session looted first, then
-- what the one set aside did, then the items looted last, then the rest by
-- name.
local function byLatest(a, b)
  if a.current ~= b.current then
    return a.current == true
  elseif a.aside ~= b.aside then
    return a.aside == true
  elseif (a.lastAt or 0) ~= (b.lastAt or 0) then
    return (a.lastAt or 0) > (b.lastAt or 0)
  end
  return byName(a, b)
end

-- The items whose name contains `text`, whatever its case and the white
-- space around it, or whose item ID it is; every item when it is empty.
-- At most `limit`. Returns { rows, more, items, unnamed }: rows the best
-- first (byMatch, byLatest), { itemID, name (nil while unknown), link (nil
-- when only the ID is known), versions, isVersion, sessions, held, lastAt,
-- current, aside, sales, watched, rules } each: one for an item, whatever
-- versions it has. versions lists those found, { name, link } each, by name;
-- when only one of several is, isVersion is true and name and link are its
-- own. The counts are of every version. more is how many matches were left
-- out; items how
-- many the index knows; unnamed the item IDs whose name is still unknown,
-- which only their ID finds.
function ItemIndex:search(text, limit)
  local query = ns.Letters.lower((text or ""):match("^%s*(.-)%s*$"))
  local found, unnamed = {}, {}
  local merged = mergedItems(self)
  for _, item in ipairs(merged) do
    local name = nameToShow(self, item)
    if not name then
      table.insert(unnamed, item.itemID)
    end
    local match, matches = WITHIN, nil
    if query ~= "" then
      match, matches = itemMatch(item, query)
    end
    if match then
      local versions, all = versionsFound(item, matches)
      local only = #versions == 1 and #all > 1 and versions[1] or nil
      table.insert(found, {
        itemID = item.itemID, name = only and only.name or name, link = only and only.link or item.link,
        versions = versions, isVersion = only and true or nil, sessions = item.sessions, held = item.held,
        lastAt = item.lastAt, current = item.current, aside = item.aside, sales = item.sales,
        watched = item.watched, rules = item.rules, match = match,
      })
    end
  end
  table.sort(found, query == "" and byLatest or byMatch)
  table.sort(unnamed)
  local rows = {}
  for index = 1, math.min(limit or #found, #found) do
    rows[index] = found[index]
    rows[index].match = nil
  end
  return { rows = rows, more = #found - #rows, items = #merged, unnamed = unnamed }
end

local MIN_PART = 3

-- The one row among `rows`, a search's or any { itemID, name }, that the
-- player means by `name`: the one of that name, in any capitals, else the
-- only one there is, if MIN_PART characters were typed. Nil and a reason when
-- none is, or several could be.
-- `more`, optional: how many rows were left out.
function ItemIndex.meant(rows, name, more)
  local wanted, named = ns.Letters.lower(name), {}
  for _, row in ipairs(rows) do
    if row.name and ns.Letters.lower(row.name) == wanted then
      return row
    end
    table.insert(named, row.name or ("item %d"):format(row.itemID))
  end
  local count = #rows + (more or 0)
  if count == 1 and #wanted >= MIN_PART then
    return rows[1]
  elseif count <= 1 then
    return nil, ("No item Kezan knows is called %s. Shift-click one, or give its item ID."):format(name)
  end
  local shown = table.concat(named, ", ", 1, math.min(3, #named))
  return nil, ("%d items could be meant, such as %s. Give the whole name, or shift-click one."):format(count, shown)
end

-- The stored sessions that looted the item, oldest first; empty when none
-- did. The history's own tables: a caller only reads them.
function ItemIndex:sessionsOf(itemID)
  local entry = self.items[itemID]
  return entry and entry.sessions or {}
end

-- Every version of the item the history and the others know, and that
-- `more`, a list of { link } each, adds, as a list of { name, link } by
-- name: the link the history saw last under a name before any other.
function ItemIndex:versionsOf(itemID, more)
  local names = {}
  local entry = self.items[itemID]
  for name, link in pairs(entry and entry.names or {}) do
    names[name] = link
  end
  for _, kind in ipairs(ItemIndex.KINDS) do
    for _, other in ipairs(self.others[kind] or {}) do
      if other.itemID == itemID then
        addName(names, other)
      end
    end
  end
  for _, other in ipairs(more or {}) do
    addName(names, other)
  end
  return versionList(names)
end

ns.ItemIndex = ItemIndex
