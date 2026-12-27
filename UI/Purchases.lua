-- In-game layer: a session's largest purchases in its Spending tab
-- (Core/Purchases.lua). They stand under the vendor purchases they are part
-- of, each on a row of its own, so that the player can leave one out of the
-- session's costs, such as a mount bought on the way, or put it back: by
-- clicking it. One left out stays listed, and says so.
--
-- For other modules:
--   ns.purchaseRows(detail) gives a session detail's purchases as elements
--     of its Spending tab: { label, value, state, icon, purchase, detail }.
--   ns.openPurchaseMenu(owner, element) and ns.showPurchaseTooltip(owner,
--     element) open such a row's menu and tooltip.

local _, ns = ...

local INDENT = "   "
local LEFT_OUT_COLOR = "|cff999999%s|r"

-- What was bought: its name, and its link once the client has loaded it.
local function boughtItem(purchase)
  if not purchase.itemID then
    return "A purchase"
  end
  local name, link = ns.itemInfo(purchase.itemID)
  return name or ("Item %d"):format(purchase.itemID), link
end

function ns.purchaseRows(detail)
  local rows = {}
  for _, purchase in ipairs(detail.purchases or {}) do
    local name, link = boughtItem(purchase)
    table.insert(rows, {
      label = INDENT .. (purchase.leftOut and LEFT_OUT_COLOR:format(name) or link or name),
      value = purchase.copper, state = purchase.leftOut and "Left out" or nil,
      icon = purchase.itemID and ns.ListView.itemIcon(purchase.itemID) or nil,
      purchase = purchase, detail = detail,
    })
  end
  return rows
end

-- Through the tracker; the views that show the session follow
-- (Game/Changes.lua).
local function leaveOut(element, isLeftOut)
  local ok, reason = ns.tracker:leaveOutPurchase(element.detail.key, element.purchase, isLeftOut, element.detail.id)
  if not ok then
    ns.print(reason)
  end
end

function ns.openPurchaseMenu(owner, element)
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
    rootDescription:CreateTitle((boughtItem(element.purchase)))
    if element.purchase.leftOut then
      rootDescription:CreateButton("Count it in this session's costs", function()
        leaveOut(element, false)
      end)
    else
      rootDescription:CreateButton("Leave it out of this session's costs", function()
        leaveOut(element, true)
      end)
    end
  end)
end

function ns.showPurchaseTooltip(owner, element)
  local purchase = element.purchase
  local function addLines(tooltip)
    tooltip:AddLine(" ")
    if purchase.leftOut then
      tooltip:AddLine(("You left this purchase, %s, out of the session's costs."):format(
        ns.signedMoneyText(purchase.copper)), 1, 1, 1, true)
      tooltip:AddLine("Click to count it again.", 0.6, 0.6, 0.6, true)
    else
      tooltip:AddLine(("Bought during the session for %s, part of its vendor purchases."):format(
        ns.signedMoneyText(purchase.copper)), 1, 1, 1, true)
      tooltip:AddLine("Click to leave it out of the session's costs.", 0.6, 0.6, 0.6, true)
    end
  end
  if purchase.itemID then
    ns.showItemTooltip(owner, "item:" .. purchase.itemID, addLines)
  else
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText("A purchase")
    addLines(GameTooltip)
    GameTooltip:Show()
  end
end
