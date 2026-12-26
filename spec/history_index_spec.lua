-- What the tracker keeps of the history between reads (Core/HistoryIndex.lua,
-- Core/LootIndex.lua, Core/ItemIndex.lua) against the same worked out afresh:
-- random play over several sessions, characters, logins and months, with
-- sessions deleted, re-priced and corrected in between, and some kept only once
-- the gold of their quest was told. Every so often each answer that comes
-- from an index must be the one a tracker built anew on the same saved state
-- gives.
local support = require("spec.support.outcomes")
local salesSupport = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local SEEDS, STEPS = 20, 120
local START, DAY = 1797000000, 86400
local MAIN, ALT = "Farmer-Realm", "Banker-Realm"
local ZONES = { "Westfall", "Felwood", "Winterspring" }
local MOBS, NODES = { 116, 6, 7032 }, { 1731, 1618 }

-- One item of two versions, one no price is known for at first, and one no
-- merchant buys.
local function version(suffix, name)
  return ("|cff1eff00|Hitem:15210:::::::%d::60:::::::::|h[Raider Shortsword %s]|h|r"):format(suffix, name)
end
local LINKS = {
  trackerSupport.itemLink(2589, "Linen Cloth"), trackerSupport.itemLink(2770, "Copper Ore"),
  trackerSupport.itemLink(14047, "Runecloth"), version(5, "of the Owl"), version(6, "of the Bear"),
}
local ITEM_IDS = { 2589, 2770, 14047, 15210 }

local function oneOf(list)
  return list[math.random(#list)]
end

local function newWorld(game, character)
  return support.new({
    clock = game.clock, savedState = game.saved, character = character, itemFacts = game.facts,
    priceSource = game.prices,
  })
end

local function newGame()
  local facts = {}
  for index, link in ipairs(LINKS) do
    facts[link] = {
      itemID = tonumber(link:match("item:(%d+)")), quality = 2, soulbound = false,
      vendorValue = index == 3 and 0 or index * 7,
    }
  end
  local game = {
    clock = trackerSupport.fakeClock(START), saved = {}, spawn = 0, facts = trackerSupport.fakeItemFacts(facts),
    prices = trackerSupport.fakePriceSource(), character = MAIN,
  }
  game.world = newWorld(game, MAIN)
  return game
end

local steps = {}

local function pass(game, seconds)
  game.clock.set(game.clock.now() + seconds)
end

local function loot(game, link, units)
  game.world.tracker:chatLine("loot", units == 1 and "You receive loot: " .. link
    or ("You receive loot: %sx%d"):format(link, units))
end

local function open(game, kind, id, how)
  game.spawn = game.spawn + 1
  local guid, link, units = ("%s-0-5250-0-1429-%d-%d"):format(kind, id, game.spawn), oneOf(LINKS), math.random(1, 3)
  local isEmpty = math.random(5) == 1
  game.world.tracker:lootSources(how, { { guid = guid, link = not isEmpty and link or nil, coin = isEmpty or nil,
    quantity = units } })
  if not isEmpty then
    loot(game, link, units)
  end
end

function steps.start(game)
  if not game.world.tracker:currentSession() then
    game.world.tracker:start(math.random(6) > 1 and oneOf(ZONES) or nil)
  end
end

function steps.farm(game)
  steps.start(game)
  for _ = 1, math.random(1, 30) do
    pass(game, math.random(5, 90))
    if math.random(4) == 1 then
      open(game, "GameObject", oneOf(NODES), "mining")
    else
      open(game, "Creature", oneOf(MOBS))
    end
  end
  if math.random(3) == 1 then
    steps.buy(game)
  end
end

function steps.roll(game)
  loot(game, oneOf(LINKS), math.random(1, 5))
end

-- A window read, and its loot told only once the session has stopped.
function steps.lateLoot(game)
  local tracker, link = game.world.tracker, oneOf(LINKS)
  game.spawn = game.spawn + 1
  local guid = ("Creature-0-5250-0-1429-%d-%d"):format(oneOf(MOBS), game.spawn)
  tracker:lootSources(nil, { { guid = guid, link = link, quantity = 1 } })
  steps.stop(game)
  loot(game, link, 1)
end

function steps.buy(game)
  game.world.tracker:spent("merchant", math.random(100, 90000), nil, oneOf(ITEM_IDS))
end

function steps.stop(game)
  if game.world.tracker:currentSession() then
    game.world.tracker:stop()
    pass(game, math.random(0, 600))
  end
end

function steps.discard(game)
  if game.world.tracker:currentSession() and math.random(3) == 1 then
    game.world.tracker:discard()
  end
end

function steps.aside(game)
  if game.world.tracker:sessionAside() then
    game.world.tracker:back()
  else
    game.world.tracker:aside()
  end
end

function steps.stopAside(game)
  if game.world.tracker:sessionAside() then
    game.world.tracker:stopAside()
  end
end

local function keys(game)
  local list = {}
  for index, row in ipairs(game.world.tracker:history()) do
    list[index] = row.key
  end
  return list
end

-- Calls change(key) with a stopped session's, as a rule one of the newest.
local function withStopped(game, change)
  local all = keys(game)
  if #all > 0 then
    change(all[math.random(2) == 1 and math.random(math.min(2, #all)) or math.random(#all)])
  end
end

function steps.delete(game)
  withStopped(game, function(key) game.world.tracker:deleteSession(key) end)
end

function steps.deleteOld(game)
  local all, old = keys(game), {}
  if math.random(3) == 1 then
    for index = math.random(2, 12), #all do
      table.insert(old, all[index])
    end
    game.world.tracker:deleteSessions(old)
  end
end

-- A session with nothing in it, kept after all as its quest's gold is told
-- once another, or one more like it, has stopped since.
function steps.lateQuest(game)
  local tracker = game.world.tracker
  if tracker:currentSession() then
    return
  end
  local owners = {}
  for index = 1, math.random(3) do
    tracker:start(oneOf(ZONES))
    owners[index] = tracker:moneyOwner()
    pass(game, math.random(1, 5))
    tracker:stop()
  end
  if math.random(4) > 1 then
    steps.start(game)
    loot(game, oneOf(LINKS), 2)
    tracker:stop()
  end
  if math.random(3) == 1 then
    steps.delete(game)
  end
  local before = #game.saved.history
  local newest = game.saved.history[before]
  for _, owner in ipairs(owners) do
    tracker:otherMoney("quest", math.random(1, 900), owner)
  end
  if #game.saved.history > before and newest and game.saved.history[#game.saved.history] == newest then
    game.keptLate = (game.keptLate or 0) + 1
  end
  -- Sometimes one more goes before anything is read.
  if math.random(2) == 1 then
    steps.delete(game)
  end
end

function steps.reprice(game)
  withStopped(game, function(key) game.world.tracker:reprice(key) end)
end

function steps.zone(game)
  withStopped(game, function(key) game.world.tracker:setZone(oneOf(ZONES), key) end)
end

function steps.note(game)
  withStopped(game, function(key) game.world.tracker:setStoredNote(key, "farmed") end)
end

function steps.leaveOut(game)
  withStopped(game, function(key)
    local purchase = (game.world.tracker:sessionDetail(key).purchases or {})[1]
    if purchase then
      game.world.tracker:leaveOutPurchase(key, purchase, not purchase.leftOut)
    end
  end)
end

function steps.price(game)
  -- One in six is absurd, so that sessions are in doubt (Core/PriceDoubt.lua).
  game.prices.set(oneOf(LINKS), math.random(6) == 1 and math.random(10, 90) * 1000000 or math.random(1, 20000), 0)
  game.world.tracker:refresh()
end

function steps.accept(game)
  game.world.tracker:acceptPrice(oneOf(ITEM_IDS), math.random(1, 90) * 100000)
end

function steps.rule(game)
  game.world.tracker:setItemRule(oneOf(ITEM_IDS), oneOf({
    false, { kind = "vendor" }, { kind = "ignore" }, { kind = "fixed", copper = 500 },
    { kind = "realised", percent = 60 },
  }) or nil)
end

function steps.leave(game)
  game.world.outcomes:left({
    kind = oneOf({ "destroyed", "used", "vendored" }), character = game.character, itemID = oneOf(ITEM_IDS),
    units = math.random(1, 6), copper = 60,
  })
end

function steps.post(game)
  salesSupport.postNow(game.world.sales,
    salesSupport.post(game.character, 2589, "Linen Cloth", math.random(1, 8), 100))
end

function steps.sell(game)
  local units = math.random(1, 4)
  salesSupport.collect(game.world.sales, game.character, salesSupport.saleMail("Linen Cloth", units, units * 100))
end

function steps.bags(game)
  local items = {}
  for _, itemID in ipairs(ITEM_IDS) do
    items[itemID] = math.random(0, 30)
  end
  support.bags(game.world, game.character, items)
end

function steps.months(game)
  if math.random(4) == 1 then
    pass(game, math.random(1, 91) * DAY)
    game.world.sales:prune()
    game.world.outcomes:prune()
  end
end

function steps.login(game)
  if math.random(3) == 1 then
    game.world.tracker:gameUnloading()
    pass(game, math.random(60, DAY))
    game.character = oneOf({ MAIN, MAIN, ALT })
    game.world = newWorld(game, game.character)
    game.world.tracker:gameLoaded(math.random(2) == 1 and "reload" or "login")
    if math.random(2) == 1 then
      game.world.tracker:readHistory()
    end
  end
end

local NAMES = {}
for name in pairs(steps) do
  table.insert(NAMES, name)
end
table.sort(NAMES)

-- Every answer an index is behind, by name.
local function answers(world)
  local tracker, all = world.tracker, {}
  local since = START + 45 * DAY
  -- As the Items section does before it asks.
  tracker:readItems()
  for _, itemID in ipairs(ITEM_IDS) do
    all["prices " .. itemID] = tracker:priceHistory(itemID)
    all["earlier " .. itemID] = tracker:earlierValues(itemID)
    all["page " .. itemID] = tracker:itemPage(itemID, nil, 5)
    for _, character in ipairs({ MAIN, ALT }) do
      all["looted " .. itemID .. character] = tracker:sessionsThatLooted(character, itemID)
      all["looted since " .. itemID .. character] = tracker:sessionsThatLooted(character, itemID, since)
    end
  end
  for _, character in ipairs({ false, MAIN, ALT }) do
    local name = tostring(character)
    all["records " .. name] = tracker:records(character or nil)
    all["mobs " .. name] = tracker:mobStats(character or nil)
    all["nodes " .. name] = tracker:nodeStats(character or nil)
    all["mobs since " .. name] = tracker:mobStats(character or nil, since)
    all["nodes since " .. name] = tracker:nodeStats(character or nil, since)
    all["zones " .. name] = tracker:zoneStats(character or nil)
    all["zones today " .. name] = tracker:zoneTodayValues(character or nil)
  end
  all.farm = tracker:farmList()
  all.items = tracker:searchItems("")
  for index, row in ipairs(tracker:history()) do
    if index <= 3 then
      all["beaten " .. index] = tracker:recordsBeaten(row.key)
    end
    if index <= 6 then
      all["outcomes " .. index] = support.figures(world, tracker:sessionDetail(row.key)) or "none"
    end
  end
  return all
end

describe("what is kept of the history", function()
  it("is what the whole history says, whatever became of it", function()
    local sessions, beaten, toCheck, keptLate = 0, 0, 0, 0
    for seed = 1, SEEDS do
      math.randomseed(seed)
      local game = newGame()
      for step = 1, STEPS do
        pass(game, math.random(0, 300))
        -- Farming and stopping come up most, so that there is a history.
        local name = oneOf({ "farm", "farm", "stop", "lateQuest", oneOf(NAMES), oneOf(NAMES), oneOf(NAMES) })
        steps[name](game)
        -- Not after every step: several things may happen between two reads.
        if math.random(4) == 1 or step == STEPS then
          local kept, afresh = answers(game.world), answers(newWorld(game, game.character))
          for what, answer in pairs(afresh) do
            assert.are.same(answer, kept[what], ("seed %d, step %d (%s): %s"):format(seed, step, name, what))
          end
          sessions, beaten = math.max(sessions, #game.saved.history), beaten + #(kept["beaten 1"] or {})
          for _, row in ipairs(kept["mobs false"]) do
            toCheck = math.max(toCheck, row.toCheck)
          end
        end
      end
      keptLate = keptLate + (game.keptLate or 0)
    end
    -- The play got somewhere.
    assert.is_true(sessions > 15 and beaten > 10 and toCheck > 2 and keptLate > 5,
      ("%d sessions, %d records beaten, %d to check, %d kept late"):format(sessions, beaten, toCheck, keptLate))
  end)

  it("reads only the session that joined, and all of them again once one is gone", function()
    local ns = trackerSupport.loadCore()
    local added = {}
    local index = ns.HistoryIndex.new(function() return { sum = 0 } end, function(data, stored)
      table.insert(added, stored.value)
      data.sum = data.sum + stored.value
    end)
    local history = { { value = 1 }, { value = 2 }, { value = 4 } }
    assert.are.equal(7, index:read(history).sum)
    assert.are.equal(7, index:read(history).sum)
    table.insert(history, { value = 8 })
    assert.are.equal(15, index:read(history).sum)
    assert.are.same({ 1, 2, 4, 8 }, added)

    -- One gone and another stopped: as many as before.
    table.remove(history, 2)
    table.insert(history, { value = 16 })
    assert.are.equal(29, index:read(history).sum)
    assert.are.equal(13, index:read(history, 3).sum)
    assert.are.equal(0, index:read({}).sum)
  end)

  it("lets sessions go before they leave the history, or reads it all again", function()
    local ns = trackerSupport.loadCore()
    for _, canRemove in ipairs({ true, false }) do
      local reads = 0
      local index = ns.HistoryIndex.new(function() return {} end, function(data, stored)
        reads = reads + 1
        data[stored] = true
      end, canRemove and function(data, gone)
        for stored in pairs(gone) do
          data[stored] = nil
        end
      end or nil)
      local a, b, c, d = { "a" }, { "b" }, { "c" }, { "d" }
      -- Nothing read yet, so nothing to let go.
      index:leave({ a, b }, { [a] = true })
      index:read({ a, b, c })
      -- None of these was read, and one of them isn't there at all.
      index:leave({ a, b, c, d }, { [d] = true, [{}] = true })
      index:leave({ a, b, c }, {})
      index:read({ a, b, c })
      assert.are.equal(3, reads)
      index:leave({ a, b, c }, { [a] = true, [c] = true })
      assert.are.same({ [b] = true }, index:read({ b }))
      assert.are.equal(canRemove and 3 or 4, reads)
      assert.are.same({ [b] = true, [d] = true }, index:read({ b, d }))
      -- One that stopped since is not read yet when it goes.
      index:leave({ b, d, c }, { [c] = true })
      index:leave({ b, d }, { [b] = true, [d] = true })
      assert.are.same({}, index:read({}))
      assert.are.same({ [a] = true }, index:read({ a }))
    end
  end)

  -- One more joins before the last, and the first goes: as many as before, and
  -- the same one last.
  it("knows a session kept late though another is deleted before it is read", function()
    local clock = trackerSupport.fakeClock(START)
    local tracker = trackerSupport.newTracker({ clock = clock })
    local function play(hasLoot)
      tracker:start("Westfall")
      local owner = tracker:moneyOwner()
      if hasLoot then
        tracker:chatLine("loot", "You receive loot: " .. LINKS[1])
      end
      clock.set(clock.now() + 2)
      return tracker:stop().key, owner
    end
    local first = play(true)
    local _, owner = play(false)
    play(true)
    assert.are.equal(2, #tracker:sessionsThatLooted("Farmer-Realm", 2589))
    tracker:otherMoney("quest", 50, owner)
    tracker:deleteSession(first)
    assert.are.equal(2, #tracker:history())
    assert.are.equal(1, #tracker:sessionsThatLooted("Farmer-Realm", 2589))
    assert.are.equal(1, #tracker:priceHistory(2589))
  end)

  -- What a delete costs: with a long history, reading it all again is a frame
  -- the player feels.
  it("is not read again for a session deleted, or one kept late", function()
    local ns = trackerSupport.loadCore()
    local reads, add = 0, ns.LootIndex.add
    ns.LootIndex.add = function(...)
      reads = reads + 1
      return add(...)
    end
    local clock = trackerSupport.fakeClock(START)
    local tracker = trackerSupport.newTracker({ core = ns, clock = clock })
    -- Each stopped session's key, and whose its money is.
    local function play(hasLoot)
      tracker:start("Westfall")
      local owner = tracker:moneyOwner()
      if hasLoot then
        tracker:chatLine("loot", "You receive loot: " .. LINKS[1])
      end
      clock.set(clock.now() + 2)
      return tracker:stop().key, owner
    end
    -- How many sessions are read to know what looted the item, `count` of them.
    local function readsFor(count)
      reads = 0
      assert.are.equal(count, #tracker:sessionsThatLooted("Farmer-Realm", 2589))
      return reads
    end
    local all = {}
    for index = 1, 10 do
      all[index] = play(true)
    end
    assert.are.equal(10, readsFor(10))

    tracker:deleteSession(all[4])
    assert.are.equal(0, readsFor(9))
    tracker:deleteSessions({ all[1], all[7], all[10] })
    assert.are.equal(0, readsFor(6))
    tracker:deleteSessions({ "no such key" })
    assert.are.equal(0, readsFor(6))

    -- Kept late as the newest, it is read alone; before another, with that one.
    local _, owner = play(false)
    tracker:otherMoney("quest", 50, owner)
    assert.are.equal(1, readsFor(6))
    _, owner = play(false)
    play(true)
    assert.are.equal(1, readsFor(7))
    tracker:otherMoney("quest", 50, owner)
    assert.are.equal(2, readsFor(7))
  end)

  -- Every refresh asks for them, also of an item that never had one.
  it("looks for an item's earlier AH values only in the sessions stopped since", function()
    local ns = trackerSupport.loadCore()
    local looked, valueIn = 0, ns.PriceDoubt.valueIn
    ns.PriceDoubt.valueIn = function(...)
      looked = looked + 1
      return valueIn(...)
    end
    local clock, prices = trackerSupport.fakeClock(START), trackerSupport.fakePriceSource()
    local tracker = trackerSupport.newTracker({
      core = ns, clock = clock, priceSource = prices,
      itemFacts = trackerSupport.fakeItemFacts({
        [LINKS[1]] = { itemID = 2589, quality = 1, soulbound = false, vendorValue = 13 },
      }),
    })
    -- A session with the item at `copper` on the AH, or at its vendor value.
    local function play(copper)
      prices.set(LINKS[1], copper, copper and 0)
      tracker:start("Westfall")
      tracker:chatLine("loot", "You receive loot: " .. LINKS[1])
      clock.set(clock.now() + 100)
      return tracker:stop().key
    end
    -- What they are, asked twice, and how many sessions were looked at.
    local function ask()
      looked = 0
      tracker:earlierValues(2589)
      local first, earlier = looked, tracker:earlierValues(2589)
      assert.are.equal(first, looked)
      return { earlier.highest or false, earlier.count or 0, looked }
    end
    local cheap = {}
    for index = 1, 20 do
      cheap[index] = play(nil)
    end
    ask()
    local dear = play(900)
    assert.are.same({ 900, 1, 1 }, ask())
    -- One without an AH value goes: the others say what they said, and as many
    -- sessions as before are not the same ones.
    tracker:deleteSession(cheap[3])
    assert.are.same({ 900, 1, 0 }, ask())
    tracker:deleteSession(cheap[4])
    play(50)
    assert.are.same({ 900, 2, 1 }, ask())
    for copper = 101, 108 do
      play(copper)
    end
    assert.are.equal(900, ask()[1])
    play(110)
    -- The latest 10 now, without the dear one.
    assert.are.same({ 110, 10 }, { unpack(ask(), 1, 2) })
    local newest = play(120)
    assert.are.equal(120, ask()[1])
    -- With the newest gone, and another, the dear one is among them again.
    tracker:deleteSessions({ newest, tracker:history()[2].key })
    assert.are.same({ 900, 10 }, { unpack(ask(), 1, 2) })
    prices.set(LINKS[1], 95, 0)
    tracker:reprice(dear)
    assert.are.same({ 108, 10 }, { unpack(ask(), 1, 2) })
  end)

  it("keeps the loot index over an edit, and takes a deleted session out of it", function()
    local ns = trackerSupport.loadCore()
    local owl, bear = LINKS[4], LINKS[5]
    local function stored(items, consumed)
      local session = { items = {}, consumed = {} }
      for link, quantity in pairs(items) do
        session.items[link] = { quantity = quantity, itemValue = 1 }
      end
      for _, link in ipairs(consumed or {}) do
        session.consumed[link] = { quantity = 1, itemValue = 1 }
      end
      return session
    end
    local history = {
      stored({ [owl] = 1, [bear] = 2 }), stored({ [bear] = 3 }, { owl, bear, LINKS[1] }), stored({ [LINKS[1]] = 4 }),
    }
    for goes = 0, #history do
      local index, afresh = ns.LootIndex.new(), ns.LootIndex.new()
      for position, session in ipairs(history) do
        ns.LootIndex.add(index, session)
        if position ~= goes then
          ns.LootIndex.add(afresh, session)
        end
      end
      ns.LootIndex.remove(index, { [history[goes] or {}] = true })
      assert.are.same(afresh.byItem, index.byItem)
    end
    local index = ns.LootIndex.new()
    ns.LootIndex.add(index, history[2])
    assert.are.same({ count = 1, sessions = { history[2] }, quantities = { 3 },
      links = { index.byItem[15210].links[1] } }, index.byItem[15210])
    -- Bear, which it looted, once, though it used one too.
    assert.are.equal(2, #index.byItem[15210].links[1])
    assert.are.equal(0, index.byItem[2589].quantities[1])
  end)

  it("is worked out again after an error, not kept half done", function()
    local ns = trackerSupport.loadCore()
    local isBroken = true
    local index = ns.HistoryIndex.new(function() return {} end, function(data, stored)
      assert(not (isBroken and stored == "b"))
      table.insert(data, stored)
    end)
    assert.has_error(function() index:read({ "a", "b" }) end)
    isBroken = false
    assert.are.same({ "a", "b" }, index:read({ "a", "b" }))
  end)
end)
