-- Session core (ADR 0003, ADR 0007): the takes of auction house mail that wait
-- for their proof. Asking the client for a mail's money or items is only a
-- request: it can fail, and it can be made twice before the server answers.
-- Plain Lua 5.1 that reads no WoW global and saves nothing: Game/Sales.lua sees
-- the takes, and Core/Sales.lua records what this says is taken.
--
-- Two things prove a take, whichever comes first:
-- - its money, for a sale: a rise in the character's money of as much as it, or
--   as several waiting takes together, since mails taken in quick succession,
--   as with Open All, can have their money come as one;
-- - the inbox: fewer mails like it are there than when the take was asked. A
--   mail whose money is gone is not like it any more. This proves a sale whose
--   money can't be told apart, and is the one proof of an auction that came
--   back.
-- A take is counted with the first and waits for the other, so that the other
-- counts nothing: not for it, nor for a mail that says the same. A take that
-- failed needs no telling: its mail stays, and the next take of it is proven
-- once.
--
-- A mail has no ID. Those with one signature are told apart by their number
-- alone: `inInbox` is how many there were at the take, its own included. When
-- one of them has gone, every other take asked while it was there counts from
-- one fewer. Which of the takes it was, the units that the mails still hold can
-- say (lootsByMails); else it is taken to be the last asked for.

local _, ns = ...

local Takes = {}
Takes.__index = Takes

local SOLD = "sold"
-- How long, in seconds, a take waits for its proof, and for the second one,
-- from when it was asked or another was last proven: the server answers a
-- burst one after the other.
local WINDOW = 30
-- How many ways to add takes up to a rise are tried at most.
local MOST_SUMS = 2000
-- Among how many loots at most whole ones are looked for (wholeLoots), and
-- those the mails left tell (lootsByMails).
local MOST_LOOTS = 10

-- The money a sale's mail holds: the header's, or else the sale price and
-- the deposit back, less the AH cut.
local function moneyOf(take)
  local mail = take.mail
  if type(mail.money) == "number" and mail.money > 0 then
    return mail.money
  end
  return (mail.bid or 0) + (mail.deposit or 0) - (mail.consignment or 0)
end

-- ended(take, isTaken): called once for each take that waits no more, isTaken
-- whether its mail was taken.
function Takes.new(ended)
  return setmetatable({ list = {}, ended = ended, provenAt = 0, asked = 0, rest = 0, counts = {} }, Takes)
end

local function byNumber(a, b)
  return a.number < b.number
end

local function drop(self, index, isTaken)
  self.ended(table.remove(self.list, index), isTaken)
end

-- Lets go of the takes whose time is up.
function Takes:lapse(now)
  for index = #self.list, 1, -1 do
    local take = self.list[index]
    if now - math.max(take.at, self.provenAt) > WINDOW then
      drop(self, index, take.isPaid or take.isGone or false)
    end
  end
  if not self.list[1] then
    self.rest, self.counts = 0, {}
  end
end

-- How many mails of each signature the character's inbox held last, of those
-- that takes wait for.
function Takes:lastCounts(character)
  self.counts[character] = self.counts[character] or {}
  return self.counts[character]
end

-- The player asked to take a mail, as Sales:mailTaken takes it. Returns the
-- take, or nil when it is the same as one that waits.
function Takes:ask(character, mail, now)
  self:lapse(now)
  for _, take in ipairs(self.list) do
    if mail.take ~= nil and take.mail.take == mail.take and take.character == character then
      return nil
    end
  end
  self.asked = self.asked + 1
  if mail.signature and mail.inInbox then
    self:lastCounts(character)[mail.signature] = mail.inInbox
  end
  local take = { character = character, mail = mail, at = now, number = self.asked, inInbox = mail.inInbox }
  table.insert(self.list, take)
  return take
end

-- The takes that wait, oldest first.
function Takes:waiting()
  return self.list
end

-- The first run of takes, one after the other, that adds up to `copper`; isOne:
-- of one take.
local function runOf(takes, copper, isOne)
  for first = 1, #takes do
    local sum = 0
    for last = first, isOne and first or #takes do
      sum = sum + moneyOf(takes[last])
      if sum == copper then
        return { unpack(takes, first, last) }
      elseif sum > copper then
        break
      end
    end
  end
  return nil
end

-- The takes that add up to `copper`, some between them left out, when only one
-- choice of amounts does; the oldest of those of one amount. Nil when several
-- do, or it takes too long to tell: the inbox will say.
local function onlySum(takes, copper)
  local amounts, byAmount, room = {}, {}, {}
  for _, take in ipairs(takes) do
    local amount = moneyOf(take)
    if not byAmount[amount] then
      byAmount[amount] = {}
      table.insert(amounts, amount)
    end
    table.insert(byAmount[amount], take)
  end
  table.sort(amounts, function(a, b) return a > b end)
  room[#amounts + 1] = 0
  for index = #amounts, 1, -1 do
    room[index] = room[index + 1] + amounts[index] * #byAmount[amounts[index]]
  end
  local tried, found, isOne, counts = 0, nil, true, {}
  local function try(index, left)
    tried = tried + 1
    if tried > MOST_SUMS or not isOne or left > room[index] then
      return
    elseif left == 0 then
      isOne, found = found == nil, { unpack(counts, 1, index - 1) }
      return
    end
    local amount = amounts[index]
    for count = math.min(#byAmount[amount], math.floor(left / amount)), 0, -1 do
      counts[index] = count
      try(index + 1, left - count * amount)
    end
  end
  try(1, copper)
  if not found or not isOne or tried > MOST_SUMS then
    return nil
  end
  local chosen = {}
  for index, count in ipairs(found) do
    for each = 1, count do
      table.insert(chosen, byAmount[amounts[index]][each])
    end
  end
  return chosen
end

-- A rise that no takes add up to, `self.rest`, was other money too: the sales
-- the inbox has proven, as far as it goes, wait for theirs no more. Else the
-- next sale of as much would be taken for theirs.
local function payFromRest(self)
  for _, take in ipairs(self.list) do
    local copper = moneyOf(take)
    if take.mail.kind == SOLD and take.isGone and not take.isPaid and copper <= self.rest then
      take.isPaid, self.rest = true, self.rest - copper
    end
  end
end

-- Forgets the takes no other proof can come for, and those of a mail that can't
-- be there: asked twice, and gone with the other.
local function dropDone(self)
  for index = #self.list, 1, -1 do
    local take = self.list[index]
    local isLeft = take.mail.signature == nil or not take.inInbox or take.inInbox <= 0
    if take.isGone and (take.isPaid or take.mail.kind ~= SOLD) or take.isPaid and isLeft then
      drop(self, index, true)
    elseif not take.isGone and take.inInbox and take.inInbox <= 0 then
      drop(self, index, false)
    end
  end
end

-- The sales of `character` whose money is still to come, oldest first: those the
-- inbox has proven, and of the others no more of one signature than there are
-- mails with it that no money came for, as one mail can be asked for twice. A
-- take paid for before the newest of its signature was asked says nothing of how
-- many are left: its mail can have gone since, and another like it come.
local function unpaid(self, character)
  local room, newest, takes = {}, {}, {}
  local function eachSale(call)
    for _, take in ipairs(self.list) do
      if take.mail.kind == SOLD and take.character == character then
        call(take, not take.isGone and take.inInbox and take.mail.signature or nil)
      end
    end
  end
  eachSale(function(take, signature)
    if signature then
      room[signature] = math.max(room[signature] or 0, take.inInbox)
      newest[signature] = math.max(newest[signature] or 0, take.number)
    end
  end)
  eachSale(function(take, signature)
    if signature and take.isPaid and take.paidUpTo >= newest[signature] then
      room[signature] = room[signature] - 1
    end
  end)
  eachSale(function(take, signature)
    if not take.isPaid and moneyOf(take) > 0 and (not signature or room[signature] > 0) then
      table.insert(takes, take)
      if signature then
        room[signature] = room[signature] - 1
      end
    end
  end)
  return takes
end

-- The character's money rose by `copper`. Returns the takes that proves, oldest
-- first: those the inbox has proven before others, as their money is sure to
-- come, and then one alone before several.
function Takes:paid(character, copper, now)
  self:lapse(now)
  local takes, gone, one = unpaid(self, character), {}, nil
  for _, take in ipairs(takes) do
    table.insert(gone, take.isGone and take or nil)
    if moneyOf(take) == copper and (not one or take.isGone and not one.isGone) then
      one = take
    end
  end
  local proven, chosen = {}, one and one.isGone and { one } or runOf(gone, copper) or onlySum(gone, copper)
  chosen = chosen or one and { one } or runOf(takes, copper) or onlySum(takes, copper)
  if not chosen and takes[1] then
    self.rest = self.rest + copper
    payFromRest(self)
  end
  for _, take in ipairs(chosen or {}) do
    take.isPaid, take.paidBy, take.paidUpTo, self.provenAt = true, chosen, self.asked, now
    if not take.isGone then
      table.insert(proven, take)
    end
  end
  table.sort(proven, byNumber)
  dropDone(self)
  return proven
end

-- The money counted for sales whose mails are still there was that of others, whose
-- mails left and which wait for as much: one for one, or all for all that one
-- rise paid. Returns those that were counted for it.
local function swapPaid(self, character)
  local owed, groups, order, takenBack = {}, {}, {}, {}
  for _, take in ipairs(self.list) do
    if take.mail.kind == SOLD and take.character == character then
      if take.isGone and not take.isPaid then
        table.insert(owed, take)
      elseif take.isPaid and not take.isGone and take.mail.signature then
        if not groups[take.paidBy] then
          groups[take.paidBy] = {}
          table.insert(order, take.paidBy)
        end
        table.insert(groups[take.paidBy], take)
      end
    end
  end
  local function swap(paid, others)
    for _, take in ipairs(others) do
      take.isPaid, take.paidBy, take.paidUpTo = true, paid[1].paidBy, paid[1].paidUpTo
      for index = #owed, 1, -1 do
        if owed[index] == take then
          table.remove(owed, index)
        end
      end
    end
    for _, take in ipairs(paid) do
      take.isPaid, take.paidBy, take.paidUpTo = nil, nil, nil
      table.insert(takenBack, take)
    end
  end
  for _, paidBy in ipairs(order) do
    local group, copper = groups[paidBy], 0
    for index = #group, 1, -1 do
      local others = runOf(owed, moneyOf(group[index]), true)
      if others then
        swap({ group[index] }, others)
        table.remove(group, index)
      else
        copper = copper + moneyOf(group[index])
      end
    end
    local others = group[2] and (runOf(owed, copper) or onlySum(owed, copper))
    if others then
      swap(group, others)
    end
  end
  return takenBack
end

-- The takes of `character` with this signature whose attachments have gone when
-- `left` like them are there now, for the case that a mail was asked for twice:
-- more takes wait than there were attachments. Some takes of each loot would
-- make two mails of it, so they are whole loots (mail.mailTake) that come to as
-- many as have gone, the last asked for first. Empty when none do, and in every
-- other case.
local function wholeLoots(self, character, signature, left)
  local loots, byLoot, inInbox, waiting = {}, {}, nil, 0
  for index = #self.list, 1, -1 do
    local take = self.list[index]
    if take.character == character and take.mail.signature == signature and take.inInbox and not take.isGone then
      if take.mail.kind == SOLD or take.inInbox ~= (inInbox or take.inInbox) then
        return {}
      end
      inInbox, waiting = take.inInbox, waiting + 1
      local name = take.mail.mailTake or take
      if not byLoot[name] then
        byLoot[name] = {}
        table.insert(loots, byLoot[name])
      end
      table.insert(byLoot[name], take)
    end
  end
  if waiting <= (inInbox or 0) or #loots > MOST_LOOTS then
    return {}
  end
  local chosen = {}
  local function choose(index, gone)
    if gone <= 0 or not loots[index] then
      return gone == 0
    end
    table.insert(chosen, loots[index])
    if choose(index + 1, gone - #loots[index]) then
      return true
    end
    table.remove(chosen)
    return choose(index + 1, gone)
  end
  local takes = {}
  for _, loot in ipairs(choose(1, inInbox - left) and chosen or {}) do
    for _, take in ipairs(loot) do
      table.insert(takes, take)
    end
  end
  return takes
end

-- What a returned mail is known by beside others of its item: the units it holds.
local function heldKey(kind, itemID, units)
  return ("%s %s %d"):format(kind, tostring(itemID), units)
end

-- How many of these mails, as Sales:inboxSeen takes them, hold what.
local function heldIn(mails)
  local held = {}
  for _, mail in ipairs(mails) do
    if mail.kind ~= SOLD and mail.units then
      local key = heldKey(mail.kind, mail.itemID, mail.units)
      held[key] = (held[key] or 0) + 1
    end
  end
  return held
end

-- The takes of auctions that came back whose attachments have gone, told by the
-- units the mails hold. Attachments alike can be of mails that hold more and
-- less, and of a few asked for the signature alone doesn't say which has gone.
-- But a mail that lost one holds that much less now, and one that lost all is
-- there no more. `counts`: by signature, how many there are now; mails: { was,
-- now, heldBy }: was() the inbox's mails as last seen, and now what it holds, both
-- as Sales:inboxSeen takes them; heldBy(<what a take was of>) the units its mail
-- held before this. Loots asked for last go first. Empty when nothing is left to
-- tell, or no choice adds up to the mails.
local function lootsByMails(self, character, counts, mails)
  local loots, byLoot, inInbox, waiting, isOpen = {}, {}, {}, {}, false
  for index = #self.list, 1, -1 do
    local take = self.list[index]
    local mail = take.mail
    if take.character == character and mail.kind ~= SOLD and take.inInbox and not take.isGone
      and counts[mail.signature] then
      local signature, name = mail.signature, mail.mailTake or take
      if not mail.mailUnits or take.inInbox ~= (inInbox[signature] or take.inInbox) then
        return {}
      end
      inInbox[signature], waiting[signature] = take.inInbox, (waiting[signature] or 0) + 1
      if not byLoot[name] then
        byLoot[name] = { mail = mail, held = mails.heldBy(mail), signatures = {}, takes = {} }
        table.insert(loots, byLoot[name])
      end
      local loot = byLoot[name]
      if not loot.takes[signature] then
        loot.takes[signature] = {}
        table.insert(loot.signatures, signature)
      end
      table.insert(loot.takes[signature], take)
    end
  end
  local gone = {}
  for signature, count in pairs(inInbox) do
    gone[signature] = math.max(0, count - counts[signature])
    isOpen = isOpen or gone[signature] > 0 and waiting[signature] > gone[signature]
  end
  if not isOpen or not loots[2] or #loots > MOST_LOOTS then
    return {}
  end
  local was, is, chosen, tried = heldIn(mails.was()), heldIn(mails.now), {}, 0
  local fewer = {}
  for key, count in pairs(was) do
    table.insert(fewer, count > (is[key] or 0) and key or nil)
  end
  -- Whether the mails there now are those there were, with what was chosen gone;
  -- others can have come.
  local function addsUp()
    local more = {}
    for _, each in ipairs(chosen) do
      if each.units > 0 then
        local before = heldKey(each.loot.mail.kind, each.loot.mail.itemID, each.loot.held)
        more[before] = (more[before] or 0) - 1
        if (was[before] or 0) + more[before] < 0 then
          return false
        end
      end
    end
    for _, each in ipairs(chosen) do
      local left = each.loot.held - each.units
      if each.units > 0 and left > 0 then
        local after = heldKey(each.loot.mail.kind, each.loot.mail.itemID, left)
        more[after] = (more[after] or 0) + 1
      end
    end
    for key, count in pairs(more) do
      if (was[key] or 0) + count > (is[key] or 0) then
        return false
      end
    end
    for _, key in ipairs(fewer) do
      if was[key] + (more[key] or 0) > (is[key] or 0) then
        return false
      end
    end
    return true
  end
  -- Takes from the loot `index` on, of its signature `each` on.
  local function choose(index, each)
    tried = tried + 1
    local loot = loots[index]
    if tried > MOST_SUMS then
      return false
    elseif not loot then
      for _, count in pairs(gone) do
        if count > 0 then
          return false
        end
      end
      return addsUp()
    end
    local signature = loot.signatures[each]
    if not signature then
      return choose(index + 1, 1)
    end
    chosen[index] = each == 1 and { loot = loot, units = 0, counts = {} } or chosen[index]
    local own, takes = chosen[index], loot.takes[signature]
    local units = own.units
    for count = math.min(#takes, gone[signature]), 0, -1 do
      own.units, own.counts[signature] = units + count * takes[1].mail.quantity, count
      gone[signature] = gone[signature] - count
      if choose(index, each + 1) then
        return true
      end
      gone[signature] = gone[signature] + count
    end
    own.units = units
    return false
  end
  local takes = {}
  for _, own in ipairs(choose(1, 1) and chosen or {}) do
    for signature, count in pairs(own.counts) do
      for index = 1, count do
        table.insert(takes, own.loot.takes[signature][index])
      end
    end
  end
  return takes
end

-- The inbox of `character`, or of any when it is nil, changed: countOf(signature)
-- is how many of its mails, or attachments, are like that now; mails, optional,
-- what they held and hold (lootsByMails). Returns the takes that proves, oldest
-- first, and those it takes back (swapPaid).
function Takes:looked(character, countOf, now, mails)
  local proven, takenBack, counts = {}, {}, {}
  -- The mail of `take` has gone: the others of its signature, asked while it was
  -- there, up to the number `upTo`, count from one fewer.
  local function leave(take, upTo)
    take.isGone = true
    table.insert(proven, not take.isPaid and take or nil)
    for _, other in ipairs(self.list) do
      if other ~= take and not other.isGone and other.character == take.character and other.number <= upTo
        and other.mail.signature == take.mail.signature and other.inInbox >= take.inInbox then
        other.inInbox = other.inInbox - 1
      end
    end
  end
  for _, take in ipairs(self.list) do
    local signature, last = take.mail.signature, self:lastCounts(take.character)
    if signature and take.inInbox and (character == nil or take.character == character) then
      counts[signature] = counts[signature] or countOf(signature)
      -- More than before: mails came in since, beside those that were there at
      -- the take.
      take.inInbox = take.inInbox + math.max(0, counts[signature] - (last[signature] or counts[signature]))
    end
  end
  for _, take in ipairs(self.list) do
    if counts[take.mail.signature] and (character == nil or take.character == character) then
      self:lastCounts(take.character)[take.mail.signature] = counts[take.mail.signature]
    end
  end
  for _, gone in ipairs(character and mails and lootsByMails(self, character, counts, mails) or {}) do
    leave(gone, math.huge)
  end
  for _, take in ipairs({ unpack(self.list) }) do
    if not take.isGone and counts[take.mail.signature] and (character == nil or take.character == character) then
      for _, gone in ipairs(wholeLoots(self, take.character, take.mail.signature, counts[take.mail.signature])) do
        leave(gone, math.huge)
      end
    end
  end
  -- Those whose money came have gone before others like them, and then the last
  -- asked for: an older one can have failed, and what it said of the mail, as how
  -- much was left in it, be true no more. Where the inbox didn't show every mail,
  -- another can have come up in the place of one that has gone.
  for pass = 1, 2 do
    for index = #self.list, 1, -1 do
      local take = self.list[index]
      local signature = take.mail.signature
      if signature and take.inInbox and not take.isGone and (character == nil or take.character == character)
        and (pass == 2 or take.isPaid) then
        if take.isPaid and take.mail.isPartial then
          leave(take, take.paidUpTo)
        elseif counts[signature] < take.inInbox then
          leave(take, math.huge)
        end
      end
    end
  end
  table.sort(proven, byNumber)
  if proven[1] then
    takenBack = swapPaid(self, proven[1].character)
  end
  self.provenAt = proven[1] and now or self.provenAt
  payFromRest(self)
  dropDone(self)
  self:lapse(now)
  return proven, takenBack
end

ns.Takes = Takes
