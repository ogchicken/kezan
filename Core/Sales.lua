-- Session core (ADR 0003, ADR 0007): estimated versus sold. The player's
-- own auction house postings and what became of them, sold, expired or
-- cancelled, tied back to the sessions that looted the items. Plain Lua
-- 5.1 that reads no WoW global; Game/Sales.lua tells it what the player posted,
-- what the player took from the mailbox and how the money changed.
--
-- Kezan stays passive: it is told of postings and mails, and never asks
-- the auction house or the mailbox for anything.
--
-- Its state is KezanDB.sales, an optional table made on first use, so it
-- needs no schema change:
-- {
--   nextId = <n>,
--   shareCounters = true,            once the shares keep their own counters
--   postings = { <posting>, ... },   oldest first
--   events = { <event>, ... },       oldest first
--   archive = {
--     sessions = { [sessionKey] = { [itemID] = <outcome> } },
--     items = { [character] = { [name] = <item totals> } },
--     itemsByID = { [character] = { [name] = { [itemID] = <item totals> } } },
--                                    optional
--     terms = { [itemID] = <what its auctions say, for the bag plan> },
--                                    optional
--   },
-- }
--
-- A posting is one post at the auction house, of one item:
-- {
--   id, character, itemID, link, name,
--   quantity = <units posted>,
--   unitPrice = <copper per unit>,  the buyout, else the bid, per unit
--   duration = <the auction house's duration index>,
--   postedAt = <s>,
--   deposit = <copper or nil>,      the fall in money the post caused
--   estimate = <copper or nil>,     Kezan's item value per unit at posting
--   baseEstimate = <copper or nil>, the same with no item rule; nil on
--                                    postings kept before realised rules (#75)
--   auctionIDs = { <id>, ... },     as the auction house gave them, if it did
--   shares = { <share>, ... },
--   sold, expired, cancelled = <units>,
--   received = <copper>,            what the units sold brought, net of the AH cut
--   settledAt = <s or nil>,         when its last unit was sold or came back
--   seenListedAt = <s or nil>,      when the owned auctions last showed it
--   endsAt = <s or nil>,            when they said its auction ends
--   auctions = <n or nil>,          how many auctions the post made; nil on
--                                    postings kept before it was
--   cancelledAt = <s or nil>,       when the player last asked to cancel one
--   cancelUnits = <units or nil>,   units of the auctions the player asked to
--                                    cancel that have not come back
--                                    (Sales:auctionCancelled); a posting
--                                    saved with only cancelAskedAt, the time
--                                    of a cancel, counts one auction's units
--                                    while none of it has come back
--   guessedReturns = { { kind, units, shares = { <units>, ... }, at }, ... }
--                                   or nil: returns given to it by a guess,
--                                    with what each share took and when
--                                    their mail was taken (nil on guesses
--                                    kept before it was), which a later
--                                    sale may move (see returnTargets)
-- }
-- `shares` ties the posting to the sessions that looted its units, oldest
-- session first; units in no share are unattributed (bought, crafted, or
-- from before Kezan). A share is
-- { session = <sessionKey>, units = <n>, sold, expired, cancelled = <units>,
--   received = <copper> }:
-- its own counters, which a sale, expiry or cancellation adds to as it is
-- recorded, the oldest share with units still open first and the
-- unattributed units last; so a partial sale settles the oldest session's
-- units first, and what is recorded never moves from one share to another.
-- Postings saved before shares kept counters are given them once, as
-- their totals were read then: sold first, then expired, then cancelled,
-- in share order.
--
-- An event is one sale, expiry or cancellation, as its mail said, kept for
-- the Sales section's recent activity:
-- { kind = "sold" | "expired" | "cancelled", character, name, itemID, link,
--   quantity, received (sold only), at, matched = <units matched to postings> }
--
-- The archive keeps what pruning folds away (Sales:prune), so that a
-- session's figures and an item's totals outlive the postings behind them.
-- A posting still open when it is pruned has its open units lost track
-- of: the archive reads them as `lost`, never as still listed (lostOf).
-- An item's terms are those of its last posting and how its auctions ended,
-- every character's together, for the bag plan (Sales:auctionRecord):
-- { duration = <index>, at = <s, when posted>,
--   deposits = { [duration] = { copper, quantity, at } }, the last deposit
--     seen for each duration,
--   auctionsSold, auctionsExpired, auctionsCancelled, auctionsInPart = <n>
--     (addAuctionsEnded) }.
-- They are kept by item ID, as two items can have one name, and `items` goes
-- by name, as versions before 0.6.0 read and write it: every unit folded away
-- is in it. `itemsByID` has the part of them that this version folded, by
-- item ID too; the rest is known by its name alone (Sales:itemTotalsByID).
-- An archive from before they were kept has none; one kept while
-- 0.6.0 was made can have the four counts in `items`, which are still read.

local _, ns = ...

local Sales = {}
Sales.__index = Sales

-- How long, in seconds, a post waits for the auction house to confirm it:
-- the auction created, or the deposit paid. A post asked to be confirmed
-- (a price warning) waits again from its confirmation.
local POST_WINDOW = 30
-- How long, in seconds, a take of a mail waits for its money to arrive, or
-- for the mail to leave the inbox.
local TAKE_WINDOW = 30
-- The deposit the auction house charges may be rounded up to a silver.
local DEPOSIT_ROUNDING = 100
-- Settled postings, and events, are kept this many days.
local KEEP_DAYS = 90
local SECONDS_PER_DAY = 86400
local SECONDS_PER_HOUR = 3600
-- How long an auction lasts, by the duration index the auction house was
-- asked for (the three the auction house offers on Forever), and at most
-- when the index is unknown.
local DURATION_HOURS = { 2, 8, 24 }
local LONGEST_HOURS = 24
-- A posting the owned auctions showed up after its end is taken as up for
-- this many seconds more, as its end isn't known then.
local SEEN_RECENTLY = SECONDS_PER_HOUR
-- How long after its end, in seconds, that look must be: closer to it, the
-- clocks or the list can be a few seconds off.
local AFTER_END = 60
-- How long, in seconds, the owned auctions may still show an auction that
-- was cancelled. One they show later was not cancelled.
local CANCEL_WINDOW = 30

local SOLD, EXPIRED, CANCELLED = "sold", "expired", "cancelled"

-- ports:
-- - savedState: the table the in-game layer stores as KezanDB. Sales keep
--   their state in savedState.sales, made on first use.
-- - clock: now() in whole seconds of the wall clock.
-- - sessions(character, itemID): the character's sessions that looted the
--   item, stopped ones and the current one, oldest first, as
--   { id, quantity } each (Tracker:sessionsThatLooted).
-- - gone(itemID), optional: units of the item that left each session's loot
--   another way, vendored or destroyed, { [sessionKey] = <units> }
--   (Outcomes:unitsGone), so that a unit is never counted there and here.
-- - comeBack(sessionKey, itemID, units), optional: takes back up to that
--   many units mailed to another of the player's characters, which are
--   here again since they are being posted, and returns how many
--   (Outcomes:comeBack).
function Sales.new(ports)
  local sales = setmetatable({}, Sales)
  sales.ports = ports
  sales.posts = {} -- posts waiting for, or just given, the auction house's confirmation
  sales.takes = {} -- takes of mails waiting for their money or their mail to go
  -- Units of a returned mail already recorded, by the loot that took them
  -- (mail.mailTake): { units, at }.
  sales.mailLoots = {}
  return sales
end

-- The key a posting's share names a session by: its character and its id
-- (StoredSession.id), which the session keeps from start to stop and in the
-- history. One from before sessions had an id goes by its start time,
-- which is what its shares were given.
function Sales.sessionKey(character, id)
  return ("%s|%s"):format(character, tostring(id))
end

local function isCount(value)
  return type(value) == "number" and value > 0 and value == math.floor(value)
end

local function isCopper(value)
  return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- Units of a posting still neither sold nor back.
local function openUnits(posting)
  return posting.quantity - posting.sold - posting.expired - posting.cancelled
end

-- Units of a share still neither sold nor back.
local function shareOpen(share)
  return share.units - share.sold - share.expired - share.cancelled
end

-- Splits `copper` over parts of `quantity` units: the part of `units`
-- units after `before` units, rounded so that the parts add up.
local function part(copper, quantity, before, units)
  return math.floor(copper * (before + units) / quantity) - math.floor(copper * before / quantity)
end

-- How many of the units from `first` to `last` (counted from 0, `last`
-- excluded) fall from `from` to `to`.
local function overlap(first, last, from, to)
  return math.max(0, math.min(last, to) - math.max(first, from))
end

-- Gives the shares of a posting saved before shares kept counters the
-- counters its totals were read as then: its units sold first, then
-- expired, then cancelled, in share order, and the money split by units
-- sold.
local function countShares(posting)
  local start = 0
  local soldTo = posting.sold
  local expiredTo = soldTo + posting.expired
  local cancelledTo = expiredTo + posting.cancelled
  for _, share in ipairs(posting.shares or {}) do
    if share.sold == nil then
      local last = start + share.units
      share.sold = overlap(start, last, 0, soldTo)
      share.expired = overlap(start, last, soldTo, expiredTo)
      share.cancelled = overlap(start, last, expiredTo, cancelledTo)
      share.received = share.sold > 0
        and part(posting.received, posting.sold, overlap(0, start, 0, soldTo), share.sold) or 0
    end
    start = start + share.units
  end
end

-- KezanDB.sales, made on first use.
function Sales:saved()
  local saved = self.ports.savedState.sales
  if not saved then
    saved = {}
    self.ports.savedState.sales = saved
  end
  saved.nextId = saved.nextId or 1
  saved.postings = saved.postings or {}
  saved.events = saved.events or {}
  saved.archive = saved.archive or {}
  saved.archive.sessions = saved.archive.sessions or {}
  saved.archive.items = saved.archive.items or {}
  if not saved.shareCounters then
    for _, posting in ipairs(saved.postings) do
      countShares(posting)
    end
    saved.shareCounters = true
  end
  return saved
end

-- Adds `units` of a posting sold, expired or cancelled (`kind`) to its
-- shares, the oldest share with units still open first; what no share
-- has open is of the unattributed units. A sale's money, `received`, is
-- split between the shares by units. Returns how many units each share
-- took, a list in share order.
local function addToShares(posting, kind, units, received)
  local left, given, byShare = units, 0, {}
  for index, share in ipairs(posting.shares or {}) do
    local taken = math.min(left, shareOpen(share))
    byShare[index] = taken
    if taken > 0 then
      share[kind] = share[kind] + taken
      if received then
        share.received = share.received + part(received, units, given, taken)
      end
      given = given + taken
      left = left - taken
    end
  end
  return byShare
end

-- What became of one share of a posting: { listed, sold, expired,
-- cancelled, received }.
local function shareOutcome(share)
  return {
    listed = share.units,
    sold = share.sold,
    expired = share.expired,
    cancelled = share.cancelled,
    received = share.received,
  }
end

-- Calls visit(share, outcome) for each share of the posting.
local function eachShare(posting, visit)
  for _, share in ipairs(posting.shares or {}) do
    visit(share, shareOutcome(share))
  end
end

local function addOutcome(total, outcome)
  for _, field in ipairs({ "listed", "sold", "expired", "cancelled", "received" }) do
    total[field] = (total[field] or 0) + (outcome[field] or 0)
  end
end

-- Units of an archived outcome or item totals Kezan lost track of: a
-- posting is archived 90 days after it was posted even if it never
-- settled, as when its mail was taken while Kezan was not loaded, so in
-- the archive every unit neither sold nor back is lost track of, never
-- still listed. Read from the counts, so that an archive saved before this
-- was kept reads the same. `posted` is the outcome's `listed` or the
-- totals' `posted`.
local function lostOf(archived, posted)
  return math.max(0, (posted or 0) - (archived.sold or 0) - (archived.expired or 0) - (archived.cancelled or 0))
end

-- Units each session has already given to postings and that have not come
-- back, { [itemID] = { [sessionKey] = <units> } }, of one item when itemID
-- is given, else of every item: so many of its loot are no longer there to
-- post, sell or destroy. Units lost track of are free again: what became
-- of them is unknown. The other half of the tally is Outcomes:unitsGone
-- (Core/Outcomes.lua). One pass over the postings.
function Sales:unitsTaken(itemID)
  local saved = self:saved()
  local taken = {}
  local function add(ofItem, key, units)
    taken[ofItem] = taken[ofItem] or {}
    taken[ofItem][key] = (taken[ofItem][key] or 0) + units
  end
  for key, items in pairs(saved.archive.sessions) do
    for archivedItem, archived in pairs(items) do
      if itemID == nil or archivedItem == itemID then
        add(archivedItem, key,
          archived.listed - archived.expired - archived.cancelled - lostOf(archived, archived.listed))
      end
    end
  end
  for _, posting in ipairs(saved.postings) do
    if itemID == nil or posting.itemID == itemID then
      for _, share in ipairs(posting.shares or {}) do
        add(posting.itemID, share.session, share.units - share.expired - share.cancelled)
      end
    end
  end
  return taken
end

-- Ties units of an item that leave the bags to the character's sessions
-- that looted it, oldest first, each giving at most what it looted less
-- what is accounted for already. sessions is what the sessions port gives;
-- taken and gone are the two halves of the tally, { [sessionKey] = <units> }
-- each. When that is not enough, units mailed to another of the player's
-- characters must have come back: comeBack(sessionKey, units), optional,
-- takes some back and returns how many. Returns { session = <sessionKey>,
-- units } each, oldest first; units in none belong to no session.
function Sales.allot(sessions, character, units, taken, gone, comeBack)
  local given, left = {}, units
  local function pass(available)
    for index, session in ipairs(sessions or {}) do
      if left > 0 then
        local key = Sales.sessionKey(character, ns.StoredSession.id(session))
        local got = math.max(0, math.min(left, available(key, session.quantity or 0)))
        given[index] = (given[index] or 0) + got
        left = left - got
      end
    end
  end
  pass(function(key, quantity)
    return quantity - (taken[key] or 0) - (gone[key] or 0)
  end)
  if comeBack then
    pass(function(key)
      return comeBack(key, left)
    end)
  end
  local parts = {}
  for index, session in ipairs(sessions or {}) do
    if (given[index] or 0) > 0 then
      table.insert(parts,
        { session = Sales.sessionKey(character, ns.StoredSession.id(session)), units = given[index] })
    end
  end
  return parts
end

-- Units of the item gone from each session's loot another way than by
-- auction (the gone port).
local function goneOf(self, itemID)
  return self.ports.gone and self.ports.gone(itemID) or {}
end

-- Ties a new posting to the character's sessions that looted its item
-- (Sales.allot).
local function shareOut(self, posting)
  local character, itemID = posting.character, posting.itemID
  local comeBack = self.ports.comeBack
  local shares = Sales.allot(self.ports.sessions(character, itemID), character, posting.quantity,
    self:unitsTaken(itemID)[itemID] or {}, goneOf(self, itemID), comeBack and function(key, units)
      return comeBack(key, itemID, units)
    end)
  for _, share in ipairs(shares) do
    share.sold, share.expired, share.cancelled, share.received = 0, 0, 0, 0
  end
  return shares
end

-- What one post call makes, from what the client was asked: a commodity
-- (C_AuctionHouse.PostCommodity) prices each unit, an item
-- (C_AuctionHouse.PostItem) each auction, which holds a stack. call = {
-- commodity = true, quantity, unitPrice } or { quantity (auctions),
-- stackSize (units in each; 1 when unknown), bid, buyout }. Returns the
-- units posted, the price per unit (the buyout, else the bid, rounded to
-- the copper) and the auctions it makes; nil when the call can't be read.
function Sales.postedUnits(call)
  if type(call) ~= "table" or not isCount(call.quantity) then
    return nil
  end
  if call.commodity then
    if not isCopper(call.unitPrice) then
      return nil
    end
    return call.quantity, call.unitPrice, 1
  end
  local stackSize = isCount(call.stackSize) and call.stackSize or 1
  local price = isCount(call.buyout) and call.buyout or call.bid
  if not isCopper(price) then
    return nil
  end
  return call.quantity * stackSize, math.floor(price / stackSize + 0.5), call.quantity
end

-- Keeps a confirmed post as a posting.
local function keepPosting(self, post)
  local saved = self:saved()
  local posting = {
    id = saved.nextId,
    character = post.character,
    itemID = post.itemID,
    link = post.link,
    name = post.name,
    quantity = post.quantity,
    unitPrice = post.unitPrice,
    duration = post.duration,
    postedAt = post.at,
    estimate = post.estimate,
    baseEstimate = post.baseEstimate,
    auctions = post.auctions,
    sold = 0,
    expired = 0,
    cancelled = 0,
    received = 0,
  }
  saved.nextId = saved.nextId + 1
  posting.shares = shareOut(self, posting)
  table.insert(saved.postings, posting)
  return posting
end

-- Drops posts the auction house never confirmed in time, and forgets
-- confirmed ones whose time for a deposit or an auction ID has passed.
local function lapsePosts(self, now)
  for index = #self.posts, 1, -1 do
    if now - self.posts[index].at > POST_WINDOW then
      table.remove(self.posts, index)
    end
  end
end

-- Commits a post the auction house has confirmed, once.
local function confirmPost(self, post)
  if not post.posting then
    post.posting = keepPosting(self, post)
  end
  return post.posting
end

-- Whether two posts are the same post: the same item, units, price and
-- duration, by the same character.
local function samePost(a, b)
  return a.character == b.character and a.itemID == b.itemID and a.quantity == b.quantity
    and a.unitPrice == b.unitPrice and a.duration == b.duration
end

local function validPost(post)
  return type(post) == "table" and type(post.character) == "string" and isCount(post.itemID)
    and isCount(post.quantity) and isCopper(post.unitPrice)
end

-- A post the player made at the auction house, as the client was asked to
-- make it: post = { character, itemID, link, name, quantity (units),
-- unitPrice (copper per unit), duration, auctions (how many auctions it
-- makes; 1 when left out), estimate (Kezan's item value per unit, or nil),
-- baseEstimate (the same with no item rule, or nil),
-- expectedDeposit (copper, or nil when unknown) }. It is kept as a posting
-- only once the auction house confirms it: an auction created
-- (Sales:auctionCreated) or its deposit paid (Sales:moneyChanged). True,
-- or nil and a reason.
function Sales:postStarted(post)
  if not validPost(post) then
    return nil, "That post can't be read."
  end
  local now = self.ports.clock.now()
  lapsePosts(self, now)
  local waiting = {}
  for field, value in pairs(post) do
    waiting[field] = value
  end
  waiting.at = now
  waiting.auctions = isCount(post.auctions) and post.auctions or 1
  waiting.auctionsLeft = waiting.auctions
  table.insert(self.posts, waiting)
  return true
end

-- The player confirmed a post the client asked about, such as a price far
-- from the market's: the post waits again from now. A confirmation with no
-- such post waiting is a post of its own.
function Sales:postConfirmed(post)
  if not validPost(post) then
    return nil, "That post can't be read."
  end
  local now = self.ports.clock.now()
  lapsePosts(self, now)
  for _, waiting in ipairs(self.posts) do
    if not waiting.posting and samePost(waiting, post) then
      waiting.at = now
      return true
    end
  end
  return self:postStarted(post)
end

-- The auction house created an auction: it confirms the oldest post still
-- expecting one, which keeps the auction's ID. auctionID may be nil.
-- Returns the posting it confirmed, or nil.
function Sales:auctionCreated(auctionID)
  lapsePosts(self, self.ports.clock.now())
  for _, post in ipairs(self.posts) do
    if post.auctionsLeft > 0 then
      post.auctionsLeft = post.auctionsLeft - 1
      local posting = confirmPost(self, post)
      if auctionID ~= nil then
        posting.auctionIDs = posting.auctionIDs or {}
        table.insert(posting.auctionIDs, auctionID)
      end
      return posting
    end
  end
  return nil
end

-- Units in each of a posting's auctions: a commodity's post makes one
-- auction of every unit, an item's post one auction for each stack.
local function auctionUnits(posting)
  local auctions = posting.auctions or math.max(#(posting.auctionIDs or {}), 1)
  return math.ceil(posting.quantity / auctions)
end

-- Units of a posting's cancelled auctions that have not come back. A
-- posting saved when only the time of a cancel was kept counts that
-- cancel's auction while none of the posting has come back cancelled.
local function cancelsPending(posting)
  if posting.cancelUnits then
    return math.min(posting.cancelUnits, openUnits(posting))
  end
  if posting.cancelAskedAt and posting.cancelled == 0 then
    return math.min(auctionUnits(posting), openUnits(posting))
  end
  return 0
end

-- The player asked the auction house to cancel the auction with this ID
-- (C_AuctionHouse.CancelAuction): the open posting that holds it counts
-- the auction's units, so that cancelled mail of its item goes back to it
-- first, and for sure (see returnTargets), until that many units have
-- come back (creditReturn). Returns that posting, or nil.
function Sales:auctionCancelled(auctionID)
  if auctionID == nil then
    return nil
  end
  for _, posting in ipairs(self:saved().postings) do
    if openUnits(posting) > 0 then
      for _, id in ipairs(posting.auctionIDs or {}) do
        if id == auctionID then
          posting.cancelUnits = math.min(cancelsPending(posting) + auctionUnits(posting), openUnits(posting))
          posting.cancelAskedAt, posting.cancelledAt = nil, self.ports.clock.now()
          return posting
        end
      end
    end
  end
  return nil
end

-- The auction house refused a post: the oldest post not yet confirmed is
-- dropped.
function Sales:postFailed()
  for index, post in ipairs(self.posts) do
    if not post.posting then
      table.remove(self.posts, index)
      return
    end
  end
end

-- Whether a fall of `copper` can be this post's deposit.
local function depositFits(post, copper)
  local expected = post.expectedDeposit
  return expected == nil or math.abs(copper - expected) < DEPOSIT_ROUNDING
end

-- A fall in the character's money at the auction house: the deposit of
-- the oldest post that has none yet, which it confirms.
local function depositPaid(self, character, copper)
  for _, post in ipairs(self.posts) do
    if not post.depositPaid and post.character == character and depositFits(post, copper) then
      post.depositPaid = true
      local posting = confirmPost(self, post)
      posting.deposit = copper
      return posting
    end
  end
  return nil
end

-- Lapses takes of mails whose money or mail never went.
local function lapseTakes(self, now)
  for index = #self.takes, 1, -1 do
    if now - self.takes[index].at > TAKE_WINDOW then
      table.remove(self.takes, index)
    end
  end
  for loot, recorded in pairs(self.mailLoots) do
    if now - recorded.at > 2 * TAKE_WINDOW then
      self.mailLoots[loot] = nil
    end
  end
end

-- The units of the item a returned mail still holds as this take of it
-- is recorded: mail.mailUnits, less what takes of the same loot
-- (mail.mailTake) recorded before it, whichever of its stacks left first;
-- nil when unknown.
local function stillInMail(self, mail)
  if not mail.mailUnits then
    return nil
  end
  local recorded = mail.mailTake ~= nil and self.mailLoots[mail.mailTake]
  return mail.mailUnits - (recorded and recorded.units or 0)
end

local function addEvent(self, event)
  local saved = self:saved()
  table.insert(saved.events, event)
  return event
end

-- Whether a sale's money fits the posting's unit price: the sale price or
-- the buyout, for the units sold, within a copper a unit for rounding.
local function priceFits(posting, mail)
  -- Each of the two may be missing: an ipairs over them would stop at a
  -- missing bid and never try the buyout.
  local function fits(total)
    return type(total) == "number" and math.abs(total - posting.unitPrice * mail.quantity) <= mail.quantity
  end
  return fits(mail.bid) or fits(mail.buyout)
end

local function markSettled(posting, now)
  if openUnits(posting) == 0 then
    posting.settledAt = now
    posting.cancelUnits, posting.cancelAskedAt, posting.cancelledAt = nil, nil, nil
  end
end

-- When a posting's auction ends by its duration, the longest one when
-- unknown.
local function endByDuration(posting)
  local hours = DURATION_HOURS[posting.duration] or LONGEST_HOURS
  return posting.postedAt + hours * SECONDS_PER_HOUR
end

-- When a posting's auction ends: when the owned auctions last said, else by
-- its duration. A look at them before that end says nothing against it. One
-- after it that shows the auction still up does: its end isn't known then,
-- the second result, and it is taken as up for an hour from that look.
-- Whatever asks whether an auction has ended goes by this, so that no unit is
-- both listed and in the mail.
local function endOf(posting)
  local ends, seen = posting.endsAt or endByDuration(posting), posting.seenListedAt
  if seen and seen - ends >= AFTER_END then
    return seen + SEEN_RECENTLY, true
  end
  return ends, false
end

-- Units of a posting whose auctions are over and whose mail the player has
-- not taken: all its open ones once its auction has ended, until then those
-- of the auctions the player cancelled.
local function awaitingUnits(posting, now)
  if now < endOf(posting) then
    return cancelsPending(posting)
  end
  return openUnits(posting)
end

-- The character's open postings an expired or cancelled (`kind`) mail of
-- an item can have come from, in the order its units go back to them,
-- each as { posting, named, sure }. sameItem(posting) says whether a
-- posting is of the mail's item.
-- - An expiry goes first to the postings whose auction has ended, the one
--   that ended last first, each `ended` and taking none of its units
--   pending a cancel, then to the other open postings, oldest first.
-- - A cancellation goes first to the postings with cancelled units
--   pending (Sales:auctionCancelled), each `named` and taking no more
--   than its pending units: those with as many units pending as are
--   still in the mail as this take is recorded (`mailUnits`, stillInMail,
--   when known) first, then oldest first;
--   then to every open posting, oldest first, those included.
-- Only a cancellation given to the one posting with units pending is
-- sure: any other return is a guess, which a later sale may move (see
-- moveGuessed). With two postings pending, the mail may be either's.
local function returnTargets(postings, character, sameItem, kind, now, mailUnits)
  local first, rest = {}, {}
  for _, posting in ipairs(postings) do
    if posting.character == character and sameItem(posting) and openUnits(posting) > 0 then
      if kind == EXPIRED and endOf(posting) <= now and openUnits(posting) > cancelsPending(posting) then
        table.insert(first, posting)
      elseif kind == CANCELLED and cancelsPending(posting) > 0 then
        table.insert(first, posting)
        table.insert(rest, posting)
      else
        table.insert(rest, posting)
      end
    end
  end
  if kind == EXPIRED then
    table.sort(first, function(a, b)
      if endOf(a) ~= endOf(b) then
        return endOf(a) > endOf(b)
      end
      return a.id < b.id
    end)
  elseif mailUnits then
    table.sort(first, function(a, b)
      local aFits, bFits = cancelsPending(a) == mailUnits, cancelsPending(b) == mailUnits
      if aFits ~= bFits then
        return aFits
      end
      return a.id < b.id
    end)
  end
  local targets = {}
  for _, posting in ipairs(first) do
    local named = kind == CANCELLED
    table.insert(targets, { posting = posting, named = named, ended = not named, sure = named and #first == 1 })
  end
  for _, posting in ipairs(rest) do
    table.insert(targets, { posting = posting, named = false, ended = false, sure = false })
  end
  return targets
end

-- How many units of a return a target of returnTargets can take: its
-- open units; a named posting no more than its units pending a cancel,
-- and an ended one none of those.
local function room(target)
  local posting = target.posting
  local open = openUnits(posting)
  if target.named then
    return math.min(open, cancelsPending(posting))
  elseif target.ended then
    return open - cancelsPending(posting)
  end
  return open
end

-- Gives `units` of a posting back, expired or cancelled (`kind`), as
-- returnTargets gave it (`target`; nil for a guess moved by a sale). A
-- cancellation given to a posting as `named` uses up as many of its
-- cancelled units; when it is also sure, for a posting of one auction,
-- whose cancel comes back in one mail, no more stay pending than the
-- units still in that mail after the take (`mailUnits` less `units`,
-- `mailUnits` being the units still in the mail as this take is recorded,
-- stillInMail, when known): units sold before the cancel
-- never come back. A guess (not sure) is kept in posting.guessedReturns,
-- with what each share took and when its mail was taken (`takenAt`, else
-- now), so that a later sale can move it.
local function creditReturn(posting, kind, units, now, target, mailUnits, takenAt)
  local sure = target ~= nil and target.sure
  if target and target.named then
    local left = cancelsPending(posting) - units
    if sure and mailUnits and auctionUnits(posting) >= posting.quantity then
      left = math.min(left, mailUnits - units)
    end
    posting.cancelUnits = left > 0 and left or nil
    posting.cancelAskedAt = nil
  end
  local byShare = addToShares(posting, kind, units, nil)
  posting[kind] = posting[kind] + units
  markSettled(posting, now)
  if not sure then
    posting.guessedReturns = posting.guessedReturns or {}
    table.insert(posting.guessedReturns, { kind = kind, units = units, shares = byShare, at = takenAt or now })
  end
end

-- Takes `units` of a guessed return off the posting, undoing it the
-- other way round from creditReturn: the unattributed units first, then
-- the newest share's. Returns the set of sessions given units back.
local function takeBack(posting, guess, units)
  local reopened = {}
  local attributed = 0
  for _, taken in ipairs(guess.shares) do
    attributed = attributed + taken
  end
  local left = units - math.min(units, guess.units - attributed)
  for index = #guess.shares, 1, -1 do
    local taken = math.min(left, guess.shares[index])
    if taken > 0 then
      posting.shares[index][guess.kind] = posting.shares[index][guess.kind] - taken
      guess.shares[index] = guess.shares[index] - taken
      left = left - taken
      reopened[posting.shares[index].session] = true
    end
  end
  guess.units = guess.units - units
  posting[guess.kind] = posting[guess.kind] - units
  posting.settledAt = nil
  return reopened
end

-- How many units of the item the session (by key) looted, or nil when the
-- character's sessions no longer hold it.
local function looted(self, character, itemID, key)
  for _, session in ipairs(self.ports.sessions(character, itemID) or {}) do
    if Sales.sessionKey(character, ns.StoredSession.id(session)) == key then
      return session.quantity or 0
    end
  end
  return nil
end

-- A guess taken back gives a session its units again, which a posting
-- made since may already hold: what the session's postings now hold
-- beyond what it looted, less what left it another way, comes off the open
-- units of its newest postings, other than `keep`, then of `keep`, and
-- goes to their unattributed units. So a session is never tied to more
-- units than it looted.
local function trimShares(self, keep, key)
  local quantity = looted(self, keep.character, keep.itemID, key)
  if not quantity then
    return
  end
  local saved = self:saved()
  local taken = self:unitsTaken(keep.itemID)[keep.itemID] or {}
  local excess = (taken[key] or 0) + (goneOf(self, keep.itemID)[key] or 0) - quantity
  local order = {}
  for index = #saved.postings, 1, -1 do
    if saved.postings[index] ~= keep then
      table.insert(order, saved.postings[index])
    end
  end
  table.insert(order, keep)
  for _, posting in ipairs(order) do
    if excess <= 0 then
      return
    end
    if posting.itemID == keep.itemID and posting.character == keep.character then
      for _, share in ipairs(posting.shares or {}) do
        if share.session == key then
          local cut = math.min(excess, shareOpen(share))
          share.units = share.units - cut
          excess = excess - cut
        end
      end
    end
  end
end

-- A sale found no open posting at its price, but this posting fits it
-- and holds guessed returns: up to `wanted` of their units move to the
-- character's other open postings of the item made before the return was
-- taken, as returnTargets ordered them then, so that the sale can settle
-- this one. A moved return stays a guess. Returns how many moved.
local function moveGuessed(self, posting, wanted, now)
  local moved = 0
  local guesses = posting.guessedReturns
  for index = #guesses, 1, -1 do
    local guess = guesses[index]
    local takenAt = guess.at or now
    local targets = returnTargets(self:saved().postings, posting.character, function(other)
      return other ~= posting and other.itemID == posting.itemID and other.postedAt <= takenAt
    end, guess.kind, takenAt)
    for _, target in ipairs(targets) do
      local units = math.min(wanted - moved, guess.units, room(target))
      if units > 0 then
        local reopened = takeBack(posting, guess, units)
        creditReturn(target.posting, guess.kind, units, now, nil, nil, guess.at)
        for key in pairs(reopened) do
          trimShares(self, posting, key)
        end
        moved = moved + units
      end
    end
    if guess.units == 0 then
      table.remove(guesses, index)
    end
  end
  if #guesses == 0 then
    posting.guessedReturns = nil
  end
  return moved
end

-- Records a sale whose money arrived: it settles the character's oldest
-- postings of that item name and unit price, splitting one when only part
-- of it sold. When they have too few units open, a guessed return on one
-- of them moves to another open posting of the item (moveGuessed): the
-- return was the other's, since this one sold. An item's auction sells
-- whole or not at all, so while a posting of several auctions holds a
-- guessed return, the sale leaves its units pending a cancel for last.
local function recordSale(self, take, now)
  local mail = take.mail
  local net = math.max(0, (mail.bid or 0) - (mail.consignment or 0))
  local event = {
    kind = SOLD, character = take.character, name = mail.name, quantity = mail.quantity,
    received = net, at = now, matched = 0,
  }
  local left = mail.quantity
  local function settle(posting, spareCancelled)
    local free = openUnits(posting)
    if spareCancelled and posting.guessedReturns and auctionUnits(posting) < posting.quantity then
      free = free - cancelsPending(posting)
    end
    local units = math.min(left, free)
    if units > 0 then
      local received = part(net, mail.quantity, event.matched, units)
      addToShares(posting, SOLD, units, received)
      posting.received = posting.received + received
      posting.sold = posting.sold + units
      markSettled(posting, now)
      event.matched = event.matched + units
      event.itemID, event.link = event.itemID or posting.itemID, event.link or posting.link
      left = left - units
    end
  end
  local fitting = {}
  for _, posting in ipairs(self:saved().postings) do
    if posting.character == take.character and posting.name == mail.name and priceFits(posting, mail) then
      table.insert(fitting, posting)
      settle(posting, true)
    end
  end
  for _, posting in ipairs(fitting) do
    if left > 0 and posting.guessedReturns then
      moveGuessed(self, posting, left, now)
      settle(posting, true)
    end
  end
  for _, posting in ipairs(fitting) do
    settle(posting, false)
  end
  return addEvent(self, event)
end

-- Records an expired or cancelled auction that came back: its units go
-- back to the character's open postings of the item, in the order
-- returnTargets gives, each taking no more than it has room for. A
-- posting of one auction comes back in one mail, so a cancelled mail
-- holding more of the item than such a posting has pending (stillInMail)
-- is not its cancel.
local function recordReturn(self, take, now)
  local mail = take.mail
  local inMail = stillInMail(self, mail)
  if mail.mailTake ~= nil then
    local recorded = self.mailLoots[mail.mailTake] or { units = 0 }
    recorded.units, recorded.at = recorded.units + mail.quantity, now
    self.mailLoots[mail.mailTake] = recorded
  end
  local event = {
    kind = mail.kind, character = take.character, name = mail.name, itemID = mail.itemID,
    link = mail.link, quantity = mail.quantity, at = now, matched = 0,
  }
  local left = mail.quantity
  local targets = returnTargets(self:saved().postings, take.character, function(posting)
    return (mail.itemID ~= nil and posting.itemID == mail.itemID)
      or (mail.itemID == nil and posting.name == mail.name)
  end, mail.kind, now, inMail)
  for _, target in ipairs(targets) do
    local posting = target.posting
    local units = math.min(left, room(target))
    if target.named and inMail and auctionUnits(posting) >= posting.quantity
      and inMail > cancelsPending(posting) then
      units = 0
    end
    if units > 0 then
      creditReturn(posting, mail.kind, units, now, target, inMail)
      event.matched = event.matched + units
      event.link = event.link or posting.link
      event.name = event.name or posting.name
      left = left - units
    end
  end
  return addEvent(self, event)
end

-- The money a seller's mail holds: the header's, or else the sale price
-- and the deposit back, less the AH cut.
local function mailMoney(mail)
  if isCopper(mail.money) and mail.money > 0 then
    return mail.money
  end
  return (mail.bid or 0) + (mail.deposit or 0) - (mail.consignment or 0)
end

-- A change in the character's money: a fall at the auction house may be
-- a post's deposit; a rise may be a sale's money, taken from the mailbox.
-- delta: whole copper, positive when gained. category: the money category
-- Game/Money.lua gave it. Returns the posting a deposit was tied to, or the
-- sale recorded, or nil.
function Sales:moneyChanged(character, delta, category)
  local now = self.ports.clock.now()
  if type(delta) ~= "number" or delta == 0 then
    return nil
  end
  if delta < 0 then
    lapsePosts(self, now)
    if category == "auction" then
      return depositPaid(self, character, -delta)
    end
    return nil
  end
  lapseTakes(self, now)
  for index, take in ipairs(self.takes) do
    if take.mail.kind == SOLD and take.character == character and mailMoney(take.mail) == delta then
      table.remove(self.takes, index)
      return recordSale(self, take, now)
    end
  end
  return nil
end

local function validMail(mail)
  if type(mail) ~= "table" or not isCount(mail.quantity) then
    return false
  end
  if mail.kind == SOLD then
    return type(mail.name) == "string" and (isCopper(mail.bid) or isCopper(mail.buyout))
  end
  return (mail.kind == EXPIRED or mail.kind == CANCELLED)
    and (type(mail.name) == "string" or isCount(mail.itemID)) and type(mail.signature) == "string"
    and type(mail.inInbox) == "number" and (mail.mailUnits == nil or isCount(mail.mailUnits))
    and (mail.mailTake == nil or type(mail.mailTake) == "string")
end

-- The player took a mail's money or items. mail is one of:
-- - a sale: { kind = "sold", name, quantity, bid, buyout, deposit,
--   consignment, money (the header's, or nil) }, as its invoice says;
-- - an auction that came back: { kind = "expired" | "cancelled", name,
--   itemID, link, quantity, signature, inInbox, mailUnits, mailTake }:
--   signature is how the in-game layer knows the mail, or the attachment
--   taken, without an ID; inInbox how many with that signature the inbox
--   held at the take; mailUnits, optional, the units of the item the mail held at
--   the take, this one's included; mailTake, optional, names one loot of
--   the mail's item: its takes, one for each stack, share the name and
--   the mail's units, and each is read as holding the mail's units less
--   what the loot's takes recorded before it (stillInMail), whichever
--   stack left first.
-- mail.take, optional, names the take: a take with the same name as one
-- still waiting is the same take again, as when an addon asks twice
-- before the server answers, and is ignored.
--
-- A take is only a request. A sale counts once its money arrives
-- (Sales:moneyChanged): money can only be taken once, so however often
-- the take is asked for, it counts once. An auction that came back counts
-- once its mail leaves the inbox (Sales:inboxChanged). True, or nil and a
-- reason.
function Sales:mailTaken(character, mail)
  if type(character) ~= "string" or not validMail(mail) then
    return nil, "That mail can't be read."
  end
  local now = self.ports.clock.now()
  lapseTakes(self, now)
  for _, take in ipairs(self.takes) do
    if mail.take ~= nil and take.mail.take == mail.take and take.character == character then
      return true
    end
  end
  table.insert(self.takes, { character = character, mail = mail, at = now, inInbox = mail.inInbox })
  return true
end

-- The inbox changed. countOf(signature) is how many of its mails have that
-- signature now. Each take of an auction that came back whose mail has
-- gone, the oldest first, counts once. Returns the events recorded.
function Sales:inboxChanged(countOf)
  local now = self.ports.clock.now()
  lapseTakes(self, now)
  local recorded, counts = {}, {}
  local index = 1
  while index <= #self.takes do
    local take = self.takes[index]
    local signature = take.mail.signature
    if take.mail.kind ~= SOLD then
      counts[signature] = counts[signature] or countOf(signature)
      if counts[signature] < take.inInbox then
        table.remove(self.takes, index)
        table.insert(recorded, recordReturn(self, take, now))
        -- One mail of that signature is accounted for: later takes of it
        -- made while it was still in the inbox count from one fewer. A
        -- take made after it had left already counted without it.
        for _, later in ipairs(self.takes) do
          if later.mail.signature == signature and later.inInbox >= take.inInbox then
            later.inInbox = later.inInbox - 1
          end
        end
      else
        index = index + 1
      end
    else
      index = index + 1
    end
  end
  return recorded
end

-- When an owned auction row ends, or nil when it doesn't say.
local function rowEnd(row, now)
  if type(row.timeLeftSeconds) == "number" and row.timeLeftSeconds >= 0 then
    return now + math.floor(row.timeLeftSeconds)
  end
  return nil
end

-- The later of two times, either of which may be nil.
local function later(a, b)
  if a == nil or (b ~= nil and b > a) then
    return b
  end
  return a
end

-- The owned auctions, as the client listed them when the player, or
-- another addon, opened them: rows = { { auctionID, itemID, active,
-- timeLeftSeconds }, ... }, timeLeftSeconds nil when the client doesn't
-- say. Each open posting of the character still listed is marked as seen
-- now, by its auction IDs, or, for a posting with none, by its item: by the
-- auctions of it that are no other posting's and don't end after it can. It
-- keeps when its auction ends, when the rows say; and an auction shown well
-- after the player asked to cancel it was not cancelled.
function Sales:ownedAuctions(character, rows)
  local now, postings = self.ports.clock.now(), self:saved().postings
  local ofPosting, activeIDs, others = {}, {}, {}
  for _, posting in ipairs(postings) do
    for _, auctionID in ipairs(posting.character == character and posting.auctionIDs or {}) do
      ofPosting[auctionID] = true
    end
  end
  for _, row in ipairs(rows or {}) do
    if row.active then
      local active = { itemID = row.itemID, ends = rowEnd(row, now) }
      if row.auctionID ~= nil then
        activeIDs[row.auctionID] = active
      end
      if row.auctionID == nil or not ofPosting[row.auctionID] then
        table.insert(others, active)
      end
    end
  end
  for _, posting in ipairs(postings) do
    if posting.character == character and openUnits(posting) > 0 then
      local shown, ends = 0, nil
      if posting.auctionIDs then
        for _, auctionID in ipairs(posting.auctionIDs) do
          local active = activeIDs[auctionID]
          if active then
            shown, ends = shown + 1, later(ends, active.ends)
          end
        end
        local cancelledAt = posting.cancelledAt or posting.cancelAskedAt or 0
        if shown > 0 and cancelsPending(posting) > 0 and now - cancelledAt > CANCEL_WINDOW then
          local left = math.min(cancelsPending(posting), openUnits(posting) - shown * auctionUnits(posting))
          posting.cancelUnits, posting.cancelAskedAt = left > 0 and left or nil, nil
        end
      else
        local last = endByDuration(posting) + AFTER_END
        for _, active in ipairs(others) do
          if active.itemID == posting.itemID and (active.ends == nil or active.ends <= last) then
            shown, ends = shown + 1, later(ends, active.ends)
          end
        end
      end
      if shown > 0 then
        posting.seenListedAt = now
        posting.endsAt = ends or posting.endsAt
      end
    end
  end
end

-- Whether a posting or an event is of the character, or of any when
-- character is nil.
local function ofCharacter(record, character)
  return character == nil or record.character == character
end

-- The open postings, of the character or of every character when it is
-- nil, with the units of each that are up (`up` true) or whose auctions are
-- over (`up` false), newest first. Copies.
local function openPostings(self, character, up)
  local now = self.ports.clock.now()
  local list = {}
  local postings = self:saved().postings
  for index = #postings, 1, -1 do
    local posting = postings[index]
    local over = awaitingUnits(posting, now)
    local units = up and openUnits(posting) - over or over
    if ofCharacter(posting, character) and units > 0 then
      local ends, isUnknown = endOf(posting)
      -- Over before the posting's end.
      local isCancelled = not up and now < ends
      if isCancelled then
        ends, isUnknown = posting.cancelledAt or posting.cancelAskedAt or posting.postedAt, false
      end
      table.insert(list, {
        id = posting.id,
        character = posting.character,
        itemID = posting.itemID,
        link = posting.link,
        name = posting.name,
        quantity = units,
        unitPrice = posting.unitPrice,
        postedAt = posting.postedAt,
        endsAt = ends,
        endIsRead = posting.endsAt ~= nil and not isUnknown,
        endIsUnknown = isUnknown or nil,
        cancelled = isCancelled or nil,
        auctions = math.ceil(units / auctionUnits(posting)),
        seenListedAt = posting.seenListedAt,
        estimate = posting.estimate,
      })
    end
  end
  return list
end

-- Every open posting whose auction can still be up, of the character or
-- of every character when it is nil, newest first: { id, character,
-- itemID, link, name, quantity (units still listed), unitPrice, postedAt,
-- endsAt, endIsRead (whether the owned auctions gave that end; else it is
-- worked out from the duration), endIsUnknown (true when they showed it still
-- up after its end; else nil), auctions (how many auctions those units are),
-- seenListedAt, estimate } each. Copies. For the Sales section and the net
-- worth of listings. A posting is up until its auction ends (see endOf), less
-- the units of its auctions that the player cancelled.
function Sales:openListings(character)
  return openPostings(self, character, true)
end

-- Every open posting whose auction has ended, sold, expired or cancelled,
-- and whose mail the player has not taken yet, shaped as openListings'. One
-- with auctions still up is here with the units of those cancelled alone:
-- `cancelled` is true then, and endsAt when the player cancelled the last.
-- Not in net worth as a listing: what it became is in the mail, as money,
-- which net worth counts once Kezan sees the inbox, or items.
function Sales:awaitingMail(character)
  return openPostings(self, character, false)
end

-- Every sale, expiry and cancellation kept, of the character or of every
-- character when it is nil, newest first. Copies.
function Sales:recentEvents(character)
  local list = {}
  local events = self:saved().events
  for index = #events, 1, -1 do
    local event = events[index]
    if ofCharacter(event, character) then
      local copy = {}
      for field, value in pairs(event) do
        copy[field] = value
      end
      table.insert(list, copy)
    end
  end
  return list
end

-- The deposit lost with a posting's units that expired or were cancelled,
-- in copper: their part of what the post cost, since the auction house
-- gives a deposit back only with a sale. Then how many units that is, 0
-- when the deposit isn't known.
local function lostDeposit(posting)
  local returned = posting.expired + posting.cancelled
  if returned == 0 or not posting.deposit then
    return 0, 0
  end
  return part(posting.deposit, posting.quantity, 0, returned), returned
end

-- How a posting's auctions ended, counted in auctions rather than units,
-- so that one post of 200 is one sale and not 200: sold, expired and
-- cancelled; nil while any of its units is open, since what sells first
-- would count before what expires. An item's post makes one auction for
-- each stack, which sells whole or not at all. A commodity's post is one
-- auction, which can sell in part: it counts as the share of it that sold,
-- so 150 of 200, the rest expired, is 0.75 sold and 0.25 expired. One the
-- player cancelled counts as cancelled alone, whatever sold of it before:
-- it doesn't tell how much would have. Its units sold still count wherever
-- units do (addPostingTotals).
--
-- The shares are fractions a number can't hold exactly, and neither is
-- their sum: 0.05 and 0.95 of three auctions come to just under 3. So what
-- is added up of them, the archive's too, is read through wholeSum alone.
local function auctionsEnded(posting)
  if openUnits(posting) > 0 then
    return nil
  end
  local units = auctionUnits(posting)
  if units < posting.quantity then
    return posting.sold / units, posting.expired / units, posting.cancelled / units
  end
  if posting.cancelled > 0 then
    return 0, 0, 1
  end
  return posting.sold / units, posting.expired / units, 0
end

-- A sum of auctionsEnded's shares without what adding them up was off by:
-- whole where the auctions are whole, and the same in whatever order they
-- were added, or folded away.
local SUM_STEPS = 1e9

local function wholeSum(sum)
  return math.floor(sum * SUM_STEPS + 0.5) / SUM_STEPS
end

-- Adds a posting's ended auctions to an item's terms: auctionsSold,
-- auctionsExpired, auctionsCancelled and auctionsInPart, how many of them
-- sold in part.
local function addAuctionsEnded(totals, posting)
  local sold, expired, cancelled = auctionsEnded(posting)
  if sold then
    totals.auctionsSold = (totals.auctionsSold or 0) + sold
    totals.auctionsExpired = (totals.auctionsExpired or 0) + expired
    totals.auctionsCancelled = (totals.auctionsCancelled or 0) + cancelled
    totals.auctionsInPart = (totals.auctionsInPart or 0) + (sold % 1 ~= 0 and 1 or 0)
  end
end

-- Adds one posting's totals to an item's.
local function addPostingTotals(totals, posting)
  totals.itemID = totals.itemID or posting.itemID
  totals.link = totals.link or posting.link
  totals.posted = (totals.posted or 0) + posting.quantity
  totals.sold = (totals.sold or 0) + posting.sold
  totals.expired = (totals.expired or 0) + posting.expired
  totals.cancelled = (totals.cancelled or 0) + posting.cancelled
  totals.received = (totals.received or 0) + posting.received
  local copper, units = lostDeposit(posting)
  totals.lostDeposit = (totals.lostDeposit or 0) + copper
  totals.lostDepositUnits = (totals.lostDepositUnits or 0) + units
  if posting.estimate then
    totals.estimated = (totals.estimated or 0) + posting.estimate * posting.sold
    totals.estimatedUnits = (totals.estimatedUnits or 0) + posting.sold
  end
  -- A posting kept before base estimates has only its estimate, which a
  -- rule may have set. One posted while the item had no value (0) has no
  -- base estimate to measure a realised rule on.
  local base = posting.baseEstimate or posting.estimate
  if base and base > 0 then
    totals.baseEstimated = (totals.baseEstimated or 0) + base * posting.sold
    totals.baseEstimatedUnits = (totals.baseEstimatedUnits or 0) + posting.sold
    totals.baseReceived = (totals.baseReceived or 0) + posting.received
  end
end

-- Adds one posting kept to an item's totals, with its units awaiting mail.
local function addPosting(totals, posting, now)
  addPostingTotals(totals, posting)
  totals.awaiting = (totals.awaiting or 0) + awaitingUnits(posting, now)
end

-- An archived item's totals with what its units with a base estimate
-- brought settled. One archived before baseReceived was kept can't tell
-- that unless all its units sold had a base estimate; otherwise its base
-- estimate is left out, so that a realised rule is measured only on units
-- that have both. Changes `archived`, so that a posting archived into it
-- later adds to settled totals.
local function settleArchived(archived)
  if archived.baseReceived == nil and archived.baseEstimatedUnits ~= nil then
    if archived.baseEstimatedUnits == (archived.sold or 0) then
      archived.baseReceived = archived.received or 0
    else
      archived.baseEstimated, archived.baseEstimatedUnits = nil, nil
    end
  end
  return archived
end

-- Adds one item's totals to another's.
local function addTotals(totals, others)
  for field, value in pairs(others) do
    if type(value) == "number" and field ~= "itemID" then
      totals[field] = (totals[field] or 0) + value
    elseif totals[field] == nil then
      totals[field] = value
    end
  end
end

-- Adds archived item totals to an item's.
local function addArchived(totals, archived)
  addTotals(totals, archived)
  totals.lost = (totals.lost or 0) + lostOf(archived, archived.posted)
end

-- Item totals, added up from the archive and the postings, as the Sales
-- section and the item page read them (Sales:itemTotals).
local function totalsRow(totals)
  local sold, expired = totals.sold or 0, totals.expired or 0
  local returned = expired + (totals.cancelled or 0)
  local baseSold = totals.baseEstimatedUnits or 0
  return {
    name = totals.name,
    itemID = totals.itemID,
    link = totals.link,
    posted = totals.posted or 0,
    sold = sold,
    expired = expired,
    cancelled = totals.cancelled or 0,
    lost = totals.lost or 0,
    open = (totals.posted or 0) - sold - returned - (totals.lost or 0),
    awaiting = totals.awaiting or 0,
    received = totals.received or 0,
    lostDeposit = totals.lostDeposit or 0,
    lostDepositUnits = totals.lostDepositUnits or 0,
    sellThrough = (sold + expired > 0) and sold / (sold + expired) or nil,
    realisedUnit = sold > 0 and math.floor((totals.received or 0) / sold) or nil,
    estimateUnit = (totals.estimatedUnits or 0) > 0 and math.floor(totals.estimated / totals.estimatedUnits)
      or nil,
    baseEstimateUnit = baseSold > 0 and math.floor(totals.baseEstimated / baseSold) or nil,
    baseSold = baseSold,
    baseRealisedUnit = baseSold > 0 and math.floor((totals.baseReceived or 0) / baseSold) or nil,
  }
end

local function byReceived(a, b)
  if a.received ~= b.received then
    return a.received > b.received
  elseif a.name ~= b.name then
    return a.name < b.name
  elseif a.itemID ~= b.itemID then
    return (a.itemID or 0) < (b.itemID or 0)
  end
  return a.itemIDs == nil and b.itemIDs ~= nil
end

-- Archived totals of a name, of the character or of every character when it
-- is nil: calls visit(name, archived, told) for each, `archived` every unit
-- folded away under that name and `told` those told apart by item ID, {
-- [itemID] = <item totals> }.
local function eachArchived(saved, character, visit)
  local byID = saved.archive.itemsByID or {}
  for archivedCharacter, items in pairs(saved.archive.items) do
    if character == nil or archivedCharacter == character then
      for name, archived in pairs(items) do
        visit(name, settleArchived(archived), (byID[archivedCharacter] or {})[name] or {})
      end
    end
  end
end

-- What is left of the archived totals of a name without those told apart by
-- item ID: what a version before 0.6.0 folded away. Nil when nothing is.
local function untold(archived, told)
  local rest = {}
  for field, value in pairs(archived) do
    rest[field] = value
    for _, totals in pairs(type(value) == "number" and field ~= "itemID" and told or {}) do
      rest[field] = math.max(0, rest[field] - (totals[field] or 0))
    end
  end
  return (rest.posted or 0) > 0 and rest or nil
end

-- Item totals as Sales:itemTotals gives them, but a row for each item ID and
-- name, as two items can have one name: for the item page and its search.
-- What an older version folded away is known by its name alone. It is that
-- item's while Kezan knows no other of the name; otherwise it can be either's,
-- and is a row of its own with no unit in another: itemIDs, { [itemID] = true
-- }, is the items of the name then, and nil in every other row.
function Sales:itemTotalsByID(character)
  local saved, now = self:saved(), self.ports.clock.now()
  local byName, rests, known = {}, {}, {}
  local function totalsOf(name, itemID)
    byName[name] = byName[name] or {}
    byName[name][itemID] = byName[name][itemID] or { name = name, itemID = itemID }
    return byName[name][itemID]
  end
  local function know(name, itemID)
    known[name] = known[name] or {}
    if itemID ~= nil then
      known[name][itemID] = true
    end
  end
  eachArchived(saved, character, function(name, archived, told)
    for itemID, totals in pairs(told) do
      know(name, itemID)
      addArchived(totalsOf(name, itemID), totals)
    end
    local rest = untold(archived, told)
    if rest then
      know(name, rest.itemID)
      rests[name] = rests[name] or { name = name }
      addArchived(rests[name], rest)
    end
  end)
  for _, posting in ipairs(saved.postings) do
    if ofCharacter(posting, character) then
      know(posting.name, posting.itemID)
      addPosting(totalsOf(posting.name, posting.itemID), posting, now)
    end
  end

  local list = {}
  for name, rest in pairs(rests) do
    local itemID = next(known[name])
    if itemID ~= nil and next(known[name], itemID) == nil then
      -- `lost` was worked out when it was archived: added as it is.
      addTotals(totalsOf(name, itemID), rest)
    else
      local row = totalsRow(rest)
      row.itemIDs = known[name]
      table.insert(list, row)
    end
  end
  for _, items in pairs(byName) do
    for _, totals in pairs(items) do
      table.insert(list, totalsRow(totals))
    end
  end
  table.sort(list, byReceived)
  return list
end

-- Per item, by name, of the character or of every character when it is
-- nil: { name, itemID, link, posted, sold, expired, cancelled, lost, open,
-- awaiting, received, lostDeposit, lostDepositUnits, sellThrough, realisedUnit,
-- estimateUnit, baseEstimateUnit, baseSold, baseRealisedUnit } each. lost
-- is the units archived open (lostOf), open the units still open in the
-- postings kept, and awaiting how many of those are up no more
-- (Sales:awaitingMail). lostDeposit is what the deposits of the units expired and
-- cancelled cost, and lostDepositUnits how many of those units it is
-- known for: fewer than expired and cancelled together when a deposit
-- wasn't seen, or was archived before it was counted. sellThrough
-- is sold over sold plus expired, from 0 to 1, nil before either;
-- realisedUnit what a unit sold brought, net of the AH cut; estimateUnit
-- Kezan's item value at posting, over the units sold with one, and
-- baseEstimateUnit the same with no item rule; baseSold the units sold
-- with a base estimate and baseRealisedUnit what each of those brought,
-- which a realised rule is measured on (ItemRules.realisedPercent). Each
-- unit figure is whole copper, nil with none sold. Most received first,
-- then by name. Two items can have one name: their units are in one row, whose
-- itemID and link are the first's, and as a rule is of an item ID, the three
-- base figures are then of that item alone (Sales:itemTotalsByID).
function Sales:itemTotals(character)
  local saved, now = self:saved(), self.ports.clock.now()
  local byName, shared = {}, {}
  local function totalsOf(name, itemID)
    byName[name] = byName[name] or { name = name, itemID = itemID }
    if itemID ~= byName[name].itemID then
      shared[name] = true
    end
    return byName[name]
  end
  eachArchived(saved, character, function(name, archived, told)
    addArchived(totalsOf(name, archived.itemID), archived)
    for itemID in pairs(told) do
      totalsOf(name, itemID)
    end
  end)
  for _, posting in ipairs(saved.postings) do
    if ofCharacter(posting, character) then
      addPosting(totalsOf(posting.name, posting.itemID), posting, now)
    end
  end

  local own = {}
  for _, row in ipairs(next(shared) and self:itemTotalsByID(character) or {}) do
    if not row.itemIDs and shared[row.name] and row.itemID == byName[row.name].itemID then
      own[row.name] = row
    end
  end
  local list = {}
  for name, totals in pairs(byName) do
    local row = totalsRow(totals)
    if shared[name] then
      local base = own[name] or { baseSold = 0 }
      row.baseSold, row.baseEstimateUnit, row.baseRealisedUnit = base.baseSold, base.baseEstimateUnit,
        base.baseRealisedUnit
    end
    table.insert(list, row)
  end
  table.sort(list, byReceived)
  return list
end

-- Adds what a posting was posted for to an item's terms, unless they have
-- it from a later one: a posting is pruned by when it was settled, so one
-- can be folded away before an older one.
local function addTerms(terms, posting)
  local duration, at = posting.duration, posting.postedAt or 0
  if not duration then
    return
  end
  if at >= (terms.at or 0) then
    terms.duration, terms.at = duration, at
  end
  terms.deposits = terms.deposits or {}
  local last = terms.deposits[duration]
  if isCount(posting.deposit) and (not last or at >= last.at) then
    terms.deposits[duration] = { copper = posting.deposit, quantity = posting.quantity, at = at }
  end
end

-- What the player's own auctions say of each item, by item ID, for the
-- bag plan's chance to sell and deposit (Core/BagPlan.lua), every
-- character's together: { [itemID] = { sold, expired, cancelled, finished,
-- inPart, duration, deposits } }.
-- - sold, expired, cancelled: auctions, not units (auctionsEnded). Items
--   archived before auctions were counted have none.
-- - finished: sold plus expired, a whole number. A cancelled auction is
--   left out of both, also one that sold in part before: it says nothing
--   about whether the item would have sold.
-- - inPart: true when any of them sold in part, so that `sold` counts
--   shares of auctions and not auctions that sold.
-- - duration: the duration index of the last posting of it, folded away or
--   not, or nil when unknown;
-- - deposits[duration] = { copper, quantity }: the deposit of its last
--   posting for that duration whose deposit was seen, and its units.
-- One pass over the postings, so ask once for a whole plan.
function Sales:auctionRecord()
  local saved = self:saved()
  local records = {}
  local function recordOf(itemID)
    local record = records[itemID]
    if not record then
      record = { sold = 0, expired = 0, cancelled = 0, finished = 0, inPart = false, deposits = {} }
      records[itemID] = record
    end
    return record
  end
  local function count(record, totals)
    record.sold = record.sold + (totals.auctionsSold or 0)
    record.expired = record.expired + (totals.auctionsExpired or 0)
    record.cancelled = record.cancelled + (totals.auctionsCancelled or 0)
    record.inPart = record.inPart or (totals.auctionsInPart or 0) > 0
  end
  local terms = {}
  for itemID, archived in pairs(saved.archive.terms or {}) do
    local copy = { duration = archived.duration, at = archived.at, deposits = {} }
    for duration, deposit in pairs(archived.deposits or {}) do
      copy.deposits[duration] = deposit
    end
    terms[itemID] = copy
    count(recordOf(itemID), archived)
  end
  for _, items in pairs(saved.archive.items) do
    for _, archived in pairs(items) do
      if archived.itemID then
        count(recordOf(archived.itemID), archived)
      end
    end
  end
  for _, posting in ipairs(saved.postings) do
    local record = recordOf(posting.itemID)
    local ended = {}
    addAuctionsEnded(ended, posting)
    count(record, ended)
    terms[posting.itemID] = terms[posting.itemID] or {}
    addTerms(terms[posting.itemID], posting)
  end
  for _, record in pairs(records) do
    record.finished = wholeSum(record.sold + record.expired)
    record.sold, record.expired = wholeSum(record.sold), wholeSum(record.expired)
    record.cancelled = wholeSum(record.cancelled)
    -- One archived before inPart was counted says so by its share alone.
    record.inPart = record.inPart or record.sold % 1 ~= 0
  end
  for itemID, last in pairs(terms) do
    local record = recordOf(itemID)
    record.duration = last.duration
    for duration, deposit in pairs(last.deposits or {}) do
      record.deposits[duration] = { copper = deposit.copper, quantity = deposit.quantity }
    end
  end
  return records
end

-- A session's looted item values for each item ID, from a session
-- detail's items ({ link, quantity, itemValue } each): the value of all
-- the units of one ID, under however many links, and how many there are,
-- as { value, quantity }. Re-pricing keeps these as the values at stop
-- (Core/Repricing.lua).
function Sales.lootValues(items)
  local values = {}
  for _, item in ipairs(items or {}) do
    local itemID = item.link and ns.ItemLinks.itemID(item.link)
    if itemID and item.quantity and item.itemValue then
      local entry = values[itemID] or { value = 0, quantity = 0 }
      values[itemID] = entry
      entry.value = entry.value + item.quantity * item.itemValue
      entry.quantity = entry.quantity + item.quantity
    end
  end
  return values
end

-- Estimated versus sold for one session, computed when asked, from the
-- postings tied to it and its item values at stop: character and id
-- name the session, items are its detail's items, and stopValues, nil
-- unless it was re-priced, the values it had at stop (Sales.lootValues),
-- which then stand instead of its items' values; repricedAt, its detail's,
-- nil unless it was re-priced. Returns { listed, sold, expired, cancelled,
-- lost, open, awaiting, received, estimate, items } or nil when no posting is
-- tied to it: lost is the units archived open (lostOf), never still open;
-- awaiting how many of those open are up no more (Sales:awaitingMail), of
-- a posting with some still up the oldest share's first, as they come back;
-- received is what its units sold brought, net of the AH cut; estimate
-- what the session valued those units at, nil when its values at stop are
-- unknown, as for a session re-priced before stopValues were kept
-- (StoredSession.stopValuesKnown); items the same counts per item ID.
-- Deposits are not in it: the ledger counts them as auction house
-- spending.
function Sales:sessionFigures(character, id, items, stopValues, repricedAt)
  local saved = self:saved()
  local key, now = Sales.sessionKey(character, id), self.ports.clock.now()
  local byItem = {}
  for itemID, archived in pairs(saved.archive.sessions[key] or {}) do
    byItem[itemID] = byItem[itemID] or {}
    addOutcome(byItem[itemID], archived)
    byItem[itemID].lost = (byItem[itemID].lost or 0) + lostOf(archived, archived.listed)
  end
  for _, posting in ipairs(saved.postings) do
    local over = awaitingUnits(posting, now)
    eachShare(posting, function(share, outcome)
      local awaiting = math.min(over, shareOpen(share))
      over = over - awaiting
      if share.session == key then
        local total = byItem[posting.itemID] or {}
        byItem[posting.itemID] = total
        addOutcome(total, outcome)
        total.awaiting = (total.awaiting or 0) + awaiting
      end
    end)
  end
  if next(byItem) == nil then
    return nil
  end

  local values
  if ns.StoredSession.stopValuesKnown({ repricedAt = repricedAt, stopValues = stopValues }) then
    values = stopValues or Sales.lootValues(items)
  end
  local figures = {
    listed = 0, sold = 0, expired = 0, cancelled = 0, lost = 0, awaiting = 0, received = 0, items = {},
  }
  figures.estimate = values and 0 or nil
  for itemID, total in pairs(byItem) do
    if values then
      local loot = values[itemID]
      local estimate = 0
      if loot and loot.quantity > 0 then
        estimate = math.floor(loot.value * total.sold / loot.quantity + 0.5)
      end
      total.estimate = estimate
      figures.estimate = figures.estimate + estimate
    end
    total.lost, total.awaiting = total.lost or 0, total.awaiting or 0
    total.open = total.listed - total.sold - total.expired - total.cancelled - total.lost
    figures.items[itemID] = total
    for _, field in ipairs({ "listed", "sold", "expired", "cancelled", "lost", "awaiting", "received" }) do
      figures[field] = figures[field] + total[field]
    end
  end
  figures.open = figures.listed - figures.sold - figures.expired - figures.cancelled - figures.lost
  return figures
end

-- Folds a posting into the archive before it is pruned.
local function archive(saved, posting)
  eachShare(posting, function(share, outcome)
    local sessionItems = saved.archive.sessions[share.session] or {}
    saved.archive.sessions[share.session] = sessionItems
    sessionItems[posting.itemID] = sessionItems[posting.itemID] or {}
    addOutcome(sessionItems[posting.itemID], outcome)
  end)
  local items = saved.archive.items[posting.character] or {}
  saved.archive.items[posting.character] = items
  items[posting.name] = settleArchived(items[posting.name] or {})
  addPostingTotals(items[posting.name], posting)
  local byID = saved.archive.itemsByID or {}
  saved.archive.itemsByID = byID
  local names = byID[posting.character] or {}
  byID[posting.character] = names
  local told = names[posting.name] or {}
  names[posting.name] = told
  told[posting.itemID] = told[posting.itemID] or {}
  addPostingTotals(told[posting.itemID], posting)
  local terms = saved.archive.terms or {}
  saved.archive.terms = terms
  terms[posting.itemID] = terms[posting.itemID] or {}
  addTerms(terms[posting.itemID], posting)
  addAuctionsEnded(terms[posting.itemID], posting)
end

-- Prunes what is older than 90 days: postings settled that long ago, and
-- postings made that long ago, which nothing can settle any more (an
-- auction lasts a day at most and its mail thirty), are folded into the
-- archive, so that session figures and item totals keep them; events that old are
-- dropped. Returns how many postings and events were pruned.
function Sales:prune()
  local saved = self:saved()
  local cutoff = self.ports.clock.now() - KEEP_DAYS * SECONDS_PER_DAY
  local kept, pruned = {}, 0
  for _, posting in ipairs(saved.postings) do
    if (posting.settledAt or posting.postedAt) < cutoff then
      archive(saved, posting)
      pruned = pruned + 1
    else
      table.insert(kept, posting)
    end
  end
  saved.postings = kept
  local events = {}
  for _, event in ipairs(saved.events) do
    if event.at >= cutoff then
      table.insert(events, event)
    else
      pruned = pruned + 1
    end
  end
  saved.events = events
  return pruned
end

ns.Sales = Sales
