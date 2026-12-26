-- In-game layer: what a session costs. It passes the tracker two things
-- (spec #37):
-- - spending: every fall of the player's money that Game/Money.lua puts in a
--   money category (ns.onMoneyChange). The tracker keeps only purchases,
--   repairs and flights, and only while a session runs; a vendor sale is a
--   rise, never spending, and buying the item back only undoes it. A
--   purchase given back comes off the spending it was in;
-- - consumables used: after every bag update it counts the consumables in
--   the bags, by item ID, and the consumption watch
--   (Core/Consumption.lua) reports each fall in a count as used, unless a
--   window that moves items is open or the item was opened, disenchanted
--   or deleted. A rise in a count while a merchant window is open is a
--   purchase: the tracker keeps it (tracker:bought), so that those units
--   are not valued again when used, their cost being spending already.
--
-- Consumables are the items of the Consumable class (potions, food,
-- elixirs, scrolls, bandages) and of the Projectile class (arrows and
-- bullets). An item that holds loot, such as a clam, is an opened item
-- (ADR 0004), never a consumable used.
--
-- For other modules, so that the bags are counted once and each hook is
-- there once (Game/Outcomes.lua):
--   ns.onBagsCounted(handler) calls handler(counts, heldItemID) after each
--     bag update: every item in the bags, { [itemID] = <units> }, and the
--     item on the cursor, or nil. Not called while a slot can't be read.
--   ns.onConsumableUsed(handler) calls handler(itemID, units) for each
--     consumable used, session or not, before the bags' count is passed on.
--   ns.onItemDeleted(handler) calls handler(itemID, units) when the player
--     deletes an item, before the bags are counted; units is nil when it
--     isn't known how many.
--   ns.onItemPickedUp(handler) calls handler(itemID, units) when the player
--     picks an item, or part of its stack, up from the bags, and with nil
--     when a click there leaves the cursor empty; units as above.

local _, ns = ...

local isSecret = ns.isSecret

local watch = ns.Consumption.new({ clock = { now = GetTime } })

local countListeners, useListeners, deleteListeners, pickupListeners = {}, {}, {}, {}

function ns.onBagsCounted(handler)
  table.insert(countListeners, handler)
end

function ns.onConsumableUsed(handler)
  table.insert(useListeners, handler)
end

function ns.onItemDeleted(handler)
  table.insert(deleteListeners, handler)
end

function ns.onItemPickedUp(handler)
  table.insert(pickupListeners, handler)
end

-- Spending.
ns.onMoneyChange(function(category, delta, owner, part)
  if not ns.tracker then
    return
  end
  if part.isBack then
    if delta > 0 then
      ns.tracker:refunded(part.itemID, delta, owner)
    end
  elseif delta < 0 then
    ns.tracker:spent(category, -delta, owner, part.itemID)
  end
end)

if type(_G.BuybackItem) == "function" and C_MerchantFrame and C_MerchantFrame.GetBuybackItemID then
  hooksecurefunc("BuybackItem", function(index)
    local itemID = not isSecret(index) and C_MerchantFrame.GetBuybackItemID(index)
    if not isSecret(itemID) and itemID then
      watch:boughtBack(itemID)
    end
  end)
end

-- Windows that move items, from Game/Money.lua, which watches them all.
ns.onWindow(function(window, isOpen)
  if isOpen then
    watch:opened(window)
  else
    watch:closed(window)
  end
end)

-- Items opened or disenchanted, from Game/OpenedItems.lua.
ns.onItemOpened(function(itemID)
  watch:leaving(itemID)
end)

-- Items deleted. The game asks first (DELETE_ITEM_CONFIRM), with the item
-- on the cursor or named by its GUID; the player's answer then calls
-- DeleteCursorItem or C_Item.DeleteItem, which a read-only hook sees.
-- Addons that delete items, such as DeleteCheapestItem, skip the question:
-- they pick the item up (C_Container.PickupContainerItem) and call
-- DeleteCursorItem at once. So the last item picked up from the bags, a
-- moment before, is the fallback.
local deleting -- what was asked about, { itemID, units, onCursor }, or nil
local PICKUP_SECONDS = 2
local pickedUp -- the last item picked up from the bags: { itemID, units, at }

local function readable(value)
  if isSecret(value) then
    return nil
  end
  return value
end

-- The item ID of the item on the cursor, or nil.
local function cursorItemID()
  if type(GetCursorInfo) ~= "function" then
    return nil
  end
  local cursorType, itemID = GetCursorInfo()
  if readable(cursorType) == "item" then
    return readable(itemID)
  end
  return nil
end

-- How many units the item with this GUID is a stack of, or nil.
local function unitsOf(guid)
  if type(C_Item.GetItemLocation) ~= "function" or type(C_Item.GetStackCount) ~= "function" then
    return nil
  end
  local place = C_Item.GetItemLocation(guid)
  return place and not isSecret(place) and readable(C_Item.GetStackCount(place)) or nil
end

ns.on("DELETE_ITEM_CONFIRM", function(_, _, _, _, itemGUID)
  local held, guid = cursorItemID(), readable(itemGUID)
  local itemID = guid and type(C_Item.GetItemIDByGUID) == "function" and readable(C_Item.GetItemIDByGUID(guid)) or held
  local units
  if itemID and itemID == held then
    -- What is held may be part of a stack.
    units = pickedUp and pickedUp.itemID == held and pickedUp.units
  elseif itemID then
    units = unitsOf(guid)
  end
  deleting = itemID and { itemID = itemID, units = units or nil, onCursor = held ~= nil }
end)

-- An item, or `amount` units of its stack, was picked up from a bag slot, or
-- put down there. A read-only hook, run after the pickup, that calls nothing
-- protected. The item picked up is on the cursor; failing that, it is read
-- from the slot, where it stays locked until it is put down or deleted.
local function slotClicked(bag, slot, amount)
  pickedUp = nil
  -- A question about an item that was on the cursor has had its answer, No:
  -- the next deletion asks again after the pickup. One asked with a gamepad
  -- needs no cursor, and may still be open.
  if deleting and deleting.onCursor then
    deleting = nil
  end
  local held = cursorItemID()
  local info = not isSecret(bag) and not isSecret(slot) and C_Container.GetContainerItemInfo(bag, slot) or nil
  local inSlot = info and readable(info.itemID)
  local units = readable(amount) or (info and inSlot == held and readable(info.stackCount)) or nil
  if held or inSlot then
    pickedUp = { itemID = held or inSlot, units = held and units, at = GetTime() }
  end
  ns.callEach(pickupListeners, held, held and units)
end

hooksecurefunc(C_Container, "PickupContainerItem", function(bag, slot)
  slotClicked(bag, slot)
end)
if type(C_Container.SplitContainerItem) == "function" then
  hooksecurefunc(C_Container, "SplitContainerItem", slotClicked)
end

local bagsUpdated -- counts the bags again; defined below

local function deleted()
  local gone = deleting
  if not gone and pickedUp and GetTime() - pickedUp.at <= PICKUP_SECONDS then
    gone = pickedUp
  end
  deleting, pickedUp = nil, nil
  if gone then
    watch:leaving(gone.itemID)
    ns.callEach(deleteListeners, gone.itemID, gone.units)
    -- Part of a stack deleted from the cursor changes no bag slot, so the
    -- bags are counted now, while it is known to be leaving.
    bagsUpdated()
  end
end

if type(DeleteCursorItem) == "function" then
  hooksecurefunc("DeleteCursorItem", deleted)
end
if type(C_Item.DeleteItem) == "function" then
  hooksecurefunc(C_Item, "DeleteItem", deleted)
end

-- The item classes that are consumables, where the client has them.
local itemClasses = Enum and Enum.ItemClass or {}
local CONSUMABLE_CLASSES = {}
for _, name in ipairs({ "Consumable", "Projectile" }) do
  if itemClasses[name] then
    CONSUMABLE_CLASSES[itemClasses[name]] = true
  end
end

-- Whether the item with this item ID is a consumable. The class is read
-- from the client's own data (GetItemInfoInstant needs no server answer)
-- and kept, since an item's class never changes.
local isConsumableByItemID = {}

local function isConsumable(itemID)
  local known = isConsumableByItemID[itemID]
  if known == nil then
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    known = not isSecret(classID) and classID ~= nil and CONSUMABLE_CLASSES[classID] or false
    isConsumableByItemID[itemID] = known
  end
  return known
end

-- The consumables in the bags, { [itemID] = { count, link } }, and every
-- item there, { [itemID] = <units> }; or nil when a slot could not be read
-- (secret values), so that no count is compared with a partial one.
local function countBags()
  local counts, all = {}, {}
  for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
    local slots = C_Container.GetContainerNumSlots(bag)
    if isSecret(slots) then
      return nil
    end
    for slot = 1, slots or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info then
        if isSecret(info.itemID) or isSecret(info.stackCount) or isSecret(info.hasLoot)
          or isSecret(info.hyperlink) then
          return nil
        end
        all[info.itemID] = (all[info.itemID] or 0) + info.stackCount
        if not info.hasLoot and isConsumable(info.itemID) then
          local entry = counts[info.itemID]
          if entry then
            entry.count = entry.count + info.stackCount
          else
            counts[info.itemID] = { count = info.stackCount, link = info.hyperlink }
          end
        end
      end
    end
  end
  return counts, all
end

-- A consumable on the cursor keeps its last count (Consumption:
-- bagsCounted): part of a stack picked up has left its slot without being
-- used. Deleting it counts the bags at once; it is counted again at the
-- next bag update after it is put down.
function bagsUpdated()
  local counts, all = countBags()
  if not counts then
    return
  end
  local held = cursorItemID()
  local used, bought = watch:bagsCounted(counts, held and isConsumable(held) and held or nil)
  if ns.tracker then
    for _, purchase in ipairs(bought) do
      ns.tracker:bought(purchase.link, purchase.quantity)
    end
    for _, use in ipairs(used) do
      ns.tracker:consumed(use.link, use.quantity)
    end
  end
  for _, use in ipairs(used) do
    local itemID = ns.ItemLinks.itemID(use.link)
    if itemID then
      ns.callEach(useListeners, itemID, use.quantity)
    end
  end
  ns.callEach(countListeners, all, held)
end

ns.on("PLAYER_ENTERING_WORLD", bagsUpdated)
ns.on("BAG_UPDATE_DELAYED", bagsUpdated)
