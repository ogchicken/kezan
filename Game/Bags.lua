-- In-game layer: what is in the character's bags now, for the bag plan
-- (Core/BagPlan.lua, ADR 0009). It reads each slot through C_Container and
-- says what the game knows of the stack: its item, count and binding,
-- whether it is in an equipment set, a quest's, unopened or conjured. It
-- only reads: no item is ever moved, sold, used or deleted.
--
-- A slot with a secret value in it, or one whose item the client has not
-- loaded, is "loading": the plan says nothing of it. Before the client has
-- loaded the bags, when they have no slot at all, there is no plan.
--
-- The plan is built when something asks for it, never on a timer, and kept
-- until the bags, the sales, the item rules or the keep list change, and
-- at most PLAN_SECONDS, since prices and settings can change too.
--
-- For other modules:
--   ns.bagPlan() is the plan of the bags (BagPlan.plan), with freeSlots
--     and totalSlots of the ordinary bags, those that take any item; nil
--     before the client has loaded the bags or the saved variables.
--   ns.freeBagSlots() gives the free slots and the slots of the ordinary
--     bags, or nil when they can't be read.
--   ns.itemAdvice(link, bag, slot) is the plan's row for the item: the
--     stack in that bag slot when one is given, else one unbound unit of
--     the item; nil when there is none, as for a slot of the bank.
--   ns.onBagPlanChange(handler) calls handler() a moment after the bags,
--     or anything else the plan reads, changed, once for a burst.
--   ns.bagPlanChanged() says that something the plan reads changed.
--   ns.isItemKept(itemID) and ns.setItemKept(itemID, kept) read and change
--     the keep list; the latter says in chat what changed.
--   ns.bagsLine() is "Bags: 12 of 80 slots free, worth about 3g 20s", for
--     the Session section and the frame's tooltips, or nil while the
--     setting is off or the bags aren't loaded;
--     ns.areBagFiguresShown() and ns.setBagFiguresShown(shown) are it.

local _, ns = ...

local isSecret = ns.isSecret
local BagPlan = ns.BagPlan

-- How long a plan is kept when nothing it reads is known to have changed.
local PLAN_SECONDS = 10
-- From the first change of a burst to telling the handlers.
local CHANGE_DELAY = 0.3

local listeners = {}
local changePending = false

-- The plan kept, when it was built, and its rows by bag and slot.
local plan, planAt, rowsBySlot
-- The player's finished auctions, until the sales record changes.
local auctions
-- Whether an item is conjured, by item ID, once its tooltip said.
local conjuredItems = {}

function ns.onBagPlanChange(handler)
  table.insert(listeners, handler)
end

function ns.bagPlanChanged()
  plan = nil
  if not changePending then
    changePending = true
    C_Timer.After(CHANGE_DELAY, function()
      changePending = false
      ns.callEach(listeners)
    end)
  end
end

-- Calls a function of a game namespace that may be missing, or fail. True
-- and its first two results, each nil when secret; false when there is
-- nothing to go by.
local function ask(namespace, name, ...)
  if type(namespace) ~= "table" or type(namespace[name]) ~= "function" then
    return false
  end
  local ok, first, second = pcall(namespace[name], ...)
  if not ok or isSecret(first) then
    return false
  end
  if isSecret(second) then
    second = nil
  end
  return true, first, second
end

-- Whether the character can disenchant, by its spell book; nil when the
-- client can't say.
local function canDisenchant()
  local ok, can = ask(C_SpellBook, "ContainsAnyDisenchantSpell")
  if not ok then
    return nil
  end
  return can == true
end

local function isSelfFound()
  local ok, active = ask(C_PlayerInfo, "IsSelfFoundActive")
  return ok and active == true
end

-- Whether a bag takes any item: the backpack and the equipped bags of no
-- family. The reagent bag comes after NUM_BAG_SLOTS; a quiver and a
-- profession's bag have a family.
local function isOrdinary(bag)
  if bag > NUM_BAG_SLOTS then
    return false
  end
  local ok, _, family = ask(C_Container, "GetContainerNumFreeSlots", bag)
  return ok and (family == nil or family == 0)
end

local function slotsOf(bag)
  local ok, count = ask(C_Container, "GetContainerNumSlots", bag)
  return ok and type(count) == "number" and count or nil
end

function ns.freeBagSlots()
  local free, total = 0, 0
  for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
    local slots = slotsOf(bag)
    if not slots then
      return nil
    end
    -- No bag in this place has no slots.
    if slots > 0 and isOrdinary(bag) then
      local ok, freeHere = ask(C_Container, "GetContainerNumFreeSlots", bag)
      if not ok or type(freeHere) ~= "number" then
        return nil
      end
      free, total = free + freeHere, total + slots
    end
  end
  if total == 0 then
    return nil
  end
  return free, total
end

-- Whether the item in a slot is conjured, by the line its tooltip then
-- has. Only an item no merchant buys is asked about: conjured items are
-- worth nothing to one, and reading a tooltip costs more than the rest.
-- Nil when it can't be told, as when the client has no such string.
local function isConjured(bag, slot, link)
  local facts = ns.itemFacts.lookup(link)
  if not facts or facts.vendorValue > 0 or not facts.itemID then
    return false
  end
  local known = conjuredItems[facts.itemID]
  if known ~= nil then
    return known
  end
  if type(ITEM_CONJURED) ~= "string" then
    return nil
  end
  local ok, data = ask(C_TooltipInfo, "GetBagItem", bag, slot)
  if not ok or type(data) ~= "table" or isSecret(data.lines) or type(data.lines) ~= "table" then
    return nil
  end
  local conjured = false
  for _, line in ipairs(data.lines) do
    local text = line.leftText
    if not isSecret(text) and text == ITEM_CONJURED then
      conjured = true
    end
  end
  conjuredItems[facts.itemID] = conjured
  return conjured
end

-- What a slot's item is to the player's quests: whether it is a quest's,
-- and whether it starts one; nil when the client can't say.
local function questInfo(bag, slot)
  local ok, info = ask(C_Container, "GetContainerItemQuestInfo", bag, slot)
  if not ok or type(info) ~= "table" or isSecret(info.isQuestItem) or isSecret(info.questID)
    or isSecret(info.isActive) then
    return nil, nil
  end
  return info.isQuestItem == true or info.questID ~= nil, info.questID ~= nil and not info.isActive
end

-- A filled slot as the plan reads it (BagPlan.judge, BagPlan.plan), or nil
-- for an empty one.
local function readSlot(bag, slot, ordinary)
  local info = C_Container.GetContainerItemInfo(bag, slot)
  if not info then
    return nil
  end
  local entry = { bag = bag, slot = slot, ordinary = ordinary, count = 1 }
  if isSecret(info.hyperlink) or isSecret(info.stackCount) or isSecret(info.isBound) or isSecret(info.hasLoot)
    or type(info.hyperlink) ~= "string" or type(info.stackCount) ~= "number" then
    entry.loading = true
    return entry
  end
  entry.link, entry.count = info.hyperlink, math.max(1, info.stackCount)
  entry.bound = info.isBound == true
  entry.openable = info.hasLoot == true
  entry.questItem, entry.startsQuest = questInfo(bag, slot)
  local ok, inSet = ask(C_Container, "GetContainerItemEquipmentSetInfo", bag, slot)
  if ok then
    entry.inSet = inSet == true
  end
  entry.conjured = isConjured(bag, slot, entry.link)
  return entry
end

-- Every filled slot of the bags and the reagent bag, or nil before the
-- client has loaded them: the backpack always has slots once it has.
local function readSlots()
  local slots = {}
  for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
    local count = slotsOf(bag)
    if not count or (bag == BACKPACK_CONTAINER and count == 0) then
      return nil
    end
    local ordinary = isOrdinary(bag)
    for slot = 1, count do
      local entry = readSlot(bag, slot, ordinary)
      if entry then
        table.insert(slots, entry)
      end
    end
  end
  return slots
end

-- What the plan judges items in (BagPlan.judge).
local function judgeContext()
  auctions = auctions or (ns.sales and ns.sales:auctionRecord())
  return {
    valuation = ns.tracker:planContext(),
    kept = ns.db.keepItems,
    auctions = auctions,
    canDisenchant = canDisenchant(),
    selfFound = isSelfFound(),
  }
end

function ns.bagPlan()
  if not ns.tracker then
    return nil
  end
  local now = GetTime()
  if plan and now - planAt < PLAN_SECONDS then
    return plan
  end
  local slots = readSlots()
  if not slots then
    plan = nil
    return nil
  end
  plan, planAt, rowsBySlot = BagPlan.plan(slots, judgeContext()), now, {}
  plan.freeSlots, plan.totalSlots = ns.freeBagSlots()
  for _, row in ipairs(plan.rows) do
    for _, entry in ipairs(row.slots) do
      rowsBySlot[entry.bag] = rowsBySlot[entry.bag] or {}
      rowsBySlot[entry.bag][entry.slot] = row
    end
  end
  return plan
end

-- The last answer for a link, for a moment: a tooltip asks several times a
-- second while it is shown.
local ADVICE_SECONDS = 1
local lastAdvice -- { link, at, row }

function ns.itemAdvice(link, bag, slot)
  if bag and slot then
    if not ns.bagPlan() then
      return nil
    end
    local row = rowsBySlot[bag] and rowsBySlot[bag][slot]
    return row and row.itemID == ns.ItemLinks.itemID(link) and row or nil
  end
  if not ns.tracker then
    return nil
  end
  local now = GetTime()
  if not lastAdvice or lastAdvice.link ~= link or now - lastAdvice.at > ADVICE_SECONDS then
    local row = BagPlan.judge({
      link = link, count = 1, bound = false, inSet = false, questItem = false, startsQuest = false,
      openable = false, conjured = false,
    }, judgeContext())
    lastAdvice = { link = link, at = now, row = row }
  end
  return lastAdvice.row
end

function ns.isItemKept(itemID)
  return BagPlan.isKept(ns.db, itemID)
end

function ns.setItemKept(itemID, kept)
  local ok, reason = BagPlan.setKept(ns.db, itemID, kept)
  if not ok then
    ns.print(reason)
    return nil
  end
  lastAdvice = nil
  local _, link = C_Item.GetItemInfo(itemID)
  ns.print(("%s: %s"):format(link or ("item %d"):format(itemID),
    kept and "on your keep list from now on." or "no longer on your keep list."))
  ns.bagPlanChanged()
  return true
end

-- Whether the Session section and the frame's tooltips show the free bag
-- slots and what the bags are worth: KezanDB.bagFigures, on until the
-- player unticks it.
function ns.areBagFiguresShown()
  return ns.db.bagFigures ~= false
end

function ns.setBagFiguresShown(shown)
  ns.db.bagFigures = shown
end

function ns.bagsLine()
  if not ns.db or not ns.areBagFiguresShown() then
    return nil
  end
  local current = ns.bagPlan()
  if not current or not current.freeSlots then
    return nil
  end
  local text = ("Bags: %d of %d slots free"):format(current.freeSlots, current.totalSlots)
  if current.worth > 0 then
    text = ("%s, worth about %s"):format(text, ns.shortMoneyText(current.worth))
  end
  return text
end

ns.on("BAG_UPDATE_DELAYED", ns.bagPlanChanged)

ns.onSalesChange(function()
  auctions = nil
  ns.bagPlanChanged()
end)

-- Item info matters only while a stack waits for it; browsing the auction
-- house brings it in bursts for items the bags don't hold.
ns.on("GET_ITEM_INFO_RECEIVED", function()
  if plan and plan.loading > 0 then
    ns.bagPlanChanged()
  end
end)
