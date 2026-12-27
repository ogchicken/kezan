-- In-game layer: Reals in a session's value (#77; Core/Currency.lua).
-- - The currencies port the tracker reads Tarnished Undermine Reals
--   through (ns.currencies, given to the tracker in Kezan.lua): the
--   quantity C_CurrencyInfo.GetCurrencyInfo gives, or nil when the
--   function is missing, fails, or gives a secret or non-number value.
-- - Reads on events Kezan already handles, LOOT_CLOSED,
--   BAG_UPDATE_DELAYED and PLAYER_ENTERING_WORLD; it registers none of
--   its own. The tracker also reads at start, resume and stop, at every
--   refresh (ns.refreshTracker, every 10 seconds), when a boss pull ends
--   (ENCOUNTER_END, UI/Raid.lua) and when an item is opened.
-- - The session detail's Reals block (UI/SessionDetail.lua), under the kill
--   figures, when the session gained or spent any: its net Reals, their
--   value and the Reals earned per hour and, when bosses gave any, each
--   boss's. Its tooltip says it all in full.
-- - /kz real, which shows how a Real is valued and on how many crates that
--   rests, fixes its value, goes back to the crate rate or learns that
--   afresh.
--
-- For other modules:
--   ns.realsText(figures) reads a session's Reals for the frame's Reals
--     row and the stop summary: "13 (about 17g)".

local _, ns = ...

local isSecret = ns.isSecret

local CRATE_NAME = "Damaged Undermine Supply Crate"

-- The character's quantity of a currency now, or nil when the game can't
-- tell.
local function currencyQuantity(currencyID)
  local api = C_CurrencyInfo
  if type(api) ~= "table" or type(api.GetCurrencyInfo) ~= "function" then
    return nil
  end
  local ok, info = pcall(api.GetCurrencyInfo, currencyID)
  if not ok or isSecret(info) or type(info) ~= "table" then
    return nil
  end
  local quantity = info.quantity
  if isSecret(quantity) or type(quantity) ~= "number" then
    return nil
  end
  return quantity
end

ns.currencies = { quantity = currencyQuantity }

local function readCurrencies()
  if ns.tracker then
    ns.tracker:readCurrencies()
  end
end

-- A Real looted closes a loot window; a crate bought puts an item in the
-- bags; a reload or a loading screen may follow either.
ns.on("LOOT_CLOSED", readCurrencies)
ns.on("BAG_UPDATE_DELAYED", readCurrencies)
ns.on("PLAYER_ENTERING_WORLD", readCurrencies)

function ns.realsText(figures)
  return ns.Currency.amountText(figures, ns.wholeMoneyText)
end

local function bossName(name)
  return name or "Unknown boss"
end

-- Each boss's Reals on one line, most first: "Edwin VanCleef 2 · Mr.
-- Smite 1".
local function bossesText(bosses)
  local parts = {}
  for _, boss in ipairs(bosses) do
    table.insert(parts, ("%s %d"):format(bossName(boss.name), boss.reals))
  end
  return table.concat(parts, " · ")
end

-- What the crate rate rests on: "from 1 crate opened in sessions, too few
-- to go by", "from 12 crates opened in sessions".
local function cratesText(crates)
  local text = ("from %s opened in sessions"):format(ns.countText(crates, "crate"))
  if ns.DropTables.mark(crates) == "Rough" then
    text = text .. ", too few to go by"
  end
  return text
end

-- The block's tooltip: the Reals earned and spent, what a Real counted
-- at, what your crate rate rests on now, and every boss's Reals.
local function showRealsTooltip(frame)
  local detail = frame.detail
  if not detail then
    return
  end
  GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
  GameTooltip:SetText("Tarnished Undermine Reals")
  GameTooltip:AddLine("Reals gained while the session ran, less those spent. Their value is in the total.",
    1, 1, 1, true)
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("Gained", tostring(detail.realsEarned), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("Spent", tostring(detail.realsEarned - detail.reals), 1, 0.82, 0, 1, 1, 1)
  if detail.realValue ~= nil then
    GameTooltip:AddDoubleLine("Each worth", ns.signedMoneyText(detail.realValue), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Value", ns.signedMoneyText(detail.realsValue), 1, 0.82, 0, 1, 1, 1)
    local value, how, crates = ns.tracker:realValue()
    if how == ns.Currency.CRATES then
      GameTooltip:AddLine(("Your crate rate is %s now, %s."):format(ns.signedMoneyText(value), cratesText(crates)),
        0.6, 0.6, 0.6, true)
    end
  else
    GameTooltip:AddLine(("A Real has no value yet, so Reals count 0. Open a %s in a session, or set a value"
      .. " with /kz real."):format(CRATE_NAME), 1, 0.82, 0, true)
  end
  if #detail.realsByBoss > 0 then
    GameTooltip:AddLine(" ")
    for _, boss in ipairs(detail.realsByBoss) do
      GameTooltip:AddDoubleLine(bossName(boss.name), tostring(boss.reals), 1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:Show()
end

ns.addSessionDetailBlock({
  id = "reals",
  build = function(frame)
    frame.value = ns.labelledLine(frame, 1, "Reals").value
    frame.bosses = ns.labelledLine(frame, 2)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", showRealsTooltip)
    frame:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end,
  fill = function(frame, detail)
    if not ns.Currency.hasReals(detail) then
      frame.detail = nil
      return 0
    end
    frame.detail = detail
    frame.value:SetText(ns.Currency.text(detail, ns.wholeMoneyText))
    local bosses = detail.realsByBoss
    local hasBosses = #bosses > 0
    frame.bosses.label:SetText(hasBosses and "From bosses" or "")
    frame.bosses.value:SetText(bossesText(bosses))
    if GameTooltip:GetOwner() == frame then
      showRealsTooltip(frame)
    end
    return ns.LINE_HEIGHT * (hasBosses and 2 or 1)
  end,
})

-- How a Real is valued now, in chat.
local function printRealValue()
  local value, how, crates = ns.tracker:realValue()
  if how == ns.Currency.FIXED then
    ns.print(("A Real is worth %s, as you set it. /kz real auto goes back to your crate rate.")
      :format(ns.signedMoneyText(value)))
  elseif how == ns.Currency.CRATES then
    ns.print(("A Real is worth %s: your crate rate, %s. /kz real reset learns it afresh.")
      :format(ns.signedMoneyText(value), cratesText(crates)))
  else
    ns.print(("A Real has no value yet, so Reals count 0. Open a %s in a session, or set one, such as"
      .. " /kz real 1g28s."):format(CRATE_NAME))
  end
end

ns.addCommand("real", "show or set the value of a Real, such as /kz real 1g28s; /kz real auto uses your crate rate,"
  .. " /kz real reset learns it afresh",
  function(rest)
    local word = rest:lower()
    if word == "" then
      printRealValue()
      return
    end
    local ok, reason
    if word == "auto" then
      ok, reason = ns.tracker:setRealPrice(nil)
    elseif word == "reset" then
      ok = true
      local crates = ns.tracker:resetCrateRate()
      ns.print(crates > 0 and ("Your crate rate, %s, is forgotten."):format(cratesText(crates))
        or "There was no crate rate to forget.")
    else
      local copper
      copper, reason = ns.Money.parse(rest)
      if copper then
        ok, reason = ns.tracker:setRealPrice(copper)
      end
    end
    if not ok then
      ns.print(reason)
      return
    end
    printRealValue()
    ns.refreshSessionSection()
  end)
