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
--   inbox = { [character] = ... } or nil, when each mail still in the inbox was
--                                    first seen (Core/Sightings.lua)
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
--   auctionPrice = <copper or nil>, what was asked for each of them, whole:
--                                    unitPrice is rounded for a stack; nil on
--                                    postings kept before it was
--   pricedBy = "unit", "buyout" or "bid", or nil: what that price is: a
--                                    commodity's, an item's buyout, or the
--                                    opening bid of one posted for bids alone;
--                                    nil on postings kept before it was
--   openingBid = <copper or nil>,   the opening bid of an auction with a buyout,
--                                    if it had one
--   seenUp = { at, auctions } or nil, how many of its auctions they showed
--                                    up then, by ID, without those the
--                                    player had just asked to cancel
--   seenBefore = { { at, auctions }, ... } or nil, the last look that showed
--                                    each higher number of them, oldest first
--   unseenAt = <s or nil>,          the first look at the whole inbox well after
--                                    its end that showed no mail of its item: a
--                                    mail first seen later is not of it
--   cancels = { { id, at }, ... } or nil, its auctions the player asked to
--                                    cancel, oldest first; id nil on those
--                                    kept by a version before 0.6.0
--   mails = { { kind, units, of, at, last, name, isFull, isPart, bid,
--             buyout, received }, ... } or nil, the mails counted on it
--                                    (Settling.putOn). Which posting a mail is
--                                    of can change with later mail
--                                    (Core/Settling.lua, which keeps these
--                                    three); units counted with no mail kept
--                                    are from a version before 0.6.0, which
--                                    kept cancelUnits, cancelAskedAt and
--                                    guessedReturns instead: they are read
--                                    once (Settling.readOld)
-- }
-- `shares` ties the posting to the sessions that looted its units, oldest
-- session first; units in no share are unattributed (bought, crafted, or
-- from before Kezan). A share is
-- { session = <sessionKey>, units = <n>, sold, expired, cancelled = <units>,
--   received = <copper> }:
-- its own counters, worked out from the posting's whenever a mail is counted
-- on it or taken off (countShares): the units sold are the oldest sessions',
-- then those expired, then those cancelled, and the unattributed units are
-- last. So a partial sale settles the oldest session's units first, whichever
-- of the posting's mails was taken first.
-- Postings saved before shares kept counters are given them once.
--
-- An event is one sale, expiry or cancellation, as its mail said, kept for
-- the Sales section's recent activity:
-- { kind = "sold" | "expired" | "cancelled", character, name, itemID, link,
--   quantity, received (sold only), at, matched = <units matched to postings>,
--   unitsUnknown = true or nil, when nothing said how many units sold; quantity
--   is 0 then }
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
local Settling, Sightings, Takes = ns.Settling, ns.Sightings, ns.Takes

local Sales = {}
Sales.__index = Sales

-- How long, in seconds, a post waits for the auction house to confirm it:
-- the auction created, or the deposit paid. A post asked to be confirmed
-- (a price warning) waits again from its confirmation.
local POST_WINDOW = 30
-- How long, in seconds, a mail's stacks taken at once can be told to be of one
-- loot, and a mail taken is taken to have been asked for before its event.
local TAKE_WINDOW = 30
-- How often the shares of a posting are looked at, at most, for sessions tied
-- to more than they looted.
local MOST_TRIMS = 50
-- The deposit the auction house charges may be rounded up to a silver.
local DEPOSIT_ROUNDING = 100
-- What the auction house keeps of a sale's price, and how many copper the
-- rounding of that and of the deposit can be off.
local AH_CUT, MONEY_ROUNDING = 0.05, 2
-- How long after an auction is over its mail comes at the latest, in seconds,
-- with an hour to spare: a sale's money comes an hour late. And how long a
-- mail is kept, with a day to spare.
local MAIL_COMES, MAIL_KEPT = 2 * 3600, 31 * 86400
-- Settled postings, and events, are kept this many days.
local KEEP_DAYS = 90
local SECONDS_PER_DAY = 86400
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
  -- Takes of mails waiting for their money or their mail to go.
  sales.takes = Takes.new(function(take, isTaken)
    sales:takeEnded(take, isTaken)
  end)
  -- What was recorded of a returned mail, by the loot that took it
  -- (mail.mailTake): { units, at, mail }, mail as on a posting (mails).
  sales.mailLoots = {}
  -- The returned mail last taken from, as on a posting.
  sales.lastReturn = nil
  -- The postings whose mails to look at again, and not to (Settling.seatAgain).
  sales.lookAgain = { failed = setmetatable({}, { __mode = "k" }), tried = setmetatable({}, { __mode = "k" }) }
  -- By character, the postings with the mails seen counted on them
  -- (withMailSeen, withInbox), until one of either changes (postingsChange).
  sales.withMail, sales.inInbox = {}, {}
  return sales
end

-- To be called by whatever changes a posting's quantities, mails, cancels or
-- looks.
local function postingsChange(self)
  self.withMail, self.inInbox = {}, {}
end

-- An item's name as an auction's mail has it without the count of a stack, which
-- the client writes after it in the subject: "Silk Cloth (20)", or with the
-- brackets of Chinese. Then that count, or nil.
function Sales.withoutCount(name)
  for _, form in ipairs({ "^(.-)%s*%((%d+)%)$", "^(.-)%s*\239\188\136(%d+)\239\188\137$" }) do
    local plain, count = name:match(form)
    if plain and plain ~= "" then
      return plain, tonumber(count)
    end
  end
  return name, nil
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

local openUnits, auctionUnits, endOf = Settling.openUnits, Settling.auctionUnits, Settling.endOf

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

-- Gives the shares of a posting their counters from its totals: its units
-- sold first, then expired, then cancelled, in share order, and the money split
-- by units sold.
local function countShares(posting)
  local start = 0
  local soldTo = posting.sold
  local expiredTo = soldTo + posting.expired
  local cancelledTo = expiredTo + posting.cancelled
  for _, share in ipairs(posting.shares or {}) do
    local last = start + share.units
    share.sold = overlap(start, last, 0, soldTo)
    share.expired = overlap(start, last, soldTo, expiredTo)
    share.cancelled = overlap(start, last, expiredTo, cancelledTo)
    share.received = share.sold > 0
      and part(posting.received, posting.sold, overlap(0, start, 0, soldTo), share.sold) or 0
    start = last
  end
end

-- Whether a share of a posting lacks a counter: one stored before the shares
-- kept them, or damaged since.
local function lacksCounters(posting)
  for _, share in ipairs(posting.shares or {}) do
    if not (share.sold and share.expired and share.cancelled) then
      return true
    end
  end
  return false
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
  if not self.isRead then
    self.isRead = true
    for _, posting in ipairs(saved.postings) do
      if lacksCounters(posting) then
        countShares(posting)
      end
      Settling.readOld(posting, self.ports.clock.now())
    end
    self.sightings = Sightings.new(saved)
    for _, event in ipairs(saved.events) do
      self.sightings:takenAt(event.character, event.at - TAKE_WINDOW)
    end
  end
  return saved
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
-- the copper), the auctions it makes, the whole price of each, what that price
-- is ("unit", "buyout" or "bid") and the opening bid of one with a buyout, or
-- nil; nil when the call can't be read.
function Sales.postedUnits(call)
  if type(call) ~= "table" or not isCount(call.quantity) then
    return nil
  end
  if call.commodity then
    if not isCopper(call.unitPrice) then
      return nil
    end
    return call.quantity, call.unitPrice, 1, call.quantity * call.unitPrice, "unit"
  end
  local stackSize = isCount(call.stackSize) and call.stackSize or 1
  local hasBuyout = isCount(call.buyout)
  local price = hasBuyout and call.buyout or call.bid
  if not isCopper(price) then
    return nil
  end
  return call.quantity * stackSize, math.floor(price / stackSize + 0.5), call.quantity, price,
    hasBuyout and "buyout" or "bid", hasBuyout and isCount(call.bid) and call.bid or nil
end

-- Keeps a confirmed post as a posting.
local function keepPosting(self, post)
  postingsChange(self)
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
    auctionPrice = post.auctionPrice,
    pricedBy = post.pricedBy,
    openingBid = post.openingBid,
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
-- makes; 1 when left out), auctionPrice (the whole price of each, or nil),
-- pricedBy and openingBid (as Sales.postedUnits gives them, or nil),
-- estimate (Kezan's item value per unit, or nil),
-- baseEstimate (the same with no item rule, or nil),
-- expectedDeposit (copper, or nil when unknown) }. It is kept as a posting
-- only once the auction house confirms it: an auction created
-- (Sales:auctionCreated) or its deposit paid (Sales:moneyChanged). moment,
-- optional: the moment of the game's clock, the same for all that one call of
-- the client's does (tellPost). True, or nil and a reason.
function Sales:postStarted(post, moment)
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
  waiting.moment = moment
  table.insert(self.posts, waiting)
  local told = self.toldPost
  self.toldPost = nil
  if told and moment ~= nil and told.moment == moment then
    -- It was of this post, which the client was only now asked for.
    if told.post then
      told.undo()
    end
    told.what(self, waiting)
  end
  return true
end

-- The client says something of the post it was just asked for, before it is
-- known which that is or after: what(self, post) does it, and returns what
-- undoes it. `post` is the one it is of when it comes after.
local function tellPost(self, moment, post, what)
  self.toldPost = nil
  if post and post.moment ~= nil and post.moment == moment then
    what(self, post)
  else
    self.toldPost = { moment = moment, what = what, post = post, undo = post and what(self, post) }
  end
end

local function warn(_, post)
  post.isWarned = true
  return function()
    post.isWarned = nil
  end
end

-- The client warned about a post, such as a price far from the market's: it is
-- not made until the player confirms it (Sales:postConfirmed), and never when
-- they don't. It is the last one asked for.
function Sales:postWarned(moment)
  local last
  for _, post in ipairs(self.posts) do
    last = not post.posting and not post.isWarned and post or last
  end
  tellPost(self, moment, last, warn)
end

-- The player confirmed a post the client asked about, such as a price far
-- from the market's (Sales:postWarned): the post waits again from now, as the
-- last one asked for. A confirmation with no such post waiting is a post of its
-- own.
function Sales:postConfirmed(post)
  if not validPost(post) then
    return nil, "That post can't be read."
  end
  local now = self.ports.clock.now()
  lapsePosts(self, now)
  local own
  for index, waiting in ipairs(self.posts) do
    if not waiting.posting and samePost(waiting, post) and (not own or waiting.isWarned) then
      own = index
    end
  end
  if own then
    local waiting = table.remove(self.posts, own)
    waiting.at, waiting.isWarned = now, nil
    table.insert(self.posts, waiting)
    return true
  end
  return self:postStarted(post)
end

-- The auction house created an auction: it confirms the oldest post still
-- expecting one, which keeps the auction's ID. auctionID may be nil.
-- Returns the posting it confirmed, or nil.
function Sales:auctionCreated(auctionID)
  lapsePosts(self, self.ports.clock.now())
  for _, post in ipairs(self.posts) do
    if post.auctionsLeft > 0 and not post.isWarned then
      post.auctionsLeft = post.auctionsLeft - 1
      local posting = confirmPost(self, post)
      if auctionID ~= nil then
        postingsChange(self)
        posting.auctionIDs = posting.auctionIDs or {}
        table.insert(posting.auctionIDs, auctionID)
      end
      return posting
    end
  end
  return nil
end

-- Ties units of a posting to these sessions, { session = <key>, units } each,
-- beside those it is tied to already.
local function addShares(posting, given)
  for _, more in ipairs(given) do
    local own
    for _, share in ipairs(posting.shares) do
      own = share.session == more.session and share or own
    end
    if own then
      own.units = own.units + more.units
    else
      table.insert(posting.shares, more)
    end
  end
  countShares(posting)
end

-- Units that came back to a session through `posting` are its no more, as they
-- sold, or came back to another: a posting made since may hold them already,
-- or they left the bags. What the session's postings now hold beyond what it
-- looted, less what left it another way, comes off the open units of its
-- newest postings, and last off `posting` itself. There, and on a posting made
-- since, the units go to the sessions `posting` is of that have some free now;
-- else they are unattributed. So a session is never tied to more units than it
-- looted. Whether any units went.
local function trimShares(self, posting, key)
  local character, itemID = posting.character, posting.itemID
  local quantity, ofPosting = nil, {}
  for _, session in ipairs(self.ports.sessions(character, itemID) or {}) do
    local own = Sales.sessionKey(character, ns.StoredSession.id(session))
    quantity = own == key and (session.quantity or 0) or quantity
    for _, share in ipairs(posting.shares) do
      if share.session == own then
        table.insert(ofPosting, session)
      end
    end
  end
  if not quantity then
    return false
  end
  local postings, gone = self:saved().postings, goneOf(self, itemID)
  local function taken()
    return self:unitsTaken(itemID)[itemID] or {}
  end
  local excess, isCut = (taken()[key] or 0) + (gone[key] or 0) - quantity, false
  local function trim(each)
    for _, share in ipairs(each.shares or {}) do
      local most = each == posting and share.units - share.expired - share.cancelled or shareOpen(share)
      local cut = share.session == key and math.min(excess, most) or 0
      if cut > 0 then
        share.units, excess, isCut = share.units - cut, excess - cut, true
        addShares(each, each.id >= posting.id and Sales.allot(ofPosting, character, cut, taken(), gone) or {})
        return
      end
    end
  end
  for index = #postings, 1, -1 do
    local each = postings[index]
    if excess > 0 and each ~= posting and each.itemID == itemID and each.character == character then
      trim(each)
    end
  end
  if excess > 0 then
    trim(posting)
  end
  return isCut
end

-- Makes the changes the seating of a mail asks for (Settling.seat): each mail
-- counts on its posting, and so on the posting's shares.
local function reseat(self, changes)
  local before, order = {}, {}
  local function note(posting)
    if not before[posting] then
      before[posting] = {}
      table.insert(order, posting)
      for index, share in ipairs(posting.shares or {}) do
        before[posting][index] = share.expired + share.cancelled
      end
    end
  end
  for _, change in ipairs(changes.off) do
    note(change.posting)
    Settling.takeOff(change.posting, change.mail)
  end
  for _, change in ipairs(changes.on) do
    note(change.posting)
    Settling.putOn(change.posting, change.mail)
  end
  for _, posting in ipairs(order) do
    countShares(posting)
  end
  table.sort(order, function(a, b) return a.id < b.id end)
  for _, posting in ipairs(order) do
    local isLess = false
    for index, returned in ipairs(before[posting]) do
      local share = posting.shares[index]
      isLess = isLess or share.expired + share.cancelled < returned
    end
    -- Units taken off a share pass what it had back to the next ones, so all
    -- are looked at until none has too many.
    local rounds = 0
    while isLess and rounds < MOST_TRIMS do
      isLess, rounds = false, rounds + 1
      for index = 1, #posting.shares do
        isLess = trimShares(self, posting, posting.shares[index].session) or isLess
      end
    end
  end
end

-- Moves the mails that new evidence of this posting says are of others.
local function seatAgain(self, posting, look)
  Settling.seatAgain(self:saved().postings, posting, self.lookAgain, function(changes)
    reseat(self, changes)
  end, look)
end

-- The player asked the auction house to cancel the auction with this ID
-- (C_AuctionHouse.CancelAuction): the open posting that holds it awaits that
-- auction's cancelled mail from now on. Returns that posting, or nil.
function Sales:auctionCancelled(auctionID)
  if auctionID == nil then
    return nil
  end
  local postings = self:saved().postings
  for _, posting in ipairs(postings) do
    for _, id in ipairs(posting.auctionIDs or {}) do
      if id == auctionID then
        postingsChange(self)
        Settling.cancelAsked(posting, auctionID, self.ports.clock.now())
        seatAgain(self, posting, Settling.newLook())
        return posting
      end
    end
  end
  return nil
end

local function refuse(self, post)
  for index, each in ipairs(self.posts) do
    if each == post then
      table.remove(self.posts, index)
      return function()
        table.insert(self.posts, math.min(index, #self.posts + 1), post)
      end
    end
  end
end

-- The auction house refused a post: the one asked for at this moment, else the
-- oldest not yet confirmed, is dropped.
function Sales:postFailed(moment)
  local first
  for _, post in ipairs(self.posts) do
    if not post.posting and not post.isWarned then
      first = first or post
      first = post.moment ~= nil and post.moment == moment and post or first
    end
  end
  tellPost(self, moment, first, refuse)
end

-- Whether a fall of `copper` can be this post's deposit, `within` as much of
-- what the auction house said; any can when it said nothing.
local function depositFits(post, copper, within)
  local expected = post.expectedDeposit
  return expected == nil and within > 1 or expected ~= nil and math.abs(copper - expected) < within
end

-- Takes `copper` as this post's deposit, which confirms it.
local function takeDeposit(self, post, copper)
  post.depositPaid = true
  local posting = confirmPost(self, post)
  posting.deposit = copper
  return posting
end

-- A fall in the character's money at the auction house: the deposit of
-- the oldest post that has none yet, which it confirms, or of several made one
-- after the other, when it is what they were to cost together: to the copper
-- before about as much. Returns the first posting.
local function depositPaid(self, character, copper)
  local posts = {}
  for _, post in ipairs(self.posts) do
    if not post.depositPaid and not post.isWarned and post.character == character then
      table.insert(posts, post)
    end
  end
  for _, within in ipairs({ 1, DEPOSIT_ROUNDING }) do
    for _, post in ipairs(posts) do
      if depositFits(post, copper, within) then
        return takeDeposit(self, post, copper)
      end
    end
    for first = 1, #posts do
      local sum = 0
      for last = first, #posts do
        sum = sum + (posts[last].expectedDeposit or math.huge)
        if last > first and math.abs(copper - sum) < within then
          -- What rounding adds is the last one's.
          local left, posting = copper, nil
          for index = first, last do
            local own = index == last and left or posts[index].expectedDeposit
            left = left - own
            local each = takeDeposit(self, posts[index], own)
            posting = posting or each
          end
          return posting
        end
      end
    end
  end
  return nil
end

-- A take waits no more: its mail was taken (isTaken), or wasn't. Whether one
-- asked for as the rest of a mail begun was that, recordReturn knows.
function Sales:takeEnded(take, isTaken)
  if take.key and not take.begunAt then
    self.sightings:asked(take.character, take.key, isTaken)
  end
end

-- Forgets what was recorded of loots long done.
local function lapseLoots(self, now)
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

-- Keeps what a mail taken was, once the postings have it.
local function addEvent(self, event)
  postingsChange(self)
  local saved = self:saved()
  table.insert(saved.events, event)
  return event
end

-- What a sale without a readable invoice was of, from its item's name and its
-- money: { units, bid } when only one number of units, at what the postings of
-- that name asked, brings that much; else nil. `count`: the units its subject
-- says, or nil.
local function saleByMoney(postings, take, count)
  local mail, found = take.mail, nil
  if not isCount(mail.money) then
    return nil
  end
  for _, posting in ipairs(postings) do
    if posting.character == take.character and posting.name == mail.name and openUnits(posting) > 0 then
      local units = auctionUnits(posting)
      local isOne = units >= posting.quantity
      local price = posting.auctionPrice or (isOne and posting.unitPrice * units)
      if not posting.deposit or not price then
        return nil
      end
      -- An auction house keeps 5% of the price, and the deposit comes back.
      local each = (price * (1 - AH_CUT) + posting.deposit / (posting.quantity / units)) / units
      local isInUnits = posting.pricedBy == "unit" or posting.pricedBy == nil and isOne
      local whole = isInUnits and 1 or units
      local near = math.floor(mail.money / each / whole + 0.5) * whole
      for sold = math.max(whole, near - whole), math.min(units, near + whole), whole do
        local isIt = math.abs(sold * each - mail.money) <= MONEY_ROUNDING and (count == nil or count == sold)
        local bid = math.floor(price * sold / units + 0.5)
        if isIt and found and (found.units ~= sold or found.bid ~= bid) then
          return nil
        end
        found = isIt and { units = sold, bid = bid } or found
      end
    end
  end
  return found
end

-- What a sale's mail says, for its event and its posting: the units, what they
-- sold for, the buyout and what it brought, net of the AH cut. Without an
-- invoice, what its name and money tell; its units are nil when they don't.
local function saleOf(self, take)
  local mail = take.mail
  if mail.quantity then
    return mail.quantity, mail.bid, mail.buyout, math.max(0, (mail.bid or 0) - (mail.consignment or 0))
  end
  local known = saleByMoney(self:saved().postings, take, mail.count)
  if known then
    return known.units, known.bid, nil, math.floor(known.bid * (1 - AH_CUT) + 0.5)
  end
  return nil, nil, nil, mail.money or 0
end

-- Records a sale that was taken: its units are those of the posting it is
-- seated on, or of several (Settling.seat).
local function recordSale(self, take, now, group)
  local units, bid, buyout, net = saleOf(self, take)
  local event = {
    kind = SOLD, character = take.character, name = take.mail.name, quantity = units or 0,
    received = net, at = now, matched = 0, unitsUnknown = units == nil or nil,
  }
  take.event = event
  if not units then
    return addEvent(self, event)
  end
  local mail = {
    kind = SOLD, units = units, at = take.seenAt or now, last = take.seenAt and now, bid = bid, buyout = buyout,
    received = net,
  }
  local changes = Settling.seat(self:saved().postings, event, mail, group)
  reseat(self, changes)
  for _, change in ipairs(changes.on) do
    if change.mail == mail or change.whole == mail then
      event.matched = event.matched + change.mail.units
      event.itemID, event.link = change.posting.itemID, change.posting.link
      take.mails = take.mails or {}
      table.insert(take.mails, change.mail)
    end
  end
  return addEvent(self, event)
end

-- Takes a sale just recorded back: its money was another's.
local function unrecordSale(self, take)
  postingsChange(self)
  local events = self:saved().events
  for index = #events, 1, -1 do
    if events[index] == take.event then
      table.remove(events, index)
      break
    end
  end
  for _, mail in ipairs(take.mails or {}) do
    local posting = Settling.find(self:saved().postings, take.event, function(each)
      return each == mail
    end)
    if posting then
      Settling.takeOff(posting, mail)
      countShares(posting)
    end
  end
  take.event, take.mails = nil, nil
end

-- The posting a mail begun is on, and that mail, when what it had left are
-- `inMail` units, as many as a returned mail (`taken`) holds now; else nil. Of
-- several it is the one last taken from, by the order they were taken in where
-- the clock says the same second. What a loot that still waits has left is its
-- own, but for `restOf`, the mail the take was asked for as the rest of.
local function begun(self, character, taken, inMail, restOf)
  local from, isWaiting = { character = character, name = taken.name, itemID = taken.itemID }, {}
  for _, take in ipairs(self.takes:waiting()) do
    local loot = take.mail.mailTake ~= taken.mailTake and self.mailLoots[take.mail.mailTake]
    if loot and loot.mail then
      isWaiting[loot.mail] = true
    end
  end
  local function isIt(each)
    return each.kind == taken.kind and each.of ~= nil and each.of > each.units and each.of - each.units == inMail
      and (each.name or taken.name) == taken.name and (each == restOf or not isWaiting[each])
  end
  local postings = self:saved().postings
  local posting, mail = Settling.find(postings, from, function(each)
    return each == self.lastReturn and isIt(each)
  end)
  if not posting then
    posting, mail = Settling.find(postings, from, isIt)
  end
  return posting, mail
end

-- The mail begun that a new loot goes on with though another loot of it still
-- waits, as when the bags were full: the inbox, last seen whole, holds no more
-- mails with as many units as this one than were begun and have that left.
local function goneOnWith(self, character, taken)
  local shown, begunMails, last = 0, 0, nil
  if not self.sightings:isWhole(character) then
    return nil
  end
  for _, mail in ipairs(self.sightings:mails(character)) do
    if mail.kind == taken.kind and mail.name == taken.name and mail.itemID == taken.itemID
      and mail.units == taken.mailUnits then
      shown = shown + 1
    end
  end
  local from = { character = character, name = taken.name, itemID = taken.itemID }
  Settling.find(self:saved().postings, from, function(each)
    local isIt = each.kind == taken.kind and each.of ~= nil and each.of - each.units == taken.mailUnits
      and (each.name or taken.name) == taken.name
    if isIt then
      begunMails = begunMails + 1
      last = (not last or (each.last or each.at) > (last.last or last.at)) and each or last
    end
    return false
  end)
  return shown <= begunMails and last or nil
end

-- Whether a new mail finds no posting, or takes the place of one that finds none:
-- a sale can be on several, its units parted.
local function leavesOneOut(changes, mail)
  local isOn, units = {}, {}
  for _, change in ipairs(changes.on) do
    local of = change.whole or change.mail
    isOn[change.mail], units[of] = true, (units[of] or 0) + change.mail.units
  end
  for _, change in ipairs(changes.off) do
    if (units[change.mail] or 0) < change.mail.units then
      return true
    end
  end
  return not isOn[mail]
end

-- Records an expired or cancelled auction that came back, or one stack of
-- it: the first is seated on a posting (Settling.seat), and the others
-- follow it. They are known by their loot, or else, as when the bags were
-- full, by the units its mail had left, as many as it holds now.
local function recordReturn(self, take, now, group)
  local taken, postings = take.mail, self:saved().postings
  local inMail = stillInMail(self, taken)
  local loot = taken.mailTake ~= nil and self.mailLoots[taken.mailTake] or { units = 0 }
  local event = {
    kind = taken.kind, character = take.character, name = taken.name, itemID = taken.itemID,
    link = taken.link, quantity = taken.quantity, at = now, matched = 0,
  }
  local posting, mail = Settling.find(postings, event, function(each)
    return each == loot.mail
  end)
  if not posting and inMail then
    posting, mail = begun(self, take.character, taken, inMail, take.restOf)
  end
  if posting and mail.units + taken.quantity > math.max(mail.of or 0, mail.units) then
    posting = nil -- more than it held: of another mail like it
  end
  if posting then
    if take.begunAt then
      self.sightings:restTaken(take.character, take.key, mail.last or mail.at)
    end
    Settling.takeMore(posting, mail, taken.quantity, now)
    countShares(posting)
  else
    if take.begunAt then
      -- Another like it was the rest: this one is the first seen of those there.
      take.seenAt = self.sightings:at(take.character, take.key, 1)
      self.sightings:restTaken(take.character, take.key, take.seenAt or now)
    end
    mail = {
      kind = taken.kind, units = taken.quantity, of = inMail, at = take.seenAt or now, last = take.seenAt and now,
      name = taken.name, isFull = taken.isFull or nil,
    }
    local changes = Settling.seat(postings, event, mail, group)
    if inMail and leavesOneOut(changes, mail) then
      -- There can't be one more such mail: it is of one begun that held as much,
      -- whose loot was asked for again under another name.
      local own, begunMail = Settling.find(postings, event, function(each)
        return each.kind == mail.kind and each.of == inMail and each.of - each.units >= mail.units
          and (each.name or mail.name) == mail.name
      end)
      if own then
        Settling.takeMore(own, begunMail, mail.units, now)
        countShares(own)
        posting, mail, changes = own, begunMail, { off = {}, on = {} }
        Settling.seatsUnmoved(group)
      end
    end
    reseat(self, changes)
    for _, change in ipairs(changes.on) do
      posting = change.mail == mail and change.posting or posting
    end
  end
  self.lastReturn = mail
  if taken.mailTake ~= nil then
    self.mailLoots[taken.mailTake] = { units = loot.units + taken.quantity, at = now, mail = mail }
  end
  if posting then
    event.matched, event.link, event.name = taken.quantity, event.link or posting.link, event.name or posting.name
  end
  return addEvent(self, event)
end

-- A change in the character's money: a fall at the auction house may be
-- a post's deposit; a rise may be a sale's money, taken from the mailbox.
-- delta: whole copper, positive when gained. category: the money category
-- Game/Money.lua gave it. One rise can be several sales' money (Core/Takes.lua),
-- and one fall several posts' deposits. Returns the first posting a deposit was
-- tied to, or the first sale recorded, or nil.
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
  local proven, first = self.takes:paid(character, delta, now), nil
  local group = Settling.newGroup(#proven)
  for _, take in ipairs(proven) do
    local event = recordSale(self, take, now, group)
    first = first or event
  end
  return first
end

-- Notes when the mail of a new take was first seen: with the first stack of a
-- loot (mail.mailTake), which the others go by, waiting or recorded. The rest
-- of a mail begun goes by when that was seen.
local function noteSeen(self, take)
  local mail = take.mail
  for _, other in ipairs(mail.mailTake and self.takes:waiting() or {}) do
    if other ~= take and other.mail.mailTake == mail.mailTake then
      take.seenAt, take.restOf = other.seenAt, other.restOf
      return
    end
  end
  if not (mail.mailTake and self.mailLoots[mail.mailTake]) then
    take.key = Sightings.key({
      kind = mail.kind, name = mail.name, itemID = mail.itemID, units = mail.mailUnits or mail.quantity,
      bid = mail.bid, buyout = mail.buyout,
    })
    local _, rest
    if mail.kind ~= SOLD and mail.mailUnits then
      _, rest = begun(self, take.character, mail, mail.mailUnits)
      take.restOf = not rest and goneOnWith(self, take.character, mail) or nil
      rest = rest or take.restOf
    end
    if rest then
      take.begunAt = rest.last or rest.at
    else
      take.seenAt = self.sightings:asks(take.character, take.key)
    end
  end
end

local function validMail(mail)
  if type(mail) ~= "table" then
    return false
  end
  if mail.kind == SOLD then
    return type(mail.name) == "string"
      and (isCount(mail.quantity) and (isCopper(mail.bid) or isCopper(mail.buyout))
        or mail.quantity == nil and type(mail.signature) == "string")
  end
  return isCount(mail.quantity) and (mail.kind == EXPIRED or mail.kind == CANCELLED)
    and (type(mail.name) == "string" or isCount(mail.itemID)) and type(mail.signature) == "string"
    and type(mail.inInbox) == "number" and (mail.mailUnits == nil or isCount(mail.mailUnits))
    and (mail.mailTake == nil or type(mail.mailTake) == "string")
end

-- The player took a mail's money or items. mail is one of:
-- - a sale: { kind = "sold", name, quantity, bid, buyout, deposit,
--   consignment, money (the header's, or nil), signature, inInbox, isPartial },
--   as its invoice says; isPartial, optional, true when the inbox held more
--   mails than it showed. When the client gave none, quantity, bid and what follows
--   them are nil, name is the subject's, and count, optional, the units it says:
--   an invoice read later fills them in (Sales:invoiceRead);
-- - an auction that came back: { kind = "expired" | "cancelled", name,
--   itemID, link, quantity, signature, inInbox, mailUnits, mailTake, isFull }:
--   signature is how the in-game layer knows the mail, or the attachment
--   taken, without an ID; inInbox how many with that signature the inbox
--   held at the take; mailUnits, optional, the units of the item the mail held at
--   the take, this one's included; mailTake, optional, names one loot of
--   the mail's item: its takes, one for each stack, share the name and
--   the mail's units, and each is read as holding the mail's units less
--   what the loot's takes recorded before it (stillInMail), whichever
--   stack left first; isFull, optional, true when the mail held as many
--   stacks as a mail can, so that more of its auction can be in another.
-- mail.take, optional, names the take: a take with the same name as one
-- still waiting is the same take again, as when an addon asks twice
-- before the server answers, and is ignored.
--
-- A take is only a request: it counts once its money arrives
-- (Sales:moneyChanged) or its mail leaves the inbox (Sales:inboxChanged), and
-- once however often it is asked for (Core/Takes.lua). True, or nil and a
-- reason.
function Sales:mailTaken(character, mail)
  if type(character) ~= "string" or not validMail(mail) then
    return nil, "That mail can't be read."
  end
  local now = self.ports.clock.now()
  lapseLoots(self, now)
  local take = self.takes:ask(character, mail, now)
  if take then
    self:saved()
    noteSeen(self, take)
    if mail.kind == SOLD then
      -- What one says is what others with its signature say, before it and after.
      for _, other in ipairs(mail.quantity and { take } or self.takes:waiting()) do
        if other.character == character and other.mail.signature == mail.signature and other.mail.quantity then
          self:invoiceRead(mail.signature, other.mail)
          break
        end
      end
    end
  end
  return true
end

-- The client gave the invoice of a sale's mail, { name, quantity, bid, buyout,
-- deposit, consignment }: the takes of a mail with that signature that had none
-- have it from now on.
function Sales:invoiceRead(signature, invoice)
  for _, take in ipairs(self.takes:waiting()) do
    local mail = take.mail
    if mail.kind == SOLD and mail.signature == signature and not mail.quantity and isCount(invoice.quantity)
      and (isCopper(invoice.bid) or isCopper(invoice.buyout)) then
      for _, field in ipairs({ "name", "quantity", "bid", "buyout", "deposit", "consignment" }) do
        mail[field] = invoice[field]
      end
      -- It was seen as what the invoice says.
      self:takeEnded(take, false)
      noteSeen(self, take)
    end
  end
end

-- The whole inbox shows what mails begun have left: one with as many units left
-- as none there holds has nothing left. Stacks alike can be of different mails,
-- and the rest of a mail can be taken where Kezan isn't loaded.
local function restsSeen(postings, character, mails)
  local held = {}
  local function key(kind, itemID, units)
    return ("%s %s %d"):format(kind, tostring(itemID), units)
  end
  for _, mail in ipairs(mails) do
    if mail.kind ~= SOLD then
      local own = key(mail.kind, mail.itemID, mail.units)
      held[own] = (held[own] or 0) + 1
    end
  end
  for _, posting in ipairs(postings) do
    for _, mail in ipairs(posting.character == character and posting.mails or {}) do
      if mail.of and mail.of > mail.units then
        local own = key(mail.kind, posting.itemID, mail.of - mail.units)
        if (held[own] or 0) > 0 then
          held[own] = held[own] - 1
        else
          mail.of = mail.units
        end
      end
    end
  end
end

-- Whether a look at the whole inbox, at `lookedAt` or an earlier one
-- (posting.unseenAt), was well after the posting's auctions were over, so that
-- their mail had come.
local function isLookedOver(posting, lookedAt)
  return math.max(lookedAt or 0, posting.unseenAt or 0) - endOf(posting) >= MAIL_COMES
end

-- Notes on the character's postings looked over (isLookedOver) that a look at the
-- whole inbox at `now` shows none of their item's `mails`. One that shows any
-- says nothing: it can be theirs, whatever else is known of it yet.
local function noteUnseen(postings, character, mails, now)
  local isShown = {}
  for _, mail in ipairs(mails) do
    isShown[mail.name or 0], isShown[mail.itemID or 0] = true, true
  end
  for _, posting in ipairs(postings) do
    if posting.character == character and not posting.unseenAt and isLookedOver(posting, now)
      and not (isShown[posting.name or 0] or isShown[posting.itemID or 0]) then
      posting.unseenAt = now
    end
  end
end

-- The mails of the character's inbox that are of an auction, as the in-game
-- layer reads them when the client shows it, after Sales:inboxChanged: { kind =
-- "sold", name, units, bid, buyout } and { kind = "expired" | "cancelled",
-- itemID, name, units } each, `units` those it holds now. isPartial: true when
-- there can be more, or one of them can't be read.
function Sales:inboxSeen(character, mails, isPartial)
  postingsChange(self)
  local postings = self:saved().postings
  self.sightings:read(character, mails, isPartial, self.ports.clock.now())
  if not isPartial then
    restsSeen(postings, character, mails)
    noteUnseen(postings, character, mails, self.ports.clock.now())
  end
end

-- How many mails these takes were of: those of one loot are of one.
local function mailsIn(takes)
  local count, isCounted = 0, {}
  for _, take in ipairs(takes) do
    local name = take.mail.mailTake or take
    count, isCounted[name] = count + (isCounted[name] and 0 or 1), true
  end
  return count
end

-- The inbox of the character changed. countOf(signature) is how many of its
-- mails have that signature now; mails, optional, all it holds now, as
-- Sales:inboxSeen takes them: nil when there can be more. Each take whose mail
-- has gone, the oldest first, counts once, if its money hasn't counted it.
-- Returns the events recorded.
function Sales:inboxChanged(countOf, character, mails)
  local now = self.ports.clock.now()
  lapseLoots(self, now)
  local proven, takenBack = self.takes:looked(character, countOf, now, mails and {
    was = function()
      self:saved()
      return self.sightings:mails(character)
    end,
    now = mails,
    heldBy = function(mail)
      return stillInMail(self, mail)
    end,
  })
  for _, take in ipairs(takenBack) do
    unrecordSale(self, take)
  end
  local recorded, group = {}, Settling.newGroup(mailsIn(proven))
  for _, take in ipairs(proven) do
    table.insert(recorded, (take.mail.kind == SOLD and recordSale or recordReturn)(self, take, now, group))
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

-- The auctions shown up that are of a posting with no auction ID, taken out of
-- `others`, those that are no other posting's: as many as it can have up, of
-- its item. Those ending when it does by its duration go first, then those
-- whose end isn't said, which are none of its once it has ended.
local function rowsWithNoID(posting, others, now)
  local ends, rows = Settling.endByDuration(posting), {}
  local function take(isOne)
    for index = #others, 1, -1 do
      local row = others[index]
      if row.itemID == posting.itemID and isOne(row)
        and #rows < math.ceil(openUnits(posting) / auctionUnits(posting)) then
        table.insert(rows, table.remove(others, index))
      end
    end
  end
  take(function(row)
    return row.ends ~= nil and math.abs(row.ends - ends) <= Settling.AROUND_END
  end)
  take(function(row)
    return row.ends == nil and now <= ends + Settling.AROUND_END
  end)
  return rows
end

-- The owned auctions, as the client listed them when the player, or
-- another addon, opened them: rows = { { auctionID, itemID, active,
-- timeLeftSeconds }, ... }, timeLeftSeconds nil when the client doesn't
-- say. Each open posting of the character still listed is marked as seen
-- now, by its auction IDs, or, for a posting with none, by its item
-- (rowsWithNoID). It keeps when its auction ends, when the rows say; and an
-- auction shown well after the player asked to cancel it was not cancelled.
function Sales:ownedAuctions(character, rows)
  postingsChange(self)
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
  local own = {}
  for _, posting in ipairs(postings) do
    if posting.character == character then
      table.insert(own, posting)
    end
  end
  -- The last to end first, as one with no auction ID is more likely up.
  table.sort(own, function(a, b)
    local aEnds, bEnds = endOf(a), endOf(b)
    if aEnds ~= bEnds then
      return aEnds > bEnds
    end
    return a.id < b.id
  end)
  local look = Settling.newLook()
  for _, posting in ipairs(own) do
    local shown = {}
    for _, auctionID in ipairs(posting.auctionIDs or {}) do
      table.insert(shown, activeIDs[auctionID])
    end
    if not posting.auctionIDs then
      shown = rowsWithNoID(posting, others, now)
    end
    if shown[1] then
      local ends
      for _, active in ipairs(shown) do
        ends = later(ends, active.ends)
      end
      posting.seenListedAt = now
      posting.endsAt = ends or posting.endsAt
      if posting.auctionIDs then
        local isFailed = Settling.seenUp(posting, #shown, function(auctionID)
          return activeIDs[auctionID] ~= nil
        end, now)
        self.lookAgain.failed[posting] = isFailed or self.lookAgain.failed[posting]
        seatAgain(self, posting, look)
      end
    end
  end
end

-- Whether a posting or an event is of the character, or of any when
-- character is nil.
local function ofCharacter(record, character)
  return character == nil or record.character == character
end

-- One row of the listings or of what awaits mail: `units` units of a
-- posting in `auctions` auctions, which end, or were over, `at`. A copy.
local function rowOf(posting, units, auctions, at)
  return {
    id = posting.id,
    character = posting.character,
    itemID = posting.itemID,
    link = posting.link,
    name = posting.name,
    quantity = units,
    unitPrice = posting.unitPrice,
    postedAt = posting.postedAt,
    endsAt = at,
    auctions = auctions,
    seenListedAt = posting.seenListedAt,
    estimate = posting.estimate,
  }
end

-- Calls visit(posting) for each open posting, of the character or of every
-- character when it is nil, newest first.
local function eachOpen(postings, character, visit)
  for index = #postings, 1, -1 do
    if ofCharacter(postings[index], character) and openUnits(postings[index]) > 0 then
      visit(postings[index])
    end
  end
end

-- Copies of the postings with the mails seen in the character's inbox
-- counted on them (NetWorth:mailSeen): those not taken yet, as what was
-- taken since is counted already.
local function countMailSeen(postings, sightings, character, mailSeen)
  local copies, taken, look = {}, {}, Settling.newGroup(#mailSeen, true)
  for index, posting in ipairs(postings) do
    local copy = {}
    for field, value in pairs(posting) do
      copy[field] = value
    end
    copy.mails = { unpack(posting.mails or {}) }
    copies[index] = copy
  end
  -- The largest first: a small one finds room among them, not the other way.
  local order, alike = {}, {}
  for index, seen in ipairs(mailSeen) do
    order[index] = { seen = seen, index = index }
  end
  table.sort(order, function(a, b)
    if a.seen.units ~= b.seen.units then
      return a.seen.units > b.seen.units
    end
    return a.index < b.index
  end)
  for _, each in ipairs(order) do
    local seen = each.seen
    local from, key = { character = character, itemID = seen.itemID, name = seen.name }, Sightings.key(seen)
    alike[key] = (alike[key] or 0) + 1
    local _, begunMail
    if seen.kind ~= SOLD then
      _, begunMail = Settling.find(copies, from, function(mail)
        return mail.kind == seen.kind and mail.of ~= nil and not taken[mail]
          and (mail.of - mail.units == seen.units or ((mail.last or mail.at) > seen.at and mail.of == seen.units))
      end)
    end
    if begunMail then
      taken[begunMail] = true
    else
      local mail = {
        kind = seen.kind, units = seen.kind == SOLD and seen.units or 0, of = seen.units,
        at = sightings:at(character, key, alike[key]) or seen.at, last = seen.at,
        name = seen.kind ~= SOLD and seen.name or nil, isFull = seen.isFull, bid = seen.bid, buyout = seen.buyout,
      }
      local changes = Settling.seat(copies, from, mail, look)
      for _, change in ipairs(changes.off) do
        Settling.takeOff(change.posting, change.mail)
      end
      for _, change in ipairs(changes.on) do
        Settling.putOn(change.posting, change.mail)
      end
      taken[mail] = true
    end
  end
  return copies
end

-- The same, worked out once until a posting or the mails change: with a full
-- inbox and many postings it takes a while, and net worth asks again and
-- again.
local function withMailSeen(self, character, mailSeen)
  local parts = {}
  for _, seen in ipairs(mailSeen) do
    for _, field in ipairs({ "kind", "itemID", "name", "units", "bid", "buyout", "at" }) do
      table.insert(parts, tostring(seen[field]))
    end
  end
  local key, kept = table.concat(parts, "\n"), self.withMail[character]
  if not kept or kept.key ~= key then
    kept = { key = key, postings = countMailSeen(self:saved().postings, self.sightings, character, mailSeen) }
    self.withMail[character] = kept
  end
  return kept.postings
end

-- What the last look at the character's inbox says, worked out once: {
-- lookedAt = <when Kezan last saw all of it, or nil>, units = { [posting] = <its
-- units over by then that aren't lost track of> } }. They can be in a mail
-- there, which is given to the postings it can be of, a sale before what came
-- back, and what is left of it to any of its item; one of unknown units can hold
-- all of them. Or a mail counted on a posting still up then was theirs, as mail
-- doesn't say which it was of, or was of another whose own mail was theirs.
local function inboxOf(self, character)
  local kept = self.inInbox[character]
  if kept then
    return kept
  end
  local lookedAt = self.sightings:lookedAt(character)
  kept = { lookedAt = lookedAt, units = {} }
  self.inInbox[character] = kept
  local now, open, postings, overs = self.ports.clock.now(), {}, self:saved().postings, {}
  for _, posting in ipairs(postings) do
    if posting.character == character and isLookedOver(posting, lookedAt) then
      table.insert(overs, posting)
      local units = Settling.overUnits(posting, now)
      table.insert(open, units > 0 and { posting = posting, units = units } or nil)
    end
  end
  if not open[1] then
    return kept
  end
  local function give(units, isOne)
    for _, each in ipairs(open) do
      local given = units > 0 and isOne(each.posting) and math.min(units, each.units) or 0
      kept.units[each.posting] = (kept.units[each.posting] or 0) + given
      units, each.units = units - given, each.units - given
    end
    return units
  end
  local mails, spare = self.sightings:mails(character), {}
  table.sort(mails, function(a, b)
    return a.kind == SOLD and b.kind ~= SOLD
  end)
  for _, mail in ipairs(mails) do
    local from = { character = character, name = mail.name, itemID = mail.itemID }
    local units = mail.units and give(mail.units, function(posting)
      return Settling.canBeOf(posting, mail, from)
    end) or math.huge
    table.insert(spare, units > 0 and { units = units, mail = mail } or nil)
  end
  for _, left in ipairs(spare) do
    give(left.units, function(posting)
      return posting.name == left.mail.name or posting.itemID == left.mail.itemID
    end)
  end
  for _, posting in ipairs(postings) do
    if posting.character == character and not isLookedOver(posting, lookedAt) then
      for _, mail in ipairs(posting.mails or {}) do
        local canBe = false
        for _, over in ipairs(overs) do
          canBe = canBe or over.itemID == posting.itemID and not Settling.isLater(over, mail)
            and Settling.canBeOf(over, mail, posting)
        end
        give(canBe and mail.units or 0, function(each)
          return each.itemID == posting.itemID
        end)
      end
    end
  end
  return kept
end

-- What a posting awaits mail for, the parts Settling.over gives less the units
-- Kezan lost track of, and how many those are: the auction's time was up well
-- before a look at the whole inbox that shows no mail for them, or longer ago
-- than a mail is kept. So their mail was taken where Kezan didn't see it. Before
-- that time a cancel can have failed, and its auction still be up. A mail that
-- turns up after all still settles the posting.
local function awaited(self, posting, now)
  local parts, waiting, lost = Settling.over(posting, now), {}, 0
  if not parts[1] then
    return parts, 0
  end
  local inbox = inboxOf(self, posting.character)
  local inMail = inbox.units[posting] or 0
  table.sort(parts, function(a, b) return a.at < b.at end)
  for _, over in ipairs(parts) do
    local gone = math.max(0, over.units - inMail)
    inMail = math.max(0, inMail - over.units)
    if gone > 0 and (isLookedOver(posting, inbox.lookedAt) or now - endOf(posting) > MAIL_KEPT) then
      lost, over.units = lost + gone, over.units - gone
      over.auctions = math.min(over.auctions, math.ceil(over.units / auctionUnits(posting)))
    end
    table.insert(waiting, over.units > 0 and over or nil)
  end
  return waiting, lost
end

local function unitsIn(parts)
  local units = 0
  for _, over in ipairs(parts) do
    units = units + over.units
  end
  return units
end

-- Every open posting whose auction can still be up, of the character or
-- of every character when it is nil, newest first: { id, character,
-- itemID, link, name, quantity (units still listed), unitPrice, postedAt,
-- endsAt, endIsRead (whether the owned auctions gave that end; else it is
-- worked out from the duration), endIsUnknown (true when they showed it still
-- up after its end; else nil), auctions (how many auctions those units are),
-- seenListedAt, estimate } each. Copies. For the Sales section and the net
-- worth of listings. A posting is up until its auction ends, less the units
-- known to be over before (Settling.over). mailSeen, optional: the mails
-- Kezan last saw in the character's inbox, whose units are up no more either.
function Sales:openListings(character, mailSeen)
  local now, postings = self.ports.clock.now(), self:saved().postings
  if mailSeen and mailSeen[1] then
    postings = withMailSeen(self, character, mailSeen)
  end
  local list = {}
  eachOpen(postings, character, function(posting)
    local units = openUnits(posting) - Settling.overUnits(posting, now)
    if units > 0 then
      local ends, isUnknown = endOf(posting)
      local row = rowOf(posting, units, math.ceil(units / auctionUnits(posting)), ends)
      row.endIsRead, row.endIsUnknown = posting.endsAt ~= nil and not isUnknown, isUnknown or nil
      table.insert(list, row)
    end
  end)
  return list
end

-- Every open posting whose auction is over, sold, expired or cancelled,
-- and whose mail the player has not taken yet, but for units lost track of
-- (awaited), shaped as openListings'. A posting has a row for each time some of
-- it was over: endsAt says when, and `cancelled` is true for auctions the
-- player cancelled.
-- Not in net worth as a listing, but apart (Sales:endedUnseen).
function Sales:awaitingMail(character)
  local now, list = self.ports.clock.now(), {}
  eachOpen(self:saved().postings, character, function(posting)
    local ends, isUnknown = endOf(posting)
    for _, over in ipairs((awaited(self, posting, now))) do
      local row = rowOf(posting, over.units, over.auctions, over.at)
      row.endIsRead = over.at == ends and posting.endsAt ~= nil and not isUnknown
      row.endIsUnknown = over.at == ends and isUnknown or nil
      row.cancelled = over.kind == CANCELLED or nil
      table.insert(list, row)
    end
  end)
  return list
end

-- The character's units awaiting mail that Kezan has not seen in its mailbox
-- yet, { itemID, link, quantity } each, for net worth: their auction is over,
-- and what they became is on its way. mailSeen as openListings takes it: the
-- units of those mails are left out, as net worth has what they became, and so
-- are the units a look at the whole inbox shows no mail for, lost track of.
function Sales:endedUnseen(character, mailSeen)
  local now, postings, list = self.ports.clock.now(), self:saved().postings, {}
  if mailSeen and mailSeen[1] then
    postings = withMailSeen(self, character, mailSeen)
  end
  local lookedAt = self.sightings:lookedAt(character)
  eachOpen(postings, character, function(posting)
    local units = Settling.overUnits(posting, now) - Settling.unitsInMail(posting)
    if units > 0 and not isLookedOver(posting, lookedAt) and now - endOf(posting) <= MAIL_KEPT then
      table.insert(list, { itemID = posting.itemID, link = posting.link, quantity = units })
    end
  end)
  return list
end

-- Every sale, expiry and cancellation kept, of the character or of every
-- character when it is nil, newest first. Copies. The name of an item that a
-- mail's subject gave a version before 0.6.0 goes without its stack's count.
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
      copy.name = event.name and event.kind ~= SOLD and Sales.withoutCount(event.name) or event.name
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

-- Adds one posting kept to an item's totals, with its units awaiting mail and
-- those lost track of.
local function addPosting(self, totals, posting, now)
  addPostingTotals(totals, posting)
  local parts, lost = awaited(self, posting, now)
  totals.awaiting = (totals.awaiting or 0) + unitsIn(parts)
  totals.lost = (totals.lost or 0) + lost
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
      addPosting(self, totalsOf(posting.name, posting.itemID), posting, now)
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
-- is the units Kezan lost track of, archived open (lostOf) or with their mail
-- gone (awaited), open the other units still open, and awaiting how many of
-- those are up no more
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
      addPosting(self, totalsOf(posting.name, posting.itemID), posting, now)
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
-- Then the duration index of the last posting of any item, or nil while none
-- is known. One pass over the postings, so ask once for a whole plan.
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
  local lastAt, lastDuration
  for itemID, last in pairs(terms) do
    local record = recordOf(itemID)
    record.duration = last.duration
    -- Of two posted in one second, the longer: the same whatever the order.
    local at = last.at or 0
    if last.duration and (not lastAt or at > lastAt or (at == lastAt and last.duration > lastDuration)) then
      lastAt, lastDuration = at, last.duration
    end
    for duration, deposit in pairs(last.deposits or {}) do
      record.deposits[duration] = { copper = deposit.copper, quantity = deposit.quantity }
    end
  end
  return records, lastDuration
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
-- tied to it: lost is the units Kezan lost track of, archived open (lostOf) or
-- with their mail gone (awaited), never still open;
-- awaiting how many of those open are up no more (Sales:awaitingMail), of
-- a posting with some still up the oldest share's first, as they come back;
-- received is what its units sold brought, net of the AH cut; estimate
-- what the session valued those units at, nil when its values at stop are
-- unknown, as for a session re-priced before stopValues were kept
-- (StoredSession.stopValuesKnown); items the same counts per item ID, and
-- lostKept, those of lost that unitsTaken counts as taken: of a posting not
-- folded yet.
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
  local function isPartOf(posting)
    for _, share in ipairs(posting.shares or {}) do
      if share.session == key then
        return true
      end
    end
    return false
  end
  local function add(posting)
    local parts, lostLeft = awaited(self, posting, now)
    local over = unitsIn(parts)
    eachShare(posting, function(share, outcome)
      local lost = math.min(lostLeft, shareOpen(share))
      local awaiting = math.min(over, shareOpen(share) - lost)
      over, lostLeft = over - awaiting, lostLeft - lost
      if share.session == key then
        local total = byItem[posting.itemID] or {}
        byItem[posting.itemID] = total
        addOutcome(total, outcome)
        total.awaiting = (total.awaiting or 0) + awaiting
        total.lost = (total.lost or 0) + lost
        total.lostKept = (total.lostKept or 0) + lost
      end
    end)
  end
  -- The Session page asks every other second: most postings are of others.
  for _, posting in ipairs(saved.postings) do
    if isPartOf(posting) then
      add(posting)
    end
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
    total.lostKept = total.lostKept or 0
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
  postingsChange(self)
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
  self.sightings:prune(self.ports.clock.now())
  return pruned
end

ns.Sales = Sales
