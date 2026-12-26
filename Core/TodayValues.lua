-- Session core (ADR 0003): a farm at today's prices (#75). A stopped
-- session's looted items valued now, in the tracker's valuation context
-- (the price source, the item rules and every Item values setting as they
-- are now), beside their values at stop: what the farm earned then and
-- what the same loot is worth now. Worked out whenever it is read and
-- never saved, so that re-pricing a session stays the player's choice
-- (Core/Repricing.lua). Internal to the session core; only the tracker
-- calls it.
--
-- "Then" is an item's value at stop: its `stopValues` entry when the
-- session was re-priced, else its stored item value, which is still the
-- one from stop. A session re-priced before `stopValues` were kept has no
-- "then" (StoredSession.stopValuesKnown): it has no change, faller or
-- riser, and its zone counts it in the total now and the active time
-- but not in the zone's faller and riser. Raw gold counts the same then and
-- now. Reals count at their value at stop then and at today's value of a
-- Real now, or at their value at stop while that is unknown
-- (Currency.thenAndNow). Consumables used and spending are left out: this
-- is about what the loot is worth.

local _, ns = ...

local TodayValues = {}

-- A change of the session's total smaller than this share is no change
-- worth a line.
TodayValues.MIN_CHANGE = 0.01

-- A function that gives an item's value per unit now, in `context` (see
-- Valuation.itemValue), or nil when it can't be known now
-- (Valuation.knownNow): the item is unpriced because its facts have not
-- loaded, as for an item the client has not seen since login, or its
-- disenchant value reads a material whose facts have not loaded; or when it
-- is a price to check (Core/PriceDoubt.lua), which says nothing yet. Each item is valued once, however many
-- sessions and links hold it (ItemLinks.sameItemKey). Sale rates are
-- asked only when the slow-seller rule needs them for the value.
function TodayValues.valuer(context)
  local valueContext = {}
  for key, value in pairs(context) do
    valueContext[key] = value
  end
  if not valueContext.slowSellersBelow then
    valueContext.saleRates = nil
  end
  local byKey, byLink = {}, {}
  local function valueOf(link)
    local key = ns.ItemLinks.sameItemKey(link)
    if byKey[key] == nil then
      local copper, pricing, detail = ns.Valuation.itemValue(link, valueContext)
      byKey[key] = ns.Valuation.knownNow(link, valueContext, pricing, detail) and not detail.doubt and copper
    end
    return byKey[key]
  end
  return function(link)
    -- By link first, which takes no reading of it.
    if byLink[link] == nil then
      byLink[link] = valueOf(link)
    end
    return byLink[link] or nil
  end
end

-- The stored session's looted items by item ID, then and now:
-- { [itemID] = { link, quantity, thenValue, nowValue } }, each value the
-- item's units together; and how many items' values are unknown now. A
-- link of an item that can't be valued now keeps its units' value from
-- stop, its share of the item's `stopValues` entry when there is one; the
-- item's other links take their values now.
local function itemsThenAndNow(stored, valueNow)
  local items = {}
  for link, entry in pairs(stored.items or {}) do
    local itemID = ns.HistoryIndex.itemID(link)
    if itemID then
      local item = items[itemID]
      if not item then
        item = { link = link, quantity = 0, thenValue = 0, nowValue = 0, unknownUnits = 0, unknownThen = 0 }
        items[itemID] = item
      end
      local thenValue = entry.quantity * entry.itemValue
      item.quantity = item.quantity + entry.quantity
      item.thenValue = item.thenValue + thenValue
      local value = valueNow(link)
      if value then
        item.nowValue = item.nowValue + entry.quantity * value
      else
        item.unknownUnits = item.unknownUnits + entry.quantity
        item.unknownThen = item.unknownThen + thenValue
      end
    end
  end
  local unknown = 0
  for itemID, item in pairs(items) do
    local atStop = stored.stopValues and stored.stopValues[itemID]
    if atStop then
      item.thenValue = atStop.value
      if item.unknownUnits > 0 and atStop.quantity and atStop.quantity > 0 then
        item.unknownThen = math.floor(atStop.value * item.unknownUnits / atStop.quantity + 0.5)
      end
    end
    if item.unknownUnits > 0 then
      item.nowValue = item.nowValue + item.unknownThen
      unknown = unknown + 1
    end
    item.unknownUnits, item.unknownThen = nil, nil
  end
  return items, unknown
end

-- An item's change from then to now: { link, thenValue, nowValue, change },
-- change being the share it gained or lost (-0.53 for a 53% fall), nil
-- when it was worth nothing then.
local function itemChange(item)
  local change
  if item.thenValue > 0 then
    change = (item.nowValue - item.thenValue) / item.thenValue
  end
  return { link = item.link, thenValue = item.thenValue, nowValue = item.nowValue, change = change }
end

-- The items whose fall in value lost the most, and whose rise gained the
-- most, as itemChange gives them, or nil when none fell or none rose.
-- Items of equal loss or gain keep a fixed order, by link.
local function fallerAndRiser(items)
  local faller, riser
  for _, item in pairs(items) do
    local difference = item.nowValue - item.thenValue
    if difference < 0 and (not faller or difference < faller.difference
        or (difference == faller.difference and item.link < faller.item.link)) then
      faller = { difference = difference, item = item }
    elseif difference > 0 and (not riser or difference > riser.difference
        or (difference == riser.difference and item.link < riser.item.link)) then
      riser = { difference = difference, item = item }
    end
  end
  return faller and itemChange(faller.item), riser and itemChange(riser.item)
end

-- The share a total changed from then to now, nil when it was 0 then.
local function changeOf(thenTotal, nowTotal)
  if thenTotal <= 0 then
    return nil
  end
  return (nowTotal - thenTotal) / thenTotal
end

-- A stored session (see Core/StoredSession.lua) at today's prices, valued
-- with `valueNow` (see TodayValues.valuer) and `realValue`, today's value
-- of a Real (nil when unknown): { thenTotal, nowTotal, thenGph, nowGph,
-- change, faller, riser, unknown }. The totals are raw gold, the value of
-- its Reals (Currency.thenAndNow) and looted item value, then and now,
-- raw gold counting the same in both; the GPHs those over the session's
-- active time, nil under a minute of it (Money.RATE_SECONDS); change the
-- share the total changed, nil when it was 0 then; faller and
-- riser the items that lost and gained the session most (see
-- fallerAndRiser); unknown how many items' values can't be known now, kept
-- at their values from stop. A session whose values at stop are
-- unknown has no thenTotal, thenGph, change, faller or riser.
function TodayValues.session(stored, valueNow, realValue)
  local items, unknown = itemsThenAndNow(stored, valueNow)
  local realsThen, realsNow = ns.Currency.thenAndNow(stored, realValue)
  local thenTotal, nowTotal = stored.rawGold + realsThen, stored.rawGold + realsNow
  local function gphOf(total)
    return stored.activeTime >= ns.Money.RATE_SECONDS and ns.Money.perHour(total, stored.activeTime) or nil
  end
  for _, item in pairs(items) do
    thenTotal = thenTotal + item.thenValue
    nowTotal = nowTotal + item.nowValue
  end
  if not ns.StoredSession.stopValuesKnown(stored) then
    return {
      nowTotal = nowTotal,
      nowGph = gphOf(nowTotal),
      unknown = unknown,
    }
  end
  local faller, riser = fallerAndRiser(items)
  return {
    thenTotal = thenTotal,
    nowTotal = nowTotal,
    thenGph = gphOf(thenTotal),
    nowGph = gphOf(nowTotal),
    change = changeOf(thenTotal, nowTotal),
    faller = faller,
    riser = riser,
    unknown = unknown,
  }
end

-- Adds an item's values in a session to its zone's.
local function addToZone(zone, itemID, link, thenValue, nowValue)
  local total = zone.items[itemID]
  if not total then
    total = { link = link, thenValue = 0, nowValue = 0 }
    zone.items[itemID] = total
  end
  total.thenValue = total.thenValue + thenValue
  total.nowValue = total.nowValue + nowValue
end

-- Adds a stored session's looted items to its zone's (TodayValues.zones),
-- item by item. For the few sessions that have something to say of an item:
-- a value at stop of its own, or one to check.
local function addOneByOne(zone, stored, valueNow)
  local stopKnown = ns.StoredSession.stopValuesKnown(stored)
  for itemID, item in pairs(itemsThenAndNow(stored, valueNow)) do
    if stopKnown and not ns.PriceHistory.isToCheck(stored, itemID) then
      addToZone(zone, itemID, item.link, item.thenValue, item.nowValue)
    end
    zone.nowTotal = zone.nowTotal + item.nowValue
  end
end

-- The same of any other session: only how many units of each link it has, and
-- what they were worth, since a link's units are worth the same now whichever
-- session has them. A long history has the same few hundred links in tens of
-- thousands of places, so this is what its Zones section waits for.
local function addUnits(zone, stored)
  local byLink = zone.byLink
  for link, entry in pairs(stored.items or {}) do
    local quantity, units = entry.quantity, byLink[link]
    if units then
      units.quantity = units.quantity + quantity
      units.thenValue = units.thenValue + quantity * entry.itemValue
    else
      local itemID = ns.HistoryIndex.itemID(link)
      byLink[link] = { itemID = itemID, quantity = quantity, thenValue = quantity * entry.itemValue }
      if itemID then
        -- Named by the first of its links the zone's sessions have.
        addToZone(zone, itemID, link, 0, 0)
      end
    end
  end
end

-- Values the units a zone's sessions have of each link, those of a link that
-- can't be valued now at their value from stop.
local function valueUnits(zone, valueNow)
  for link, units in pairs(zone.byLink) do
    if units.itemID then
      local value = valueNow(link)
      local nowValue = value and units.quantity * value or units.thenValue
      addToZone(zone, units.itemID, link, units.thenValue, nowValue)
      zone.nowTotal = zone.nowTotal + nowValue
    end
  end
end

-- The history at today's prices by start zone, for `character`
-- ("Name-Realm") or every character when it is nil, as ZoneStats.rows
-- groups it, valued with `valueNow` and `realValue` as TodayValues.session
-- values a session: { [zone] = { nowTotal, todayGph, faller, riser } },
-- keyed by the zone's name, or by false for sessions whose start zone is
-- unknown.
-- todayGph is the zone's total now over its active time; faller and
-- riser the items that lost and gained the zone's sessions most together
-- (see fallerAndRiser). A session whose values at stop are unknown
-- (StoredSession.stopValuesKnown) counts in the total now and the active
-- time, so that Today covers the sessions GPH does, but not in the
-- faller and the riser, nor does an item whose value at stop was one to
-- check (PriceHistory.isToCheck). For the same reason a session with a price
-- to check counts only where the zone has no other.
function TodayValues.zones(history, character, valueNow, realValue)
  local byZone, isSure = {}, {}
  for _, stored in ipairs(history) do
    if (character == nil or stored.character == character) and not stored.doubtful then
      isSure[stored.startZone or false] = true
    end
  end
  for _, stored in ipairs(history) do
    if (character == nil or stored.character == character)
      and not (stored.doubtful and isSure[stored.startZone or false]) then
      local key = stored.startZone or false
      local zone = byZone[key]
      if not zone then
        zone = { nowTotal = 0, activeTime = 0, items = {}, byLink = {} }
        byZone[key] = zone
      end
      if stored.doubtful or stored.repricedAt or stored.stopValues then
        addOneByOne(zone, stored, valueNow)
      else
        addUnits(zone, stored)
      end
      local _, realsNow = ns.Currency.thenAndNow(stored, realValue)
      zone.nowTotal = zone.nowTotal + stored.rawGold + realsNow
      zone.activeTime = zone.activeTime + stored.activeTime
    end
  end
  local rows = {}
  for key, zone in pairs(byZone) do
    valueUnits(zone, valueNow)
    local faller, riser = fallerAndRiser(zone.items)
    rows[key] = {
      nowTotal = zone.nowTotal,
      todayGph = ns.Money.perHour(zone.nowTotal, zone.activeTime),
      faller = faller,
      riser = riser,
    }
  end
  return rows
end

-- A share as a whole percent with its sign: "-53%", "+12%", "0%".
function TodayValues.percentText(change)
  local whole = math.floor(math.abs(change) * 100 + 0.5)
  if whole == 0 then
    return "0%"
  end
  return (change < 0 and "-" or "+") .. whole .. "%"
end

-- An item's name from its link, "[Arcane Crystal]" read as "Arcane
-- Crystal".
local function itemName(link)
  return link:match("|h%[(.-)%]|h") or link
end

-- An item's change as a line reads it: "Arcane Crystal -53%", the name
-- alone when it was worth nothing then. nameOf(link): the item as the
-- line names it, its name from its link when nil.
function TodayValues.itemText(item, nameOf)
  local name = (nameOf or itemName)(item.link)
  if item.change == nil then
    return name
  end
  return ("%s %s"):format(name, TodayValues.percentText(item.change))
end

-- What the session detail says of today's prices: "38g/h (-38%) · biggest
-- faller: Arcane Crystal -53%", naming the biggest riser instead when the
-- total rose. Nil when the total changed less than
-- MIN_CHANGE, or was 0 at stop. today: as TodayValues.session gives it;
-- moneyText(copper): money as the line shows it.
function TodayValues.line(today, moneyText)
  if today.change == nil or math.abs(today.change) < TodayValues.MIN_CHANGE then
    return nil
  end
  local text = ("%s/h (%s)"):format(moneyText(today.nowGph), TodayValues.percentText(today.change))
  if today.change < 0 and today.faller then
    text = ("%s · biggest faller: %s"):format(text, TodayValues.itemText(today.faller))
  elseif today.change > 0 and today.riser then
    text = ("%s · biggest riser: %s"):format(text, TodayValues.itemText(today.riser))
  end
  return text
end

ns.TodayValues = TodayValues
