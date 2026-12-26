-- In-game layer: what is in the character's bags now, for the bag plan
-- (Core/BagPlan.lua, ADR 0009). It reads each slot through C_Container and
-- says what the game knows of the stack: its item, count and binding,
-- whether it is in an equipment set, a quest's, unopened or conjured, and
-- whether the auction house or a merchant would take it. It only reads: no
-- item is ever moved, sold, used or deleted.
--
-- A slot whose item or count is secret, or whose item the client has not
-- loaded, is "loading": the plan says nothing of it. Anything else that is
-- secret or missing is nil, "can't tell", which the plan answers with a
-- look and never with a sale: nothing unknown is ever read as "no". Before
-- the client has loaded the bags, when they have no slot at all, there is
-- no plan.
--
-- The plan is built when something asks for it, never on a timer, and kept
-- until something it reads is known to have changed, and at most
-- PLAN_SECONDS. What tells of each:
-- - the stacks, and whether they are bound or unopened: BAG_UPDATE_DELAYED;
-- - the equipment sets: EQUIPMENT_SETS_CHANGED;
-- - the player's quests, taken, given up or handed in: QUEST_ACCEPTED,
--   QUEST_REMOVED and UNIT_QUEST_LOG_CHANGED, since a stack is a quest's
--   item only by the quest log;
-- - whether the character can disenchant: SPELLS_CHANGED;
-- - the keep list: ns.setItemKept;
-- - the item rules, the price source and every other choice that changes a
--   value, and item info that arrives: Game/Changes.lua;
-- - the player's sales: ns.onSalesChange;
-- - prices: Auctionator says when it has new ones
--   (Integrations/AuctionatorPrices.lua); other price addons read them at
--   the auction house, so its closing counts for them.
-- Whether the character is Self-Found is chosen when it is made, and the
-- client has no event for it: it is read with each plan, as are its level
-- and its professions, which change next to nothing about one.
--
-- For other modules:
--   ns.bagPlan() is the plan of the bags (BagPlan.plan), with freeSlots
--     and totalSlots of the ordinary bags, those that take any item; nil
--     before the client has loaded the bags or the saved variables.
--   ns.freeBagSlots() gives the free slots and the slots of the ordinary
--     bags, or nil when they can't be read.
--   ns.itemAdvice(link, bag, slot) is what the plan says of the stack in
--     that bag slot alone (BagPlan.judge), nil for a slot of the bank and
--     without a slot: a link alone doesn't say whether the stack is bound,
--     in an equipment set or a quest's.
--   ns.heldAdvice(link) is the line of advice on the item's stacks in the
--     bags, "In your bags, best: vendor" (BagPlan.heldText), or nil.
--   ns.adviceOnOne(link) is what the plan would say of one unbound unit of
--     an item that is nobody's yet, as a link in chat; its text reads "With
--     one of these" (BagPlan.judgeOne).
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
-- The last answer for a link, for a moment: a tooltip asks several times a
-- second while it is shown.
local ADVICE_SECONDS = 1
local lastAdvice -- { link, at, row }

-- The plan kept, when it was built, its stacks by bag and slot, and whether
-- the character could disenchant then.
local plan, planAt, stacksBySlot, planCanDisenchant
-- The player's finished auctions, and the duration they last posted for,
-- until the sales record changes.
local auctions, lastDuration
-- Whether an item is conjured, by item ID, once its tooltip said.
local conjuredItems = {}

function ns.onBagPlanChange(handler)
  table.insert(listeners, handler)
end

function ns.bagPlanChanged()
  plan, lastAdvice = nil, nil
  if not changePending then
    changePending = true
    C_Timer.After(CHANGE_DELAY, function()
      changePending = false
      ns.callEach(listeners)
    end)
  end
end

-- Calls a function of a game namespace that may be missing, or fail. True
-- and its first result; false when there is nothing to go by, as when that
-- is secret.
local function ask(namespace, name, ...)
  if type(namespace) ~= "table" or type(namespace[name]) ~= "function" then
    return false
  end
  local ok, first = pcall(namespace[name], ...)
  if not ok or isSecret(first) then
    return false
  end
  return true, first
end

-- As ask, for a function that says yes or no: true, false, or nil when it
-- can't be told.
local function askWhether(namespace, name, ...)
  local ok, answer = ask(namespace, name, ...)
  if ok and type(answer) == "boolean" then
    return answer
  end
  return nil
end

-- A field that is true or false, or nil when it is secret or neither.
local function whether(value)
  if isSecret(value) or type(value) ~= "boolean" then
    return nil
  end
  return value
end

-- Whether the character is Self-Found; nil when it can't be told. A client
-- without the question has no such characters.
local function isSelfFound()
  if type(C_PlayerInfo) ~= "table" or type(C_PlayerInfo.IsSelfFoundActive) ~= "function" then
    return false
  end
  return askWhether(C_PlayerInfo, "IsSelfFoundActive")
end

-- The free slots of a bag, and whether it takes any item: the backpack and
-- the equipped bags of no family. The reagent bag comes after
-- NUM_BAG_SLOTS; a quiver and a profession's bag have a family. Each nil
-- when it can't be told.
local function freeSlotsOf(bag)
  if type(C_Container.GetContainerNumFreeSlots) ~= "function" then
    return nil, nil
  end
  local ok, free, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
  if not ok then
    return nil, nil
  end
  local ordinary
  if bag > NUM_BAG_SLOTS then
    ordinary = false
  elseif not isSecret(family) then
    ordinary = family == nil or family == 0
  end
  if isSecret(free) or type(free) ~= "number" then
    free = nil
  end
  return free, ordinary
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
    if slots > 0 then
      local freeHere, ordinary = freeSlotsOf(bag)
      if ordinary == nil or (ordinary and not freeHere) then
        return nil
      elseif ordinary then
        free, total = free + freeHere, total + slots
      end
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
-- Nil when it can't be told, as when the client has no such string, or a
-- line of the tooltip is secret; what can't be told is asked again.
local function isConjured(bag, slot, link)
  local facts = ns.itemFacts.lookup(link)
  if not facts or not facts.itemID then
    return nil
  elseif facts.vendorValue > 0 then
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
  local conjured, unread = false, #data.lines == 0
  for _, line in ipairs(data.lines) do
    if isSecret(line) or isSecret(line.leftText) then
      unread = true
    elseif line.leftText == ITEM_CONJURED then
      conjured = true
    end
  end
  if unread and not conjured then
    return nil
  end
  conjuredItems[facts.itemID] = conjured
  return conjured
end

-- What a slot's item is to the player's quests: whether it is a quest's,
-- and whether it starts one; nil when the client can't say.
local function questInfo(bag, slot)
  local ok, info = ask(C_Container, "GetContainerItemQuestInfo", bag, slot)
  if not ok or type(info) ~= "table" or isSecret(info.questID) then
    return nil, nil
  end
  if info.questID == nil then
    return whether(info.isQuestItem), false
  end
  local isActive = whether(info.isActive)
  -- Kept either way: which of the two is only what the plan calls it.
  return true, isActive == false
end

-- A filled slot as the plan reads it (BagPlan.judge, BagPlan.plan), or nil
-- for an empty one.
--
-- hasNoValue is what the game's own bags show no price by: a stack no
-- merchant buys though its kind has a price. Unknown, the item's facts say.
local function readSlot(bag, slot, ordinary)
  local info = C_Container.GetContainerItemInfo(bag, slot)
  if not info then
    return nil
  end
  local entry = { bag = bag, slot = slot, ordinary = ordinary, count = 1 }
  if isSecret(info.hyperlink) or isSecret(info.stackCount)
    or type(info.hyperlink) ~= "string" or type(info.stackCount) ~= "number" then
    entry.loading = true
    -- Asking for it has its arrival told (Game/ItemFacts.lua).
    if not isSecret(info.itemID) and info.itemID then
      ns.itemInfo(info.itemID)
    end
    return entry
  end
  entry.link, entry.count = info.hyperlink, math.max(1, info.stackCount)
  entry.bound, entry.openable = whether(info.isBound), whether(info.hasLoot)
  entry.noValue = whether(info.hasNoValue) == true or nil
  entry.questItem, entry.startsQuest = questInfo(bag, slot)
  entry.inSet = askWhether(C_Container, "GetContainerItemEquipmentSetInfo", bag, slot)
  entry.conjured = isConjured(bag, slot, entry.link)
  return entry
end

-- Marks the unbound stacks the auction house wouldn't take, such as one with
-- charges used: `refused`. The game's bags ask the same of a stack wherever
-- it is right-clicked (ContainerFrame.lua), but whether the answer means
-- anything away from an auction house isn't known. So a "no" counts only
-- beside a "yes" to another stack, and changes an answer to a look at most.
local location = ItemLocation:CreateEmpty()

local function markRefused(slots)
  local refused, isAnyTaken = {}, false
  for _, entry in ipairs(slots) do
    if entry.bound == false and not entry.loading then
      location:SetBagAndSlot(entry.bag, entry.slot)
      local isTaken = askWhether(C_AuctionHouse, "IsSellItemValid", location, false)
      isAnyTaken = isAnyTaken or isTaken == true
      if isTaken == false then
        table.insert(refused, entry)
      end
    end
  end
  for _, entry in ipairs(isAnyTaken and refused or {}) do
    entry.refused = true
  end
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
    local _, ordinary = freeSlotsOf(bag)
    for slot = 1, count do
      local entry = readSlot(bag, slot, ordinary)
      if entry then
        table.insert(slots, entry)
      end
    end
  end
  markRefused(slots)
  return slots
end

-- Whether the character can disenchant; nil when it can't be told.
local function canDisenchant()
  return askWhether(C_SpellBook, "ContainsAnyDisenchantSpell")
end

-- The character's level; nil when it can't be told.
local function level()
  local value = UnitLevel("player")
  return not isSecret(value) and type(value) == "number" and value or nil
end

-- The character's professions, { [skill line ID] = true }, read as the
-- game's professions book does (Blizzard_ProfessionsBook/Camelot): the
-- seventh thing GetProfessionInfo says is the skill line.
local function professions()
  local known = {}
  if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
    return known
  end
  for _, index in pairs({ GetProfessions() }) do
    local skillLine = not isSecret(index) and select(7, GetProfessionInfo(index)) or nil
    if not isSecret(skillLine) and type(skillLine) == "number" then
      known[skillLine] = true
    end
  end
  return known
end

-- What the plan judges items in (BagPlan.judge).
local function judgeContext()
  if not auctions and ns.sales then
    auctions, lastDuration = ns.sales:auctionRecord()
  end
  return {
    valuation = ns.tracker:planContext(),
    kept = ns.db.keepItems,
    auctions = auctions,
    lastDuration = lastDuration,
    canDisenchant = canDisenchant(),
    selfFound = isSelfFound(),
    level = level(),
    professions = professions(),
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
  local context = judgeContext()
  plan, planAt, stacksBySlot, planCanDisenchant = BagPlan.plan(slots, context), now, {}, context.canDisenchant
  plan.freeSlots, plan.totalSlots = ns.freeBagSlots()
  for _, row in ipairs(plan.rows) do
    for index, entry in ipairs(row.slots) do
      stacksBySlot[entry.bag] = stacksBySlot[entry.bag] or {}
      stacksBySlot[entry.bag][entry.slot] = row.stacks[index]
    end
  end
  return plan
end

function ns.itemAdvice(link, bag, slot)
  if not bag or not slot or not ns.bagPlan() then
    return nil
  end
  local stack = stacksBySlot[bag] and stacksBySlot[bag][slot]
  return stack and stack.itemID == ns.ItemLinks.itemID(link) and stack or nil
end

function ns.heldAdvice(link)
  local current = ns.bagPlan()
  return current and BagPlan.heldText(current, link, ns.shortMoneyText)
end

function ns.adviceOnOne(link)
  if not ns.tracker then
    return nil
  end
  local now = GetTime()
  if not lastAdvice or lastAdvice.link ~= link or now - lastAdvice.at > ADVICE_SECONDS then
    lastAdvice = { link = link, at = now, row = BagPlan.judgeOne(link, judgeContext()) }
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
  local _, link = ns.itemInfo(itemID)
  ns.print(("%s: %s"):format(link or ("Item %d"):format(itemID),
    kept and "on your keep list from now on." or "no longer on your keep list."))
  ns.bagPlanChanged()
  ns.changed("kept")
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
-- An item just put in a set is one to keep.
ns.on("EQUIPMENT_SETS_CHANGED", ns.bagPlanChanged)

-- The bags don't change when a quest that wants what is in them does. The
-- first and the last are what the game's own bags mark quest items by.
ns.on("QUEST_ACCEPTED", ns.bagPlanChanged)
ns.on("QUEST_REMOVED", ns.bagPlanChanged)
ns.on("UNIT_QUEST_LOG_CHANGED", function(unit)
  if not isSecret(unit) and unit == "player" then
    ns.bagPlanChanged()
  end
end)

-- It comes for any spell, and at every loading screen.
ns.on("SPELLS_CHANGED", function()
  if plan and canDisenchant() ~= planCanDisenchant then
    ns.bagPlanChanged()
  end
end)

ns.onWindow(function(window, isOpen)
  if window == "auction" and not isOpen then
    ns.bagPlanChanged()
  end
end)

-- Item info matters only while a stack waits for it.
ns.onChange(function(changes)
  if changes.values or (changes.info and plan and plan.waitsForInfo) then
    ns.bagPlanChanged()
  end
end)

ns.onSalesChange(function()
  auctions, lastDuration = nil, nil
  ns.bagPlanChanged()
end)
