-- In-game layer: the item page, which the Items section
-- (UI/Sections/Items.lua) shows: what the tracker, net worth and the sales
-- know of one item, as the lines of a page (UI/PageView.lua). Top to
-- bottom:
-- - its value now and how it is priced, a line for each version of it (as
--   "of the Owl" and "of the Bear"), each with a price of its own;
-- - its item rule and its dry streak, a click on either opening the menu
--   that changes it;
-- - who holds it, per character and place, as in the Net worth section;
-- - the mobs and the nodes that give it, with units per kill, chance and
--   mark, each opening its drop table;
-- - what it sold for against Kezan's estimate, as in the Sales section;
-- - its values at stop over the sessions, then the latest sessions that
--   looted it, each opening its detail.
-- Each block says so when it has nothing. All of it counts every
-- character, and every version of the item together but for its value.
--
-- For the Items section:
--   ns.itemPageLines(page, held, sold, view) gives the page's lines.
--     page: as tracker:itemPage; held: as ns.ItemPage.held, nil before net
--     worth is ready; sold: as ns.ItemPage.sold; view: { link, someLeftOut,
--     expanded, refresh }: a link of the item, nil while unknown, whether
--     characters are left out of net worth, and what ns.PageView.addRows
--     needs.

local _, ns = ...

local SHOWN_DROPS = 6
local GREY = { r = 0.6, g = 0.6, b = 0.6 }

-- How each place an item is held in reads.
local PLACE_TEXT = { bags = "bags", bank = "bank", mail = "mail", listings = "listed", ended = "in the mail" }

local DROP_WIDTHS = { 48, 60, 72, 44 }
local SOLD_WIDTHS = { 72, 50, 68, 68, 48 }

-- What drops, sales and dry streaks are of: every character.
local EVERYONE = { scopeLabel = "All characters" }

local MENU_HINT = "Right-click to keep it, value it or watch it."

-- Why the item's value now should be checked, and what to do. A session's
-- item has other words, ns.addPriceCheckLines: it can need a re-price.
local function addCheckLines(tooltip, itemValue, doubt)
  local color = ns.PRICING_COLORS.stale
  tooltip:AddLine(("Check this price: %s each is %s. It may be one absurd listing."):format(
    ns.signedMoneyText(itemValue), ns.PriceDoubt.text(doubt)), color.r, color.g, color.b, true)
  tooltip:AddLine("Until you accept it, or give the item a rule, a session that rests on it sets no record"
    .. " and isn't a best farm.", 1, 1, 1, true)
end

local function valueLine(version, itemID)
  local text, value = "", "loading"
  local doubt = version.known and version.detail.doubt
  if version.known then
    text = ns.pricedText(version.pricing, version.detail)
    value = version.pricing == "unpriced" and "no price" or ns.shortMoneyText(version.itemValue)
  end
  return {
    text = version.link, cells = { text, value }, widths = { 130, 80 },
    colors = { doubt and ns.PRICING_COLORS.stale or ns.PRICING_COLORS[version.pricing] },
    link = version.link,
    tooltip = version.known and function(tooltip)
      tooltip:AddLine(ns.pricedExplanation(version.pricing, version.detail), 1, 1, 1, true)
      if doubt then
        addCheckLines(tooltip, version.itemValue, doubt)
      end
      local sales = ns.salesText(version.detail)
      if sales and not ns.areTooltipValuesShown() then
        tooltip:AddLine(sales, 1, 1, 1, true)
      end
      local credit = ns.priceCredit(version.pricing, version.detail)
      if credit and not ns.tooltipHasCredit(tooltip, credit) then
        tooltip:AddLine(credit, 0.6, 0.6, 0.6, true)
      end
    end or nil,
    hint = MENU_HINT,
    onRightClick = function(row)
      ns.openItemMenu(row, itemID, version.link, { onPage = true })
    end,
  }
end

local function addValue(add, page)
  add({ heading = "Value now", cells = { "Priced", "Each" }, widths = { 130, 80 } })
  for _, version in ipairs(page.versions) do
    add(valueLine(version, page.itemID))
  end
  if #page.versions == 0 then
    add({ text = "Still loading from the game. It shows here in a moment.", grey = true })
  elseif #page.versions > 1 then
    add({ text = "These versions share one item ID: the rest of the page adds them up.", grey = true })
  end
end

local function addChoices(add, page, view)
  local link = view.link or (page.watch and page.watch.link)
  local function openMenu(row)
    ns.openItemMenu(row, page.itemID, link, { onPage = true })
  end
  local rule = page.rule and ns.ruleText(page.rule) or "None"
  add({
    figures = { { "Item rule", ns.isItemKept(page.itemID) and rule .. " · always kept" or rule } },
    hint = "Click to change how Kezan values it, or to keep it.",
    onClick = openMenu,
  })
  local streak = "Not watched"
  if page.watch then
    streak = ns.Watch.tooltipText(page.watch):gsub("^Kezan: ", "")
  end
  add({
    figures = { { "Dry streak", streak } },
    tooltip = page.watch and page.watch.longest > 0 and function(tooltip)
      tooltip:AddLine(("Longest dry streak: %s."):format(ns.countText(page.watch.longest, "kill")), 1, 1, 1)
    end or nil,
    hint = page.watch and "Click to stop watching it." or view.link
      and "Click to watch it: count the kills since it last dropped." or nil,
    onClick = link and openMenu or nil,
  })
end

-- "Farmer: bags 5, bank 20".
local function placesText(row)
  local parts = {}
  for _, place in ipairs(row.places) do
    table.insert(parts, ("%s %d"):format(PLACE_TEXT[place.group] or place.group, place.count))
  end
  return ("%s: %s"):format(ns.characterInClassColor(row), table.concat(parts, ", "))
end

local function seenText(place)
  if place.fromSyndicator then
    return "from Syndicator"
  elseif place.seenAt then
    return "seen " .. ns.agoText(place.seenAt)
  end
  return place.group == "ended" and "your auctions that ended" or "your open listings"
end

local function addHeld(add, page, held, view)
  local heading = "Held"
  if held and held.count > 0 then
    heading = ("Held: %d"):format(held.count)
  end
  add({ heading = heading, cells = { "Count", "Value" } })
  -- Net worth values an item at 0 until the client has loaded it.
  local loading = #page.versions == 0
  for _, version in ipairs(page.versions) do
    loading = loading or not version.known
  end
  local function valueText(value)
    return loading and "loading" or ns.shortMoneyText(value)
  end
  for _, row in ipairs(held and held.rows or {}) do
    add({
      text = placesText(row), cells = { tostring(row.count), valueText(row.value) },
      tooltip = function(tooltip)
        tooltip:SetText(ns.characterText(row.character))
        for _, place in ipairs(row.places) do
          tooltip:AddDoubleLine(("%s %d"):format(PLACE_TEXT[place.group] or place.group, place.count),
            seenText(place), 1, 1, 1, 0.6, 0.6, 0.6)
        end
        ns.addHeldCheckLine(tooltip, row)
      end,
    })
  end
  local accountBank = held and held.accountBank
  if accountBank then
    add({
      text = "Account bank", cells = { tostring(accountBank.count), valueText(accountBank.value) },
      tooltip = function(tooltip)
        tooltip:SetText("Account bank")
        tooltip:AddLine("Seen " .. ns.agoText(accountBank.seenAt), 0.6, 0.6, 0.6)
        ns.addHeldCheckLine(tooltip, accountBank)
      end,
    })
  end
  if not held or held.count == 0 then
    add({ text = "No one holds any, in the bags and banks Kezan has seen.", grey = true })
  end
  if view.someLeftOut then
    add({ text = "Characters you left out of net worth aren't counted.", grey = true })
  end
end

-- The rows of what gives it, mobs or nodes.
local function dropLine(nameOf, each, open)
  return function(row)
    local name = nameOf(row)
    return {
      text = name,
      cells = {
        tostring(row.units), ns.DropTables.unitsText(row.unitsEach), ns.DropTables.chanceText(row) or "—", row.mark,
      },
      widths = DROP_WIDTHS, colors = { [4] = ns.MARK_COLORS[row.mark] },
      tooltip = function(tooltip)
        tooltip:SetText(name)
        tooltip:AddLine(("%d looted from %d of %s, worth %s per %s"):format(row.units, row.drops,
          ns.countText(row.kills or row.opened, each), ns.signedMoneyText(row.valueEach), each), 1, 1, 1, true)
        ns.addDropCheckLine(tooltip, row)
        if row.estimated then
          tooltip:AddLine("Some sessions are from before Kezan counted each one that gave it: their units"
            .. " stand in.", 0.6, 0.6, 0.6, true)
        end
      end,
      hint = "Click for all it gives.",
      onClick = function()
        open(row)
      end,
    }
  end
end

-- "12 more units came another way (10 fished, 2 from picked pockets)".
local function elsewhereLine(elsewhere)
  local parts = {}
  if elsewhere.fishing > 0 then
    table.insert(parts, ("%d fished"):format(elsewhere.fishing))
  end
  if elsewhere.pickpocket > 0 then
    table.insert(parts, ("%d from picked pockets"):format(elsewhere.pickpocket))
  end
  local text = ns.countText(elsewhere.units, "unit") .. " came another way"
  if #parts > 0 then
    text = ("%s (%s)"):format(text, table.concat(parts, ", "))
  end
  return {
    text = text, grey = true,
    tooltip = function(tooltip)
      tooltip:SetText("Another way")
      tooltip:AddLine("Fished, picked from pockets, won on a roll, out of an opened item, or from a mob or node"
        .. " the game didn't name. Sessions from before Kezan counted kills are here too.", 1, 1, 1, true)
    end,
  }
end

local function addDrops(add, rows, page)
  local drops = page.drops
  if #drops.mobs > 0 then
    add({ heading = "Dropped by", cells = { "Units", "Per kill", "Chance", "Mark" }, widths = DROP_WIDTHS })
    rows("mobs", drops.mobs, SHOWN_DROPS, dropLine(function(row)
      return ns.mobName(row.npcID)
    end, "kill", function(row)
      ns.openMobDropTable(row.npcID, EVERYONE)
    end), "mobs")
  end
  if #drops.nodes > 0 then
    if #drops.mobs > 0 then
      add({})
    end
    add({ heading = "Gathered from", cells = { "Units", "Per node", "Chance", "Mark" }, widths = DROP_WIDTHS })
    rows("nodes", drops.nodes, SHOWN_DROPS, dropLine(ns.nodeName, "node", function(row)
      ns.openNodeDropTable(row.objectID, EVERYONE)
    end), "nodes")
  end
  if #drops.mobs == 0 and #drops.nodes == 0 then
    add({ heading = "Dropped by" })
    if page.elsewhere.units == 0 then
      add({ text = "Nothing yet. Loot it during a session and what gave it shows here.", grey = true })
    end
  end
  if page.elsewhere.units > 0 then
    add(elsewhereLine(page.elsewhere))
  end
end

local function percentText(share)
  return share and ("%d%%"):format(math.floor(share * 100 + 0.5)) or "—"
end

local function soldLine(row)
  local difference
  if row.realisedUnit and row.estimateUnit and row.estimateUnit > 0 then
    difference = ns.TodayValues.percentText((row.realisedUnit - row.estimateUnit) / row.estimateUnit)
  end
  return {
    text = row.itemIDs and "Either: " .. row.name or row.name, widths = SOLD_WIDTHS,
    cells = {
      ("%d of %d"):format(row.sold, row.posted), tostring(row.expired),
      row.realisedUnit and ns.shortMoneyText(row.realisedUnit) or "—",
      row.estimateUnit and ns.shortMoneyText(row.estimateUnit) or "—", difference or "—",
    },
    tooltip = function(tooltip)
      tooltip:SetText(row.name)
      tooltip:AddLine(("Sold %d of %d posted for %s. %d expired, %d cancelled, %d still listed,"
        .. " %d awaiting mail%s."):format(row.sold, row.posted, ns.signedMoneyText(row.received), row.expired,
        row.cancelled, row.open - row.awaiting, row.awaiting,
        row.lost > 0 and (", %d lost track of"):format(row.lost) or ""), 1, 1, 1, true)
      if row.itemIDs then
        tooltip:AddLine("Kept by name alone before Kezan 0.6.0, and another item has this name too: whose these"
          .. " were isn't known.", 1, 1, 1, true)
      end
      tooltip:AddLine(("Sell-through %s: sold over sold plus expired."):format(percentText(row.sellThrough)),
        1, 1, 1, true)
      tooltip:AddLine("Sold at: what a unit brought, net of the AH cut. Estimate: Kezan's item value when it was"
        .. " posted.", 0.6, 0.6, 0.6, true)
    end,
  }
end

local function addSold(add, sold)
  add({
    heading = "Sold at the auction house", widths = SOLD_WIDTHS,
    cells = #sold > 0 and { "Sold", "Expired", "Sold at", "Estimate", "+/-" } or nil,
  })
  for _, row in ipairs(sold) do
    add(soldLine(row))
  end
  if #sold == 0 then
    add({ text = "Never posted since Kezan has kept your sales.", grey = true })
  end
end

-- "20 Dec 18:05 · Westfall · Farmer"; "Now" for a session still going, or
-- "Set aside", which opens nothing, as no view shows one.
local function sessionLine(row)
  local when = row.aside and "Set aside" or row.current and "Now" or ns.shortTimestampText(row.startedAt)
  local own = row.current and row.character == ns.tracker.character
  local onClick
  if row.key then
    onClick = function()
      ns.openLinkedSession(row.key)
    end
  elseif own and not row.aside then
    onClick = function()
      ns.openOwnSession(row.id)
    end
  end
  return {
    text = ("%s · %s · %s"):format(when, ns.startZoneText(row.startZone), ns.characterText(row.character)),
    cells = { tostring(row.quantity), row.unitValue
      and ns.shortMoneyText(row.unitValue) .. (row.isToCheck and ns.CHECK_MARK or "") or "—" },
    colors = { [2] = not row.unitValue and GREY or row.isToCheck and ns.PRICING_COLORS.stale or nil },
    tooltip = function(tooltip)
      tooltip:SetText(ns.startZoneText(row.startZone))
      if row.current then
        local text = "That character's session hasn't stopped yet."
        if own then
          text = (row.aside and "Your session set aside" or "Your current session")
            .. ": its value at stop isn't known yet."
            .. (row.aside and " /kz back returns to it." or "")
        end
        tooltip:AddLine(text, 1, 1, 1, true)
      else
        tooltip:AddLine(("Started %s"):format(ns.timestampText(row.startedAt)), 1, 1, 1)
        if not row.unitValue then
          tooltip:AddLine("Its values from when it stopped weren't kept.", 0.6, 0.6, 0.6, true)
        end
        if row.isToCheck then
          local color = ns.PRICING_COLORS.stale
          tooltip:AddLine("This price looked doubtful when the session stopped: it may have been one absurd listing.",
            color.r, color.g, color.b, true)
        end
      end
    end,
    hint = onClick and "Click for the session." or nil,
    onClick = onClick,
  }
end

local function addSessions(add, page, view)
  local sessions = page.sessions
  local heading = sessions.total > 0 and ("Looted: %d in %s"):format(sessions.units,
    ns.countText(sessions.total, "session")) or "Looted"
  add({ heading = heading, cells = sessions.total > 0 and { "Looted", "At stop" } or nil })
  local values = ns.PriceHistory.line(page.values, ns.shortMoneyText)
  if values then
    add({ text = values })
  end
  for _, row in ipairs(sessions.rows) do
    add(sessionLine(row))
  end
  if #sessions.rows < sessions.total then
    add({
      text = ("Show all %d sessions"):format(sessions.total), grey = true,
      onClick = function()
        view.expanded.sessions = true
        view.refresh()
      end,
    })
  elseif sessions.total == 0 then
    add({ text = "Not looted in any session yet.", grey = true })
  end
end

function ns.itemPageLines(page, held, sold, view)
  local lines = {}
  local function add(line)
    table.insert(lines, line)
  end
  local function rows(key, list, limit, lineOf, noun)
    ns.PageView.addRows(lines, list, limit, lineOf, {
      key = key, noun = noun, expanded = view.expanded, refresh = view.refresh,
    })
  end
  addValue(add, page)
  addChoices(add, page, view)
  add({})
  addHeld(add, page, held, view)
  add({})
  addDrops(add, rows, page)
  add({})
  addSold(add, sold)
  add({})
  addSessions(add, page, view)
  return lines
end
