-- In-game layer: estimated versus sold (ADR 0007). It tells the sales
-- record (Core/Sales.lua) what the player does at the auction house and
-- the mailbox, and never asks either for anything: no query, no post, no
-- cancel, no purchase.
--
-- - Posts: read-only hooks on C_AuctionHouse.PostCommodity and PostItem,
--   and on ConfirmPostCommodity and ConfirmPostItem, which the auction
--   house UI calls when the player confirms a post it warned about, read
--   the item from its bag slot before it leaves. AUCTION_HOUSE_AUCTION_CREATED,
--   or the deposit falling from the player's money at the auction house
--   (ns.onMoneyChange), confirms a post; AUCTION_HOUSE_POST_ERROR drops it.
--   One the client warns about (AUCTION_HOUSE_POST_WARNING) is no post until
--   the player confirms it: a warning dismissed makes no call.
-- - Cancels: a read-only hook on C_AuctionHouse.CancelAuction names the
--   auction cancelled, so that its cancelled mail goes back to the posting
--   that held it.
-- - Mail: read-only hooks on TakeInboxMoney, AutoLootMailItem and
--   TakeInboxItem read the mail they take while it is still in the inbox:
--   a seller's invoice (GetInboxInvoiceInfo) for a sale, or its subject and
--   money when the client gives no invoice; an "Auction expired" or "Auction
--   canceled" mail, known by the client's own subject strings and its item.
--   The money arriving counts a sale, and the mail leaving the inbox
--   (MAIL_INBOX_UPDATE) either (Core/Takes.lua). They are global functions
--   that Blizzard's Open All and open-all addons such as Posty call too,
--   so their takes are seen the same way.
-- - Owned auctions: when the auction house UI, or another addon, has the
--   client list them (OWNED_AUCTIONS_UPDATED), the open postings still
--   listed are marked as seen, with when each ends where the client says
--   (timeLeftSeconds).
--
-- A mail has no ID. Kezan knows one by its signature: its subject, money,
-- attachments and first item, never its days left, which stand still
-- while the mailbox is open, nor whether it was read. A take of the same
-- mail before the inbox changed is the same take. The items of an auction
-- that came back are taken one attachment at a time, each known by its
-- subject, item and count, and each counts once that attachment has left
-- the inbox: so a take that leaves part of the mail behind, as when the
-- bags are full, counts only what left.
--
-- For other modules:
--   ns.sales, the sales record, nil until the saved variables load.
--   ns.openListings(character, mailSeen) lists the character's open
--     postings still up, or every character's when it is nil: { itemID,
--     link, name, quantity, unitPrice, ... } each (Sales:openListings, which
--     says what mailSeen, optional, is); empty before load.
--   ns.onSalesChange(handler) calls handler() after a posting, cancel, sale
--     or return is recorded, and within a minute of an auction's time being
--     up, when it is no listing any more and its mail is awaited.
--   ns.saleInvoice(index) gives the seller's invoice of the inbox's mail
--     at `index`, { name, quantity, bid, buyout, ... }, read now or kept
--     from an earlier read of the same mail, or nil when it is no sale or
--     none was ever given; for net worth's mail gold (Game/Inventory.lua).
--   ns.isSaleMail(index) says whether the inbox's mail at `index` is of a
--     sale, by its subject or its invoice; for the ledger (Game/Money.lua).
--   ns.isOutbidMail(index) says whether it gives back a bid that was
--     beaten, by its subject, where the client has that text.
--   ns.returnedMail(index) gives the auction that came back in the inbox's
--     mail at `index`, { kind = "expired" | "cancelled", itemID, name,
--     units, isFull }, or nil when it is none; for net worth's listings.
--     isFull: true when it holds as many stacks as a mail can.

local addonName, ns = ...

local isSecret = ns.isSecret

-- How often the time of the auctions up is looked at, in seconds.
local END_CHECK_SECONDS = 60

local listeners = {}
-- How many postings could still be up when last looked at.
local listed = 0

function ns.onSalesChange(handler)
  table.insert(listeners, handler)
end

local function changed()
  listed = #ns.sales:openListings()
  ns.callEach(listeners)
  ns.changed("sales")
end

function ns.openListings(character, mailSeen)
  if not ns.sales then
    return {}
  end
  return ns.sales:openListings(character, mailSeen)
end

function ns.endedAuctions(character, mailSeen)
  if not ns.sales then
    return {}
  end
  return ns.sales:endedUnseen(character, mailSeen)
end

ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  ns.sales = ns.Sales.new({
    savedState = KezanDB,
    clock = { now = ns.now },
    sessions = function(character, itemID)
      return ns.tracker:sessionsThatLooted(character, itemID)
    end,
    -- The other half of the tally (Game/Outcomes.lua, loaded after).
    gone = function(itemID)
      return ns.outcomes:unitsGone(itemID)
    end,
    comeBack = function(key, itemID, units)
      return ns.outcomes:comeBack(key, itemID, units)
    end,
  })
  if ns.isClockSure() then
    ns.sales:prune()
  end
  listed = #ns.sales:openListings()
  -- Every change of the record is told as it is made (changed); between
  -- two, only the clock takes a posting off the listings.
  C_Timer.NewTicker(END_CHECK_SECONDS, function()
    if #ns.sales:openListings() ~= listed then
      changed()
    end
  end)
end)

-- A value from the game, or nil when it arrived secret.
local function readable(value)
  if isSecret(value) then
    return nil
  end
  return value
end

-- Calls a game function that may be missing, or fail, as some do on an
-- item location that has just gone; its first results, or nil.
local function try(func, ...)
  if type(func) ~= "function" then
    return nil
  end
  local ok, first, second = pcall(func, ...)
  if not ok then
    return nil
  end
  return readable(first), readable(second)
end

-- Posts.

-- The item in a bag slot about to be posted: its item ID, link, name and
-- stack size, or nil when it can't be read.
local function postedItem(location)
  if type(location) ~= "table" or not try(C_Item.DoesItemExist, location) then
    return nil
  end
  local itemID = try(C_Item.GetItemID, location)
  local link = try(C_Item.GetItemLink, location)
  if type(itemID) ~= "number" or type(link) ~= "string" then
    return nil
  end
  local name = try(C_Item.GetItemName, location) or link:match("|h%[(.-)%]|h")
  return itemID, link, name, try(C_Item.GetStackCount, location)
end

-- Kezan's value of a unit posted, by the tracker's `method`, or nil when its
-- price should be checked (Core/PriceDoubt.lua): what it sells for is measured
-- against it for good, and a percent rule offered from that.
local function estimateOf(method, link)
  if not ns.tracker then
    return nil
  end
  local copper, _, detail = ns.tracker[method](ns.tracker, link)
  return not detail.doubt and copper or nil
end

-- What a post call asked for, as the sales record takes it, or nil.
local function postOf(location, duration, call, expectedDeposit)
  local itemID, link, name, stackSize = postedItem(location)
  if not itemID or type(name) ~= "string" then
    return nil
  end
  call.stackSize = stackSize
  local units, unitPrice, auctions, auctionPrice, pricedBy, openingBid = ns.Sales.postedUnits(call)
  if not units then
    return nil
  end
  return {
    character = ns.characterKey(),
    itemID = itemID,
    link = link,
    name = name,
    quantity = units,
    unitPrice = unitPrice,
    duration = readable(duration),
    auctions = auctions,
    auctionPrice = auctionPrice,
    pricedBy = pricedBy,
    openingBid = openingBid,
    estimate = estimateOf("itemValue", link),
    baseEstimate = estimateOf("baseItemValue", link),
    expectedDeposit = expectedDeposit,
  }
end

local function commodityPost(location, duration, quantity, unitPrice)
  local itemID = try(C_Item.GetItemID, location)
  local deposit = itemID and try(C_AuctionHouse.CalculateCommodityDeposit, itemID, duration, quantity)
  return postOf(location, duration, {
    commodity = true, quantity = readable(quantity), unitPrice = readable(unitPrice),
  }, deposit)
end

local function itemPost(location, duration, quantity, bid, buyout)
  local deposit = try(C_AuctionHouse.CalculateItemDeposit, location, duration, quantity)
  return postOf(location, duration, {
    quantity = readable(quantity), bid = readable(bid), buyout = readable(buyout),
  }, deposit)
end

-- Hooks a C_AuctionHouse function after it runs, when the client has it.
-- The hook only reads.
local function hookAuctionHouse(name, readPost, record)
  if type(C_AuctionHouse) == "table" and type(C_AuctionHouse[name]) == "function" then
    hooksecurefunc(C_AuctionHouse, name, function(...)
      local post = ns.sales and readPost(...)
      if post then
        record(post)
      end
    end)
  end
end

hookAuctionHouse("PostCommodity", commodityPost, function(post) ns.sales:postStarted(post, GetTime()) end)
hookAuctionHouse("PostItem", itemPost, function(post) ns.sales:postStarted(post, GetTime()) end)
hookAuctionHouse("ConfirmPostCommodity", commodityPost, function(post) ns.sales:postConfirmed(post) end)
hookAuctionHouse("ConfirmPostItem", itemPost, function(post) ns.sales:postConfirmed(post) end)
-- A cancel names its auction, so that the cancelled mail that follows
-- goes back to the posting that held it (Sales:auctionCancelled).
hookAuctionHouse("CancelAuction", function(auctionID) return readable(auctionID) end,
  function(auctionID)
    if ns.sales:auctionCancelled(auctionID) then
      changed()
    end
  end)

ns.on("AUCTION_HOUSE_AUCTION_CREATED", function(auctionID)
  if ns.sales and ns.sales:auctionCreated(readable(auctionID)) then
    changed()
  end
end)

-- The client can fire these two inside the post call, before its hook runs, or
-- once the server has answered: the time, which stands still within a frame,
-- tells which post they are of.
ns.on("AUCTION_HOUSE_POST_ERROR", function()
  if ns.sales then
    ns.sales:postFailed(GetTime())
  end
end)

ns.on("AUCTION_HOUSE_POST_WARNING", function()
  if ns.sales then
    ns.sales:postWarned(GetTime())
  end
end)

-- Deposits, and the money of sales taken from the mailbox.
ns.onMoneyChange(function(category, delta)
  if ns.sales and ns.sales:moneyChanged(ns.characterKey(), delta, category) then
    changed()
  end
end)

-- Owned auctions, as the client listed them.
ns.on("OWNED_AUCTIONS_UPDATED", function()
  if not ns.sales or type(C_AuctionHouse) ~= "table" then
    return
  end
  local count = try(C_AuctionHouse.GetNumOwnedAuctions) or 0
  local sold = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold
  local rows = {}
  for index = 1, count do
    local info = try(C_AuctionHouse.GetOwnedAuctionInfo, index)
    if type(info) == "table" then
      local itemKey = readable(info.itemKey)
      table.insert(rows, {
        auctionID = readable(info.auctionID),
        itemID = type(itemKey) == "table" and readable(itemKey.itemID) or nil,
        active = readable(info.status) ~= sold,
        timeLeftSeconds = readable(info.timeLeftSeconds),
      })
    end
  end
  ns.sales:ownedAuctions(ns.characterKey(), rows)
  changed()
end)

-- Mail.

-- The most items a mail holds (ATTACHMENTS_MAX_RECEIVE in Blizzard's mail
-- frame).
local MAX_ATTACHMENTS = 16

-- A pattern that matches what the client's format string makes of one
-- name: "Auction expired: %s" matches "Auction expired: Silk Cloth".
local function subjectPattern(format)
  if type(format) ~= "string" then
    return nil
  end
  local escaped = format:gsub("[%%%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
  local pattern = escaped:gsub("%%%%s", "(.+)", 1)
  return "^" .. pattern .. "$"
end

-- The subjects of auctions that came back, by the client's own strings.
local RETURNED = {
  { kind = "expired", pattern = subjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT) },
  { kind = "cancelled", pattern = subjectPattern(AUCTION_REMOVED_MAIL_SUBJECT) },
}
local SOLD_SUBJECT = subjectPattern(AUCTION_SOLD_MAIL_SUBJECT)
local OUTBID_SUBJECT = subjectPattern(AUCTION_OUTBID_MAIL_SUBJECT)

local withoutCount = ns.Sales.withoutCount

-- What a mail's header says: its subject, money, number of items, and
-- first item's quantity and link; nil when it can't be read.
local function header(index)
  if type(GetInboxHeaderInfo) ~= "function" then
    return nil
  end
  local _, _, _, subject, money, _, _, itemCount, _, _, _, _, _, firstQuantity, firstLink = GetInboxHeaderInfo(index)
  subject = readable(subject)
  if type(subject) ~= "string" then
    return nil
  end
  return {
    subject = subject,
    money = readable(money),
    itemCount = readable(itemCount),
    firstQuantity = readable(firstQuantity),
    firstLink = readable(firstLink),
  }
end

-- How Kezan knows a mail without an ID: never by its days left, which
-- stand still while the mailbox is open, nor by whether it was read.
local function signature(mail)
  return table.concat({
    mail.subject, tostring(mail.money), tostring(mail.itemCount), tostring(mail.firstQuantity),
    tostring(mail.firstLink),
  }, "\031")
end

-- How Kezan knows one attachment of an auction that came back: the
-- mail's subject, the item and its count.
local ATTACHMENT = "attachment"
local function attachmentSignature(subject, itemID, count)
  return table.concat({ ATTACHMENT, subject, tostring(itemID), tostring(count) }, "\031")
end

-- The item ID, count and name in one attachment slot of the mail at `index`,
-- or nil when the slot is empty or can't be read.
local function attachmentAt(index, slot)
  if type(GetInboxItem) ~= "function" then
    return nil
  end
  local name, itemID, _, count = GetInboxItem(index, slot)
  name, itemID, count = readable(name), readable(itemID), readable(count)
  if type(itemID) ~= "number" then
    return nil
  end
  return itemID, type(count) == "number" and count or 1, type(name) == "string" and name ~= "" and name or nil
end

-- How many times the inbox changed: a take of the same mail with nothing
-- changed in between is the same take.
local inboxChanges = 0

-- How many of the inbox's attachments have each attachment signature,
-- read in one pass over the mails that hold items, and kept until the
-- inbox changes.
local attachmentCounts, attachmentCountsAt
local function countAttachments()
  if attachmentCountsAt == inboxChanges then
    return attachmentCounts
  end
  attachmentCounts, attachmentCountsAt = {}, inboxChanges
  local numItems = try(GetInboxNumItems) or 0
  for index = 1, numItems do
    local mail = header(index)
    if mail and type(mail.itemCount) == "number" and mail.itemCount > 0 then
      for slot = 1, MAX_ATTACHMENTS do
        local itemID, itemCount = attachmentAt(index, slot)
        if itemID then
          local sig = attachmentSignature(mail.subject, itemID, itemCount)
          attachmentCounts[sig] = (attachmentCounts[sig] or 0) + 1
        end
      end
    end
  end
  return attachmentCounts
end

-- The same for whole mails and their signatures.
local mailCounts, mailCountsAt
local function countMails()
  if mailCountsAt == inboxChanges then
    return mailCounts
  end
  mailCounts, mailCountsAt = {}, inboxChanges
  for index = 1, try(GetInboxNumItems) or 0 do
    local mail = header(index)
    if mail then
      local sig = signature(mail)
      mailCounts[sig] = (mailCounts[sig] or 0) + 1
    end
  end
  return mailCounts
end

-- How many of the inbox's mails have the signature `wanted`; for an
-- attachment's signature, how many of its attachments have it.
local function countOf(wanted)
  local isAttachment = wanted:sub(1, #ATTACHMENT + 1) == ATTACHMENT .. "\031"
  return (isAttachment and countAttachments() or countMails())[wanted] or 0
end

-- Whether the inbox holds more mails than it shows.
local function isInboxPartial()
  local shown, total = try(GetInboxNumItems)
  return type(shown) ~= "number" or type(total) ~= "number" or total > shown
end

-- Seller's invoices read while the mailbox is open, by signature, for a
-- take whose invoice the client won't give at that moment.
local invoices = {}

-- A seller's invoice for the mail at `index`, or nil.
local function invoiceAt(index)
  if type(GetInboxInvoiceInfo) ~= "function" then
    return nil
  end
  local invoiceType, itemName, _, bid, buyout, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(index)
  if readable(invoiceType) ~= "seller" or type(readable(itemName)) ~= "string" then
    return nil
  end
  return {
    name = itemName,
    bid = readable(bid),
    buyout = readable(buyout),
    deposit = readable(deposit),
    consignment = readable(consignment),
    quantity = readable(count) or 1,
  }
end

-- Whether a mail is of a sale by its subject.
local function isSale(mail)
  return SOLD_SUBJECT ~= nil and mail.subject:match(SOLD_SUBJECT) ~= nil
end

function ns.saleInvoice(index)
  local mail = header(index)
  return mail and (invoiceAt(index) or invoices[signature(mail)]) or nil
end

function ns.isSaleMail(index)
  local mail = header(index)
  return mail ~= nil and (isSale(mail) or invoiceAt(index) ~= nil)
end

function ns.isOutbidMail(index)
  local mail = OUTBID_SUBJECT and header(index)
  return mail ~= nil and (mail.money or 0) > 0 and mail.subject:match(OUTBID_SUBJECT) ~= nil
end

-- A sale taken from the mail at `index`, as the sales record takes it, or nil
-- for any other mail and for one whose money is gone.
local function saleTaken(index, mail)
  local sig = signature(mail)
  local invoice = invoiceAt(index) or invoices[sig]
  if mail.money == 0 or not (invoice or isSale(mail)) then
    return nil
  end
  local sale = {
    kind = "sold",
    money = mail.money,
    signature = sig,
    inInbox = countOf(sig),
    isPartial = isInboxPartial() or nil,
    take = ("%d|%d|%s"):format(index, inboxChanges, sig),
  }
  if invoice then
    for field, value in pairs(invoice) do
      sale[field] = value
    end
  else
    sale.name, sale.count = withoutCount(mail.subject:match(SOLD_SUBJECT))
  end
  return sale
end

-- What the subject of an auction that came back says: "expired" or
-- "cancelled", and the item's name; nil for any other mail.
local function returnOf(mail)
  for _, returned in ipairs(RETURNED) do
    local name = returned.pattern and mail.subject:match(returned.pattern)
    if name then
      return returned.kind, (withoutCount(name))
    end
  end
  return nil
end

function ns.returnedMail(index)
  local mail = header(index)
  local kind, name
  if mail then
    kind, name = returnOf(mail)
  end
  if not kind then
    return nil
  end
  local itemID, units, stacks = nil, 0, 0
  for slot = 1, MAX_ATTACHMENTS do
    local slotItem, count, itemName = attachmentAt(index, slot)
    if slotItem then
      itemID, units, stacks, name = slotItem, units + count, stacks + 1, itemName or name
    end
  end
  return itemID and {
    kind = kind, itemID = itemID, name = name, units = units, isFull = stacks == MAX_ATTACHMENTS or nil,
  } or nil
end

-- An auction that came back in the mail at `index`: one take for each
-- attachment taken, the one in `slot`, or every one when slot is nil.
-- Returns the list of takes, empty when the mail isn't such an auction.
local function returnTaken(index, mail, slot)
  local kind, name = returnOf(mail)
  local takes = {}
  if not kind then
    return takes
  end
  -- The units of each item the mail holds: every take of this loot says
  -- its item's, and names the loot and the item (mailTake), so that the sales record reads
  -- what is left in the mail by what it recorded, whichever stack leaves
  -- first, as when the bags fill.
  local mailUnits, stacks = {}, 0
  local loot = ("%d|%d|%s"):format(index, inboxChanges, signature(mail))
  for each = 1, MAX_ATTACHMENTS do
    local itemID, count = attachmentAt(index, each)
    if itemID then
      mailUnits[itemID], stacks = (mailUnits[itemID] or 0) + count, stacks + 1
    end
  end
  for each = slot or 1, slot or MAX_ATTACHMENTS do
    local itemID, count, itemName = attachmentAt(index, each)
    if itemID then
      local link = try(GetInboxItemLink, index, each)
      if type(link) ~= "string" and each == 1 then
        link = mail.firstLink
      end
      local sig = attachmentSignature(mail.subject, itemID, count)
      table.insert(takes, {
        kind = kind,
        name = itemName or name,
        itemID = itemID,
        link = link,
        quantity = count,
        signature = sig,
        inInbox = countOf(sig),
        mailUnits = mailUnits[itemID],
        mailTake = loot .. "|" .. itemID,
        isFull = stacks == MAX_ATTACHMENTS or nil,
        take = ("%d|%d|%d|%s"):format(index, inboxChanges, each, sig),
      })
    end
  end
  return takes
end

local function taken(mail)
  if mail and ns.sales then
    ns.sales:mailTaken(ns.characterKey(), mail)
  end
end

local function eachTaken(takes)
  for _, take in ipairs(takes) do
    taken(take)
  end
end

-- Hooks a global function after it runs, when the client has it. The
-- hook only reads, and reads the mail while it is still in the inbox: the
-- server answers later.
local function hookAfter(name, hook)
  if type(_G[name]) == "function" then
    hooksecurefunc(name, hook)
  end
end

hookAfter("TakeInboxMoney", function(index)
  local mail = header(index)
  if mail then
    taken(saleTaken(index, mail))
  end
end)

hookAfter("AutoLootMailItem", function(index)
  local mail = header(index)
  if mail then
    local sale = saleTaken(index, mail)
    if sale then
      taken(sale)
    else
      eachTaken(returnTaken(index, mail, nil))
    end
  end
end)

hookAfter("TakeInboxItem", function(index, slot)
  local mail = header(index)
  if mail then
    eachTaken(returnTaken(index, mail, slot or 1))
  end
end)

-- Reads the seller's invoices the inbox shows, for takes that come when
-- the client won't give one; never opens a mail to do so.
local function readInvoices()
  local numItems = try(GetInboxNumItems) or 0
  for index = 1, numItems do
    local mail = header(index)
    if mail and isSale(mail) then
      local sig, invoice = signature(mail), invoiceAt(index)
      invoices[sig] = invoice or invoices[sig]
      if invoice then
        ns.sales:invoiceRead(sig, invoice)
      end
    end
  end
end

local isMailOpen = false

-- Which auctions' mails the inbox holds, as Sales:inboxSeen takes them, and
-- whether there can be more; nil when the client doesn't say.
local function readInbox()
  local numItems = try(GetInboxNumItems)
  if type(numItems) ~= "number" then
    return nil, true
  end
  local mails, isPartial = {}, isInboxPartial()
  for index = 1, numItems do
    local mail = header(index)
    local sale = mail and ns.saleInvoice(index)
    if not mail then
      isPartial = true
    elseif sale or isSale(mail) then
      -- One whose money is gone was taken.
      if mail.money ~= 0 then
        table.insert(mails, sale and {
          kind = "sold", name = sale.name, units = sale.quantity, bid = sale.bid, buyout = sale.buyout,
        } or { kind = "sold", name = (withoutCount(mail.subject:match(SOLD_SUBJECT))) })
      end
    else
      table.insert(mails, ns.returnedMail(index))
    end
  end
  return mails, isPartial
end

ns.on("MAIL_INBOX_UPDATE", function()
  inboxChanges = inboxChanges + 1
  if not ns.sales then
    return
  end
  readInvoices()
  -- Only the open mailbox shows what is in the mail.
  local mails, isPartial = nil, true
  if isMailOpen then
    mails, isPartial = readInbox()
  end
  local recorded = #ns.sales:inboxChanged(countOf, ns.characterKey(), not isPartial and mails or nil)
  if mails then
    ns.sales:inboxSeen(ns.characterKey(), mails, isPartial)
  end
  if recorded > 0 then
    changed()
  end
end)

ns.onWindow(function(window, isOpen)
  if window == "mail" then
    isMailOpen = isOpen
    invoices = isOpen and invoices or {}
  end
end)
