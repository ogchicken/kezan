-- Session core (ADR 0003, ADR 0007): which posting a mail from the auction
-- house was of. Plain Lua 5.1 that reads no WoW global and saves nothing
-- itself: Core/Sales.lua keeps the postings, and asks here.
--
-- Each unit of a posting is in one state at a time:
--   listed            its auction can still be up;
--   awaiting mail     its auction is over and its mail not taken
--                     (Settling.over): cancelled, coming back in a mail taken
--                     in part, sold, or not known which;
--   sold, expired or cancelled   its mail was taken;
--   lost track of     awaiting mail when the inbox showed none for it, or for
--                     longer than mail is kept (Core/Sales.lua, `awaited`).
--
-- What moves it is evidence, each kept with the posting and never undone by
-- time passing: a mail taken (posting.mails), a cancel the player asked for
-- (posting.cancels), a look at the owned auctions (seenListedAt, seenUp,
-- seenBefore, endsAt), and the posting's end. No mail says which auction it was
-- of. So the mails of an item are seated on the postings as the evidence
-- allows, at the least strain, and seated again when later evidence speaks
-- against it, however long ago they were taken, until the posting is folded
-- away.
-- The order mail is taken in decides nothing but between equals.
--
-- Never: more units of a posting than it has; a sale at another price; a part
-- of a sale of several postings on an item's auction, which sells whole; a mail
-- seen or taken before the posting was made, or taken longer after it than an
-- auction and its mail last. Of what is left, the strain says how far a
-- seating goes against the evidence, the worst first (ADR 0007):
-- - a mail known of before the owned auctions, or a cancel, showed the auction
--   still up (GONE_WHILE_UP);
-- - a cancelled mail where no cancel was seen, while one seen has no mail and
--   can have none any more (CANCEL_CROSSED);
-- - a mail of no posting Kezan knows (UNSEATED): better that than the above;
-- - a mail of other units than an item's auction, which sells and comes back
--   whole, or a second return of one auction (ODD_UNITS);
-- - a return that has the name of another posting's item, as two items can share
--   an ID (OTHER_NAME);
-- - an expiry before the end (TOO_EARLY);
-- - a mail not there yet when the whole inbox was seen well after the auction
--   had ended (NOT_THERE);
-- - a cancelled mail with no cancel seen before it (UNSEEN_CANCEL), less where the
--   posting has no auction IDs to know one by;
-- - an expiry (KEPT_ON), or a sale (SOLD_FIRST), of an auction the player
--   cancelled: a cancel can fail;
-- - a further return of one auction after a mail as full as a mail can be
--   (FURTHER_MAIL): whether the game sends one is not known;
-- - an auction with a buyout, sold on an invoice that says it had none
--   (NO_BUYOUT);
-- - a sale of units of several postings (SPLIT): one buyer's units come in one
--   mail, but one posting's are likelier;
-- - a return that leaves units, which then sold with their money to come
--   (MONEY_TO_COME): an equal one is likelier;
-- - a sale for more than the opening bid (BID_UP), and one of some units of an
--   auction the player cancelled (SOLD_PART);
-- - a sale that fits the price only as an older version rounded it (ROUNDED).
-- Between equals a sale and a cancelled mail go to the oldest posting, an
-- expiry to the one that ended last, and mails change places until it is so
-- (inOneOrder), whichever of them was taken first.

local _, ns = ...

local Settling = {}

local SECONDS_PER_HOUR = 3600
-- How long an auction lasts, by the duration index the auction house was
-- asked for (the three the auction house offers on Forever), and at most
-- when the index is unknown.
local DURATION_HOURS = { 2, 8, 24 }
local LONGEST_HOURS = 24
-- A posting the owned auctions showed up after its end is taken as up for
-- this many seconds more, as its end isn't known then.
local SEEN_RECENTLY = SECONDS_PER_HOUR
-- How far from an end, in seconds, a look or a mail must be to say anything
-- of it: closer to it, the clocks or the list can be a few seconds off.
Settling.AROUND_END = 60
-- How long, in seconds, the owned auctions may still show an auction that
-- was cancelled. One they show later was not cancelled.
local CANCEL_WINDOW = 30

-- How long after its posting a mail can be taken at most, in seconds: an
-- auction lasts a day, its mail thirty, and a sale's comes an hour late.
local LONGEST_KEPT = 32 * 24 * SECONDS_PER_HOUR

local GONE_WHILE_UP = 2000
local UNSEATED = 1000
local ODD_UNITS = 50
local TOO_EARLY, NOT_THERE = 30, 25
local CANCEL_CROSSED = 1500
local UNSEEN_CANCEL, UNSEEN_CANCEL_NO_IDS = 20, 8
local KEPT_ON, SOLD_FIRST = 15, 6
local FURTHER_MAIL, MONEY_TO_COME, ROUNDED = 3, 2, 1
local BID_UP, SOLD_PART, SPLIT, NO_BUYOUT = 1, 1, 4, 10
local OTHER_NAME = 40
-- With no more strain than this, only the move of one other mail is tried for
-- a better seating.
local FITS_WELL = FURTHER_MAIL
-- How many mails make way for one at most.
local MOST_MOVED = 5
-- How many mails change places at once between two postings that can have
-- them either way.
local MOST_SWAPPED = 3
-- How much is tried at most, counted in postings measured and mails on them:
-- for the mails taken at once, or seen at one look, however many they are
-- (MOST_WORK), at most half of a share in one search, and at most MOST_SWAPS of
-- it for the swaps after a take. A look at the owned auctions can contradict
-- several postings' mails, and shares as much among up to MOST_AGAIN of them
-- (SHARE_AGAIN). So evidence that contradicts itself doesn't hold the game up:
-- when it runs out the best seating found stands.
Settling.MOST_WORK = 32000
local MOST_AGAIN = 4
Settling.SHARE_AGAIN = Settling.MOST_WORK / MOST_AGAIN
local LAST_WORK = 200
local MOST_SWAPS = 1000

local SOLD, EXPIRED, CANCELLED = "sold", "expired", "cancelled"

-- Units of a posting still neither sold nor back.
function Settling.openUnits(posting)
  return posting.quantity - posting.sold - posting.expired - posting.cancelled
end
local openUnits = Settling.openUnits

-- Units in each of a posting's auctions: a commodity's post makes one
-- auction of every unit, an item's post one auction for each stack.
function Settling.auctionUnits(posting)
  local auctions = posting.auctions or math.max(#(posting.auctionIDs or {}), 1)
  return math.ceil(posting.quantity / auctions)
end
local auctionUnits = Settling.auctionUnits

-- When a posting's auction ends by its duration, the longest one when
-- unknown.
function Settling.endByDuration(posting)
  local hours = DURATION_HOURS[posting.duration] or LONGEST_HOURS
  return posting.postedAt + hours * SECONDS_PER_HOUR
end

-- When a posting's auction ends: when the owned auctions last said, else by
-- its duration. A look at them before that end says nothing against it. One
-- after it that shows the auction still up does: its end isn't known then,
-- the second result, and it is taken as up for an hour from that look.
-- Whatever asks whether an auction has ended goes by this, so that no unit is
-- both listed and in the mail.
function Settling.endOf(posting)
  local ends, seen = posting.endsAt or Settling.endByDuration(posting), posting.seenListedAt
  if seen and seen - ends >= Settling.AROUND_END then
    return seen + SEEN_RECENTLY, true
  end
  return ends, false
end
local endOf = Settling.endOf

-- How well `total` copper for the units of a sale is what the posting asked: 0
-- when it is, to the copper, ROUNDED when only the price per unit is known, as
-- with a posting of a version that didn't keep the whole price (auctionPrice),
-- and it rounds to that; nil when it isn't.
local function askedStrain(posting, mail, total)
  if type(total) ~= "number" then
    return nil
  elseif posting.auctionPrice then
    return total * auctionUnits(posting) == posting.auctionPrice * mail.units and 0 or nil
  elseif total == posting.unitPrice * mail.units then
    return 0
  end
  return math.floor(total / mail.units + 0.5) == posting.unitPrice and ROUNDED or nil
end

-- Whether a mail came after a look at the inbox that should have shown it, were
-- it of the posting (unseenAt). The inbox can take a moment to load.
function Settling.isLater(posting, mail)
  return posting.unseenAt ~= nil and mail.at - posting.unseenAt > Settling.AROUND_END
end

-- How well a sale's money fits the posting; nil when it doesn't. A sale says
-- what was paid (bid) and, of an item's auction, the buyout it had, 0 for none,
-- which says which auction it was even when someone won it on a bid. One posted
-- for bids alone sells for its opening bid or more. A commodity has a price a
-- unit and no bids. What a posting from before 0.6.0 asked isn't known
-- (posting.pricedBy nil): the buyout, else what was paid.
local function priceStrain(posting, mail)
  local pricedBy, bid = posting.pricedBy, type(mail.bid) == "number" and mail.bid or nil
  local buyout = type(mail.buyout) == "number" and mail.buyout > 0 and mail.buyout or nil
  local paid, byBuyout = askedStrain(posting, mail, bid), askedStrain(posting, mail, buyout)
  local function isBidUp(opening)
    return opening and bid and bid * auctionUnits(posting) >= opening * mail.units and BID_UP or nil
  end
  if pricedBy == "unit" then
    return paid or not bid and byBuyout or nil
  elseif pricedBy == "buyout" then
    if buyout then
      return byBuyout
    end
    local strain = paid or isBidUp(posting.openingBid)
    return strain and strain + (mail.buyout == 0 and NO_BUYOUT or 0) or nil
  elseif pricedBy == "bid" then
    return (not buyout or buyout == bid) and (paid or isBidUp(posting.auctionPrice)) or nil
  end
  return byBuyout or paid and paid + (buyout and buyout ~= bid and BID_UP or 0) or nil
end

-- Whether a posting is a commodity's, whose buyer takes units, not auctions; one
-- from before 0.6.0 can be when it made one auction.
local function sellsUnits(posting)
  return posting.pricedBy == "unit" or posting.pricedBy == nil and auctionUnits(posting) >= posting.quantity
end

-- Whether a mail is a part of a sale of units of several postings: of one
-- being cut (whole), or cut before (isPart).
local function isPartOf(mail)
  return mail.whole ~= nil or mail.isPart == true
end

-- Whether a sale can be of some units of this posting and some of another's:
-- a commodity's. One buyer's units come in one mail, of however many of the
-- seller's auctions they were.
local function canSplit(posting, mail)
  local total = posting.unitPrice * mail.units
  return mail.kind == SOLD and mail.units > 1 and total == (mail.bid or mail.buyout) and sellsUnits(posting)
end

-- Cuts a sale in two, its money by units: `units` of it, and the rest.
-- `whole` is the sale they are of.
local function cut(mail, units)
  local first, rest = {}, {}
  for field, value in pairs(mail) do
    first[field], rest[field] = value, value
  end
  first.whole, rest.whole = mail.whole or mail, mail.whole or mail
  first.units, rest.units = units, mail.units - units
  for _, field in ipairs({ "bid", "buyout", "received" }) do
    if type(mail[field]) == "number" then
      first[field] = math.floor(mail[field] * units / mail.units)
      rest[field] = mail[field] - first[field]
    end
  end
  return first, rest
end

-- The units a mail took of its auction: a returned one is known by what it
-- held in all (`of`), taken or not.
local function unitsOf(mail)
  return mail.kind == SOLD and mail.units or math.max(mail.of or 0, mail.units)
end

-- The cancels of a posting that no mail has come back for, oldest first: at
-- most as many as it has auctions that nothing came of.
local function cancelsPending(posting)
  local cancels = posting.cancels
  if not cancels then
    return {}
  end
  local units, open, back = auctionUnits(posting), openUnits(posting), 0
  local known = 0
  for _, mail in ipairs(posting.mails or {}) do
    if mail.kind ~= SOLD then
      open = open - (unitsOf(mail) - mail.units)
    end
    if mail.kind == CANCELLED then
      back, known = back + 1, known + mail.units
    end
  end
  back = back + math.ceil((posting.cancelled - known) / units)
  local pending = {}
  local first = math.max(back, #cancels - math.ceil(open / units))
  for index = first + 1, #cancels do
    table.insert(pending, cancels[index])
  end
  return pending
end

-- The units of a posting whose auctions are over and whose mail the player
-- has not taken: { units, at, auctions, kind } for each time some were over,
-- auctions 0 for more of one that was over before.
-- kind is "expired" or "cancelled" for units known not to have sold: what a
-- mail begun still holds, and an auction the player cancelled. A commodity's
-- one auction is over with its return: what its mail didn't hold sold, and
-- its money is still to come.
function Settling.over(posting, now)
  local parts, open = {}, openUnits(posting)
  if open <= 0 then
    return parts
  end
  local units, ends = auctionUnits(posting), endOf(posting)
  local isOne = units >= posting.quantity
  local overAt = now >= ends and ends or nil
  local function add(count, at, auctions, kind)
    count = math.min(count, open)
    if count <= 0 then
      return
    end
    open = open - count
    local last = parts[#parts]
    if last and last.at == at and last.kind == kind then
      last.units, last.auctions = last.units + count, last.auctions + auctions
    else
      table.insert(parts, { units = count, at = at, auctions = auctions, kind = kind })
    end
  end
  for _, mail in ipairs(posting.mails or {}) do
    if mail.kind ~= SOLD then
      local at = math.min(ends, mail.at)
      overAt = isOne and math.min(overAt or at, at) or overAt
      add(unitsOf(mail) - mail.units, at, 1, mail.kind)
    end
  end
  if isOne and posting.expired + posting.cancelled > 0 then
    add(open, overAt or now, 1)
  end
  for _, cancel in ipairs(cancelsPending(posting)) do
    add(units, math.min(ends, cancel.at), 1, CANCELLED)
  end
  if now >= ends then
    add(open, ends, math.ceil(open / units))
  end
  -- What is one auction is over once, however many parts are: with the first.
  local first = isOne and parts[1]
  for _, part in ipairs(first and parts or {}) do
    first = part.at < first.at and part or first
  end
  for _, part in ipairs(first and parts or {}) do
    part.auctions = part == first and 1 or 0
  end
  return parts
end

-- How many units of a posting are awaiting mail (Settling.over).
function Settling.overUnits(posting, now)
  local units = 0
  for _, part in ipairs(Settling.over(posting, now)) do
    units = units + part.units
  end
  return units
end

-- How many units of a posting are still in mails that brought them back, as
-- far as those are known: begun, or seen in the inbox. Settling.over counts
-- them too.
function Settling.unitsInMail(posting)
  local units = 0
  for _, mail in ipairs(posting.mails or {}) do
    if mail.kind ~= SOLD then
      units = units + unitsOf(mail) - mail.units
    end
  end
  return units
end

-- The player asked to cancel the auction with this ID: once for each, as one
-- can be asked for twice before the server answers.
function Settling.cancelAsked(posting, auctionID, now)
  posting.cancels = posting.cancels or {}
  for _, cancel in ipairs(posting.cancels) do
    if cancel.id == auctionID then
      return
    end
  end
  table.insert(posting.cancels, { id = auctionID, at = now })
end

-- The owned auctions showed `shown` of a posting's auctions up now, isUp(id)
-- true for each: one asked to be cancelled well before was not cancelled. Returns
-- whether there was one.
function Settling.seenUp(posting, shown, isUp, now)
  local kept, cancelled, isFailed = {}, 0, false
  for index, cancel in ipairs(posting.cancels or {}) do
    local wasUp = isUp(cancel.id)
    if cancel.id == nil then
      wasUp = index > math.ceil(posting.quantity / auctionUnits(posting)) - shown
    end
    if not wasUp or now - cancel.at <= CANCEL_WINDOW then
      table.insert(kept, cancel)
      cancelled = cancelled + (wasUp and 1 or 0)
    else
      isFailed = true
    end
  end
  posting.cancels = kept[1] and kept or nil
  local up, before = shown - cancelled, {}
  for _, look in ipairs(posting.seenBefore or {}) do
    table.insert(before, look.auctions > up and look or nil)
  end
  if posting.seenUp and posting.seenUp.auctions > up then
    table.insert(before, posting.seenUp)
  end
  posting.seenUp, posting.seenBefore = { at = now, auctions = up }, before[1] and before or nil
  return isFailed
end

-- Notes when a posting's last unit was sold or came back: with the last of
-- its mails.
local function markSettled(posting)
  posting.settledAt = nil
  if openUnits(posting) <= 0 then
    for _, mail in ipairs(posting.mails) do
      posting.settledAt = math.max(posting.settledAt or 0, mail.last or mail.at)
    end
  end
end

-- Counts a mail, { kind, units, of, at, last, name, isFull, isPart, bid, buyout,
-- received }, on a posting. units: taken of it so far; of: held by it in all,
-- nil when not known and for a sale; at: when Kezan first knew of it, seen in
-- the inbox or taken; last: when it was last taken, if later; name: what a
-- return calls its item; isFull: true for a return that held as many stacks as
-- a mail can; isPart: true for a part of a sale of units of several postings;
-- received: what a sale brought.
function Settling.putOn(posting, mail)
  posting.mails = posting.mails or {}
  table.insert(posting.mails, mail)
  posting[mail.kind] = posting[mail.kind] + mail.units
  posting.received = posting.received + (mail.received or 0)
  markSettled(posting)
end

-- Takes a mail off a posting.
function Settling.takeOff(posting, mail)
  for index, each in ipairs(posting.mails) do
    if each == mail then
      table.remove(posting.mails, index)
      break
    end
  end
  posting[mail.kind] = posting[mail.kind] - mail.units
  posting.received = posting.received - (mail.received or 0)
  markSettled(posting)
end

-- Counts `units` more taken now of a returned mail that is on a posting.
function Settling.takeMore(posting, mail, units, now)
  mail.units, mail.last = mail.units + units, now
  posting[mail.kind] = posting[mail.kind] + units
  markSettled(posting)
end

-- Turns what 0.5.0 kept of a posting's returns and cancels into what is kept
-- now: guessedReturns, the returns it could move, and cancelUnits, or the
-- time of a cancel alone, its auctions asked to be cancelled. It can have
-- taken the rest of a mail begun too, and says so only by the units open.
function Settling.readOld(posting, now)
  for _, guess in ipairs(posting.guessedReturns or {}) do
    posting.mails = posting.mails or {}
    table.insert(posting.mails, {
      kind = guess.kind, units = guess.units, at = guess.at or posting.settledAt or now,
    })
  end
  local units = auctionUnits(posting)
  local pending = posting.cancelUnits or (posting.cancelAskedAt and posting.cancelled == 0 and units) or 0
  if pending > 0 then
    posting.cancels = posting.cancels or {}
    for _ = #posting.cancels + 1, math.ceil(posting.cancelled / units) + math.ceil(pending / units) do
      table.insert(posting.cancels, { at = posting.cancelledAt or posting.cancelAskedAt or posting.postedAt })
    end
  end
  posting.guessedReturns, posting.cancelUnits, posting.cancelAskedAt, posting.cancelledAt = nil, nil, nil, nil
  local open = openUnits(posting)
  for _, mail in ipairs(posting.mails or {}) do
    if mail.of then
      mail.of = mail.units + math.max(0, math.min(mail.of - mail.units, open))
      open = open - (mail.of - mail.units)
    end
  end
end

-- A posting as the seating of mails sees it: `mails` those on it, `fixed`
-- what is counted on it with no mail kept, as by a version before 0.6.0,
-- which nothing moves, and `room` its units in neither. `names` are those of
-- all the character's postings, and `work` what may still be tried.
local function seatOf(posting, names, work)
  local fixed = { sold = posting.sold, expired = posting.expired, cancelled = posting.cancelled }
  for _, mail in ipairs(posting.mails or {}) do
    fixed[mail.kind] = fixed[mail.kind] - mail.units
  end
  local seat = { posting = posting, fixed = fixed, mails = {}, names = names, work = work, ends = endOf(posting) }
  seat.room = posting.quantity - fixed.sold - fixed.expired - fixed.cancelled
  for _, mail in ipairs(posting.mails or {}) do
    table.insert(seat.mails, mail)
    seat.room = seat.room - unitsOf(mail)
  end
  return seat
end

-- These mails, those known of first before the others.
local function byTime(mails)
  local ordered = { unpack(mails) }
  if ordered[2] then
    table.sort(ordered, function(a, b)
      return a.at < b.at
    end)
  end
  return ordered
end

-- How many of these mails (byTime) are cancelled ones known of before that many
-- of the cancels, oldest first, were asked for.
local function earlyCancelled(mails, cancels, isOne)
  local early, known, asked = 0, 0, 0
  for _, mail in ipairs(mails) do
    if mail.kind == CANCELLED and mail.at < cancels[#cancels].at then
      known = isOne and 1 or known + 1
      while cancels[asked + 1].at <= mail.at do
        asked = asked + 1
      end
      early = math.max(early, known - asked)
    end
  end
  return early
end

-- The strain of the mails on a posting (see the head of this file), which
-- has room for them all; then, for one with auction IDs, how many of them are
-- cancelled mails with no cancel seen, and how many of its cancels seen can
-- have no mail any more.
local function measure(seat)
  local posting, fixed = seat.posting, seat.fixed
  local units, ends = auctionUnits(posting), seat.ends
  local isOne = units >= posting.quantity
  local sellsWhole = not isOne or posting.pricedBy == "buyout" or posting.pricedBy == "bid"
  local sold, back = fixed.sold, fixed.expired + fixed.cancelled
  local returns, cancelled = math.ceil(back / units), math.ceil(fixed.cancelled / units)
  local expired, strain, full = fixed.expired, 0, 0
  for _, mail in ipairs(seat.mails) do
    local count = unitsOf(mail)
    strain = strain + (Settling.isLater(posting, mail) and NOT_THERE or 0)
    if mail.kind == SOLD then
      sold = sold + count
      strain = strain + (priceStrain(posting, mail) or 0)
    else
      back, returns, full = back + count, returns + 1, full + (mail.isFull and 1 or 0)
      strain = strain + (mail.name ~= posting.name and seat.names[mail.name] and OTHER_NAME or 0)
      if mail.kind == CANCELLED then
        cancelled = cancelled + 1
      else
        expired = expired + count
        strain = strain + (ends - mail.at > Settling.AROUND_END and TOO_EARLY or 0)
      end
    end
    strain = strain + (sellsWhole and count ~= units and ODD_UNITS or 0)
  end
  local cancels = posting.cancels or {}
  local ordered = cancels[1] and byTime(seat.mails) or {}
  -- One auction can come back in several mails, all but the last full.
  local further = isOne and (cancelled == 0 or cancelled == returns) and math.max(0, math.min(returns - 1, full)) or 0
  cancelled = isOne and math.min(cancelled, 1) or cancelled
  local unseen = math.max(0, cancelled - #cancels, earlyCancelled(ordered, cancels, isOne))
  strain = strain + unseen * (posting.auctionIDs and UNSEEN_CANCEL or UNSEEN_CANCEL_NO_IDS)
  local unmet
  if isOne then
    unmet = #cancels > 0 and cancelled == 0 and sold + back >= posting.quantity and 1 or 0
    strain = strain + math.max(0, returns - 1 - further) * ODD_UNITS + further * FURTHER_MAIL
      + (returns > 0 and sold + back < posting.quantity and MONEY_TO_COME or 0)
    if #cancels > 0 and cancelled == 0 then
      strain = strain + (expired > 0 and KEPT_ON or sold >= posting.quantity and SOLD_FIRST
        or sold > 0 and SOLD_PART or 0)
    end
  else
    local others = math.ceil((sold + expired) / units) + math.max(#cancels, cancelled) - posting.quantity / units
    unmet = math.max(0, math.min(others, #cancels - cancelled))
    strain = strain + math.max(0, others) * (expired > 0 and KEPT_ON or SOLD_FIRST)
  end
  -- What was seen up at a time was in no mail known of before it: `gone` units,
  -- in `returned` returned mails and sales.
  local function seenUp(gone, returned, auctions)
    if isOne then
      return (returned > 0 or gone >= posting.quantity) and GONE_WHILE_UP or 0
    end
    return math.max(0, math.ceil((gone - posting.quantity) / units + auctions)) * GONE_WHILE_UP
  end
  -- The looks, the last first.
  local looks, up = { posting.seenUp }, 0
  for index = #(posting.seenBefore or {}), 1, -1 do
    table.insert(looks, posting.seenBefore[index])
  end
  local most = 0
  for _, look in ipairs(looks) do
    local gone, returned = 0, 0
    for _, mail in ipairs(seat.mails) do
      if mail.at < look.at then
        gone, returned = gone + unitsOf(mail), returned + (mail.kind ~= SOLD and 1 or 0)
      end
    end
    most = math.max(most, seenUp(gone, returned, look.auctions))
  end
  strain = strain + most
  -- When one was cancelled, it was up with those cancelled after it and those
  -- a later look showed, which has those cancelled after the look in it. The last
  -- cancel comes first, and the mails known of since are left out as it goes.
  local gone, returned = 0, 0
  for _, mail in ipairs(ordered) do
    gone, returned = gone + unitsOf(mail), returned + (mail.kind ~= SOLD and 1 or 0)
  end
  for index = #cancels, 1, -1 do
    local cancel = cancels[index]
    while ordered[1] and ordered[#ordered].at >= cancel.at do
      local mail = table.remove(ordered)
      gone, returned = gone - unitsOf(mail), returned - (mail.kind ~= SOLD and 1 or 0)
    end
    while looks[1] and cancel.at <= looks[1].at do
      up = math.max(up, table.remove(looks, 1).auctions)
    end
    up = up + 1
    if cancel.id ~= nil then
      strain = strain + seenUp(gone, returned, up)
    end
  end
  return strain, posting.auctionIDs and unseen or 0, unmet
end

-- The strain of a seat, measured once until its mails change.
local function strainOf(seat)
  if not seat.strain then
    seat.work.left = seat.work.left - 1 - #seat.mails
    seat.strain, seat.unseen, seat.unmet = measure(seat)
  end
  return seat.strain
end

-- Seats a mail, last or at `index`, and takes one off.
local function sit(seat, mail, index)
  table.insert(seat.mails, index or #seat.mails + 1, mail)
  seat.room, seat.strain = seat.room - unitsOf(mail), nil
end

local function stand(seat, index)
  local mail = table.remove(seat.mails, index)
  seat.room, seat.strain = seat.room + unitsOf(mail), nil
  return mail
end

-- Whether a posting is of the mail's item, `from`: a sale names its item
-- alone.
local function isSameItem(mail, from, posting)
  if posting.character ~= from.character then
    return false
  elseif mail.kind ~= SOLD and from.itemID ~= nil then
    return posting.itemID == from.itemID
  end
  return posting.name == from.name
end

-- Whether a mail of the item `from` can be of a seat's posting, with no other
-- mail on it: made before Kezan knew of the mail, and no longer before it was
-- taken than an auction and its mail last.
local function canSit(seat, mail, from)
  local posting = seat.posting
  local postedAt = posting.postedAt
  return mail.at >= postedAt and (mail.last or mail.at) - postedAt <= LONGEST_KEPT and isSameItem(mail, from, posting)
    and (mail.kind ~= SOLD or priceStrain(posting, mail) ~= nil and (not isPartOf(mail) or sellsUnits(posting)))
    and (unitsOf(mail) <= posting.quantity or canSplit(posting, mail))
end

-- The seats in the order a mail is tried on them: oldest first, but for an
-- expiry first those that had ended, the last to end first. `kept` holds the
-- seats by their ends for the next expiry.
local function inOrder(seats, mail, kept)
  if mail.kind ~= EXPIRED then
    return seats
  end
  if not kept.byEnd then
    kept.byEnd = { unpack(seats) }
    table.sort(kept.byEnd, function(a, b)
      if a.ends ~= b.ends then
        return a.ends > b.ends
      end
      return a.posting.id < b.posting.id
    end)
  end
  local ordered = {}
  for _, seat in ipairs(kept.byEnd) do
    if seat.ends - mail.at <= Settling.AROUND_END then
      table.insert(ordered, seat)
    end
  end
  for _, seat in ipairs(seats) do
    if seat.ends - mail.at > Settling.AROUND_END then
      table.insert(ordered, seat)
    end
  end
  return ordered
end

-- The strain of a whole seating beside each posting's own: a cancelled mail
-- where no cancel was seen, that can be of a cancel seen of another posting
-- which is left without one.
local function crossedStrain(seats)
  local strangers, unmet = {}, {}
  for _, seat in ipairs(seats) do
    strainOf(seat)
    if seat.unmet > 0 then
      table.insert(unmet, seat.posting)
    end
    for _, mail in ipairs(seat.unseen > 0 and seat.mails or {}) do
      if mail.kind == CANCELLED then
        table.insert(strangers, mail)
      end
    end
  end
  for _, posting in ipairs(unmet) do
    for _, mail in ipairs(strangers) do
      if unitsOf(mail) <= auctionUnits(posting) and mail.at >= posting.cancels[#posting.cancels].at
        and not Settling.isLater(posting, mail) then
        return CANCEL_CROSSED
      end
    end
  end
  return 0
end

-- Whether a cancelled mail can be of a cancel seen of this posting: one that
-- waits for its mail, or had another, when one of the two was as full as a
-- mail can be.
local function awaitsCancelled(posting, cancelled)
  for _, mail in ipairs(posting.cancels and posting.mails or {}) do
    if mail.kind == CANCELLED and (mail.isFull or cancelled.isFull) then
      return true
    end
  end
  return #cancelsPending(posting) > 0
end

-- The least strain a mail has on any posting: that of an expiry when no
-- auction had ended, and of a cancelled mail when it is of no cancel seen.
local function leastStrain(seats, mail)
  local least = mail.kind == EXPIRED and TOO_EARLY or mail.kind == CANCELLED and UNSEEN_CANCEL or 0
  for _, seat in ipairs(seats) do
    local posting = seat.posting
    if mail.kind == EXPIRED and seat.ends - mail.at <= Settling.AROUND_END then
      return 0
    elseif mail.kind == CANCELLED and awaitsCancelled(posting, mail) then
      return 0
    elseif mail.kind == CANCELLED and not posting.auctionIDs then
      least = UNSEEN_CANCEL_NO_IDS
    end
  end
  return least
end

-- Whether two mails on a posting say the same, so that it makes no difference
-- which of them moves.
local function isAlike(a, b)
  return a.kind == b.kind and unitsOf(a) == unitsOf(b) and a.at == b.at and a.bid == b.bid and a.buyout == b.buyout
    and a.name == b.name and a.isFull == b.isFull and a.isPart == b.isPart
    and math.abs((a.last or a.at) - (b.last or b.at)) <= Settling.AROUND_END
end

-- Looks for the seating of `waiting`, { mail, from } each (`from`: {
-- character, itemID, name }, what the mail is of), on `seats` with the least
-- strain more than they have, less than `limit`, moving up to `moves` mails
-- there. Between equals the first in order is taken. Returns { strain, mails =
-- { [seat] = <its mails> } }, or nil when it finds none.
local function search(seats, waiting, limit, moves)
  local work = seats[1] and seats[1].work or { left = 0, most = 0 }
  local best, stopAt = { strain = limit }, math.max(work.left - work.most, work.kept or 0)
  local placed, seatsFor, byEnd = {}, {}, {}
  local function isSpent()
    return work.left <= stopAt
  end

  -- Whether the seats have too little room for the mails waiting, leaving out
  -- those with less than the smallest of them needs.
  local function isTooFull()
    local wanted, smallest, room = 0, math.huge, 0
    for _, entry in ipairs(waiting) do
      local units = unitsOf(entry.mail)
      wanted, smallest = wanted + units, math.min(smallest, entry.canSplit and 1 or units)
    end
    for _, seat in ipairs(seats) do
      room = room + (seat.room >= smallest and seat.room or 0)
    end
    return room < wanted
  end

  local try
  -- With every mail seated: moves one of another seat to a strained one that
  -- has room for it, as a sale to the auction whose return left its units.
  local function fill(strain, movesLeft)
    for _, seat in ipairs(seats) do
      for _, other in ipairs(seat.room > 0 and not isSpent() and strainOf(seat) > 0 and seats or {}) do
        for index = other ~= seat and not isSpent() and #other.mails or 0, 1, -1 do
          local mail = other.mails[index]
          work.left = work.left - 1
          local isFree = not isSpent() and not placed[mail]
          if isFree and unitsOf(mail) <= seat.room and canSit(seat, mail, other.posting) then
            local before = strainOf(seat) + strainOf(other)
            stand(other, index)
            sit(seat, mail)
            try(strain + strainOf(seat) + strainOf(other) - before, movesLeft - 1)
            stand(seat)
            sit(other, mail, index)
          end
        end
      end
    end
  end

  function try(strain, movesLeft)
    if strain - (movesLeft > 0 and MONEY_TO_COME or 0) >= best.strain or isSpent()
      or (movesLeft == 0 and best.strain <= strain + UNSEATED and isTooFull()) then
      return
    end
    local entry = table.remove(waiting)
    if not entry then
      if movesLeft > 0 then
        fill(strain, movesLeft)
      end
      strain = strain + crossedStrain(seats)
      if strain < best.strain then
        best = { strain = strain, mails = {} }
        for _, seat in ipairs(seats) do
          best.mails[seat] = { unpack(seat.mails) }
        end
      end
      work.left = work.left - #seats
      return
    end
    local mail = entry.mail
    placed[mail] = true
    local whole = mail.whole or mail
    if not seatsFor[whole] then
      seatsFor[whole] = {}
      for _, seat in ipairs(inOrder(seats, mail, byEnd)) do
        if canSit(seat, mail, entry.from) then
          table.insert(seatsFor[whole], seat)
        end
      end
      work.left = work.left - #seats
    end
    local ordered = seatsFor[whole]
    -- The rest of a sale cut in two is of a commodity's units, though the whole
    -- can be of an item's auction.
    local function canHave(seat)
      return mail.whole == nil or sellsUnits(seat.posting)
    end

    -- Seats the mail, tries the rest, and takes it off again. What the seat
    -- strained before its mails made way is `before`.
    local function trySeat(seat, before, movesAfter)
      sit(seat, mail)
      try(strain + strainOf(seat) - before, movesAfter)
      stand(seat)
    end
    -- A sale of more units than one has room for fills it, and the rest goes
    -- to those after it.
    -- When a seat takes it at no strain, those after it that have none can do no
    -- better: they are looked at last, and only when what follows needs it.
    local options, later, isMet = {}, {}, false
    local function measureAt(order, isLast)
      local seat, first, rest = ordered[order], mail, nil
      if seat.room > 0 and seat.room < unitsOf(mail) and canSplit(seat.posting, mail) then
        first, rest = cut(mail, seat.room)
      end
      if seat.room >= unitsOf(first) and canHave(seat) then
        local before = strainOf(seat)
        if isMet and before == 0 then
          table.insert(later, order)
          return
        end
        sit(seat, first)
        table.insert(options, {
          seat = seat, before = before, strain = strainOf(seat) - before + (rest and SPLIT or 0),
          order = order, first = first, rest = rest,
        })
        stand(seat)
        isMet = isMet or movesLeft == 0 and not isLast and options[#options].strain == 0
      end
    end
    for order = entry.after or 1, #ordered do
      measureAt(order)
    end
    local function sortOptions()
      table.sort(options, function(a, b)
        if a.strain ~= b.strain then
          return a.strain < b.strain
        end
        return a.order < b.order
      end)
    end
    sortOptions()
    local function tryOption(option, movesAfter)
      if option.rest then
        placed[option.first] = true
        sit(option.seat, option.first)
        table.insert(waiting, { mail = option.rest, from = entry.from, after = option.order + 1, canSplit = true })
        try(strain + strainOf(option.seat) - option.before + SPLIT, movesAfter)
        table.remove(waiting)
        stand(option.seat)
      else
        trySeat(option.seat, option.before, movesAfter)
      end
    end
    for _, option in ipairs(options) do
      tryOption(option, movesLeft)
    end
    if later[1] and strain < best.strain and not isSpent() then
      options, isMet = {}, false
      for _, order in ipairs(later) do
        measureAt(order, true)
      end
      sortOptions()
      for _, option in ipairs(options) do
        tryOption(option, movesLeft)
      end
    end

    -- Whether one like the mail at `index` that can move too is before it, from
    -- `first` on: what follows from this one's move follows from that one's.
    local function hasTwin(mails, first, index)
      for each = first, index - 1 do
        if not placed[mails[each]] and isAlike(mails[each], mails[index]) then
          return true
        end
      end
      return false
    end
    -- Others make way, for all of it or for a part.
    local function makeWay(order, first, movesAfter, before)
      local seat = ordered[order]
      for index = #seat.mails, first, -1 do
        if not placed[seat.mails[index]] and not isSpent() and not hasTwin(seat.mails, first, index) then
          work.left = work.left - 1
          local other = stand(seat, index)
          table.insert(waiting, { mail = other, from = seat.posting })
          if seat.room >= unitsOf(mail) then
            trySeat(seat, before, movesAfter)
          elseif canSplit(seat.posting, mail) then
            local part, rest = cut(mail, seat.room)
            tryOption({ seat = seat, before = before, order = order, first = part, rest = rest }, movesAfter)
          end
          if movesAfter > 0 then
            makeWay(order, index, movesAfter - 1, before)
          end
          table.remove(waiting)
          sit(seat, other, index)
        end
      end
    end
    for order = entry.after or 1, movesLeft > 0 and #ordered or 0 do
      if canHave(ordered[order]) then
        makeWay(order, 1, movesLeft - 1, strainOf(ordered[order]))
      end
    end

    try(strain + UNSEATED, movesLeft)
    placed[mail] = nil
    table.insert(waiting, entry)
  end
  try(0, moves)
  return best.mails and best or nil
end

-- Seats `waiting` with few moves before many, as what is wrong is mostly put
-- right by a few. Both as `search` takes them. Returns `best`, what was found
-- before, or better: as `search` does, nil when none fits, with less than
-- ODD_UNITS more strain than the `least` it can be.
local function withMoves(seats, waiting, least, most, best)
  for moves = 0, most do
    if not best or best.strain > least + (moves > 1 and FITS_WELL or 0) then
      best = search(seats, waiting, best and best.strain or least + ODD_UNITS - 1, moves) or best
    end
  end
  return best
end

-- When Kezan knew of the last mail seated here.
local function lastMailAt(seat)
  local at = 0
  for _, mail in ipairs(seat.mails) do
    at = math.max(at, mail.at)
  end
  return at
end

-- Seats `waiting` on `seats`, both as `search` takes them, at the least
-- strain, moving mails there when that is better. Returns the new mails of
-- the seats that change, { [seat] = <its mails> }, and maybe of others.
-- Postings that all went as they should are left alone while the others have
-- a good place for it. Then those with mail since one of the others was made
-- are looked at with them, and when no good place is found, those with mail since
-- the first that can have it was made. isSeen: the mail is only seen.
local function solve(seats, waiting, isSeen)
  -- One no posting can have, whatever else is on it, moves none.
  local firstAt = math.huge
  for _, entry in ipairs(waiting) do
    for _, seat in ipairs(seats) do
      if canSit(seat, entry.mail, entry.from) then
        firstAt = math.min(firstAt, seat.posting.postedAt)
      end
    end
  end
  if firstAt == math.huge then
    return {}
  end
  local least = crossedStrain(seats)
  for _, entry in ipairs(waiting) do
    least = least + leastStrain(seats, entry.mail)
  end
  -- The unsettled seats and those with mail since `at`, and when the first
  -- of them with room was posted.
  local function seatsSince(at)
    local list, since = {}, math.huge
    for _, seat in ipairs(seats) do
      if seat.room > 0 or strainOf(seat) > 0 or lastMailAt(seat) >= at then
        table.insert(list, seat)
        since = math.min(since, seat.room > 0 and seat.posting.postedAt or since)
      end
    end
    return list, since
  end
  local unsettled, since = seatsSince(math.huge)
  local lately = seatsSince(since)
  local all, work = firstAt < since and seatsSince(firstAt) or lately, seats[1].work
  -- Fewer seats leave an eighth of what may be tried for more of them.
  local function among(some, more, best)
    work.kept = more and #more > #some and math.floor(work.left / 8) or 0
    best = withMoves(some, waiting, least, MOST_MOVED, best)
    work.kept = 0
    return best
  end
  local best = among(unsettled, all)
  if #lately > #unsettled then
    best = among(lately, all, best)
  end
  if #all > #lately and (not best or best.strain > least + FITS_WELL) then
    best = among(all, nil, best)
  end
  -- One mail is of no posting Kezan knows: the one that fits worst. For a mail
  -- taken there is always enough left to look for that.
  if not isSeen then
    work.left = math.max(work.left, LAST_WORK + 4 * #lately)
  end
  best = best or search(lately, waiting, math.huge, 1)
  return best and best.mails or {}
end

-- Whether an expiry goes to the seat `a` before `b`, as in inOrder.
local function endsNearer(a, b, mail)
  local aEnds, bEnds = a.ends, b.ends
  local aEnded, bEnded = aEnds - mail.at <= Settling.AROUND_END, bEnds - mail.at <= Settling.AROUND_END
  if aEnded ~= bEnded then
    return aEnded
  elseif aEnded and aEnds ~= bEnds then
    return aEnds > bEnds
  end
  return a.posting.id < b.posting.id
end

-- What it gains to move a mail to the seat `to` from `from`, when both can
-- have it: more than 0 when `to` is before the other in the order it is tried
-- on them. The units count first, then those sold, then those cancelled.
local function gainOf(mail, from, to)
  local isBefore = to.posting.id < from.posting.id
  if mail.kind == EXPIRED then
    isBefore = endsNearer(to, from, mail)
  end
  local gain = unitsOf(mail) * (4096 + (mail.kind == SOLD and 2 or mail.kind == CANCELLED and 1 or 0))
  return isBefore and gain or -gain
end

-- The one kind of the mails on a seat, true for several, nil for none; and
-- when Kezan knew of the last. Worked out once until its mails change.
local function mailsOn(seat)
  if seat.summedUp ~= seat.mails or seat.summedUpTo ~= #seat.mails then
    seat.kind, seat.lastAt = nil, 0
    for _, mail in ipairs(seat.mails) do
      seat.kind = (seat.kind == nil or seat.kind == mail.kind) and mail.kind or true
      seat.lastAt = math.max(seat.lastAt, mail.at)
    end
    seat.summedUp, seat.summedUpTo = seat.mails, #seat.mails
  end
  return seat.kind, seat.lastAt
end

-- Whether a swap of mails between two seats can gain anything: not when both
-- are full of mails of one kind, nor when the older one is full of mails known
-- of before the other was made.
local function canGain(a, b)
  local older, newer = a, b
  if b.posting.id < a.posting.id then
    older, newer = b, a
  end
  local olderKind, lastAt = mailsOn(older)
  local newerKind = mailsOn(newer)
  if older.room == 0 then
    local isMixed = olderKind == true or newerKind ~= nil and olderKind ~= nil and newerKind ~= olderKind
    return (isMixed or newer.room > 0) and lastAt >= newer.posting.postedAt
  end
  return newerKind ~= nil or olderKind == EXPIRED or olderKind == true
end

-- Between two seats that can have their mails either way at the same strain,
-- the most units go to the first in order, so that it doesn't matter which
-- mail came first. Moves up to MOST_SWAPPED mails at once. `budget.left` is
-- what may still be tried, as long as the mail's share lasts. Whether anything
-- moved.
local function swap(a, b, budget)
  local movable = {}
  for _, pair in ipairs({ { a, b }, { b, a } }) do
    for _, mail in ipairs(pair[1].mails) do
      if canSit(pair[2], mail, pair[1].posting) then
        table.insert(movable, { mail = mail, isOfA = pair[1] == a, gain = gainOf(mail, pair[1], pair[2]) })
      end
    end
  end
  budget.left = budget.left - 1
  local strain, unseen, unmet = strainOf(a) + strainOf(b), a.unseen + b.unseen, a.unmet + b.unmet
  local best, moved = { gain = 0 }, {}

  local function mailsWith(seat, isA)
    local mails = {}
    for _, mail in ipairs(seat.mails) do
      if not moved[mail] then
        table.insert(mails, mail)
      end
    end
    for _, entry in ipairs(movable) do
      if moved[entry.mail] and entry.isOfA ~= isA then
        table.insert(mails, entry.mail)
      end
    end
    return {
      posting = seat.posting, fixed = seat.fixed, mails = mails, names = seat.names, work = seat.work, ends = seat.ends,
    }
  end
  -- gain, and the units `a` has more, with those moved so far.
  local function try(first, count, gain, units)
    if gain > best.gain and units <= a.room and -units <= b.room then
      local newA, newB = mailsWith(a, true), mailsWith(b, false)
      if strainOf(newA) + strainOf(newB) <= strain and newA.unseen + newB.unseen <= unseen
        and newA.unmet + newB.unmet <= unmet then
        best = { gain = gain, units = units, a = newA, b = newB }
      end
    end
    for index = count < MOST_SWAPPED and first or math.huge, #movable do
      if budget.left <= 0 or a.work.left <= 0 then
        return
      end
      budget.left = budget.left - 1
      local entry = movable[index]
      local size = unitsOf(entry.mail)
      moved[entry.mail] = true
      try(index + 1, count + 1, gain + entry.gain, units + (entry.isOfA and -size or size))
      moved[entry.mail] = nil
    end
  end
  try(1, 0, 0, 0)
  if best.a then
    a.mails, a.room, a.strain = best.a.mails, a.room - best.units, nil
    b.mails, b.room, b.strain = best.b.mails, b.room + best.units, nil
  end
  return best.a ~= nil
end

-- Gives the seats that change their mails (mailsOf, as solve returns them).
local function giveMails(seats, mailsOf)
  for _, seat in ipairs(seats) do
    local mails = mailsOf[seat]
    if mails then
      seat.mails, seat.strain = mails, nil
      seat.room = seat.posting.quantity - seat.fixed.sold - seat.fixed.expired - seat.fixed.cancelled
      for _, mail in ipairs(mails) do
        seat.room = seat.room - unitsOf(mail)
      end
    end
  end
end

-- Puts the mails of the seats that change (mailsOf, as solve returns them)
-- where they would be whichever of them came first, as far as `swap` does.
-- Returns the same, with what else changes.
local function inOneOrder(seats, mailsOf)
  giveMails(seats, mailsOf)
  local queue, isQueued, budget = {}, {}, { left = math.min(MOST_SWAPS, seats[1] and seats[1].work.left or 0) }
  local function add(seat)
    if not isQueued[seat] then
      isQueued[seat] = true
      table.insert(queue, seat)
    end
  end
  for _, seat in ipairs(seats) do
    if mailsOf[seat] then
      add(seat)
    end
  end
  while queue[1] and budget.left > 0 do
    local seat = table.remove(queue, 1)
    isQueued[seat] = nil
    for _, other in ipairs(seats) do
      local isLeft = budget.left > 0 and seat.work.left > 0
      if other ~= seat and isLeft and canGain(seat, other) and swap(seat, other, budget) then
        mailsOf[seat], mailsOf[other] = seat.mails, other.mails
        add(seat)
        add(other)
      end
    end
  end
  return mailsOf
end

-- The character's postings of an item as seats, oldest first, those the group
-- (Settling.newGroup) has kept.
local function seatsOf(postings, from, group)
  local names, seats = {}, {}
  for _, posting in ipairs(postings) do
    if posting.character == from.character then
      names[posting.name] = true
      if posting.name == from.name or (from.itemID ~= nil and posting.itemID == from.itemID) then
        group.seats[posting] = group.seats[posting] or seatOf(posting, names, group.work)
        table.insert(seats, group.seats[posting])
      end
    end
  end
  return seats
end

-- Up to `count` mails to seat at one time, which share what is tried for
-- them, and the seats: those one event proves taken, or, with isSeen, those a
-- look at the inbox shows. What is asked of Settling.seat has to be done before
-- the next, and nothing else that a seating goes by may change in between.
function Settling.newGroup(count, isSeen)
  return { seats = {}, left = Settling.MOST_WORK, count = math.max(count, 1), isSeen = isSeen,
    work = { left = 0, most = Settling.MOST_WORK / 2 } }
end

-- What Settling.seat last gave for this group was not done: the seats are read
-- from the postings again.
function Settling.seatsUnmoved(group)
  group.seats = {}
end

-- Shares out what a group may still try: runs `seatIt` with the part of one
-- more mail.
local function withShare(group, seatIt)
  local share = math.floor(group.left / group.count)
  group.work.left = share
  local changes = seatIt()
  group.left = math.max(0, group.left - share + math.max(0, group.work.left))
  group.count = math.max(1, group.count - 1)
  return changes
end

-- Whether a mail of the item `from` can be of a posting (canSit).
function Settling.canBeOf(posting, mail, from)
  return canSit({ posting = posting }, mail, from)
end

-- What giving the seats these mails (solve) changes: { off, on }, lists of {
-- posting, mail }, and in `on` the sale the mail is a part of (whole), if it is
-- of several postings.
local function changesOf(seats, mailsOf)
  local changes = { off = {}, on = {} }
  for _, seat in ipairs(seats) do
    local was, is = {}, {}
    for _, mail in ipairs(mailsOf[seat] and seat.posting.mails or {}) do
      was[mail] = true
    end
    for _, mail in ipairs(mailsOf[seat] or {}) do
      is[mail] = true
      if not was[mail] then
        table.insert(changes.on, { posting = seat.posting, mail = mail, whole = mail.whole })
        mail.isPart = isPartOf(mail) or nil
        mail.whole = nil
      end
    end
    for _, mail in ipairs(mailsOf[seat] and seat.posting.mails or {}) do
      if not is[mail] then
        table.insert(changes.off, { posting = seat.posting, mail = mail })
      end
    end
  end
  return changes
end

-- Where a mail just taken goes, of the item `from`, { character, itemID, name
-- }: the changes to make, as { off, on }, lists of { posting, mail }, every one
-- of `off` first. The mail is in `on` when it is of a posting, or its parts are
-- (`whole` the mail) when it is a sale of several. `group`: the mails it is one
-- of (Settling.newGroup), if any.
function Settling.seat(postings, from, mail, group)
  group = group or Settling.newGroup(1)
  local seats = seatsOf(postings, from, group)
  return withShare(group, function()
    local mailsOf = solve(seats, { { mail = mail, from = from } }, group.isSeen)
    if group.isSeen then
      giveMails(seats, mailsOf)
      return changesOf(seats, mailsOf)
    end
    return changesOf(seats, inOneOrder(seats, mailsOf))
  end)
end

-- The strain of these seats in all, and the units with no mail.
local function strainIn(seats)
  local strain, room = crossedStrain(seats), 0
  for _, seat in ipairs(seats) do
    strain, room = strain + strainOf(seat), room + seat.room
  end
  return strain, room
end

-- A look at the owned auctions, or a cancel asked for: the postings it says
-- something of go to Settling.seatAgain one after the other, and share the seats
-- and what may be tried (SHARE_AGAIN each).
function Settling.newLook()
  local group = Settling.newGroup(1)
  group.work.most = Settling.SHARE_AGAIN / 2
  return { group = group, ofItem = {} }
end

-- New evidence that auctions of `posting` were still up. Calls change(changes)
-- with the changes to make when it can't have had the mails it has. One with an
-- auction asked to be cancelled that was not can have a cancelled mail of
-- another's cancel: it moves when that is less against the evidence. What `look`
-- (Settling.newLook) has nothing left to try for waits for the next one. The
-- evidence of one posting is seated before the next one's is noted: with two at
-- odds at once, a move that helps the one can hide that the other got worse.
-- `known`, kept from one look to the next: { failed = { [posting] = true }, those
-- with such an auction (Settling.seenUp) still to be tried, tried = { [posting] =
-- <the evidence, summed up> }, those nothing better was found for, which wait
-- until that changes }. One that used up less than a whole share (SHARE_AGAIN)
-- is not done: a later look tries it again.
function Settling.seatAgain(postings, posting, known, change, look)
  local group = look.group
  local item = ("%s %s"):format(tostring(posting.itemID), posting.name)
  look.ofItem[item] = look.ofItem[item] or seatsOf(postings, posting, group)
  local seats, own = look.ofItem[item], group.seats[posting]
  -- Measured before its evidence came.
  own.strain, own.ends = nil, endOf(posting)
  local isGone = strainOf(own) >= GONE_WHILE_UP
  if group.left < Settling.SHARE_AGAIN / 2 or not (isGone or known.failed[posting]) then
    return
  end
  local hasShare = group.left % Settling.SHARE_AGAIN == 0
  local hadFailed = known.failed[posting]
  known.failed[posting] = nil
  local strain, room = strainIn(seats)
  local evidence, isMoved = ("%s %s"):format(strain, room), false
  if known.tried[posting] == evidence then
    return
  end
  group.count = math.ceil(group.left / Settling.SHARE_AGAIN)
  local changes = withShare(group, function()
    local waiting = {}
    while own.mails[1] do
      table.insert(waiting, { mail = stand(own), from = posting })
    end
    local mailsOf = solve(seats, waiting, true)
    giveMails(seats, mailsOf)
    local newStrain, newRoom = strainIn(seats)
    isMoved = next(mailsOf) ~= nil and (isGone or newRoom == room and newStrain < strain)
    return isMoved and changesOf(seats, inOneOrder(seats, mailsOf))
  end)
  if isMoved then
    change(changes)
    return
  end
  group.seats, look.ofItem = {}, {}
  if hasShare or group.work.left > 0 then
    known.tried[posting] = evidence
  else
    known.failed[posting] = hadFailed
  end
end

-- The posting that has the mail `isIt` picks among those of the item `from`,
-- and the mail, the one last taken when it picks several; nil when none has.
function Settling.find(postings, from, isIt)
  local found, itsMail
  for _, posting in ipairs(postings) do
    for _, mail in ipairs(isSameItem({}, from, posting) and posting.mails or {}) do
      if isIt(mail) and (not itsMail or (mail.last or mail.at) > (itsMail.last or itsMail.at)) then
        found, itsMail = posting, mail
      end
    end
  end
  return found, itsMail
end

ns.Settling = Settling
