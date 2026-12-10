-- In-game layer: Kezan's line on item tooltips (#38). It gives the item
-- value a session would give the item now, and how it was found, in the
-- words of the session detail's Priced column; a second line says how many
-- the current session has looted, when it has. Shown while the "Show
-- values in item tooltips" setting is ticked, as it is by default.

local _, ns = ...

-- Whether item tooltips show Kezan's value: KezanDB.tooltipValues, on
-- until the player unticks it. Call it after ADDON_LOADED.
function ns.areTooltipValuesShown()
  return ns.db.tooltipValues ~= false
end

function ns.setTooltipValuesShown(shown)
  ns.db.tooltipValues = shown
end

-- The tooltips Kezan adds its line to: the one shown on hover and the one
-- a clicked item link opens. The comparison tooltips of equipped gear are
-- left alone.
local function isValuedTooltip(tooltip)
  return tooltip == GameTooltip or tooltip == ItemRefTooltip
end

-- The item link the tooltip shows, read from its tooltip data as
-- TooltipUtil.GetDisplayedItem reads it: by the item's GUID for an item in
-- the bags, else the data's hyperlink, else tooltip:GetItem(). Nil when
-- none of them gives a readable item link.
local function shownLink(tooltip, data)
  local link
  if type(data) == "table" then
    local guid = data.guid
    if guid ~= nil and not ns.isSecret(guid) then
      link = C_Item.GetItemLinkByGUID(guid)
    end
    if link == nil then
      link = data.hyperlink
    end
  end
  if link == nil and type(tooltip.GetItem) == "function" then
    local _
    _, link = tooltip:GetItem()
  end
  if ns.isSecret(link) or type(link) ~= "string" or not ns.ItemLinks.itemID(link) then
    return nil
  end
  return link
end

-- A number from the game, or nil when it is secret or no number.
local function readableNumber(value)
  if ns.isSecret(value) or type(value) ~= "number" then
    return nil
  end
  return value
end

-- How many items the hovered stack holds. While a tooltip post call runs,
-- tooltip.processingInfo is the info being shown (TooltipDataHandler.lua):
-- for an item in the bags, C_TooltipInfo.GetBagItem with its bag and slot,
-- which C_Container.GetContainerItemInfo gives the stack count of. 1 for
-- anything else.
local function stackCount(tooltip)
  local info = tooltip.processingInfo
  if type(info) ~= "table" or info.getterName ~= "GetBagItem" or type(info.getterArgs) ~= "table" then
    return 1
  end
  local bag, slot = readableNumber(info.getterArgs[1]), readableNumber(info.getterArgs[2])
  if not bag or not slot then
    return 1
  end
  local itemInfo = C_Container.GetContainerItemInfo(bag, slot)
  local count = itemInfo and readableNumber(itemInfo.stackCount)
  if not count or count < 1 then
    return 1
  end
  return count
end

-- The value line: "Kezan: 1g 20s each (Auctionator, 2 d)", with the
-- stack's value when it holds more than one ("Kezan: 1g 20s each, 24g for
-- 20 (Auctionator, 2 d)"); "Kezan: 5g fixed" or "Kezan: ignored" when an
-- item rule applies; "Kezan: unpriced" when the item has no value.
local function valueLine(link, count)
  local copper, pricing, detail = ns.tracker:itemValue(link)
  if pricing == "ignored" or pricing == "unpriced" then
    return "Kezan: " .. pricing
  end
  local text = GetMoneyString(copper) .. (pricing == "fixed" and " fixed" or " each")
  if count > 1 then
    text = ("%s, %s for %d"):format(text, GetMoneyString(copper * count), count)
  end
  if pricing ~= "fixed" then
    text = ("%s (%s)"):format(text, ns.pricedText(pricing, detail))
  end
  return "Kezan: " .. text
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
  if not ns.tracker or not isValuedTooltip(tooltip) or not ns.areTooltipValuesShown() then
    return
  end
  local link = shownLink(tooltip, data)
  if not link then
    return
  end
  tooltip:AddLine(valueLine(link, stackCount(tooltip)))
  local looted = ns.tracker:lootedQuantity(ns.ItemLinks.itemID(link))
  if looted > 0 then
    tooltip:AddLine(("This session: %d looted"):format(looted))
  end
end)
