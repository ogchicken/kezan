-- Valuation step: the per-unit item value of one item, how it was priced
-- and why, by the rules of spec #3 ("Valuation rules"), spec #34 (item
-- rules, the AH cut and stale prices), #38 (the disenchant value), #52
-- (sale rates and slow sellers), #49 (the buying price of consumables
-- used) and #75 (the realised rule), and never below what a merchant pays.
-- Internal to the session core; the session's items (Core/Items.lua),
-- tracker:itemValue, today's values (Core/TodayValues.lua) and, for a
-- disenchant value's materials, Valuation.itemValue itself call it.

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
-- weapons: the AH value as for any item, the disenchant value, the higher
-- of the two, or the vendor value.
Valuation.GEAR_AH = "ah"
Valuation.GEAR_DISENCHANT = "disenchant"
Valuation.GEAR_BEST = "best"
Valuation.GEAR_VENDOR = "vendor"

-- A faction auction house's cut, a whole percent: what a new save starts
-- with (Kezan.lua), and what the bag plan takes in an older one whose
-- player never chose. Item values take none then.
Valuation.DEFAULT_PLAN_CUT = 5

-- How consumables used are valued: at their buying price, or at their
-- selling price, the item value any other item takes.
Valuation.BUYING_PRICE = "buying"
Valuation.SELLING_PRICE = "selling"

-- Item qualities (Enum.ItemQuality): a grey, and the two whose gear the
-- gear value policy covers.
local POOR = 0
local UNCOMMON = 2
local RARE = 3
-- Item classes (Enum.ItemClass) that are gear.
local GEAR_CLASSES = { [2] = true, [4] = true }

-- An AH value older than this many whole days is stale.
local FRESH_DAYS = 3
Valuation.FRESH_DAYS = FRESH_DAYS

-- A price addon's answer as whole copper, or nil when it is no AH value:
-- not a number, not a positive finite one. Some addons answer with a
-- weighted average, so it is rounded to the nearest copper. No more than
-- the most copper a character can hold: nobody can pay a higher price.
local function wholeCopper(copper)
  if type(copper) ~= "number" or copper ~= copper or copper <= 0 or copper == math.huge then
    return nil
  end
  return math.min(math.floor(copper + 0.5), ns.Money.MAX_COPPER)
end

-- A new context holding what this one does, for a change of it.
local function copyOf(context)
  local copy = {}
  for key, value in pairs(context) do
    copy[key] = value
  end
  return copy
end

local function hasVendorValue(facts)
  return facts and facts.vendorValue and facts.vendorValue > 0
end

-- Whether the gear value policy covers the item: uncommon and rare armor
-- and weapons.
local function isPolicyGear(facts)
  return (facts.quality == UNCOMMON or facts.quality == RARE) and GEAR_CLASSES[facts.classID] == true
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
-- its detail, or nil when the source has none. At the buying price no cut
-- is taken: the buyer pays the whole price.
local function ahValue(link, context)
  local answer, ageDays, ageUnsupported, isAgeMissing = context.priceSource.ahValue(link)
  local copper = wholeCopper(answer)
  if not copper then
    return nil
  end
  -- An age that is no finite number is none: compared, it raises an error or
  -- says nothing, and saved, it has the whole session set aside at the next
  -- login (Core/SavedData.lua).
  if type(ageDays) ~= "number" or ageDays - ageDays ~= 0 then
    ageDays = nil
  end
  local detail = { source = context.priceSourceId, ageDays = ageDays, buyingPrice = context.buyingPrice }
  -- An unknown age is stale, unless the source can't tell ages at all:
  -- then nothing is marked stale. For advice, a source that tells ages and
  -- failed to tell this one is no such source.
  local canHaveNoAge = ageUnsupported and not (context.forAdvice and isAgeMissing)
  local pricing = Valuation.AH
  if not canHaveNoAge and (ageDays == nil or ageDays > FRESH_DAYS) then
    pricing = Valuation.STALE
  end
  if context.buyingPrice then
    return copper, pricing, detail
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
-- turned the rule on; not at the buying price, since how fast an item
-- sells doesn't change what buying it costs. An AH value that brings less
-- than the vendor value, once the cut is taken, gives way to it too: a
-- merchant pays more. Not at the buying price, for the same reason, nor
-- where a percent is taken of the AH value or measured on it
-- (`context.belowVendor`). sales: the item's sales, or nil when unknown.
-- Its pricing and detail as Valuation.itemValue.
local function marketValue(link, facts, context, sales)
  if context.priceSource then
    local copper, pricing, detail = ahValue(link, context)
    local slowSeller = not context.buyingPrice and ns.SaleRate.isSlow(sales, context.slowSellersBelow)
    if copper and hasVendorValue(facts) and slowSeller then
      return facts.vendorValue, Valuation.VENDOR, { slowSeller = true }
    end
    if copper and hasVendorValue(facts) and copper < facts.vendorValue
      and not context.buyingPrice and not context.belowVendor then
      return facts.vendorValue, Valuation.VENDOR, { belowVendor = true }
    end
    local staleGivesWay = pricing == Valuation.STALE
      and context.stalePrices == Valuation.VENDOR_FOR_STALE and hasVendorValue(facts)
    if copper and not staleGivesWay then
      detail.doubt = ns.PriceDoubt.ofItem(link, copper, facts.vendorValue, context)
      return copper, pricing, detail
    end
    local noPrice = not copper and not context.buyingPrice or nil
    copper, pricing, detail = vendorValue(facts)
    detail.noPrice = noPrice
    return copper, pricing, detail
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

-- The worse of what is known of two prices' ages, each { pricing, ageDays },
-- or nil for none: a stale price of unknown age, then the oldest stale one,
-- then one whose source tells no ages, then the oldest fresh one.
local function worseAge(a, b)
  if not a or not b then
    return a or b
  elseif a.pricing ~= b.pricing then
    return a.pricing == Valuation.STALE and a or b
  end
  return (a.ageDays or math.huge) >= (b.ageDays or math.huge) and a or b
end

-- The item's disenchant value (see Core/Disenchant.lua), each material
-- valued in the same context but as no gear, or nil when the table does
-- not cover the item; true when the client has not loaded the facts
-- of one of its materials, which then counts as 0; and what is known of its
-- materials' prices: { pricing, ageDays, unpriced }, the first two the worst
-- of the AH values it counts (worseAge), both nil when it counts none, and
-- unpriced true when a material has no AH value, so that its vendor value,
-- or nothing, stands for it. Materials are not
-- gear, so a material never asks for a disenchant value of its own; the
-- context is cleared of the gear value policy all the same.
local function disenchantValue(facts, context)
  local materialContext = copyOf(context)
  materialContext.gearValue = nil
  -- What comes of a bound item is not bound itself.
  materialContext.bound = nil
  -- A percent is of the gear's value, not of each material's.
  materialContext.belowVendor = nil
  local materialsUnknown = false
  local worst, unpriced
  local value = ns.Disenchant.expectedValue(facts, function(itemID)
    local link = ns.Disenchant.materialLink(itemID)
    if materialContext.itemFacts.lookup(link) == nil then
      materialsUnknown = true
    end
    local copper, pricing, detail = Valuation.itemValue(link, materialContext)
    if pricing == Valuation.AH or pricing == Valuation.STALE then
      worst = worseAge(worst, { pricing = pricing, ageDays = detail.ageDays })
    elseif (pricing == Valuation.VENDOR or pricing == Valuation.UNPRICED)
      and not detail.slowSeller and (not detail.rule or detail.rule == ns.ItemRules.REALISED) then
      unpriced = true
    end
    return copper
  end)
  return value, materialsUnknown,
    { pricing = worst and worst.pricing, ageDays = worst and worst.ageDays, unpriced = unpriced }
end

-- The item value of an item no item rule applies to, by the rules of
-- Valuation.itemValue below; facts, bound and sales as it reads them.
local function unruledValue(link, facts, bound, sales, context)
  if not facts then
    return withSales(sales, 0, Valuation.UNPRICED, {})
  end
  if bound then
    return vendorValue(facts)
  end
  if facts.quality == POOR then
    return withSales(sales, vendorValue(facts))
  end
  local gearValue = not context.buyingPrice and context.gearValue or Valuation.GEAR_AH
  if gearValue == Valuation.GEAR_VENDOR then
    if isPolicyGear(facts) and hasVendorValue(facts) then
      return withSales(sales, vendorValue(facts))
    end
    gearValue = Valuation.GEAR_AH
  end
  local disenchant, materialsUnknown
  if gearValue ~= Valuation.GEAR_AH then
    disenchant, materialsUnknown = disenchantValue(facts, context)
  end
  local copper, pricing, detail
  if disenchant and disenchant > 0 and gearValue == Valuation.GEAR_DISENCHANT then
    copper, pricing, detail = disenchant, Valuation.DISENCHANT, {}
  else
    copper, pricing, detail = marketValue(link, facts, context, sales)
    if disenchant and disenchant > copper then
      copper, pricing, detail = disenchant, Valuation.DISENCHANT, {}
    end
  end
  detail.materialsUnknown = materialsUnknown or nil
  return withSales(sales, copper, pricing, detail)
end

-- link: the item link. context, read and never changed:
-- - itemFacts: the item facts port;
-- - priceSource: the price source port, or nil for None;
-- - priceSourceId: that source's id, kept in the detail;
-- - rules: item rules by item ID (see Core/ItemRules.lua), or nil;
-- - ahCut: the AH cut, a whole percent, 0 when nil;
-- - stalePrices: "use" (the default) or "vendor";
-- - gearValue: "ah" (the default), "disenchant", "best" or "vendor", for
--   tradable uncommon and rare armor and weapons;
-- - bound: true when this one item is bound to the player though its kind
--   is not soulbound, as a bind-on-equip item once equipped; it is then
--   valued as soulbound. Nil for loot, which arrives unbound.
-- - saleRates: the sale-rate port (see Core/SaleRate.lua), or nil;
-- - slowSellersBelow: the slow-seller threshold, a whole percent, or nil
--   while the player has the slow-seller rule off;
-- - buyingPrice: true to value the item at its buying price, as
--   consumables used are unless the player chooses otherwise (#49): its
--   AH value with no AH cut taken off, the slow-seller rule and the gear
--   value policy left out. Item rules, greys, soulbound items, stale
--   prices and the vendor value fallback are as for any item.
-- - earlierValues(itemID), optional: { highest, count, accepted }, what the
--   player's earlier sessions say of the item (Core/PriceDoubt.lua);
-- - belowVendor: true to keep an AH value below the vendor value, as for
--   the value a realised rule's percent is measured on; a realised rule
--   itself always takes its percent of that one.
-- - forAdvice: true for Valuation.routes, to which a price is stale when its
--   source tells ages and failed to tell this one's.
-- Returns the item value in whole copper, how it was priced, and the
-- detail: a new table of `source` (the price source id) and `ageDays` (the
-- AH value's age in days, nil when unknown) when an AH value was used,
-- `rule` (the rule's kind) when an item rule applied, with `rulePercent`
-- for a realised rule, `slowSeller` (true) when a slow seller took its
-- vendor value, `belowVendor` (true) when the AH value would bring less
-- than the vendor value it took, `buyingPrice` (true) when an AH value was taken at the
-- buying price, `doubt` when that value should be checked
-- (Core/PriceDoubt.lua), `noPrice` (true) when the price source has no price
-- for an item that can be sold on the AH, `saleRate` and `soldPerDay` when the sale-rate port
-- knows them, whatever the pricing, for any item that is not soulbound,
-- and `materialsUnknown` (true) when the gear value policy read the
-- item's disenchant value while the client had not loaded the facts of
-- one of its materials: the value can't be known yet (Valuation.knownNow).
--
-- An item rule comes first. A realised rule (#75) takes the value the item
-- would have without a rule, times its percent, rounded down, and keeps
-- that value's pricing and detail, so that an AH value stays one; its
-- `rule` and `rulePercent` mark it. It says what the item sells for, not
-- what buying it costs, so at the buying price it doesn't apply. Without a rule, greys and soulbound
-- items take their vendor value: noisy AH prices for vendor trash, and
-- gear that can't be sold on the AH. Other items take their AH value, net
-- of the AH cut, falling back to the vendor value; a slow seller may take
-- its vendor value instead, as the player chooses, and an AH value that
-- would bring less than a merchant pays always does. Tradable uncommon and
-- rare gear may take its disenchant value instead, as the gear value
-- policy says; a disenchant value of 0, when none of its materials has a
-- value, never does. The policy can also ask for its vendor value, which it
-- takes when it has one.
function Valuation.itemValue(link, context)
  local facts = context.itemFacts.lookup(link)
  local bound = context.bound or (facts and facts.soulbound)
  local sales = not bound and ns.SaleRate.lookup(context.saleRates, link) or nil
  local rule = context.rules and context.rules[ns.ItemLinks.itemID(link)]
  if rule and rule.kind ~= ns.ItemRules.REALISED then
    return withSales(sales, ruled(rule, facts))
  end
  local isRealised = rule ~= nil and not context.buyingPrice
  if isRealised and not context.belowVendor then
    context = copyOf(context)
    context.belowVendor = true
  end
  local copper, pricing, detail = unruledValue(link, facts, bound, sales, context)
  if isRealised then
    local percent = rule.percent or 100
    detail.rule, detail.rulePercent = rule.kind, percent
    copper = math.floor(copper * percent / 100)
  end
  return copper, pricing, detail
end

-- Whether the item value Valuation.itemValue gave the item with this
-- link in `context`, with this pricing and detail, can be known now:
-- not when the item is unpriced because the client has not loaded its
-- facts, as for an item not seen since login, nor when its disenchant
-- value read a material whose facts have not loaded (`materialsUnknown`).
-- Re-pricing keeps an item's priced value from before, and today's prices
-- its value at stop, when its value now can't be known.
function Valuation.knownNow(link, context, pricing, detail)
  if detail and detail.materialsUnknown then
    return false
  end
  return not (pricing == Valuation.UNPRICED and context.itemFacts.lookup(link) == nil)
end

-- What one unit of the item would bring by each way to part with it, side
-- by side, for the bag plan (Core/BagPlan.lua): the parts itemValue picks
-- its one value from, by the same rules, with none of the player's choices
-- between them (the stale price, gear value and slow-seller policies)
-- applied. link and valuationContext: as Valuation.itemValue's. Nil while the client
-- has not loaded the item. Else a table of:
-- - facts: the item's facts;
-- - rule: the kind of its item rule, or nil;
-- - vendor: its vendor value in copper, nil when a merchant pays nothing;
-- - auction: nil when it is bound or soulbound, or has no AH value, else
--   { copper, pricing, source, ageDays, doubt }: its AH value net of the AH cut,
--   a grey's too, though itemValue never takes that. A fixed price takes
--   the AH value's place, with no cut taken, its pricing "fixed"; a
--   realised rule takes its percent of it. doubt: "earlier" or "vendor"
--   when that AH value should be checked, as the session's is, and why
--   (Core/PriceDoubt.lua), else nil;
-- - disenchant: nil when the disenchant table doesn't cover it, else
--   { copper, materialsUnknown, pricing, ageDays, unpriced }, bound or not;
--   materialsUnknown as itemValue's detail; pricing and ageDays the worst of
--   its materials' AH values, nil when it counts none; unpriced true when a
--   material has no AH value. The player's choices for the materials hold,
--   but not the one for stale prices, whose age is told instead;
-- - saleRate, soldPerDay: its sales, each nil when unknown or when it is
--   bound.
-- An ignore or vendor rule changes no figure: `rule` names it, and the
-- caller decides.
function Valuation.routes(link, valuationContext)
  local context = copyOf(valuationContext)
  context.stalePrices, context.forAdvice = nil, true
  local facts = context.itemFacts.lookup(link)
  if not facts then
    return nil
  end
  local bound = context.bound or facts.soulbound
  local rule = context.rules and context.rules[ns.ItemLinks.itemID(link)]
  local routes = {
    facts = facts,
    rule = rule and rule.kind,
    vendor = hasVendorValue(facts) and facts.vendorValue or nil,
  }
  if not bound then
    local sales = ns.SaleRate.lookup(context.saleRates, link)
    if sales then
      routes.saleRate, routes.soldPerDay = sales.saleRate, sales.soldPerDay
    end
    if rule and rule.kind == ns.ItemRules.FIXED then
      routes.auction = { copper = rule.copper, pricing = Valuation.FIXED }
    elseif context.priceSource then
      local copper, pricing, detail = ahValue(link, context)
      local doubt = copper and ns.PriceDoubt.ofItem(link, copper, facts.vendorValue, context) or nil
      if copper and rule and rule.kind == ns.ItemRules.REALISED then
        copper = math.floor(copper * (rule.percent or 100) / 100)
      end
      if copper then
        routes.auction = {
          copper = copper, pricing = pricing, source = detail.source, ageDays = detail.ageDays, doubt = doubt,
        }
      end
    end
  end
  local disenchant, materialsUnknown, prices = disenchantValue(facts, context)
  if disenchant then
    routes.disenchant = {
      copper = disenchant, materialsUnknown = materialsUnknown,
      pricing = prices.pricing, ageDays = prices.ageDays, unpriced = prices.unpriced,
    }
  end
  return routes
end

ns.Valuation = Valuation
