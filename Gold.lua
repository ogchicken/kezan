-- In-game layer: the Gold section of the main window. It shows
-- ledger:characters(): the money of every character the ledger has seen,
-- totalled per faction and overall, then every character in a ScrollBox
-- list, the richest first, with its faction and when it was last seen.
-- Totals per faction are kept apart: each faction has its own auction
-- house, and a total that lumped them together would mislead.
--
-- Money.lua notes the logged-in character at every change of its money,
-- so its row is always up to date; it reads "Now" for when it was seen.
-- The section is rebuilt whenever its pane is shown and, while it is on
-- screen, after every change of money.

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local FIGURE_HEIGHT = 16
local LABEL_WIDTH = 140
local SECTION_GAP = 8

-- How a faction's tag reads; a tag not listed reads as given.
local FACTION_TEXT = { Alliance = "Alliance", Horde = "Horde" }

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

local function lastSeenText(entry)
  if entry.character == ns.characterKey() then
    return "Now"
  end
  if not entry.seenAt then
    return "Unknown"
  end
  return ns.timestampText(entry.seenAt)
end

-- The list's columns, left to right, as ListView.lua's: heading, width,
-- justification and how a character's cell reads.
local COLUMNS = {
  { heading = "Character", width = 160, justify = "LEFT", text = characterName },
  { heading = "Faction", width = 80, justify = "LEFT", text = function(entry) return factionText(entry.faction) end },
  {
    heading = "Gold", width = 140, justify = "RIGHT",
    text = function(entry) return GetMoneyString(entry.money) end,
  },
  { heading = "Last seen", width = 110, justify = "RIGHT", text = lastSeenText },
}

local pane -- the section's pane, built with the main window
local totalLines = {} -- { label, value } font strings, made as needed
local listBlock, scrollBox, noCharacters

-- Fills a list row from a character. The ScrollBox recycles row frames,
-- so a frame gets its cells the first time it is used.
local function initRow(row, entry)
  if not row.cells then
    row.cells = ListView.cells(row, COLUMNS, "GameFontHighlightSmall")
    ns.addRowHighlight(row)
  end
  for index, column in ipairs(COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
end

local function fontString(template)
  local text = pane:CreateFontString(nil, "OVERLAY", template)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

-- The total line at `index`, made the first time it is wanted. Its value
-- reaches the pane's right edge: money with coin icons and a count of
-- characters is wider than a column.
local function totalLine(index)
  local line = totalLines[index]
  if not line then
    local y = -(index - 1) * FIGURE_HEIGHT
    line = {
      label = fontString("GameFontNormalSmall"),
      value = fontString("GameFontHighlightSmall"),
    }
    line.label:SetWidth(LABEL_WIDTH)
    line.label:SetPoint("TOPLEFT", 0, y)
    line.value:SetPoint("TOPLEFT", LABEL_WIDTH, y)
    line.value:SetPoint("TOPRIGHT", 0, y)
    totalLines[index] = line
  end
  line.label:Show()
  line.value:Show()
  return line
end

local function characterCount(count)
  if count == 1 then
    return "1 character"
  end
  return ("%d characters"):format(count)
end

-- Shows a line per faction and one for every character, then places the
-- list below them.
local function showTotals(characters)
  local lines = {}
  for _, faction in ipairs(characters.factions) do
    table.insert(lines, {
      label = factionText(faction.faction),
      value = ("%s  (%s)"):format(GetMoneyString(faction.money), characterCount(faction.characters)),
    })
  end
  table.insert(lines, {
    label = "All characters",
    value = ("%s  (%s)"):format(GetMoneyString(characters.total), characterCount(#characters.characters)),
  })
  for index, text in ipairs(lines) do
    local line = totalLine(index)
    line.label:SetText(text.label)
    line.value:SetText(text.value)
  end
  for index = #lines + 1, #totalLines do
    totalLines[index].label:Hide()
    totalLines[index].value:Hide()
  end
  listBlock:SetPoint("TOPLEFT", 0, -#lines * FIGURE_HEIGHT - SECTION_GAP)
end

-- The list keeps its scroll position, since it is rebuilt at every change
-- of money while the player may be scrolling it.
local function rebuild()
  local characters = ns.ledger:characters()
  showTotals(characters)
  scrollBox:SetDataProvider(CreateDataProvider(characters.characters), ScrollBoxConstants.RetainScrollPosition)
  noCharacters:SetShown(#characters.characters == 0)
end

local function buildList()
  listBlock = CreateFrame("Frame", nil, pane)
  listBlock:SetPoint("BOTTOMRIGHT")

  ListView.headings(listBlock, COLUMNS, 0)
  scrollBox = ListView.scrollList(listBlock, -HEADING_HEIGHT, initRow)
  noCharacters = ListView.emptyText(listBlock, "No characters seen yet.")
  noCharacters:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT - 4)
end

ns.onMoneyChange(function()
  if pane and pane:IsVisible() then
    rebuild()
  end
end)

ns.addMainWindowSection("gold", "Gold", function(builtPane)
  pane = builtPane
  buildList()
  pane:SetScript("OnShow", rebuild)
end)
