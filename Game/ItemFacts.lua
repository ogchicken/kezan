-- In-game layer: the item facts port, read with C_Item.GetItemInfo, and
-- what follows when item info that was not loaded arrives: a refresh of the
-- tracker, and word to the pages when it is info Kezan asked for.
--
-- For other modules:
--   ns.itemInfo(itemID) is an item's name and link, nil while the client
--     loads them.

local _, ns = ...

-- The items whose info was asked for and not there, by item ID: a page or
-- the tracker showed or valued something without it. Browsing the auction
-- house brings info for hundreds of others.
local asked = {}

-- Enum.ItemBind values from C_Item.GetItemInfo's bindType, and the quest
-- item class (Enum.ItemClass.Questitem).
local BIND_ON_PICKUP = 1
local BIND_QUEST = 4
local QUEST_ITEM_CLASS = 12

-- Item facts port (ADR 0003): { itemID, quality, soulbound, vendorValue,
-- itemLevel, classID, subclassID, bindType } for an item link or an item string
-- ("item:<itemID>", as the core asks about a disenchant material), or nil
-- while the client has not loaded the item yet. An item that binds on
-- pickup or is a quest item is soulbound. The returns of
-- C_Item.GetItemInfo are in the order of ItemDocumentation.lua in the
-- Forever UI source.
ns.itemFacts = {
  lookup = function(itemLink)
    local name, _, quality, itemLevel, _, _, _, _, _, _, sellPrice, classID, subclassID, bindType =
      C_Item.GetItemInfo(itemLink)
    if not name then
      asked[ns.ItemLinks.itemID(itemLink) or false] = true
      return nil
    end
    return {
      itemID = ns.ItemLinks.itemID(itemLink),
      quality = quality,
      soulbound = bindType == BIND_ON_PICKUP or bindType == BIND_QUEST
        or classID == QUEST_ITEM_CLASS,
      vendorValue = sellPrice or 0,
      itemLevel = itemLevel,
      classID = classID,
      subclassID = subclassID,
      bindType = bindType,
    }
  end,
}

function ns.itemInfo(itemID)
  local name, link = C_Item.GetItemInfo(itemID)
  if ns.isSecret(name) or ns.isSecret(link) then
    return nil
  end
  if not name then
    asked[itemID] = true
  end
  return name, link
end

-- C_Item.GetItemInfo asks the server for an item it has not loaded and
-- fires this once the info arrives; refresh values the item then. Browsing
-- the auction house fires it hundreds of times in a burst, so the
-- refreshes are gathered into one, half a second after the first.
local REFRESH_DELAY = 0.5
local refreshPending = false

local function refreshNow()
  refreshPending = false
  if ns.tracker then
    ns.itemInfoArrived()
  end
end

ns.on("GET_ITEM_INFO_RECEIVED", function(itemID, success)
  if not ns.isSecret(itemID) and not ns.isSecret(success) and success ~= false and asked[itemID] then
    asked[itemID] = nil
    ns.changed("info")
  end
  if not refreshPending then
    refreshPending = true
    C_Timer.After(REFRESH_DELAY, refreshNow)
  end
end)
