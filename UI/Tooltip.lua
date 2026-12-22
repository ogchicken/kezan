-- In-game layer: Kezan's line on item tooltips (#38). It gives the item
-- value a session would give the item now, and how it was found, in the
-- words of the session detail's Priced column; a line under it says how
-- fast the item sells, when TradeSkillMaster knows (#52), another the
-- player's own values for it at stop, when 2 stopped sessions or more hold
-- it (tracker:priceHistory, #75), "Your values at stop (9 sessions): 18g
-- to 14g (-22%)", and another how many the current session has looted,
-- when it has. Shown while the "Show values in item tooltips" setting is
-- ticked, as it is by default. A watched item's dry streak (UI/Watch.lua,
-- ns.watchTooltipLine) shows whatever the setting.
--
-- Under the value, a line of advice says what to do with the item, "Best:
-- vendor" or "Best: auction, if it sells more than 9 times in 20 (you: 9
-- of 10)", in the bag plan's words (Core/BagPlan.lua, ADR 0009): for a
-- stack in the bags the bag plan's own answer, for any other item the
-- answer for one unbound unit. What isn't the player's, such as a link in
-- chat, reads "With one of these, best: vendor"; what is a merchant's or
-- another player's gets none, and neither does an equipped item. Its
-- setting, on by default, is under the first.
--
-- An item in the bags or equipped that is already bound to the player,
-- such as a bind-on-equip item once worn, can't be sold on the AH: it is
-- valued as soulbound, at its vendor value.

local _, ns = ...

-- Whether item tooltips show Kezan's value: KezanDB.tooltipValues, on
-- until the player unticks it. Call it after ADDON_LOADED.
function ns.areTooltipValuesShown()
  return ns.db.tooltipValues ~= false
end

function ns.setTooltipValuesShown(shown)
  ns.db.tooltipValues = shown
end

-- Whether item tooltips show the line of advice: KezanDB.tooltipAdvice,
-- on until the player unticks it.
function ns.isTooltipAdviceShown()
  return ns.db.tooltipAdvice ~= false
end

function ns.setTooltipAdviceShown(shown)
  ns.db.tooltipAdvice = shown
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
  -- Each read may come back secret, as for a loot window's item in an
  -- instance: a secret link counts as none, before any comparison.
  local function readable(value)
    if ns.isSecret(value) or type(value) ~= "string" then
      return nil
    end
    return value
  end
  local link
  if type(data) == "table" then
    local guid = data.guid
    if not ns.isSecret(guid) and guid ~= nil then
      link = readable(C_Item.GetItemLinkByGUID(guid))
    end
    if link == nil then
      link = readable(data.hyperlink)
    end
  end
  if link == nil and type(tooltip.GetItem) == "function" then
    local _, itemLink = tooltip:GetItem()
    link = readable(itemLink)
  end
  if link == nil or not ns.ItemLinks.itemID(link) then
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

-- The lines a Kezan list adds under an item's tooltip (ns.showItemTooltip):
-- the frame that owns the tooltip, the function that adds them, and the bag
-- plan's row the tooltip is for, if any.
local extra = { owner = nil, addLines = nil, planRow = nil, added = false }

-- The bag plan's row whose tooltip this is, when one of Kezan's lists of
-- the bags showed it, else nil.
local function shownPlanRow(tooltip)
  if extra.planRow and tooltip == GameTooltip and tooltip:GetOwner() == extra.owner then
    return extra.planRow
  end
  return nil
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

-- The item location the tooltip shows, when it names a bag slot or one of
-- the player's equipment slots (as processingInfo gives them, see
-- stackCount), else nil. One location is moved to each, rather than a new
-- table per hover.
local location = ItemLocation:CreateEmpty()

local function shownLocation(tooltip)
  local info = tooltip.processingInfo
  if type(info) ~= "table" or type(info.getterArgs) ~= "table" then
    return nil
  end
  local args = info.getterArgs
  if info.getterName == "GetBagItem" then
    local bag, slot = readableNumber(args[1]), readableNumber(args[2])
    if bag and slot then
      location:SetBagAndSlot(bag, slot)
      return location
    end
  elseif info.getterName == "GetInventoryItem" then
    local unit, slot = args[1], readableNumber(args[2])
    if not ns.isSecret(unit) and unit == "player" and slot then
      location:SetEquipmentSlot(slot)
      return location
    end
  end
  return nil
end

-- Whether the tooltip is of an item in the bags or worn, one there is more
-- to know of than its link says, though shownLocation may not have it.
local function isHeldItem(tooltip)
  local info = tooltip.processingInfo
  return type(info) == "table" and (info.getterName == "GetBagItem" or info.getterName == "GetInventoryItem")
end

-- Whose the item shown is, by the C_TooltipInfo call that gave it: "mine"
-- for the player's own and what the player is taking, "theirs" for one that
-- is for sale or another player's. Not named: nobody's, as a chat link.
local WHOSE = {
  GetBagItem = "mine", GetInboxItem = "mine", GetSendMailItem = "mine", GetTradePlayerItem = "mine",
  GetLootItem = "mine", GetMerchantItem = "theirs", GetMerchantCostItem = "theirs", GetBuybackItem = "theirs",
  GetTradeTargetItem = "theirs", GetGuildBankItem = "theirs", GetItemKey = "theirs",
  -- The player's own is told before (shownLocation).
  GetInventoryItem = "theirs",
}

local function whose(tooltip)
  local info = tooltip.processingInfo
  -- Kezan's lists are of what the player looted, holds or sold.
  if extra.owner and tooltip == GameTooltip and tooltip:GetOwner() == extra.owner then
    return "mine"
  end
  local getter = type(info) == "table" and info.getterName
  return type(getter) == "string" and WHOSE[getter] or nil
end

-- Whether the item shown is one in the bags or equipped that is bound to
-- the player. False for a link, as in chat or the auction house, which
-- names no item of the player's.
local function isShownItemBound(tooltip)
  local shown = shownLocation(tooltip)
  if not shown then
    return false
  end
  local exists = C_Item.DoesItemExist(shown)
  if ns.isSecret(exists) or not exists then
    return false
  end
  local bound = C_Item.IsBound(shown)
  return not ns.isSecret(bound) and bound == true
end

-- The tooltip's post call runs several times a second while an item is
-- hovered. The last item's value is kept for a moment, so hovering asks
-- the price source once a second at most.
local CACHE_SECONDS = 1
local cached -- { key, at, copper, pricing, detail }

local function itemValue(link, bound)
  local key = bound and link .. "|bound" or link
  local now = GetTime()
  if not cached or cached.key ~= key or now - cached.at > CACHE_SECONDS then
    local copper, pricing, detail = ns.tracker:itemValue(link, bound)
    cached = { key = key, at = now, copper = copper, pricing = pricing, detail = detail }
  end
  return cached.copper, cached.pricing, cached.detail
end

-- How the bag plan's lines say that a price's age isn't known.
local AGE_UNKNOWN = ns.BagPlan.AGE_UNKNOWN

-- The value line: "Kezan: 1g 20s each (Auctionator, 2d)", with the
-- stack's value when it holds more than one ("Kezan: 1g 20s each, 24g for
-- 20 (Auctionator, 2d)"); "Kezan: 5g fixed" or "Kezan: ignored" when an
-- item rule applies; "Kezan: unpriced" when the item has no value. An AH
-- value whose age isn't known says so, unless isAgeSaid: another line does.
-- Then the price detail, for the sales line, and how the item was priced.
local function valueLine(link, count, bound, isAgeSaid)
  local copper, pricing, detail = itemValue(link, bound)
  if pricing == "ignored" or pricing == "unpriced" then
    return "Kezan: " .. pricing, detail, pricing
  end
  local text = GetMoneyString(copper) .. (pricing == "fixed" and " fixed" or " each")
  if count > 1 then
    text = ("%s, %s for %d"):format(text, GetMoneyString(copper * count), count)
  end
  if pricing ~= "fixed" then
    local isAgeUnknown = (pricing == "ah" or pricing == "stale") and not detail.ageDays and not isAgeSaid
    text = ("%s (%s%s)"):format(text, ns.pricedText(pricing, detail), isAgeUnknown and ", " .. AGE_UNKNOWN or "")
  end
  return "Kezan: " .. text, detail, pricing
end

-- The credit lines the last valued tooltip was given, so that the session
-- detail adds none twice: credits[text] is true for each.
local lastCredits = { tooltip = nil, credits = {} }

local function addCredit(tooltip, credit)
  if credit and not lastCredits.credits[credit] then
    tooltip:AddLine(credit, 0.6, 0.6, 0.6, true)
    lastCredits.credits[credit] = true
  end
end

-- Forgets the credit lines added, before a tooltip is filled again.
local function clearCredits()
  lastCredits.tooltip = nil
  for credit in pairs(lastCredits.credits) do
    lastCredits.credits[credit] = nil
  end
end

-- Whether `tooltip` was given `credit` in this filling.
function ns.tooltipHasCredit(tooltip, credit)
  return lastCredits.tooltip == tooltip and lastCredits.credits[credit] == true
end

-- The line of advice for the item shown, or nil: none for an equipped
-- item, for one in the bags whose slot can't be read, for one that is a
-- merchant's or another player's, for a row of the bag plan, whose own
-- lines say it in full, nor while its setting is off.
local function adviceLine(tooltip, link)
  if not ns.isTooltipAdviceShown() or shownPlanRow(tooltip) then
    return nil
  end
  local shown = shownLocation(tooltip)
  if shown and shown:IsEquipmentSlot() then
    return nil
  elseif not shown and isHeldItem(tooltip) then
    return nil
  end
  local owner = whose(tooltip)
  if owner == "theirs" then
    return nil
  end
  local row
  if shown then
    row = ns.itemAdvice(link, shown:GetBagAndSlot())
  else
    row = ns.itemAdvice(link)
  end
  return row and ns.BagPlan.tooltipText(row, ns.shortMoneyText, owner == nil)
end

-- The lines on Kezan's item values, under the setting, with the credit of
-- each price addon whose data they show, when its terms ask for one: the
-- price source's under the value line, TradeSkillMaster's under its sales.
local function addValueLines(tooltip, link)
  lastCredits.tooltip = tooltip
  local planRow = shownPlanRow(tooltip)
  local count = planRow and planRow.count or stackCount(tooltip)
  local bound = planRow and planRow.bound or isShownItemBound(tooltip)
  local advice = adviceLine(tooltip, link)
  -- The bag plan's rows say it in their own lines.
  local isAgeSaid = planRow ~= nil or (advice ~= nil and advice:find(AGE_UNKNOWN, 1, true) ~= nil)
  local line, detail, pricing = valueLine(link, count, bound, isAgeSaid)
  tooltip:AddLine(line)
  addCredit(tooltip, ns.priceCredit(pricing, detail))
  if advice then
    tooltip:AddLine(advice, 1, 1, 1, true)
  end
  local sales = ns.salesText(detail)
  if sales then
    tooltip:AddLine(sales)
    addCredit(tooltip, ns.priceSourceCredit("tsm"))
  end
  local itemID = ns.ItemLinks.itemID(link)
  local history = ns.PriceHistory.line(ns.tracker:priceHistory(itemID), ns.shortMoneyText)
  if history then
    tooltip:AddLine(history)
  end
  local looted = ns.tracker:lootedQuantity(itemID)
  if looted > 0 then
    tooltip:AddLine(("This session: %d looted"):format(looted))
  end
end

-- Adds the list's lines when the tooltip is the one it showed. An error in
-- them is reported, and stops no other addon's lines.
local function addExtraLines(tooltip)
  if extra.addLines and tooltip == GameTooltip and tooltip:GetOwner() == extra.owner then
    extra.added = true
    local addLines = extra.addLines
    xpcall(function()
      addLines(tooltip)
    end, geterrorhandler())
  end
end

-- Shows an item's tooltip for a list row, `owner`, with the lines
-- addLines(tooltip) adds under it. The game fills an item's tooltip again
-- when its info arrives, which drops lines added after SetHyperlink, so
-- the post call below adds them each time it fills the tooltip; should it
-- not run, they are added here. planRow, optional, is the bag plan's row
-- the tooltip is for: its value is then that row's, and addLines gives the
-- advice.
function ns.showItemTooltip(owner, link, addLines, planRow)
  extra.owner, extra.addLines, extra.planRow, extra.added = owner, addLines, planRow, false
  clearCredits()
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink(link)
  if addLines and not extra.added then
    addLines(GameTooltip)
  end
  GameTooltip:Show()
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
  if not ns.tracker or not isValuedTooltip(tooltip) then
    return
  end
  clearCredits()
  local valuesShown = ns.areTooltipValuesShown()
  if valuesShown or ns.tracker:hasWatched() then
    local link = shownLink(tooltip, data)
    if link then
      if valuesShown then
        addValueLines(tooltip, link)
      end
      local watched = ns.watchTooltipLine(ns.ItemLinks.itemID(link))
      if watched then
        tooltip:AddLine(watched)
      end
    end
  end
  addExtraLines(tooltip)
end)
