-- Session core (ADR 0003): the farm list, what the current session kills and
-- gathers beside what the player's whole history says of it, for the GPH
-- frame's Live layout. Worked out when read and never saved. Internal to the
-- session core; only the tracker calls it.

local _, ns = ...

local FarmList = {}

-- The fewest kills, or nodes opened, over the history for a mob or a kind
-- of node to be ranked: the worth of fewer is luck.
FarmList.MIN_RANKED = 10

-- The rows of `stopped` and `unstopped` as one per mob or node: { [id
-- field], [count field], value, sureCount, sureValue, [worth field] }, its
-- worth the value over the count, whole copper as each gives it, of the
-- sessions with no price to check (Core/PriceDoubt.lua) or, with none, of all.
local function added(stopped, unstopped, fields)
  local rows, byID = {}, {}
  for _, list in ipairs({ stopped, unstopped }) do
    for _, each in ipairs(list) do
      local id = each[fields.id]
      local row = byID[id]
      if not row then
        row = { [fields.id] = id, [fields.allCount] = 0, value = 0, sureCount = 0, sureValue = 0 }
        byID[id] = row
        table.insert(rows, row)
      end
      row[fields.allCount] = row[fields.allCount] + each[fields.allCount]
      row.value = row.value + each.value
      row.sureCount = row.sureCount + each.sure[fields.allCount]
      row.sureValue = row.sureValue + each.sure.value
    end
  end
  for _, row in ipairs(rows) do
    row[fields.worth] = row.sureCount > 0 and math.floor(row.sureValue / row.sureCount)
      or math.floor(row.value / row[fields.allCount])
  end
  return rows, byID
end

-- The place of each row of `rows` whose worth rests on MIN_RANKED or more, by it, the
-- highest first, equal ones sharing a place: { [id] = place }, and how many
-- are ranked.
local function placesOf(rows, fields)
  local ranked, worth, idField = {}, fields.worth, fields.id
  for _, row in ipairs(rows) do
    if row.sureCount >= FarmList.MIN_RANKED then
      table.insert(ranked, row)
    end
  end
  table.sort(ranked, function(a, b)
    return a[worth] > b[worth]
  end)
  local places = {}
  for index, row in ipairs(ranked) do
    local above = ranked[index - 1]
    places[row[idField]] = above and above[worth] == row[worth] and places[above[idField]] or index
  end
  return places, #ranked
end

-- The watched items that wait on the mob with this NPC ID, the first watched
-- first: { itemID, link, kills }, kills since each last dropped.
local function waitingOn(watched, npcID)
  local list = {}
  for itemID, watch in pairs(watched or {}) do
    if watch.sources and watch.sources.mobs and watch.sources.mobs[npcID] then
      table.insert(list, { itemID = itemID, link = watch.link, kills = watch.killsSince or 0,
        addedAt = watch.addedAt or 0 })
    end
  end
  table.sort(list, function(a, b)
    if a.addedAt ~= b.addedAt then
      return a.addedAt < b.addedAt
    end
    return a.itemID < b.itemID
  end)
  return list
end

-- The fields of each kind's rows: its ID, its count in a session's list and
-- over the history, and its worth in both.
local KINDS = {
  mob = { id = "npcID", count = "kills", allCount = "kills", worth = "valuePerKill" },
  node = { id = "objectID", count = "count", allCount = "opened", worth = "valuePerNode" },
}

-- Whether the price of anything in a list of drops needs a check.
local function hasDoubt(drops)
  for _, drop in ipairs(drops) do
    if drop.doubt then
      return true
    end
  end
  return false
end

-- Adds to `list` the rows of one kind: those of the session, `own`, with
-- what the stopped sessions' and the unstopped ones' rows say of each.
-- isDoubtful: whether the session rests on prices to check.
local function addKind(list, kind, own, stopped, unstopped, watched, isDoubtful)
  local fields = KINDS[kind]
  local all, byID = added(stopped, unstopped, fields)
  local places, ranked = placesOf(all, fields)
  local rows = {}
  for _, each in ipairs(own) do
    local id = each[fields.id]
    local total = byID[id]
    if total then
      table.insert(rows, {
        kind = kind, id = id, topLink = each.topLink,
        count = each[fields.count], worth = each[fields.worth], isWorthToCheck = isDoubtful and hasDoubt(each.drops),
        allCount = total[fields.allCount], allWorth = total[fields.worth], isToCheck = total.sureCount == 0,
        place = places[id], ranked = ranked, best = each.drops[1],
        waiting = kind == "mob" and waitingOn(watched, id) or {},
      })
    end
  end
  table.sort(rows, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.id < b.id
  end)
  for _, row in ipairs(rows) do
    table.insert(list, row)
  end
end

-- The farm list of a session: each mob it killed, most kills first, then
-- each kind of node it opened, most opened first: { kind = "mob" | "node",
-- id (the NPC or object ID), topLink (a node's, for its name), count and
-- worth (kills and value per kill in this session, or nodes and value per
-- node), isWorthToCheck (the session is doubtful, and that worth counts a
-- price to check), allCount and allWorth (the same over the history and this session,
-- allWorth without the sessions with a price to check unless there are no
-- others: isToCheck then),
-- place and ranked (its place by allWorth of how many; place nil when that
-- rests on fewer than MIN_RANKED), best (the item worth most of what it gave this session, {
-- link, quantity, value, doubt }, nil when it gave none), waiting (the watched
-- items that wait on it, { itemID, link, kills }) }.
-- stopped and unstopped: what the history and the sessions that have not
-- stopped, this one among them, say of every mob and node, of every
-- character: { mobs, nodes }, a list of { npcID, kills, value, sure } and one
-- of { objectID, opened, value, sure }, sure the count and value again without
-- the sessions with a price to check; watched: KezanDB.watched.
function FarmList.rows(session, stopped, unstopped, watched)
  local list = {}
  local isDoubtful = ns.PriceDoubt.isInDoubt(session)
  addKind(list, "mob", ns.Kills.mobList(session), stopped.mobs, unstopped.mobs, watched, isDoubtful)
  addKind(list, "node", ns.Kills.nodeList(session), stopped.nodes, unstopped.nodes, watched, isDoubtful)
  return list
end

ns.FarmList = FarmList
