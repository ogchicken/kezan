-- Session core (ADR 0003, ADR 0009): what to do with what is in the bags.
-- One answer per stack, each with a short reason, from the values of
-- Valuation.routes, the player's own finished auctions and what the game
-- says of the stack. It advises and never acts. Plain Lua 5.1 that reads
-- no WoW global; Game/Bags.lua reads the bags for it.
--
-- The answers. The first rule that applies gives one:
--  1. an item whose facts have not loaded, or came secret: Loading;
--  2. on the player's keep list: Keep;
--  3. in an equipment set: Keep;
--  4. a quest item, or one that starts a quest: Keep;
--  5. conjured, a tool, ammunition, plain thrown weapons included, the
--     hearthstone, a bag, a key or an unopened container: Keep;
--  -  whether one of these holds couldn't be told, or whether it is bound:
--     Look. No item rule, price or later rule is asked;
--  6. an item rule: an ignored item is Keep, one valued at its vendor value
--     Vendor; a fixed price stands for the AH value, and a realised rule
--     scales it (Valuation.routes);
--  7. bound: Vendor for a grey, Look for gear of white quality or better,
--     which the player may want to wear, or keep for another role: neither a
--     merchant nor disenchanting can be undone. What no merchant buys either
--     is Look, and said to bring nothing;
--  8. no AH value: Vendor for a grey with a vendor value, else No price; and
--     Look when the auction house refuses this very stack, as it does one
--     with charges used, or Vendor for a grey;
--  -  a doubtful AH value (context.priceDoubt), one that may be far from what
--     the item sells for: Look, and the auction counts for nothing in what
--     the stack is worth. The player's fixed price is never doubted;
--  9. and 10. Auction when it beats the best other way by the larger of a
--     least sum, which grows with the character's level (leastMargin), and a
--     quarter of the vendor value, else the other way. The whole stack
--     counts, the auction after the AH cut and the deposits expected to be
--     lost before it sells. A grey is Auction only when something shows that
--     it sells: one of the player's own auctions that did, a region sale
--     rate, or an item rule. A price alone may be one listing nobody buys,
--     and item values don't take it either;
-- 11. with a stale price, or one of unknown age, an Auction answer stands,
--     marked with its age, but Vendor becomes Look for an uncommon or
--     better item. The prices of the materials count the same: Vendor
--     becomes Look when disenchanting is open and their prices are stale, of
--     unknown age or missing, and so does Disenchant when it beats an
--     auction and the two prices aren't as well known, or either is stale
--     (doubted). What a session is worth takes a price from a source that
--     tells no ages as fresh; advice doesn't;
-- 12. a Self-Found character can't use the auction house: no Auction
--     answers, and an item with no AH value is no puzzle. Nor can it sell
--     what disenchanting gives, so the materials' prices count for nothing.
--     Uncommon or better gear is Look, bound or not: it can't buy its gear,
--     so it may want to wear it, or the materials for itself;
-- 13. anything of white quality or better that isn't gear, such as
--     consumables, recipes, trade goods and the things turned in to
--     someone, is Look rather than Vendor: the player may need it. So are
--     white trinkets, tabards, shirts and the like, which are no more vendor
--     trash than those.
-- Whenever a rule leaves doubt the answer is Look or No price, never
-- Vendor, since a sale to a merchant can cost the player the item. What
-- isn't known of the character counts the same: an answer that would change
-- if it could disenchant, or were Self-Found, is Look.
--
-- Post or vendor. With `net` what the auction pays after the cut, B the
-- best other way, D the deposit and s the chance to sell, posting pays when
-- s > D / (net - B + D) (chanceNeeded): the same whether an unsold item is
-- posted again or goes the other way. Posted until it sells, it brings
-- net - D(1 - s)/s (postingWorth), which is what Auction is worth here.
-- s is (sold + 2 x prior) / (finished + 2), in auctions: the prior is
-- TradeSkillMaster's region sale rate, or even odds without one, but then
-- only from MIN_FINISHED finished auctions of the player's own. With
-- neither, no chance is made up: the answer is Auction only when it needs
-- to sell at most MAX_UNKNOWN_CHANCE of the time, else Look, and both say
-- how often it has to. Only one duration is judged, the one the player last
-- posted the item for, else the one of their last posting of anything, else
-- 24 hours, and a text that says how often it has to sell names it: how much
-- likelier a longer auction is to sell is not known, so durations are never
-- compared.

local _, ns = ...

local BagPlan = {}

BagPlan.AUCTION = "auction"
BagPlan.DISENCHANT = "disenchant"
BagPlan.VENDOR = "vendor"
BagPlan.LOOK = "look"
BagPlan.NO_PRICE = "noPrice"
BagPlan.KEEP = "keep"
BagPlan.LOADING = "loading"

local AUCTION, DISENCHANT, VENDOR = BagPlan.AUCTION, BagPlan.DISENCHANT, BagPlan.VENDOR
local LOOK, NO_PRICE, KEEP, LOADING = BagPlan.LOOK, BagPlan.NO_PRICE, BagPlan.KEEP, BagPlan.LOADING

-- The order the plan lists its answers in.
local ANSWER_ORDER = { AUCTION, DISENCHANT, VENDOR, LOOK, NO_PRICE, KEEP, LOADING }

-- Item qualities (Enum.ItemQuality), classes (Enum.ItemClass), a weapon
-- subclass (Enum.ItemWeaponSubclass) and bind types (Enum.ItemBind).
local WHITE, UNCOMMON, RARE = 1, 2, 3
local CONTAINER, WEAPON, ARMOR, PROJECTILE, QUIVER, QUEST_ITEM, KEY, PROFESSION = 1, 2, 4, 6, 11, 12, 13, 19
local THROWN, FISHING_POLE = 16, 20
-- The armor subclass (Enum.ItemArmorSubclass) of trinkets, tabards, shirts,
-- rings and the like, and the item classes of what a character uses up.
local GENERIC_ARMOR = 0
local CONSUMABLE, REAGENT, TRADE_GOODS = 0, 5, 7
local BIND_ON_EQUIP, BIND_QUEST = 2, 4

local HEARTHSTONE = 6948

-- Tools of the classic professions the item classes don't tell from other
-- weapons and trade goods, by item ID, from public game knowledge.
local TOOLS = {
  [2901] = true, -- Mining Pick
  [4471] = true, -- Flint and Tinder
  [5060] = true, -- Thieves' Tools
  [5956] = true, -- Blacksmith Hammer
  [6218] = true, -- Runed Copper Rod
  [6219] = true, -- Arclight Spanner
  [6339] = true, -- Runed Silver Rod
  [7005] = true, -- Skinning Knife
  [9149] = true, -- Philosopher's Stone
  [10498] = true, -- Gyromatic Micro-Adjustor
  [11130] = true, -- Runed Golden Rod
  [11145] = true, -- Runed Truesilver Rod
  [12709] = true, -- Finkle's Skinner
  [16207] = true, -- Runed Arcanite Rod
}

-- The trade goods subclasses each profession works with, by its skill line.
local GOODS_OF = {
  [129] = { [5] = true }, -- First Aid: cloth
  [164] = { [7] = true }, -- Blacksmithing: metal and stone
  [165] = { [6] = true }, -- Leatherworking: leather
  [171] = { [9] = true }, -- Alchemy: herbs
  [185] = { [8] = true }, -- Cooking: meat and fish
  [197] = { [5] = true }, -- Tailoring: cloth
  [202] = { [1] = true, [7] = true }, -- Engineering: parts, metal and stone
  [333] = { [12] = true }, -- Enchanting: dusts, essences and shards
}

-- What an auction has to pay over the best other way: leastMargin's copper,
-- or this share of the vendor value when that is more.
local MARGIN_SHARE = 0.25

-- The auction house's durations by the index a posting keeps: hours, and
-- the deposit as players report it, a percent of the vendor value.
local DURATIONS = { { hours = 2, share = 5 }, { hours = 8, share = 20 }, { hours = 24, share = 60 } }
local LONGEST = 3

-- The weight of the prior, in auctions, and the prior with no region sale
-- rate.
local PRIOR_WEIGHT = 2
local EVEN_ODDS = 0.5
-- How many of the player's own auctions have to have finished for them to
-- give a chance to sell without a region sale rate.
local MIN_FINISHED = 3
-- With no chance known, an auction is advised only when it pays from this
-- chance on.
local MAX_UNKNOWN_CHANCE = 0.25
-- The least region sale rate that shows a grey to sell at all: the one below
-- which an item is a slow seller, until the player chooses.
local GREY_SELLS = 0.05

-- The least a stack has to gain elsewhere for the warning at a merchant,
-- until the player chooses, and how many items the warning names.
BagPlan.DEFAULT_MIN_GAIN = 5000
BagPlan.MAX_WARNINGS = 6
-- How many times that gain a stack has to reach when the character would use
-- it itself: 10 gold of potions, unless the player chooses another gain.
local OWN_USE_TIMES = 20

-- How a price whose age isn't known is said to be so.
BagPlan.AGE_UNKNOWN = "price age unknown"

-- The keep list: the items the player always keeps, by item ID, shared by
-- the player's characters. KezanDB.keepItems = { [itemID] = true }, made on
-- first use. It is apart from the item rules, since a rule changes what an
-- item is worth and this doesn't.

-- Whether the item with this item ID is on the keep list.
function BagPlan.isKept(savedState, itemID)
  return savedState.keepItems ~= nil and savedState.keepItems[itemID] == true
end

-- Puts an item on the keep list, or takes it off. True, or nil and a
-- reason.
function BagPlan.setKept(savedState, itemID, kept)
  if not ns.ItemRules.isItemID(itemID) then
    return nil, "An item ID is a whole number above 0."
  end
  savedState.keepItems = savedState.keepItems or {}
  savedState.keepItems[itemID] = kept and true or nil
  return true
end

-- The arithmetic of posting.

-- The least an auction has to gain over the best other way to be worth the
-- posting, in copper, for a character of this level: 1 silver up to level 34
-- and when the level isn't known, then growing with its square, as what a
-- minute of farming brings does, to 3 silver at level 60. Not more: half of a
-- real seller's posts gained less than 8 silver a stack.
function BagPlan.leastMargin(level)
  return math.max(100, math.floor((level or 0) ^ 2 / 12))
end

-- How often an auction has to sell for posting to pay, from 0 to 1, or nil
-- when it never does: net and other in copper, what the auction pays after
-- the cut and what the best other way pays; deposit in copper.
function BagPlan.chanceNeeded(net, other, deposit)
  if net <= other then
    return nil
  end
  return deposit / (net - other + deposit)
end

-- What posting an item until it sells brings on average, in whole copper,
-- at this chance to sell: the deposits lost on the way taken off. Nil for a
-- chance of 0.
function BagPlan.postingWorth(net, deposit, chance)
  if chance <= 0 then
    return nil
  end
  return math.floor(net - deposit * (1 - chance) / chance)
end

-- The chance that an auction of the item sells, from 0 to 1, or nil when
-- there is too little to tell by. record: the item's entry of
-- Sales:auctionRecord, or nil; saleRate: its region sale rate, or nil.
function BagPlan.chanceToSell(record, saleRate)
  local sold, finished = record and record.sold or 0, record and record.finished or 0
  if not saleRate and finished < MIN_FINISHED then
    return nil
  end
  return (sold + PRIOR_WEIGHT * (saleRate or EVEN_ODDS)) / (finished + PRIOR_WEIGHT)
end

-- The deposit of `count` units at a duration: what the player's last
-- posting for it paid, by units, else the reported share of their vendor
-- value; at least 1 copper. Then true when it is the reported share.
local function depositOf(record, duration, count, vendor)
  local paid = record and record.deposits and record.deposits[duration]
  if paid then
    return math.max(1, math.floor(paid.copper * count / paid.quantity + 0.5)), false
  end
  return math.max(1, math.floor(vendor * DURATIONS[duration].share / 100 + 0.5)), true
end

-- The judging of one item.

-- How well a price is known: a fresh one, the player's own or a vendor
-- value; one whose source tells no ages; one that is old, or that its source
-- should have an age for and has not.
local SURE, UNDATED, OLD = 0, 1, 2

-- price: { pricing, ageDays }, as Valuation.routes gives them.
local function doubtOf(price)
  if price.pricing == ns.Valuation.STALE then
    return OLD
  elseif price.pricing == ns.Valuation.AH and price.ageDays == nil then
    return UNDATED
  end
  return SURE
end

-- Whether a grey's price is no more than a price: nothing shows that anyone
-- buys it.
local function isUnproven(routes, record)
  return routes.facts.quality < WHITE and not routes.rule and not (record and record.sold > 0)
    and (routes.saleRate or 0) < GREY_SELLS
end

-- What the auction of the whole stack comes to, as a row's `auction`; nil
-- when it can't be auctioned or has no AH value. lastDuration: context's.
local function auctionOf(routes, count, record, other, vendor, lastDuration)
  if not routes.auction then
    return nil
  end
  local duration = record and DURATIONS[record.duration] and record.duration
    or DURATIONS[lastDuration] and lastDuration or LONGEST
  local auction = {
    net = routes.auction.copper * count,
    pricing = routes.auction.pricing,
    source = routes.auction.source,
    ageDays = routes.auction.ageDays,
    stale = doubtOf(routes.auction) ~= SURE,
    duration = duration,
    hours = DURATIONS[duration].hours,
    sold = record and record.sold or 0,
    finished = record and record.finished or 0,
    inPart = record ~= nil and (record.inPart == true or record.sold % 1 ~= 0),
    saleRate = routes.saleRate,
    unproven = isUnproven(routes, record) or nil,
  }
  auction.deposit, auction.depositAbout = depositOf(record, duration, count, vendor)
  auction.chance = BagPlan.chanceToSell(record, routes.saleRate)
  auction.needed = BagPlan.chanceNeeded(auction.net, other, auction.deposit)
  auction.worth = auction.net
  if auction.chance then
    auction.worth = math.max(0, BagPlan.postingWorth(auction.net, auction.deposit, auction.chance) or 0)
  end
  return auction
end

-- Why an item is kept whatever it is worth (rules 2 to 5), or nil.
local function keepReason(item, facts, itemID, context)
  if context.kept and context.kept[itemID] then
    return "kept"
  elseif item.inSet then
    return "set"
  elseif item.startsQuest then
    return "startsQuest"
  elseif item.questItem or facts.classID == QUEST_ITEM or facts.bindType == BIND_QUEST then
    return "quest"
  elseif item.conjured then
    return "conjured"
  elseif itemID == HEARTHSTONE then
    return "hearthstone"
  elseif item.openable then
    return "openable"
  elseif facts.classID == PROJECTILE
    or (facts.classID == WEAPON and facts.subclassID == THROWN and facts.quality <= WHITE) then
    return "ammunition"
  elseif facts.classID == CONTAINER or facts.classID == QUIVER then
    return "bag"
  elseif facts.classID == KEY then
    return "key"
  elseif TOOLS[itemID] or facts.classID == PROFESSION
    or (facts.classID == WEAPON and facts.subclassID == FISHING_POLE) then
    return "tool"
  end
  return nil
end

-- What the game says of a stack that decides whether it is safe to part
-- with, each true, false, or nil when it couldn't be told.
local SAFETY_FACTS = { "bound", "inSet", "questItem", "startsQuest", "openable", "conjured" }

-- Whether anything the rules on what is kept go by is unknown: one of them
-- could then hold after all.
local function isUnchecked(item, facts)
  for _, field in ipairs(SAFETY_FACTS) do
    if item[field] == nil and not (field == "bound" and facts.soulbound) then
      return true
    end
  end
  return facts.classID == nil or facts.bindType == nil
end

local function isGear(facts)
  return facts.classID == WEAPON or facts.classID == ARMOR
end

-- Whether a merchant may be the end of an item: a grey, and plain armor and
-- weapons, of which a farm brings dozens.
local function isVendorTrash(facts)
  return facts.quality < WHITE
    or isGear(facts) and not (facts.classID == ARMOR and facts.subclassID == GENERIC_ARMOR and facts.quality == WHITE)
end

-- Whether the character would use the item up itself, as far as the client
-- tells: food, drink, potions, bandages and any other consumable, the
-- reagents of spells, and what its professions work with. professions:
-- context's.
local function isForOwnUse(facts, professions)
  if facts.quality < WHITE then
    return false
  elseif facts.classID == CONSUMABLE or facts.classID == REAGENT then
    return true
  elseif facts.classID == TRADE_GOODS then
    for skillLine in pairs(professions or {}) do
      if GOODS_OF[skillLine] and GOODS_OF[skillLine][facts.subclassID] then
        return true
      end
    end
  end
  return false
end

-- What is known of the prices behind an item's disenchant value, as a row's
-- `materials`; nil for an item that can't be disenchanted.
local function materialsOf(routes)
  local disenchant = routes.disenchant
  if disenchant then
    return {
      pricing = disenchant.pricing, ageDays = disenchant.ageDays, stale = doubtOf(disenchant) ~= SURE,
      unpriced = disenchant.unpriced,
    }
  elseif isGear(routes.facts) and routes.facts.quality >= UNCOMMON then
    return { untold = true }
  end
  return nil
end

-- What the best way but the auction house pays for a row, in copper.
local function bestOther(row, canDisenchant)
  return math.max(row.vendor or 0, canDisenchant and row.disenchant or 0)
end

-- The better of the vendor and disenchanting, for an item that won't be
-- auctioned: the answer and `reason`, or `none` when neither pays.
local function otherWay(row, canDisenchant, reason, none)
  if canDisenchant and (row.disenchant or 0) > (row.vendor or 0) then
    return DISENCHANT, reason
  elseif row.vendor then
    return VENDOR, reason
  end
  return none, none == LOOK and "littleAuction" or "noVendor"
end

-- Rules 9 and 10, for an unbound item with an AH value.
local function auctionOrOther(row, canDisenchant, level)
  local auction, other = row.auction, bestOther(row, canDisenchant)
  local margin = math.max(BagPlan.leastMargin(level), MARGIN_SHARE * (row.vendor or 0))
  if auction.net - other < margin then
    return otherWay(row, canDisenchant, auction.net > other and "littleMore" or "less", LOOK)
  elseif auction.unproven then
    return row.vendor and VENDOR or LOOK, "unproven"
  elseif not auction.chance then
    if BagPlan.chanceNeeded(auction.net, other, auction.deposit) <= MAX_UNKNOWN_CHANCE then
      return AUCTION, "pays"
    end
    return LOOK, "chance"
  elseif auction.worth - other >= margin then
    return AUCTION, "pays"
  end
  -- It can sell often enough to pay, and still bring too little more.
  return otherWay(row, canDisenchant, auction.chance > auction.needed and "littleMore" or "rarely", LOOK)
end

-- Rule 11, for an unbound item with an AH value whose best way is a merchant
-- or disenchanting, neither of which can be undone: Look when it is best
-- only by prices not known well enough. `reason` stays the true one.
local function doubted(row, answer, reason, canDisenchant)
  local auction, materials = row.auction, canDisenchant and row.materials or nil
  if answer == DISENCHANT then
    local known, knownMaterials = doubtOf(auction), doubtOf(materials)
    if known == OLD or knownMaterials == OLD or known ~= knownMaterials then
      return LOOK, auction.net < row.disenchant and "disenchantMore" or reason
    end
  elseif answer == VENDOR and row.quality >= UNCOMMON then
    if auction.stale then
      return LOOK, reason
    elseif materials and materials.untold then
      return LOOK, "disenchantUntold"
    elseif materials and (materials.stale or materials.unpriced) then
      return LOOK, "disenchantLess"
    end
  end
  return answer, reason
end

-- What an answer to sell pays, in copper, or nil for one that isn't.
local function paidBy(row, answer)
  if answer == VENDOR then
    return row.vendor
  elseif answer == AUCTION then
    return row.auction.worth
  elseif answer == DISENCHANT then
    return row.disenchant
  end
  return nil
end

-- The answer by rules 6 to 13, for an item nothing keeps, of a character
-- that is Self-Found or not and can disenchant or not.
local function answerFor(row, facts, rule, context, selfFound, canDisenchant)
  if rule == ns.ItemRules.IGNORE then
    return KEEP, "ignored"
  elseif rule == ns.ItemRules.VENDOR then
    -- The player's own word: no later rule softens it.
    return row.vendor and VENDOR or NO_PRICE, row.vendor and "vendorRule" or "noVendor"
  end

  local answer, reason
  if selfFound and facts.quality >= UNCOMMON and isGear(facts) then
    return LOOK, "selfFound"
  elseif row.bound and facts.quality >= WHITE and isGear(facts) then
    return LOOK, "bound"
  elseif row.bound or selfFound then
    if not row.vendor then
      return LOOK, "worthless"
    end
    answer, reason = VENDOR, row.bound and "bound" or "selfFound"
  elseif row.refused then
    if facts.quality < WHITE and row.vendor then
      return VENDOR, "refused"
    end
    return LOOK, "refused"
  elseif not row.auction then
    if facts.quality < WHITE and row.vendor then
      return VENDOR, "grey"
    end
    return NO_PRICE, context.valuation.priceSource and "noPrice" or "noSource"
  elseif row.auction.doubt and not row.auction.unproven then
    return LOOK, "doubtful"
  else
    answer, reason = auctionOrOther(row, canDisenchant, context.level)
    answer, reason = doubted(row, answer, reason, canDisenchant)
  end

  if answer == VENDOR and not isVendorTrash(facts) then
    return LOOK, "useful"
  end
  return answer, reason
end

-- The answer by rules 6 to 13. While the game doesn't say whether the
-- character is Self-Found, or can disenchant, an answer to sell stands only
-- when it is the same either way.
local function answerOf(row, facts, rule, context)
  local selfFound, canDisenchant = context.selfFound == true, context.canDisenchant == true
  local answer, reason = answerFor(row, facts, rule, context, selfFound, canDisenchant)
  if reason == "chance" and context.selfFound == nil then
    return LOOK, "unchecked"
  elseif paidBy(row, answer) then
    for _, isFound in ipairs({ selfFound, selfFound or context.selfFound == nil }) do
      for _, can in ipairs({ canDisenchant, canDisenchant or context.canDisenchant == nil }) do
        if answerFor(row, facts, rule, context, isFound, can) ~= answer then
          return LOOK, "unchecked"
        end
      end
    end
  end
  return answer, reason
end

-- Whether the full-bags line may name a stack, by its answer: a clear one
-- (Vendor, Auction or Disenchant), and what it is worth doesn't hang on a
-- price that is old, that its source should have an age for and has not, or
-- that is missing. The materials' prices count as the auction's while the
-- character may be able to disenchant. A source that tells no ages at all is
-- another matter: a stack resting on its prices may be named, their age said
-- to be unknown, or there would be next to nothing to name with
-- TradeSkillMaster.
local function isNameable(row, context)
  if not paidBy(row, row.answer) then
    return false
  elseif row.answer == VENDOR then
    -- answerOf left no doubt that matters to a sale. A grey listed for
    -- clearly more, that nothing shows to sell, may be sold, not deleted.
    return row.reason ~= "unproven"
  end
  local materials = context.canDisenchant ~= false and row.materials
  return not (row.answer == AUCTION and doubtOf(row.auction) == OLD
    or materials and (materials.unpriced or materials.untold or doubtOf(materials) == OLD))
end

-- What a row is worth: what its answer pays, else the most any way open to
-- it pays; nil when nothing does. An auction at a doubtful price, or of a
-- grey that nothing shows to sell, is no such way.
local function worthOf(row)
  local paid = paidBy(row, row.answer)
  if paid then
    return paid
  end
  local auction = row.auction
  local most = math.max(row.vendor or 0, auction and not auction.doubt and not auction.unproven and auction.worth or 0,
    row.canDisenchant and row.disenchant or 0)
  return most > 0 and most or nil
end

-- One stack's answer.
-- item: { link, count, and what the game says of the stack: bound, inSet
-- (in an equipment set), questItem, startsQuest, openable (an unopened
-- container), conjured, each true, false, or nil when it can't tell;
-- refused = true when the auction house wouldn't take this very stack, and
-- noValue = true when no merchant buys it, whatever its kind sells for;
-- loading = true when the stack can't be read }.
-- context, read and never changed:
-- - valuation: what the item is valued in (Tracker:planContext);
-- - kept: the keep list, { [itemID] = true }, or nil;
-- - auctions and lastDuration: what Sales:auctionRecord() returns, each or
--   nil;
-- - level: the character's, or nil when unknown;
-- - professions: { [skill line ID] = true } for each the character has, or
--   nil when unknown;
-- - priceDoubt(link, copper, facts), or nil: says whether an AH value may be
--   far from what the item sells for. copper: one unit's price as the source
--   gives it, before the cut; facts: the item facts port's. Returns nil, or
--   why, a short text to go after "the price is": "far above what a merchant
--   pays". Without it no price is doubted;
-- - canDisenchant and selfFound, for a Self-Found character: true, false,
--   or nil when it can't be told.
-- Returns a row: { link, itemID, count, bound (nil when unknown), quality, bindOnEquip,
-- answer, reason (a code, see BagPlan.reasonText), value, nameable (whether
-- the full-bags line may name it), vendor, disenchant, canDisenchant,
-- materials, materialsUnknown, auction, ruleKind, refused (as item's),
-- ownUse (true when the character would use it up itself) }. materials says how well the prices behind
-- disenchant are known, nil for what is no uncommon or better gear:
-- { pricing, ageDays, stale, unpriced }, as auction's, unpriced true when a
-- material has no price; or { untold = true } when what it disenchants into
-- isn't known. materialsUnknown is true while the client has not loaded one
-- of the materials, so that disenchant is not known in full yet. Every
-- amount is whole
-- copper for the whole stack, nil when that way pays nothing, as
-- disenchanting does for a Self-Found character. auction is
-- nil when it can't be auctioned or has no AH value, else { net, worth,
-- deposit, depositAbout, duration, hours, chance, needed, sold, finished,
-- inPart, saleRate, pricing, source, ageDays, stale, cut, doubt, unproven }:
-- doubt why its price is doubtful, nil when it isn't; unproven true for a
-- grey that nothing shows to sell; sold, finished
-- and inPart as Sales:auctionRecord's; net after the cut; stale
-- true for a price of unknown age too; worth net less the deposits expected
-- to be lost, or net while no chance is known; needed nil when it never
-- pays more than the other ways.
function BagPlan.judge(item, context)
  local count = item.count or 1
  local row = { link = item.link, itemID = item.link and ns.ItemLinks.itemID(item.link), count = count }
  local valuation = {}
  for key, value in pairs(context.valuation) do
    valuation[key] = value
  end
  -- A stack that may be bound counts no auction.
  valuation.bound = item.bound ~= false or nil
  local routes = not item.loading and row.itemID and ns.Valuation.routes(item.link, valuation)
  if not routes or not routes.facts.quality then
    row.answer, row.reason = LOADING, "loading"
    return row
  end

  local facts = routes.facts
  row.materialsUnknown = routes.disenchant and routes.disenchant.materialsUnknown or nil
  row.quality, row.ruleKind = facts.quality, routes.rule
  row.bound = facts.soulbound or item.bound
  row.bindOnEquip = row.bound == false and facts.bindType == BIND_ON_EQUIP
  row.refused = item.refused == true or nil
  row.ownUse = isForOwnUse(facts, context.professions) or nil
  row.vendor = item.noValue ~= true and routes.vendor and routes.vendor * count or nil
  if routes.disenchant and routes.disenchant.copper > 0 and not context.selfFound then
    row.disenchant = routes.disenchant.copper * count
  end
  row.canDisenchant = context.canDisenchant == true
  row.materials = materialsOf(routes)
  if not context.selfFound and not row.refused then
    local record = context.auctions and context.auctions[row.itemID]
    row.auction = auctionOf(routes, count, record, bestOther(row, row.canDisenchant), row.vendor or 0,
      context.lastDuration)
    if row.auction then
      row.auction.cut = valuation.ahCut or 0
      if context.priceDoubt and routes.auction.price then
        row.auction.doubt = context.priceDoubt(item.link, routes.auction.price, facts)
      end
    end
  end

  local kept = keepReason(item, facts, row.itemID, context)
  if kept then
    row.answer, row.reason = KEEP, kept
  elseif isUnchecked(item, facts) then
    row.answer, row.reason = LOOK, "unchecked"
  elseif context.canDisenchant ~= false and not context.selfFound
    and routes.disenchant and routes.disenchant.materialsUnknown then
    row.answer, row.reason = LOADING, "loading"
  else
    row.answer, row.reason = answerOf(row, facts, routes.rule, context)
  end
  row.value = worthOf(row)
  row.nameable = isNameable(row, context)
  return row
end

-- The answer for one unit of an item that is nobody's yet, such as one
-- linked in chat: as nobody has it, it is unbound, in no equipment set and
-- no quest's but by its kind. The row's `ofAny` is true, which has
-- BagPlan.tooltipText say so. An item someone has is judge's, with what the
-- game says of its stack.
function BagPlan.judgeOne(link, context)
  local row = BagPlan.judge({
    link = link, count = 1, bound = false, inSet = false, questItem = false, startsQuest = false,
    openable = false, conjured = false,
  }, context)
  row.ofAny = true
  return row
end

-- The plan.

-- The name in an item link, for sorting, or "".
local function nameOf(link)
  return link and link:match("|h%[(.-)%]|h") or ""
end

-- What the player tells a row's item by when Kezan names it: its name, which
-- a random suffix is part of, whatever its item ID, as two items can have one
-- name. Its ID while its link has no name. Nil for a stack that can't be read.
local function lookOf(row)
  local name = nameOf(row.link)
  return row.itemID and (name ~= "" and name or row.itemID)
end

-- What tells one stack from another but its units: the item, and all else
-- that can give two stacks of it different answers.
local function stackKey(slot)
  if slot.loading or not slot.link then
    return "loading"
  end
  local parts = { ns.ItemLinks.sameItemKey(slot.link) }
  for _, field in ipairs(SAFETY_FACTS) do
    table.insert(parts, tostring(slot[field]))
  end
  table.insert(parts, tostring(slot.refused))
  table.insert(parts, tostring(slot.noValue))
  return table.concat(parts, "\031")
end

-- Adds a judged stack to the row its item's stacks of the same answer
-- share, whose amounts are the sums of theirs.
local function addToRow(row, stack)
  row.count = row.count + stack.count
  for _, field in ipairs({ "vendor", "disenchant", "value" }) do
    if stack[field] then
      row[field] = (row[field] or 0) + stack[field]
    end
  end
  local auction = row.auction
  if auction then
    for _, field in ipairs({ "net", "deposit", "worth" }) do
      auction[field] = auction[field] + stack.auction[field]
    end
    auction.needed = BagPlan.chanceNeeded(auction.net, bestOther(row, row.canDisenchant), auction.deposit)
  end
end

-- A row of its own for a judged stack: a copy, as addToRow changes it.
local function newRow(stack)
  local row = { slots = {}, stacks = {}, largest = 0 }
  for field, value in pairs(stack) do
    row[field] = value
  end
  if stack.auction then
    row.auction = {}
    for field, value in pairs(stack.auction) do
      row.auction[field] = value
    end
  end
  return row
end

-- What to do with everything in the bags. Each stack is judged by itself,
-- as it is posted, sold and dropped by itself: what a single unit gains can
-- be too little where twenty of it gain enough. The stacks of an item with
-- the same answer for the same reason share a row.
-- slots: one entry per filled bag slot, as judge's item, with bag, slot
-- and ordinary: true when its bag takes any item, false for a reagent bag,
-- a quiver or another bag for one kind of item only. context: as judge's.
-- Returns { groups, rows, loading, waitsForInfo, worth }:
-- - groups: { answer, rows, value } for each answer given, Auction first
--   and Loading last, its rows the most valuable first, value their sum;
-- - rows: every row, as judge returns it, its amounts the sums of its
--   stacks', with `slots`, the entries of `slots` it holds, `stacks`, what
--   judge says of each of them alone, and largest, the units of its largest
--   stack. The row of stacks that can't be read counts stacks, not units;
-- - loading: how many stacks are still loading;
-- - waitsForInfo: true while anything a row says waits for item info;
-- - worth: the sum of what isn't kept;
-- - noPriceSource: true when there is no price source to ask.
function BagPlan.plan(slots, context)
  local plan = {
    groups = {}, rows = {}, loading = 0, waitsForInfo = false, worth = 0,
    noPriceSource = context.valuation.priceSource == nil,
  }
  local judged, rowsByKey, byAnswer = {}, {}, {}
  for _, slot in ipairs(slots) do
    local key = stackKey(slot)
    -- Stacks alike down to their units get one judging.
    local alike = key .. "\031" .. (slot.count or 1)
    local stack = judged[alike]
    if not stack then
      stack = BagPlan.judge(slot, context)
      stack.count = key == "loading" and 1 or stack.count
      judged[alike] = stack
    end
    local rowKey = table.concat({ key, stack.answer, stack.reason }, "\031")
    local row = rowsByKey[rowKey]
    if row then
      addToRow(row, stack)
    else
      row = newRow(stack)
      rowsByKey[rowKey] = row
      table.insert(plan.rows, row)
      byAnswer[row.answer] = byAnswer[row.answer] or {}
      table.insert(byAnswer[row.answer], row)
    end
    table.insert(row.slots, slot)
    table.insert(row.stacks, stack)
    row.largest = math.max(row.largest, stack.count)
    plan.waitsForInfo = plan.waitsForInfo or stack.answer == LOADING or stack.materialsUnknown == true
    if stack.answer == LOADING then
      plan.loading = plan.loading + 1
    elseif stack.answer ~= KEEP then
      plan.worth = plan.worth + (stack.value or 0)
    end
  end
  for _, answer in ipairs(ANSWER_ORDER) do
    local rows = byAnswer[answer]
    if rows then
      local value, place = 0, {}
      for index, row in ipairs(rows) do
        value, place[row] = value + (row.value or 0), index
      end
      table.sort(rows, function(a, b)
        if (a.value or 0) ~= (b.value or 0) then
          return (a.value or 0) > (b.value or 0)
        elseif nameOf(a.link) ~= nameOf(b.link) then
          return nameOf(a.link) < nameOf(b.link)
        end
        return place[a] < place[b]
      end)
      table.insert(plan.groups, { answer = answer, rows = rows, value = value })
    end
  end
  return plan
end

-- The least valuable stack that may go when the bags are full, of those
-- it may name (`nameable`) in a bag that takes any item: { row, slot,
-- stack, value, others }, slot its entry of the plan's slots, stack its own
-- judging, value what its answer pays for it and others whether there are
-- stacks of the item of another size, so that its count tells it from them;
-- nil when there is none. The line can name only an item and a count, so a
-- stack counts only when any other the player can't tell from it may go as
-- well, for as much: of two swords, one in an equipment set, neither is
-- named. While a stack can't be read, it could be a copy of any: nil.
function BagPlan.leastValuable(plan)
  -- What the line can't tell apart, by name and count: the stack's value,
  -- or false once one of them may not go or is worth something else.
  local valueOf, sizes = {}, {}
  local function each(handle)
    for _, row in ipairs(plan.rows) do
      for index, slot in ipairs(row.slots) do
        local stack = row.stacks[index]
        local item = lookOf(row)
        handle(row, slot, stack, item, item and item .. "\031" .. stack.count)
      end
    end
  end
  local isUnread = false
  each(function(_, slot, stack, item, look)
    if not item then
      isUnread = true
      return
    end
    local value = slot.ordinary == true and stack.nameable and stack.value or false
    if valueOf[look] == nil then
      valueOf[look] = value
      sizes[item] = (sizes[item] or 0) + 1
    elseif valueOf[look] ~= value then
      valueOf[look] = false
    end
  end)
  local least
  each(function(row, slot, stack, item, look)
    if not isUnread and valueOf[look] and (not least or stack.value < least.value) then
      least = { row = row, slot = slot, stack = stack, value = stack.value, others = sizes[item] > 1 }
    end
  end)
  return least
end

-- The reasons of a Look answer that waits for better prices (doubted).
local DOUBTS = {
  less = true, littleMore = true, rarely = true, disenchantMore = true, disenchantLess = true,
  disenchantUntold = true,
}

-- Whether a row would be Disenchant if its prices were known better.
local function mayDisenchant(row)
  return row.answer == LOOK and DOUBTS[row.reason] and row.canDisenchant
    and (row.disenchant or 0) > (row.vendor or 0)
end

-- What a row pays elsewhere than at a merchant, in copper, or nil when the
-- plan doesn't say it is worth more. A Look answer that only waits for how
-- often the item sells counts, since it is worth clearly more if it does,
-- and so do one that waits for prices to tell which other way is best and
-- one whose price has to be checked.
local function elsewhere(row)
  if row.answer == AUCTION or (row.answer == LOOK and (row.reason == "chance" or row.reason == "doubtful")) then
    return row.auction.worth
  elseif row.answer == DISENCHANT then
    return row.disenchant
  elseif mayDisenchant(row) then
    return math.max(row.disenchant, row.auction.worth)
  end
  return nil
end

-- The most a single stack of a row gains elsewhere, in copper.
local function largestGain(row)
  local most = 0
  for _, stack in ipairs(row.stacks) do
    most = math.max(most, elsewhere(stack) - (stack.vendor or 0))
  end
  return most
end

-- What to name before the player sells to a merchant: the items a stack of
-- which gains at least `minGain` copper elsewhere, the most first, then
-- those whose gain rests on a doubtful price, and the unbound Bind on Equip
-- items of rare quality or better that have no AH value: nothing can be said
-- of either but that they are worth a look. A grey counts only at a price
-- known to be fresh, as grey prices are noisy. What the character would use
-- up itself counts only from OWN_USE_TIMES that gain on: players carry a
-- stack of each potion to every repair, and don't sell them, but a slip with
-- a stack worth that much is one to stop. Returns at most `most` of { row,
-- kind, gain, elsewhere, units }, kind "worth", "grey" (Sell All Junk sells
-- it too), "doubtful" or "unpriced" (neither has a gain), units how many of
-- the item the bags hold in all, and how many more there are.
function BagPlan.warnings(plan, minGain, most)
  local list, units = {}, {}
  for _, row in ipairs(plan.rows) do
    local item = lookOf(row)
    if item then
      units[item] = (units[item] or 0) + row.count
    end
  end
  for _, row in ipairs(plan.rows) do
    local pays = elsewhere(row)
    if pays then
      local gain = pays - (row.vendor or 0)
      local isGrey = row.quality < WHITE
      if largestGain(row) >= minGain * (row.ownUse and OWN_USE_TIMES or 1) and not (isGrey and row.auction.stale) then
        if row.reason == "doubtful" then
          table.insert(list, { row = row, kind = "doubtful" })
        else
          table.insert(list, { row = row, kind = isGrey and "grey" or "worth", gain = gain, elsewhere = pays })
        end
      end
    elseif row.answer == NO_PRICE and row.bindOnEquip and row.quality >= RARE and row.vendor then
      table.insert(list, { row = row, kind = "unpriced" })
    end
  end
  table.sort(list, function(a, b)
    if (a.gain or -1) ~= (b.gain or -1) then
      return (a.gain or -1) > (b.gain or -1)
    elseif a.row.quality ~= b.row.quality then
      return a.row.quality > b.row.quality
    end
    return nameOf(a.row.link) < nameOf(b.row.link)
  end)
  local more = math.max(0, #list - most)
  for _ = 1, more do
    table.remove(list)
  end
  for _, warning in ipairs(list) do
    warning.units = units[lookOf(warning.row)]
  end
  return list, more
end

-- The plan as the player reads it. `money` formats copper: the client's
-- GetMoneyString, or one that shortens.

-- A chance an auction needs as a count: how many times, in how many. It is
-- never rounded down to one that loses: below a quarter it is rounded up to
-- the next 1 in N, from there to the next twentieth.
local function roundedUp(chance)
  if chance < 0.25 then
    return 1, math.min(100, math.floor(1 / chance + 1e-9))
  end
  return math.ceil(chance * 20 - 1e-9), 20
end

-- The same as a count the player can picture: "1 time in 4", "9 times in
-- 20", or nil when it is all but certain.
function BagPlan.chanceText(chance)
  local times, of = roundedUp(chance)
  if times >= of then
    return nil
  end
  for _, divisor in ipairs({ 10, 5, 4, 2 }) do
    if times % divisor == 0 and of % divisor == 0 then
      times, of = times / divisor, of / divisor
    end
  end
  return ("%d time%s in %d"):format(times, times == 1 and "" or "s", of)
end

-- "if it sells more than 9 times in 20", or nil when it hardly matters: it
-- pays when 1 auction in 20 sells. The chance goes for one duration only,
-- since the deposit does: a text with a condition names it (auctionText,
-- cellText).
local function conditionText(auction)
  if not auction.needed or auction.needed < 0.05 then
    return nil
  end
  local chance = BagPlan.chanceText(auction.needed)
  return chance and "if it sells more than " .. chance or "if it nearly always sells"
end

-- Whether nothing at all tells how often it sells, at a price that isn't
-- the player's own.
local function isUntried(auction)
  return auction.finished == 0 and not auction.saleRate and auction.pricing ~= ns.Valuation.FIXED
end

-- "auction for 24 hours, if it sells more than 9 times in 20", "auction, if
-- it sells at that price" when a low chance is enough but none is known,
-- else "auction".
local function auctionText(auction)
  local condition = conditionText(auction)
  if condition then
    return ("auction for %d hours, %s"):format(auction.hours, condition)
  end
  return isUntried(auction) and "auction, if it sells at that price" or "auction"
end

-- The same condition in a table's cell: "at 24 hours, if over 9 in 20 sell",
-- or nil.
local function cellText(auction)
  local condition = conditionText(auction)
  if not condition then
    return nil
  end
  local times, of = condition:match("(%d+) times? in (%d+)")
  if not times then
    return ("at %d hours, if nearly all sell"):format(auction.hours)
  end
  return ("at %d hours, if over %s in %s sell%s"):format(auction.hours, times, of, times == "1" and "s" or "")
end

local function rateText(auction)
  return ("TSM: %d%% sell"):format(math.floor(auction.saleRate * 100 + 0.5))
end

-- The share of the player's own auctions that sold, in whole percent: never
-- rounded up, as it stands beside how often it has to sell. The 1e-9 is for
-- 0.29 x 100, which comes to just under 29.
local function shareSold(auction)
  return math.floor(auction.sold / auction.finished * 100 + 1e-9)
end

-- How many of the player's own finished auctions sold: "9 of 10". Where one
-- of them sold in part, as a stack of a commodity can, no count of auctions
-- says it: "30% of 1".
local function soldText(auction)
  if not auction.inPart then
    return ("%d of %d"):format(auction.sold, auction.finished)
  end
  local share = shareSold(auction)
  return ("%s of %d"):format(share < 1 and "under 1%" or share .. "%", auction.finished)
end

-- How often it does sell: "you sold 9 of 10", "you sold 30% of 1", else
-- "TSM: 23% sell", by its region sale rate, else nil.
local function evidenceText(auction)
  if auction.finished > 0 then
    return "you sold " .. soldText(auction)
  end
  return auction.saleRate and rateText(auction) or nil
end

-- Whether the player's own auctions alone would say the opposite of whether
-- it sells often enough: the region sale rate, or the even odds without one,
-- tipped it (BagPlan.chanceToSell). Too few auctions to tell a chance by
-- never speak against posting it.
local function isTipped(auction)
  local needed = auction.needed
  return needed ~= nil and auction.finished > 0
    and (auction.sold / auction.finished > needed) ~= (not auction.chance or auction.chance > needed)
end

-- Whether the player's own auctions sold more often than it takes, but as
-- shown no more than the figure conditionText shows, which is rounded up.
local function isJustEnough(auction)
  if not conditionText(auction) or auction.finished == 0 then
    return false
  end
  local share, times, of = auction.sold / auction.finished, roundedUp(auction.needed)
  local shown = auction.inPart and shareSold(auction) / 100 or share
  return share > auction.needed and shown <= times / of
end

-- evidenceText beside how often it has to sell, " (you sold 9 of 10)", with
-- what tipped the answer when the player's own auctions would contradict
-- it: " (you sold 3 of 10, TSM: 80% sell)", and "just enough" when the
-- rounded figure would seem to. "" for none.
local function weighedText(auction)
  local evidence = evidenceText(auction)
  if evidence and isTipped(auction) then
    evidence = evidence .. ", " .. (auction.saleRate and rateText(auction) or "too few to go by")
  elseif evidence and isJustEnough(auction) then
    evidence = evidence .. ", just enough"
  end
  return evidence and " (" .. evidence .. ")" or ""
end

-- How old a price is that isn't known to be fresh: "price 5 days old", or
-- "prices 5 days old" with `noun`.
local function ageText(price, noun)
  if price.ageDays then
    return ("%s %d day%s old"):format(noun or "price", price.ageDays, price.ageDays == 1 and "" or "s")
  end
  return BagPlan.AGE_UNKNOWN
end

-- What isn't sure of a disenchant value, to put after it: ", material prices
-- up to 90 days old", or "" when nothing is.
local function materialsText(row)
  local materials = row.materials
  return (materials.stale and ", material " .. ageText(materials, "prices up to") or "")
    .. (materials.unpriced and ", some materials have no price" or "")
end

-- The same after a short reason, in a table's cell: ", prices 90 days old".
local function shortMaterialsText(row)
  return row.materials.stale and ", " .. ageText(row.materials, "prices") or ""
end

local REASONS = {
  loading = "Still loading",
  kept = "On your keep list",
  set = "In an equipment set",
  startsQuest = "Starts a quest",
  quest = "Quest item",
  conjured = "Conjured",
  hearthstone = "Your way home",
  openable = "Not opened yet",
  ammunition = "Ammunition",
  bag = "A bag",
  key = "A key",
  tool = "A tool",
  ignored = "Ignored by your item rule",
  vendorRule = "Your item rule says so",
  noVendor = "No merchant buys it",
  grey = "Grey, no auction price",
  noPrice = "No auction price yet",
  noSource = "No price addon to ask",
  less = "Auction pays no more",
  littleMore = "Auction pays little more",
  littleAuction = "Auction pays little, no merchant buys it",
  useful = "You may need it",
  unproven = "Grey, and no sign that it sells",
  refused = "The auction house won't take it",
  worthless = "No merchant buys it",
  unchecked = "Kezan couldn't check it: look first",
  rarely = "Sells too rarely at auction",
  disenchantMore = "Disenchanting pays more",
  disenchantLess = "Disenchanting pays no more",
  disenchantUntold = "Can't tell what it disenchants into",
}

-- Whether a Self-Found character can disenchant a row for its own use.
local function mayUseMaterials(row)
  return row.reason == "selfFound" and row.canDisenchant and row.materials ~= nil and not row.materials.untold
end

-- What a Self-Found character can do with gear, for its Look answer.
local function selfFoundText(row)
  if mayUseMaterials(row) then
    return row.vendor and "Self-Found: wear, disenchant or sell it" or "Self-Found: wear it or disenchant it"
  end
  return row.vendor and "Self-Found: wear it or sell it" or "Self-Found: you may want to wear it"
end

-- What can be done with bound gear, for its Look answer. What disenchanting
-- it would pay is said only to a character who can: a bound item can't be
-- given to one. No amount that rests on prices not known well: the row's
-- tooltip gives it with their age.
local function boundText(row, money)
  if not row.canDisenchant or (row.disenchant or 0) <= (row.vendor or 0) then
    return row.vendor and "Soulbound: wear it or sell it" or "Soulbound: wear it, no merchant buys it"
  elseif row.materials.stale or row.materials.unpriced then
    return row.vendor and "Soulbound: wear, disenchant or sell it" or "Soulbound: wear it or disenchant it"
  end
  return (row.vendor and "Wear it, disenchant it (%s) or sell it" or "Wear it or disenchant it (%s)")
    :format(money(row.disenchant))
end

-- Why a row has its answer, short enough for a table's cell.
function BagPlan.reasonText(row, money)
  local auction = row.auction
  if row.answer == DISENCHANT then
    return (row.vendor and "Vendor pays " .. money(row.vendor) or "No merchant buys it") .. shortMaterialsText(row)
  elseif row.reason == "selfFound" then
    return row.answer == LOOK and selfFoundText(row) or "Self-Found: no auctions"
  elseif row.reason == "bound" then
    return row.answer == LOOK and boundText(row, money) or "Soulbound"
  elseif row.reason == "worthless" then
    return row.bound and "Soulbound, and no merchant buys it" or REASONS.worthless
  elseif row.reason == "doubtful" then
    return ("Check the price: %s at auction"):format(money(auction.net))
  elseif row.answer == LOOK and row.reason == "disenchantLess" and not row.materials.stale then
    return "Some of its materials have no price"
  elseif row.answer == LOOK and DOUBTS[row.reason] and row.reason ~= "disenchantUntold" then
    local isMaterials = row.reason == "disenchantLess" or (mayDisenchant(row) and row.materials.stale)
    return REASONS[row.reason] .. (isMaterials and shortMaterialsText(row)
      or ", " .. ageText(auction, mayDisenchant(row) and "auction price" or nil))
  elseif row.reason == "rarely" then
    -- Not the player's own auctions when they sold often enough.
    local evidence
    if not isTipped(auction) then
      evidence = evidenceText(auction)
    elseif auction.saleRate then
      evidence = rateText(auction)
    end
    return REASONS.rarely .. (evidence and " (" .. evidence .. ")" or "")
  elseif row.reason == "chance" then
    return "Auction " .. (cellText(auction) or "if it sells")
  elseif row.reason == "pays" then
    local text
    if auction.pricing == ns.Valuation.FIXED then
      text = "Your fixed price"
    elseif auction.finished > 0 then
      text = "You sold " .. soldText(auction)
      if auction.inPart then
        text = text .. (auction.finished == 1 and " auction" or " auctions")
      end
    else
      -- A stale price's age takes the room of the condition, which the
      -- row's tooltip gives.
      text = evidenceText(auction)
        or (not auction.stale and (cellText(auction) or "Pays most, if it sells at that price") or "Pays most")
      text = text:gsub("^%l", string.upper)
    end
    return auction.stale and text .. ", " .. ageText(auction) or text
  end
  return REASONS[row.reason] or ""
end

-- Everything behind a row's answer, for its tooltip, a list of lines: what
-- each way pays for the whole stack, the deposit, and how often an auction
-- has to sell and does.
function BagPlan.detailLines(row, money)
  local lines = {}
  local function add(text, ...)
    table.insert(lines, select("#", ...) > 0 and text:format(...) or text)
  end
  if row.answer == LOADING then
    return lines
  end
  add(row.vendor and "A merchant pays " .. money(row.vendor) or "No merchant buys it.")
  local auction = row.auction
  if auction then
    if auction.pricing == ns.Valuation.FIXED then
      add("An auction pays %s, your fixed price", money(auction.net))
    else
      add("An auction pays about %s%s%s%s", money(auction.net),
        auction.cut > 0 and (" after the %d%% cut"):format(auction.cut) or ", with no cut taken",
        row.ruleKind == ns.ItemRules.REALISED and ", scaled by your item rule" or "",
        auction.stale and ", " .. ageText(auction) or "")
    end
    if auction.doubt then
      add("Check that price before you go by it: it is %s.",
        type(auction.doubt) == "string" and auction.doubt or "far from what such an item tends to bring")
    elseif auction.unproven then
      add("Nothing shows that it sells: a grey's price can be one listing nobody buys.")
    end
    add("Deposit for %d hours: %s%s, lost if it doesn't sell", auction.hours,
      auction.depositAbout and "about " or "", money(auction.deposit))
    local condition = conditionText(auction)
    if not auction.needed then
      add("Posting never pays more than the other ways.")
    elseif condition then
      add("Posting pays %s.", condition)
    end
    if auction.finished > 0 then
      add("You sold %s finished auction%s of it%s.", soldText(auction),
        auction.inPart and auction.finished == 1 and "" or "s",
        auction.inPart and ", counting what sold of each" or "")
    end
    if auction.saleRate then
      add("Region sale rate: %d%% (TradeSkillMaster).", math.floor(auction.saleRate * 100 + 0.5))
    end
    if auction.chance and auction.worth ~= auction.net then
      add("Less the deposits it is likely to lose, posting it brings about %s.", money(auction.worth))
    end
  end
  -- A bound item can't be given to an enchanter, so only one who can reads it.
  if row.disenchant and (row.canDisenchant or row.bound == false) then
    add(row.canDisenchant and "Disenchanting gives materials worth about %s%s"
      or "An enchanter could make materials worth about %s of it%s", money(row.disenchant), materialsText(row))
  elseif mayUseMaterials(row) then
    add("Disenchanting gives materials for your own use.")
  end
  return lines
end

-- What the warning at a merchant says of one of BagPlan.warnings' entries,
-- a list of lines: what it pays elsewhere and at the merchant, then that not
-- every one in the bags is meant, then what can't be undone.
function BagPlan.warningLines(warning, money)
  local row = warning.row
  local lines = {}
  if warning.kind == "unpriced" then
    table.insert(lines, "No auction price: look it up before you sell it.")
  elseif warning.kind == "doubtful" then
    table.insert(lines, ("Auction: %s, vendor: %s. The first looks doubtful: check it."):format(
      money(row.auction.net), row.vendor and money(row.vendor) or "nothing"))
  else
    local vendor = ", vendor: " .. (row.vendor and money(row.vendor) or "nothing")
    local isDisenchant = row.answer == DISENCHANT or mayDisenchant(row)
    -- Of two ways that wait for better prices, the auction's comes first.
    if not isDisenchant or (mayDisenchant(row) and row.auction.worth > (row.vendor or 0)) then
      local condition = row.reason == "chance" and conditionText(row.auction)
      table.insert(lines, ("Auction%s: about %s%s%s%s"):format(
        condition and (" for %d hours"):format(row.auction.hours) or "", money(row.auction.worth),
        condition and " " .. condition or "", vendor,
        row.auction.stale and ", " .. ageText(row.auction) or ""))
      vendor = ""
    end
    if isDisenchant then
      table.insert(lines, ("Disenchanting: about %s%s%s"):format(money(row.disenchant), vendor, materialsText(row)))
    end
  end
  if warning.units > row.count then
    table.insert(lines, ("Only %d of your %d: hover each in your bags to see which."):format(row.count, warning.units))
  end
  if warning.kind == "grey" then
    table.insert(lines, "Sell All Junk sells it too, and then you can't buy it back.")
  end
  if row.bindOnEquip then
    table.insert(lines, "Binds when equipped: buying it back makes it soulbound.")
  end
  if row.ownUse then
    table.insert(lines, "Yours to use? Right-click it in the bag plan to keep it.")
  end
  return lines
end

-- The line of advice on an item's tooltip, or nil when there is nothing
-- worth a line: "Best: vendor", "Best: auction for 24 hours, if it sells
-- more than 9 times in 20 (you sold 9 of 10)". For an item that is nobody's yet
-- (BagPlan.judgeOne): "With one of these, best: vendor". `whose`, optional,
-- says the same of others: "In your bags".
function BagPlan.tooltipText(row, money, whose)
  local auction = row.auction
  whose = row.ofAny and "With one of these" or whose
  local best = whose and whose .. ", best: " or "Best: "
  if row.answer == KEEP then
    return row.reason == "kept" and "Kept: on your keep list" or nil
  elseif row.answer == DISENCHANT then
    return ("%sdisenchant, about %s%s"):format(best, money(row.disenchant), materialsText(row))
  elseif row.answer == AUCTION or (row.answer == LOOK and row.reason == "chance") then
    return best .. auctionText(auction) .. weighedText(auction) .. (auction.stale and ", " .. ageText(auction) or "")
  elseif row.answer == LOOK and row.reason == "doubtful" then
    return ("%s the auction price first: %s looks doubtful"):format(whose and whose .. ", check" or "Check",
      money(auction.net))
  elseif row.answer == VENDOR and row.reason == "rarely" then
    return ("%svendor. Auction for %d hours pays %s%s"):format(best, auction.hours,
      conditionText(auction) or "only if it sells", weighedText(auction))
  elseif row.answer == VENDOR then
    return best .. "vendor"
  elseif mayDisenchant(row)
    or (row.answer == LOOK and row.reason == "bound" and row.canDisenchant
      and (row.disenchant or 0) > (row.vendor or 0)) then
    return ("%s would pay about %s%s"):format(whose and whose .. ", disenchanting" or "Disenchanting",
      money(row.disenchant), materialsText(row))
  end
  return nil
end

-- The line of advice on the character's own stacks of the item with this
-- link in the bags, for a list that names the item and not a stack: "In your
-- bags, best: vendor", "In your bags (soulbound), best: vendor". Nil without
-- one, while a stack can't be read, which could be another, and when the
-- stacks don't all have the same: of two swords, one in an equipment set,
-- nothing is said, nor of an item whose namesake with another item ID has
-- another line. A random suffix makes another item of it (lookOf).
function BagPlan.heldText(plan, link, money)
  local itemID, text, isHeld = ns.ItemLinks.itemID(link), nil, false
  local look = lookOf({ itemID = itemID, link = link })
  for _, row in ipairs(plan.rows) do
    if not row.itemID then
      return nil
    elseif lookOf(row) == look then
      local said = BagPlan.tooltipText(row, money, row.bound and "In your bags (soulbound)" or "In your bags")
      if not said or (text and text ~= said) then
        return nil
      end
      text, isHeld = said, isHeld or row.itemID == itemID
    end
  end
  return isHeld and text or nil
end

ns.BagPlan = BagPlan
