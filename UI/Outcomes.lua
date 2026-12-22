-- In-game layer: what became of a session's loot (Core/Outcomes.lua), a
-- block of the session detail (UI/SessionDetail.lua) under the sold line:
-- the units looted, then in two columns how many of them were sold at
-- auction, vendored, traded, mailed, listed, used, are still held or can't
-- be accounted for, each with its money where it has any, and a line of its
-- own naming what was destroyed and its value. A part with no units is
-- left out, and the block shows nothing until some of the loot was sold,
-- listed or left the bags. Hovering a part explains it and lists its items.
-- None of it is in the session's value, total or GPH.
--
-- For other modules:
--   ns.addOutcomesToDetail(detail) adds what became of its loot to a
--     session detail as the tracker gives it, after ns.addSalesToDetail:
--     detail.outcomes (Outcomes:sessionFigures), nil while the player has
--     the setting off or the session looted nothing.

local _, ns = ...

local ROW_HEIGHT = 16
-- The session detail's figure columns (UI/SessionDetail.lua), so that the
-- block lines up with them.
local LABEL_WIDTH = 110
local COLUMN_WIDTH = 270
-- How many items a tooltip lists, and how many the destroyed line names.
local TOOLTIP_ITEMS = 10
local DESTROYED_ITEMS = 3
local SECONDS_PER_DAY = 86400

function ns.addOutcomesToDetail(detail)
  if not ns.outcomes or not ns.isFollowingLoot() then
    return
  end
  detail.outcomes = ns.outcomes:sessionFigures({
    character = detail.character,
    startedAt = detail.startedAt,
    current = detail.current,
    items = detail.items,
    sales = detail.sales,
    held = ns.netWorth and ns.netWorth:held(detail.character),
  })
end

-- "120 · 12g 30s", the units alone when there is no money to show.
local function withMoney(units, money)
  return money and ("%d · %s"):format(units, money) or tostring(units)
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

-- How much of the loot is still held, and how sure that is.
local function heldText(figures)
  if not figures.bagsAt then
    return "bags not seen yet"
  end
  local text = tostring(figures.parts.held)
  if not figures.bankAt then
    text = text .. " · bank not seen"
  end
  if time() - figures.bagsAt > SECONDS_PER_DAY then
    text = ("%s · %s"):format(text, ns.agoText(figures.bagsAt))
  end
  return text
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
  local text = "Gone in a way Kezan can't see: worn, crafted with, handed in, or still in the mail."
  if detail.startedAt < figures.since then
    text = ("%s Kezan has followed loot since %s: what left before that is here too."):format(text,
      ns.timestampText(figures.since))
  end
  return text
end

-- The parts in two columns, in this order: each its id, its label, the
-- text of its units and money, its money for one item, and what its
-- tooltip says. `shown`, when given, says whether it shows with no units.
local PARTS = {
  {
    id = "sold", label = "Sold at auction", explanation = "Its money taken from the mailbox, net of the AH cut.",
    text = function(figures) return withMoney(figures.parts.sold, ns.shortMoneyText(figures.soldCopper)) end,
    itemMoney = function(item) return ns.shortMoneyText(item.soldCopper) end,
  },
  {
    id = "vendored", label = "Vendored",
    explanation = "Sold to a merchant and not bought back. About: worked out from the vendor value.",
    text = function(figures)
      return withMoney(figures.parts.vendored,
        vendoredMoney(figures.vendoredCopper, figures.vendoredAbout, figures.vendoredUnpriced))
    end,
    itemMoney = function(item)
      return vendoredMoney(item.vendoredCopper, item.vendoredAbout, item.vendoredUnpriced)
    end,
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
    id = "listed", label = "Listed now",
    explanation = "Up at the auction house, or ended with its mail not taken yet.",
  },
  { id = "disenchanted", label = "Disenchanted", explanation = "Disenchanted after the session stopped." },
  { id = "used", label = "Used", explanation = "Eaten, drunk, shot or opened." },
  {
    id = "held", label = "Still held", explanation = heldExplanation, text = heldText,
    shown = function(figures)
      return figures.parts.unaccounted > 0 and not (figures.bagsAt and figures.bankAt)
    end,
  },
  { id = "unaccounted", label = "Unaccounted", explanation = unaccountedExplanation },
}

local DESTROYED = {
  id = "destroyed", label = "Destroyed",
  explanation = "Deleted from the bags, at the session's own item values. The session's figures still count it.",
  itemMoney = function(item) return destroyedMoney(item.destroyedValue) end,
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

-- "3 · about 12s: [Silk Cloth] x2, [Wool Cloth] x1, and 2 more".
local function destroyedText(figures)
  local names, items = {}, itemsOf(figures, "destroyed")
  for index = 1, math.min(DESTROYED_ITEMS, #items) do
    table.insert(names, ("%s x%d"):format(items[index].link, items[index].parts.destroyed))
  end
  if #items > DESTROYED_ITEMS then
    table.insert(names, ("and %d more"):format(#items - DESTROYED_ITEMS))
  end
  return ("%s: %s"):format(withMoney(figures.parts.destroyed, destroyedMoney(figures.destroyedValue)),
    table.concat(names, ", "))
end

local function showTooltip(cell)
  local part, detail = cell.part, cell.detail
  local figures = detail.outcomes
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:SetText(part.label)
  local explanation = part.explanation
  if type(explanation) == "function" then
    explanation = explanation(figures, detail)
  end
  GameTooltip:AddLine(explanation, 1, 1, 1, true)
  local items = itemsOf(figures, part.id)
  for index = 1, math.min(TOOLTIP_ITEMS, #items) do
    local item = items[index]
    GameTooltip:AddDoubleLine(item.link, withMoney(item.parts[part.id], part.itemMoney and part.itemMoney(item)),
      1, 1, 1, 1, 1, 1)
  end
  if #items > TOOLTIP_ITEMS then
    GameTooltip:AddLine(("and %d more"):format(#items - TOOLTIP_ITEMS), 0.5, 0.5, 0.5)
  end
  GameTooltip:Show()
end

local function fontString(parent, template, width)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- A label and its text, `width` wide in all, explained when hovered.
local function newCell(parent, width)
  local cell = CreateFrame("Frame", nil, parent)
  cell:SetSize(width, ROW_HEIGHT)
  cell.label = fontString(cell, "GameFontNormalSmall", LABEL_WIDTH)
  cell.label:SetPoint("TOPLEFT")
  cell.text = fontString(cell, "GameFontHighlightSmall", width - LABEL_WIDTH)
  cell.text:SetPoint("TOPLEFT", LABEL_WIDTH, 0)
  cell:EnableMouse(true)
  cell:SetScript("OnEnter", showTooltip)
  cell:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return cell
end

local function fillCell(cell, part, detail, text)
  cell.part, cell.detail = part, detail
  cell.label:SetText(part.label)
  cell.text:SetText(text)
  cell:Show()
  -- The current session's block is filled again while a tooltip is up.
  if GameTooltip:IsOwned(cell) then
    showTooltip(cell)
  end
end

ns.addSessionDetailBlock({
  id = "outcomes",
  build = function(frame)
    local label = fontString(frame, "GameFontNormalSmall", LABEL_WIDTH)
    label:SetPoint("TOPLEFT")
    label:SetText("What became of it")
    frame.looted = fontString(frame, "GameFontHighlightSmall", COLUMN_WIDTH - LABEL_WIDTH)
    frame.looted:SetPoint("TOPLEFT", LABEL_WIDTH, 0)
    frame.cells = {}
    for index = 1, #PARTS do
      local cell = newCell(frame, COLUMN_WIDTH)
      local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
      cell:SetPoint("TOPLEFT", column * COLUMN_WIDTH, -(row + 1) * ROW_HEIGHT)
      frame.cells[index] = cell
    end
    frame.destroyed = newCell(frame, 2 * COLUMN_WIDTH)
  end,
  fill = function(frame, detail)
    local figures = detail.outcomes
    if not figures or not figures.known then
      return 0
    end
    frame.looted:SetText(ns.countText(figures.looted, "item looted", "items looted"))
    local used = 0
    for _, part in ipairs(PARTS) do
      local units = figures.parts[part.id]
      if units > 0 or (part.shown and part.shown(figures)) then
        used = used + 1
        fillCell(frame.cells[used], part, detail, part.text and part.text(figures) or tostring(units))
      end
    end
    for index = used + 1, #frame.cells do
      frame.cells[index]:Hide()
    end
    local height = (1 + math.ceil(used / 2)) * ROW_HEIGHT
    if figures.parts.destroyed > 0 then
      frame.destroyed:SetPoint("TOPLEFT", 0, -height)
      fillCell(frame.destroyed, DESTROYED, detail, destroyedText(figures))
      height = height + ROW_HEIGHT
    else
      frame.destroyed:Hide()
    end
    return height
  end,
})
