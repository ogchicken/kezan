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
--   belowVendor = <true or nil>, -- its AH value would bring less than the
--                                -- vendor value it took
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

-- The fields of its price detail an entry keeps (see Valuation.itemValue).
local DETAIL_FIELDS = {
  "source", "ageDays", "rule", "rulePercent", "slowSeller", "belowVendor", "buyingPrice", "saleRate", "soldPerDay",
  "doubt", "noPrice",
}

local function setValue(entry, itemValue, pricing, detail)
  entry.itemValue, entry.pricing = itemValue, pricing
  for _, field in ipairs(DETAIL_FIELDS) do
    entry[field] = detail[field]
  end
  return entry
end

-- Gives `to` the item value, pricing and price detail `from` holds, and
-- returns it. Each is an entry, or a table that shows one.
function Items.copyValue(from, to)
  return setValue(to, from.itemValue, from.pricing, from)
end

-- Gives one item its item value and price detail (see Valuation.itemValue
-- for the context). Returns the price detail.
local function value(entry, link, context)
  local copper, pricing, detail = ns.Valuation.itemValue(link, context)
  setValue(entry, copper, pricing, detail)
  return detail
end

-- Re-values an entry that held a value. When the new one can't be known
-- now (Valuation.knownNow), it keeps the value, pricing and price detail
-- it held, if it held a priced one; an entry held unpriced takes the new
-- value, unpriced or partial, as it has nothing better. Returns whether
-- the new value can't be known now, then whether the entry's value stayed
-- as it was: kept, or unpriced still.
local function revalueKnown(entry, link, context)
  local kept = Items.copyValue(entry, {})
  local detail = value(entry, link, context)
  if ns.Valuation.knownNow(link, context, entry.pricing, detail) then
    return false, false
  end
  if kept.pricing ~= ns.Valuation.UNPRICED then
    Items.copyValue(kept, entry)
    return true, true
  end
  return true, entry.pricing == ns.Valuation.UNPRICED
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
-- `context`; an item they held already keeps its value when the new one
-- can't be known now, as Items.refreshLoaded does. fromPurchase: how many
-- of those units were bought during the session, for consumables used; 0
-- when nil. Returns the link `entries` hold the item under, and true when
-- the item's value can't be known now (Valuation.knownNow): it kept its
-- last priced value, or it is unpriced until the client loads the item,
-- or its value may change once a disenchant material loads.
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
  local unknown
  if entry.itemValue ~= nil then
    unknown = revalueKnown(entry, link, context)
  else
    local detail = value(entry, link, context)
    unknown = not ns.Valuation.knownNow(link, context, entry.pricing, detail)
  end
  return link, unknown
end

-- The units of an entry that count at its item value: all of them, less
-- any bought during the session.
function Items.valuedQuantity(entry)
  return entry.quantity - (entry.fromPurchase or 0)
end

-- Takes one unit of the item with this item ID out of `entries`, for an
-- opened item. link, optional, is the opened item's own link: the unit
-- comes from the entry of that item (ItemLinks.sameItemKey), so that
-- opening "X of the Bear" never takes "X of the Eagle"; when they hold
-- none of it, or link is nil, from any entry of the item ID. An item whose
-- quantity reaches 0 leaves them. Returns true and the link they held it
-- under if they held a unit, else false. entries: nil holds nothing.
function Items.remove(entries, itemID, link)
  entries = entries or {}
  local held = link and heldLink(entries, link)
  if not (held and ns.ItemLinks.itemID(held) == itemID and entries[held].quantity > 0) then
    held = nil
    for each, entry in pairs(entries) do
      if ns.ItemLinks.itemID(each) == itemID and entry.quantity > 0 then
        held = each
        break
      end
    end
  end
  if not held then
    return false
  end
  local entry = entries[held]
  entry.quantity = entry.quantity - 1
  if entry.quantity == 0 then
    entries[held] = nil
  end
  return true, held
end

-- The quantity of the item with this item ID in `entries`, every link of
-- it added up: 0 when it holds none. entries: nil holds nothing.
function Items.quantity(entries, itemID)
  local quantity = 0
  for link, entry in pairs(entries or {}) do
    if ns.HistoryIndex.itemID(link) == itemID then
      quantity = quantity + entry.quantity
    end
  end
  return quantity
end

-- Re-values every item of `entries` in `context`, but leaves an item
-- whose value can't be known now (Valuation.knownNow) as it is, value,
-- pricing and price detail: one unpriced because the client has not
-- loaded its facts, as for an item not seen since login, or one whose
-- disenchant value reads a material whose facts have not loaded. An item
-- held unpriced takes what can be had now: unpriced still, or a value
-- read without the missing material. Returns how many kept their value,
-- or stayed unpriced, because it can't be known now. entries: nil holds
-- nothing.
function Items.refreshLoaded(entries, context)
  local left = 0
  for link, entry in pairs(entries or {}) do
    local _, kept = revalueKnown(entry, link, context)
    if kept then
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

-- The most valuable single unit among `entries`: a session's top drop. Its
-- item value, 0 when there is none, then its link, the first in order of
-- links worth the same, nil when nothing is worth anything. An entry edited
-- into nonsense is passed over.
function Items.topDrop(entries)
  local top, topLink = 0, nil
  for link, entry in pairs(entries or {}) do
    local isReadable = type(entry.quantity) == "number" and type(entry.itemValue) == "number"
    if isReadable and entry.quantity > 0 and entry.itemValue > 0
      and (entry.itemValue > top or (entry.itemValue == top and link < topLink)) then
      top, topLink = entry.itemValue, link
    end
  end
  return top, topLink
end

ns.Items = Items
