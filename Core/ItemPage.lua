-- Session core (ADR 0003): one item opened from the Items section or from
-- a row that shows it: what the other views know of it, together. Worked
-- out when it is read, never saved, and by the same code as those views,
-- so that the page never says anything they don't. Internal to the
-- session core: the tracker puts its own part together
-- (Tracker:itemPage), and the section adds what the net worth report and
-- the sales know (ItemPage.held, ItemPage.sold).
--
-- An item is one item ID. Only its value now is given for each version,
-- as "of the Owl" and "of the Bear" have prices of their own; the rest
-- adds its versions up, as the drop tables, the values at stop and net
-- worth do. The sales have a row for each name it was posted under.

local _, ns = ...

local ItemPage = {}

-- The sessions of `stored` (ItemIndex:sessionsOf) and `current` ({
-- [character] = session }, KezanDB.currentSessions) that looted the item:
-- { rows, total, units }. rows lists the newest `limit`, { key, id,
-- character, startZone, startedAt, quantity, unitValue, current } each: id
-- the session's (StoredSession.id), quantity the
-- units the session holds, unitValue its value per unit at stop
-- (PriceHistory.unitValue; nil when unknown), isToCheck true when that is
-- one to check (PriceHistory.isToCheck), and current true, with no
-- key or unitValue, for a session still going, first; aside is true too
-- for one of `setAside`, optional and kept as `current` is
-- (Core/SetAside.lua), after its character's current one. total is how many
-- sessions there are, units what they all hold.
function ItemPage.sessions(stored, current, itemID, limit, setAside)
  local rows, total, units = {}, 0, 0
  local function add(sessions, isAside)
    for character, session in pairs(sessions or {}) do
      local quantity = ns.Items.quantity(session.items, itemID)
      if quantity > 0 then
        total, units = total + 1, units + quantity
        table.insert(rows, {
          id = ns.StoredSession.id(session), character = character, startZone = session.startZone,
          startedAt = session.startedAt, quantity = quantity, current = true, aside = isAside,
        })
      end
    end
  end
  add(current)
  add(setAside, true)
  table.sort(rows, function(a, b)
    if a.character ~= b.character then
      return a.character < b.character
    end
    return not a.aside and b.aside == true
  end)
  for index = #stored, 1, -1 do
    local session = stored[index]
    local quantity = ns.Items.quantity(session.items, itemID)
    total, units = total + 1, units + quantity
    if #rows < limit then
      table.insert(rows, {
        key = ns.StoredSession.key(session), id = ns.StoredSession.id(session), character = session.character,
        startZone = session.startZone, startedAt = session.startedAt, quantity = quantity,
        unitValue = ns.PriceHistory.unitValue(session, itemID),
        isToCheck = ns.PriceHistory.isToCheck(session, itemID) or nil,
      })
    end
  end
  return { rows = rows, total = total, units = units }
end

-- The units of the item with this ID in { [link] = <units> }.
local function unitsOf(items, itemID)
  local units = 0
  for link, quantity in pairs(items or {}) do
    if ns.HistoryIndex.itemID(link) == itemID then
      units = units + quantity
    end
  end
  return units
end

-- Adds to `elsewhere` the units of the item that a session (as
-- Kills.withCurrent gives it) holds and that no mob's or node's drops account
-- for.
local function addElsewhere(elsewhere, session, itemID)
  local held = ns.Items.quantity(session.items, itemID)
  if held <= 0 then
    return
  end
  local credited = 0
  for _, tallies in ipairs({ session.mobs or {}, session.objects or {} }) do
    for _, tally in pairs(tallies) do
      credited = credited + unitsOf(tally.items, itemID)
    end
  end
  elsewhere.units = elsewhere.units + math.max(0, held - credited)
  for _, kind in ipairs({ "fishing", "pickpocket" }) do
    local source = session.sources and session.sources[kind]
    elsewhere[kind] = elsewhere[kind] + unitsOf(source and source.items, itemID)
  end
end

-- What sessions say of where one item came from, with none added yet: {
-- drops, elsewhere }. The tracker keeps the history's of the item shown
-- between reads (Core/HistoryIndex.lua).
function ItemPage.newOrigins()
  return { drops = ns.DropTables.newItemTotals(), elsewhere = { units = 0, fishing = 0, pickpocket = 0 } }
end

-- Adds a session, as Kills.withCurrent gives it, to the origins of the item
-- with this ID.
function ItemPage.addOrigins(origins, session, itemID)
  ns.DropTables.addItem(origins.drops, session, itemID)
  addElsewhere(origins.elsewhere, session, itemID)
end

-- Where the item came from by its origins, which stay as they are, and by
-- `sessions`: what gave it (DropTables.ofItem), and the units those sessions
-- hold that no mob's or node's drops account for, { units, fishing,
-- pickpocket }, those the income sources tell apart named. The rest are
-- won rolls, opened items' contents, corpses someone else killed, and
-- loot from before kills were counted.
function ItemPage.origins(origins, sessions, itemID)
  local kept = origins.elsewhere
  local elsewhere = { units = kept.units, fishing = kept.fishing, pickpocket = kept.pickpocket }
  for _, session in ipairs(sessions) do
    addElsewhere(elsewhere, session, itemID)
  end
  return ns.DropTables.ofItem(origins.drops, sessions, itemID), elsewhere
end

-- Who holds the item: { rows, accountBank, count, value }. report: the net
-- worth report (NetWorth:report), whose counts and values these are, so a
-- character left out of net worth is left out here; accountBank: the
-- account bank as KezanDB.inventory keeps it, or nil; itemValue: the value
-- port of the report. rows lists { character, class, count, value,
-- places } each, most units first, places { group, count, seenAt,
-- fromSyndicator } in the order of NetWorth.GROUPS; accountBank is {
-- count, value, seenAt }, nil when it holds none; count and value are all
-- of them. doubt on a row or the bank: true when its price should be checked,
-- as NetWorth.valueHolding's.
function ItemPage.held(report, accountBank, itemID, itemValue)
  local held = { rows = {}, count = 0, value = 0 }
  for _, entry in ipairs(report and report.characters or {}) do
    local row = { character = entry.character, class = entry.class, count = 0, value = 0, places = {} }
    for _, group in ipairs(ns.NetWorth.GROUPS) do
      local count = 0
      for _, item in ipairs(entry.items) do
        if item.itemID == itemID and item.group == group then
          count = count + item.count
          row.value = row.value + item.value
          row.doubt = row.doubt or item.doubt
        end
      end
      if count > 0 then
        row.count = row.count + count
        table.insert(row.places, {
          group = group, count = count, seenAt = entry.groups[group].seenAt,
          fromSyndicator = entry.groups[group].fromSyndicator,
        })
      end
    end
    if row.count > 0 then
      held.count, held.value = held.count + row.count, held.value + row.value
      table.insert(held.rows, row)
    end
  end
  table.sort(held.rows, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.character < b.character
  end)
  local inBank = accountBank and accountBank.items and accountBank.items[itemID]
  if inBank then
    local valued = ns.NetWorth.valueHolding({
      items = { [itemID] = inBank }, bound = { [itemID] = accountBank.bound and accountBank.bound[itemID] },
    }, itemValue)
    held.accountBank = {
      count = inBank, value = valued.value, seenAt = accountBank.seenAt, doubt = valued.items[1].doubt,
    }
    held.count, held.value = held.count + inBank, held.value + valued.value
  end
  return held
end

-- The item's rows of the sales' totals by item ID (Sales:itemTotalsByID),
-- most received first: one for each name it was posted under, and one, with
-- itemIDs, for what is known by a name alone that another item has too.
function ItemPage.sold(totals, itemID)
  local rows = {}
  for _, row in ipairs(totals) do
    if row.itemID == itemID or (row.itemIDs and row.itemIDs[itemID]) then
      table.insert(rows, row)
    end
  end
  return rows
end

ns.ItemPage = ItemPage
