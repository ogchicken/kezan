-- Session core (ADR 0003, ADR 0007): what became of the loot. What left the
-- player's bags other than by auction: sold to a merchant, bought back,
-- traded, mailed, destroyed, used or disenchanted, tied to the sessions
-- that looted it. Plain Lua 5.1 that reads no WoW global; Core/Departures.lua
-- tells which items really left the bags, and Game/Outcomes.lua passes them on.
--
-- An auctioned unit and a vendored one never count twice: this record and
-- the sales (Core/Sales.lua) share one tally for each session and item. The
-- sales ask unitsGone, this record asks Sales:unitsTaken, and both tie units
-- to sessions with Sales.allot, oldest session first, each up to what it
-- looted less what is accounted for already.
--
-- Its state is KezanDB.outcomes, an optional table made on first use, so it
-- needs no schema change:
-- {
--   since = <s>,                     when Kezan began to keep it
--   records = { <record>, ... },     oldest first
--   archive = { [sessionKey] = { [itemID] = { [kind] = <units>,
--     copper = <copper or nil>, about = true or nil,
--     unpriced = <units or nil> } } },
-- }
--
-- A record is one item that left, or arrows and the like used within the
-- hour:
-- {
--   kind = "vendored" | "traded" | "mailed" | "sent" | "destroyed" |
--     "used" | "disenchanted",
--   character, itemID, units,
--   copper = <copper or nil>,        what a merchant paid for all its units;
--                                     nil when unknown, or not vendored
--   about = true or nil,             that copper is worked out, not read
--   to = <character key or nil>,     mailed: which of the player's characters
--   at = <s>,
--   shares = { { session = <sessionKey>, units = <n> }, ... },
-- }
-- mailed is to one of the player's own characters, sent to anyone else;
-- used covers an opened item, such as a clam, of a session that isn't
-- running: the running session has it taken off its loot instead (ADR 0004).
-- Units in no share were bought, crafted or from before Kezan. A record
-- with no share says nothing of any session, so it isn't kept, except a
-- vendor sale for a day, since the player can buy it back.
--
-- A record is kept 90 days, then folded into its sessions' totals, the
-- archive (Outcomes:prune).

local _, ns = ...

local Outcomes = {}
Outcomes.__index = Outcomes

-- What can become of an item, in the order a session's units are given to
-- each when it holds fewer than were recorded (Outcomes:sessionFigures).
Outcomes.KINDS = { "vendored", "traded", "sent", "destroyed", "disenchanted", "used", "mailed" }

local IS_KIND = {}
for _, kind in ipairs(Outcomes.KINDS) do
  IS_KIND[kind] = true
end

-- Every part of a session's loot, in the order the units are given out.
Outcomes.PARTS = { "sold", "listed" }
for _, kind in ipairs(Outcomes.KINDS) do
  table.insert(Outcomes.PARTS, kind)
end
table.insert(Outcomes.PARTS, "held")
table.insert(Outcomes.PARTS, "unaccounted")

local SECONDS_PER_DAY = 86400
-- Records are kept this many days, then folded away.
local KEEP_DAYS = 90
-- How long, in seconds, a vendor sale can be bought back. The merchant
-- forgets it sooner, at logout.
local BUY_BACK_SECONDS = SECONDS_PER_DAY
-- Uses of one item this close together, in seconds, are one record, so
-- that a quiver of arrows isn't hundreds.
local MERGE_SECONDS = 3600
-- How long, in seconds, after an item left the tracker may still say it
-- was taken off the running session (Outcomes:takenOff).
local TAKEN_OFF_SECONDS = 60

-- ports:
-- - savedState: the table the in-game layer stores as KezanDB. The outcomes
--   keep their state in savedState.outcomes, made on first use.
-- - clock: now() in whole seconds of the wall clock.
-- - sessions(character, itemID, after): as the sales' port, but only those
--   with an id above `after` when it is given (Tracker:sessionsThatLooted).
-- - taken(itemID): units of each session's loot at the auction house or
--   sold there, of every item when itemID is nil (Sales:unitsTaken).
function Outcomes.new(ports)
  return setmetatable({ ports = ports }, Outcomes)
end

-- KezanDB.outcomes, made on first use.
function Outcomes:saved()
  local saved = self.ports.savedState.outcomes
  if not saved then
    saved = {}
    self.ports.savedState.outcomes = saved
  end
  saved.since = saved.since or self.ports.clock.now()
  saved.records = saved.records or {}
  saved.archive = saved.archive or {}
  return saved
end

local function isCount(value)
  return type(value) == "number" and value > 0 and value == math.floor(value)
end

local function isCopper(value)
  return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- Splits `copper` over `quantity` units: the part of `units` units after
-- `before` units, rounded so that the parts add up.
local function part(copper, quantity, before, units)
  return math.floor(copper * (before + units) / quantity) - math.floor(copper * before / quantity)
end

-- Adds `units`, less than none when they came back, to an index of units
-- gone.
local function count(gone, itemID, key, units)
  gone[itemID] = gone[itemID] or {}
  gone[itemID][key] = (gone[itemID][key] or 0) + units
end

-- The units gone from each session's loot, { [itemID] = { [sessionKey] =
-- <units> } }, every kind together. Counted once from the records and the
-- archive, then kept up as records are made and undone, since an item
-- leaving the bags asks for it. Not saved.
local function goneIndex(self)
  if not self.gone then
    self.gone = {}
    local saved = self.ports.savedState.outcomes or {}
    for key, items in pairs(saved.archive or {}) do
      for itemID, archived in pairs(items) do
        for _, kind in ipairs(Outcomes.KINDS) do
          count(self.gone, itemID, key, archived[kind] or 0)
        end
      end
    end
    for _, record in ipairs(saved.records or {}) do
      for _, share in ipairs(record.shares) do
        count(self.gone, record.itemID, share.session, share.units)
      end
    end
  end
  return self.gone
end

-- Units of the item gone from each session's loot, { [sessionKey] =
-- <units> }: this record's half of the tally it shares with the sales.
-- The caller changes nothing in it.
function Outcomes:unitsGone(itemID)
  return goneIndex(self)[itemID] or {}
end

-- Drops the records with no units left.
local function dropEmpty(saved)
  for index = #saved.records, 1, -1 do
    if saved.records[index].units <= 0 then
      table.remove(saved.records, index)
    end
  end
end

-- Takes up to `wanted` units off the record's share at `index`, or off its
-- units in no share when index is nil, with their part of its copper.
-- Returns how many.
local function takeUnits(self, record, index, wanted)
  local share = index and record.shares[index]
  local available = share and share.units
  if not share then
    available = record.units
    for _, each in ipairs(record.shares) do
      available = available - each.units
    end
  end
  local units = math.min(wanted, available)
  if units <= 0 then
    return 0
  end
  if share then
    count(goneIndex(self), record.itemID, share.session, -units)
    share.units = share.units - units
    if share.units == 0 then
      table.remove(record.shares, index)
    end
  end
  if record.copper then
    record.copper = record.copper - part(record.copper, record.units, 0, units)
  end
  record.units = record.units - units
  return units
end

-- Takes up to `wanted` units off a record, those in no share first, then
-- the newest session's: the reverse of how they were given out.
local function takeBack(self, record, wanted)
  local taken = takeUnits(self, record, nil, wanted)
  for index = #record.shares, 1, -1 do
    taken = taken + takeUnits(self, record, index, wanted - taken)
  end
  return taken
end

-- Units of the item mailed to another of the player's characters are here
-- again: its character posts, sells or uses more of the item than its
-- sessions have left. Takes up to `units` of them off what the session
-- mailed, newest first, and returns how many.
function Outcomes:comeBack(key, itemID, units)
  if (self:unitsGone(itemID)[key] or 0) <= 0 then
    return 0
  end
  local saved = self:saved()
  local back = 0
  for index = #saved.records, 1, -1 do
    local record = saved.records[index]
    if record.kind == "mailed" and record.itemID == itemID then
      for at = #record.shares, 1, -1 do
        if back < units and record.shares[at].session == key then
          back = back + takeUnits(self, record, at, units - back)
        end
      end
    end
  end
  dropEmpty(saved)
  local archived = saved.archive[key] and saved.archive[key][itemID]
  if archived and back < units and (archived.mailed or 0) > 0 then
    local more = math.min(units - back, archived.mailed)
    count(goneIndex(self), itemID, key, -more)
    archived.mailed = archived.mailed - more
    back = back + more
  end
  return back
end

-- The item's last record of being used by the character, when it is
-- recent enough to add to, else nil.
local function recentUse(saved, left, now)
  for index = #saved.records, 1, -1 do
    local record = saved.records[index]
    if now - record.at > MERGE_SECONDS then
      return nil
    end
    if record.kind == "used" and record.itemID == left.itemID and record.character == left.character then
      return record
    end
  end
  return nil
end

-- Adds a later use to a record: its units, and its shares by session.
local function mergeUse(record, units, shares)
  record.units = record.units + units
  for _, share in ipairs(shares) do
    local same
    for _, each in ipairs(record.shares) do
      if each.session == share.session then
        same = each
      end
    end
    if same then
      same.units = same.units + share.units
    else
      table.insert(record.shares, share)
    end
  end
end

-- An item left the bags: left = { kind, character, itemID, units, and, for
-- a vendor sale, copper (what all of them brought, nil when unknown) and
-- about (true when worked out); to, for a mail to the player's own
-- character }. Returns the record it is in, or nil when it says nothing
-- of any session and isn't kept.
function Outcomes:left(left)
  if type(left) ~= "table" or not IS_KIND[left.kind] or type(left.character) ~= "string"
    or not isCount(left.itemID) or not isCount(left.units) then
    return nil
  end
  local itemID, character = left.itemID, left.character
  local vendored = left.kind == "vendored"
  local sessions = self.ports.sessions(character, itemID) or {}
  -- Most of what is used or destroyed was never looted in a session.
  if #sessions == 0 and not vendored then
    return nil
  end
  local shares = ns.Sales.allot(sessions, character, left.units, self.ports.taken(itemID)[itemID] or {},
    self:unitsGone(itemID), function(key, units)
      return self:comeBack(key, itemID, units)
    end)
  if #shares == 0 and not vendored then
    return nil
  end
  for _, share in ipairs(shares) do
    count(goneIndex(self), itemID, share.session, share.units)
  end
  local saved, now = self:saved(), self.ports.clock.now()
  local recent = left.kind == "used" and recentUse(saved, left, now)
  if recent then
    mergeUse(recent, left.units, shares)
    self.last = { record = recent, units = left.units, at = now }
    return recent
  end
  local copper = vendored and isCopper(left.copper) and left.copper or nil
  local record = {
    kind = left.kind,
    character = character,
    itemID = itemID,
    units = left.units,
    copper = copper,
    about = copper and left.about and true or nil,
    to = left.to,
    at = now,
    shares = shares,
  }
  table.insert(saved.records, record)
  self.last = { record = record, units = left.units, at = now }
  return record
end

-- The character bought `units` of the item back from the merchant: they
-- come off its newest vendor sale of that many, else off its newest ones,
-- and are the sessions' loot again. Returns how many a sale was found for.
function Outcomes:boughtBack(character, itemID, units)
  if not isCount(units) then
    return 0
  end
  local saved, now = self:saved(), self.ports.clock.now()
  local back = 0
  local function each(fits)
    for index = #saved.records, 1, -1 do
      local record = saved.records[index]
      if back < units and record.kind == "vendored" and record.character == character
        and record.itemID == itemID and now - record.at <= BUY_BACK_SECONDS and fits(record) then
        back = back + takeBack(self, record, units - back)
      end
    end
  end
  each(function(record) return record.units == units end)
  each(function() return true end)
  dropEmpty(saved)
  return back
end

-- The tracker took one unit of an opened or disenchanted item off the
-- running session's loot (ADR 0004) after the item was recorded here: the
-- record gives it back, so that the unit isn't gone twice. True when it was
-- the last item to leave, within the last minute.
function Outcomes:takenOff(character, itemID)
  local last = self.last
  local record = last and last.record
  if not record or last.units < 1 or self.ports.clock.now() - last.at > TAKEN_OFF_SECONDS
    or record.itemID ~= itemID or record.character ~= character
    or (record.kind ~= "used" and record.kind ~= "disenchanted") then
    return false
  end
  last.units = last.units - 1
  takeBack(self, record, 1)
  dropEmpty(self:saved())
  return true
end

-- Folds a record's shares into the archive before it is pruned.
local function archive(saved, record)
  local before = 0
  for _, share in ipairs(record.shares) do
    local items = saved.archive[share.session] or {}
    saved.archive[share.session] = items
    local archived = items[record.itemID] or {}
    items[record.itemID] = archived
    archived[record.kind] = (archived[record.kind] or 0) + share.units
    if record.copper then
      archived.copper = (archived.copper or 0) + part(record.copper, record.units, before, share.units)
      archived.about = archived.about or record.about
    elseif record.kind == "vendored" then
      archived.unpriced = (archived.unpriced or 0) + share.units
    end
    before = before + share.units
  end
end

-- Prunes what is older than 90 days: such records are folded into the
-- archive, so that a session's figures keep them. Vendor sales of no
-- session's loot go once they can't be bought back. Returns how many
-- records were pruned.
function Outcomes:prune()
  local saved, now = self:saved(), self.ports.clock.now()
  local kept, pruned = {}, 0
  for _, record in ipairs(saved.records) do
    local age = now - record.at
    if age > KEEP_DAYS * SECONDS_PER_DAY then
      archive(saved, record)
      pruned = pruned + 1
    elseif #record.shares == 0 and age > BUY_BACK_SECONDS then
      pruned = pruned + 1
    else
      table.insert(kept, record)
    end
  end
  saved.records = kept
  return pruned
end

-- What was recorded of one session, by item ID: { [itemID] = { [kind] =
-- <units>, copper, about, unpriced } }, as the archive keeps it.
local function recordedOf(saved, key)
  local byItem = {}
  for itemID, archived in pairs(saved.archive[key] or {}) do
    byItem[itemID] = {}
    for field, value in pairs(archived) do
      byItem[itemID][field] = value
    end
  end
  for _, record in ipairs(saved.records) do
    local before = 0
    for _, share in ipairs(record.shares) do
      if share.session == key then
        local entry = byItem[record.itemID] or {}
        byItem[record.itemID] = entry
        entry[record.kind] = (entry[record.kind] or 0) + share.units
        if record.copper then
          entry.copper = (entry.copper or 0) + part(record.copper, record.units, before, share.units)
          entry.about = entry.about or record.about
        elseif record.kind == "vendored" then
          entry.unpriced = (entry.unpriced or 0) + share.units
        end
      end
      before = before + share.units
    end
  end
  return byItem
end

-- A session detail's items by item ID, in their order, one entry however
-- many links: { itemID, link, looted, value } each.
local function lootOf(items)
  local list, byID = {}, {}
  for _, item in ipairs(items or {}) do
    local itemID = item.link and ns.ItemLinks.itemID(item.link)
    if itemID and (item.quantity or 0) > 0 then
      local entry = byID[itemID]
      if not entry then
        entry = { itemID = itemID, link = item.link, looted = 0, value = 0 }
        byID[itemID] = entry
        table.insert(list, entry)
      end
      entry.looted = entry.looted + item.quantity
      entry.value = entry.value + item.quantity * (item.itemValue or 0)
    end
  end
  return list
end

-- How many of the units the character holds are this session's, up to
-- `left`: the oldest loot leaves first, so what is held is the newest
-- sessions'. The current one isn't always the newest: it may have been set
-- aside while another ran (Core/SetAside.lua). taken(): the units taken, of
-- every item, asked for only when a newer session looted this one.
local function heldOf(self, input, itemID, left, taken)
  local held = input.held and input.held.items[itemID] or 0
  if held == 0 or left == 0 then
    return 0
  end
  local newer = self.ports.sessions(input.character, itemID, ns.StoredSession.id(input)) or {}
  if #newer == 0 then
    return math.min(left, held)
  end
  local takenOfItem, gone = taken()[itemID] or {}, self:unitsGone(itemID)
  for _, session in ipairs(newer) do
    local key = ns.Sales.sessionKey(input.character, ns.StoredSession.id(session))
    held = held - math.max(0, session.quantity - (takenOfItem[key] or 0) - (gone[key] or 0))
  end
  return math.max(0, math.min(left, held))
end

-- What became of one session's loot, worked out when asked. input = {
-- character, id, which name the session, items (its detail's),
-- sales (Sales:sessionFigures, or nil), held (NetWorth:held, or nil when
-- the character's bags were never seen) }. Returns nil when it looted
-- nothing, else {
--   looted = <units>,
--   parts = { [part] = <units> },   each of Outcomes.PARTS, 0 or more,
--                                     which add up to looted
--   soldCopper,                     what its units sold at auction brought
--   vendoredCopper, vendoredAbout,  what a merchant paid for its units, and
--   vendoredUnpriced,               whether some of that is worked out, and
--                                     how many units' coin isn't known
--   destroyedValue,                 the units destroyed at the session's
--                                     own item values
--   items = { { itemID, link, looted, parts, soldCopper, vendoredCopper,
--     vendoredAbout, destroyedValue }, ... },
--   inAccountBank = <units>,        how many of the unaccounted ones the
--                                     account bank may hold: it is every
--                                     character's, so none counts them held
--   known = <true when anything of it was sold, listed or left the bags>,
--   bagsAt, bankAt = <s or nil>,    when the bags and the bank were seen
--   since = <s>,                    when Kezan began to follow loot
-- }
-- An item's parts never add up to more than the session looted, even when
-- it holds fewer than were recorded, as when an item was opened later: the
-- parts are given their units in the order of Outcomes.PARTS. It changes
-- none of the session's figures.
function Outcomes:sessionFigures(input)
  local loot = lootOf(input.items)
  if #loot == 0 then
    return nil
  end
  local saved = self:saved()
  local recorded = recordedOf(saved, ns.Sales.sessionKey(input.character, ns.StoredSession.id(input)))
  local takenOfAll
  local function taken()
    takenOfAll = takenOfAll or self.ports.taken()
    return takenOfAll
  end
  local figures = {
    looted = 0, parts = {}, items = {}, soldCopper = 0, vendoredCopper = 0, vendoredUnpriced = 0,
    destroyedValue = 0, inAccountBank = 0, since = saved.since,
    bagsAt = input.held and input.held.bagsAt, bankAt = input.held and input.held.bankAt,
  }
  for _, name in ipairs(Outcomes.PARTS) do
    figures.parts[name] = 0
  end
  for _, item in ipairs(loot) do
    local sales = input.sales and input.sales.items[item.itemID] or {}
    local entry = recorded[item.itemID] or {}
    local parts, left = {}, item.looted
    local function give(name, units)
      parts[name] = math.max(0, math.min(left, units or 0))
      left = left - parts[name]
    end
    give("sold", sales.sold)
    give("listed", sales.open)
    for _, kind in ipairs(Outcomes.KINDS) do
      give(kind, entry[kind])
    end
    figures.known = figures.known or left < item.looted or nil
    -- Units lost track of whose posting is still kept count as taken for the
    -- other sessions (Sales:unitsTaken), so this one doesn't hold them either.
    give("held", heldOf(self, input, item.itemID, math.max(0, left - (sales.lostKept or 0)), taken))
    give("unaccounted", left)
    local shared = input.held and input.held.accountBank and input.held.accountBank[item.itemID] or 0
    figures.inAccountBank = figures.inAccountBank + math.min(parts.unaccounted, shared)

    local soldCopper = parts.sold > 0 and part(sales.received or 0, sales.sold, 0, parts.sold) or 0
    local vendoredCopper, unpriced = 0, 0
    if parts.vendored > 0 then
      vendoredCopper = part(entry.copper or 0, entry.vendored, 0, parts.vendored)
      unpriced = math.min(parts.vendored, entry.unpriced or 0)
    end
    local destroyedValue = part(item.value, item.looted, 0, parts.destroyed)
    table.insert(figures.items, {
      itemID = item.itemID, link = item.link, looted = item.looted, parts = parts, soldCopper = soldCopper,
      vendoredCopper = vendoredCopper, vendoredAbout = parts.vendored > 0 and entry.about or nil,
      vendoredUnpriced = unpriced, destroyedValue = destroyedValue,
    })
    figures.looted = figures.looted + item.looted
    for name, units in pairs(parts) do
      figures.parts[name] = figures.parts[name] + units
    end
    figures.soldCopper = figures.soldCopper + soldCopper
    figures.vendoredCopper = figures.vendoredCopper + vendoredCopper
    figures.vendoredAbout = figures.vendoredAbout or (parts.vendored > 0 and entry.about) or nil
    figures.vendoredUnpriced = figures.vendoredUnpriced + unpriced
    figures.destroyedValue = figures.destroyedValue + destroyedValue
  end
  return figures
end

-- How each part reads in the copied text.
local LINE_LABELS = {
  sold = "sold at auction", listed = "listed or ended", vendored = "vendored", traded = "traded", sent = "sent away",
  destroyed = "destroyed", disenchanted = "disenchanted", used = "used", mailed = "mailed to own characters",
  held = "still held", unaccounted = "unaccounted",
}

-- One line for the session's copied text, "Of 214 looted: 120 sold at
-- auction (12g), 40 vendored (1g 2s), 54 still held", or nil when nothing
-- is known to have left. money(copper) gives an amount as text.
function Outcomes.line(figures, money)
  if not figures or not figures.known then
    return nil
  end
  local copper = {
    sold = figures.soldCopper, vendored = figures.vendoredCopper, destroyed = figures.destroyedValue,
  }
  local words = {}
  for _, name in ipairs(Outcomes.PARTS) do
    local units = figures.parts[name]
    if units > 0 then
      local text = ("%d %s"):format(units, LINE_LABELS[name])
      if (copper[name] or 0) > 0 then
        local about = name == "destroyed" or (name == "vendored" and figures.vendoredAbout)
        text = ("%s (%s%s)"):format(text, about and "about " or "", money(copper[name]))
      end
      table.insert(words, text)
    end
  end
  return ("Of %d looted: %s"):format(figures.looted, table.concat(words, ", "))
end

-- How many parts the summary names before it counts the rest.
local SUMMARY_PARTS = 3

-- The same in short for the session's detail, whose tab has it all: "Of 214
-- looted: 120 sold at auction, 40 vendored, 3 destroyed, 51 more". The parts
-- with most units, and what was destroyed always; nil when nothing is
-- known to have left.
function Outcomes.summary(figures)
  if not figures or not figures.known then
    return nil
  end
  local names, places = {}, {}
  for place, name in ipairs(Outcomes.PARTS) do
    if figures.parts[name] > 0 then
      table.insert(names, name)
      places[name] = place
    end
  end
  table.sort(names, function(a, b)
    if figures.parts[a] ~= figures.parts[b] then
      return figures.parts[a] > figures.parts[b]
    end
    return places[a] < places[b]
  end)
  local destroyed = figures.parts.destroyed > 0
  local words, left = {}, figures.looted
  for index, name in ipairs(names) do
    local isLast = index == #names and index == SUMMARY_PARTS + 1
    local room = SUMMARY_PARTS - (destroyed and 1 or 0)
    if isLast or name == "destroyed" or #words < room then
      table.insert(words, ("%d %s"):format(figures.parts[name], LINE_LABELS[name]))
      left = left - figures.parts[name]
      -- It has its place now.
      destroyed = destroyed and name ~= "destroyed"
    end
  end
  if left > 0 then
    table.insert(words, ("%d more"):format(left))
  end
  return ("Of %d looted: %s"):format(figures.looted, table.concat(words, ", "))
end

ns.Outcomes = Outcomes
