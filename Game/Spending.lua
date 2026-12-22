-- In-game layer: what a session costs. It passes the tracker two things
-- (spec #37):
-- - spending: every fall of the player's money that Game/Money.lua puts in a
--   money category (ns.onMoneyChange). The tracker keeps only purchases,
--   repairs and flights, and only while a session runs; a vendor sale is a
--   rise, never spending;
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
--   ns.onItemDeleted(handler) calls handler(itemID) when the player deletes
--     an item, before the bags are counted.
--   ns.onItemPickedUp(handler) calls handler(itemID) when the player picks
--     an item, or part of its stack, up from the bags, and with nil when a
--     click there leaves the cursor empty.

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
ns.onMoneyChange(function(category, delta, owner)
  if delta < 0 and ns.tracker then
    ns.tracker:spent(category, -delta, owner)
  end
end)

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
local deleting -- the item ID asked about, or nil
local PICKUP_SECONDS = 2
local pickedUp -- the last item picked up from the bags: { itemID, at }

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

ns.on("DELETE_ITEM_CONFIRM", function(_, _, _, _, itemGUID)
  deleting = nil
  local guid = readable(itemGUID)
  if guid and type(C_Item.GetItemIDByGUID) == "function" then
    deleting = readable(C_Item.GetItemIDByGUID(guid))
  end
  deleting = deleting or cursorItemID()
end)

local function tellPickedUp()
  ns.callEach(pickupListeners, cursorItemID())
end

-- A read-only hook, run after the pickup, that calls nothing protected.
-- The item picked up is on the cursor; failing that, it is read from the
-- slot, where it stays locked until it is put down or deleted.
hooksecurefunc(C_Container, "PickupContainerItem", function(bag, slot)
  pickedUp = nil
  local itemID = cursorItemID()
  if not itemID and not isSecret(bag) and not isSecret(slot) then
    itemID = readable(C_Container.GetContainerItemID(bag, slot))
  end
  if itemID then
    pickedUp = { itemID = itemID, at = GetTime() }
  end
  tellPickedUp()
end)
if type(C_Container.SplitContainerItem) == "function" then
  hooksecurefunc(C_Container, "SplitContainerItem", tellPickedUp)
end

local bagsUpdated -- counts the bags again; defined below

local function deleted()
  local itemID = deleting
  if not itemID and pickedUp and GetTime() - pickedUp.at <= PICKUP_SECONDS then
    itemID = pickedUp.itemID
  end
  deleting, pickedUp = nil, nil
  if itemID then
    watch:leaving(itemID)
    ns.callEach(deleteListeners, itemID)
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
