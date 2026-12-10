-- Valuation step: the per-unit item value of one item, how it was priced
-- and why, by the rules of spec #3 ("Valuation rules") and spec #34 (item
-- rules, the AH cut and stale prices). Internal to the session core; the
-- session's items and tracker:itemValue call it.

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

-- The stale price policies: use a stale AH value, or give way to the
-- vendor value when the item has one.
Valuation.USE_STALE = "use"
Valuation.VENDOR_FOR_STALE = "vendor"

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

-- link: the item link. context, read and never changed:
-- - itemFacts: the item facts port;
-- - priceSource: the price source port, or nil for None;
-- - priceSourceId: that source's id, kept in the detail;
-- - rules: item rules by item ID (see Core/ItemRules.lua), or nil;
-- - ahCut: the AH cut, a whole percent, 0 when nil;
-- - stalePrices: "use" (the default) or "vendor".
-- Returns the item value in whole copper, how it was priced, and the
-- detail: a new table of `source` (the price source id) and `ageDays` (the
-- AH value's age in days, nil when unknown) when an AH value was used, and
-- `rule` (the rule's kind) when an item rule applied.
--
-- An item rule comes first. Without one, greys and soulbound items take
-- their vendor value: noisy AH prices for vendor trash, and gear that
-- can't be sold on the AH. Other items take their AH value, net of the AH
-- cut, falling back to the vendor value.
function Valuation.itemValue(link, context)
  local facts = context.itemFacts.lookup(link)
  local rule = context.rules and context.rules[ns.ItemLinks.itemID(link)]
  if rule then
    return ruled(rule, facts)
  end
  if not facts then
    return 0, Valuation.UNPRICED, {}
  end
  local tradable = facts.quality ~= POOR and not facts.soulbound
  if tradable and context.priceSource then
    local copper, pricing, detail = ahValue(link, context)
    local staleGivesWay = pricing == Valuation.STALE
      and context.stalePrices == Valuation.VENDOR_FOR_STALE and hasVendorValue(facts)
    if copper and not staleGivesWay then
      return copper, pricing, detail
    end
  end
  if hasVendorValue(facts) then
    return facts.vendorValue, Valuation.VENDOR, {}
  end
  return 0, Valuation.UNPRICED, {}
end

ns.Valuation = Valuation
