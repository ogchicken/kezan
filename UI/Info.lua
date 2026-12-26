-- In-game layer: /kz info opens the copy box (UI/CopyBox.lua) with what a bug
-- report needs, as plain text for a paste: the versions, the language, where
-- prices come from, how Kezan is set to look, how much it keeps and what it
-- found wrong. No character, realm or gold is in it. It works when Kezan could
-- not start too, and then says so.

local _, ns = ...

-- The price and bag addons Kezan reads (Integrations/), by their folder names.
local KNOWN_ADDONS = {
  "Auctionator", "TradeSkillMaster", "Goldwright", "AHledger", "auxForever", "AuctionMaster", "Syndicator",
}

local function addonsText()
  local loaded = {}
  for _, name in ipairs(KNOWN_ADDONS) do
    if C_AddOns.IsAddOnLoaded(name) then
      table.insert(loaded, ("%s %s"):format(name, C_AddOns.GetAddOnMetadata(name, "Version") or "(no version)"))
    end
  end
  return #loaded > 0 and table.concat(loaded, ", ") or "none"
end

-- The price source items are valued by now, and whether the player chose it.
local function priceSourceText()
  local id = ns.tracker:priceSource()
  local text = ns.priceSourceLabel(id)
  if ns.tracker:priceSourceChoice() then
    text = text .. " (chosen)"
  end
  if id == "tsm" then
    text = ("%s, %s"):format(text, ns.tsmPriceString())
  end
  return text
end

local function listText(list)
  return list and #list > 0 and table.concat(list, ", ") or nil
end

-- Every line, as { label, text }; one with no text is left out.
local function lines()
  local version, build, _, interface = GetBuildInfo()
  local list = {
    { "Kezan", ns.version },
    { "Game", ("%s, build %s, interface %s"):format(tostring(version), tostring(build), tostring(interface)) },
    { "Language", GetLocale() },
    { "Price and bag addons", addonsText() },
  }
  local function add(label, text)
    table.insert(list, { label, text })
  end
  if ns.tracker then
    add("Prices from", priceSourceText())
    add("Design", ns.design().label)
    add("Frame", ns.isFrameShown() and ns.frameLayoutChoice() or ns.frameLayoutChoice() .. ", hidden")
    add("Data", ("version %s, %s, %s"):format(tostring(ns.db.schemaVersion),
      ns.countText(#ns.db.history, "session"), ns.countText(#(ns.db.sales and ns.db.sales.postings or {}), "posting")))
    add("Texts missing", listText(ns.tracker:missingLootStrings()))
  else
    add("Not started", ns.notStarted or "an error before it could start")
  end
  add("Events missing", listText(ns.missingEvents))
  local damaged = ns.damagedRecords and ns.damagedRecords() or 0
  add("Damaged records set aside", damaged > 0 and tostring(damaged) or nil)
  return list
end

ns.addCommand("info", "what a bug report needs, to copy", function()
  local texts = {}
  for _, line in ipairs(lines()) do
    if line[2] then
      table.insert(texts, ("%s: %s"):format(line[1], line[2]))
    end
  end
  ns.openCopyBox("For a bug report", table.concat(texts, "\n"))
end)
