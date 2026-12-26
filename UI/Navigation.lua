-- In-game layer: the main window's sections as the player picks between
-- them, laid out as the design chosen has it (UI/Design.lua, `nav`):
-- - "list": their names down the left, a symbol before each, in four groups
--   with a line between two;
-- - "rail": their symbols alone in a narrow strip, each name on hover;
-- - "pages": the list again, the section chosen the tab of the page beside
--   it;
-- - "tabs": the four groups as tabs in the title bar, and the sections of
--   the one chosen in a bar under it. A group's tab opens the section last
--   seen in it.
--
-- For UI/MainWindow.lua:
--   ns.Navigation.new(window, sections, onSelect) builds it on the window.
--     sections: { id, label }, in order; onSelect(id) runs when the player
--     picks one. It returns the navigation: nav:select(id) marks one.

local _, ns = ...

local Art = ns.Art

-- The groups, each named and beginning with a section, up to the next one's.
local GROUPS = {
  { label = "Now", from = "session" },
  { label = "Farms", from = "zones" },
  { label = "Gold", from = "sales" },
  { label = "Plan", from = "goals" },
}

local LIST_ROW, GROUP_GAP = 28, 13
local RAIL_ROW, RAIL_SIZE = 36, 32
local PAGE_ROW = 31
local GROUP_WIDTH, GROUP_HEIGHT = 74, 30
local BAR_HEIGHT, BAR_BUTTON = 36, 26
-- The brass of that bar, and the riveted plate round the window that has one.
-- Dark letters are on it down to its foot, so that can't be much darker.
local BAR_TOP, BAR_FOOT = { r = 0.84, g = 0.63, b = 0.23 }, { r = 0.77, g = 0.53, b = 0.18 }
local PLATE = 8
local PAPER = { r = 0.92, g = 0.84, b = 0.64 }

local Navigation = {}
Navigation.__index = Navigation

-- The colours of an entry: its name's ground and tone, and its symbol's.
local function paint(entry, ground, tone, iconTone)
  entry.label:SetGround(ground)
  entry.label:SetTone(tone)
  local color = ns.color(iconTone, ground)
  entry.icon:SetVertexColor(color.r, color.g, color.b)
end

-- Each kind: place(nav) lays the entries out, show(entry, isChosen) marks
-- one or clears its mark.
local KINDS = {}

local function placeInColumn(nav, x, width, rowHeight, gap)
  local y = -nav.design.window.title - 10
  for index, entry in ipairs(nav.entries) do
    if index > 1 and entry.startsGroup then
      y = y - gap
      entry.rule:SetShown(gap > 0)
      entry.rule:SetPoint("BOTTOMLEFT", entry, "TOPLEFT", 4, gap / 2)
      entry.rule:SetPoint("BOTTOMRIGHT", entry, "TOPRIGHT", -4, gap / 2)
    end
    entry:Show()
    entry:SetSize(width, rowHeight - 1)
    entry:SetPoint("TOPLEFT", nav.window, "TOPLEFT", x, y)
    entry.icon:SetSize(18, 18)
    entry.icon:SetPoint("LEFT", 9, 0)
    entry.label:Show()
    entry.label:SetPoint("LEFT", 34, 0)
    entry.light:set("Round", { color = ns.color("hover", "cover") })
    y = y - rowHeight
  end
end

KINDS.list = {
  place = function(nav)
    placeInColumn(nav, 12, nav.design.navWidth, LIST_ROW, GROUP_GAP)
    for _, entry in ipairs(nav.entries) do
      entry.mark:set("ButtonGold")
    end
  end,
  show = function(entry, isChosen)
    entry.mark:setShown(isChosen)
    paint(entry, isChosen and "main" or "cover", "value", isChosen and "value" or "accent")
  end,
}

KINDS.pages = {
  place = function(nav)
    placeInColumn(nav, 12, nav.design.navWidth - 4, PAGE_ROW, 0)
    for _, entry in ipairs(nav.entries) do
      entry.mark:set("TabLeft", { color = PAPER })
      -- The tab runs onto the page beside it.
      entry.mark:around(entry, 0, 3)
    end
  end,
  show = function(entry, isChosen)
    entry.mark:setShown(isChosen)
    paint(entry, isChosen and "main" or "cover", "value", "accent")
  end,
}

KINDS.rail = {
  place = function(nav)
    local y = -nav.design.window.title - 8
    for _, entry in ipairs(nav.entries) do
      entry:Show()
      entry:SetSize(RAIL_SIZE, RAIL_SIZE)
      entry:SetPoint("TOPLEFT", nav.window, "TOPLEFT", (nav.design.navWidth - RAIL_SIZE) / 2, y)
      entry.label:Hide()
      entry.icon:SetSize(18, 18)
      entry.icon:SetPoint("CENTER")
      entry.light:set("Pill", { color = ns.color("hover", "cover"), corner = RAIL_SIZE / 2 })
      y = y - RAIL_ROW
    end
  end,
  show = function(entry, isChosen)
    entry.mark:setShown(false)
    entry.coin:SetShown(isChosen)
    paint(entry, isChosen and "main" or "cover", "value", isChosen and "value" or "label")
  end,
}

KINDS.tabs = {
  place = function(nav)
    local x = 58
    for _, tab in ipairs(nav.groups) do
      tab:SetPoint("BOTTOMLEFT", nav.window, "TOPLEFT", x, -nav.design.window.title - PLATE)
      x = x + GROUP_WIDTH + 5
    end
    nav:placeBar()
  end,
  show = function(entry, isChosen)
    entry.mark:setShown(isChosen)
    paint(entry, isChosen and "cover" or "main", isChosen and "title" or "value", isChosen and "title" or "value")
  end,
}

-- The bar under the title: the entries of the group chosen, side by side.
function Navigation:placeBar()
  local x, y = 18, -self.design.window.title - PLATE - (BAR_HEIGHT - BAR_BUTTON) / 2
  for _, entry in ipairs(self.entries) do
    local isShown = entry.group == self.group
    entry:SetShown(isShown)
    if isShown then
      entry.icon:SetSize(16, 16)
      entry.icon:SetPoint("LEFT", 9, 0)
      entry.label:Show()
      entry.label:SetPoint("LEFT", 29, 0)
      entry:SetSize(math.ceil(entry.label:GetStringWidth()) + 40, BAR_BUTTON)
      entry:SetPoint("TOPLEFT", self.window, "TOPLEFT", x, y)
      entry.mark:set("Round", { color = { r = 0.12, g = 0.07, b = 0.03, a = 0.92 } })
      entry.light:set("Round", { color = { r = 1, g = 0.95, b = 0.8, a = 0.2 } })
      x = x + entry:GetWidth() + 4
    end
  end
end

-- How a group's tab is coloured, from top to bottom.
local CHOSEN_TAB = { color = { r = 1, g = 0.86, b = 0.5 }, bottom = { r = 0.75, g = 0.52, b = 0.13 } }
local OTHER_TAB = { color = { r = 0.35, g = 0.24, b = 0.12 }, bottom = { r = 0.2, g = 0.13, b = 0.06 } }

function Navigation:showGroups()
  for _, tab in ipairs(self.groups) do
    local isChosen = tab.group == self.group
    tab:SetShown(self.design.nav == "tabs")
    tab:SetSize(GROUP_WIDTH, GROUP_HEIGHT + (isChosen and 4 or 0))
    tab.back:set("TabTop", isChosen and CHOSEN_TAB or OTHER_TAB)
    tab.label:SetGround(isChosen and "main" or "cover")
    tab.label:SetTone(isChosen and "value" or "label")
  end
end

function Navigation:select(id)
  local kind = KINDS[self.design.nav]
  for _, entry in ipairs(self.entries) do
    if entry.id == id then
      self.group = entry.group
      self.lastSeen[entry.group] = id
    end
  end
  self.selected = id
  self:showGroups()
  if self.design.nav == "tabs" then
    self:placeBar()
  end
  for _, entry in ipairs(self.entries) do
    kind.show(entry, entry.id == id)
  end
end

function Navigation:layOut(design)
  self.design = design
  for _, entry in ipairs(self.entries) do
    entry:ClearAllPoints()
    entry.icon:ClearAllPoints()
    entry.label:ClearAllPoints()
    entry.mark:around(entry)
    entry.rule:Hide()
    entry.coin:Hide()
  end
  self.rail:SetShown(design.nav == "rail")
  self.bar:SetShown(design.nav == "tabs")
  KINDS[design.nav].place(self)
  if self.selected then
    self:select(self.selected)
  end
end

local function buildEntry(nav, section, onSelect)
  local entry = CreateFrame("Button", nil, nav.window)
  entry.id = section.id
  entry.mark, entry.light = Art.nine(entry, "BACKGROUND"), Art.nine(entry, "HIGHLIGHT")
  entry.coin = Art.picture(entry, "NavCoin", "BACKGROUND")
  entry.coin:SetPoint("TOPLEFT", -3, 3)
  entry.coin:SetPoint("BOTTOMRIGHT", 3, -3)
  entry.icon = Art.glyph(entry, section.id, 18)
  entry.label = ns.text(entry, "strong", "cover")
  entry.label:SetText(section.label)
  entry.rule = ns.rule(entry, "cover")
  entry:SetScript("OnClick", function()
    onSelect(section.id)
  end)
  entry:SetScript("OnEnter", function(self)
    if nav.design.nav == "rail" then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(section.label)
      GameTooltip:Show()
    end
  end)
  entry:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return entry
end

ns.Navigation = {}

function ns.Navigation.new(window, sections, onSelect)
  local nav = setmetatable({ window = window, entries = {}, groups = {}, lastSeen = {}, group = 1 }, Navigation)
  local group = 1
  for _, section in ipairs(sections) do
    local entry = buildEntry(nav, section, onSelect)
    if GROUPS[group + 1] and GROUPS[group + 1].from == section.id then
      group = group + 1
      entry.startsGroup = true
    end
    entry.group = group
    nav.lastSeen[group] = nav.lastSeen[group] or section.id
    table.insert(nav.entries, entry)
  end
  for index, each in ipairs(GROUPS) do
    local tab = CreateFrame("Button", nil, window)
    tab.group = index
    tab.back = Art.nine(tab, "BACKGROUND")
    Art.nine(tab, "HIGHLIGHT"):set("TabTop", { color = { r = 1, g = 0.95, b = 0.8, a = 0.15 } })
    tab.label = ns.text(tab, "strong", "cover")
    tab.label:SetPoint("CENTER")
    tab.label:SetText(each.label)
    tab:SetScript("OnClick", function()
      onSelect(nav.lastSeen[index])
    end)
    nav.groups[index] = tab
  end

  -- What the entries are on: the strip's edge, and the brass of the bar.
  nav.rail = ns.fill(window:CreateTexture(nil, "BORDER"), "line", "cover")
  nav.rail:SetWidth(1)
  nav.bar = window:CreateTexture(nil, "BORDER")
  nav.bar:SetHeight(BAR_HEIGHT)
  Art.gradient(nav.bar, BAR_TOP, BAR_FOOT)

  ns.onDesign(function(design)
    local titleFoot = -design.window.title
    nav.rail:SetPoint("TOPLEFT", design.navWidth or 0, titleFoot)
    nav.rail:SetPoint("BOTTOMLEFT", design.navWidth or 0, 4)
    nav.bar:SetPoint("TOPLEFT", PLATE, titleFoot - PLATE)
    nav.bar:SetPoint("TOPRIGHT", -PLATE, titleFoot - PLATE)
    nav:layOut(design)
  end)
  return nav
end
