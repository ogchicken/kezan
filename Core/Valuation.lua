-- Valuation step: the per-unit item value of one item, how it was priced
-- and why, by the rules of spec #3 ("Valuation rules"), spec #34 (item
-- rules, the AH cut and stale prices), #38 (the disenchant value) and #52
-- (sale rates and slow sellers).
-- Internal to the session core; the session's items and tracker:itemValue
-- call it.

local _, ns = ...

local Valuation = {}

-- How an item value was found. Stored with each item, so a stopped
-- session keeps it.
Valuation.AH = "ah"
Valuation.STALE = "stale"
Valuation.VENDOR = "vendor"
Valuation.FIXED = "fixed"
Valuation.IGNORED = "ignored"
Valuation.UNPRICED = "unpriced"
Valuation.DISENCHANT = "disenchant"

-- The stale price policies: use a stale AH value, or give way to the
-- vendor value when the item has one.
Valuation.USE_STALE = "use"
Valuation.VENDOR_FOR_STALE = "vendor"

-- The gear value policies, for tradable uncommon and rare armor and
-- weapons: the AH value as for any item, the disenchant value, or the
-- higher of the two.
Valuation.GEAR_AH = "ah"
Valuation.GEAR_DISENCHANT = "disenchant"
Valuation.GEAR_BEST = "best"

-- Item quality of a grey (Enum.ItemQuality.Poor).
local POOR = 0

-- An AH value older than this many whole days is stale.
local FRESH_DAYS = 3

-- A price addon's answer as whole copper, or nil when it is no AH value:
-- not a number, not a positive finite one. Some addons answer with a
-- weighted average, so it is rounded to the nearest copper.
local function wholeCopper(copper)
  if type(copper) ~= "number" or copper ~= copper or copper <= 0 or copper == math.huge then
    return nil
  end
  return math.floor(copper + 0.5)
end

local function hasVendorValue(facts)
  return facts and facts.vendorValue and facts.vendorValue > 0
end

-- An AH value net of the AH cut, a whole percent, rounded down.
local function netOfCut(copper, ahCut)
  return math.floor(copper * (100 - (ahCut or 0)) / 100)
end

-- The value an item rule gives, its pricing and its detail.
local function ruled(rule, facts)
  local detail = { rule = rule.kind }
  if rule.kind == ns.ItemRules.FIXED then
    return rule.copper, Valuation.FIXED, detail
  elseif rule.kind == ns.ItemRules.IGNORE then
    return 0, Valuation.IGNORED, detail
  elseif hasVendorValue(facts) then
    return facts.vendorValue, Valuation.VENDOR, detail
  end
  return 0, Valuation.UNPRICED, detail
end

-- The AH value from the price source, net of the AH cut, its pricing and
-- its detail, or nil when the source has none.
local function ahValue(link, context)
  local answer, ageDays, ageUnsupported = context.priceSource.ahValue(link)
  local copper = wholeCopper(answer)
  if not copper then
    return nil
  end
  local detail = { source = context.priceSourceId, ageDays = ageDays }
  -- An unknown age is stale, unless the source can't tell ages at all:
  -- then nothing is marked stale.
  local pricing = Valuation.AH
  if not ageUnsupported and (ageDays == nil or ageDays > FRESH_DAYS) then
    pricing = Valuation.STALE
  end
  return netOfCut(copper, context.ahCut), pricing, detail
end

-- The item's vendor value, or 0 and unpriced when it has none.
local function vendorValue(facts)
  if hasVendorValue(facts) then
    return facts.vendorValue, Valuation.VENDOR, {}
  end
  return 0, Valuation.UNPRICED, {}
end

-- The item value of an item that is neither ruled, nor a grey, nor
-- soulbound, by today's rules: its AH value net of the AH cut, falling
-- back to its vendor value. A slow seller (see Core/SaleRate.lua) gives
-- its AH value up for its vendor value, when it has one and the player
-- turned the rule on. sales: the item's sales, or nil when unknown. Its
-- pricing and detail as Valuation.itemValue.
local function marketValue(link, facts, context, sales)
  if context.priceSource then
    local copper, pricing, detail = ahValue(link, context)
    if copper and hasVendorValue(facts) and ns.SaleRate.isSlow(sales, context.slowSellersBelow) then
      return facts.vendorValue, Valuation.VENDOR, { slowSeller = true }
    end
    local staleGivesWay = pricing == Valuation.STALE
      and context.stalePrices == Valuation.VENDOR_FOR_STALE and hasVendorValue(facts)
    if copper and not staleGivesWay then
      return copper, pricing, detail
    end
  end
  return vendorValue(facts)
end

-- An item value, its pricing and its detail, with the item's sales added
-- to the detail when they are known.
local function withSales(sales, copper, pricing, detail)
  if sales then
    detail.saleRate, detail.soldPerDay = sales.saleRate, sales.soldPerDay
  end
  return copper, pricing, detail
end

-- The item's disenchant value (see Core/Disenchant.lua), each material
-- valued in the same context but as no gear, or nil when the table does
-- not cover the item. Materials are not gear, so a material never asks for
-- a disenchant value of its own; the context is cleared of the gear value
-- policy all the same.
local function disenchantValue(facts, context)
  local materialContext = {}
  for key, value in pairs(context) do
    materialContext[key] = value
  end
  materialContext.gearValue = nil
  return ns.Disenchant.expectedValue(facts, function(itemID)
    return (Valuation.itemValue(ns.Disenchant.materialLink(itemID), materialContext))
  end)
end

-- link: the item link. context, read and never changed:
-- - itemFacts: the item facts port;
-- - priceSource: the price source port, or nil for None;
-- - priceSourceId: that source's id, kept in the detail;
-- - rules: item rules by item ID (see Core/ItemRules.lua), or nil;
-- - ahCut: the AH cut, a whole percent, 0 when nil;
-- - stalePrices: "use" (the default) or "vendor";
-- - gearValue: "ah" (the default), "disenchant" or "best", for tradable
--   uncommon and rare armor and weapons;
-- - bound: true when this one item is bound to the player though its kind
--   is not soulbound, as a bind-on-equip item once equipped; it is then
--   valued as soulbound. Nil for loot, which arrives unbound.
-- - saleRates: the sale-rate port (see Core/SaleRate.lua), or nil;
-- - slowSellersBelow: the slow-seller threshold, a whole percent, or nil
--   while the player has the slow-seller rule off.
-- Returns the item value in whole copper, how it was priced, and the
-- detail: a new table of `source` (the price source id) and `ageDays` (the
-- AH value's age in days, nil when unknown) when an AH value was used,
-- `rule` (the rule's kind) when an item rule applied, `slowSeller` (true)
-- when a slow seller took its vendor value, and `saleRate` and
-- `soldPerDay` when the sale-rate port knows them, whatever the pricing,
-- for any item that is not soulbound.
--
-- An item rule comes first. Without one, greys and soulbound items take
-- their vendor value: noisy AH prices for vendor trash, and gear that
-- can't be sold on the AH. Other items take their AH value, net of the AH
-- cut, falling back to the vendor value; a slow seller may take its
-- vendor value instead, as the player chooses. Tradable uncommon and rare
-- gear may take its disenchant value instead, as the gear value policy
-- says; a disenchant value of 0, when none of its materials has a value,
-- never does.
function Valuation.itemValue(link, context)
  local facts = context.itemFacts.lookup(link)
  local bound = context.bound or (facts and facts.soulbound)
  local sales = not bound and ns.SaleRate.lookup(context.saleRates, link) or nil
  local rule = context.rules and context.rules[ns.ItemLinks.itemID(link)]
  if rule then
    return withSales(sales, ruled(rule, facts))
  end
  if not facts then
    return withSales(sales, 0, Valuation.UNPRICED, {})
  end
  if bound then
    return vendorValue(facts)
  end
  if facts.quality == POOR then
    return withSales(sales, vendorValue(facts))
  end
  local gearValue = context.gearValue or Valuation.GEAR_AH
  local disenchant = gearValue ~= Valuation.GEAR_AH and disenchantValue(facts, context)
  if disenchant and disenchant > 0 and gearValue == Valuation.GEAR_DISENCHANT then
    return withSales(sales, disenchant, Valuation.DISENCHANT, {})
  end
  local copper, pricing, detail = marketValue(link, facts, context, sales)
  if disenchant and disenchant > copper then
    return withSales(sales, disenchant, Valuation.DISENCHANT, {})
  end
  return withSales(sales, copper, pricing, detail)
end

ns.Valuation = Valuation
