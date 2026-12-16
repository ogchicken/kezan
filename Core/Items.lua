-- The items a session keeps: its looted items (session.items) and its
-- consumables used (session.consumed), each one entry per distinct item,
-- holding the quantity and the item value it was last given. Internal to
-- the session core: the tracker, the stored sessions (Core/StoredSession.lua)
-- and re-pricing (Core/Repricing.lua) call it. Every function takes the
-- table of entries, so both kinds are kept the same way.
--
-- An entry is keyed by the link the item was first seen with: a real
-- link, which the session detail shows and the price source and item
-- facts are asked about. A later drop or use of the same item adds to it
-- even when its link differs in a field that describes the player rather
-- than the item (see ItemLinks.sameItemKey).
--
-- entries[itemLink] = {
--   quantity = <n>,          -- every drop (or use) of the item added up
--   itemValue = <copper>,    -- per unit, from the last valuation
--   pricing = "ah" | "stale" | "vendor" | "fixed" | "ignored" | "unpriced"
--     | "disenchant",
--   source = <id or nil>,    -- the price source an AH value came from
--   ageDays = <n or nil>,    -- that AH value's age, nil when unknown
--   rule = <kind or nil>,    -- the item rule applied, if any
--   rulePercent = <n or nil>, -- a realised rule's percent
--   slowSeller = <true or nil>, -- a slow seller valued at its vendor value
--   buyingPrice = <true or nil>, -- an AH value taken at the buying price
--   saleRate = <0..1 or nil>,   -- the share of its auctions that sell
--   soldPerDay = <n or nil>,    -- units sold a day across the region
--   fromPurchase = <n or nil>, -- consumables used only: see below
-- }
--
-- A consumable used that was bought from a merchant during the session
-- has its cost in the session's spending already. Those units stay in
-- the entry's quantity, so the detail lists every unit used, and are
-- also counted in `fromPurchase`; they are worth 0 here, so that the
-- session does not pay for them twice. Only the rest are valued. Nil
-- when none were bought, and for looted items.

local _, ns = ...

local Items = {}

-- The fields of an entry its valuation gives.
local VALUE_FIELDS = {
  "itemValue", "pricing", "source", "ageDays", "rule", "slowSeller", "saleRate", "soldPerDay", "buyingPrice",
  "rulePercent",
}

-- Gives one item its item value and price detail (see Valuation.itemValue
-- for the context), each of VALUE_FIELDS.
local function value(entry, link, context)
  local detail
  entry.itemValue, entry.pricing, detail = ns.Valuation.itemValue(link, context)
  entry.source, entry.ageDays, entry.rule = detail.source, detail.ageDays, detail.rule
  entry.slowSeller, entry.saleRate, entry.soldPerDay = detail.slowSeller, detail.saleRate, detail.soldPerDay
  entry.buyingPrice, entry.rulePercent = detail.buyingPrice, detail.rulePercent
end

-- The link `entries` hold the item under, or nil if they hold none.
local function heldLink(entries, link)
  if entries[link] then
    return link
  end
  local key = ns.ItemLinks.sameItemKey(link)
  for held in pairs(entries) do
    if ns.ItemLinks.sameItemKey(held) == key then
      return held
    end
  end
  return nil
end

-- Adds `quantity` units of the item to `entries`, and values the item in
-- `context`. fromPurchase: how many of those units were bought during the
-- session, for consumables used; 0 when nil. Returns the link `entries`
-- hold the item under.
function Items.add(entries, link, quantity, context, fromPurchase)
  link = heldLink(entries, link) or link
  local entry = entries[link]
  if not entry then
    entry = { quantity = 0 }
    entries[link] = entry
  end
  entry.quantity = entry.quantity + quantity
  if fromPurchase and fromPurchase > 0 then
    entry.fromPurchase = (entry.fromPurchase or 0) + fromPurchase
  end
  value(entry, link, context)
  return link
end

-- The units of an entry that count at its item value: all of them, less
-- any bought during the session.
function Items.valuedQuantity(entry)
  return entry.quantity - (entry.fromPurchase or 0)
end

-- Takes one unit of the item with this item ID out of `entries`, for an
-- opened item. An item whose quantity reaches 0 leaves them. Returns true
-- and the link they held it under if they held a unit, else false.
-- entries: nil holds nothing.
function Items.remove(entries, itemID)
  for link, entry in pairs(entries or {}) do
    if ns.ItemLinks.itemID(link) == itemID and entry.quantity > 0 then
      entry.quantity = entry.quantity - 1
      if entry.quantity == 0 then
        entries[link] = nil
      end
      return true, link
    end
  end
  return false
end

-- The quantity of the item with this item ID in `entries`, every link of
-- it added up: 0 when it holds none. entries: nil holds nothing.
function Items.quantity(entries, itemID)
  local quantity = 0
  for link, entry in pairs(entries or {}) do
    if ns.ItemLinks.itemID(link) == itemID then
      quantity = quantity + entry.quantity
    end
  end
  return quantity
end

-- Re-values every item of `entries` in `context`. entries: nil holds
-- nothing.
function Items.refresh(entries, context)
  for link, entry in pairs(entries or {}) do
    value(entry, link, context)
  end
end

-- Re-values every item of `entries` in `context`, as Items.refresh, but
-- leaves an item whose value can't be known now as it is, value, pricing
-- and price detail: one unpriced because the client has not loaded its
-- facts, as for an item not seen since login. Returns how many it left.
-- entries: nil holds nothing.
function Items.refreshLoaded(entries, context)
  local left = 0
  for link, entry in pairs(entries or {}) do
    local kept = {}
    for _, field in ipairs(VALUE_FIELDS) do
      kept[field] = entry[field]
    end
    value(entry, link, context)
    if entry.pricing == ns.Valuation.UNPRICED and context.itemFacts.lookup(link) == nil then
      for _, field in ipairs(VALUE_FIELDS) do
        entry[field] = kept[field]
      end
      left = left + 1
    end
  end
  return left
end

-- The sum over `entries` of quantity times item value: a session's looted
-- item value, or the value of its consumables used, those bought during
-- the session left out. 0 for nil.
function Items.value(entries)
  local total = 0
  for _, entry in pairs(entries or {}) do
    total = total + Items.valuedQuantity(entry) * entry.itemValue
  end
  return total
end

-- The value of the single most valuable entry, by quantity times item
-- value: a session's top drop. 0 when there is none.
function Items.topValue(entries)
  local top = 0
  for _, entry in pairs(entries or {}) do
    top = math.max(top, entry.quantity * entry.itemValue)
  end
  return top
end

ns.Items = Items
