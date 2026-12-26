-- In-game layer: what Kezan says of prices it doesn't trust, and of prices
-- it doesn't have. A doubtful price (Core/PriceDoubt.lua, ADR 0012) is a
-- question to the player: it is named in the session detail, on the item's
-- row and in the chat at stop, and the item's right-click menu accepts it.
-- Items the price source has no price for are counted in the session detail,
-- as the GPH frame's priced-by line counts them (Core/SessionText.lua).
--
-- For other modules:
--   ns.addPriceCheckLines(tooltip, item) says in an item's tooltip why its
--     price should be checked, and what to do; nothing when it needn't be.
--   ns.addAcceptPriceButton(rootDescription, itemID, link, value) adds the
--     button that accepts a doubtful price to an item's menu: `value`, the AH
--     value a session holds it at (PriceDoubt.price), or its AH value now when
--     nil; none when that is not doubtful.
--   ns.sayPriceChecks(detail) says in chat which prices of a stopped session
--     should be checked.
--   ns.zonePriceCheckText(row) says what sessions with a price to check do
--     to a start zone's GPH, given its row (Core/ZoneStats.lua).
--   ns.addRateCheckLine(tooltip, toCheck, count, noun, each) says what sessions
--     with a price to check do to figures made of several: `toCheck` of their
--     `count` sessions, runs or kills (`noun`, "session") are of such ones;
--     nothing when none is. The figures are of one `each`, a `noun` when nil.
--   ns.addDropCheckLine(tooltip, row) says of an item a mob or node gave that
--     only sessions with a price to check have it, when so (Core/DropTables.lua).
--   ns.addHeldCheckLine(tooltip, item) says that an item held counts at its
--     vendor value for now; nothing when its price needn't be checked.
--   ns.withoutPriceText(without, with, isStopped) says that the price source
--     had no price for `without` items, though it had one for `with`.

local _, ns = ...

local WARNING = ns.PRICING_COLORS.stale

-- What the player can do about it: a rule changes a stopped session only
-- once it is re-priced.
local function whatToDo(isStopped)
  return isStopped and "Right-click the item to accept the price, or give it a rule and re-price the session."
    or "Right-click the item to accept the price or to give it a rule."
end

local function addWarning(tooltip, text)
  tooltip:AddLine(text, WARNING.r, WARNING.g, WARNING.b, true)
end

function ns.addPriceCheckLines(tooltip, item)
  if item.doubt then
    addWarning(tooltip, ("Check this price: %s each is %s. It may be one absurd listing."):format(
      ns.signedMoneyText(ns.PriceDoubt.price(item)), ns.PriceDoubt.text(item.doubt)))
    tooltip:AddLine("Until you accept it, or give the item a rule and re-price a stopped session, the session"
      .. " sets no record and isn't a best farm.", 1, 1, 1, true)
  end
end

function ns.addRateCheckLine(tooltip, toCheck, count, noun, each)
  if toCheck == 0 then
    return
  end
  local text = "Every session behind these figures has a price to check, so they may rest on one absurd listing."
    .. " Each session's detail names the item."
  if toCheck < count then
    local one = toCheck == 1
    local of = noun == "session" and (one and "has" or "have")
      or one and "is from a session with" or "are from sessions with"
    text = ("%d of the %d %ss %s a price to check, which the session's detail names. What a %s is worth leaves %s out"
      .. " until you accept it."):format(toCheck, count, noun, of, each or noun, one and "it" or "them")
  end
  addWarning(tooltip, text)
end

function ns.addDropCheckLine(tooltip, row)
  if row.isToCheck or not row.valueEach then
    addWarning(tooltip, "Every session that gave it has a price to check, which the session's detail names.")
  end
end

function ns.addHeldCheckLine(tooltip, item)
  if item.doubt then
    addWarning(tooltip, "Check its auction price: it may be one absurd listing. Until you accept it, or give the item"
      .. " a rule, what is held counts at what a vendor pays.")
  end
end

function ns.addAcceptPriceButton(rootDescription, itemID, link, value)
  if not value and link then
    local doubt, copper = ns.tracker:priceDoubt(link)
    value = doubt and copper
  end
  if value then
    rootDescription:CreateButton(("Accept its price (%s each)"):format(ns.wholeMoneyText(value)), function()
      ns.tracker:acceptPrice(itemID, value)
      ns.print(("%s: %s each is a price you accept. Kezan won't ask about it again."):format(
        link or ns.itemInfo(itemID) or ("Item %d"):format(itemID), ns.signedMoneyText(value)))
    end)
  end
end

-- The items to check, as a sentence: "[Silk Cloth] at 120g each is over 10
-- times what it was worth in your sessions before".
local function doubtText(detail)
  local first = detail.doubtfulItems[1]
  local text = ("%s at %s each is %s"):format(first.link, ns.signedMoneyText(ns.PriceDoubt.price(first)),
    ns.PriceDoubt.text(first.doubt))
  local more = #detail.doubtfulItems - 1
  if more > 0 then
    text = ("%s, and so %s of %s"):format(text, more == 1 and "is the price" or "are the prices",
      ns.countText(more, "other item"))
  end
  return text
end

function ns.sayPriceChecks(detail)
  if detail.doubtfulItems then
    print(("  Check this price: %s. Until then this session sets no record."):format(doubtText(detail)))
  end
end

function ns.zonePriceCheckText(row)
  if row.toCheck == row.sessions then
    return "Every session here has a price to check, so its GPH may rest on one absurd listing, and it comes"
      .. " after the others. Each session's detail names the item."
  end
  return ("%s here %s a price to check, which its detail names. GPH, net GPH and Today leave %s out until"
    .. " you accept it; Total doesn't."):format(
    ns.countText(row.toCheck, "session"), row.toCheck == 1 and "has" or "have", row.toCheck == 1 and "it" or "them")
end

function ns.withoutPriceText(without, with, isStopped)
  local source = ns.priceSourceLabel((ns.tracker:priceSource()))
  if ns.SessionText.hasNoPrices(without, with) then
    return ("%s has no price for any of your loot yet. Scan or search the auction house with it, or update its"
      .. " prices%s."):format(source, isStopped and ", then re-price this session" or "")
  end
  return ("%s has no price for %s that could be sold at auction, so %s at vendor value or 0."):format(source,
    ns.countText(without, "item"), without == 1 and "it counts" or "they count")
end

-- The detail's lines on both.
ns.addSessionDetailBlock({
  id = "prices",
  build = function(frame)
    frame.text = ns.text(frame, "value")
    frame.text:SetPoint("TOPLEFT")
    frame.text:SetPoint("TOPRIGHT")
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(true)
    frame.text:SetTextColor(WARNING.r, WARNING.g, WARNING.b)
  end,
  fill = function(frame, detail)
    local lines = {}
    if detail.doubtfulItems then
      table.insert(lines, ("Check this price: %s. Until then this session sets no record. %s"):format(
        doubtText(detail), whatToDo(not detail.current)))
    end
    if detail.withoutPrice and ns.tracker:priceSource() ~= "none" then
      table.insert(lines, ns.withoutPriceText(detail.withoutPrice, detail.withPrice, not detail.current))
    end
    if #lines == 0 then
      return 0
    end
    frame.text:SetText(table.concat(lines, "\n"))
    return frame.text:GetStringHeight() + 4
  end,
})
