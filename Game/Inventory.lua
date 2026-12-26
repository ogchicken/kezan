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
-- the inbox shows (the client shows at most 100 at a time, which the
-- figure then says), as the character's mail gold, with the units whose
-- sale money it holds, by the seller's invoices. Taking a mail's gold
-- takes it off at once, should the mailbox close before the next read. A
-- read with a secret value in it is dropped. The listings leave out the
-- units whose sale money is in the mail: they are sold, though their
-- postings stay open until the mail is taken.
--
-- The report adds, when they are there, Syndicator's characters
-- (Integrations/SyndicatorInventory.lua) and each character's AH listings still up from
-- the sales store, which Kezan reads through ns.openListings(character):
-- a list of { itemID, quantity, link } listings, link optional, or nil.
-- Without that function the report has no listings. A posting whose
-- auction has ended is not in it: what it became waits in the mail, and
-- counts at its item value (ns.endedAuctions) until Kezan sees it there.
--
-- A report values each item once, by its link and binding, and without
-- its sales unless the slow-seller rule needs them (Tracker:itemValue).
-- An item the client has not loaded is asked for and counts as pending,
-- as does gear valued at its disenchant value while one of its materials
-- has not loaded; the pages hear when what was asked for arrives
-- (Game/ItemFacts.lua).
--
-- Once a day per character the report's net worth is kept as a snapshot,
-- with its gold and items for the change split, a little after login and
-- at each report after that, so a character's first report of the day
-- sets it; a character whose items are still loading waits for a later
-- one: one more try after login, then the next report. The first time ever
-- Kezan sees the bank or the mailbox of a character, a report is built at
-- once, so that the day's snapshot has what was there before the player
-- takes any of it (NetWorth:keepSnapshots).
--
-- For other modules:
--   ns.netWorth, the session core's net worth, nil until the saved
--     variables load.
--   ns.netWorthReport() builds the report (NetWorth:report), keeping
--     today's snapshots; nil before the saved variables load.
--   ns.heldItemValue(itemID, link, bound) is the value a report gives a
--     unit of an item, nil while the client has not loaded it, and why its
--     price should be checked, if it should: the value is then what a vendor
--     pays (Tracker:heldValue).
--   ns.inventoryChanged() tells the pages on screen that Kezan or
--     Syndicator saw an inventory change (Game/Changes.lua).

local addonName, ns = ...

local isSecret = ns.isSecret

local READ_DELAY = 1 -- seconds from the first bag update to the read
local SNAPSHOT_DELAY = 10 -- seconds from login to the first snapshot
local SNAPSHOT_RETRY = 60 -- seconds to the one more try while items load

local bankOpen = false
local readPending = false
local snapshotSoon -- defined below; the first look at a bank or a mailbox asks for a snapshot

function ns.inventoryChanged()
  ns.changed("holdings")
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
  local character, now = ns.characterKey(), ns.now()
  local changed, hadBank = false, ns.netWorth:hasSeen(ns.characterKey(), "bank")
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
  if not hadBank and ns.netWorth:hasSeen(character, "bank") then
    snapshotSoon(0, true)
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
-- Game/Money.lua watches; BANKFRAME_OPENED and BANKFRAME_CLOSED are documented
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

-- The gold of the mail at `index`, and when it is a sale's money, the
-- sale, { name, units, bid, buyout }, as its invoice says: nil, or false
-- when a value came back secret.
local function mailGoldAt(index)
  local fetched, _, _, _, _, money = pcall(GetInboxHeaderInfo, index)
  if not fetched or isSecret(money) then
    return false
  end
  if type(money) ~= "number" or money <= 0 then
    return nil
  end
  -- The invoice as the sales record reads it, kept from an earlier read
  -- of the same mail when the client gives none now (Game/Sales.lua).
  local read, invoice = pcall(function()
    return ns.saleInvoice and ns.saleInvoice(index)
  end)
  if read and type(invoice) == "table" and type(invoice.name) == "string" then
    return money, { name = invoice.name, units = invoice.quantity, bid = invoice.bid, buyout = invoice.buyout }
  end
  return money
end

-- The auction that came back in the mail at `index`, { returned }, or nil
-- (Game/Sales.lua).
local function returnedAt(index)
  local read, returned = pcall(function()
    return ns.returnedMail and ns.returnedMail(index)
  end)
  return read and returned and { returned = returned } or nil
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
  local mails = {}
  for index = 1, numItems do
    local money, sale = mailGoldAt(index)
    if money == false then
      return
    end
    mails[index] = money and { copper = money, sale = sale } or returnedAt(index)
  end
  local partial = type(totalItems) == "number" and totalItems > numItems
  local hadMailGold = ns.netWorth:hasSeen(ns.characterKey(), "mailGold")
  if ns.netWorth:seenInbox(ns.characterKey(), mails, numItems, ns.now(), partial) then
    ns.inventoryChanged()
    if not hadMailGold then
      ns.netWorthReport()
    end
  end
end

-- A take of the mail's money: it comes off the mail gold at once, once
-- until the next read (Core/NetWorth.lua). The mail is still in the
-- inbox when the hook runs; the server answers later.
local function mailGoldTaken(index)
  if not ns.netWorth or type(GetInboxHeaderInfo) ~= "function" then
    return
  end
  local money, sale = mailGoldAt(index)
  if money and ns.netWorth:inboxTaken(ns.characterKey(), index, money, sale) then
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
-- A frame later, so that Game/Sales.lua has kept this update's invoices.
ns.on("MAIL_INBOX_UPDATE", function()
  C_Timer.After(0, readMailGold)
end)

-- The day it is in the player's time, as snapshots are keyed.
local function today()
  return date("%Y-%m-%d", ns.now())
end

-- The open listings of a character as a holding, from the sales store,
-- or nil when it has none. Called only when ns.openListings exists. Units
-- in a mail of its inbox are listed no more: they sold or came back.
local function listingsOf(character)
  local ok, listings = pcall(ns.openListings, character, ns.netWorth:mailSeen(character))
  return ok and type(listings) == "table" and ns.NetWorth.listingsHolding(listings) or nil
end

-- The character's units whose auction ended and whose mail Kezan has not
-- seen, from the sales store. Called only when ns.endedAuctions exists.
local function endedOf(character)
  local ok, ended = pcall(ns.endedAuctions, character, ns.netWorth:mailSeen(character))
  return ok and type(ended) == "table" and ended or {}
end

-- The value port: the value the tracker gives an item held, by its link,
-- or nil while the client has not loaded the item, or a disenchant
-- material its value reads (Tracker:heldValue). Asking for either
-- has its arrival told (Game/ItemFacts.lua).
local function itemValue(itemID, link, bound)
  if not link then
    link = select(2, ns.itemInfo(itemID))
    if not link then
      return nil
    end
  end
  if not ns.itemFacts.lookup(link) then
    return nil
  end
  return ns.tracker:heldValue(link, bound)
end

ns.heldItemValue = itemValue

function ns.netWorthReport()
  if not ns.netWorth or not ns.ledger or not ns.tracker then
    return nil
  end
  local day = today()
  local report = ns.netWorth:report({
    known = ns.ledger:characters().characters,
    leftOut = ns.ledger:leftOut(),
    fullNames = ns.Characters.fullNames(ns.db),
    syndicator = ns.syndicatorCharacters and ns.syndicatorCharacters() or nil,
    listings = type(ns.openListings) == "function" and listingsOf or nil,
    ended = type(ns.endedAuctions) == "function" and endedOf or nil,
    itemValue = itemValue,
    today = day,
    now = ns.now(),
  })
  ns.netWorth:keepSnapshots(report, day)
  return report
end

-- Snapshots after login, trying once more while items are still loading.
-- A character still loading after that waits for the next report, as when
-- the Net worth section is shown.
function snapshotSoon(delay, retry)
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
  ns.netWorth = ns.NetWorth.new({ savedState = KezanDB, mayPrune = ns.isClockSure })
end)

ns.on("PLAYER_LOGIN", function()
  readSoon()
  snapshotSoon(SNAPSHOT_DELAY, true)
end)
