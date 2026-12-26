-- Session core (ADR 0003): doubtful prices (ADR 0012). One absurd auction,
-- cloth at a thousand gold, would make a session's GPH, and with it a
-- personal record, a zone's figures and the goal plans. An AH value is
-- doubtful when the evidence at hand speaks against it: the player's own
-- earlier values of the item, a price they accepted for it, or, with
-- neither, its vendor value. Its value stays what it is: Kezan asks the
-- player to check it. An item with no such evidence is never doubted, since
-- a true price accused is worse than an odd one missed.
--
-- A session is doubtful when doubtful items make DOUBTFUL_SHARE of its total
-- or more: what its figures say then rests on them. Until the player accepts
-- the price, or gives the item a rule and re-prices the session, it sets no
-- record and counts in no rate made of several sessions.

local _, ns = ...

local PriceDoubt = {}

-- Why a value is doubtful.
PriceDoubt.EARLIER = "earlier"
PriceDoubt.VENDOR = "vendor"

-- Against earlier values: more than this many times the highest of the
-- latest EARLIER_KEPT, once there are EARLIER_LEAST of them, or the price
-- accepted. A value under EARLIER_COPPER a unit is never doubted by them:
-- cheap goods swing, and don't make a session.
PriceDoubt.EARLIER_TIMES = 10
PriceDoubt.EARLIER_LEAST = 2
PriceDoubt.EARLIER_KEPT = 10
PriceDoubt.EARLIER_COPPER = 10000

-- With no earlier values to go by: more than this many times what a vendor
-- pays. Rare things do sell for thousands of times that: a Black Lotus about
-- 1,200 times, the dearest recipes and pets up to about 4,000.
PriceDoubt.VENDOR_TIMES = 10000
PriceDoubt.VENDOR_COPPER = 100000

-- The share of a session's total its doubtful items have to make.
PriceDoubt.DOUBTFUL_SHARE = 0.25

-- Whether an AH value is doubtful: EARLIER or VENDOR, for what speaks
-- against it, or nil when nothing does.
-- - copper: the item's AH value per unit, in copper;
-- - vendorValue: its vendor value, nil or 0 when a merchant pays nothing;
-- - earlier: { highest, count, accepted }, each nil when unknown, or nil:
--   the highest of the item's AH values in the player's stopped sessions, in
--   how many of them it had one, and the price the player accepted for it
--   (Tracker:earlierValues).
function PriceDoubt.reason(copper, vendorValue, earlier)
  local known = earlier and earlier.accepted
  if earlier and earlier.highest and (earlier.count or 0) >= PriceDoubt.EARLIER_LEAST then
    known = math.max(known or 0, earlier.highest)
  end
  if known and known > 0 then
    local isDoubtful = copper >= PriceDoubt.EARLIER_COPPER and copper > known * PriceDoubt.EARLIER_TIMES
    return isDoubtful and PriceDoubt.EARLIER or nil
  end
  if vendorValue and vendorValue > 0 and copper >= PriceDoubt.VENDOR_COPPER
    and copper > vendorValue * PriceDoubt.VENDOR_TIMES then
    return PriceDoubt.VENDOR
  end
  return nil
end

-- The same of the item with this link, its AH value just read in `context`,
-- a valuation context (Core/Valuation.lua), whose `earlierValues(itemID)`,
-- optional, gives the earlier ones. Never at the buying price: what a
-- consumable would cost makes no session look good.
function PriceDoubt.ofItem(link, copper, vendorValue, context)
  if context.buyingPrice or copper < PriceDoubt.EARLIER_COPPER then
    return nil
  end
  local itemID = ns.ItemLinks.itemID(link)
  return PriceDoubt.reason(copper, vendorValue, itemID and context.earlierValues and context.earlierValues(itemID))
end

-- The AH value per unit behind an item's value, an entry of a session or a
-- table that shows one: a percent rule's share made whole again. It is what is
-- doubted, and what the player accepts.
function PriceDoubt.price(entry)
  if entry.rulePercent and entry.rulePercent > 0 then
    return math.floor(entry.itemValue * 100 / entry.rulePercent + 0.5)
  end
  return entry.itemValue
end

-- An item's value per unit as the AH gave it (PriceDoubt.price), or nil when
-- its value is no AH value to go by: not one, a doubtful one, or one at the
-- buying price. One edited into nonsense is none.
local function auctionValue(entry)
  if (entry.pricing ~= "ah" and entry.pricing ~= "stale") or entry.doubt or entry.buyingPrice
    or type(entry.itemValue) ~= "number" then
    return nil
  end
  return PriceDoubt.price(entry)
end

-- The highest of the AH values a stored session has of an item, `links` being its
-- links of it in the loot index (Core/LootIndex.lua); nil when it has none.
function PriceDoubt.valueIn(stored, links)
  local highest
  for index = 1, stored.items and ns.LootIndex.linkCount(links) or 0 do
    local entry = stored.items[ns.LootIndex.linkAt(links, index)]
    local value = entry and auctionValue(entry)
    if value and (not highest or value > highest) then
      highest = value
    end
  end
  return highest
end

-- The latest AH values the stopped sessions have of an item, from its entry of
-- the loot index: those of the latest EARLIER_KEPT sessions that have one, the
-- newest first, with `highest` of them, 0 for none, and `read`, how many of the
-- entry's sessions were looked at. Kept there, as every refresh asks: only the
-- sessions stopped since are looked at the next time.
local function latestValues(entry)
  local kept = entry.earlier
  if kept and kept.read == entry.count then
    return kept
  end
  local values = { read = entry.count, highest = 0 }
  local function add(value)
    if value and #values < PriceDoubt.EARLIER_KEPT then
      table.insert(values, value)
      values.highest = math.max(values.highest, value)
    end
  end
  for place = entry.count, (kept and kept.read or 0) + 1, -1 do
    if #values == PriceDoubt.EARLIER_KEPT then
      break
    end
    add(PriceDoubt.valueIn(entry.sessions[place], entry.links[place]))
  end
  for _, value in ipairs(kept or {}) do
    add(value)
  end
  entry.earlier = values
  return values
end

-- What the stopped sessions say of the item whose entry of the loot index this
-- is, nil when none knows it: the highest of its AH values in the latest
-- EARLIER_KEPT sessions that have one, its versions together, and how many
-- those are; nil when none has.
function PriceDoubt.earlier(entry)
  local values = entry and latestValues(entry)
  if not values or #values == 0 then
    return nil
  end
  return values.highest, #values
end

-- Whether a session with these `items`, by link, and this total is doubtful.
function PriceDoubt.isDoubtful(items, total)
  local value = 0
  for _, entry in pairs(items or {}) do
    if entry.doubt then
      value = value + entry.quantity * entry.itemValue
    end
  end
  return value > 0 and value >= (total or 0) * PriceDoubt.DOUBTFUL_SHARE
end

-- The same of a session that has not stopped, whose total is not kept. Asked at
-- every unit hovered, and hardly any session has an item in doubt.
function PriceDoubt.isInDoubt(session)
  for _, entry in pairs(session.items or {}) do
    if entry.doubt then
      return PriceDoubt.isDoubtful(session.items,
        session.rawGold + ns.Items.value(session.items) + ns.Currency.value(session))
    end
  end
  return false
end

-- Marks a stored session as doubtful, or not, by its items as they are now.
function PriceDoubt.mark(stored)
  stored.doubtful = PriceDoubt.isDoubtful(stored.items, stored.total) or nil
end

-- The player accepts `copper` a unit, an AH value (PriceDoubt.price), for the
-- item with this ID: a stored session's entries of it lose their doubt, and so
-- does its value at stop, but for one priced above that by far.
function PriceDoubt.accept(stored, itemID, copper)
  local atStop = stored.stopValues and stored.stopValues[itemID]
  if atStop and atStop.value <= atStop.quantity * copper * PriceDoubt.EARLIER_TIMES then
    atStop.doubtful = nil
  end
  for link, entry in pairs(stored.items or {}) do
    if entry.doubt and ns.ItemLinks.itemID(link) == itemID
      and PriceDoubt.price(entry) <= copper * PriceDoubt.EARLIER_TIMES then
      entry.doubt = nil
    end
  end
end

-- Why a doubtful item's price should be checked, as read after the price.
function PriceDoubt.text(reason)
  if reason == PriceDoubt.EARLIER then
    return ("over %d times what it was worth in your sessions before"):format(PriceDoubt.EARLIER_TIMES)
  end
  return "over 10,000 times what a vendor pays for it"
end

ns.PriceDoubt = PriceDoubt
