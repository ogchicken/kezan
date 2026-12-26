-- Session core (ADR 0003): which stopped sessions know an item, by item ID,
-- and by which links. Everything asked of the history about one item starts
-- here: the sessions that looted it (Tracker:sessionsThatLooted), its values
-- at stop (Core/PriceHistory.lua), its AH values before now
-- (Core/PriceDoubt.lua) and its names (Core/ItemIndex.lua). Read, never saved.
-- Internal to the session core; the tracker keeps it between reads
-- (Core/HistoryIndex.lua).
--
-- It holds only what never changes in a stopped session: that it looted an
-- item, how many and by which links. What does change there, as an item's
-- value by a re-price or the zone by a correction, is read from the session
-- itself whenever it is asked for. So an edited session leaves the index as
-- it is, and a deleted one is taken out of the lists of its own items alone.
--
-- The index is { byItem, changes }: changes counts what was added or taken
-- out, for whoever keeps something worked out of it. byItem[itemID] is, in
-- lists beside each other as a long history has tens of thousands of them:
-- - count: how many sessions know the item;
-- - sessions: those, stored ones, in the history's order;
-- - quantities: how many each looted, 0 for one that only used or opened it;
-- - links: the item's link in each, or a list of them where it has several:
--   those looted, then those only used or opened, the one seen last at the end;
-- - summary: what Core/ItemIndex.lua made of these, until they change;
-- - earlier: the item's latest AH values, as Core/PriceDoubt.lua found them. The
--   one thing kept here that an edit can change: LootIndex.revalued.

local _, ns = ...

local LootIndex = {}

function LootIndex.new()
  return { byItem = {}, changes = 0 }
end

-- Calls add(link) for each item a session, stopped or not, knows of without
-- having looted it: its consumables used and the items it opened, as a clam.
function LootIndex.eachOtherLink(session, add)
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

-- Puts `link` at the end of an entry's links of its newest session, once.
local function addLink(entry, link)
  local links = entry.links[entry.count]
  if links == link then
    return
  elseif type(links) == "string" then
    entry.links[entry.count] = { links, link }
    return
  end
  for index, held in ipairs(links) do
    if held == link then
      table.remove(links, index)
      break
    end
  end
  table.insert(links, link)
end

local function addItem(byItem, stored, link, quantity)
  local itemID = ns.HistoryIndex.itemID(link)
  if not itemID then
    return
  end
  local entry = byItem[itemID]
  if not entry then
    entry = { count = 0, sessions = {}, quantities = {}, links = {} }
    byItem[itemID] = entry
  end
  local count = entry.count
  if entry.sessions[count] == stored then
    entry.quantities[count] = entry.quantities[count] + quantity
    addLink(entry, link)
  else
    count = count + 1
    entry.count, entry.summary = count, nil
    entry.sessions[count], entry.quantities[count], entry.links[count] = stored, quantity, link
  end
end

-- Adds a stored session, the newest so far, to the index.
function LootIndex.add(index, stored)
  local byItem = index.byItem
  for link, item in pairs(stored.items or {}) do
    addItem(byItem, stored, link, item.quantity or 0)
  end
  LootIndex.eachOtherLink(stored, function(link)
    addItem(byItem, stored, link, 0)
  end)
  index.changes = index.changes + 1
end

-- Takes the sessions of `gone`, { [stored] = true }, out of an item's lists.
-- True while one is left.
local function takeOut(entry, gone)
  local kept, count, earlier = 0, entry.count, entry.earlier
  local read = earlier and earlier.read or 0
  for place = 1, count do
    local stored = entry.sessions[place]
    if gone[stored] and earlier and place <= read then
      -- One that gave no AH value leaves the others as they are.
      earlier.read = earlier.read - 1
      if ns.PriceDoubt.valueIn(stored, entry.links[place]) then
        earlier = nil
      end
    end
    if not gone[stored] then
      kept = kept + 1
      if kept < place then
        entry.sessions[kept], entry.quantities[kept] = stored, entry.quantities[place]
        entry.links[kept] = entry.links[place]
      end
    end
  end
  for place = kept + 1, count do
    entry.sessions[place], entry.quantities[place], entry.links[place] = nil, nil, nil
  end
  entry.count, entry.summary, entry.earlier = kept, nil, earlier
  return kept > 0
end

-- Takes the sessions of `gone`, { [stored] = true }, out of the index, which
-- is then as if they had never been added. One it doesn't have is passed over.
function LootIndex.remove(index, gone)
  local theirs = {}
  local function add(link)
    theirs[ns.HistoryIndex.itemID(link) or 0] = true
  end
  for stored in pairs(gone) do
    for link in pairs(stored.items or {}) do
      add(link)
    end
    LootIndex.eachOtherLink(stored, add)
  end
  for itemID in pairs(theirs) do
    local entry = index.byItem[itemID]
    if entry and not takeOut(entry, gone) then
      index.byItem[itemID] = nil
    end
  end
  index.changes = index.changes + 1
end

-- What the item with this ID was worth in a session has changed.
function LootIndex.revalued(index, itemID)
  local entry = index.byItem[itemID]
  if entry then
    entry.earlier = nil
  end
end

-- A session's links of one item as the index has them, one or a list: how many
-- there are, and each. Asked of every session that knows an item, so nothing is
-- made for it.
function LootIndex.linkCount(links)
  return type(links) == "table" and #links or 1
end

function LootIndex.linkAt(links, place)
  return type(links) == "table" and links[place] or links
end

-- The links under which a stored session looted the item with this ID, a list.
function LootIndex.linksIn(stored, itemID)
  local links = {}
  for link in pairs(stored.items or {}) do
    if ns.HistoryIndex.itemID(link) == itemID then
      table.insert(links, link)
    end
  end
  return links
end

ns.LootIndex = LootIndex
