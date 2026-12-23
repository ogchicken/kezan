-- In-game layer: what became of a session's loot (Core/Outcomes.lua), in the
-- session detail (UI/SessionDetail.lua): a line under the sold line that
-- names the most of it, "Of 214 looted: 120 sold at auction, 40 vendored,
-- 54 still held", and a tab with every part: how many units were sold at
-- auction, vendored, traded, mailed, listed, used, destroyed, are still
-- held or can't be accounted for, each with its money where it has any and
-- its items. A part with no units is left out, and neither shows until some
-- of the loot was sold, listed or left the bags. Hovering a part explains
-- it and lists its items. None of it is in the session's value, total or
-- GPH.
--
-- For other modules:
--   ns.addOutcomesToDetail(detail) adds what became of its loot to a
--     session detail as the tracker gives it, after ns.addSalesToDetail:
--     detail.outcomes (Outcomes:sessionFigures), nil while the player has
--     the setting off or the session looted nothing.

local _, ns = ...

local ROW_HEIGHT = 16
-- The session detail's label column (UI/SessionDetail.lua), so that the
-- line is under its labels.
local LABEL_WIDTH = 110
-- How many items a tooltip lists, and how many a row names.
local TOOLTIP_ITEMS = 10
local ROW_ITEMS = 2
local SECONDS_PER_DAY = 86400

function ns.addOutcomesToDetail(detail)
  if not ns.outcomes or not ns.isFollowingLoot() then
    return
  end
  detail.outcomes = ns.outcomes:sessionFigures({
    character = detail.character,
    id = detail.id,
    items = detail.items,
    sales = detail.sales,
    held = ns.netWorth and ns.netWorth:held(detail.character),
  })
end

-- Vendored coin as read: "about" when some of it is worked out, "no price"
-- when none of it is known.
local function vendoredMoney(copper, about, unpriced)
  if copper > 0 then
    return (about and "about " or "") .. ns.shortMoneyText(copper)
  end
  return (unpriced or 0) > 0 and "no price" or nil
end

-- Destroyed loot's value, at the session's own item values.
local function destroyedMoney(copper)
  return copper > 0 and "about " .. ns.shortMoneyText(copper) or "no price"
end

-- What makes the units still held unsure, or nil: bags or a bank Kezan
-- hasn't seen, or not for a day.
local function heldNote(figures)
  if not figures.bagsAt then
    return "bags not seen yet"
  elseif not figures.bankAt then
    return "bank not seen yet"
  elseif time() - figures.bagsAt > SECONDS_PER_DAY then
    return "seen " .. ns.agoText(figures.bagsAt)
  end
  return nil
end

-- When the bags and the bank were seen, for the tooltip.
local function heldExplanation(figures)
  if not figures.bagsAt then
    return "Kezan has not seen this character's bags yet. Log in with it once."
  end
  local bank = figures.bankAt and ("and its bank %s."):format(ns.agoText(figures.bankAt))
    or "but not its bank yet: open it once."
  return ("In the character's bags or bank. Kezan saw its bags %s, %s"):format(ns.agoText(figures.bagsAt), bank)
end

local function unaccountedExplanation(figures, detail)
  local text = "Gone in a way Kezan can't see: worn, crafted with, handed in, still in the mail, or posted at auction with its"
    .. " mail taken unseen."
  if figures.inAccountBank > 0 then
    text = ("%s Up to %d may be in the account bank, which all your characters share."):format(text,
      figures.inAccountBank)
  end
  if detail.startedAt < figures.since then
    text = ("%s Kezan has followed loot since %s: what left before that is here too."):format(text,
      ns.timestampText(figures.since))
  end
  return text
end

-- The parts, in the tab's order: each its id, its label, what its tooltip
-- says, and where it has any, the text of its money, of one item's, and a
-- note on its units. `shown`, when given, says whether it shows with no
-- units.
local PARTS = {
  {
    id = "sold", label = "Sold at auction", explanation = "Its money taken from the mailbox, net of the AH cut.",
    money = function(figures) return ns.shortMoneyText(figures.soldCopper) end,
    itemMoney = function(item) return ns.shortMoneyText(item.soldCopper) end,
  },
  {
    id = "vendored", label = "Vendored",
    explanation = "Sold to a merchant and not bought back. About: worked out from the vendor value.",
    money = function(figures)
      return vendoredMoney(figures.vendoredCopper, figures.vendoredAbout, figures.vendoredUnpriced)
    end,
    itemMoney = function(item)
      return vendoredMoney(item.vendoredCopper, item.vendoredAbout, item.vendoredUnpriced)
    end,
  },
  {
    id = "destroyed", label = "Destroyed",
    explanation = "Deleted from the bags, at the session's own item values. The session's figures still count it.",
    money = function(figures) return destroyedMoney(figures.destroyedValue) end,
    itemMoney = function(item) return destroyedMoney(item.destroyedValue) end,
  },
  {
    id = "traded", label = "Traded",
    explanation = "Given to another player in a trade. Gold from trades is under Other gold.",
  },
  { id = "sent", label = "Sent away", explanation = "Mailed to someone Kezan doesn't know as one of your characters." },
  {
    id = "mailed", label = "To own characters",
    explanation = "Mailed to another of your characters, so not lost. What it does with them isn't followed.",
  },
  {
    id = "listed", label = "Listed or ended",
    explanation = "Up at the auction house, or ended with its mail not taken yet.",
  },
  { id = "disenchanted", label = "Disenchanted", explanation = "Disenchanted while this session wasn't running." },
  { id = "used", label = "Used", explanation = "Eaten, drunk, shot or opened." },
  {
    id = "held", label = "Still held", explanation = heldExplanation, note = heldNote,
    shown = function(figures)
      return figures.parts.unaccounted > 0 and not (figures.bagsAt and figures.bankAt)
    end,
  },
  { id = "unaccounted", label = "Unaccounted", explanation = unaccountedExplanation },
}

-- The items with units in a part, most units first.
local function itemsOf(figures, id)
  local list = {}
  for _, item in ipairs(figures.items) do
    if item.parts[id] > 0 then
      table.insert(list, item)
    end
  end
  table.sort(list, function(a, b)
    if a.parts[id] ~= b.parts[id] then
      return a.parts[id] > b.parts[id]
    end
    return a.itemID < b.itemID
  end)
  return list
end

-- The items of a part as a row names them: "[Silk Cloth] x2, [Wool Cloth] x1
-- and 2 more", fewer after the part's note when it has one.
local function itemsText(row)
  local names, items = {}, itemsOf(row.figures, row.part.id)
  local note = row.part.note and row.part.note(row.figures)
  local named = note and ROW_ITEMS - 1 or ROW_ITEMS
  for index = 1, math.min(named, #items) do
    table.insert(names, ("%s x%d"):format(items[index].link, items[index].parts[row.part.id]))
  end
  local text = table.concat(names, ", ")
  if #items > named then
    text = ("%s and %d more"):format(text, #items - named)
  end
  if note then
    return text ~= "" and ("(%s) %s"):format(note, text) or ("(%s)"):format(note)
  end
  return text
end

-- The columns take 526 of the 536 pixels beside the scroll bar.
local COLUMNS = {
  {
    heading = "What became of it", width = 120, justify = "LEFT",
    text = function(row) return row.part.label end,
  },
  {
    heading = "Units", width = 44, justify = "RIGHT",
    text = function(row) return tostring(row.figures.parts[row.part.id]) end,
  },
  {
    heading = "Money", width = 96, justify = "RIGHT",
    text = function(row) return row.part.money and row.part.money(row.figures) or "" end,
  },
  { heading = "Items", width = 254, justify = "LEFT", text = itemsText },
}

local function showTooltip(owner)
  local part, detail, figures = owner.element.part, owner.element.detail, owner.element.figures
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(part.label)
  local explanation = part.explanation
  if type(explanation) == "function" then
    explanation = explanation(figures, detail)
  end
  GameTooltip:AddLine(explanation, 1, 1, 1, true)
  local items = itemsOf(figures, part.id)
  for index = 1, math.min(TOOLTIP_ITEMS, #items) do
    local item = items[index]
    local units, money = item.parts[part.id], part.itemMoney and part.itemMoney(item)
    GameTooltip:AddDoubleLine(item.link, money and ("%d · %s"):format(units, money) or tostring(units),
      1, 1, 1, 1, 1, 1)
  end
  if #items > TOOLTIP_ITEMS then
    GameTooltip:AddLine(("and %d more"):format(#items - TOOLTIP_ITEMS), 0.5, 0.5, 0.5)
  end
  GameTooltip:Show()
end

local function initRow(row, element)
  if not row.cells then
    row.cells = ns.ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.element = element
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(element))
  end
end

ns.addSessionDetailTab({
  id = "outcomes", label = "What became of it", columns = COLUMNS, initRow = initRow,
  shown = function(detail) return detail.outcomes ~= nil and detail.outcomes.known ~= nil end,
  empty = function() return "Nothing of this session's loot has left your bags yet." end,
  elements = function(detail)
    local figures = detail.outcomes
    local rows = {}
    for _, part in ipairs(figures and PARTS or {}) do
      if figures.parts[part.id] > 0 or (part.shown and part.shown(figures)) then
        table.insert(rows, { part = part, detail = detail, figures = figures })
      end
    end
    return rows
  end,
})

ns.addSessionDetailBlock({
  id = "outcomes",
  build = function(frame)
    local function fontString(template, x, width)
      local text = frame:CreateFontString(nil, "OVERLAY", template)
      text:SetPoint("TOPLEFT", x, 0)
      text:SetWidth(width)
      text:SetJustifyH("LEFT")
      text:SetWordWrap(false)
      return text
    end
    fontString("GameFontNormalSmall", 0, LABEL_WIDTH):SetText("What became of it")
    frame.text = fontString("GameFontHighlightSmall", LABEL_WIDTH, ns.MAIN_WINDOW_PANE_WIDTH - LABEL_WIDTH)
  end,
  fill = function(frame, detail)
    local text = ns.Outcomes.summary(detail.outcomes)
    if not text then
      return 0
    end
    frame.text:SetText(text)
    return ROW_HEIGHT
  end,
})
