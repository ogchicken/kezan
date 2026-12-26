-- In-game layer: watches the player's money for the ledger. It keeps the
-- last GetMoney() reading and, on PLAYER_MONEY, records the difference in
-- the ledger (Core/Ledger.lua) under the money category the money context
-- gives it (Core/MoneyContext.lua, ADR 0006). The first reading after the
-- UI loads sets the base only. Every reading also notes the character's
-- money, faction and class for the Net worth section.
--
-- The money context learns what is open from the windows' events, and
-- what the player just did from read-only hooks and two events:
-- - RepairAllItems, unless the guild bank pays or it costs the player
--   nothing, and the repair cursor (InRepairMode) mark a repair;
-- - TakeInboxMoney, AutoLootMailItem and, for cash on delivery,
--   TakeInboxItem mark a mail taken, with its money: "auction" when it is an
--   auction house sale or gives back a bid that was beaten, else "mail";
-- - BuyMerchantItem marks a purchase, with its item, BuybackItem an item
--   bought back, and C_Container.ContainerRefundItemPurchase a purchase
--   given back, each with its price: the last two take back an earlier
--   change;
-- - QUEST_TURNED_IN with money marks a quest, CHAT_MSG_MONEY a coin loot
--   line.
-- A change nothing explains is checked again a moment later, since the
-- chat line or the quest can come after the change; then it is "other".
-- The session it belongs to is the one of when the money moved.
--
-- For other modules:
--   ns.onMoneyChange(handler) calls handler(category, delta, owner, part)
--     after each change is recorded, once for each part when it is the money
--     of several mails or purchases: category is one of Ledger.CATEGORIES, delta
--     the change in whole copper, positive when gained and negative when
--     spent, owner whose it was when it moved (tracker:moneyOwner), and part
--     what else is known of it: part.isBack, true when it takes back an
--     earlier change, and part.itemID, the item bought or refunded.
--     Handlers run in the order they were added.
--   ns.whenMoneySettled(id, tell) calls tell(isLate, isLeaving) once, when
--     the category of all the money that moved in the session with this id
--     (StoredSession.id) is known: at once, or, isLate true, within
--     LATE_CHECK seconds. isLeaving is true when the game unloads first.
--   ns.onWindow(handler) calls handler(window, isOpen) whenever a window
--     this file watches opens or closes: a money category's window, as
--     the money context knows them ("merchant", "mail", "auction",
--     "training", "flight", "trade", "quest", "loot"), or the bank
--     ("bank") or guild bank ("guildBank"), which move items but have no
--     money category, so the money context never hears of them.

local _, ns = ...

local isSecret = ns.isSecret

-- How long to wait, in seconds, before checking again a change nothing
-- explained.
local LATE_CHECK = 1

local context = ns.MoneyContext.new({ clock = { now = GetTime } })
local lastMoney -- nil until the first reading
local listeners = {}
local windowListeners = {}

function ns.onMoneyChange(handler)
  table.insert(listeners, handler)
end

function ns.onWindow(handler)
  table.insert(windowListeners, handler)
end

-- The day it is in the player's time, as the ledger keys days.
local function today()
  return date("%Y-%m-%d", ns.now())
end

-- A value from the game, or nil when it arrived secret.
local function readable(value)
  if isSecret(value) then
    return nil
  end
  return value
end

local function readMoney()
  local money = GetMoney()
  if type(money) ~= "number" or isSecret(money) then
    return nil
  end
  return money
end

-- Notes the character's money now, with its faction and class, for the
-- Net worth section. A field the game could not read keeps its last value.
local function noteCharacter(money)
  local _, class = UnitClass("player")
  local faction = UnitFactionGroup("player")
  ns.ledger:seen(ns.characterKey(), {
    money = money,
    faction = readable(faction),
    class = readable(class),
    seenAt = ns.now(),
  })
end

-- parts: the change by category, as the money context gives it.
local function record(parts, owner)
  for _, part in ipairs(parts) do
    local recorded = ns.ledger:record(ns.characterKey(), part.category, part.delta, today(), part.isBack)
    ns.callEach(listeners, recorded, part.delta, owner, part)
  end
end

-- Changes waiting for their late check, each { delta, owner, recorded }, so
-- that a reload or logout within it still records them, once.
local lateChanges = {}

-- What waits for a session's money, each { id, tell }, oldest first.
local settling = {}

-- Whether the category of some of this session's money isn't known yet.
local function isWaitingFor(id)
  for _, change in ipairs(lateChanges) do
    if not change.recorded and (change.owner.running == id or change.owner.spending == id) then
      return true
    end
  end
  return false
end

-- Tells what waited for money that is settled now, once.
local function tellSettled(isLeaving)
  local waiting = settling
  settling = {}
  for _, each in ipairs(waiting) do
    if isWaitingFor(each.id) then
      table.insert(settling, each)
    else
      ns.callEach({ each.tell }, true, isLeaving)
    end
  end
end

function ns.whenMoneySettled(id, tell)
  if isWaitingFor(id) then
    table.insert(settling, { id = id, tell = tell })
  else
    tell(false, false)
  end
end

local function recordLate(change)
  if change.recorded then
    return
  end
  change.recorded = true
  record(context:lateCategories(change.delta), change.owner)
  -- It was the money of a session set aside or stopped meanwhile.
  local id = change.owner.running or change.owner.spending
  if id and id ~= ns.tracker:currentId() then
    ns.changed("sessions")
  end
end

local function inRepairMode()
  return type(InRepairMode) == "function" and InRepairMode() and true or false
end

local function moneyChanged()
  if not ns.ledger then
    return
  end
  local money = readMoney()
  if not money then
    return
  end
  local delta = lastMoney and money - lastMoney or 0
  lastMoney = money
  noteCharacter(money)
  if delta == 0 then
    return
  end
  if delta < 0 and inRepairMode() then
    context:repairing()
  end
  local parts, owner = context:categories(delta), ns.tracker:moneyOwner()
  if parts then
    record(parts, owner)
  else
    local change = { delta = delta, owner = owner }
    table.insert(lateChanges, change)
    C_Timer.After(LATE_CHECK, function()
      recordLate(change)
      tellSettled(false)
      for index, waiting in ipairs(lateChanges) do
        if waiting == change then
          table.remove(lateChanges, index)
          break
        end
      end
    end)
  end
end

ns.on("PLAYER_MONEY", moneyChanged)

-- The last event before the saved variables are written: a change still
-- waiting for its late check is recorded now, with what is known of it.
ns.on("PLAYER_LOGOUT", function()
  for _, change in ipairs(lateChanges) do
    recordLate(change)
  end
  lateChanges = {}
  tellSettled(true)
end)

-- The base reading, once per UI load; zoning changes no money.
ns.on("PLAYER_ENTERING_WORLD", function()
  if not lastMoney then
    moneyChanged()
  end
end)

-- Windows. The merchant, mailbox, auction house and trainer open through
-- the player interaction manager on Forever (MAIL_CLOSED no longer fires
-- there); flight masters and trades also have events of their own. So do
-- the bank, which Forever's bank frame opens for three interaction types,
-- and the guild bank.
local interactionTypes = Enum and Enum.PlayerInteractionType or {}
local windowByInteraction = {}
for typeName, window in pairs({
  Merchant = "merchant",
  MailInfo = "mail",
  Auctioneer = "auction",
  Trainer = "training",
  TaxiNode = "flight",
  TradePartner = "trade",
  Banker = "bank",
  CharacterBanker = "bank",
  AccountBanker = "bank",
  GuildBanker = "guildBank",
}) do
  if interactionTypes[typeName] then
    windowByInteraction[interactionTypes[typeName]] = window
  end
end

-- Windows that move items but have no money category.
local NO_MONEY_CATEGORY = { bank = true, guildBank = true }

local function windowChanged(window, isOpen)
  if not NO_MONEY_CATEGORY[window] then
    if isOpen then
      context:opened(window)
    else
      context:closed(window)
    end
  end
  ns.callEach(windowListeners, window, isOpen)
end

ns.on("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(interactionType)
  local window = windowByInteraction[readable(interactionType)]
  if window then
    windowChanged(window, true)
  end
end)

ns.on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(interactionType)
  local window = windowByInteraction[readable(interactionType)]
  if window then
    windowChanged(window, false)
  end
end)

for window, events in pairs({
  flight = { "TAXIMAP_OPENED", "TAXIMAP_CLOSED" },
  trade = { "TRADE_SHOW", "TRADE_CLOSED" },
  -- The quest reward window, from its reward page to its closing.
  quest = { "QUEST_COMPLETE", "QUEST_FINISHED" },
  loot = { "LOOT_OPENED", "LOOT_CLOSED" },
}) do
  ns.on(events[1], function()
    windowChanged(window, true)
  end)
  ns.on(events[2], function()
    windowChanged(window, false)
  end)
end

-- What the player just did.
ns.on("QUEST_TURNED_IN", function(_, _, moneyReward)
  local money = readable(moneyReward)
  if money == nil or money ~= 0 then
    context:questTurnedIn()
  end
end)

ns.on("CHAT_MSG_MONEY", function()
  context:lootLine()
end)

-- Hooks a global function after it runs, when the client has it. The
-- hook only reads.
local function hookAfter(name, hook)
  if type(_G[name]) == "function" then
    hooksecurefunc(name, hook)
  end
end

-- Whether a repair of everything moves the player's money: something
-- needs repair and the player can pay for it. A click that repairs
-- nothing leaves no note, so a purchase just after is not a repair. When
-- the cost can't be read, assume it moves money.
local function repairAllCosts()
  if type(GetRepairAllCost) ~= "function" then
    return true
  end
  local cost, canRepair = GetRepairAllCost()
  cost, canRepair = readable(cost), readable(canRepair)
  local money = readMoney()
  if type(cost) ~= "number" or not money then
    return true
  end
  return canRepair ~= false and cost > 0 and cost <= money
end

-- RepairAllItems(true) has the guild bank pay, which leaves the player's
-- money alone. The hook runs before the server answers, so the cost is
-- still the one the click paid.
hookAfter("RepairAllItems", function(guildBankRepair)
  if not guildBankRepair and repairAllCosts() then
    context:repairing()
  end
end)

-- A number of the game's above nothing, or nil.
local function amount(value)
  value = readable(value)
  return type(value) == "number" and value > 0 and value or nil
end

-- What the merchant asks for the item at `index`: a stack, or `quantity`
-- units of it. Nothing is noted when it can't be told, or when the item is
-- paid for with something else: the purchase then falls in the merchant
-- window's category, its item unknown.
hookAfter("BuyMerchantItem", function(index, quantity)
  if not C_MerchantFrame or not C_MerchantFrame.GetItemInfo or not amount(index) then
    return
  end
  local info = readable(C_MerchantFrame.GetItemInfo(index))
  local price, stack = info and amount(info.price), info and amount(info.stackCount) or 1
  local copper = price and price * (amount(quantity) or stack) / stack
  if copper and copper == math.floor(copper) then
    local itemID = type(GetMerchantItemID) == "function" and amount(GetMerchantItemID(index)) or nil
    context:buying(itemID, copper)
  end
end)

-- The item is still in the merchant's list, and in the bags, when these
-- run.
hookAfter("BuybackItem", function(index)
  local price = type(GetBuybackItemInfo) == "function" and amount(index)
    and amount((select(3, GetBuybackItemInfo(index))))
  if price then
    context:buyingBack(price)
  end
end)

if C_Container and C_Container.ContainerRefundItemPurchase and C_Container.GetContainerItemPurchaseInfo then
  hooksecurefunc(C_Container, "ContainerRefundItemPurchase", function(bag, slot, isEquipped)
    local info = readable(C_Container.GetContainerItemPurchaseInfo(bag or 0, slot, isEquipped and true or false))
    local copper = info and amount(info.money)
    if copper then
      local itemID
      if isEquipped then
        itemID = amount(GetInventoryItemID("player", slot))
      else
        itemID = amount(C_Container.GetContainerItemID(bag, slot))
      end
      context:refunding(itemID, copper)
    end
  end)
end

-- A mail's money and cash-on-delivery charge, as whole copper, or nil
-- when they can't be read.
local function mailMoney(index)
  if type(GetInboxHeaderInfo) ~= "function" then
    return nil
  end
  local _, _, _, _, money, cod = GetInboxHeaderInfo(index)
  return readable(money), readable(cod)
end

-- "auction" for the money of an auction house sale or of a bid that was
-- beaten, else "mail". The mail is still in the inbox when the take's hook
-- runs: the server answers later.
local function mailCategory(index)
  if ns.isSaleMail and (ns.isSaleMail(index) or ns.isOutbidMail(index)) then
    return "auction"
  end
  if type(GetInboxInvoiceInfo) ~= "function" then
    return "mail"
  end
  local invoiceType = readable(GetInboxInvoiceInfo(index))
  if invoiceType == "seller" then
    return "auction"
  end
  return "mail"
end

-- Whether an amount from a mail's header moves money: more than nothing,
-- or unreadable.
local function movesMoney(copper)
  return copper == nil or copper > 0
end

-- TakeInboxMoney always takes money. The others take items, and move
-- money only for the mail's money or a cash-on-delivery charge; a take of
-- a plain item leaves no note, so the next change is not put down to it.
hookAfter("TakeInboxMoney", function(index)
  context:mailTaken(mailCategory(index), (mailMoney(index)))
end)
hookAfter("AutoLootMailItem", function(index)
  local money, cod = mailMoney(index)
  if movesMoney(money) or movesMoney(cod) then
    context:mailTaken(mailCategory(index), money)
  end
end)
hookAfter("TakeInboxItem", function(index)
  local _, cod = mailMoney(index)
  if movesMoney(cod) then
    context:mailTaken(mailCategory(index))
  end
end)
