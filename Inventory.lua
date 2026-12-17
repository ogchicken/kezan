-- In-game layer: the inventory snapshots behind net worth, and the net
-- worth report the Net worth section shows (Core/NetWorth.lua).
--
-- Kezan reads the logged-in character's own items through C_Container:
-- - the bags (the backpack, the equipped bags and the reagent bag) after
--   every bag update, gathered into one read a second after the first,
--   since BAG_UPDATE_DELAYED comes in bursts while looting or sorting;
-- - the bank while it is open: when it opens, at every bag or bank slot
--   update while it stays open, and once more as it closes. Forever's bank
--   frame shows the bank as the containers of C_Bank's purchased bank
--   tabs, and so does Kezan; the account bank too, only where
--   C_Bank.CanViewBank says the client has one.
-- A read with a secret value in it, or a bag or bank read that finds no
-- slot at all, as before the client has loaded them, is dropped, so what
-- was last seen stands; so is a read as the bank closes that finds it
-- empty, in case the client has let go of its items by then. Only item
-- IDs and counts are kept, with how many are bound.
--
-- While the mailbox is open, Kezan also reads the gold its inbox holds,
-- sales' money included, at every inbox update: the gold of every mail
-- the inbox shows (the client shows at most 50 at a time, which the
-- figure then says), as the character's mail gold, with the units whose
-- sale money it holds, by the seller's invoices. Taking a mail's gold
-- takes it off at once, should the mailbox close before the next read. A
-- read with a secret value in it is dropped. The listings leave out the
-- units whose sale money is in the mail: they are sold, though their
-- postings stay open until the mail is taken.
--
-- The report adds, when they are there, Syndicator's characters
-- (SyndicatorInventory.lua) and each character's AH listings still up from
-- the sales store, which Kezan reads through ns.openListings(character):
-- a list of { itemID, quantity, link } listings, link optional, or nil.
-- Without that function the report has no listings. A posting whose
-- auction has ended is not in it: what it became waits in the mail.
--
-- A report values each item once, by its link and binding, and without
-- its sales unless the slow-seller rule needs them (Tracker:itemValue).
-- An item the client has not loaded is asked for and counts as pending,
-- as does gear valued at its disenchant value while one of its materials
-- has not loaded; ns.netWorthWaitsFor(itemID) says whether the last
-- report waited for that item, or for any while it waits for a material,
-- so that the Net worth section rebuilds only for item info it needs.
--
-- Once a day per character the report's net worth is kept as a snapshot,
-- with its gold and items for the change split, a little after login and
-- at each report after that, so a character's first report of the day
-- sets it; a character whose items are still loading waits for a later
-- one: one more try after login, then the next report.
--
-- For other modules:
--   ns.netWorth, the session core's net worth, nil until the saved
--     variables load.
--   ns.netWorthReport() builds the report (NetWorth:report), keeping
--     today's snapshots; nil before the saved variables load.
--   ns.netWorthWaitsFor(itemID) is true when the last report could not
--     value that item yet, its info not loaded, and for every item while
--     it waits for a disenchant material.
--   ns.onInventoryChange(handler) calls handler() after Kezan or
--     Syndicator sees an inventory change; ns.inventoryChanged() tells
--     the handlers.

local addonName, ns = ...

local isSecret = ns.isSecret

local READ_DELAY = 1 -- seconds from the first bag update to the read
local SNAPSHOT_DELAY = 10 -- seconds from login to the first snapshot
local SNAPSHOT_RETRY = 60 -- seconds to the one more try while items load

local listeners = {}
local bankOpen = false
local readPending = false
-- The items the last report could not value yet, by item ID.
local waitingFor = {}

function ns.onInventoryChange(handler)
  table.insert(listeners, handler)
end

function ns.inventoryChanged()
  ns.callEach(listeners)
end

-- The containers' items as a holding, and how many slots they have; nil
-- when a value came back secret.
local function readContainers(containers)
  local holding = ns.NetWorth.newHolding()
  local slots = 0
  for _, container in ipairs(containers) do
    local count = C_Container.GetContainerNumSlots(container)
    if isSecret(count) then
      return nil
    end
    for slot = 1, count or 0 do
      local info = C_Container.GetContainerItemInfo(container, slot)
      if info then
        if isSecret(info.itemID) or isSecret(info.stackCount) or isSecret(info.isBound) then
          return nil
        end
        ns.NetWorth.addStack(holding, info.itemID, info.stackCount, info.isBound)
      end
    end
    slots = slots + (count or 0)
  end
  return holding, slots
end

local function bagContainers()
  local containers = {}
  for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
    table.insert(containers, bag)
  end
  return containers
end

-- The containers of one bank type's purchased tabs, or nil when the client
-- has no such bank or can't show it (BankDocumentation.lua and Camelot's
-- BankFrame.lua in the Forever UI source).
local function bankContainers(bankType)
  if not C_Bank or type(C_Bank.CanViewBank) ~= "function"
    or type(C_Bank.FetchPurchasedBankTabData) ~= "function" or bankType == nil then
    return nil
  end
  local ok, viewable = pcall(C_Bank.CanViewBank, bankType)
  if not ok or isSecret(viewable) or not viewable then
    return nil
  end
  local fetched, tabs = pcall(C_Bank.FetchPurchasedBankTabData, bankType)
  if not fetched or type(tabs) ~= "table" then
    return nil
  end
  local containers = {}
  for _, tab in ipairs(tabs) do
    if type(tab) == "table" and not isSecret(tab.ID) and type(tab.ID) == "number" then
      table.insert(containers, tab.ID)
    end
  end
  return containers
end

local bankTypes = Enum and Enum.BankType or {}

-- Reads one bank type, keeping it when it has slots to read and, as the
-- bank closes, when it holds anything.
local function readBank(bankType, closing, keep)
  local containers = bankContainers(bankType)
  if not containers then
    return false
  end
  local holding, slots = readContainers(containers)
  if not holding or slots == 0 or (closing and next(holding.items) == nil) then
    return false
  end
  keep(holding)
  return true
end

local function readNow(closing)
  readPending = false
  if not ns.netWorth then
    return
  end
  local character, now = ns.characterKey(), time()
  local changed = false
  -- The backpack always has slots once the client has loaded the bags: a
  -- read with none, as just after login, keeps the last one.
  local bags, slots = readContainers(bagContainers())
  if bags and slots > 0 then
    ns.netWorth:seen(character, "bags", bags, now)
    changed = true
  end
  if bankOpen then
    changed = readBank(bankTypes.Character, closing, function(holding)
      ns.netWorth:seen(character, "bank", holding, now)
    end) or changed
    changed = readBank(bankTypes.Account, closing, function(holding)
      ns.netWorth:seenAccountBank(holding, now)
    end) or changed
  end
  if changed then
    ns.inventoryChanged()
  end
end

local function readSoon()
  if not readPending then
    readPending = true
    C_Timer.After(READ_DELAY, function()
      readNow(false)
    end)
  end
end

ns.on("BAG_UPDATE_DELAYED", readSoon)
ns.on("PLAYERBANKSLOTS_CHANGED", readSoon)

-- The bank opens through the player interaction manager on Forever, which
-- Money.lua watches; BANKFRAME_OPENED and BANKFRAME_CLOSED are documented
-- too, and either is enough.
local function bankChanged(isOpen)
  if isOpen then
    bankOpen = true
    readSoon()
  elseif bankOpen then
    -- What the bank holds as it closes, so that a deposit made just
    -- before is not missed.
    readNow(true)
    bankOpen = false
  end
end

ns.onWindow(function(window, isOpen)
  if window == "bank" then
    bankChanged(isOpen)
  end
end)
ns.on("BANKFRAME_OPENED", function()
  bankChanged(true)
end)
ns.on("BANKFRAME_CLOSED", function()
  bankChanged(false)
end)

-- The mailbox, open or not, and the gold its inbox holds.
local mailOpen = false

-- The mails whose gold was taken since the last read, by inbox index, so
-- that a take asked for twice comes off once.
local takenSinceRead = {}

-- The gold of the mail at `index`, and when it is a sale's money, the
-- sold item's name and units: nil, or false when a value came back secret.
local function mailGoldAt(index)
  local fetched, _, _, _, _, money = pcall(GetInboxHeaderInfo, index)
  if not fetched or isSecret(money) then
    return false
  end
  if type(money) ~= "number" or money <= 0 then
    return nil
  end
  if type(GetInboxInvoiceInfo) == "function" then
    local invoice = { pcall(GetInboxInvoiceInfo, index) }
    local invoiceType, name, count = invoice[2], invoice[3], invoice[12]
    if invoice[1] and not isSecret(invoiceType) and invoiceType == "seller" and not isSecret(name)
      and type(name) == "string" and not isSecret(count) then
      return money, name, type(count) == "number" and count > 0 and count or 1
    end
  end
  return money
end

local function readMailGold()
  if not mailOpen or not ns.netWorth or type(GetInboxNumItems) ~= "function"
    or type(GetInboxHeaderInfo) ~= "function" then
    return
  end
  local ok, numItems, totalItems = pcall(GetInboxNumItems)
  if not ok or isSecret(numItems) or type(numItems) ~= "number" or isSecret(totalItems) then
    return
  end
  local copper, sold = 0, {}
  for index = 1, numItems do
    local money, name, units = mailGoldAt(index)
    if money == false then
      return
    elseif money then
      copper = copper + money
      if name then
        sold[name] = (sold[name] or 0) + units
      end
    end
  end
  takenSinceRead = {}
  local partial = type(totalItems) == "number" and totalItems > numItems
  ns.netWorth:seenMailGold(ns.characterKey(), copper, time(), sold, partial)
  ns.inventoryChanged()
end

-- A take of the mail's money: it comes off the mail gold at once. The mail
-- is still in the inbox when the hook runs; the server answers later.
local function mailGoldTaken(index)
  if not ns.netWorth or takenSinceRead[index] or type(GetInboxHeaderInfo) ~= "function" then
    return
  end
  local money, name, units = mailGoldAt(index)
  if money then
    takenSinceRead[index] = true
    ns.netWorth:mailGoldTaken(ns.characterKey(), money, name, units)
    ns.inventoryChanged()
  end
end

for _, take in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
  if type(_G[take]) == "function" then
    hooksecurefunc(take, mailGoldTaken)
  end
end

ns.onWindow(function(window, isOpen)
  if window == "mail" then
    mailOpen = isOpen
  end
end)
ns.on("MAIL_INBOX_UPDATE", readMailGold)

-- The day it is in the player's time, as snapshots are keyed.
local function today()
  return date("%Y-%m-%d")
end

-- The open listings of a character as a holding, from the sales store,
-- or nil when it has none. Called only when ns.openListings exists.
local function listingsOf(character)
  local ok, listings = pcall(ns.openListings, character)
  if not ok or type(listings) ~= "table" then
    return nil
  end
  -- Units whose sale money waits in the mail are sold: not listed. They
  -- are matched to the character's ended postings of the item first, which
  -- they most likely came from, and only the rest to postings still up.
  local soldInMail = ns.netWorth:mailSoldUnits(character)
  local fetched, ended = pcall(function()
    return ns.sales and ns.sales:awaitingMail(character) or {}
  end)
  for _, posting in ipairs(fetched and ended or {}) do
    local sold = soldInMail[posting.name]
    if sold and type(posting.quantity) == "number" then
      soldInMail[posting.name] = math.max(0, sold - posting.quantity)
    end
  end
  local holding = ns.NetWorth.newHolding()
  for _, listing in ipairs(listings) do
    if type(listing) == "table" and type(listing.quantity) == "number" then
      local link = type(listing.link) == "string" and listing.link or nil
      local units = listing.quantity
      local sold = type(listing.name) == "string" and soldInMail[listing.name]
      if sold then
        local off = math.min(sold, units)
        units, soldInMail[listing.name] = units - off, sold - off
      end
      ns.NetWorth.addStack(holding, listing.itemID, units, false, link)
    end
  end
  if next(holding.items) == nil then
    return nil
  end
  return holding
end

-- The value port: the item value the tracker gives, by the item's link,
-- or nil while the client has not loaded the item (C_Item.GetItemInfo asks
-- the server for it, and GET_ITEM_INFO_RECEIVED follows), or a disenchant
-- material its value reads (Tracker:itemValueKnown). Which material is
-- not said, so while one is loading any item's info that arrives is
-- waited for.
local function itemValue(itemID, link, bound)
  if not link then
    link = select(2, C_Item.GetItemInfo(itemID))
    if isSecret(link) or not link then
      waitingFor[itemID] = true
      return nil
    end
  end
  if not ns.itemFacts.lookup(link) then
    waitingFor[itemID] = true
    return nil
  end
  local copper, known = ns.tracker:itemValueKnown(link, bound, true)
  if not known then
    waitingFor.material = true
    return nil
  end
  return copper
end

function ns.netWorthWaitsFor(itemID)
  return waitingFor[itemID] == true or waitingFor.material == true
end

function ns.netWorthReport()
  if not ns.netWorth or not ns.ledger or not ns.tracker then
    return nil
  end
  waitingFor = {}
  local day = today()
  local report = ns.netWorth:report({
    known = ns.ledger:characters().characters,
    leftOut = ns.ledger:leftOut(),
    syndicator = ns.syndicatorCharacters and ns.syndicatorCharacters() or nil,
    listings = type(ns.openListings) == "function" and listingsOf or nil,
    itemValue = itemValue,
    today = day,
  })
  ns.netWorth:keepSnapshots(report, day)
  return report
end

-- Snapshots after login, trying once more while items are still loading.
-- A character still loading after that waits for the next report, as when
-- the Net worth section is shown.
local function snapshotSoon(delay, retry)
  C_Timer.After(delay, function()
    local report = ns.netWorthReport()
    if report and report.pending > 0 and retry then
      snapshotSoon(SNAPSHOT_RETRY, false)
    end
  end)
end

ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  -- Built here rather than in Kezan.lua; Kezan.lua's handler, which sets
  -- KezanDB, runs first, since Kezan.lua loads first.
  ns.netWorth = ns.NetWorth.new({ savedState = KezanDB })
end)

ns.on("PLAYER_LOGIN", function()
  readSoon()
  snapshotSoon(SNAPSHOT_DELAY, true)
end)
