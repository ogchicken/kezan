-- Session core (ADR 0003): what part of a session's haul is safe and what
-- part needs the auction house (#75), worked out from a session detail
-- whenever it is read, of a stopped session or of the current one. Plain
-- functions; the in-game layer and the copied text call them.
--
-- The haul is the session's raw gold and looted item value. Its "safe"
-- part is the raw gold and the items valued at their vendor value (by
-- their pricing: vendor, which greys, soulbound items, slow sellers and
-- vendor item rules take); the rest of its looted item value "needs the
-- AH": AH and stale values, fixed-price rules and disenchant values. A
-- realised rule's item goes by the pricing of the value it took its share
-- of. Ignored and unpriced items are worth 0 and count in neither.
--
-- With TradeSkillMaster's sales per day on an item that needs the AH, the
-- days to sell it are its quantity over its sales per day, and the haul
-- takes its slowest item's. A disenchant value is left out of the days:
-- the item's own sales don't say how fast its materials sell.

local _, ns = ...

local Haul = {}

-- The pricings whose value is safe: a merchant pays it.
local SAFE = { vendor = true }

-- The pricings whose value needs the AH, and whether their item's own
-- sales say how fast it sells.
local NEEDS_AH = { ah = true, stale = true, fixed = true, disenchant = false }

-- A session detail's haul (see StoredSession.detail; its items, each
-- { link, quantity, value, pricing, soldPerDay }, and its rawGold):
-- { haul, safe, ah, days, slowest }. haul, safe and ah are copper; days
-- the days to sell its slowest item at region rates and slowest that
-- item's link, both nil when no item that needs the AH has sales per day
-- above 0. An item looted under several links counts once, its units
-- added up.
function Haul.of(detail)
  local safe, ah = detail.rawGold or 0, 0
  local units = {}
  for _, item in ipairs(detail.items or {}) do
    local pricing = item.pricing or "ah"
    if SAFE[pricing] then
      safe = safe + item.value
    elseif NEEDS_AH[pricing] ~= nil then
      ah = ah + item.value
      local itemID = item.link and ns.ItemLinks.itemID(item.link)
      if NEEDS_AH[pricing] and itemID and item.soldPerDay and item.soldPerDay > 0 then
        local entry = units[itemID] or { link = item.link, quantity = 0, soldPerDay = item.soldPerDay }
        units[itemID] = entry
        entry.quantity = entry.quantity + item.quantity
      end
    end
  end
  local days, slowest
  for _, entry in pairs(units) do
    local itemDays = entry.quantity / entry.soldPerDay
    if not days or itemDays > days or (itemDays == days and entry.link < slowest) then
      days, slowest = itemDays, entry.link
    end
  end
  return { haul = safe + ah, safe = safe, ah = ah, days = days, slowest = slowest }
end

-- Days to sell as read: "less than a day", "about 1 day", "about 3 days",
-- rounded to the nearest whole day.
function Haul.daysText(days)
  if days < 0.5 then
    return "less than a day"
  end
  local whole = math.floor(days + 0.5)
  return ("about %d day%s"):format(whole, whole == 1 and "" or "s")
end

-- An item's name from its link, "[Runecloth]" read as "Runecloth".
local function itemName(link)
  return link:match("|h%[(.-)%]|h") or link
end

-- The haul as one line: "Haul 120g: 46g safe (coin and vendor) · 74g
-- needs the AH · about 3 days to sell at region rates (slowest:
-- Runecloth)", the AH part only when some of it needs the AH, the days
-- only when known. Nil with nothing hauled. haul: as Haul.of gives it;
-- moneyText(copper): money as the line shows it.
function Haul.line(haul, moneyText)
  if haul.haul <= 0 then
    return nil
  end
  local text = ("Haul %s: %s safe (coin and vendor)"):format(moneyText(haul.haul), moneyText(haul.safe))
  if haul.ah > 0 then
    text = ("%s · %s needs the AH"):format(text, moneyText(haul.ah))
  end
  if haul.days then
    text = ("%s · %s to sell at region rates (slowest: %s)"):format(text, Haul.daysText(haul.days),
      itemName(haul.slowest))
  end
  return text
end

ns.Haul = Haul
