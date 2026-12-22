local support = require("spec.support.tracker")

local SILK = support.itemLink(4306, "Silk Cloth")
local LINEN = support.itemLink(2589, "Linen Cloth")
local LOTUS = support.itemLink(13468, "Black Lotus", "ff1eff00")
local POTION = support.itemLink(929, "Healing Potion")

-- A white item worth `vendorValue` copper at a vendor.
local function vendorItem(itemID, vendorValue)
  return { itemID = itemID, quality = 1, soulbound = false, vendorValue = vendorValue }
end

local function itemFacts()
  return support.fakeItemFacts({
    [SILK] = vendorItem(4306, 37),
    [LINEN] = vendorItem(2589, 13),
    [LOTUS] = vendorItem(13468, 500),
    [POTION] = vendorItem(929, 25),
  })
end

local function loot(tracker, link, quantity)
  tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and quantity > 1 and ("x" .. quantity) or ""))
end

-- The keys of a table, sorted, as a list.
local function keysOf(t)
  local keys = {}
  for key in pairs(t) do
    table.insert(keys, key)
  end
  table.sort(keys)
  return keys
end

-- A tracker with one session started in Westfall at 1000 that has looted
-- coin, silk and linen, spent on a repair and drunk a potion, 30 minutes
-- in. Returns the tracker, its ports and the clock.
local function farming(ports)
  ports = ports or {}
  local clock = support.fakeClock(1000)
  ports.clock = clock
  ports.itemFacts = ports.itemFacts or itemFacts()
  local tracker, built = support.newTracker(ports)
  tracker:start("Westfall")
  tracker:chatLine("coin", "You loot 2 Silver")
  loot(tracker, SILK, 3)
  loot(tracker, LINEN, 10)
  tracker:spent("repair", 150)
  tracker:consumed(POTION, 1)
  clock.set(1000 + 1800)
  return tracker, built, clock
end

-- tracker:currentDetail(), what the Session section shows (spec #47).
describe("the current session's detail", function()
  it("is shaped like a stopped session's detail, with what only a current session has", function()
    local tracker = farming()
    local current = tracker:currentDetail()
    tracker:stop()
    local stopped = tracker:sessionDetail(tracker:history()[1].key)

    local expected = keysOf(stopped)
    table.insert(expected, "current")
    table.insert(expected, "lootOrder")
    table.insert(expected, "state")
    table.sort(expected)
    local without = {}
    for _, key in ipairs(expected) do
      if key ~= "key" and key ~= "stoppedAt" then
        table.insert(without, key)
      end
    end
    assert.are.same(without, keysOf(current))
    assert.are.same(keysOf(stopped.items[1]), keysOf(current.items[1]))
    assert.are.same(keysOf(stopped.consumed[1]), keysOf(current.consumed[1]))
    assert.are.same(stopped.spending, current.spending)
  end)

  it("gives the figures, items, consumables used and spending a stop now would keep", function()
    local tracker = farming()
    local current = tracker:currentDetail()
    local stopped = tracker:stop()

    for _, key in ipairs({
      "character", "startZone", "startedAt", "activeTime", "rawGold", "lootedItemValue", "total", "gph",
      "unreadableLines", "spent", "consumedValue", "net", "netGph", "topDropValue", "gphWithoutTop",
    }) do
      assert.are.equal(stopped[key], current[key], key)
    end
    assert.are.same(stopped.items, current.items)
    assert.are.same(stopped.consumed, current.consumed)
    assert.are.same(stopped.spending, current.spending)
    assert.are.equal(1800, current.activeTime)
    assert.are.equal(200 + 3 * 37 + 10 * 13, current.total)
  end)

  it("has no key and no stop time, says it is current and gives its state", function()
    local tracker = farming()

    local running = tracker:currentDetail()
    tracker:pause()
    local paused = tracker:currentDetail()

    assert.is_nil(running.key)
    assert.is_nil(running.stoppedAt)
    assert.is_true(running.current)
    assert.are.equal("running", running.state)
    assert.are.equal("paused", paused.state)
  end)

  it("follows the session as it goes on", function()
    local tracker, _, clock = farming()
    local before = tracker:currentDetail()

    loot(tracker, LOTUS)
    clock.set(1000 + 3600)
    local after = tracker:currentDetail()

    assert.are.equal(2, #before.items)
    assert.are.equal(3, #after.items)
    assert.are.equal(3600, after.activeTime)
    assert.are.equal(LOTUS, after.items[1].link)
  end)

  it("gives the order items were last looted in, a later loot higher", function()
    local tracker = farming()
    loot(tracker, LOTUS)
    loot(tracker, SILK)

    local order = tracker:currentDetail().lootOrder

    assert.is_true(order[SILK] > order[LOTUS])
    assert.is_true(order[LOTUS] > order[LINEN])
    assert.are.same(keysOf({ [LINEN] = 1, [LOTUS] = 1, [SILK] = 1 }), keysOf(order))
  end)

  it("lists items newest looted first, as the Session section can", function()
    local tracker = farming()
    loot(tracker, LOTUS)
    loot(tracker, LINEN)
    local detail = tracker:currentDetail()
    local StoredSession = support.loadCore().StoredSession

    local newest = StoredSession.newestFirst(detail.items, detail.lootOrder)

    assert.are.same({ LINEN, LOTUS, SILK }, { newest[1].link, newest[2].link, newest[3].link })
    assert.are.same({ LOTUS, LINEN, SILK }, { detail.items[1].link, detail.items[2].link, detail.items[3].link })
  end)

  it("lists items of equal loot order by value when newest first", function()
    local StoredSession = support.loadCore().StoredSession
    local items = {
      { link = "b", value = 5 }, { link = "a", value = 5 }, { link = "c", value = 9 }, { link = "d", value = 1 },
    }

    local newest = StoredSession.newestFirst(items, { d = 1 })

    assert.are.same({ "d", "c", "a", "b" }, { newest[1].link, newest[2].link, newest[3].link, newest[4].link })
  end)

  it("orders items of a session started before the loot order was kept as looted first", function()
    local savedState = {}
    local tracker = farming({ savedState = savedState })
    local session = savedState.currentSessions["Farmer-Realm"]
    session.lootOrder, session.lootCount = nil, nil

    local order = tracker:currentDetail().lootOrder
    loot(tracker, LINEN)
    local later = tracker:currentDetail().lootOrder

    assert.are.same({ [SILK] = 0, [LINEN] = 0 }, order)
    assert.is_true(later[LINEN] > later[SILK])
  end)

  it("is a copy: changing it changes neither the session nor a later detail", function()
    local tracker = farming()
    local detail = tracker:currentDetail()

    detail.items[1].quantity = 999
    detail.rawGold = 0

    local again = tracker:currentDetail()
    assert.are_not.equal(999, again.items[1].quantity)
    assert.are.equal(200, again.rawGold)
  end)

  it("is nil, with a reason, when there is no session", function()
    local tracker = support.newTracker()

    local detail, reason = tracker:currentDetail()

    assert.is_nil(detail)
    assert.are.equal("There is no session.", reason)
  end)
end)

-- tracker:discard(), /kz discard and the Session section's Discard
-- (spec #47).
describe("discarding the session", function()
  it("ends a running session without keeping it in the history", function()
    local tracker = farming()

    assert.is_true(tracker:discard())

    assert.is_nil(tracker:currentSession())
    assert.are.same({}, tracker:history())
    assert.are.equal("none", tracker:frameFigures().state)
  end)

  it("ends a paused session without keeping it", function()
    local tracker = farming()
    tracker:pause()

    assert.is_true(tracker:discard())

    assert.is_nil(tracker:currentSession())
    assert.are.same({}, tracker:history())
  end)

  it("refuses with no session", function()
    local tracker = support.newTracker()

    local ok, reason = tracker:discard()

    assert.is_nil(ok)
    assert.are.equal("There is no session to discard.", reason)
  end)

  it("leaves the history, the item rules and the other characters' sessions as they were", function()
    local savedState = {}
    local tracker, _, clock = farming({ savedState = savedState })
    tracker:stop()
    tracker:setItemRule(4306, { kind = "fixed", copper = 500 })
    local other = support.newTracker({ savedState = savedState, clock = clock, character = "Alt-Realm" })
    other:start("Duskwood")
    tracker:start("Elwynn Forest")
    loot(tracker, SILK)
    local history = tracker:history()

    tracker:discard()

    assert.are.same(history, tracker:history())
    assert.are.same({ kind = "fixed", copper = 500 }, tracker:itemRule(4306))
    assert.are.equal("Duskwood", other:currentSession().startZone)
  end)

  it("lets a new session start at once, counting from nothing", function()
    local tracker = farming()
    tracker:discard()

    assert.is_true(tracker:start("Elwynn Forest"))

    local detail = tracker:currentDetail()
    assert.are.equal(0, detail.rawGold)
    assert.are.same({}, detail.items)
    assert.are.equal("Elwynn Forest", detail.startZone)
  end)

  it("is kept in saved state", function()
    local savedState = {}
    local tracker = farming({ savedState = savedState })

    tracker:discard()

    assert.is_nil(support.newTracker({ savedState = savedState }):currentSession())
  end)
end)

-- tracker:setNote(text) and tracker:setStoredNote(key, text), from the
-- Session section, the session detail and /kz note (spec #47).
describe("a session note", function()
  it("is set on the current session and shown in its detail", function()
    local tracker = farming()

    local ok, note = tracker:setNote("Harvest Golems, cloth")

    assert.is_true(ok)
    assert.are.equal("Harvest Golems, cloth", note)
    assert.are.equal("Harvest Golems, cloth", tracker:currentDetail().note)
  end)

  it("goes to the session it was typed for, stopped or not, and never to another", function()
    local tracker = farming()
    local id = tracker:currentId()
    local stopped = tracker:stop()
    tracker:start("Felwood")

    assert.is_true((tracker:setNote("Golems", id)))
    assert.are.equal("Golems", tracker:sessionDetail(stopped.key).note)
    assert.is_nil(tracker:currentDetail().note)
    assert.is_true((tracker:setNote("Felwood herbs", tracker:currentId())))

    id = tracker:currentId()
    tracker:discard()
    local ok, reason = tracker:setNote("Lost", id)
    assert.is_nil(ok)
    assert.are.equal("That session is gone, so your note wasn't kept.", reason)
    tracker:playAs("Another-Realm")
    assert.is_nil((tracker:setNote("Not another character's", stopped.id)))
    assert.are.equal("Golems", tracker:sessionDetail(stopped.key).note)
  end)

  it("is cleared by empty text, white space alone or nil", function()
    local tracker = farming()
    for _, text in ipairs({ "", "   ", false }) do
      tracker:setNote("Golems")

      local ok, note = tracker:setNote(text or nil)

      assert.is_true(ok)
      assert.is_nil(note)
      assert.is_nil(tracker:currentDetail().note)
    end
  end)

  it("is trimmed, its white space runs made one space", function()
    local tracker = farming()

    local _, note = tracker:setNote("  Golems \n and   cloth  ")

    assert.are.equal("Golems and cloth", note)
  end)

  it("is cut to 60 characters", function()
    local tracker = farming()

    local _, note = tracker:setNote(("abcdefghij"):rep(7))

    assert.are.equal(("abcdefghij"):rep(6), note)
  end)

  it("is cut between characters, never inside one, and counts characters, not bytes", function()
    local tracker = farming()

    local _, note = tracker:setNote(("é"):rep(70))

    assert.are.equal(("é"):rep(60), note)
  end)

  it("reads a link as its name and drops colour codes and other escape sequences", function()
    local tracker = farming()

    local _, note = tracker:setNote("Farming " .. LOTUS .. " |cffff0000here|r || |TInterface\\Icons\\X:0|tthere")

    assert.are.equal("Farming [Black Lotus] here there", note)
  end)

  it("drops the colour codes that name a quality, as the client writes them in a link", function()
    local tracker = farming()

    local _, note = tracker:setNote("|cnIQ2:|Hitem:6726::::::::60:::::::::|h[Scouting Belt]|h|r farm")

    assert.are.equal("[Scouting Belt] farm", note)
  end)

  it("needs a session", function()
    local tracker = support.newTracker()

    local ok, reason = tracker:setNote("Golems")

    assert.is_nil(ok)
    assert.are.equal("There is no session to give a note.", reason)
  end)

  it("is kept at stop, in the stopped session's detail and its history row", function()
    local tracker = farming()
    tracker:setNote("Golems")

    local stopped = tracker:stop()

    assert.are.equal("Golems", stopped.note)
    local row = tracker:history()[1]
    assert.are.equal("Golems", row.note)
    assert.are.equal("Golems", tracker:sessionDetail(row.key).note)
  end)

  it("is kept through a reload, with the session in saved state", function()
    local savedState = {}
    local tracker = farming({ savedState = savedState })
    tracker:setNote("Golems")

    local later = support.newTracker({ savedState = savedState })

    assert.are.equal("Golems", later:currentDetail().note)
  end)

  it("is given to a stopped session by its key, which stays the same", function()
    local tracker = farming()
    tracker:stop()
    local key = tracker:history()[1].key

    local ok, note = tracker:setStoredNote(key, "  Westfall loop ")

    assert.is_true(ok)
    assert.are.equal("Westfall loop", note)
    assert.are.equal(key, tracker:history()[1].key)
    assert.are.equal("Westfall loop", tracker:sessionDetail(key).note)
    assert.are.equal("Westfall loop", tracker:history()[1].note)
  end)

  it("is cleared on a stopped session by empty text", function()
    local tracker = farming()
    tracker:setNote("Golems")
    tracker:stop()
    local key = tracker:history()[1].key

    local ok, note = tracker:setStoredNote(key, "")

    assert.is_true(ok)
    assert.is_nil(note)
    assert.is_nil(tracker:sessionDetail(key).note)
  end)

  it("refuses a key no session has", function()
    local tracker = support.newTracker()

    local ok, reason = tracker:setStoredNote("Farmer-Realm|1|2", "Golems")

    assert.is_nil(ok)
    assert.are.equal("That session is not in the history.", reason)
  end)
end)

-- The history list's filter (spec #47): SessionNote.matches.
describe("the history list's filter", function()
  local SessionNote = support.loadCore().SessionNote
  local ROW = { character = "Grimble-Stormreaver", startZone = "Western Plaguelands", note = "Golems and cloth" }

  it("finds a row by its note, start zone or character, ignoring case", function()
    assert.is_true(SessionNote.matches(ROW, "GOLEMS"))
    assert.is_true(SessionNote.matches(ROW, "plague"))
    assert.is_true(SessionNote.matches(ROW, "grimble"))
    assert.is_false(SessionNote.matches(ROW, "felwood"))
    -- By the name the list shows, where it gives one.
    assert.is_true(SessionNote.matches(ROW, "stone", "Grimble Stone"))
  end)

  it("matches every row when empty, and takes text literally", function()
    assert.is_true(SessionNote.matches(ROW, ""))
    assert.is_true(SessionNote.matches(ROW, "   "))
    assert.is_true(SessionNote.matches(ROW, nil))
    assert.is_false(SessionNote.matches(ROW, "g.lems"))
    assert.is_true(SessionNote.matches({ character = "A-B", note = "50% done (alt)" }, "50% done (alt"))
  end)

  it("reads a row with no note or start zone", function()
    local row = { character = "Grimble-Stormreaver" }

    assert.is_true(SessionNote.matches(row, "grim"))
    assert.is_false(SessionNote.matches(row, "golems"))
    -- The list shows an unknown start zone as "Unknown".
    assert.is_true(SessionNote.matches(row, "unknown"))
    assert.is_false(SessionNote.matches(ROW, "unknown"))
  end)
end)

-- tracker:reprice(key), the session detail's Re-price (spec #47).
describe("re-pricing a stopped session", function()
  -- A session stopped with silk at 400 on the AH and potions at 200, then
  -- prices that changed: silk 900, potions 300.
  local function stoppedThenPricesChanged()
    local priceSource = support.fakePriceSource({
      [SILK] = { copper = 400, ageDays = 0 },
      [POTION] = { copper = 200, ageDays = 0 },
    })
    local tracker, built, clock = farming({ priceSource = priceSource })
    local stopped = tracker:stop()
    priceSource.set(SILK, 900, 1)
    priceSource.set(POTION, 300, 1)
    clock.set(90000)
    return tracker, stopped, built
  end

  it("values its items and consumables used at today's values", function()
    local tracker, stopped = stoppedThenPricesChanged()
    local key = tracker:history()[1].key

    local repriced = tracker:reprice(key)

    assert.are.equal(400, support.itemsByLink(stopped)[SILK].itemValue)
    assert.are.same({ quantity = 3, itemValue = 900, pricing = "ah" }, support.itemsByLink(repriced)[SILK])
    assert.are.equal(1, repriced.items[1].ageDays)
    assert.are.equal(300, repriced.consumed[1].itemValue)
    assert.are.equal(3 * 900 + 10 * 13, repriced.lootedItemValue)
    assert.are.equal(200 + 3 * 900 + 10 * 13, repriced.total)
    assert.are.equal(300, repriced.consumedValue)
    assert.are.equal(repriced.total - 150 - 300, repriced.net)
    assert.are.equal(2 * repriced.total, repriced.gph)
    assert.are.equal(2 * repriced.net, repriced.netGph)
    assert.are.equal(2700, repriced.topDropValue)
    assert.are.equal(2 * (repriced.total - 2700), repriced.gphWithoutTop)
  end)

  it("never changes raw gold, spending, quantities, active time or the key", function()
    local tracker, stopped = stoppedThenPricesChanged()
    local key = tracker:history()[1].key

    local repriced = tracker:reprice(key)

    assert.are.equal(stopped.rawGold, repriced.rawGold)
    assert.are.equal(stopped.spent, repriced.spent)
    assert.are.same(stopped.spending, repriced.spending)
    assert.are.equal(stopped.activeTime, repriced.activeTime)
    assert.are.equal(stopped.startedAt, repriced.startedAt)
    assert.are.equal(stopped.stoppedAt, repriced.stoppedAt)
    assert.are.equal(key, repriced.key)
    assert.are.equal(key, tracker:history()[1].key)
    for index, item in ipairs(stopped.items) do
      assert.are.equal(item.quantity, support.itemsByLink(repriced)[item.link].quantity, index)
    end
  end)

  it("marks the session with when it was re-priced, kept in the history", function()
    local tracker, stopped = stoppedThenPricesChanged()
    local key = tracker:history()[1].key
    assert.is_nil(stopped.repricedAt)

    tracker:reprice(key)

    assert.are.equal(90000, tracker:sessionDetail(key).repricedAt)
    assert.are.equal(tracker:sessionDetail(key).total, tracker:history()[1].total)
  end)

  it("follows today's item rules, AH cut and price source", function()
    local tracker = stoppedThenPricesChanged()
    local key = tracker:history()[1].key
    tracker:setItemRule(2589, { kind = "ignore" })
    tracker:setAhCut(5)

    local items = support.itemsByLink(tracker:reprice(key))

    assert.are.same({ quantity = 10, itemValue = 0, pricing = "ignored" }, items[LINEN])
    assert.are.equal(855, items[SILK].itemValue)
    tracker:setPriceSource("none")
    local vendorOnly = support.itemsByLink(tracker:reprice(key))
    assert.are.same({ quantity = 3, itemValue = 37, pricing = "vendor" }, vendorOnly[SILK])
  end)

  it("keeps consumables bought during the session at 0", function()
    local tracker, _, clock = farming()
    tracker:bought(POTION, 2)
    tracker:consumed(POTION, 3)
    clock.set(5000)
    tracker:stop()

    local repriced = tracker:reprice(tracker:history()[1].key)

    assert.are.equal(2, repriced.consumed[1].fromPurchase)
    assert.are.equal((4 - 2) * 25, repriced.consumedValue)
  end)

  it("changes no other session, nor the current one", function()
    local priceSource = support.fakePriceSource({ [SILK] = { copper = 400, ageDays = 0 } })
    local tracker, _, clock = farming({ priceSource = priceSource })
    tracker:stop()
    tracker:start("Duskwood")
    loot(tracker, SILK)
    clock.set(9000)
    tracker:stop()
    tracker:start("Elwynn Forest")
    loot(tracker, SILK)
    priceSource.set(SILK, 900, 0)
    local rows = tracker:history()
    local newest = tracker:sessionDetail(rows[1].key)

    tracker:reprice(rows[2].key)

    assert.are.same(newest, tracker:sessionDetail(rows[1].key))
    assert.are.equal(400, tracker:currentSession().items[SILK].itemValue)
  end)

  it("refuses a key no session has", function()
    local tracker = support.newTracker()

    local detail, reason = tracker:reprice("Farmer-Realm|1|2")

    assert.is_nil(detail)
    assert.are.equal("That session is not in the history.", reason)
  end)
end)

-- Sessions stored before spec #47 have no note and were never re-priced:
-- no schema change.
describe("a session stored before notes and re-pricing", function()
  local function oldSession()
    return {
      character = "Farmer-Realm",
      startZone = "Westfall",
      startedAt = 0,
      stoppedAt = 1800,
      activeTime = 1800,
      rawGold = 100,
      lootedItemValue = 1300,
      total = 1400,
      gph = 2800,
      unreadableLines = 0,
      items = {
        [SILK] = { quantity = 1, itemValue = 1000, pricing = "ah" },
        [LINEN] = { quantity = 30, itemValue = 10, pricing = "vendor" },
      },
    }
  end

  it("shows no note and no re-price, and its row no note", function()
    local tracker = support.newTracker({ savedState = { history = { oldSession() } } })
    local row = tracker:history()[1]

    local detail = tracker:sessionDetail(row.key)

    assert.is_nil(row.note)
    assert.is_nil(detail.note)
    assert.is_nil(detail.repricedAt)
  end)

  it("takes a note", function()
    local tracker = support.newTracker({ savedState = { history = { oldSession() } } })
    local key = tracker:history()[1].key

    assert.is_true(tracker:setStoredNote(key, "Old run"))

    assert.are.equal("Old run", tracker:sessionDetail(key).note)
  end)

  it("is re-priced, its spending figures still unknown", function()
    local tracker = support.newTracker({
      savedState = { history = { oldSession() } },
      itemFacts = itemFacts(),
      priceSource = support.fakePriceSource({ [SILK] = { copper = 500, ageDays = 0 } }),
    })
    local key = tracker:history()[1].key

    local repriced = tracker:reprice(key)

    assert.are.equal(500 + 30 * 13, repriced.lootedItemValue)
    assert.are.equal(100 + 500 + 30 * 13, repriced.total)
    assert.are.equal(100, repriced.rawGold)
    assert.is_nil(repriced.spent)
    assert.is_nil(repriced.consumedValue)
    assert.is_nil(repriced.net)
    assert.is_nil(repriced.netGph)
    assert.are.same({}, repriced.consumed)
    assert.are.equal(500, repriced.topDropValue)
  end)
end)
