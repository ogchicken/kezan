-- In-game layer: the Net worth section of the main window. It answers "what am
-- I worth": the net worth report (Game/Inventory.lua, Core/NetWorth.lua) of
-- every character Kezan or Syndicator knows, totalled per faction and
-- overall, then every character in a ScrollBox list, the richest first:
-- its gold, the value of its bags, its bank and, when Kezan has them, its
-- mail (its items from Syndicator, its gold as Kezan last saw the inbox,
-- and its auctions that ended) and its AH listings (from the sales store), its
-- net worth, and how that changed over 7 and 30 days. Totals per faction
-- are kept apart: each faction has its own auction house, and a total
-- that lumped them together would mislead. The account bank, where the
-- client has one, is in the overall total only.
--
-- It has two views, sibling frames of the section's pane, one shown at a
-- time, as the History section's:
-- - the list view: the totals and the list. The Mail and Listings columns
--   show only when some character has mail or listings. Hovering a row
--   shows each of the character's groups with when Kezan saw it, the
--   oldest, and its change over 7 and 30 days split into gold, goods and
--   price moves; hovering a faction's total, or every character's, shows
--   the same split added up; right-clicking a row offers to leave the
--   character out of net worth, as one deleted or renamed, and a "Left
--   out" line, while any are, brings one back; clicking a row opens
-- - the detail view: the character's figures, then every item it holds,
--   the most valuable first, with where it is, a right-click opening the
--   item menu (UI/Sections/Items.lua). Back returns to the list.
--
-- Values are Kezan's item values now, computed whenever the section is
-- rebuilt: when its pane is shown and, while it is on screen, after every
-- change of money, inventory, listings or values, and when item info it
-- asked for arrives (Game/Changes.lua).

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local FIGURE_HEIGHT = 18
local LABEL_WIDTH = 140
local SECTION_GAP = 10
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 24
local REBUILD_DELAY = 0.5

local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- How a faction's tag reads; a tag not listed reads as given.
local FACTION_TEXT = { Alliance = "Alliance", Horde = "Horde" }

-- How each group, and the gold, reads.
local GROUP_TEXT = {
  gold = "Gold", bags = "Bags", bank = "Bank", mail = "Mail", listings = "Listings", ended = "Ended",
  mailGold = "Mail gold",
}
-- And in a tooltip, where there is room to say more.
local GROUP_LONG_TEXT = { ended = "Auctions ended, in the mail" }
-- And in what a change leaves out.
local GROUP_NOTE_TEXT = {
  bags = "bags", bank = "bank", mail = "mail", listings = "listings", ended = "ended auctions", mailGold = "mail gold",
}

local function factionText(faction)
  if not faction then
    return "Unknown"
  end
  return FACTION_TEXT[faction] or faction
end

-- A character's name in its class colour, when the class is known.
local function characterName(entry)
  local text = ns.characterText(entry.character)
  local color = entry.class and C_ClassColor and C_ClassColor.GetClassColor(entry.class)
  if color then
    return color:WrapTextInColorCode(text)
  end
  return text
end

-- The item page (UI/ItemPage.lua) names who holds an item the same way.
ns.characterInClassColor = characterName

local agoText = ns.agoText

-- Where a group's value comes from: when Kezan saw it, or Syndicator.
local function seenText(valued)
  if valued.fromSyndicator then
    return "from Syndicator"
  elseif valued.seenAt then
    return "seen " .. agoText(valued.seenAt)
  end
  return ""
end

-- The oldest data of a character, as "Bank seen 3d ago".
local function oldestText(entry)
  if entry.oldest then
    return ("%s seen %s"):format(GROUP_TEXT[entry.oldest.group], agoText(entry.oldest.seenAt))
  elseif entry.fromSyndicator then
    return "From Syndicator"
  end
  return "Not seen yet"
end

-- A change of net worth: green with a plus for a gain, red for a loss,
-- "—" when it is not known yet. In whole gold for the list's cells; in
-- full when `inFull`, for the detail's figures.
local function changeText(copper, inFull)
  local text = inFull and ns.signedMoneyText or ns.wholeMoneyText
  if copper == nil then
    return "—"
  elseif copper > 0 then
    return "|cff40c040+" .. text(copper) .. "|r"
  elseif copper < 0 then
    return "|cffe04040" .. text(copper) .. "|r"
  end
  return text(0)
end

-- "bank", or "bank and mail gold".
local function groupList(groups)
  local names = {}
  for index, group in ipairs(groups) do
    names[index] = GROUP_NOTE_TEXT[group]
  end
  local last = table.remove(names)
  return names[1] and table.concat(names, ", ") .. " and " .. last or last
end

-- What a change leaves out, as "bank not seen then", or nil when nothing
-- (NetWorth:comparable's notes). `isTotal`: of several characters, not all of
-- which it need be true of.
local function noteText(notes, isTotal)
  if not notes then
    return nil
  end
  local parts, where = {}, isTotal and " for some characters" or ""
  if notes.lacked[1] then
    table.insert(parts, ("%s not seen then%s"):format(groupList(notes.lacked), where))
  end
  if notes.gone[1] then
    table.insert(parts, ("%s not seen now%s"):format(groupList(notes.gone), where))
  end
  if notes.unsure then
    table.insert(parts, "may count a bank or mail first seen since")
  end
  return parts[1] and table.concat(parts, "; ") or nil
end

-- How a change over `days` reads in a tooltip, from `figures`, a row or
-- totals of the report: "Last 7 days +210g: gold +140g · goods +70g, of
-- which price moves -30g", or the change alone when the snapshot from
-- then has no items, or while some items are still loading (figures'
-- loading). `characters`, for totals: how many characters they add up,
-- to say when the change leaves some out, having no snapshot from then. What
-- wasn't seen then is no gain, and the line says that it is left out.
local function changeLine(figures, days, characters)
  local label = ("|cffffd100Last %d days|r"):format(days)
  local change = figures.change[days]
  if change == nil then
    return ("%s  |cff999999Kezan has no net worth from then|r"):format(label)
  end
  local split = figures.split[days]
  local text
  if split then
    text = ("%s %s: gold %s · goods %s, of which price moves %s"):format(label, changeText(change),
      changeText(split.gold), changeText(split.goods), changeText(split.priceMoves))
  else
    text = ("%s %s  |cff999999(%s)|r"):format(label, changeText(change),
      figures.loading[days] and "items still loading" or "no item detail from then")
  end
  local counted = figures.counted and figures.counted[days]
  if characters and counted and counted < characters then
    text = ("%s  |cff999999(%d of %d characters)|r"):format(text, counted, characters)
  end
  local note = noteText(figures.notes[days], characters ~= nil and characters > 1)
  return note and ("%s  |cff999999(%s)|r"):format(text, note) or text
end

local function addChangeLines(figures, characters)
  for _, days in ipairs(ns.NetWorth.PERIODS) do
    GameTooltip:AddLine(changeLine(figures, days, characters), 1, 1, 1, true)
  end
end

-- A group's cell: its value, or "—" when the character has none of it.
local function groupCell(group)
  return function(entry)
    local valued = entry.groups[group]
    return valued and ns.wholeMoneyText(valued.value) or "—"
  end
end

-- The Mail cell: the mail's items, its gold and the auctions that ended, "—"
-- when there is none of them.
local function mailCell(entry)
  local copper
  for _, part in ipairs({ entry.groups.mail or false, entry.groups.ended or false, entry.mailGold or false }) do
    copper = part and (copper or 0) + part.value or copper
  end
  return copper and ns.wholeMoneyText(copper) or "—"
end

-- The list's columns, left to right, as UI/ListView.lua's, and `shownIf`: a
-- report field that must be true for the column to show. The cells are
-- compact, so that every column fits: money in whole gold
-- (ns.wholeMoneyText), in full in the row's tooltip.
local COLUMNS = {
  { heading = "Character", width = 80, justify = "LEFT", text = characterName },
  {
    heading = "Gold", width = 52, justify = "RIGHT",
    text = function(entry) return ns.wholeMoneyText(entry.money) end,
  },
  { heading = "Bags", width = 52, justify = "RIGHT", text = groupCell("bags") },
  { heading = "Bank", width = 52, justify = "RIGHT", text = groupCell("bank") },
  { heading = "Mail", width = 52, justify = "RIGHT", text = mailCell, shownIf = "hasMail" },
  { heading = "Listings", width = 52, justify = "RIGHT", text = groupCell("listings"), shownIf = "hasListings" },
  {
    heading = "Net worth", width = 60, justify = "RIGHT",
    text = function(entry) return ns.wholeMoneyText(entry.worth) end,
    barValue = function(entry) return entry.worth end,
  },
  { heading = "7 days", width = 52, justify = "RIGHT", text = function(entry) return changeText(entry.change[7]) end },
  {
    heading = "30 days", width = 52, justify = "RIGHT",
    text = function(entry) return changeText(entry.change[30]) end,
  },
}

-- The item table's columns.
local ITEM_COLUMNS = {
  {
    heading = "Item", width = 240, justify = "LEFT", text = function(item) return item.text end,
    icon = function(item) return ListView.itemIcon(item.itemID) end,
  },
  { heading = "Qty", width = 50, justify = "RIGHT", text = function(item) return tostring(item.count) end },
  { heading = "Where", width = 70, justify = "LEFT", text = function(item) return GROUP_TEXT[item.group] end },
  {
    heading = "Value", width = 90, justify = "RIGHT", text = function(item) return ns.shortMoneyText(item.value) end,
    barValue = function(item) return item.value end,
  },
}

local pane -- the section's pane, built when it is first shown
local report -- the report shown, rebuilt with the section
local shownCharacter -- the character whose detail is shown, or nil
local listView, listBlock, scrollBox, noCharacters
local totalLines = {} -- { label, value } font strings, made as needed
local detailView, detailTitle, detailFigures, itemScrollBox, noItems
local rebuildPending = false

-- The row's tooltip: each group's value and where it came from, the
-- character's net worth and its oldest data.
local function showRowTooltip(row)
  local entry = row.entry
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(characterName(entry))
  GameTooltip:AddDoubleLine("Gold", ns.signedMoneyText(entry.money), nil, nil, nil, 1, 1, 1)
  for _, group in ipairs(ns.NetWorth.GROUPS) do
    local valued = entry.groups[group]
    if valued then
      local seen, name = seenText(valued), GROUP_LONG_TEXT[group] or GROUP_TEXT[group]
      local label = seen == "" and name or ("%s (%s)"):format(name, seen)
      GameTooltip:AddDoubleLine(label, ns.signedMoneyText(valued.value), nil, nil, nil, 1, 1, 1)
    elseif group == "bank" then
      GameTooltip:AddLine("Bank: not seen yet. Open the bank on this character to count it.", 0.6, 0.6, 0.6)
    end
  end
  if entry.mailGold then
    local label = ("Mail gold (seen %s%s)"):format(agoText(entry.mailGold.seenAt),
      entry.mailGold.partial and ", not all mails" or "")
    GameTooltip:AddDoubleLine(label, ns.signedMoneyText(entry.mailGold.value), nil, nil, nil, 1, 1, 1)
  elseif entry.mailGoldOver then
    GameTooltip:AddLine(("Mail gold: last seen %s. Mail lasts %d days, so it no longer counts."):format(
      agoText(entry.mailGoldOver), ns.NetWorth.MAIL_DAYS), 0.6, 0.6, 0.6, true)
  end
  GameTooltip:AddDoubleLine("Net worth", ns.signedMoneyText(entry.worth), nil, nil, nil, 1, 1, 1)
  addChangeLines(entry)
  GameTooltip:AddLine(oldestText(entry), 0.6, 0.6, 0.6)
  GameTooltip:AddLine("Click for its most valuable items.", 0.6, 0.6, 0.6)
  if entry.character ~= ns.characterKey() then
    GameTooltip:AddLine("Right-click to leave it out of net worth.", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

local showDetail -- defined below; a row click opens it
local rebuild -- defined below; leaving a character out or bringing one back rebuilds

-- After a character is left out or brought back: the section, and the
-- goals of all characters, read the new figures; a character brought
-- back can reach a goal.
local function leftOutChanged()
  rebuild()
  if ns.checkGoals then
    ns.checkGoals()
  end
end

-- A row's right-click menu: leave the character out of net worth. The
-- character played can't be: it would be back at its next change of
-- money.
local function openRowMenu(row)
  local entry = row.entry
  if entry.character == ns.characterKey() then
    return
  end
  MenuUtil.CreateContextMenu(row, function(_, rootDescription)
    rootDescription:CreateTitle(characterName(entry))
    rootDescription:CreateButton("Leave out of net worth", function()
      ns.ask({
        id = "leaveOutCharacter", accept = "Leave out",
        title = ("Leave %s out of net worth?"):format(characterName(entry)),
        text = "Its gold and items will no longer count in any total, or in goals for all characters. Its money"
          .. " stays in the Ledger. Logging in to it brings it back.",
        run = function()
          ns.ledger:leaveOut(entry.character)
          leftOutChanged()
        end,
      })
    end)
  end)
end

-- Fills a list row from a character. The ScrollBox recycles row frames,
-- so a frame gets its cells and scripts the first time it is used, and is
-- laid out again each time, since the columns shown can change.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ListView.cells(row, COLUMNS)
    ns.addRowHighlight(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        openRowMenu(self)
      else
        showDetail(self.entry.character)
      end
    end)
    row:SetScript("OnEnter", showRowTooltip)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry = entry
  ListView.fill(row.cells, COLUMNS, entry)
end

-- An item of `character`'s detail as its row shows it: the item's link,
-- from the report or the client, or "Item <ID>" while the client loads it,
-- and what its tooltip knows (ns.showItemTooltip): the units the row
-- values, and for the logged-in character's bags the bag plan's advice. Of
-- what is in a bank, in the mail or another character's, Kezan knows
-- neither whether it is in an equipment set nor whether it is a quest's.
-- Units of several versions, as "of the Owl" and "of the Bear", are each
-- valued by themselves: the tooltip is of one unit then, and lists the
-- versions (addVersions).
local function itemElement(item, character)
  local link = item.link or select(2, ns.itemInfo(item.itemID))
  local isOfSeveral = item.versions ~= nil and #item.versions > 1
  return {
    versions = isOfSeveral and item.versions or nil,
    itemID = item.itemID, link = link, count = item.count, value = item.value, group = item.group,
    text = link or ("Item %d"):format(item.itemID), doubt = item.doubt,
    known = {
      holding = not isOfSeveral and { count = item.count, bound = item.bound } or nil,
      inBags = item.group == "bags" and character == ns.characterKey(),
    },
  }
end

local function addVersions(tooltip, versions)
  tooltip:AddLine("Held of each, valued by itself:", 1, 1, 1)
  for _, version in ipairs(versions) do
    tooltip:AddLine(("%s x%d"):format(version.link, version.count))
  end
end

local function initItemRow(row, item)
  if not row.cells then
    row.cells = ListView.cells(row, ITEM_COLUMNS)
    ns.addRowHighlight(row)
    row:SetScript("OnEnter", function(self)
      ns.showItemTooltip(self, self.item.link or ("item:%d"):format(self.item.itemID), function(tooltip)
        if self.item.versions then
          addVersions(tooltip, self.item.versions)
        end
        ns.addHeldCheckLine(tooltip, self.item)
        tooltip:AddLine(ns.ITEM_MENU_HINT, 0.6, 0.6, 0.6, true)
      end, self.item.known)
    end)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", function(self)
      ns.openItemMenu(self, self.item.itemID, self.item.link)
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.item = item
  ListView.fill(row.cells, ITEM_COLUMNS, item)
end

local function newText(parent, role, width)
  local text = ns.text(parent, role)
  if width then
    text:SetWidth(width)
  end
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- A total line's tooltip: its gold and net worth, and their change over
-- 7 and 30 days split as a row's, for the line's totals.
local function showTotalsTooltip(hover)
  if hover.tooltip then
    hover.tooltip(hover)
    return
  end
  local totals = hover.totals
  if not totals then
    return
  end
  GameTooltip:SetOwner(hover, "ANCHOR_RIGHT")
  GameTooltip:SetText(hover.label)
  GameTooltip:AddDoubleLine("Gold", ns.signedMoneyText(totals.money), nil, nil, nil, 1, 1, 1)
  if totals.mailGold > 0 then
    GameTooltip:AddDoubleLine("Mail gold", ns.signedMoneyText(totals.mailGold), nil, nil, nil, 1, 1, 1)
  end
  GameTooltip:AddDoubleLine("Net worth", ns.signedMoneyText(totals.worth), nil, nil, nil, 1, 1, 1)
  addChangeLines(totals, totals.characters)
  if not totals.faction and report.accountBank then
    GameTooltip:AddLine("Changes leave out the account bank.", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

-- The total line at `index`, made the first time it is wanted. Its value
-- reaches the pane's right edge: money with coin icons and a count of
-- characters is wider than a column. A frame over the line shows its
-- tooltip, for a line of totals.
local function totalLine(index)
  local line = totalLines[index]
  if not line then
    local y = -(index - 1) * FIGURE_HEIGHT
    line = {
      label = newText(listView, "label", LABEL_WIDTH),
      value = newText(listView, "value"),
      hover = CreateFrame("Frame", nil, listView),
    }
    line.label:SetPoint("TOPLEFT", 0, y)
    line.value:SetPoint("TOPLEFT", LABEL_WIDTH, y)
    line.value:SetPoint("TOPRIGHT", 0, y)
    line.hover:SetPoint("TOPLEFT", 0, y)
    line.hover:SetPoint("TOPRIGHT", 0, y)
    line.hover:SetHeight(FIGURE_HEIGHT)
    line.hover:SetScript("OnEnter", showTotalsTooltip)
    line.hover:SetScript("OnMouseUp", function(self)
      if self.onClick then
        self.onClick(self)
      end
    end)
    line.hover:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    totalLines[index] = line
  end
  line.label:Show()
  line.value:Show()
  line.hover:Show()
  return line
end

local function characterCount(count)
  if count == 1 then
    return "1 character"
  end
  return ("%d characters"):format(count)
end

-- What it is worth and of how many characters, with how much of it is gold
-- where that isn't all of it.
local function worthLine(label, totals)
  local value = ns.shortMoneyText(totals.worth)
  if totals.worth ~= totals.money then
    value = ("%s  (%s gold, %s)"):format(value, ns.shortMoneyText(totals.money), characterCount(totals.characters))
  else
    value = ("%s  (all gold, %s)"):format(value, characterCount(totals.characters))
  end
  return { label = label, totals = totals, value = value }
end

-- The Left out line's tooltip.
local function showLeftOutTooltip(hover)
  GameTooltip:SetOwner(hover, "ANCHOR_RIGHT")
  GameTooltip:SetText("Left out of net worth")
  for _, entry in ipairs(report.leftOut) do
    GameTooltip:AddLine(characterName(entry), 1, 1, 1)
  end
  GameTooltip:AddLine("Their gold and items count in no total, nor in goals for all characters. Logging in to one "
    .. "brings it back.", 0.6, 0.6, 0.6, true)
  GameTooltip:AddLine("Click to bring one back.", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- The Left out line's menu: bring a character back.
local function openLeftOutMenu(hover)
  MenuUtil.CreateContextMenu(hover, function(_, rootDescription)
    rootDescription:CreateTitle("Bring back to net worth")
    for _, entry in ipairs(report.leftOut) do
      rootDescription:CreateButton(characterName(entry), function()
        ns.ledger:bringBack(entry.character)
        leftOutChanged()
      end)
    end
  end)
end

-- The Left out line's value: the characters left out, by name.
local function leftOutText()
  local names = {}
  for _, entry in ipairs(report.leftOut) do
    table.insert(names, characterName(entry))
  end
  return table.concat(names, ", ")
end

-- Shows a line per faction, one for the account bank where there is one,
-- one for every character, one for the characters left out where there
-- are any, and a note while items load. Returns how far below the top
-- the list goes.
local function showTotals()
  local lines = {}
  for _, faction in ipairs(report.factions) do
    table.insert(lines, worthLine(factionText(faction.faction), faction))
  end
  if report.accountBank then
    table.insert(lines, {
      label = "Account bank",
      value = ("%s  (seen %s)"):format(ns.shortMoneyText(report.accountBank.value), agoText(report.accountBank.seenAt)),
    })
  end
  table.insert(lines, worthLine("All characters", report.total))
  if #report.leftOut > 0 then
    table.insert(lines, {
      label = "Left out", value = leftOutText(), tooltip = showLeftOutTooltip, onClick = openLeftOutMenu,
    })
  end
  if report.pending > 0 then
    table.insert(lines, { label = "", value = "|cff999999Some items are still loading; they count 0 for now.|r" })
  end
  for index, text in ipairs(lines) do
    local line = totalLine(index)
    line.label:SetText(text.label)
    line.value:SetText(text.value)
    line.hover.label, line.hover.totals = text.label, text.totals
    line.hover.tooltip, line.hover.onClick = text.tooltip, text.onClick
    line.hover:EnableMouse(text.totals ~= nil or text.tooltip ~= nil)
  end
  for index = #lines + 1, #totalLines do
    totalLines[index].label:Hide()
    totalLines[index].value:Hide()
    totalLines[index].hover:Hide()
  end
  return #lines * FIGURE_HEIGHT + SECTION_GAP
end

-- The figures of the detail: a label and a value each, in two columns.
local DETAIL_FIGURES = {
  { "gold", "bags", "bank", "mail", "mailGold" },
  { "listings", "ended", "worth", "change7", "change30", "oldest" },
}
local FIGURE_LABELS = {
  worth = "Net worth", change7 = "7 days", change30 = "30 days", oldest = "Oldest",
}

local function figureText(entry, figure)
  if figure == "gold" then
    return ns.shortMoneyText(entry.money)
  elseif figure == "worth" then
    return ns.shortMoneyText(entry.worth)
  elseif figure == "change7" then
    return changeText(entry.change[7], true)
  elseif figure == "change30" then
    return changeText(entry.change[30], true)
  elseif figure == "oldest" then
    return oldestText(entry)
  elseif figure == "mailGold" then
    if not entry.mailGold then
      return "—"
    end
    return ("%s  |cff999999seen %s%s|r"):format(ns.shortMoneyText(entry.mailGold.value), agoText(entry.mailGold.seenAt),
      entry.mailGold.partial and ", not all mails" or "")
  end
  local valued = entry.groups[figure]
  if not valued then
    return "—"
  end
  local seen = seenText(valued)
  if seen == "" then
    return ns.shortMoneyText(valued.value)
  end
  return ("%s  |cff999999%s|r"):format(ns.shortMoneyText(valued.value), seen)
end

local function findEntry(character)
  for _, entry in ipairs(report.characters) do
    if entry.character == character then
      return entry
    end
  end
  return nil
end

local function showList()
  shownCharacter = nil
  detailView:Hide()
  listView:Show()
end

-- Fills the detail view from the report, or goes back to the list when
-- the character is no longer in it.
local function fillDetail(startAtTop)
  local entry = findEntry(shownCharacter)
  if not entry then
    showList()
    return
  end
  detailTitle:SetText(characterName(entry))
  for _, cell in ipairs(detailFigures.cells) do
    cell.value:SetText(figureText(entry, cell.figure.id))
  end
  local elements = {}
  for _, item in ipairs(entry.items) do
    table.insert(elements, itemElement(item, entry.character))
  end
  ListView.compare(ITEM_COLUMNS, elements)
  itemScrollBox:SetDataProvider(CreateDataProvider(elements), not startAtTop and RETAIN_SCROLL or nil)
  noItems:SetShown(#elements == 0)
end

function showDetail(character)
  shownCharacter = character
  listView:Hide()
  detailView:Show()
  fillDetail(true)
end

-- The list keeps its scroll position, since it is rebuilt at every change
-- of money or inventory while the player may be scrolling it.
function rebuild()
  rebuildPending = false
  report = ns.netWorthReport()
  if not report then
    return
  end
  listBlock:SetPoint("TOPLEFT", 0, -showTotals())
  ListView.hide(COLUMNS, function(column)
    return column.shownIf ~= nil and report[column.shownIf] ~= true
  end)
  ListView.compare(COLUMNS, report.characters)
  scrollBox:SetDataProvider(CreateDataProvider(report.characters), RETAIN_SCROLL)
  noCharacters:SetShown(#report.characters == 0)
  if shownCharacter then
    fillDetail(false)
  end
end

-- Rebuilds a moment later, gathering a burst of changes into one, while
-- the section is on screen.
local function rebuildSoon()
  if pane and pane:IsVisible() and not rebuildPending then
    rebuildPending = true
    C_Timer.After(REBUILD_DELAY, function()
      if pane:IsVisible() then
        rebuild()
      else
        rebuildPending = false
      end
    end)
  end
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()

  listBlock = CreateFrame("Frame", nil, listView)
  listBlock:SetPoint("TOPLEFT")
  listBlock:SetPoint("BOTTOMRIGHT")

  ListView.headings(listBlock, COLUMNS, 0)
  scrollBox = ListView.scrollList(listBlock, -HEADING_HEIGHT, initRow)
  noCharacters = ListView.emptyText(listBlock, "No characters seen yet.", -HEADING_HEIGHT)
end

local function buildDetail()
  detailView = CreateFrame("Frame", nil, pane)
  detailView:SetAllPoints()
  detailView:Hide()

  local back = ns.button(detailView, "normal", "Back", showList)
  back:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetPoint("TOPLEFT")

  detailTitle = newText(detailView, "title")
  detailTitle:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)

  local columns = {}
  for index, ids in ipairs(DETAIL_FIGURES) do
    columns[index] = {}
    for _, id in ipairs(ids) do
      table.insert(columns[index], { id = id, label = FIGURE_LABELS[id] or GROUP_TEXT[id] })
    end
  end
  detailFigures = ns.figureGrid(detailView, columns)
  detailFigures:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP)

  local itemsBlock = CreateFrame("Frame", nil, detailView)
  itemsBlock:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP - detailFigures.height - SECTION_GAP)
  itemsBlock:SetPoint("BOTTOMRIGHT")
  ListView.headings(itemsBlock, ITEM_COLUMNS, 0)
  itemScrollBox = ListView.scrollList(itemsBlock, -HEADING_HEIGHT, initItemRow)
  noItems = ListView.emptyText(itemsBlock, "No items seen yet.", -HEADING_HEIGHT)
end

ns.onMoneyChange(rebuildSoon)
ns.onChange(function(changes)
  if changes.holdings or changes.sales or changes.values or changes.info then
    rebuildSoon()
  end
end)

ns.addMainWindowSection("gold", "Net worth", function(builtPane)
  pane = builtPane
  buildList()
  buildDetail()
  pane:SetScript("OnShow", rebuild)
end)
