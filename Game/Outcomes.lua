-- In-game layer: what became of the loot (ADR 0007). It says what the
-- player does with the items in the bags to the departures watch
-- (Core/Departures.lua), passes it the count of every item after each bag
-- update, and gives what really left to the record (Core/Outcomes.lua). It
-- sells, sends, trades and deletes nothing: every hook is read-only and
-- runs after the game's own call.
--
-- - Merchants: C_Container.UseContainerItem while a merchant is open, Sell
--   All Junk (C_MerchantFrame.SellAllJunkItems), and an item dropped on the
--   merchant (PickupMerchantItem, SellCursorItem) are sales; BuybackItem
--   buys one back. The coin is read from the merchant's buyback list, else
--   worked out from the item's vendor value and marked so.
-- - Trades: what the player's side holds each time the player accepts
--   (TRADE_ACCEPT_UPDATE), until the player takes that back or the trade
--   is cancelled (TRADE_REQUEST_CANCEL). Trade gold is told by
--   UI/OtherGold.lua.
-- - Mail: SendMail and the items attached to it, to one of the player's
--   own characters by its full name (Core/Characters.lua), else to someone
--   else, until the game says that it failed (MAIL_FAILED).
-- - Items deleted, consumables used and the bags' counts come from
--   Game/Spending.lua; items opened and disenchanted from
--   Game/OpenedItems.lua.
-- Auctions are the sales record's (Game/Sales.lua), and share its tally.
--
-- For other modules:
--   ns.outcomes, the record, nil until the saved variables load.
--   ns.isFollowingLoot() and ns.setFollowingLoot(on), the setting:
--     KezanDB.lootOutcomes, on until the player turns it off. While off
--     nothing is recorded and nothing is shown; what was recorded stays.

local addonName, ns = ...

local isSecret = ns.isSecret

local watch = ns.Departures.new({ clock = { now = GetTime } })

function ns.isFollowingLoot()
  return ns.db ~= nil and ns.db.lootOutcomes ~= false
end

function ns.setFollowingLoot(on)
  ns.db.lootOutcomes = on and true or false
  ns.changed("outcomes")
end

ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  ns.outcomes = ns.Outcomes.new({
    savedState = KezanDB,
    clock = { now = ns.now },
    sessions = function(character, itemID, after)
      return ns.tracker:sessionsThatLooted(character, itemID, after)
    end,
    taken = function(itemID)
      return ns.sales:unitsTaken(itemID)
    end,
  })
  if ns.isFollowingLoot() and ns.isClockSure() then
    ns.outcomes:prune()
  end
end)

-- A value from the game, or nil when it arrived secret.
local function readable(value)
  if isSecret(value) then
    return nil
  end
  return value
end

local function isCount(value)
  return type(value) == "number" and value > 0
end

-- Says what the player did with an item, when it can be read.
local function expect(hint)
  if ns.isFollowingLoot() and type(hint.itemID) == "number" and (hint.units == nil or isCount(hint.units)) then
    watch:expect(hint)
  end
end

ns.onWindow(function(window, isOpen)
  if isOpen then
    watch:opened(window)
  else
    watch:closed(window)
  end
end)

-- Hooks a global function, or a function of a namespace, that the client
-- may lack.
local function hookAfter(container, name, handler)
  if type(container) == "table" and type(container[name]) == "function" then
    hooksecurefunc(container, name, handler)
  end
end

-- Merchants.

-- The stack in a bag slot, sold. A merchant refuses one with no value.
local function sellSlot(bag, slot, info)
  local itemID, units = readable(info.itemID), readable(info.stackCount)
  if itemID and units and readable(info.hasNoValue) ~= true then
    expect({ kind = "vendored", itemID = itemID, units = units, slot = ("%d:%d"):format(bag, slot) })
  end
end

-- With a merchant open, a right click on a bag item sells it.
hookAfter(C_Container, "UseContainerItem", function(bag, slot)
  if not watch:isOpen("merchant") or not readable(bag) or not readable(slot) then
    return
  end
  local info = C_Container.GetContainerItemInfo(bag, slot)
  if info then
    sellSlot(bag, slot, info)
  end
end)

local POOR = Enum and Enum.ItemQuality and Enum.ItemQuality.Poor or 0

hookAfter(C_MerchantFrame, "SellAllJunkItems", function()
  for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
    for slot = 1, readable(C_Container.GetContainerNumSlots(bag)) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and readable(info.quality) == POOR and readable(info.hasNoValue) == false then
        sellSlot(bag, slot, info)
      end
    end
  end
end)

-- An item dropped on the merchant is the last one picked up from the bags.
-- With nothing held, the click takes one of the merchant's own.
local lastPickedUp

ns.onItemPickedUp(function(itemID, units)
  lastPickedUp = itemID and { itemID = itemID, units = units }
end)

local function dropped()
  if lastPickedUp then
    expect({ kind = "vendored", itemID = lastPickedUp.itemID, units = lastPickedUp.units })
    lastPickedUp = nil
  end
end

hookAfter(_G, "PickupMerchantItem", dropped)
hookAfter(_G, "SellCursorItem", dropped)

-- The item ID, coin and units of a row of the merchant's buyback list.
local function buybackRow(index)
  if type(GetBuybackItemInfo) ~= "function" or not C_MerchantFrame or not C_MerchantFrame.GetBuybackItemID then
    return nil
  end
  local _, _, price, units = GetBuybackItemInfo(index)
  return readable(C_MerchantFrame.GetBuybackItemID(index)), readable(price), readable(units)
end

hookAfter(_G, "BuybackItem", function(index)
  if readable(index) then
    local itemID, _, units = buybackRow(index)
    if itemID and units then
      expect({ kind = "boughtBack", itemID = itemID, units = units })
    end
  end
end)

-- What the merchant paid for `units` of the item just sold, and true when
-- it is worked out: the newest buyback row of that item and that many says
-- it, else the item's vendor value does. Nil when neither is known.
local function coinFor(itemID, units)
  local rows = type(GetNumBuybackItems) == "function" and readable(GetNumBuybackItems()) or 0
  for index = rows, 1, -1 do
    local rowItem, price, rowUnits = buybackRow(index)
    if rowItem == itemID and rowUnits == units and isCount(price) then
      return price
    end
  end
  local facts = ns.itemFacts.lookup("item:" .. itemID)
  local vendorValue = facts and readable(facts.vendorValue)
  if isCount(vendorValue) then
    return vendorValue * units, true
  end
  return nil
end

-- Trades. The seventh slot is an item shown for an enchant, never given.
local TRADED_SLOTS = 6

-- Registers an event that is new to Kezan: a client without it would raise
-- an error here, and lose only what it tells.
local function onNewEvent(event, handler)
  pcall(ns.on, event, handler)
end

local bothAccepted -- whether both sides had accepted when last told

local function tradeCancelled()
  bothAccepted = false
  watch:forget("traded")
end

local function tradeAccepted(playerAccepted, targetAccepted)
  playerAccepted = readable(playerAccepted)
  if playerAccepted == nil or type(GetTradePlayerItemInfo) ~= "function" then
    return
  end
  local given = {}
  for slot = 1, TRADED_SLOTS do
    local _, _, units, _, _, _, _, itemID = GetTradePlayerItemInfo(slot)
    units, itemID = readable(units), readable(itemID)
    if units and itemID then
      table.insert(given, { kind = "traded", itemID = itemID, units = units, slot = slot })
    end
  end
  -- An empty side once both have accepted may be a trade that is done.
  local mayBeDone = bothAccepted and #given == 0
  bothAccepted = mayBeDone or playerAccepted == 1 and readable(targetAccepted) == 1
  if playerAccepted ~= 1 then
    if not mayBeDone then
      tradeCancelled()
    end
  elseif #given > 0 then
    watch:forget("traded")
    for _, hint in ipairs(given) do
      expect(hint)
    end
  end
end

onNewEvent("TRADE_ACCEPT_UPDATE", tradeAccepted)
onNewEvent("TRADE_REQUEST_CANCEL", tradeCancelled)

-- Mail. The items stay attached, and in the bags, until the mail is sent.
local MAIL_SLOTS = 12
local mailNumber, isMailWaiting = 0, false -- the last mail sent, and whether its answer is still to come

hookAfter(_G, "SendMail", function(target)
  if type(GetSendMailItem) ~= "function" then
    return
  end
  local own = ns.Characters.byFullName(KezanDB, readable(target))
  mailNumber, isMailWaiting = mailNumber + 1, true
  for slot = 1, MAIL_SLOTS do
    local _, itemID, _, units = GetSendMailItem(slot)
    itemID, units = readable(itemID), readable(units)
    if itemID and units then
      expect({ kind = own and "mailed" or "sent", itemID = itemID, units = units, to = own, group = mailNumber })
    end
  end
end)

onNewEvent("MAIL_SEND_SUCCESS", function()
  isMailWaiting = false
end)

-- It fails for a mail opened too, whose items leave no bag.
onNewEvent("MAIL_FAILED", function()
  if isMailWaiting then
    isMailWaiting = false
    watch:forget("mailed", mailNumber)
    watch:forget("sent", mailNumber)
  end
end)

-- Items deleted, opened and disenchanted.
ns.onItemDeleted(function(itemID, units)
  expect({ kind = "destroyed", itemID = itemID, units = units })
end)

ns.onItemOpened(function(itemID, how)
  expect({ kind = how, itemID = itemID, units = 1 })
end)

-- Notes in the record that `units` of the item left the bags.
local function left(kind, itemID, units, hint)
  local copper, about
  if kind == "vendored" then
    copper, about = coinFor(itemID, units)
  end
  ns.outcomes:left({
    kind = kind, character = ns.characterKey(), itemID = itemID, units = units, copper = copper, about = about,
    to = hint and hint.to,
  })
  ns.changed("outcomes")
end

-- The tracker took the opened item off the running session's loot, so it
-- isn't loot any more: whether or not the bags have shown it gone.
ns.onOpenedItemTakenOff(function(itemID)
  if ns.outcomes and ns.isFollowingLoot() and not watch:takenOff(itemID) then
    ns.outcomes:takenOff(ns.characterKey(), itemID)
    ns.changed("outcomes")
  end
end)

ns.onConsumableUsed(function(itemID, units)
  watch:explain(itemID, units)
  if ns.outcomes and ns.isFollowingLoot() then
    left("used", itemID, units)
  end
end)

ns.onBagsCounted(function(counts, heldItemID)
  local departures = watch:bagsCounted(counts, heldItemID)
  if not ns.outcomes or not ns.isFollowingLoot() then
    return
  end
  for _, departure in ipairs(departures) do
    local hint, units = departure.hint, departure.units
    if hint.kind == "boughtBack" then
      ns.outcomes:boughtBack(ns.characterKey(), hint.itemID, units)
      ns.changed("outcomes")
    else
      left(hint.kind == "opened" and "used" or hint.kind, hint.itemID, units, hint)
    end
  end
end)
