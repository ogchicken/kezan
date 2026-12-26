-- Session core (ADR 0003): plain Lua 5.1 that reads no WoW global. The
-- game reaches it only through the ports passed to Tracker.new.

local _, ns = ...

local Tracker = {}
Tracker.__index = Tracker

-- Session states, as stored on a session and shown in the frame figures.
-- NO_SESSION is never stored: it is the state when there is no current
-- session.
local RUNNING = "running"
local PAUSED = "paused"
local NO_SESSION = "none"

-- ports: clock, itemFacts, lootStrings (each documented with its fake in
-- spec/support/tracker.lua), priceSources, and these options:
-- - clock.steady, optional: seconds that only ever go on, whatever is done to
--   the clock, such as since the game started (GetTime). With it a clock put
--   forward during a session is told from time that passed (Tracker:now).
-- - priceSources: the price source ports of every price addon Kezan can
--   read, by id (such as "auctionator" or "tsm"). Each is shaped like
--   support.fakePriceSource and may have isLoaded(): a source whose
--   isLoaded() returns false, or that is missing from the table, is not
--   loaded. isLoaded is asked each time, so an addon that loads late is
--   picked up.
-- - priceSourceOrder: the ids in order of preference, for when the player
--   has made no choice or chose a source that is not loaded. Defaults to
--   the ids in alphabetical order.
-- - savedState: the table the in-game layer stores as KezanDB. The tracker
--   keeps its state there as it changes, so a tracker built later on the
--   same table carries on where this one left off.
-- - character: the key of the character logged in (Core/Characters.lua),
--   whose current session this is, and the one set aside; Tracker:playAs
--   gives it another.
-- - saleRates: the sale-rate port (see Core/SaleRate.lua), optional: with
--   none, every item's sales are unknown.
-- - currencies: the currency port, optional: quantity(currencyID) returns
--   the character's quantity of a currency now, or nil when the game can't
--   tell. With none, no session counts Reals (see Core/Currency.lua).
-- - dungeonStrings: the client's own lines on dungeons, optional: reset,
--   the format of the line that says one was reset, and refused, the line
--   that refuses an entry. One left out is never recognised (see
--   Tracker:systemLine).
function Tracker.new(ports)
  local tracker = setmetatable({}, Tracker)
  tracker.ports = ports
  tracker.saved = ports.savedState
  tracker.saved.currentSessions = tracker.saved.currentSessions or {}
  tracker.saved.history = tracker.saved.history or {}
  ns.StoredSession.restoreIds(tracker.saved)
  tracker.priceSources = ports.priceSources or {}
  tracker.priceSourceOrder = ports.priceSourceOrder
  if not tracker.priceSourceOrder then
    tracker.priceSourceOrder = {}
    for id in pairs(tracker.priceSources) do
      table.insert(tracker.priceSourceOrder, id)
    end
    table.sort(tracker.priceSourceOrder)
  end
  tracker.lines = ns.LootLines.new(ports.lootStrings)
  local dungeonStrings = ports.dungeonStrings or {}
  tracker.resetLine = ns.LootLines.readerOf(dungeonStrings.reset)
  tracker.refusedLine = dungeonStrings.refused
  -- Loot read in windows, waiting for its chat lines (Core/Kills.lua).
  tracker.pendingLoot = {}
  tracker.openedLoot = ns.OpenedLoot.new()
  -- The corpses looted since nothing counts (Core/Uncounted.lua).
  tracker.uncounted = ns.Uncounted.none()
  -- What the history adds up to, by name (ofHistory).
  tracker.kept = {}
  -- What each stored session could set a record with, by session (Records.addTo).
  tracker.couldSet = setmetatable({}, { __mode = "k" })
  -- The sessions just stopped that held nothing worth keeping, each
  -- { stored, position }, for money still to come (keepAfterAll).
  tracker.notKept = {}
  tracker:playAs(ports.character)
  return tracker
end

-- The names of the client's loot and coin strings that are gone, without
-- which some loot is never counted (LootLines:missing); empty as a rule.
function Tracker:missingLootStrings()
  return self.lines:missing()
end

-- Takes `character`, a key, as the one logged in: when the tracker is
-- built, and before the game has loaded (Tracker:gameLoaded) should the
-- client have told the whole name only then. A session running from before
-- this load keeps its last run until the game has loaded: no currency
-- read counts meanwhile (Tracker:readCurrencies).
function Tracker:playAs(character)
  self.character = character
  local current = self:currentSession()
  self.awaitingLoad = current ~= nil and current.state == RUNNING or nil
end

-- The character's current session (running or paused) in saved state, or
-- nil. A stored session is plain data: strings, numbers and tables.
function Tracker:currentSession()
  return self.saved.currentSessions[self.character]
end

function Tracker:setCurrentSession(session)
  -- What was said of the one before (Tracker:placeSeen).
  self.pausedIn = nil
  self.uncounted = ns.Uncounted.none()
  self.saved.currentSessions[self.character] = session
  ns.StoredSession.keepCurrentId(self.saved, self.character, session)
end

-- The session the character set aside (Core/SetAside.lua), or nil. Always
-- paused, and never the current one.
function Tracker:sessionAside()
  return self.saved.setAside and self.saved.setAside[self.character]
end

function Tracker:setSessionAside(session)
  local setAside = self.saved.setAside or {}
  setAside[self.character] = session
  self.saved.setAside = next(setAside) ~= nil and setAside or nil
end

-- The id of the current session, and of the one set aside
-- (StoredSession.id), or nil. A question or a menu about a session keeps
-- its id and gives it back with the answer, since another session may be
-- current by then: Tracker:stop, discard, aside, back, markRaidNight,
-- joinRun, splitRun and setNote take it.
function Tracker:currentId()
  local session = self:currentSession()
  return session and ns.StoredSession.id(session)
end

function Tracker:asideId()
  local session = self:sessionAside()
  return session and ns.StoredSession.id(session)
end

-- The character's stopped session with this id, or nil.
local function stoppedWithId(tracker, id)
  for index = #tracker.saved.history, 1, -1 do
    local stored = tracker.saved.history[index]
    if stored.character == tracker.character and ns.StoredSession.id(stored) == id then
      return stored
    end
  end
  return nil
end

-- The character's session with this id: the current one, the one set aside,
-- or one stopped, and then true after it; nil when it is gone.
local function sessionWithId(tracker, id)
  if tracker:currentId() == id then
    return tracker:currentSession()
  elseif tracker:asideId() == id then
    return tracker:sessionAside()
  end
  local stopped = stoppedWithId(tracker, id)
  return stopped, stopped ~= nil
end

-- Where the character's session with this id is now: "current", "aside" or
-- "stopped", and then its key; nil when it is gone. For a row that leads to
-- a session, which may have been set aside or stopped since it was filled.
function Tracker:sessionPlace(id)
  local session, isStopped = sessionWithId(self, id)
  if not session then
    return nil
  elseif isStopped then
    return "stopped", ns.StoredSession.key(session)
  end
  return session == self:currentSession() and "current" or "aside"
end

-- Why nothing is done to the session with this id: another is current
-- since it was asked for, or none is. Nil when it is the current one, or
-- when `id` is nil, as for a command, which means the one current now.
-- `undone`: what wasn't done, such as "nothing was stopped".
local function notCurrent(tracker, id, undone)
  if id == nil or tracker:currentId() == id then
    return nil
  end
  local aside, stopped = tracker:sessionAside(), stoppedWithId(tracker, id)
  if tracker:asideId() == id then
    return ("Your %s is set aside now, so %s. /kz back returns to it."):format(ns.SetAside.name(aside), undone)
  elseif stopped then
    return ("Your %s has stopped and is in the history, so %s."):format(ns.SetAside.name(stopped), undone)
  end
  return ("That session is gone, so %s."):format(undone)
end

-- The choice of no price source, kept in saved state like a source's id.
local NONE = "none"

-- Whether the price source with this id is loaded now.
function Tracker:isPriceSourceLoaded(id)
  local port = self.priceSources[id]
  if not port then
    return false
  end
  if port.isLoaded == nil then
    return true
  end
  return port.isLoaded() and true or false
end

-- The ids of the price sources loaded now, in order of preference.
function Tracker:loadedPriceSources()
  local loaded = {}
  for _, id in ipairs(self.priceSourceOrder) do
    if self:isPriceSourceLoaded(id) then
      table.insert(loaded, id)
    end
  end
  return loaded
end

-- The price source item values come from: a source's id, or "none". Then,
-- when no price addon is loaded, the reason, so that the settings panel
-- can say why no source can be chosen. The choice is kept in saved state
-- (account-wide). With no choice made, or when the source chosen is not
-- loaded now, it is the first loaded source in order of preference.
function Tracker:priceSource()
  local loaded = self:loadedPriceSources()
  if #loaded == 0 then
    return NONE, "No price addon is loaded."
  end
  local choice = self.saved.priceSource
  if choice == NONE then
    return NONE
  elseif choice and self:isPriceSourceLoaded(choice) then
    return choice
  end
  return loaded[1]
end

-- The price source the player chose, a source's id or "none", or nil when
-- no choice is kept and the tracker takes the first loaded source.
function Tracker:priceSourceChoice()
  return self.saved.priceSource
end

-- Keeps the price source choice, a source's id or "none", in saved state,
-- and re-values the current session's items from it at once, as every
-- setting that values items does, and those of the one set aside
-- (Tracker:refresh). nil clears the choice, so that the first loaded source
-- in order of preference is used, as when no choice was ever made.
function Tracker:setPriceSource(name)
  self.saved.priceSource = name
  self:refresh()
end

-- What valuing an item reads (see Valuation.itemValue): the item facts
-- port, the chosen price source's port (nil for None) and id, the item
-- rules, the AH cut, the stale price policy, the gear value policy, the
-- sale-rate port and the slow-seller threshold while the rule is on.
function Tracker:valuationContext()
  local id = self:priceSource()
  local port = self.priceSources[id]
  local slowSellersOn, threshold = self:slowSellers()
  return {
    itemFacts = self.ports.itemFacts,
    priceSource = port,
    priceSourceId = port and id or nil,
    rules = self.saved.itemRules,
    ahCut = self:ahCut(),
    stalePrices = self:stalePrices(),
    gearValue = self:gearValue(),
    saleRates = self.ports.saleRates,
    slowSellersBelow = slowSellersOn and threshold or nil,
    earlierValues = function(itemID) return self:earlierValues(itemID) end,
  }
end

-- What the history adds up to in one way, kept between reads and brought up
-- to its newest session (Core/HistoryIndex.lua). name: the way; newData and
-- add: how, as HistoryIndex.new takes them, the same for a name each time.
-- count, optional: only the first that many sessions. A caller changes
-- nothing in it.
local function ofHistory(self, name, newData, add, count)
  local index = self.kept[name] or ns.HistoryIndex.new(newData, add)
  self.kept[name] = index
  return index:read(self.saved.history, count)
end

-- The name of what is kept of `character`'s sessions started at `since` or
-- later, each nil for any.
local function scopeName(name, character, since)
  return ("%s|%s|%s"):format(name, character or "", since or "")
end

-- Which stopped sessions know an item, and by which links
-- (Core/LootIndex.lua). Items leaving the bags ask for it
-- (Core/Outcomes.lua), and each arrow shot is one.
local function lootIndex(self)
  self.kept.loot = self.kept.loot
    or ns.HistoryIndex.new(ns.LootIndex.new, ns.LootIndex.add, ns.LootIndex.remove)
  return self.kept.loot:read(self.saved.history)
end

-- A stored session changed in its place: what it added to is worked out again
-- when next asked for. Not the loot index, which is told where a value changes
-- (LootIndex.revalued).
local function sessionEdited(self, stored)
  self.kept = { loot = self.kept.loot }
  self.couldSet[stored] = nil
end

-- The sessions of `gone`, { [stored] = true }, are about to leave the history:
-- to be called before every change to it but a session joining at its end.
local function sessionsLeaving(self, gone)
  for _, index in pairs(self.kept) do
    index:leave(self.saved.history, gone)
  end
end

local function newIndex()
  return {}
end

-- What the player's stopped sessions say an item is worth on the AH, for
-- Core/PriceDoubt.lua: { highest, count, accepted }.
function Tracker:earlierValues(itemID)
  local highest, count = ns.PriceDoubt.earlier(lootIndex(self).byItem[itemID])
  return {
    highest = highest, count = count,
    accepted = self.saved.acceptedPrices and self.saved.acceptedPrices[itemID],
  }
end

-- Why the AH value now of the item with this link should be checked,
-- PriceDoubt.EARLIER or VENDOR, and that value, before a percent rule's share
-- is taken of it; nil when nothing speaks against it, it has none, or a rule
-- values the item without it. It is the one the bag plan reads
-- (Valuation.routes), so that a price the plan asks about can be accepted even
-- where the player's choices, as for stale prices, value the item otherwise.
function Tracker:priceDoubt(link)
  local rule = self:itemRule(ns.ItemLinks.itemID(link))
  if rule and rule.kind ~= ns.ItemRules.REALISED then
    return nil
  end
  local context = self:valuationContext()
  context.rules = nil
  local routes = ns.Valuation.routes(link, context)
  local auction = routes and routes.auction
  if auction and auction.doubt then
    return auction.doubt, auction.copper
  end
  return nil
end

-- The player accepts `copper` a unit, an AH value before a percent rule's share
-- is taken of it (PriceDoubt.price), as a true price of the item with this
-- ID, for every character: it counts as an earlier value of it from now on,
-- and the sessions that held it in doubt, stopped or not, no longer do: one
-- that hasn't stopped values its items again at its next refresh.
function Tracker:acceptPrice(itemID, copper)
  self.saved.acceptedPrices = self.saved.acceptedPrices or {}
  self.saved.acceptedPrices[itemID] = math.max(copper, self.saved.acceptedPrices[itemID] or 0)
  for _, stored in ipairs(self.saved.history) do
    if stored.doubtful or stored.stopValues then
      ns.PriceDoubt.accept(stored, itemID, copper)
      ns.PriceDoubt.mark(stored)
      sessionEdited(self, stored)
    end
  end
  ns.LootIndex.revalued(lootIndex(self), itemID)
  self:refresh()
end

-- What the bag plan values its items in (Core/BagPlan.lua): the valuation
-- context, net of a faction auction house's cut when the player never chose
-- one, since the plan compares what each way really brings.
function Tracker:planContext()
  local context = self:valuationContext()
  context.ahCut = self:planCut()
  return context
end

-- What valuing a consumable used reads: the valuation context, priced at
-- the buying price unless the player chose the selling price (see
-- Tracker:consumableValue).
function Tracker:consumedContext()
  local context = self:valuationContext()
  context.buyingPrice = self:consumableValue() == ns.Valuation.BUYING_PRICE or nil
  return context
end

-- One item's value as a session would give it now, whether or not a
-- session is running: the item value in whole copper, how it was priced,
-- and its detail, { source, ageDays, rule } (see Valuation.itemValue).
-- link: an item link. bound: true when this very item is bound to the
-- player, as a bind-on-equip item in the bags once equipped: it can't be
-- sold on the AH, so it is valued as soulbound. valueOnly: true when only
-- the value is wanted, as for net worth; the item's sales are then looked
-- up only when the slow-seller rule needs them for the value.
local function itemValueContext(tracker, bound, valueOnly)
  local context = tracker:valuationContext()
  context.bound = bound or nil
  if valueOnly and not context.slowSellersBelow then
    context.saleRates = nil
  end
  return context
end

function Tracker:itemValue(link, bound, valueOnly)
  return ns.Valuation.itemValue(link, itemValueContext(self, bound, valueOnly))
end

-- The item value per unit of the item with this link, as itemValue gives
-- it with the same arguments, and whether it can be known now
-- (Valuation.knownNow): not while the client has not loaded the item, or
-- a disenchant material it reads. For the valuable-drop alert, which
-- waits for a drop's value to be known, and net worth, which waits to
-- keep a day's snapshot. Then how it was priced, and why its price should be
-- checked, if it should (Core/PriceDoubt.lua).
function Tracker:itemValueKnown(link, bound, valueOnly)
  local context = itemValueContext(self, bound, valueOnly)
  local copper, pricing, detail = ns.Valuation.itemValue(link, context)
  return copper, ns.Valuation.knownNow(link, context, pricing, detail), pricing, detail.doubt
end

-- What a unit of an item held counts for in net worth, and why its price should
-- be checked, if it should: it then counts at its vendor value, 0 without one,
-- as nothing says what it would sell for. Nil while its value can't be known.
function Tracker:heldValue(link, bound)
  local copper, known, _, doubt = self:itemValueKnown(link, bound, true)
  if not known then
    return nil
  elseif doubt then
    return self.ports.itemFacts.lookup(link).vendorValue or 0, doubt
  end
  return copper
end

-- The item value per unit of the item with this link as it would be with
-- no item rule: what a realised rule's percent is taken of (see
-- ItemRules.realisedPercent), so that a rule never measures itself. An AH
-- value stays one here though a merchant pays more, as the rule takes it.
function Tracker:baseItemValue(link)
  local context = self:valuationContext()
  context.rules, context.belowVendor = nil, true
  return ns.Valuation.itemValue(link, context)
end

-- The item rule of the item with this item ID, { kind, copper, percent },
-- or nil when it has none (see Core/ItemRules.lua). A copy.
function Tracker:itemRule(itemID)
  local rule = self.saved.itemRules and self.saved.itemRules[itemID]
  return rule and ns.ItemRules.normalize(rule)
end

-- Every item rule, as { itemID, kind, copper, percent }, by item ID.
-- Copies.
function Tracker:itemRules()
  local list = {}
  for itemID, rule in pairs(self.saved.itemRules or {}) do
    table.insert(list, { itemID = itemID, kind = rule.kind, copper = rule.copper, percent = rule.percent })
  end
  table.sort(list, function(a, b)
    return a.itemID < b.itemID
  end)
  return list
end

-- Gives the item with this item ID an item rule, kept in saved state
-- (account-wide), or removes its rule when `rule` is nil, and re-values
-- the current session at once. Stopped sessions keep their values. True,
-- or nil and a reason.
function Tracker:setItemRule(itemID, rule)
  if not ns.ItemRules.isItemID(itemID) then
    return nil, "An item ID is a whole number above 0."
  end
  local kept, reason
  if rule ~= nil then
    kept, reason = ns.ItemRules.normalize(rule)
    if not kept then
      return nil, reason
    end
  end
  self.saved.itemRules = self.saved.itemRules or {}
  self.saved.itemRules[itemID] = kept
  self:refresh()
  return true
end

-- The AH cut: the whole percent the auction house keeps of a sale, which
-- AH values are taken net of. A new save starts with one (Kezan.lua); 0 in
-- one made before that whose player never chose.
function Tracker:ahCut()
  return self.saved.ahCut or 0
end

-- The cut Kezan's advice on what to do with an item takes: the player's, 0
-- included, or the faction auction houses' until they choose one.
function Tracker:planCut()
  return self.saved.ahCut or ns.Valuation.DEFAULT_PLAN_CUT
end

-- Keeps the AH cut in saved state (account-wide) and re-values the current
-- session at once. percent: a whole number from 0 to 99, such as 5 for the
-- faction auction houses or 15 for Blackwater. True, or nil and a reason.
function Tracker:setAhCut(percent)
  if type(percent) ~= "number" or percent ~= math.floor(percent) or percent < 0 or percent >= 100 then
    return nil, "The AH cut is a whole percent from 0 to 99."
  end
  self.saved.ahCut = percent
  self:refresh()
  return true
end

-- Whether to tell the player, now that they stopped the session with this
-- detail, that AH values count before the auction house's cut: once ever,
-- to a player who never chose a cut, not even 0, after a session with an
-- item valued at its AH value. Asking counts as telling.
function Tracker:ahCutHintDue(detail)
  if self.saved.ahCut ~= nil or self.saved.ahCutHintSaid then
    return false
  end
  for _, item in ipairs(detail.items) do
    if (item.pricing == "ah" or item.pricing == "stale") and item.value > 0 then
      self.saved.ahCutHintSaid = true
      return true
    end
  end
  return false
end

-- The stale price policy: "use" (the default) uses a stale AH value;
-- "vendor" gives it up for the vendor value when the item has one.
function Tracker:stalePrices()
  return self.saved.stalePrices or ns.Valuation.USE_STALE
end

-- Keeps the stale price policy in saved state (account-wide) and
-- re-values the current session at once. True, or nil and a reason.
function Tracker:setStalePrices(policy)
  if policy ~= ns.Valuation.USE_STALE and policy ~= ns.Valuation.VENDOR_FOR_STALE then
    return nil, "Stale prices are either used or give way to the vendor value."
  end
  self.saved.stalePrices = policy
  self:refresh()
  return true
end

-- The gear value policy, for tradable uncommon and rare armor and weapons:
-- "ah" (the default) values them as any other item; "disenchant" at their
-- disenchant value; "best" at the higher of the two (see
-- Core/Disenchant.lua); "vendor" at their vendor value.
function Tracker:gearValue()
  return self.saved.gearValue or ns.Valuation.GEAR_AH
end

local GEAR_VALUES = {
  [ns.Valuation.GEAR_AH] = true,
  [ns.Valuation.GEAR_DISENCHANT] = true,
  [ns.Valuation.GEAR_BEST] = true,
  [ns.Valuation.GEAR_VENDOR] = true,
}

-- Keeps the gear value policy in saved state (account-wide) and re-values
-- the current session at once. True, or nil and a reason.
function Tracker:setGearValue(policy)
  if not GEAR_VALUES[policy] then
    return nil, "Gear is valued at its AH value, its disenchant value, the higher of the two or its vendor value."
  end
  self.saved.gearValue = policy
  self:refresh()
  return true
end

-- The slow-seller rule (see Core/SaleRate.lua): whether it is on, off
-- until the player turns it on, and its threshold, a whole percent: a
-- tradable item whose known sale rate is below it takes its vendor value.
function Tracker:slowSellers()
  return self.saved.slowSellers == true, self.saved.slowSellerThreshold or ns.SaleRate.DEFAULT_THRESHOLD
end

-- Turns the slow-seller rule on or off and, when `threshold` is given,
-- sets its threshold, a whole percent from 1 to 99; both kept in saved
-- state (account-wide). Re-values the current session at once. True, or
-- nil and a reason.
function Tracker:setSlowSellers(on, threshold)
  if threshold ~= nil and not ns.SaleRate.isThreshold(threshold) then
    return nil, "The slow-seller threshold is a whole percent from 1 to 99."
  end
  self.saved.slowSellers = on and true or nil
  self.saved.slowSellerThreshold = threshold or self.saved.slowSellerThreshold
  self:refresh()
  return true
end

-- How consumables used are valued (#49): "buying" (the default), at their
-- buying price, what replacing them would cost, with no AH cut taken off;
-- or "selling", at their item value, as looted items are (see
-- Valuation.itemValue, buyingPrice).
function Tracker:consumableValue()
  return self.saved.consumableValue or ns.Valuation.BUYING_PRICE
end

-- Keeps how consumables used are valued in saved state (account-wide) and
-- re-values the current session at once. Stopped sessions keep their
-- values. True, or nil and a reason.
function Tracker:setConsumableValue(policy)
  if policy ~= ns.Valuation.BUYING_PRICE and policy ~= ns.Valuation.SELLING_PRICE then
    return nil, "Consumables used are valued at their buying price or their selling price."
  end
  self.saved.consumableValue = policy
  self:refresh()
  return true
end

-- How many of the item with this item ID the current session (running or
-- paused) has looted, every link of it added up: by item ID, so that a
-- link from a bag or a chat line finds the item whatever its other
-- fields. 0 with no current session.
function Tracker:lootedQuantity(itemID)
  local session = self:currentSession()
  if not session then
    return 0
  end
  return ns.Items.quantity(session.items, itemID)
end

-- Every session of `character` ("Name-Realm") that looted the item with
-- this item ID, its stopped sessions, its current one and the one it set
-- aside, oldest first:
-- { id, quantity } each, quantity being how many it looted. For
-- tying the character's AH postings, and what else leaves its bags, to the
-- sessions that looted them (Core/Sales.lua, Core/Outcomes.lua). after,
-- optional: only those with an id above it, started later.
function Tracker:sessionsThatLooted(character, itemID, after)
  local list = {}
  after = after or -math.huge
  local known = lootIndex(self).byItem[itemID]
  for index = 1, known and known.count or 0 do
    local stored, quantity = known.sessions[index], known.quantities[index]
    local id = ns.StoredSession.id(stored)
    if stored.character == character and quantity > 0 and id > after then
      table.insert(list, { id = id, quantity = quantity })
    end
  end
  for _, sessions in ipairs({ self.saved.currentSessions, self.saved.setAside or {} }) do
    local session = sessions[character]
    local isWanted = session and ns.StoredSession.id(session) > after
    local quantity = isWanted and ns.Items.quantity(session.items, itemID) or 0
    if quantity > 0 then
      table.insert(list, { id = ns.StoredSession.id(session), quantity = quantity })
    end
  end
  table.sort(list, function(a, b)
    return a.id < b.id
  end)
  return list
end

-- The current session if it is counting loot, else nil.
function Tracker:runningSession()
  local session = self:currentSession()
  if session and session.state == RUNNING then
    return session
  end
  return nil
end

-- How far the clock may stray from the steady one, in seconds, before it was
-- changed rather than read a moment apart.
local CLOCK_SLACK = 5

-- The time now, by the clock port. Everything that needs it in a session asks
-- here, so that a clock changed while the session runs neither empties nor
-- stretches its active time: where the clock moved by other than the time
-- that passed, the run's start moves with it. Without a steady clock to tell,
-- only one that went back is seen, and the run goes on from its last read.
function Tracker:now()
  local clock = self.ports.clock
  local now, steady = clock.now(), clock.steady and clock.steady()
  local last = self.lastRead
  self.lastRead = { now = now, steady = steady }
  local session = last and self:runningSession()
  if session then
    local moved = now - last.now
    if steady and last.steady then
      moved = moved - (steady - last.steady)
      moved = math.abs(moved) > CLOCK_SLACK and math.floor(moved + 0.5) or 0
    else
      moved = math.min(0, moved)
    end
    if moved ~= 0 then
      local startedAt = session.runStartedAt
      session.runStartedAt = startedAt + moved
      ns.Currency.runMoved(session, startedAt)
    end
  end
  return now
end

-- Active time is the seconds accumulated before the current run plus the
-- time since the current run started, never less than none.
local function activeTime(session, now)
  local seconds = session.accumulatedSeconds
  if session.state == RUNNING then
    seconds = seconds + math.max(0, now - session.runStartedAt)
  end
  return seconds
end

-- What frameFigures reads when there is no current session, so that every
-- figure is 0. Never stored, and never changed.
local NO_SESSION_RECORD = {
  state = NO_SESSION,
  accumulatedSeconds = 0,
  rawGold = 0,
  unreadableLines = 0,
}

-- The money categories a session counts as spending (Core/Ledger.lua):
-- vendor purchases, repairs and flights.
local isSpendingCategory = { merchant = true, repair = true, flight = true }

-- The sum of a session's spending over every category.
local function spentOf(session)
  local spent = 0
  for _, copper in pairs(session.spending or {}) do
    spent = spent + copper
  end
  return spent
end

-- The figures of a session at `now`. Each of them is also kept in the
-- history at stop (see Core/StoredSession.lua), except `state`. The total
-- is raw gold, looted item value and the value of Reals. GPH is gross;
-- net GPH takes off spending and consumables used. The kill figures come
-- from Core/Kills.lua, the Reals figures from Core/Currency.lua.
local function figuresOf(session, now)
  local seconds = activeTime(session, now)
  local lootedItemValue = ns.Items.value(session.items)
  local total = session.rawGold + lootedItemValue + ns.Currency.value(session)
  local spent = spentOf(session)
  local consumedValue = ns.Items.value(session.consumed)
  local net = total - spent - consumedValue
  local topDropValue = ns.Items.topDrop(session.items)
  local figures = ns.Kills.addFigures({
    state = session.state,
    activeTime = seconds,
    rawGold = session.rawGold,
    lootedItemValue = lootedItemValue,
    total = total,
    gph = ns.Money.perHour(total, seconds),
    unreadableLines = session.unreadableLines,
    spent = spent,
    consumedValue = consumedValue,
    net = net,
    netGph = ns.Money.perHour(net, seconds),
    topDropValue = topDropValue,
    gphWithoutTop = ns.Money.perHour(total - topDropValue, seconds),
  }, session, seconds)
  return ns.Currency.addFigures(figures, session, seconds)
end

-- Re-values a session's looted items in `context`, its consumables used
-- in `consumedContext` and its Reals at `realValue` (nil when unknown). An
-- item whose value can't be known now keeps the value it had
-- (Items.refreshLoaded): one valued before a login whose facts the client
-- has not loaded again keeps its value, on the frame and at stop, and one
-- held unpriced takes what value can be had now.
local function refreshSession(session, context, consumedContext, realValue)
  local waiting = ns.Items.refreshLoaded(session.items, context)
    + ns.Items.refreshLoaded(session.consumed, consumedContext)
  ns.Currency.refresh(session, realValue)
  return waiting
end

-- `reason`, why a command needs a current session, and where the one set
-- aside is when there is one, so that it is never forgotten.
local function withAside(tracker, reason)
  local aside = tracker:sessionAside()
  if not aside then
    return reason
  end
  return ("%s Your %s is set aside: /kz back returns to it."):format(reason, ns.SetAside.name(aside))
end

-- An id for a session the character starts now (StoredSession.id): the
-- time, or the number after the last one given, whichever is higher. The
-- last is kept in KezanDB.sessionIds[character], an optional table, since
-- a session that is discarded or deleted leaves shares of its loot that
-- name it (Core/Sales.lua, Core/Outcomes.lua). A session started without
-- it, before ids were kept or by a version that doesn't, counts too.
local function newSessionId(tracker, now)
  local character = tracker.character
  local ids = tracker.saved.sessionIds or {}
  local last = ids[character] or 0
  for _, stored in ipairs(tracker.saved.history) do
    if stored.character == character then
      last = math.max(last, ns.StoredSession.id(stored) or 0)
    end
  end
  local aside = tracker:sessionAside()
  if aside then
    last = math.max(last, ns.StoredSession.id(aside))
  end
  ids[character] = math.max(now, last + 1)
  tracker.saved.sessionIds = ids
  return ids[character]
end

-- Commands return a true value on success, or nil and a reason the slash
-- command can print.
--
-- zone: the name of the zone the session starts in, kept for the history;
-- nil when the in-game layer could not tell. kind: "raid" to start a raid
-- night (see Core/Raid.lua), in the raid instance `instance` (nil when
-- unknown), or nil for an ordinary session.
function Tracker:start(zone, kind, instance)
  local current = self:currentSession()
  if current then
    local aside = self:sessionAside()
    return nil, ns.SetAside.startRefusal(current, aside == nil or ns.SetAside.isWaiting(aside))
  end
  local now = self:now()
  self:setCurrentSession({
    state = RUNNING,
    id = newSessionId(self, now),
    startZone = zone,
    startedAt = now,
    runStartedAt = now,
    accumulatedSeconds = 0,
    rawGold = 0,
    unreadableLines = 0,
    deaths = 0,
    items = {},
    spending = {},
    consumed = {},
    sources = {},
  })
  ns.Timeline.ensure(self:currentSession())
  ns.SessionTime.ensure(self:currentSession())
  ns.SessionChart.ensure(self:currentSession())
  if kind == ns.Raid.RAID then
    ns.Raid.mark(self:currentSession(), instance)
  end
  self:readCurrencies()
  self:runPlaceSeen("started")
  return true
end

-- Pausing adds the current run to the accumulated seconds. The Reals
-- gained since the last read count first: the next run reads a new
-- baseline.
function Tracker:pause()
  local session = self:currentSession()
  if not session then
    return nil, withAside(self, "There is no session to pause.")
  elseif session.state == PAUSED then
    return nil, "The session is already paused."
  end
  self:readCurrencies()
  local now = self:now()
  session.accumulatedSeconds = activeTime(session, now)
  session.state = PAUSED
  ns.Uncounted.paused(session, now)
  self.uncounted = ns.Uncounted.none()
  ns.Runs.paused(session)
  return true
end

function Tracker:resume()
  local session = self:currentSession()
  if not session then
    return nil, withAside(self, "There is no session to resume.")
  elseif session.state == RUNNING then
    return nil, "The session is already running."
  end
  session.runStartedAt = self:now()
  session.state = RUNNING
  session.autoPaused, session.autoPausedAt = nil, nil
  ns.Uncounted.resumed(session)
  if self.placeKnown and not self.dungeon and not self.leftDungeon then
    -- A dungeon's session resumed outside, as after a login there, is one
    -- like any other from then on.
    session.dungeonID = nil
  end
  self.pausedIn = nil
  self:readCurrencies()
  self:runPlaceSeen("resumed")
  return true
end

-- How long, in seconds, a session that wasn't kept is held for money whose
-- category comes late. The in-game layer waits a second for it.
local LATE_MONEY = 10

-- Keeps `session`, stopped at `now`, in the history, its item values
-- frozen as they are now, and returns its detail. One with nothing in it
-- (StoredSession.isWorthKeeping) isn't kept, and its detail says so:
-- `notKept`, true. The money of a quest or a trade may still come for it,
-- which keeps it after all (keepAfterAll).
local function keepInHistory(tracker, session, now)
  ns.Runs.close(session, activeTime(session, now), now, "stopped")
  refreshSession(session, tracker:valuationContext(), tracker:consumedContext(), tracker:realValue())
  -- With the clock set back, it can't have stopped before it started.
  local stored = ns.StoredSession.new(session, figuresOf(session, now), tracker.character,
    math.max(now, session.startedAt))
  local detail = ns.StoredSession.detail(stored)
  if ns.StoredSession.isWorthKeeping(stored) then
    table.insert(tracker.saved.history, stored)
  else
    detail.notKept = true
    local waiting = {}
    for _, each in ipairs(tracker.notKept) do
      if math.abs(now - each.stored.stoppedAt) <= LATE_MONEY then
        table.insert(waiting, each)
      end
    end
    table.insert(waiting, { stored = stored, position = #tracker.saved.history + 1 })
    tracker.notKept = waiting
  end
  detail.state = session.state
  return detail
end

-- Ends the session and keeps it in the history (see Core/StoredSession.lua),
-- its item values frozen as they are now. Returns its session detail (see
-- Tracker:sessionDetail), with `state` as it was at stop ("running" or
-- "paused"), and `notKept`, true, when it held nothing worth keeping. `id`,
-- optional: the session to stop, nothing if it is no longer the current one.
function Tracker:stop(id)
  local session, changed = self:currentSession(), notCurrent(self, id, "nothing was stopped")
  if changed then
    return nil, changed
  elseif not session then
    return nil, withAside(self, "There is no session to stop.")
  end
  local now = self:now()
  ns.Raid.endOpenPull(session, now)
  self:readCurrencies()
  local detail = keepInHistory(self, session, now)
  self:setCurrentSession(nil)
  return detail
end

-- A session set aside (#82; see Core/SetAside.lua and ADR 0011).

-- Puts the current session in the empty slot, for the player or, with
-- `by`, for a raid or a dungeon (SetAside.RAID, DUNGEON). It is paused, so
-- the Reals and the active time up to now are its own, and nothing after.
-- What the tracker waits for is dropped: loot still to come is not this
-- session's any more. A window opened from old stock stays one, as its
-- contents are the next session's loot no more than they were this one's.
-- A dungeon's session left for a while keeps its runs open, as the player
-- may go back into the same copy; any other's end here.
function Tracker:putAside(by)
  local session = self:currentSession()
  local from = session.state
  if from == RUNNING then
    self:pause()
  end
  local now = self:now()
  session.aside = { from = from, at = now, by = by }
  ns.Raid.endOpenPull(session, now)
  if not ns.SetAside.isWaiting(session) then
    ns.Runs.close(session, activeTime(session, now), now, "left")
  end
  ns.Runs.setAside(session)
  ns.Currency.endRun(session)
  self.pendingLoot, self.crateWindow = {}, nil
  self:setSessionAside(session)
  self:setCurrentSession(nil)
end

-- Brings the session set aside back as the current one, in the state it
-- was in, and puts the current one, if any, in its place for `by`.
function Tracker:swapAside(by)
  local session = self:sessionAside()
  self:setSessionAside(nil)
  if self:currentSession() then
    self:putAside(by)
  end
  local from = session.aside.from
  session.aside = nil
  self:setCurrentSession(session)
  if from == RUNNING then
    -- Going back into its dungeon, where the player isn't seen yet.
    local dungeonID = session.dungeonID
    self:resume()
    session.dungeonID = dungeonID
  end
end

-- Stops the session set aside, as when a dungeon's is over, and keeps it in
-- the history. Returns its detail.
function Tracker:stopAside()
  local session = self:sessionAside()
  self:setSessionAside(nil)
  session.aside = nil
  return keepInHistory(self, session, self:now())
end

-- The player sets the current session aside. True, then the detail of a
-- dungeon's session that waited there, stopped to make room, or nil; or nil
-- and a reason. `id`, optional, as Tracker:stop's.
function Tracker:aside(id)
  local session, aside = self:currentSession(), self:sessionAside()
  local changed = notCurrent(self, id, "nothing was set aside")
  if changed then
    return nil, changed
  elseif not session then
    return nil, withAside(self, "There is no session to set aside.")
  end
  local stopped
  if aside and ns.SetAside.isWaiting(aside) then
    stopped = self:stopAside()
  elseif aside then
    return nil, ("Only one session can be set aside, and your %s is. /kz back stops this one and returns to it.")
      :format(ns.SetAside.otherName(aside, session))
  end
  session.dungeonID = nil
  self:putAside()
  return true, stopped
end

-- The player goes back to the session set aside: the current one, if any,
-- stops and is kept in the history. True, then the detail of the one
-- stopped, or nil; or nil and a reason. `asked`, optional: the ids of the
-- two sessions as they were when the player was asked, { current, aside },
-- current nil for none; nothing is done if either has changed.
function Tracker:back(asked)
  local aside = self:sessionAside()
  if asked and (asked.current ~= self:currentId() or asked.aside ~= self:asideId()) then
    return nil, "Your sessions have changed since, so nothing was stopped."
  elseif not aside then
    return nil, "No session is set aside. /kz aside sets the current one aside."
  end
  local stopped = self:currentSession() and self:stop() or nil
  aside.dungeonID = nil
  self:swapAside()
  return true, stopped
end

-- What is shown of the session set aside: its figures (as frameFigures),
-- with `state` the one it goes back to, and its id, startZone, kind,
-- instance and startedAt; isWaiting when it is a dungeon's that waits for the next
-- run, and returnsOnLeaving when it comes back by itself once the player
-- leaves the dungeon they are in. Nil when none is.
function Tracker:asideFigures()
  local session = self:sessionAside()
  if not session then
    return nil
  end
  local figures = figuresOf(session, self:now())
  figures.state = session.aside.from
  figures.id, figures.startZone = ns.StoredSession.id(session), session.startZone
  figures.startedAt = session.startedAt
  figures.kind, figures.instance = session.kind, session.instance
  figures.isWaiting = ns.SetAside.isWaiting(session)
  figures.returnsOnLeaving = self.dungeon ~= nil and ns.SetAside.returnsOnLeaving(self)
  return ns.Money.withoutEarlyRates(figures)
end

-- Every character's session set aside as if it had stopped when it was set
-- aside, for a goal's rate and plan (Core/Goals.lua): the fields of a stored
-- session those read, and no more. Nil when none is set aside.
function Tracker:setAsideAsStored()
  if not self.saved.setAside then
    return nil
  end
  local list = {}
  for character, session in pairs(self.saved.setAside) do
    local figures = figuresOf(session, session.aside.at)
    table.insert(list, {
      character = character, startZone = session.startZone, kind = session.kind, stoppedAt = session.aside.at,
      activeTime = figures.activeTime, net = figures.net, spent = figures.spent, consumedValue = figures.consumedValue,
      doubtful = ns.PriceDoubt.isInDoubt(session) or nil,
    })
  end
  return list
end

-- Whether entering a five-player dungeon sets the current session aside for
-- one of the dungeon's own, off until the player turns it on
-- (account-wide).
function Tracker:dungeonAside()
  return self.saved.dungeonAside == true
end

function Tracker:setDungeonAside(on)
  self.saved.dungeonAside = on and true or nil
end

-- A notice that the player is outside every dungeon, a moment after the
-- loading screen or on coming back to life there. isGhost: whether they are
-- a ghost on the way back to their body, which leaves nothing: they may
-- run back in. Nor does going straight on into a raid. Returns what it did
-- (SetAside.dungeonLeft).
function Tracker:outsideDungeon(isGhost)
  if not self.leftDungeon or self.dungeon or self.inRaid or isGhost then
    return nil
  end
  self.leftDungeon = nil
  return ns.SetAside.dungeonLeft(self)
end

-- Stops a dungeon's session that has waited an hour for the player to go
-- back in (SetAside.isOver), and returns its detail; nil when there is none.
function Tracker:finishDungeonSession()
  local aside = self:sessionAside()
  if aside and ns.SetAside.isOver(aside, self:now()) then
    return self:stopAside()
  end
  return nil
end

-- Ends the current session without keeping it in the history: its loot,
-- spending and consumables used are gone. Item rules and the ledger are
-- not the session's and are left as they are. True, or nil and a reason
-- when there is no session. `id`, optional, as Tracker:stop's.
function Tracker:discard(id)
  local changed = notCurrent(self, id, "nothing was discarded")
  if changed then
    return nil, changed
  elseif not self:currentSession() then
    return nil, withAside(self, "There is no session to discard.")
  end
  self:setCurrentSession(nil)
  return true
end

-- Gives the current session a note (see Core/SessionNote.lua), or clears
-- it when `text` leaves no note, such as "" or nil. The note goes with the
-- session into the history at stop. True and the note as kept (nil when
-- cleared), or nil and a reason when there is no session. With `id` the
-- note is that session's, wherever it is by now, as when it was set aside
-- or stopped while the player typed.
function Tracker:setNote(text, id)
  local session = self:currentSession()
  if id ~= nil then
    session = sessionWithId(self, id)
    if not session then
      return nil, "That session is gone, so your note wasn't kept."
    end
  elseif not session then
    return nil, withAside(self, "There is no session to give a note.")
  end
  session.note = ns.SessionNote.normalize(text)
  return true, session.note
end

-- The current session's detail (see StoredSession.currentDetail): shaped
-- as a stopped session's, from its figures now, so that one view shows
-- both, or nil and a reason when there is no session. Read after refresh,
-- so that item values are current.
function Tracker:currentDetail()
  local session = self:currentSession()
  if not session then
    return nil, "There is no session."
  end
  return ns.StoredSession.currentDetail(session, figuresOf(session, self:now()), self.character)
end

-- The newest stored session in `history` that `matches`, and its position
-- there, or nil when none does.
local function newestStored(history, matches)
  for index = #history, 1, -1 do
    if matches(history[index]) then
      return history[index], index
    end
  end
  return nil
end

-- The stored session with this key, and its position in the history, or
-- nil when no session has it.
local function findStored(history, key)
  return newestStored(history, function(stored)
    return ns.StoredSession.key(stored) == key
  end)
end

-- The session detail of this character's most recently stopped session,
-- or nil and a reason when there is none.
function Tracker:latestDetail()
  local stored = newestStored(self.saved.history, function(candidate)
    return candidate.character == self.character
  end)
  if not stored then
    return nil, "No session has been stopped on this character yet."
  end
  return ns.StoredSession.detail(stored)
end

-- The session detail of the stopped session with this key (a history
-- row's `key`): its key, character, startZone (nil when unknown),
-- startedAt and stoppedAt; activeTime, rawGold, lootedItemValue, total,
-- gph and unreadableLines; spent, consumedValue, net, netGph,
-- topDropValue and gphWithoutTop; `items`, every item as { link,
-- quantity, itemValue, value, pricing, source, ageDays, rule, slowSeller,
-- saleRate, soldPerDay }, most
-- valuable first, equal values ordered by link; `consumed`, the
-- consumables used, listed the same way, each with `fromPurchase`: the
-- units bought during the session, valued at 0 (nil when none); and
-- `spending`, { category,
-- copper } per category spent in, most first; and `note` and
-- `repricedAt`, nil when it has none (see Core/StoredSession.lua); and,
-- when it has Reals, its Reals figures and `realsByBoss` (see
-- Currency.addToDetail). Nil and a reason when no session has that key.
function Tracker:sessionDetail(key)
  local stored = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  return ns.StoredSession.detail(stored)
end

-- Removes the stopped session with this key (a history row's `key`) from
-- the history in saved state. The current session and every other stopped
-- session are left as they are, keys included. True, or nil and a reason
-- when no session has that key, as when it was already deleted.
function Tracker:deleteSession(key)
  local stored, index = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  sessionsLeaving(self, { [stored] = true })
  table.remove(self.saved.history, index)
  return true
end

-- Removes the stopped sessions with these keys, a list, from the history at
-- once, as Tracker:deleteSession does one. How many it removed: a key no
-- session has counts for nothing.
function Tracker:deleteSessions(keys)
  local isNamed = {}
  for _, key in ipairs(keys) do
    isNamed[key] = true
  end
  local history = self.saved.history
  local count, kept, gone = #history, 0, {}
  for _, stored in ipairs(history) do
    gone[stored] = isNamed[ns.StoredSession.key(stored)]
  end
  sessionsLeaving(self, gone)
  for index = 1, count do
    local stored = history[index]
    if not gone[stored] then
      kept = kept + 1
      history[kept] = stored
    end
  end
  for index = kept + 1, count do
    history[index] = nil
  end
  return count - kept
end

-- Gives the stopped session with this key a note, or clears it, as
-- Tracker:setNote. Its key stays the same. True and the note as kept, or
-- nil and a reason when no session has that key.
function Tracker:setStoredNote(key, text)
  local stored = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  stored.note = ns.SessionNote.normalize(text)
  return true, stored.note
end

-- Corrects the start zone of the current session or, with `key`, of the
-- stopped session with that key, as when it began on the way to the farm.
-- The history, the zones and the usuals follow, as all of them go by that
-- one name; its key and everything counted stay the same. `zone`: a name as
-- typed. One Kezan knows, from another session or as `here`, the zone the
-- player is in, is taken in any capitals. True, the name as kept and whether
-- it was known; or nil and a reason. A raid night goes by its raid, so it
-- has no zone to correct.
function Tracker:setZone(zone, key, here)
  local session = self:currentSession()
  if key ~= nil then
    session = findStored(self.saved.history, key)
    if not session then
      return nil, "That session is not in the history."
    end
  elseif not session then
    return nil, withAside(self, "There is no session to give a zone.")
  end
  if ns.Raid.isRaidNight(session) then
    return nil, "A raid night goes by its raid, not by a zone."
  end
  local typed = ns.SessionNote.normalize(zone)
  if not typed then
    return nil, "Give the zone's name after /kz zone."
  end
  local known
  local function look(name)
    local isIt = type(name) == "string" and ns.Letters.lower(name) == ns.Letters.lower(typed)
    if isIt and (name == typed or not known) then
      known = name
    end
  end
  for _, sessions in ipairs({ self.saved.history, self.saved.currentSessions, self.saved.setAside or {} }) do
    for _, other in pairs(sessions) do
      if other ~= session then
        look(other.startZone)
      end
    end
  end
  look(here)
  session.startZone = known or typed
  sessionEdited(self, session)
  return true, session.startZone, known ~= nil
end

-- Re-prices the stopped session with this key at today's item values (see
-- Core/Repricing.lua): its looted items and consumables used take the
-- values the current session's would, and it keeps the time as
-- `repricedAt`. Raw gold, spending and quantities don't change, nor does
-- its key. Its new session detail and how many items kept their values,
-- or stayed unpriced, because they have not loaded (Items.refreshLoaded),
-- or nil and a reason when no session has that key.
function Tracker:reprice(key)
  local stored = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  -- What the history says an item was worth is what it said before: one version
  -- of an item just re-priced is no earlier value of the next.
  local loot, before = lootIndex(self), {}
  for link in pairs(stored.items or {}) do
    local itemID = ns.HistoryIndex.itemID(link)
    if itemID and not before[itemID] then
      before[itemID] = self:earlierValues(itemID)
      ns.LootIndex.revalued(loot, itemID)
    end
  end
  local function earlierValues(itemID)
    return before[itemID] or self:earlierValues(itemID)
  end
  local context, consumedContext = self:valuationContext(), self:consumedContext()
  context.earlierValues, consumedContext.earlierValues = earlierValues, earlierValues
  local stillLoading = ns.Repricing.reprice(stored, context, self:now(), consumedContext, self:realValue())
  sessionEdited(self, stored)
  return ns.StoredSession.detail(stored), stillLoading
end

-- Every stopped session of every character, newest first by stop: the
-- reverse of the order the history keeps them in. Each row is a history
-- row (see Core/StoredSession.lua). The current session is not in it.
function Tracker:history()
  local rows = {}
  local history = self.saved.history
  for index = #history, 1, -1 do
    table.insert(rows, ns.StoredSession.historyRow(history[index]))
  end
  return rows
end

-- The item the stopped session with this key earned most by, its link; nil
-- when it has none, or no session has that key.
function Tracker:topItem(key)
  local stored = findStored(self.saved.history, key)
  return stored and ns.StoredSession.topItem(stored)
end

-- A notice that the game is unloading, just before the client writes the
-- saved variables. The current session records the time as its last save,
-- and counts the Reals gained since the last read: the next run reads a
-- new baseline.
function Tracker:gameUnloading()
  self:readCurrencies(true)
  local session = self:currentSession()
  -- Before the game has loaded, a session running from before still ends
  -- its run at the last save from then: this unload, as when the client
  -- closes in the loading screen, is no end of it.
  if session and not self.awaitingLoad then
    session.lastSavedAt = self:now()
  end
  ns.DungeonHour.unloading(self.saved, self.character, self:now())
end

-- A notice that the game loaded. kind: "reload" (a UI reload) or "login"
-- (an initial login). A running session's run ends at its last save: the
-- time since was spent in a loading screen or logged out, so it never
-- counts. After a reload a new run starts now; after a login the session
-- is paused. A paused session is left as it is.
function Tracker:gameLoaded(kind)
  self.awaitingLoad = nil
  local current = self:currentSession()
  -- A dungeon left as a ghost, then a reload: the player may come back to
  -- life outside (Tracker:outsideDungeon). After a login nothing goes on by
  -- itself.
  self.leftDungeon = kind == "reload" and self:runningSession() ~= nil or nil
  local loggedOutAt = current and current.lastSavedAt or self:now()
  if kind ~= "reload" then
    ns.DungeonHour.loggedIn(self.saved, self.character, self:now())
  end
  if current and kind ~= "reload" then
    -- A pull can't outlast a logout; its end was not seen.
    ns.Raid.endOpenPull(current, current.lastSavedAt or self:now())
  end
  local session = self:runningSession()
  if session then
    -- With no last save on record, the end of the run is unknown, so none
    -- of it counts rather than risk counting time logged out.
    local savedAt = session.lastSavedAt or session.runStartedAt
    session.accumulatedSeconds = session.accumulatedSeconds
      + math.max(0, savedAt - session.runStartedAt)
    session.lastSavedAt = nil
    if kind == "reload" then
      session.runStartedAt = self:now()
    else
      session.state = PAUSED
      session.pausedAt = savedAt
    end
  end
  if kind ~= "reload" then
    self.saved.uncountedSaid = nil
  end
  if current and kind ~= "reload" then
    current.uncountedSaid = nil
    ns.Runs.loggedIn(current, activeTime(current, self:now()), loggedOutAt)
  end
  if current then
    -- A session from before the recent rate, or before its quarter hours or
    -- its chart were kept, begins them here, at its active time now that its
    -- last run is added.
    ns.Timeline.ensure(current)
    ns.SessionTime.ensure(current)
    ns.SessionChart.ensure(current)
  end
end

-- Adds coin the player looted at `now` to the running session's raw gold.
local function addCoin(tracker, session, copper, now)
  local seconds = activeTime(session, now)
  session.rawGold = session.rawGold + copper
  ns.Timeline.addCoin(session, seconds, copper)
  ns.SessionTime.addCoin(session, seconds, copper)
  ns.SessionChart.addCoin(session, seconds, copper)
  ns.Kills.creditCoin(session, tracker.pendingLoot, copper, now)
  ns.Runs.addCoin(session, copper, now)
end

-- kind: "coin" (CHAT_MSG_MONEY) or "loot" (CHAT_MSG_LOOT); text: the raw
-- chat text, already checked not to be secret.
--
-- A drop the session counts is reported, so that the in-game layer can
-- alert the player to a valuable one: { link, quantity, value, pricing,
-- valuable, pending, doubt, watch }, value being quantity times the item value
-- it was given now, pricing how it was priced ("unpriced" while the info
-- of an item the session did not hold has not loaded), pending true while
-- its value can't be known yet, so that it may change once the client
-- loads the item (an item the session holds priced already keeps its
-- last value meanwhile), valuable whether the valuable-drop alert is on and the
-- value is at or above its threshold (see Tracker:isValuableDrop), doubt
-- why its price should be checked, if it should (Core/PriceDoubt.lua), and
-- watch, for a watched item, the streak it ended (see
-- Tracker:watchedDrop; nil otherwise). Nothing is reported for coin, or
-- when the line doesn't count. Each counted line also goes in the
-- session's quarter hours (Core/SessionTime.lua).
function Tracker:chatLine(kind, text)
  local session = self:runningSession()
  if session and self.crateWindow then
    ns.Currency.addCrateLoot(self.crateWindow, self:lineValue(kind, text))
  end
  if not session then
    return nil
  end
  local now = self:now()
  local seconds = activeTime(session, now)
  if kind == "coin" then
    local copper, share = self.lines:ownCoinCopper(text)
    -- A window from old stock holds none of the session's loot, but a
    -- share of split coin comes from a groupmate's loot: an item the
    -- player opened is expected never to split its coin (ADR 0004; to be
    -- checked in game, #79).
    if copper and not share then
      -- The coin of such a window can come after it closed, and coin of an
      -- opened item can have been told already (Core/OpenedLoot.lua).
      local isOld = self.openedLoot:isOldStock(nil, now)
      if isOld or self.windowFromOldStock or self.openedLoot:isToldAgain(copper, now) then
        copper = nil
      end
    end
    if copper then
      addCoin(self, session, copper, now)
    end
  elseif kind == "loot" then
    local link, quantity = self.lines:ownDrop(text)
    local isOld = link and self.openedLoot:isOldStock(link, now)
    if link and not isOld and not self.windowFromOldStock then
      session.items = session.items or {}
      local held, pending = ns.Items.add(session.items, link, quantity, self:valuationContext())
      -- The order items were last looted in, for the Session section's
      -- newest first: a count, so that drops in the same second keep
      -- their order. A session started before it was kept has none.
      session.lootCount = (session.lootCount or 0) + 1
      session.lootOrder = session.lootOrder or {}
      session.lootOrder[held] = session.lootCount
      ns.Timeline.addItem(session, seconds, held, quantity)
      ns.SessionTime.addItem(session, seconds, held, quantity)
      ns.SessionChart.addItem(session, seconds, held, quantity)
      ns.Runs.addItem(session, held, quantity, now)
      local credits = ns.Kills.creditDrop(session, self.pendingLoot, link, held, quantity, now)
      for _, credit in ipairs(credits) do
        if credit.kind == "mob" and credit.source == "mobs" then
          -- In the kill's quarter hour, which its chat line may follow.
          ns.SessionTime.addCorpseDrop(session, session.mobs[credit.id], credit.killedAt or seconds, held,
            credit.newDrop, credit.newCorpse)
        end
      end
      local entry = session.items[held]
      local value = quantity * entry.itemValue
      return {
        link = link,
        quantity = quantity,
        value = value,
        pricing = entry.pricing,
        pending = pending or nil,
        valuable = self:isValuableDrop(value),
        doubt = entry.doubt,
        watch = self:watchedDrop(session, link, credits, now),
      }
    end
  end
  return nil
end

-- The valuable-drop alert: whether it is on, on until the player turns it
-- off, and its threshold in copper, 10 gold until set (see
-- Core/ValuableDrop.lua).
function Tracker:valuableDrops()
  return self.saved.valuableDrops ~= false, self.saved.valuableDropThreshold or ns.ValuableDrop.DEFAULT_THRESHOLD
end

-- Turns the valuable-drop alert on or off and, when `threshold` is given,
-- sets its threshold, a whole number of copper from 1 up; both kept in
-- saved state (account-wide). True, or nil and a reason.
function Tracker:setValuableDrops(on, threshold)
  if threshold ~= nil and not ns.ValuableDrop.isThreshold(threshold) then
    return nil, "The alert needs a price of at least 1 copper."
  end
  -- Kept as false while off, so that no value means on.
  if on then
    self.saved.valuableDrops = nil
  else
    self.saved.valuableDrops = false
  end
  self.saved.valuableDropThreshold = threshold or self.saved.valuableDropThreshold
  return true
end

-- Whether a drop worth `value` copper calls for the valuable-drop alert:
-- the alert is on and the value is at or above its threshold.
function Tracker:isValuableDrop(value)
  local on, threshold = self:valuableDrops()
  return on and ns.ValuableDrop.isValuable(value, threshold)
end

-- A loot window read while the session runs (see Core/Kills.lua): counts
-- the kills and gathering nodes among its sources, and keeps their loot
-- pending until the chat lines count it, so that each mob and node is
-- credited what it gave, and its income source. how: nil for a window
-- the player looted, or how a cast opened it (Kills.PICK_POCKET,
-- SKINNING, HERBALISM, MINING, FISHING or GATHERING). sources: { guid,
-- link, coin, quantity } per source of each slot. Each kill also goes in
-- the session's quarter hours (Core/SessionTime.lua) and the streaks of
-- watched items (Core/Watch.lua). With no session running nothing counts:
-- returns "paused" or "none" when the player is to be told so now, which
-- Tracker:uncountedText words (Core/Uncounted.lua).
function Tracker:lootSources(how, sources)
  local session = self:runningSession()
  if not session then
    return ns.Uncounted.windowRead(self.saved, self:currentSession(), self.uncounted, how, sources)
  end
  self.openedLoot:read(sources)
  local now = self:now()
  local seconds = activeTime(session, now)
  local kills = ns.Kills.read(session, self.pendingLoot, how, sources, now, seconds)
  local bossWatches = #kills > 0 and ns.Watch.bossCorpse(session, kills, now) or nil
  for _, npcID in ipairs(kills) do
    ns.SessionTime.addKill(session, session.mobs[npcID], seconds)
    ns.Watch.killed(self.saved.watched, npcID, bossWatches)
    -- The last mob killed, for a watch that has no source yet; not kept
    -- in the history.
    session.lastMobKill = { npcID = npcID, at = now }
  end
end

-- A notice that a loot window opened whose sources the game hid, as
-- inside instances: its loot counts, but no kill can be told from it,
-- nor whether it was a boss's corpse (Watch.bossCorpse). With no session
-- running, returns what Tracker:lootSources does.
function Tracker:hiddenLootWindow()
  local session = self:runningSession()
  if not session then
    return ns.Uncounted.windowRead(self.saved, self:currentSession(), self.uncounted)
  end
  ns.Kills.hiddenWindow(session)
  ns.Watch.bossCorpse(session, {}, self:now())
end

-- What to tell the player whose loot doesn't count now (Core/Uncounted.lua).
function Tracker:uncountedText()
  local session = self:currentSession()
  if session then
    return ns.Uncounted.pausedText(session, self:now())
  end
  return ns.Uncounted.noneText(self:sessionAside())
end

-- Whether the player is told of loot that doesn't count, on until they turn
-- it off (account-wide).
function Tracker:uncountedReminder()
  return self.saved.uncountedReminder ~= false
end

function Tracker:setUncountedReminder(on)
  -- Kept as false while off, so that no value means on.
  if on then
    self.saved.uncountedReminder = nil
  else
    self.saved.uncountedReminder = false
  end
end

-- A notice that a loot window opened from an item (ADR 0004, opened
-- items): a clam, a lockbox or an item being disenchanted. itemID is that
-- item's item ID, or nil when the in-game layer could not tell which item
-- it was; link, optional, its own link, which tells apart two items of
-- one ID, such as two random suffixes (Items.remove).
--
-- If the session holds a unit of the item, that unit leaves the session
-- and the window's contents count. If it holds none, the item was in the
-- bags before the session started, so no line counts until the window
-- closes but a share of split coin, which comes from a groupmate's loot;
-- and a crate the session's Reals paid for counts its contents
-- (Currency.takeCrate). An unknown item removes nothing and its contents
-- count. Only one loot window is open at a time, so a new one replaces
-- the last. A crate's window, counted or not, teaches the crate rate
-- (Currency.learnCrate). What a window from old stock was seen to hold
-- doesn't count either when its line comes just after the window closed
-- (Core/OpenedLoot.lua).
--
-- The window is not saved: a reload or logout closes it.
--
-- Returns true when a unit left the session, which then no longer counts
-- as its loot, so that nothing else is to be said of it
-- (Core/Outcomes.lua).
function Tracker:lootWindowOpened(itemID, link)
  self:lootWindowClosed()
  local session = self:runningSession()
  if session and itemID then
    -- A crate bought just now lowers the net Reals before it is taken.
    self:readCurrencies()
    local removed, held = ns.Items.remove(session.items, itemID, link)
    self.windowFromOldStock = not removed and not ns.Currency.takeCrate(session, itemID)
    self.openedLoot:opened(self.windowFromOldStock)
    if removed then
      ns.Timeline.removeItem(session, held)
      ns.SessionTime.removeItem(session, held)
      ns.SessionChart.removeItem(session, held)
      ns.Kills.removeItem(session, held)
      ns.Runs.removeItem(session, held)
    end
    self.crateWindow = ns.Currency.crateWindow(itemID)
    return removed and true or nil
  end
end

-- A notice that the loot window closed: lines count as usual again, and a
-- crate's window gives the crate rate what it held.
function Tracker:lootWindowClosed()
  self.windowFromOldStock = nil
  self.openedLoot:closed(self:now())
  if self.crateWindow then
    ns.Currency.learnCrate(self.saved, self.crateWindow)
    self.crateWindow = nil
  end
end

-- The session spending goes to: the running one, or a raid night paused
-- on leaving the raid while it may resume (Raid.isAwaitingReturn), so
-- that the repair after the raid is its cost. Else nil.
function Tracker:spendingSession()
  local session = self:currentSession()
  if session and (session.state == RUNNING or ns.Raid.isAwaitingReturn(session, self:now())) then
    return session
  end
  return nil
end

-- Whose money moves now: what the in-game layer keeps of a change whose
-- category it learns only a moment later, for Tracker:spent and
-- Tracker:otherMoney to take then. The session running and the one
-- spending goes to (Tracker:spendingSession), by id, each false for none.
function Tracker:moneyOwner()
  local running, spending = self:runningSession(), self:spendingSession()
  return {
    running = running and ns.StoredSession.id(running) or false,
    spending = spending and ns.StoredSession.id(spending) or false,
  }
end

-- Spending: `copper` (a positive whole number) paid in a money category
-- while the session runs (see Tracker:spendingSession). Only purchases,
-- repairs and flights count (isSpendingCategory); any other category, and
-- spending with no session running, is ignored. The session keeps the
-- total per category. `owner`, optional: whose money it was when it moved
-- (Tracker:moneyOwner). A session stopped since keeps the figures it
-- stopped with. `itemID`, optional: what was bought. The session's largest
-- purchases are kept one by one too, but for those made during a boss pull,
-- whose costs are the pull's (Core/Purchases.lua).
function Tracker:spent(category, copper, owner, itemID)
  local session, isStopped = self:spendingSession(), nil
  if owner then
    session, isStopped = sessionWithId(self, owner.spending)
  end
  if not session or isStopped or not isSpendingCategory[category] then
    return
  end
  if type(copper) ~= "number" or copper <= 0 or copper ~= math.floor(copper) then
    return
  end
  session.spending = session.spending or {}
  session.spending[category] = (session.spending[category] or 0) + copper
  local seconds = activeTime(session, self:now())
  ns.SessionChart.addSpending(session, seconds, copper)
  local inPull = ns.Raid.spent(session, category, copper)
  local run = ns.Runs.spent(session, category, copper)
  if category == "merchant" and not inPull then
    ns.Purchases.add(session, itemID, copper, seconds, run)
  end
end

-- A merchant gave back `copper` for the item with this ID. It comes off the
-- session's spending when the session bought it; else its money was none of
-- the session's costs, and giving it back changes nothing. `owner` as for
-- Tracker:spent.
function Tracker:refunded(itemID, copper, owner)
  local session, isStopped = self:spendingSession(), nil
  if owner then
    session, isStopped = sessionWithId(self, owner.spending)
  end
  local purchase = session and not isStopped and ns.Purchases.refund(session, itemID, copper)
  if purchase then
    ns.SessionChart.takeSpending(session, purchase.at, copper)
  end
end

-- Leaves a purchase out of a session's costs, or puts it back. key: the
-- stopped session's, or nil for the current one; `purchase` as its detail
-- lists it; `id`, optional: the current session's when the player was asked.
-- Its spending, and with it net gold, net GPH, records and gold goals, follow.
-- True, or nil and a reason.
function Tracker:leaveOutPurchase(key, purchase, isLeftOut, id)
  local session
  if key == nil then
    local changed = notCurrent(self, id, "its costs are as they were")
    if changed then
      return nil, changed
    end
    session = self:currentSession()
  else
    session = findStored(self.saved.history, key)
  end
  if not session then
    return nil, "That session is not there any more."
  end
  local own = ns.Purchases.leaveOut(session, purchase, isLeftOut)
  if not own then
    return nil, "That purchase is not there any more."
  end
  if key then
    ns.Repricing.respend(session)
    sessionEdited(self, session)
  elseif isLeftOut then
    ns.SessionChart.takeSpending(session, own.at, own.copper)
  else
    ns.SessionChart.addSpending(session, own.at, own.copper)
  end
  return true
end

-- Other gold that moved in a session stopped since with nothing worth
-- keeping: the session had something in it, so it goes in the history, where
-- it would have been. Money of a category no session keeps leaves it out.
local function keepAfterAll(tracker, id, category, delta)
  for index, each in ipairs(tracker.notKept) do
    if ns.StoredSession.id(each.stored) == id and each.stored.character == tracker.character then
      ns.OtherGold.add(each.stored, category, delta)
      if ns.StoredSession.isWorthKeeping(each.stored) then
        table.remove(tracker.notKept, index)
        local history = tracker.saved.history
        local position, after = math.min(each.position, #history + 1), {}
        for place = position, #history do
          after[history[place]] = true
        end
        -- To be read again, after it.
        sessionsLeaving(tracker, after)
        table.insert(history, position, each.stored)
        -- Those stopped after it come after it.
        for later = index, #tracker.notKept do
          tracker.notKept[later].position = tracker.notKept[later].position + 1
        end
      end
      return
    end
  end
end

-- Other gold: `delta` copper, positive when received and negative when
-- given, that a money category moved while the session runs. Quests and
-- trades are kept beside the session's figures, in none of them
-- (Core/OtherGold.lua); any other category, and money with no session
-- running, is ignored. `owner`, optional, as Tracker:spent's; the session
-- may have stopped since, as this is in none of its figures, and is kept
-- in the history for it if it had nothing else in it.
function Tracker:otherMoney(category, delta, owner)
  local session = self:runningSession()
  if owner then
    session = sessionWithId(self, owner.running)
  end
  if session then
    ns.OtherGold.add(session, category, delta)
  elseif owner then
    keepAfterAll(self, owner.running, category, delta)
  end
end

local function isCount(quantity)
  return type(quantity) == "number" and quantity > 0 and quantity == math.floor(quantity)
end

-- Consumables bought: `quantity` units of the item with this link bought
-- from a merchant while the session runs. Their cost is already in the
-- session's merchant spending, so the session keeps how many it bought,
-- by item ID (session.bought), and values none of them when they are used
-- (see Tracker:consumed). With no session running they are ignored, as
-- spending is (see Tracker:spendingSession).
function Tracker:bought(link, quantity)
  local session = self:spendingSession()
  local itemID = ns.ItemLinks.itemID(link)
  if not session or not itemID or not isCount(quantity) then
    return
  end
  session.bought = session.bought or {}
  session.bought[itemID] = (session.bought[itemID] or 0) + quantity
end

-- Takes up to `quantity` units of the item with this item ID from those
-- the session bought, and returns how many it took.
local function takeBought(session, itemID, quantity)
  local held = session.bought and itemID and session.bought[itemID] or 0
  local taken = math.min(held, quantity)
  if taken > 0 then
    session.bought[itemID] = held > taken and held - taken or nil
  end
  return taken
end

-- Consumables used: `quantity` units of the item with this link were used
-- up while the session runs, such as potions drunk or arrows shot. They
-- are kept per item and valued at their buying price or, as the player
-- chooses, like loot (Tracker:consumableValue), item rules included; with
-- no session running they are ignored. Units bought during the session
-- are used first: they are listed with the rest but valued at 0, as their
-- cost is already spending (see Core/Items.lua, fromPurchase). The boss
-- pull running, if any, keeps them too (Core/Raid.lua).
function Tracker:consumed(link, quantity)
  local session = self:runningSession()
  if not session then
    return
  end
  local fromPurchase = takeBought(session, ns.ItemLinks.itemID(link), quantity)
  session.consumed = session.consumed or {}
  local held = ns.Items.add(session.consumed, link, quantity, self:consumedContext(), fromPurchase)
  ns.SessionChart.addUsed(session, activeTime(session, self:now()), held, quantity - fromPurchase)
  ns.Raid.consumed(session, held, quantity, fromPurchase)
  ns.Runs.consumed(session, held, quantity, fromPurchase)
end

-- A notice that a loot or coin line arrived secret, so its text could not
-- be read.
function Tracker:unreadableLine()
  local session = self:runningSession()
  if session then
    session.unreadableLines = session.unreadableLines + 1
  end
end

-- Re-values every item of the current session, and of the one set aside,
-- from the ports: item facts that have loaded since, and prices that have
-- changed. Called by the frame and when late item info arrives. Returns how
-- many of their items, looted or used, wait for item info to be valued (see
-- Items.refreshLoaded): 0 when none do, or with neither session.
function Tracker:refresh()
  local session, aside = self:currentSession(), self:sessionAside()
  if not session and not aside then
    return 0
  end
  self:readCurrencies()
  local waiting, context, consumedContext = 0, self:valuationContext(), self:consumedContext()
  if session then
    waiting = refreshSession(session, context, consumedContext, self:realValue())
  end
  if aside then
    waiting = waiting + refreshSession(aside, context, consumedContext, self:realValue())
  end
  return waiting
end

-- How many of the current session's looted items are priced each way now,
-- by pricing ("ah", "stale", "vendor" and so on; see Core/Items.lua), each
-- item counted once however many units were looted: the frame says how
-- many are stale. Empty with no current session. Read after refresh, so
-- that pricing is current. Then, as a second value, how many items' prices
-- should be checked, when the session is doubtful (Core/PriceDoubt.lua),
-- else 0. counts.noPrice: how many the price source has no price for.
function Tracker:pricingCounts()
  local counts, toCheck = {}, 0
  local session = self:currentSession()
  for _, entry in pairs(session and session.items or {}) do
    counts[entry.pricing] = (counts[entry.pricing] or 0) + 1
    if entry.noPrice then
      counts.noPrice = (counts.noPrice or 0) + 1
    end
    toCheck = toCheck + (entry.doubt and 1 or 0)
  end
  return counts, toCheck > 0 and self:isDoubtful() and toCheck or 0
end

-- Whether the current session's figures rest on a price to check.
function Tracker:isDoubtful()
  local session = self:currentSession()
  return session ~= nil and ns.PriceDoubt.isInDoubt(session)
end

-- The commands that apply in each state, in the order the frame shows
-- their buttons. Each is the name of a tracker method.
local COMMANDS = {
  [NO_SESSION] = { "start" },
  [RUNNING] = { "pause", "stop" },
  [PAUSED] = { "resume", "stop" },
}

-- The figures the frame shows, with `commands`: the commands that apply
-- now (see COMMANDS), and `recentGph`: the recent rate, GPH over the last
-- 10 minutes of active time (see Core/Timeline.lua), which the history
-- doesn't keep. Under a minute of active time there are no rates per hour
-- (Money.withoutEarlyRates). Read after refresh, so that item values are
-- current.
function Tracker:frameFigures()
  local session = self:currentSession() or NO_SESSION_RECORD
  local figures = figuresOf(session, self:now())
  figures.commands = COMMANDS[session.state]
  figures.recentGph = ns.Money.perHour(ns.Timeline.recent(session, figures.activeTime))
  return ns.Money.withoutEarlyRates(figures)
end

-- The current session's chart, its net GPH over its active time (see
-- SessionChart.read), with `top`, the net GPH at its top beside `usual`,
-- your usual here (Tracker:usualHere; nil when there is none), and `isCut`,
-- true when a point lies above it (SessionChart.top). Nil with no session,
-- and before the chart has its first point. Read after refresh, so that
-- item values are current.
function Tracker:sessionChart(usual)
  local session = self:currentSession()
  if not session then
    return nil
  end
  local qualities = {}
  local function qualityOf(link)
    if qualities[link] == nil then
      local facts = self.ports.itemFacts.lookup(link)
      qualities[link] = facts and facts.quality or false
    end
    return qualities[link] or nil
  end
  local chart = ns.SessionChart.read(session, activeTime(session, self:now()), qualityOf)
  if chart then
    chart.top, chart.isCut = ns.SessionChart.top(chart, usual)
  end
  return chart
end

-- What the history adds up to for each mob (Kills.newMobTotals), and for each
-- kind of node (DropTables.addNodes): of `character`'s sessions and those
-- started at `since` or later, each nil for any.
local function mobTotals(self, character, since)
  return ofHistory(self, scopeName("mobs", character, since), ns.Kills.newMobTotals, function(totals, stored)
    if (character == nil or stored.character == character) and ns.PatchMarkers.isSince(stored, since) then
      ns.Kills.addMobs(totals, stored)
    end
  end)
end

local function nodeTotals(self, character, since)
  return ofHistory(self, scopeName("nodes", character, since), newIndex, function(totals, stored)
    if (character == nil or stored.character == character) and ns.PatchMarkers.isSince(stored, since) then
      ns.DropTables.addNodes(totals, stored)
    end
  end)
end

-- The current session's farm list: what it kills and gathers beside what the
-- history of every character says of it (see FarmList.rows). Empty with no
-- session. The frame asks each time the player loots.
function Tracker:farmList()
  local session = self:currentSession()
  if not session then
    return {}
  end
  local mobs, nodes = ns.Kills.newMobTotals(), {}
  for _, each in ipairs(ns.Kills.withCurrent({}, self.saved.currentSessions, nil, self.saved.setAside)) do
    ns.Kills.addMobs(mobs, each)
    ns.DropTables.addNodes(nodes, each)
  end
  return ns.FarmList.rows(session,
    { mobs = mobTotals(self).list, nodes = ns.DropTables.nodeCounts(nodeTotals(self)) },
    { mobs = mobs.list, nodes = ns.DropTables.nodeCounts(nodes) }, self.saved.watched)
end

-- The history grouped by start zone, for `character` ("Name-Realm") or
-- for every character when it is nil: one row per zone, highest GPH first
-- (see Core/ZoneStats.lua). The current session is not in it. since: only
-- the sessions started then or later, for the figures since a patch
-- marker (PatchMarkers.sessionsSince), as for every `since` below; every
-- one when it is nil.
function Tracker:zoneStats(character, since)
  return ns.ZoneStats.rows(ns.PatchMarkers.sessionsSince(self.saved.history, since), character)
end

-- One start zone of that comparison opened, an unknown one when `zone` is
-- nil: its row, sessions, mobs, nodes and income by source (see
-- ZonePage.page), with `today`, its entry of zoneTodayValues. Nil when no
-- stopped session is left there.
function Tracker:zonePage(zone, character, since)
  local history = ns.PatchMarkers.sessionsSince(self.saved.history, since)
  local page = ns.ZonePage.page(history, zone, character)
  if page then
    local inZone = {}
    for _, stored in ipairs(history) do
      if stored.startZone == zone then
        table.insert(inZone, stored)
      end
    end
    page.today = ns.TodayValues.zones(inZone, character, ns.TodayValues.valuer(self:valuationContext()),
      (self:realValue()))[zone or false]
  end
  return page
end

-- The usual net GPH where a session started and how it stands against it
-- (see Compare.usual), of a session detail, stopped or current. Nil when
-- there is nothing to compare.
function Tracker:usualHere(detail)
  return ns.Compare.usual(self.saved.history, detail)
end

-- Of a list of sessions, those of `character` started at `since` or later,
-- each nil for any.
local function inScope(sessions, character, since)
  local list = {}
  for _, session in ipairs(ns.PatchMarkers.sessionsSince(sessions, since)) do
    if character == nil or session.character == character then
      table.insert(list, session)
    end
  end
  return list
end

-- The history grouped by mob, for `character` ("Name-Realm") or for every
-- character when it is nil: one row per mob killed, most kills first (see
-- Kills.rowsOfMobs). The current sessions and those set aside are in it, each
-- as one session more (Kills.withCurrent).
function Tracker:mobStats(character, since)
  local unstopped = ns.Kills.withCurrent({}, self.saved.currentSessions, nil, self.saved.setAside)
  return ns.Kills.rowsOfMobs(ns.Kills.withMobsOf(mobTotals(self, character, since),
    inScope(unstopped, character, since)))
end

-- The kills of the mob with this NPC ID over the history and the current
-- sessions of every character, those set aside too, { kills, value,
-- valuePerKill, isToCheck }, for its unit tooltip (see Kills.mobTotal).
function Tracker:mobTotal(npcID)
  return ns.Kills.mobTotal(
    ns.Kills.withCurrent(self.saved.history, self.saved.currentSessions, nil, self.saved.setAside), npcID)
end

-- Today's prices and the player's own price history (#75): read from the
-- history whenever asked, never saved.

-- The stopped session with this key at today's item values and value of a
-- Real (see TodayValues.session): its total and GPH at its values from
-- stop and now, the change, and the items that fell and rose most. Nil
-- and a reason when no session has that key.
function Tracker:todayValues(key)
  local stored = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  return ns.TodayValues.session(stored, ns.TodayValues.valuer(self:valuationContext()), (self:realValue()))
end

-- The history at today's item values and value of a Real by start zone,
-- for `character` ("Name-Realm") or for every character when it is nil
-- (see TodayValues.zones): { [zone] = { nowTotal, todayGph, faller, riser } },
-- an unknown start zone under false.
function Tracker:zoneTodayValues(character, since)
  return ns.TodayValues.zones(ns.PatchMarkers.sessionsSince(self.saved.history, since), character,
    ns.TodayValues.valuer(self:valuationContext()), (self:realValue()))
end

-- The item with this item ID's value per unit at stop in each stopped
-- session that holds it, of every character, oldest first, the latest 10
-- (see PriceHistory.of). Item tooltips ask on every hover.
function Tracker:priceHistory(itemID)
  return ns.PriceHistory.of(lootIndex(self).byItem[itemID], itemID)
end

-- A current session's active time now. Another character's session left
-- running when it logged out is not running now: its run ends at its last
-- save (as Tracker:gameLoaded will end it), or, with none on record, where
-- it started.
local function activeTimeNow(tracker, session)
  if session ~= tracker:currentSession() and session.state == RUNNING then
    return activeTime(session, math.max(session.runStartedAt, session.lastSavedAt or session.runStartedAt))
  end
  return activeTime(session, tracker:now())
end

-- `sessions`, stored ones, and after them every session that has not stopped,
-- with its active time now (Kills.withCurrent).
local function withUnstopped(self, sessions)
  return ns.Kills.withCurrent(sessions, self.saved.currentSessions, function(session)
    return activeTimeNow(self, session)
  end, self.saved.setAside)
end

-- Drop data (#73; see Core/DropTables.lua): drop tables per mob and node
-- yields over the history, the current sessions and those set aside, each of
-- these as one session more, with its active time now (activeTimeNow). Every
-- character's sessions: a caller that wants one character's filters
-- them.
function Tracker:sessionsWithCurrent()
  return withUnstopped(self, self.saved.history)
end

-- The drop table of the mob with this NPC ID (DropTables.mob), with
-- `overTime`, the mob over session time (SessionTime.mobBands; nil when
-- no session kept it), and `patch`, how its kills split at a patch
-- marker (PatchMarkers.sides; nil when they are all on one side); nil
-- when no session killed it.
function Tracker:mobDropTable(npcID, character, since)
  local sessions = ns.PatchMarkers.sessionsSince(self:sessionsWithCurrent(), since)
  local entry = ns.DropTables.mob(sessions, npcID, character)
  if entry then
    entry.overTime = ns.SessionTime.mobBands(sessions, npcID, character)
    entry.patch = ns.PatchMarkers.sides(sessions, "mobs", "kills", npcID, character)
  end
  return entry
end

-- One row per kind of node opened, most opened first (DropTables.rowsOfNodes).
function Tracker:nodeStats(character, since)
  return ns.DropTables.rowsOfNodes(nodeTotals(self, character, since),
    inScope(withUnstopped(self, {}), character, since))
end

-- The yields of the kind of node with this object ID (DropTables.node),
-- with `patch` as a mob's drop table has it; nil when no session opened
-- one.
function Tracker:nodeDropTable(objectID, character, since)
  local sessions = ns.PatchMarkers.sessionsSince(self:sessionsWithCurrent(), since)
  local entry = ns.DropTables.node(sessions, objectID, character)
  if entry then
    entry.patch = ns.PatchMarkers.sides(sessions, "objects", "count", objectID, character)
  end
  return entry
end

-- The Items section (see Core/ItemIndex.lua and Core/ItemPage.lua): every
-- item Kezan knows, searched, and one item's page.

-- Every character's current session and the one it set aside.
local function unstoppedSessions(self)
  local list = {}
  for _, sessions in ipairs({ self.saved.currentSessions, self.saved.setAside or {} }) do
    for _, session in pairs(sessions) do
      table.insert(list, session)
    end
  end
  return list
end

-- The item index, brought up to the history.
local function itemIndex(self)
  self.index = self.index or ns.ItemIndex.new(function(itemID)
    return self.itemName and self.itemName(itemID)
  end)
  self.index:sync(lootIndex(self))
  return self.index
end

-- Hands the index the items the history doesn't have, read again: those
-- of the current sessions and those set aside, the watched items, the item
-- rules and the keep list, and `held` and `sales`, what the net worth and
-- the sales know, as lists of { itemID, link, name, count } (ItemIndex:setOthers), nil for none.
-- itemName(itemID): an item's name, nil while the client has not loaded
-- it. To be called when the search is opened, not on every key.
function Tracker:readItems(held, sales, itemName)
  self.itemName = itemName
  local index = itemIndex(self)
  local watched, rules, kept = {}, {}, {}
  local function lootOf(sessions)
    local list = {}
    for _, session in pairs(sessions or {}) do
      local counted = {}
      for link, item in pairs(session.items or {}) do
        -- A link that is no item, as a caged pet's, has no item ID.
        local itemID = ns.ItemLinks.itemID(link)
        if itemID then
          local looted = (item.quantity or 0) > 0
          table.insert(list, {
            itemID = itemID, link = link, looted = looted, sessions = looted and not counted[itemID] and 1 or nil,
          })
          counted[itemID] = counted[itemID] or looted
        end
      end
      ns.LootIndex.eachOtherLink(session, function(link)
        local itemID = ns.ItemLinks.itemID(link)
        if itemID then
          table.insert(list, { itemID = itemID, link = link, looted = false })
        end
      end)
    end
    return list
  end
  for itemID, watch in pairs(self.saved.watched or {}) do
    table.insert(watched, { itemID = itemID, link = watch.link })
  end
  for itemID in pairs(self.saved.itemRules or {}) do
    table.insert(rules, { itemID = itemID })
  end
  for itemID in pairs(self.saved.keepItems or {}) do
    table.insert(kept, { itemID = itemID })
  end
  index:setOthers("current", lootOf(self.saved.currentSessions))
  index:setOthers("aside", lootOf(self.saved.setAside))
  index:setOthers("watched", watched)
  index:setOthers("rules", rules)
  index:setOthers("kept", kept)
  index:setOthers("held", held or {})
  index:setOthers("sales", sales or {})
end

-- The items found by `text`, at most `limit` (see ItemIndex:search).
function Tracker:searchItems(text, limit)
  return itemIndex(self):search(text, limit)
end

-- The item under each name Kezan knows it by, whether looted, held, sold or
-- watched (Tracker:readItems), as { name, link, itemValue, pricing, detail,
-- known } each, by name, valued now (Tracker:itemValue), known false while
-- the client has not loaded it. `link`, one more link of the item, or nil, is
-- a version too.
function Tracker:itemVersions(itemID, link)
  local more = {}
  for _, session in ipairs(unstoppedSessions(self)) do
    for looted in pairs(session.items or {}) do
      if ns.ItemLinks.itemID(looted) == itemID then
        table.insert(more, { link = looted })
      end
    end
  end
  table.insert(more, { link = link })
  local versions = itemIndex(self):versionsOf(itemID, more)
  for _, version in ipairs(versions) do
    version.itemValue, version.pricing, version.detail = self:itemValue(version.link)
    version.known = select(2, self:itemValueKnown(version.link))
  end
  return versions
end

-- What a unit of the item a search row shows is worth now: the lowest of
-- its versions' item values and the highest, in copper, both nil when none
-- has a price; then true when the price of one of them should be checked. Nil
-- and "loading" while one of them can't be known. link: the client's own link
-- of the item, for a row with none.
function Tracker:searchValue(row, link)
  local lowest, highest, isToCheck
  local versions = #row.versions > 0 and row.versions or { { link = row.link or link } }
  for _, version in ipairs(versions) do
    local copper, known, pricing, doubt
    if version.link then
      copper, known, pricing, doubt = self:itemValueKnown(version.link, nil, true)
    end
    if not known then
      return nil, "loading"
    elseif pricing ~= ns.Valuation.UNPRICED then
      lowest, highest = math.min(lowest or copper, copper), math.max(highest or copper, copper)
      isToCheck = isToCheck or doubt ~= nil or nil
    end
  end
  return lowest, highest, isToCheck
end

-- What the tracker knows of the item with this item ID: { itemID,
-- versions, drops, elsewhere, values, sessions, watch, rule }:
-- - versions: as Tracker:itemVersions gives them;
-- - drops: what gave it, each node with its topLink (DropTables.node);
--   elsewhere: the units nothing there gave (both ItemPage.origins);
-- - values: its price history (Tracker:priceHistory);
-- - sessions: the newest `limit` that looted it (ItemPage.sessions);
-- - watch: its status when it is watched (Tracker:watchStatus);
-- - rule: its item rule (Tracker:itemRule).
-- Every character's sessions are in it.
function Tracker:itemPage(itemID, link, limit)
  local index = itemIndex(self)
  -- Kept for the item shown last: the page is read again as the player loots.
  if self.pageItemID ~= itemID then
    self.pageItemID, self.kept.origins = itemID, nil
  end
  local origins = ofHistory(self, "origins", ns.ItemPage.newOrigins, function(kept, stored)
    ns.ItemPage.addOrigins(kept, stored, itemID)
  end)
  local unstopped = withUnstopped(self, {})
  local drops, elsewhere = ns.ItemPage.origins(origins, unstopped, itemID)
  if #drops.nodes > 0 then
    local byID = {}
    for _, node in ipairs(drops.nodes) do
      byID[node.objectID] = node
    end
    for _, row in ipairs(ns.DropTables.rowsOfNodes(nodeTotals(self), unstopped, byID)) do
      byID[row.objectID].topLink = row.topLink
    end
  end
  return {
    itemID = itemID, versions = self:itemVersions(itemID, link), drops = drops,
    elsewhere = elsewhere,
    values = self:priceHistory(itemID),
    sessions = ns.ItemPage.sessions(index:sessionsOf(itemID), self.saved.currentSessions, itemID, limit,
      self.saved.setAside),
    watch = self:watchStatus(itemID), rule = self:itemRule(itemID),
  }
end

-- The mob with this NPC ID over session time (SessionTime.mobBands): its
-- kills and corpses with any drop per band of session time, and whether
-- drops fall off late in sessions. Nil when no session kept it.
function Tracker:mobOverTime(npcID, character)
  return ns.SessionTime.mobBands(self:sessionsWithCurrent(), npcID, character)
end

-- Watched items (#74; see Core/Watch.lua), kept account-wide in
-- KezanDB.watched, made on the first watch.

-- Watches the item with this link. rate: a typed N of "1 in N", or nil
-- for the player's own. npcID: the mob to count kills of, as from its
-- drop table, or nil: then its sources are the mobs whose drop tables
-- hold it over the history and the current sessions, else the last mob
-- or boss the current session killed, else none until its first drop.
-- An item already watched keeps its streak: a rate given replaces its
-- rate, a mob given joins its sources. Returns { itemID, link, already,
-- from, mobs, encounter }: already true when it was watched before, from
-- where its sources came, "history", "lastKill", "mob" or nil (none
-- yet), mobs the NPC IDs and encounter { encounterID, name } it starts
-- with. Nil and a reason when the link holds no item or the rate is no
-- number above 1.
function Tracker:watch(link, rate, npcID)
  local itemID = type(link) == "string" and ns.ItemLinks.itemID(link)
  if not itemID then
    return nil, "That is not an item link."
  elseif rate ~= nil and (type(rate) ~= "number" or rate ~= rate or rate <= 1 or rate == math.huge) then
    return nil, "A rate of 1 in N needs N above 1."
  end
  self.saved.watched = self.saved.watched or {}
  local watch = self.saved.watched[itemID]
  if watch then
    watch.rate = rate or watch.rate
    if npcID then
      watch.sources = watch.sources or {}
      watch.sources.mobs = watch.sources.mobs or {}
      watch.sources.mobs[npcID] = true
    end
    return { itemID = itemID, link = watch.link, already = true }
  end
  local mobs, encounter, from
  if npcID then
    mobs, from = { npcID }, "mob"
  else
    mobs = ns.Watch.historySources(self:sessionsWithCurrent(), itemID)
    from = #mobs > 0 and "history" or nil
  end
  local session = self:currentSession()
  if not from and session then
    local mob, boss = session.lastMobKill, session.lastBossKill
    if boss and boss.encounterID == nil then
      boss = nil
    end
    if boss and (not mob or boss.at >= mob.at) then
      encounter, from = { encounterID = boss.encounterID, name = boss.name }, "lastKill"
    elseif mob then
      mobs, from = { mob.npcID }, "lastKill"
    end
  end
  ns.Watch.add(self.saved.watched, itemID, link, self:now(), rate, mobs, encounter)
  return { itemID = itemID, link = link, from = from, mobs = mobs, encounter = encounter }
end

-- Stops watching the item with this item ID. True, or nil and a reason
-- when it was not watched.
function Tracker:unwatch(itemID)
  if not (self.saved.watched and self.saved.watched[itemID]) then
    return nil, "That item is not watched."
  end
  self.saved.watched[itemID] = nil
  return true
end

-- Whether any item is watched.
function Tracker:hasWatched()
  return self.saved.watched ~= nil and next(self.saved.watched) ~= nil
end

-- Whether the item with this item ID is watched.
function Tracker:isWatched(itemID)
  return self.saved.watched ~= nil and self.saved.watched[itemID] ~= nil
end

-- The kills since the watched item with this item ID last dropped, nil
-- when it is not watched.
function Tracker:dryKills(itemID)
  local watch = self.saved.watched and self.saved.watched[itemID]
  return watch and (watch.killsSince or 0)
end

-- The status of the watched item with this item ID (Watch.status), nil
-- when it is not watched.
function Tracker:watchStatus(itemID)
  if not self:isWatched(itemID) then
    return nil
  end
  return ns.Watch.status(self.saved.watched, itemID, self:sessionsWithCurrent())
end

-- Every watched item's status, the first watched first (Watch.list).
function Tracker:watchedItems()
  if not self.saved.watched or next(self.saved.watched) == nil then
    return {}
  end
  return ns.Watch.list(self.saved.watched, self:sessionsWithCurrent())
end

-- The status of the item watched first (Watch.first), nil when none is:
-- the GPH frame shows it.
function Tracker:firstWatchStatus()
  local itemID = ns.Watch.first(self.saved.watched)
  return itemID and self:watchStatus(itemID)
end

-- A drop the running session counted, of the item with this link, at
-- `now`, credited as `credits` says (Kills.creditDrop): ends the streak
-- of a watched item and adds its source (Watch.dropped). Returns the
-- report, with the rate after the drop, `rate`, `typed` and `isRough`
-- (Watch.rate), for the chat line (Watch.dropText); nil when the item is not watched.
function Tracker:watchedDrop(session, link, credits, now)
  local itemID = ns.ItemLinks.itemID(link)
  if not (itemID and self.saved.watched and self.saved.watched[itemID]) then
    return nil
  end
  local source = ns.Watch.dropSource(credits, session.lastBossKill, now)
  local report = ns.Watch.dropped(self.saved.watched, itemID, source, now)
  report.rate, report.typed, report.isRough =
    ns.Watch.rate(self.saved.watched[itemID], itemID, self:sessionsWithCurrent())
  return report
end

-- Raid nights (#49; see Core/Raid.lua). A running session records boss
-- pulls and deaths; a raid night's detail shows them.

-- A boss pull started (ENCOUNTER_START): the encounter's ID, name,
-- difficulty ID and group size, each nil when unknown. Ignored with no
-- session running.
function Tracker:encounterStarted(encounterID, name, difficultyID, groupSize)
  local session = self:runningSession()
  if session then
    ns.Raid.encounterStarted(session, self:now(), {
      encounterID = encounterID, name = name, difficultyID = difficultyID, groupSize = groupSize,
    })
  end
end

-- The boss pull ended (ENCOUNTER_END): as encounterStarted, and success,
-- true for a kill, false for a wipe, nil when unknown. It ends the pull
-- running even while the session is paused. A kill while the session
-- runs raises the streaks of the items watched from that boss.
function Tracker:encounterEnded(encounterID, name, difficultyID, groupSize, success)
  if success then
    ns.DungeonHour.bossKilled(self.saved, self.character, encounterID, name)
  end
  local session = self:currentSession()
  if session then
    ns.Raid.encounterEnded(session, self:now(), {
      encounterID = encounterID, name = name, difficultyID = difficultyID, groupSize = groupSize,
    }, success)
    if success then
      ns.Currency.bossKilled(session, encounterID, name, self:now())
      if session.state == RUNNING then
        ns.Watch.bossKilled(self.saved.watched, session, encounterID, name, self:now())
        ns.Runs.bossKilled(session, encounterID, name, self:now())
      end
    end
    self:readCurrencies()
  end
end

-- The player died (PLAYER_DEAD). Ignored with no session running.
function Tracker:died()
  local session = self:runningSession()
  if session then
    ns.Raid.died(session)
    ns.Runs.died(session)
  end
end

-- Marks the current session as a raid night, or as an ordinary session
-- when `isRaidNight` is false. instance: the raid instance the player is
-- in, nil outside one. True, or nil and a reason when there is no
-- session. `id`, optional, as Tracker:stop's.
function Tracker:markRaidNight(isRaidNight, instance, id)
  local session, changed = self:currentSession(), notCurrent(self, id, "nothing was marked")
  if changed then
    return nil, changed
  elseif not session then
    return nil, withAside(self, "There is no session to mark as a raid night.")
  end
  if isRaidNight then
    ns.Raid.mark(session, instance)
  else
    ns.Raid.unmark(session)
  end
  return true
end

-- Marks the stopped session with this key as a raid night, or not, as
-- Tracker:markRaidNight. Its key stays the same. True, or nil and a
-- reason when no session has that key.
function Tracker:markStoredRaidNight(key, isRaidNight)
  local stored = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  if isRaidNight then
    ns.Raid.mark(stored)
  else
    ns.Raid.unmark(stored)
  end
  return true
end

-- Whether a raid night starts on entering a raid, off until the player
-- turns it on (account-wide).
function Tracker:raidAutoStart()
  return self.saved.raidAutoStart == true
end

function Tracker:setRaidAutoStart(on)
  self.saved.raidAutoStart = on and true or nil
end

-- A notice that the player entered a zone or instance, after a loading
-- screen: instanceType as IsInInstance() gives it ("raid" in a raid, nil
-- when unknown), the instance's name, and nextReset, the next weekly
-- reset in seconds since the epoch, nil when unknown. Starts, pauses or
-- resumes a raid night with auto-start on (see Raid.instanceEntered), and
-- returns what it did. The first notice after a login or reload starts
-- nothing: whether the player was in a raid before is unknown. A notice
-- whose instance type can't be read does nothing; the next one outside a
-- raid ends a boss pull still open, since the player may have left one.
-- With auto-start on or off, returns "uncounted" when a paused session stays
-- current in a raid entered now, so that nothing there counts. That, and
-- "busy", once until the session is paused or resumed: a corpse run enters
-- again and again.
function Tracker:instanceEntered(instanceType, name, nextReset)
  local wasInRaid = self.inRaid
  local wasUnread = self.instanceUnread
  if instanceType == nil then
    -- Where the player is can't be told: no entry or exit, and the next
    -- notice knows nothing of where they were.
    self.inRaid, self.instanceUnread = nil, true
    return nil
  end
  self.instanceUnread = nil
  local session = self:currentSession()
  if wasUnread and session and instanceType ~= ns.Raid.RAID_INSTANCE then
    -- After a notice that couldn't be read the player may have left a
    -- raid: a pull still open ends here, its end not seen.
    ns.Raid.endOpenPull(session, self:now())
  end
  self.inRaid = instanceType == ns.Raid.RAID_INSTANCE
  local did, stopped = ns.Raid.instanceEntered(self, instanceType, name, wasInRaid, self:now(), nextReset)
  if self.inRaid and wasInRaid == false and session and (did == "busy" or not did and session.state == PAUSED) then
    -- What is said of a session that stays current: anew once it is paused.
    local raid = ("raid %s %s"):format(name or "", session.state)
    if self.pausedIn == raid then
      return nil
    end
    self.pausedIn = raid
    if session.state == PAUSED then
      session.uncountedSaid = true
    end
    return did or "uncounted"
  end
  return did, stopped
end

-- Dungeon runs (#82; see Core/Runs.lua and ADR 0010).

-- How long before the player is seen outside a dungeon its reset line can
-- come: it names a dungeon nobody is in, so the player is on the way out.
local RESET_AHEAD_SECONDS = 10

-- Tells the current session's runs where the player is, as last seen;
-- nothing while that is unknown. partial: why a run entered now can't be
-- whole, nil when it can.
function Tracker:runPlaceSeen(partial)
  local session = self:currentSession()
  if not session or not self.placeKnown then
    return
  end
  local now = self:now()
  ns.Runs.placeSeen(session, self.dungeon, activeTime(session, now), now, session.state == RUNNING, partial)
end

-- A notice of where the player is: instanceType as IsInInstance() gives
-- it, and the instance's ID, name and difficulty ID, each nil when it
-- can't be read. Starts, continues or leaves a dungeon run, and counts the
-- copies entered this hour, whether or not a session runs. Told the same
-- place twice, it changes nothing, so the in-game layer reads it again a
-- moment after a loading screen. An instance type that can't be read, or
-- a dungeon whose ID can't, leaves things as they were.
--
-- With the dungeon setting on, entering one can set the current session
-- aside first: returns what SetAside.dungeonEntered did, and the detail of
-- a session it stopped. With the setting on or off, returns "uncounted" when
-- the session that is current then is paused, so that nothing in the dungeon
-- counts: once for each copy, until it is resumed.
function Tracker:placeSeen(instanceType, instanceID, name, difficultyID)
  local isDungeon = instanceType == ns.Runs.DUNGEON_INSTANCE
  if instanceType == nil or (isDungeon and type(instanceID) ~= "number") then
    return
  end
  -- Reals gained before the loading screen are the run's just left.
  self:readCurrencies()
  -- A dungeon the player is found in as the game loads, that the session
  -- holds no run of, was entered before.
  local partial = not self.placeKnown and "started" or nil
  local before = self.dungeon
  local isEntered = isDungeon and self.placeKnown and (not before or before.instanceID ~= instanceID)
  local did, stopped
  self.dungeon = nil
  if isDungeon then
    self.leftDungeon = nil
    if isEntered then
      did, stopped = ns.SetAside.dungeonEntered(self, { instanceID = instanceID, name = name },
        self:now())
    end
  elseif before then
    self.leftDungeon = true
  end
  if not self.placeKnown and not isDungeon and not self.leftDungeon then
    ns.SetAside.foundOutside(self)
  end
  self.placeKnown = true
  self.dungeon = isDungeon and { instanceID = instanceID, name = name, difficultyID = difficultyID } or nil
  local enteredBefore = ns.DungeonHour.placeSeen(self.saved, self.character, self.dungeon, self:now())
  if self.dungeon then
    self.dungeon.enteredBefore = enteredBefore
  end
  self:runPlaceSeen(partial)
  local current, aside = self:currentSession(), self:sessionAside()
  if isEntered and did ~= "continued" and current and current.state == PAUSED then
    local isSaid = enteredBefore and self.pausedIn == instanceID
    did, self.pausedIn = not isSaid and "uncounted" or nil, instanceID
    current.uncountedSaid = true
  end
  if aside then
    -- It counts nothing in this copy, so a run it holds of it is partial.
    ns.Runs.placeSeen(aside, self.dungeon, activeTime(aside), self:now(), false)
  end
  local reset = self.resetAhead
  if reset and not (self.dungeon and self.dungeon.name == reset.name) then
    self.resetAhead = nil
    if self:now() - reset.at <= RESET_AHEAD_SECONDS then
      self:dungeonReset(reset.name)
    end
  end
  return did, stopped
end

-- The dungeon called `name` was reset: its copy is over, for this hour's
-- count, the current session's runs and those of a dungeon's session set
-- aside until the player goes back in.
function Tracker:dungeonReset(name)
  ns.DungeonHour.reset(self.saved, self.character, name)
  local session, aside = self:currentSession(), self:sessionAside()
  if session then
    ns.Runs.reset(session, name)
  end
  if aside then
    ns.Runs.reset(aside, name)
  end
end

-- A line of the game's own, a system message or an error, its text
-- already checked not to be secret. Returns "reset" and the dungeon's
-- name when it says one was reset, which ends its run; "refused" when it
-- refuses an entry, too many dungeons entered; "coin" when it told the coin
-- of an item the player opened, which then counts (Core/OpenedLoot.lua);
-- else nil.
function Tracker:systemLine(text)
  if self.refusedLine and text == self.refusedLine then
    ns.DungeonHour.refused(self.saved, self.character, self:now())
    return "refused"
  end
  local name = self.resetLine and self.resetLine(text)
  if not name then
    return self:moneyReceived(text) and "coin" or nil
  end
  if self.dungeon and self.dungeon.name == name then
    self.resetAhead = { name = name, at = self:now() }
  else
    self:dungeonReset(name)
  end
  return "reset", name
end

-- Counts the coin a line of money received tells, when it is what an opened
-- item held; quest money uses the same line and is no loot. True when it did.
function Tracker:moneyReceived(text)
  local session = self:runningSession()
  local copper = session and self.lines:receivedCopper(text)
  local now = self:now()
  if not copper or not self.openedLoot:isReceived(copper, now) then
    return false
  end
  addCoin(self, session, copper, now)
  return true
end

-- The player says a new run has begun (see Runs.startNew): "split" or
-- "ended", or nil and a reason. Outside, the runs may be those of a
-- dungeon's session set aside until the player goes back in.
function Tracker:startNewRun()
  local session, aside = self:currentSession(), self:sessionAside()
  if aside and not self.dungeon and ns.SetAside.isWaiting(aside) then
    session = aside
  end
  if not session then
    return nil, withAside(self, "There is no session to split a run of.")
  end
  local did, record, before = ns.Runs.startNew(session)
  if not did then
    return nil, record
  elseif did == "split" then
    ns.DungeonHour.corrected(self.saved, self.character, record, before, false)
  else
    ns.DungeonHour.reset(self.saved, self.character)
  end
  return did
end

-- The records of the session with this key, or of the current one when it
-- is nil, and the session's character; or nil and a reason. `id`, optional:
-- the current session's when the player was asked.
local function recordsOf(tracker, key, id)
  local session
  if key == nil then
    local changed = notCurrent(tracker, id, "its runs are as they were")
    if changed then
      return nil, changed
    end
    session = tracker:currentSession()
  else
    session = findStored(tracker.saved.history, key)
  end
  if not session then
    return nil, "That session is not there any more."
  end
  return session.runs or {}, session.character or tracker.character
end

-- Joins a run to the one before it, or splits one at an entry, in the
-- stopped session with this key or, when it is nil, the current one.
-- index: a run's index, or one of its parts' (see Runs.summary). id,
-- optional: the current session's, as Tracker:stop's. No figure of the
-- session changes; the copies counted this hour do, where the entry is one
-- of them. True, or nil and a reason.
function Tracker:joinRun(key, index, id)
  local runs, character = recordsOf(self, key, id)
  if not runs then
    return nil, character
  end
  local joined, record, before = ns.Runs.join(runs, index)
  if not joined then
    return nil, record
  end
  ns.DungeonHour.corrected(self.saved, character, record, before, true)
  return true
end

function Tracker:splitRun(key, index, id)
  local runs, character = recordsOf(self, key, id)
  if not runs then
    return nil, character
  end
  local split, record, before = ns.Runs.split(runs, index)
  if not split then
    return nil, record
  end
  ns.DungeonHour.corrected(self.saved, character, record, before, false)
  return true
end

-- The history, the current sessions and those set aside as DungeonStats
-- reads them, the latter two with their id, and isAside for one set aside.
local function sessionsWithRuns(tracker)
  local list = {}
  for _, stored in ipairs(tracker.saved.history) do
    if stored.runs then
      table.insert(list, stored)
    end
  end
  for place, sessions in ipairs({ tracker.saved.currentSessions, tracker.saved.setAside or {} }) do
    for character, session in pairs(sessions) do
      if session.runs then
        local seconds = activeTimeNow(tracker, session)
        table.insert(list, {
          character = character, id = ns.StoredSession.id(session), isAside = place == 2 or nil,
          startedAt = session.startedAt, activeTime = seconds,
          runs = ns.Runs.copy(session, seconds), items = session.items, consumed = session.consumed,
          spending = session.spending, rawGold = session.rawGold, currencies = session.currencies,
          deaths = session.deaths, doubtful = ns.PriceDoubt.isInDoubt(session) or nil,
        })
      end
    end
  end
  return list
end

-- One row per dungeon run by `character`, or by every one when it is nil,
-- the runs of the current sessions and those set aside included
-- (DungeonStats.rows).
function Tracker:dungeonStats(character)
  return ns.DungeonStats.rows(sessionsWithRuns(self), character)
end

-- The dungeon with this row's key, with its runs and bosses
-- (DungeonStats.dungeon), nil when it has no run.
function Tracker:dungeonDetail(key, character)
  return ns.DungeonStats.dungeon(sessionsWithRuns(self), key, character)
end

-- The copies of a dungeon this character entered in the last hour, while
-- in one or up to an hour after, else nil (DungeonHour.status).
function Tracker:dungeonHour()
  return ns.DungeonHour.status(self.saved, self.character, self:now())
end

-- The farming rate a raid night's cost is put in hours of: `character`'s
-- net GPH over its sessions that are not raid nights, of the 30 days up
-- to `before` (see Raid.farmingRate), or nil when it has none.
function Tracker:farmingRate(character, before)
  return ns.Raid.farmingRate(self.saved.history, character, before)
end

-- The raid nights of the history, of `character` or of every character
-- when it is nil, by raid week, newest first (see Raid.weeks). nextReset:
-- the next weekly reset, in seconds since the epoch, as the game says.
function Tracker:raidWeeks(character, nextReset)
  return ns.Raid.weeks(self.saved.history, character, nextReset)
end

-- Personal records (#78; see Core/Records.lua), worked out from the
-- history, never stored.

-- The records the sessions of `character`, or of every one when it is nil,
-- have set, over the first `count` of the history or all of it
-- (Records.newStanding).
local function standing(self, character, count)
  return ofHistory(self, scopeName("records", character), ns.Records.newStanding, function(kept, stored)
    ns.Records.addTo(kept, stored, character, self.couldSet)
  end, count)
end

-- Adds up what the game asks of the history by itself, with no click: an item
-- hovered, looted or leaving the bags, and a session stopping. To be called as
-- the game loads: with a long history the first of each would hold up a frame.
function Tracker:readHistory()
  lootIndex(self)
  standing(self, self.character)
end

-- The records of `character` ("Name-Realm"), or of every character when
-- it is nil: its best sessions overall, per start zone and per mob, and
-- its gold goals reached (see Records.list). The current session is not
-- in it until it stops.
function Tracker:records(character)
  local goals = self.saved.goals
  return ns.Records.list(self.saved.history, character, type(goals) == "table" and goals.list or nil,
    standing(self, character))
end

-- The records of its character the stopped session with this key beat,
-- at most three, each with the value it beat (see Records.beaten); an
-- empty list when it beat none.
function Tracker:recordsBeaten(key)
  return ns.Records.beaten(self.saved.history, key, function(character, count)
    return standing(self, character, count)
  end)
end

-- Reals in a session's value (#77; see Core/Currency.lua).

-- Reads the character's quantity of each currency a session counts
-- through the currencies port, and counts the change into the running
-- session. The in-game layer calls it on loot windows closing, bag
-- updates and loading screens; the tracker itself at start, pause, resume,
-- stop, refresh, boss kills, opened items and the game unloading, where
-- it counts rises only (`risesOnly`): a quantity the game reads as it
-- unloads may be wrong, and a fall there is left to the next run's
-- baseline. With no session running, or no currencies port, it does
-- nothing; nor does it while a session running from before this load
-- waits for the game to load (Tracker:gameLoaded): its run then is still
-- the one before the reload or logout, and the client may not have its
-- currencies yet, so a read would count against that run's last quantity.
-- The read after loading sets the new run's baseline (Currency.read).
function Tracker:readCurrencies(risesOnly)
  local session = self:runningSession()
  local port = self.ports.currencies
  if not session or not port or self.awaitingLoad then
    return
  end
  local now = self:now()
  for _, currencyID in ipairs(ns.Currency.WATCHED) do
    local change = ns.Currency.read(session, currencyID, port.quantity(currencyID), now, risesOnly)
    if currencyID == ns.Currency.REALS and change ~= 0 then
      self:realsCounted(session, change, now)
    end
  end
end

-- The session gained or spent `change` Reals: its run, its chart and its
-- recent rate get them. A call of its own, so that the in-game layer can hear of it
-- (Game/Changes.lua): readCurrencies runs at every bag update, mostly for
-- nothing.
function Tracker:realsCounted(session, change, now)
  local seconds = activeTime(session, now)
  ns.Timeline.addReals(session, seconds, change)
  ns.SessionChart.addReals(session, seconds, change)
  ns.Runs.addReals(session, change, now)
end

-- The value in copper of a chat line, coin or a drop, as the session
-- would count it now, for a crate's window: 0 when the line is not the
-- player's loot, or is a share of split coin, which no crate holds. Then why
-- a drop's price should be checked, if it should (Core/PriceDoubt.lua).
function Tracker:lineValue(kind, text)
  if kind == "coin" then
    local copper, share = self.lines:ownCoinCopper(text)
    return (not share and copper) or 0
  end
  local link, quantity = self.lines:ownDrop(text)
  if not link then
    return 0
  end
  local copper, _, detail = self:itemValue(link, nil, true)
  return quantity * copper, detail.doubt
end

-- The value of a Real in whole copper, how it was found, "fixed" or
-- "crates", and how many crates the crate rate comes from (see
-- Currency.realValue). Nil, nil and the crates when it has no value.
function Tracker:realValue()
  return ns.Currency.realValue(self.saved)
end

-- Fixes the value of a Real, in whole copper (0 or more), kept in saved
-- state (account-wide), or goes back to the crate rate when `copper` is
-- nil. Re-values the current session at once; stopped sessions keep
-- their values until re-priced. True, or nil and a reason.
function Tracker:setRealPrice(copper)
  if copper ~= nil and not ns.Currency.isPrice(copper) then
    return nil, "A Real's value is a whole number of copper, 0 or more."
  end
  self.saved.realPrice = copper
  self:refresh()
  return true
end

-- Forgets what the crates opened so far gave, so that the crate rate is
-- learned afresh from the next one. A value the player fixed stays.
-- Returns how many crates it rested on.
function Tracker:resetCrateRate()
  local crates = self.saved.realRate and self.saved.realRate.crates or 0
  self.saved.realRate = nil
  self:refresh()
  return crates
end

ns.Tracker = Tracker
