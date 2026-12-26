-- Session core (ADR 0003): what is worked out of the whole history and kept
-- between reads, as a long one takes a while to read and tooltips, items
-- leaving the bags and the pages that follow a farm ask again and again. Read,
-- never saved. Internal to the session core; the tracker keeps the indexes.
--
-- An index is built by adding the stored sessions one by one, in the
-- history's order. A session joins the history at its end, so one that
-- stopped since is added to what is there, by the same call as in an index
-- built afresh: the two can't differ. Whatever else became of the history,
-- such as a session deleted, or one kept only once its quest's gold was told
-- (Tracker:otherMoney), has it built again. A stored session changed in
-- its place, as by a re-price, can't be seen from here: the tracker, which does
-- that, forgets the indexes then (sessionEdited in Core/Tracker.lua).

local _, ns = ...

local HistoryIndex = {}
HistoryIndex.__index = HistoryIndex

-- An index with nothing read yet. newData() makes what it holds of an empty
-- history; add(data, stored) adds one stored session to that.
function HistoryIndex.new(newData, add)
  return setmetatable({ newData = newData, add = add }, HistoryIndex)
end

local function forget(self)
  self.data, self.count, self.last = nil, 0, nil
end

-- What the index holds of `history` (KezanDB's history), brought up to its
-- newest session or, with `count`, to its first `count` alone. The caller
-- changes nothing in it.
function HistoryIndex:read(history, count)
  count = count or #history
  local data, read = self.data, self.count
  if data and read == count and history[read] == self.last then
    return data
  elseif not data or read > count or history[read] ~= self.last then
    data, read = self.newData(), 0
  end
  -- Nothing is kept should a session raise an error halfway.
  forget(self)
  for position = read + 1, count do
    self.add(data, history[position])
  end
  self.data, self.count, self.last = data, count, history[count]
  return data
end

-- The item ID of a link a session holds, as ItemLinks.itemID gives it,
-- looked for once: every index asks it of every item of every session, and
-- most of those are the same few hundred. Only for links that sessions hold,
-- so that hardly anything is kept that isn't there already.
local itemIDs = {}

function HistoryIndex.itemID(link)
  local itemID = itemIDs[link]
  if itemID == nil then
    itemID = ns.ItemLinks.itemID(link) or false
    itemIDs[link] = itemID
  end
  return itemID or nil
end

ns.HistoryIndex = HistoryIndex
