-- Session core (ADR 0003, ADR 0009): what to do with what is in the bags.
-- One answer per item, each with a short reason, from the values of
-- Valuation.routes, the player's own finished auctions and what the game
-- says of the stack. It advises and never acts. Plain Lua 5.1 that reads
-- no WoW global; Game/Bags.lua reads the bags for it.
--
-- The answers. The first rule that applies gives one:
--  1. an item whose facts have not loaded, or came secret: Loading;
--  2. on the player's keep list: Keep;
--  3. in an equipment set: Keep;
--  4. a quest item, or one that starts a quest: Keep;
--  5. conjured, a tool, ammunition, the hearthstone, a bag, a key or an
--     unopened container: Keep;
--  6. an item rule: an ignored item is Keep, one valued at its vendor value
--     Vendor; a fixed price stands for the AH value, and a realised rule
--     scales it (Valuation.routes);
--  7. bound: Disenchant when that beats the vendor and the character can,
--     else Vendor for a grey or white item and Look for a better one;
--  8. no AH value: Vendor for a grey with a vendor value, else No price;
--  9. and 10. Auction when it beats the best other way by the larger of 1
--     silver and a quarter of the vendor value, else the other way. The
--     whole stack counts, the auction after the AH cut and the deposits
--     expected to be lost before it sells;
-- 11. with a stale price an Auction answer stands, marked with its age,
--     but Vendor becomes Look for an uncommon or better item;
-- 12. a Self-Found character can't use the auction house: no Auction
--     answers, and an item with no AH value is no puzzle;
-- 13. anything of white quality or better that isn't gear, such as
--     consumables, recipes, trade goods and the things turned in to
--     someone, is Look rather than Vendor: the player may need it.
-- Whenever a rule leaves doubt the answer is Look or No price, never
-- Vendor, since a sale to a merchant can cost the player the item.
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
-- posted the item for, else 24 hours: how much likelier a longer auction
-- is to sell is not known, so durations are never compared.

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
local FISHING_POLE = 20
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

-- What an auction has to pay over the best other way: this much copper, or
-- this share of the vendor value when that is more.
local MIN_MARGIN = 100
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

-- The least a stack has to gain elsewhere for the warning at a merchant,
-- until the player chooses, and how many items the warning names.
BagPlan.DEFAULT_MIN_GAIN = 5000
BagPlan.MAX_WARNINGS = 6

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

-- What the auction of the whole stack comes to, as a row's `auction`; nil
-- when it can't be auctioned or has no AH value.
local function auctionOf(routes, count, record, other, vendor)
  if not routes.auction then
    return nil
  end
  local duration = record and DURATIONS[record.duration] and record.duration or LONGEST
  local auction = {
    net = routes.auction.copper * count,
    pricing = routes.auction.pricing,
    source = routes.auction.source,
    ageDays = routes.auction.ageDays,
    stale = routes.auction.pricing == ns.Valuation.STALE,
    duration = duration,
    hours = DURATIONS[duration].hours,
    sold = record and record.sold or 0,
    finished = record and record.finished or 0,
    saleRate = routes.saleRate,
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
  elseif facts.classID == PROJECTILE then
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

local function isGear(facts)
  return facts.classID == WEAPON or facts.classID == ARMOR
end

-- The better of the vendor and disenchanting, for an item that won't be
-- auctioned: the answer and `reason`, or `none` when neither pays.
local function otherWay(row, reason, none)
  if row.canDisenchant and (row.disenchant or 0) > (row.vendor or 0) then
    return DISENCHANT, reason
  elseif row.vendor then
    return VENDOR, reason
  end
  return none, none == LOOK and "littleAuction" or "noVendor"
end

-- Rules 9 and 10, for an unbound item with an AH value.
local function auctionOrOther(row, other)
  local auction = row.auction
  local margin = math.max(MIN_MARGIN, MARGIN_SHARE * (row.vendor or 0))
  if auction.net - other < margin then
    return otherWay(row, auction.net > other and "littleMore" or "less", LOOK)
  elseif not auction.chance then
    if auction.needed <= MAX_UNKNOWN_CHANCE then
      return AUCTION, "pays"
    end
    return LOOK, "chance"
  elseif auction.worth - other >= margin then
    return AUCTION, "pays"
  end
  return otherWay(row, "rarely", LOOK)
end

-- The answer by rules 6 to 13, for an item nothing keeps. `other` is the
-- best way other than the auction house, in copper.
local function answerOf(row, item, facts, rule, other, context)
  if rule == ns.ItemRules.IGNORE then
    return KEEP, "ignored"
  elseif rule == ns.ItemRules.VENDOR then
    -- The player's own word: no later rule softens it.
    return row.vendor and VENDOR or NO_PRICE, row.vendor and "vendorRule" or "noVendor"
  end

  local answer, reason
  if row.bound then
    answer, reason = otherWay(row, "bound", NO_PRICE)
    if answer == VENDOR and facts.quality >= UNCOMMON then
      answer = LOOK
    end
  elseif context.selfFound then
    answer, reason = otherWay(row, "selfFound", NO_PRICE)
  elseif not row.auction then
    if facts.quality < WHITE and row.vendor then
      return VENDOR, "grey"
    end
    return NO_PRICE, context.valuation.priceSource and "noPrice" or "noSource"
  else
    answer, reason = auctionOrOther(row, other)
    if answer == VENDOR and row.auction.stale and facts.quality >= UNCOMMON then
      answer, reason = LOOK, "stale"
    end
  end

  if answer == VENDOR and facts.quality >= WHITE and not isGear(facts) then
    return LOOK, "useful"
  elseif (answer == VENDOR or answer == DISENCHANT)
    and (item.questItem == nil or (item.inSet == nil and isGear(facts))) then
    -- The game didn't say whether it is a quest's or a set's.
    return LOOK, "unchecked"
  end
  return answer, reason
end

-- What a row is worth: what its answer pays, else the most any way open to
-- it pays; nil when nothing does.
local function worthOf(row)
  if row.answer == VENDOR then
    return row.vendor
  elseif row.answer == AUCTION then
    return row.auction.worth
  elseif row.answer == DISENCHANT then
    return row.disenchant
  end
  local most = math.max(row.vendor or 0, row.auction and row.auction.worth or 0,
    row.canDisenchant and row.disenchant or 0)
  return most > 0 and most or nil
end

-- One item's answer.
-- item: { link, count, and what the game says of the stack: bound, inSet
-- (in an equipment set), questItem, startsQuest, openable (an unopened
-- container), conjured, each true, false, or nil when it can't tell;
-- loading = true when the stack can't be read }.
-- context, read and never changed:
-- - valuation: what the item is valued in (Tracker:planContext);
-- - kept: the keep list, { [itemID] = true }, or nil;
-- - auctions: Sales:auctionRecord(), or nil;
-- - canDisenchant: true when the character can disenchant; false or nil
--   (unknown) advise as if it can't;
-- - selfFound: true for a Self-Found character.
-- Returns a row: { link, itemID, count, bound, quality, bindOnEquip,
-- answer, reason (a code, see BagPlan.reasonText), value, vendor,
-- disenchant, canDisenchant, auction, ruleKind }. Every amount is whole
-- copper for the whole stack, nil when that way pays nothing. auction is
-- nil when it can't be auctioned or has no AH value, else { net, worth,
-- deposit, depositAbout, duration, hours, chance, needed, sold, finished,
-- saleRate, pricing, source, ageDays, stale, cut }: net after the cut;
-- worth net less the deposits expected to be lost, or net while no chance
-- is known; needed nil when it never pays more than the other ways.
function BagPlan.judge(item, context)
  local count = item.count or 1
  local row = { link = item.link, itemID = item.link and ns.ItemLinks.itemID(item.link), count = count }
  local valuation = {}
  for key, value in pairs(context.valuation) do
    valuation[key] = value
  end
  valuation.bound = item.bound or nil
  local routes = not item.loading and row.itemID and ns.Valuation.routes(item.link, valuation)
  if not routes or not routes.facts.quality then
    row.answer, row.reason = LOADING, "loading"
    return row
  end

  local facts = routes.facts
  row.quality, row.ruleKind = facts.quality, routes.rule
  row.bound = (item.bound or facts.soulbound) and true or false
  row.bindOnEquip = not row.bound and facts.bindType == BIND_ON_EQUIP
  row.vendor = routes.vendor and routes.vendor * count
  row.disenchant = routes.disenchant and routes.disenchant.copper > 0 and routes.disenchant.copper * count or nil
  row.canDisenchant = context.canDisenchant == true
  local other = math.max(row.vendor or 0, row.canDisenchant and row.disenchant or 0)
  if not context.selfFound then
    local record = context.auctions and context.auctions[row.itemID]
    row.auction = auctionOf(routes, count, record, other, row.vendor or 0)
    if row.auction then
      row.auction.cut = valuation.ahCut or 0
    end
  end

  local kept = keepReason(item, facts, row.itemID, context)
  if kept then
    row.answer, row.reason = KEEP, kept
  elseif row.canDisenchant and routes.disenchant and routes.disenchant.materialsUnknown then
    row.answer, row.reason = LOADING, "loading"
  else
    row.answer, row.reason = answerOf(row, item, facts, routes.rule, other, context)
  end
  row.value = worthOf(row)
  return row
end

-- The plan.

-- The name in an item link, for sorting, or "".
local function nameOf(link)
  return link and link:match("|h%[(.-)%]|h") or ""
end

-- What tells one entry of the plan from another: the item, and all that can
-- give two stacks of it different answers.
local function entryKey(slot)
  if slot.loading or not slot.link then
    return "loading"
  end
  local parts = { ns.ItemLinks.sameItemKey(slot.link) }
  for _, field in ipairs({ "bound", "inSet", "questItem", "startsQuest", "openable", "conjured" }) do
    table.insert(parts, tostring(slot[field]))
  end
  return table.concat(parts, "\031")
end

-- What to do with everything in the bags, one row per item with all its
-- stacks together, so that two stacks of it never get different answers.
-- slots: one entry per filled bag slot, as judge's item, with bag, slot
-- and ordinary: true when its bag takes any item, false for a reagent bag,
-- a quiver or another bag for one kind of item only. context: as judge's.
-- Returns { groups, rows, loading, worth }:
-- - groups: { answer, rows, value } for each answer given, Auction first
--   and Loading last, its rows the most valuable first, value their sum;
-- - rows: every row, as judge returns it, with `slots`, the entries of
--   `slots` it holds, and largest, the units of its largest stack;
-- - loading: how many stacks are still loading;
-- - worth: the sum of what isn't kept.
function BagPlan.plan(slots, context)
  local entries, order = {}, {}
  for _, slot in ipairs(slots) do
    local key = entryKey(slot)
    local entry = entries[key]
    if not entry then
      entry = { item = {}, slots = {}, count = 0, largest = 0 }
      for field, value in pairs(slot) do
        entry.item[field] = value
      end
      entry.item.loading = key == "loading" or nil
      entries[key] = entry
      table.insert(order, entry)
    end
    local units = slot.count or 1
    table.insert(entry.slots, slot)
    entry.count, entry.largest = entry.count + units, math.max(entry.largest, units)
  end

  local plan = { groups = {}, rows = {}, loading = 0, worth = 0 }
  local byAnswer = {}
  for _, entry in ipairs(order) do
    entry.item.count = entry.item.loading and #entry.slots or entry.count
    local row = BagPlan.judge(entry.item, context)
    row.slots, row.largest = entry.slots, entry.largest
    if row.answer == LOADING then
      plan.loading = plan.loading + #entry.slots
    elseif row.answer ~= KEEP then
      plan.worth = plan.worth + (row.value or 0)
    end
    table.insert(plan.rows, row)
    byAnswer[row.answer] = byAnswer[row.answer] or {}
    table.insert(byAnswer[row.answer], row)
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
-- with a clear answer (Vendor, Auction or Disenchant) in a bag that takes
-- any item: { row, slot, value }, slot its entry of the plan's slots and
-- value what its answer pays for that stack; nil when there is none.
function BagPlan.leastValuable(plan)
  local least
  for _, row in ipairs(plan.rows) do
    if row.value and (row.answer == VENDOR or row.answer == AUCTION or row.answer == DISENCHANT) then
      for _, slot in ipairs(row.slots) do
        local value = math.floor(row.value * (slot.count or 1) / row.count)
        if slot.ordinary and (not least or value < least.value) then
          least = { row = row, slot = slot, value = value }
        end
      end
    end
  end
  return least
end

-- What a row pays elsewhere than at a merchant, in copper, or nil when the
-- plan doesn't say it is worth more. A Look answer that only waits for how
-- often the item sells counts: it is worth clearly more if it does.
local function elsewhere(row)
  if row.answer == AUCTION or (row.answer == LOOK and row.reason == "chance") then
    return row.auction.worth
  elseif row.answer == DISENCHANT then
    return row.disenchant
  end
  return nil
end

-- What to name before the player sells to a merchant: the items worth at
-- least `minGain` copper a stack more elsewhere, the most first, then the
-- unbound Bind on Equip items of rare quality or better that have no AH
-- value, which nothing can be said of but that they may be worth a look.
-- A grey counts only at a fresh price, as grey prices are noisy. Returns at
-- most `most` of { row, kind, gain, elsewhere }, kind "worth", "grey" (Sell
-- All Junk sells it too) or "unpriced" (no gain), and how many more there are.
function BagPlan.warnings(plan, minGain, most)
  local list = {}
  for _, row in ipairs(plan.rows) do
    local pays = elsewhere(row)
    if pays then
      local gain = pays - (row.vendor or 0)
      local isGrey = row.quality < WHITE
      if gain * row.largest / row.count >= minGain and not (isGrey and row.auction.stale) then
        table.insert(list, { row = row, kind = isGrey and "grey" or "worth", gain = gain, elsewhere = pays })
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
  return list, more
end

-- The plan as the player reads it. `money` formats copper: the client's
-- GetMoneyString, or one that shortens.

-- A chance as a count the player can picture: "1 time in 4", "9 times in
-- 20", or nil when it is all but certain. Below a quarter it is rounded up
-- to the next 1 in N, from there to the nearest twentieth.
function BagPlan.chanceText(chance)
  if chance < 0.25 then
    return ("1 time in %d"):format(math.min(100, math.floor(1 / chance + 1e-9)))
  end
  local times, of = math.floor(chance * 20 + 0.5), 20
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
-- pays when 1 auction in 20 sells.
local function conditionText(auction)
  if not auction.needed or auction.needed < 0.05 then
    return nil
  end
  local chance = BagPlan.chanceText(auction.needed)
  return chance and "if it sells more than " .. chance or "if it nearly always sells"
end

-- How often it does sell: "you: 3 of 10", else "TSM region: 23%", else nil.
-- A part-sold commodity makes a part of an auction, so counts are rounded.
local function evidenceText(auction)
  if auction.finished > 0 then
    return ("you: %d of %d"):format(math.floor(auction.sold + 0.5), math.floor(auction.finished + 0.5))
  elseif auction.saleRate then
    return ("TSM region: %d%%"):format(math.floor(auction.saleRate * 100 + 0.5))
  end
  return nil
end

-- How old a stale price is: "price 5 days old".
local function ageText(auction)
  if auction.ageDays then
    return ("price %d day%s old"):format(auction.ageDays, auction.ageDays == 1 and "" or "s")
  end
  return "price of unknown age"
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
  vendorRule = "Your item rule",
  noVendor = "No merchant buys it",
  grey = "Grey, no auction price",
  noPrice = "No auction price yet",
  noSource = "No price source",
  selfFound = "Self-Found: no auctions",
  less = "Auction pays no more",
  littleMore = "Auction pays little more",
  littleAuction = "Auction pays little, no merchant buys it",
  useful = "You may need it",
  unchecked = "Couldn't check your sets and quests",
}

-- Why a row has its answer, short enough for a table's cell.
function BagPlan.reasonText(row, money)
  local auction = row.auction
  if row.answer == DISENCHANT then
    return row.vendor and "Vendor pays " .. money(row.vendor) or "No merchant buys it"
  elseif row.reason == "bound" then
    if row.answer == LOOK and row.disenchant and row.disenchant > (row.vendor or 0) then
      return "Soulbound, disenchants for about " .. money(row.disenchant)
    end
    return row.answer == LOOK and "Soulbound: wear it or sell it" or "Soulbound"
  elseif row.reason == "stale" then
    return "Vendor pays more, but " .. ageText(auction)
  elseif row.reason == "rarely" then
    local evidence = evidenceText(auction)
    return "Auction sells too rarely" .. (evidence and " (" .. evidence .. ")" or "")
  elseif row.reason == "chance" then
    return "Auction, " .. (conditionText(auction) or "if it sells")
  elseif row.reason == "pays" then
    local text
    if auction.pricing == ns.Valuation.FIXED then
      text = "Your fixed price"
    elseif auction.finished > 0 then
      text = ("You sold %d of %d"):format(math.floor(auction.sold + 0.5), math.floor(auction.finished + 0.5))
    else
      -- A stale price's age takes the room of the condition, which the
      -- row's tooltip gives.
      text = evidenceText(auction) or (not auction.stale and conditionText(auction) or "Pays most")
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
    add("Deposit for %d hours: %s%s, lost if it doesn't sell", auction.hours,
      auction.depositAbout and "about " or "", money(auction.deposit))
    local condition = conditionText(auction)
    if not auction.needed then
      add("Posting never pays more than the other ways.")
    elseif condition then
      add("Posting pays %s.", condition)
    end
    if auction.finished > 0 then
      add("You sold %d of %d finished auctions of it.", math.floor(auction.sold + 0.5),
        math.floor(auction.finished + 0.5))
    end
    if auction.saleRate then
      add("Region sale rate: %d%% (TradeSkillMaster).", math.floor(auction.saleRate * 100 + 0.5))
    end
    if auction.chance and auction.worth ~= auction.net then
      add("Less the deposits it is likely to lose, posting it brings about %s.", money(auction.worth))
    end
  end
  if row.disenchant then
    add(row.canDisenchant and "Disenchanting: about %s, by the classic table"
      or "An enchanter would get about %s from disenchanting it.", money(row.disenchant))
  end
  return lines
end

-- What the warning at a merchant says of one of BagPlan.warnings' entries,
-- a list of lines: what it pays elsewhere and at the merchant, then what
-- can't be undone.
function BagPlan.warningLines(warning, money)
  local row = warning.row
  local lines = {}
  if warning.kind == "unpriced" then
    table.insert(lines, "No auction price: look it up before you sell it.")
  else
    local way = row.answer == DISENCHANT and "Disenchanting" or "Auction"
    local condition = row.answer == LOOK and conditionText(row.auction)
    table.insert(lines, ("%s: about %s%s, vendor: %s%s"):format(way, money(warning.elsewhere),
      condition and " " .. condition or "", row.vendor and money(row.vendor) or "nothing",
      row.answer ~= DISENCHANT and row.auction.stale and ", " .. ageText(row.auction) or ""))
  end
  if warning.kind == "grey" then
    table.insert(lines, "Sell All Junk sells it too, and then you can't buy it back.")
  end
  if row.bindOnEquip then
    table.insert(lines, "Binds when equipped: buying it back makes it soulbound.")
  end
  return lines
end

-- The line of advice on an item's tooltip, or nil when there is nothing
-- worth a line: "Best: vendor", "Best: auction, if it sells more than 9
-- times in 20 (you: 3 of 10)".
function BagPlan.tooltipText(row, money)
  local auction = row.auction
  if row.answer == KEEP then
    return row.reason == "kept" and "Kept: on your keep list" or nil
  elseif row.answer == DISENCHANT then
    return ("Best: disenchant, about %s"):format(money(row.disenchant))
  elseif row.answer == AUCTION or (row.answer == LOOK and row.reason == "chance") then
    local condition, evidence = conditionText(auction), evidenceText(auction)
    return "Best: auction" .. (condition and ", " .. condition or "") .. (evidence and " (" .. evidence .. ")" or "")
  elseif row.answer == VENDOR and row.reason == "rarely" then
    local condition, evidence = conditionText(auction), evidenceText(auction)
    return ("Best: vendor. Auction pays %s%s"):format(condition or "only if it sells",
      evidence and " (" .. evidence .. ")" or "")
  elseif row.answer == VENDOR then
    return "Best: vendor"
  elseif row.answer == LOOK and row.reason == "bound" and row.disenchant and row.disenchant > (row.vendor or 0) then
    return ("Disenchanting would pay about %s"):format(money(row.disenchant))
  end
  return nil
end

ns.BagPlan = BagPlan
