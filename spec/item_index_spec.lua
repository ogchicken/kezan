local support = require("spec.support.tracker")

-- The item index behind the Items section's search (Core/ItemIndex.lua),
-- through tracker:searchItems.

local LINEN = support.itemLink(2589, "Linen Cloth")
local LINEN_BOLT = support.itemLink(2996, "Bolt of Linen Cloth")
local LINEN_BAG = support.itemLink(4238, "Linen Bag")
local PLAIN = support.itemLink(9000, "Slinen")
local OWL = "|cff1eff00|Hitem:9794::::::771::60:::::::::|h[Bandit Cloak of the Owl]|h|r"
local BEAR = "|cff1eff00|Hitem:9794::::::1179::60:::::::::|h[Bandit Cloak of the Bear]|h|r"

local ns = support.loadCore()
local clock, tracker, savedState

-- Stops a session that looted each of the links, `quantity` of each.
local function lootSession(links, quantity)
  clock.set(clock.now() + 1000)
  tracker:start("Westfall")
  for _, link in ipairs(links) do
    tracker:chatLine("loot", "You receive loot: " .. link .. (quantity and "x" .. quantity or ""))
  end
  clock.set(clock.now() + 600)
  return tracker:stop()
end

local function names(result)
  local list = {}
  for index, row in ipairs(result.rows) do
    list[index] = row.name or row.itemID
  end
  return list
end

describe("the item index", function()
  before_each(function()
    clock, savedState = support.fakeClock(1000000), {}
    tracker = support.newTracker({ clock = clock, savedState = savedState })
  end)

  it("knows nothing with an empty history", function()
    assert.are.same({ rows = {}, more = 0, items = 0, unnamed = {} }, tracker:searchItems(""))
    assert.are.same({}, tracker:searchItems("linen").rows)
  end)

  it("finds any part of a name, whatever its case, the best match first", function()
    lootSession({ LINEN, LINEN_BOLT, LINEN_BAG, PLAIN })
    lootSession({ LINEN })
    assert.are.same({ "Linen Cloth", "Linen Bag", "Bolt of Linen Cloth", "Slinen" },
      names(tracker:searchItems(" LINEN ")))
    assert.are.same({ "Linen Bag" }, names(tracker:searchItems("linen bag")))
    assert.are.same({}, tracker:searchItems("silk").rows)
  end)

  it("takes what is typed as plain text", function()
    lootSession({ LINEN })
    assert.are.same({}, tracker:searchItems("l.nen").rows)
    assert.are.same({}, tracker:searchItems("%").rows)
    assert.are.same({}, tracker:searchItems("[").rows)
  end)

  it("finds an item by its ID", function()
    lootSession({ LINEN, LINEN_BOLT })
    assert.are.same({ "Linen Cloth" }, names(tracker:searchItems("2589")))
  end)

  it("lists the items looted last while nothing is typed, the current session's first", function()
    lootSession({ LINEN_BAG })
    lootSession({ LINEN })
    clock.set(clock.now() + 1000)
    tracker:start("Westfall")
    tracker:chatLine("loot", "You receive loot: " .. PLAIN)
    tracker:readItems()
    assert.are.same({ "Slinen", "Linen Cloth", "Linen Bag" }, names(tracker:searchItems("")))
    assert.is_true(tracker:searchItems("").rows[1].current)
  end)

  it("tells the loot of a session set aside from the current one's", function()
    lootSession({ LINEN_BAG })
    clock.set(clock.now() + 1000)
    tracker:start("Westfall")
    tracker:chatLine("loot", "You receive loot: " .. LINEN)
    tracker:aside()
    tracker:start("Redridge")
    tracker:chatLine("loot", "You receive loot: " .. PLAIN)
    tracker:readItems()
    local rows = tracker:searchItems("").rows
    assert.are.same({ "Slinen", "Linen Cloth", "Linen Bag" }, names({ rows = rows }))
    assert.are.same({ true, nil }, { rows[1].current, rows[1].aside })
    assert.are.same({ nil, true }, { rows[2].current, rows[2].aside })
  end)

  it("leaves out a link that is no item, stopped or not", function()
    local pet = "|cff0070dd|Hbattlepet:39:1:3:158:10:12:0|h[Mechanical Squirrel]|h|r"
    lootSession({ LINEN, pet })
    clock.set(clock.now() + 1000)
    tracker:start("Westfall")
    tracker:chatLine("loot", "You receive loot: " .. pet)
    tracker:readItems()
    assert.are.same({ "Linen Cloth" }, names(tracker:searchItems("")))
  end)

  it("knows an item on the keep list, and one a session only used or opened", function()
    local saved = tracker.saved
    tracker:start("Westfall")
    saved.keepItems = { [2589] = true }
    tracker:currentSession().consumed = { [LINEN_BOLT] = { quantity = 1 } }
    tracker:currentSession().mobs = { [1] = { opened = { [LINEN_BAG] = { quantity = 1 } } } }
    for _, isAside in ipairs({ false, true }) do
      if isAside then
        tracker:aside()
      end
      tracker:readItems(nil, nil, function(itemID)
        return itemID == 2589 and "Linen Cloth" or nil
      end)
      assert.are.same({ "Bolt of Linen Cloth", "Linen Bag", "Linen Cloth" }, names(tracker:searchItems("")))
      for _, row in ipairs(tracker:searchItems("").rows) do
        -- Known, but looted by none.
        assert.are.same({ 0 }, { row.sessions, row.current or row.aside })
      end
    end
    saved.keepItems[2589] = nil
    tracker:readItems()
    assert.are.same({}, names(tracker:searchItems("2589")))
  end)

  it("says how many more there are than the limit", function()
    lootSession({ LINEN, LINEN_BOLT, LINEN_BAG })
    local result = tracker:searchItems("linen", 2)
    assert.are.equal(2, #result.rows)
    assert.are.equal(1, result.more)
    assert.are.equal(3, result.items)
  end)

  it("holds the versions of one item ID as one item, found by any name", function()
    lootSession({ OWL, BEAR })
    lootSession({ BEAR })
    local result = tracker:searchItems("of the owl")
    assert.are.equal(1, #result.rows)
    assert.are.equal(9794, result.rows[1].itemID)
    assert.are.equal(2, result.rows[1].sessions)
    tracker:readItems(nil, nil, function()
      return "Bandit Cloak"
    end)
    for _, text in ipairs({ "", "cloak", "Bandit Cloak", "of the", "9794" }) do
      result = tracker:searchItems(text)
      assert.are.equal(1, #result.rows)
      assert.are.equal("Bandit Cloak", result.rows[1].name)
      assert.is_nil(result.rows[1].isVersion)
      assert.are.same({ { name = "Bandit Cloak of the Bear", link = BEAR },
        { name = "Bandit Cloak of the Owl", link = OWL } }, result.rows[1].versions)
    end
  end)

  it("gives a search only one version matches that version's name and link", function()
    lootSession({ OWL, BEAR })
    for text, link in pairs({ owl = OWL, ["of the bear"] = BEAR, ["bandit cloak of the owl"] = OWL }) do
      local rows = tracker:searchItems(text).rows
      assert.are.equal(1, #rows)
      assert.are.equal(link, rows[1].link)
      assert.are.equal(ns.ItemIndex.linkName(link), rows[1].name)
      assert.is_true(rows[1].isVersion)
      assert.are.same({ { name = rows[1].name, link = link } }, rows[1].versions)
    end
  end)

  it("keeps every version of what isn't in the history, whoever knows it", function()
    local generic = support.itemLink(9794, "Bandit Cloak")
    local function clientName()
      return "Bandit Cloak"
    end
    local owl, bear = { itemID = 9794, link = OWL, count = 1 }, { itemID = 9794, link = BEAR, count = 1 }
    local own = { itemID = 9794, link = generic, count = 1 }
    for _, known in ipairs({
      { sales = { owl, bear } }, { sales = { bear, owl } }, { held = { own, owl, bear } },
      { held = { own, bear }, sales = { owl } }, { held = { owl }, watched = BEAR },
      { sales = { owl }, current = BEAR }, { sales = { bear }, aside = OWL },
    }) do
      tracker = support.newTracker({ clock = clock, savedState = {} })
      if known.watched then
        tracker:watch(known.watched)
      end
      if known.current or known.aside then
        tracker:start("Westfall")
        tracker:chatLine("loot", "You receive loot: " .. (known.current or known.aside))
      end
      if known.aside then
        tracker:aside()
      end
      tracker:readItems(known.held, known.sales, clientName)
      assert.are.equal(OWL, tracker:searchItems("owl").rows[1].link)
      assert.are.equal(BEAR, tracker:searchItems("bear").rows[1].link)
      local rows = tracker:searchItems("bandit").rows
      assert.are.equal(1, #rows)
      assert.are.equal("Bandit Cloak", rows[1].name)
      -- The client's own link of the ID is no version of it.
      assert.are.equal(2, #rows[1].versions)
      for _, link in pairs({ generic, OWL, BEAR, false }) do
        local versions = tracker:itemPage(9794, link or nil, 10).versions
        assert.are.same({ BEAR, OWL }, { versions[1].link, versions[2].link })
        assert.are.equal(2, #versions)
      end
    end
  end)

  it("knows a version by its name alone where no link of it is known", function()
    tracker:readItems(nil, { { itemID = 9794, link = BEAR }, { itemID = 9794, name = "Bandit Cloak of the Owl" } },
      function()
        return "Bandit Cloak"
      end)
    local rows = tracker:searchItems("owl").rows
    assert.are.equal(1, #rows)
    assert.are.equal("Bandit Cloak", rows[1].name)
    assert.is_nil(rows[1].isVersion)
    assert.are.equal(1, #tracker:itemPage(9794, nil, 10).versions)
  end)

  it("values a row by the versions found, from the lowest to the highest", function()
    local prices = support.fakePriceSource({
      [OWL] = { copper = 200000, ageDays = 0 }, [BEAR] = { copper = 100000, ageDays = 0 },
    })
    local facts = { itemID = 9794, quality = 2, soulbound = false, vendorValue = 0 }
    tracker = support.newTracker({
      clock = clock, savedState = savedState, priceSource = prices,
      itemFacts = support.fakeItemFacts({ [OWL] = facts, [BEAR] = facts }),
    })
    tracker:readItems(nil, { { itemID = 9794, link = BEAR }, { itemID = 9794, link = OWL } })
    local function value(text)
      return { tracker:searchValue(tracker:searchItems(text).rows[1]) }
    end
    assert.are.same({ 200000, 200000 }, value("owl"))
    assert.are.same({ 100000, 100000 }, value("bear"))
    assert.are.same({ 100000, 200000 }, value("bandit"))
    prices.set(BEAR, nil)
    -- One with no price says nothing of the other's.
    assert.are.same({ 200000, 200000 }, value("bandit"))
    assert.are.same({}, value("bear"))
    tracker:readItems(nil, { { itemID = 9794, link = OWL }, { itemID = 2589, link = LINEN }, { itemID = 5 } })
    assert.are.same({ nil, "loading" }, value("linen"))
    assert.are.same({ nil, "loading" }, value("5"))
    assert.are.same({ 200000, 200000 }, { tracker:searchValue(tracker:searchItems("5").rows[1], OWL) })
  end)

  it("counts the sessions still going and set aside as the item's page does", function()
    lootSession({ OWL, LINEN })
    clock.set(clock.now() + 1000)
    tracker:start("Westfall")
    tracker:chatLine("loot", "You receive loot: " .. OWL)
    tracker:chatLine("loot", "You receive loot: " .. BEAR)
    tracker:putAside("player")
    tracker:start("Duskwood")
    tracker:chatLine("loot", "You receive loot: " .. BEAR)
    tracker:chatLine("loot", "You receive loot: " .. LINEN_BOLT)
    tracker:readItems()
    local byID = {}
    for _, row in ipairs(tracker:searchItems("").rows) do
      byID[row.itemID] = row
      assert.are.equal(tracker:itemPage(row.itemID, nil, 10).sessions.total, row.sessions)
    end
    assert.are.equal(3, byID[9794].sessions)
    assert.are.equal(1, byID[2996].sessions)
    -- One the session holds no more, as a clam opened, was looted in none.
    for _, entry in pairs(tracker:currentSession().items) do
      entry.quantity = 0
    end
    tracker:readItems()
    for _, row in ipairs(tracker:searchItems("").rows) do
      assert.are.equal(tracker:itemPage(row.itemID, nil, 10).sessions.total, row.sessions)
      assert.is_nil(row.current)
    end
  end)

  it("takes in what is held, sold, watched and ruled, without counting them as looted", function()
    lootSession({ LINEN })
    tracker:watch(LINEN_BOLT)
    tracker:setItemRule(4238, { kind = "ignore" })
    local held = { { itemID = 2589, count = 4 }, { itemID = 2589, count = 3 } }
    tracker:readItems(held, { { itemID = 9000, name = "Slinen" } }, function(itemID)
      return itemID == 4238 and "Linen Bag" or nil
    end)
    local byID = {}
    for _, row in ipairs(tracker:searchItems("linen").rows) do
      byID[row.itemID] = row
    end
    assert.are.equal(7, byID[2589].held)
    assert.are.equal(1, byID[2589].sessions)
    assert.is_true(byID[2996].watched)
    assert.are.equal(0, byID[2996].sessions)
    assert.is_true(byID[4238].rules)
    assert.is_true(byID[9000].sales)
  end)

  it("finds an item whose name hasn't loaded by its ID, and by name once it has", function()
    local loaded
    tracker:readItems({ { itemID = 14047, count = 20 } }, nil, function()
      return loaded
    end)
    assert.are.same({}, tracker:searchItems("runecloth").rows)
    assert.are.same({ 14047 }, tracker:searchItems("runecloth").unnamed)
    assert.is_nil(tracker:searchItems("14047").rows[1].name)
    loaded = "Runecloth"
    assert.are.same({ "Runecloth" }, names(tracker:searchItems("runecloth")))
    assert.are.same({}, tracker:searchItems("").unnamed)
  end)

  it("keeps up with sessions stopped and deleted", function()
    lootSession({ LINEN })
    assert.are.equal(1, tracker:searchItems("linen cloth").rows[1].sessions)
    local second = lootSession({ LINEN, LINEN_BAG })
    assert.are.equal(2, tracker:searchItems("linen cloth").rows[1].sessions)
    lootSession({ LINEN })
    lootSession({ LINEN })
    assert.are.equal(4, tracker:searchItems("linen cloth").rows[1].sessions)
    tracker:deleteSession(second.key)
    assert.are.equal(3, tracker:searchItems("linen cloth").rows[1].sessions)
    assert.are.same({}, tracker:searchItems("bag").rows)
    -- One deleted and one stopped between two looks: the count is the same.
    tracker:deleteSession(tracker:latestDetail().key)
    lootSession({ LINEN_BAG })
    assert.are.equal(2, tracker:searchItems("linen cloth").rows[1].sessions)
    assert.are.equal(1, tracker:searchItems("bag").rows[1].sessions)
  end)

  it("gives the same after a session is added as when built anew", function()
    lootSession({ LINEN, OWL })
    tracker:searchItems("")
    lootSession({ LINEN_BAG, BEAR })
    local fresh = support.newTracker({ clock = clock, savedState = savedState })
    assert.are.same(fresh:searchItems(""), tracker:searchItems(""))
  end)

  it("knows an item opened since, and a consumable used, by name", function()
    lootSession({ LINEN })
    savedState.history[1].mobs = { [116] = { kills = 1, items = {}, opened = { [LINEN_BAG] = 1 } } }
    savedState.history[1].consumed = { [LINEN_BOLT] = { quantity = 1, itemValue = 0 } }
    assert.are.equal(0, tracker:searchItems("linen bag").rows[1].sessions)
    assert.are.equal(0, tracker:searchItems("bolt").rows[1].sessions)
  end)

  it("reads a session stored without items", function()
    lootSession({ LINEN })
    savedState.history[1].items = nil
    assert.are.same({}, tracker:searchItems("linen").rows)
  end)
end)

describe("the item a typed name means", function()
  local meant = support.loadCore().ItemIndex.meant
  local LOTUS, SEED = { itemID = 13468, name = "Black Lotus" }, { itemID = 9, name = "Black Lotus Seed" }

  it("is the one of that name, in any capitals, else the only one there is", function()
    assert.are.equal(LOTUS, (meant({ SEED, LOTUS }, "black lotus")))
    assert.are.equal(SEED, (meant({ SEED }, "seed")))
  end)

  it("is none when several could be, or none is", function()
    local row, reason = meant({ SEED, LOTUS }, "black", 3)
    assert.is_nil(row)
    assert.are.equal("5 items could be meant, such as Black Lotus Seed, Black Lotus. Give the whole name, or"
      .. " shift-click one.", reason)
    assert.is_nil((meant({ SEED }, "x")))
    row, reason = meant({}, "Banana")
    assert.is_nil(row)
    assert.are.equal("No item Kezan knows is called Banana. Shift-click one, or give its item ID.", reason)
  end)
end)
