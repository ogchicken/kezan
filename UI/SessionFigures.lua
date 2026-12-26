-- In-game layer: a session's figures, the top of the session detail
-- (UI/SessionDetail.lua), laid out as the design chosen has it
-- (UI/Design.lua). Every design has the same figures, those with no place of
-- their own in one in the tooltips of the others, and leads with the same
-- one: net GPH in large letters, how it stands against your usual here
-- (Core/Compare.lua) and, for the current session, its chart
-- (UI/ChartView.lua); Kezan keeps no chart of a stopped one. Then:
-- - "cards", Strongbox: four cards, each a figure and what belongs to it, and
--   a card with the haul, its safe part beside what needs the auction house;
-- - "column", Vault: everything else in a column at the right, down the whole
--   detail, so that the figures stay beside the lists;
-- - "ledger", Account book: twelve figures ruled in three columns;
-- - "gauge", Goblin workshop: a pressure gauge at the left, whose upright mark
--   is your usual here, six plates and the haul's bar. With nothing to
--   compare it has no needle, and says why.
-- Amounts are short, as in a table's cells, and a loss is in the design's
-- colour for one. Hovering any of them says it in
-- full, with the figures it goes with: so the spending and the consumables
-- behind the costs, or the days the haul takes to sell.
--
-- A session stored before a figure was counted has none: it reads "—".
--
-- ns.SessionFigures.new(parent) builds one, for UI/SessionDetail.lua:
--   figures.frame, its frame, for the caller to place by its top left corner;
--   figures:show(detail) fills it from a session detail, and returns how high
--     it is over what comes under it;
--   figures.actions, the frame a design with heroActions has room in for the
--     session's own buttons: place them from its right side.
-- ns.SessionFigures.railRoom() is how much of the pane's width, at its right,
-- the "column" layout takes, for what is under the figures to leave free.
-- ns.usualHereText(detail) says how a session stands against your usual here,
-- "+12% on your usual 54g here (9 sessions)", nil with nothing to compare,
-- for /kz stop too (UI/Commands.lua).

local _, ns = ...

local Art = ns.Art

local GAP = 8
local CARD_PADDING = 10
-- The large figure's line and the one under it.
local HEADLINE_HEIGHT, USUAL_HEIGHT = 28, 18
local ACTIONS_WIDTH, ACTIONS_HEIGHT = 150, 24
local RAIL_WIDTH, RAIL_GAP = 186, 24
local BAR_HEIGHT = 8

local function newText(parent, role, justify)
  local text = ns.text(parent, role)
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

-- A session's costs: its spending and the value of its consumables used, so
-- that Total less Costs is net gold. Nil for a session stored before either
-- was counted.
local function costs(detail)
  if detail.spent == nil and detail.consumedValue == nil then
    return nil
  end
  return (detail.spent or 0) + (detail.consumedValue or 0)
end

local function countOf(count)
  return count and tostring(count) or "—"
end

-- A raid night's deaths are its own, unknown for one marked afterwards.
local function deaths(detail)
  if detail.raid then
    return detail.raid.deaths
  end
  return detail.kills and (detail.deaths or 0)
end

-- What each figure is called, and its amount in copper or its text.
local FIGURES = {
  rawGold = { label = "Raw gold", copper = function(d) return d.rawGold end },
  items = { label = "Looted item value", copper = function(d) return d.lootedItemValue end },
  total = { label = "Total", copper = function(d) return d.total end },
  spent = { label = "Spending", copper = function(d) return d.spent end },
  consumed = { label = "Consumables used", copper = function(d) return d.consumedValue end },
  costs = { label = "Costs", copper = costs },
  net = { label = "Net gold", copper = function(d) return d.net end },
  gph = { label = "GPH", copper = function(d) return d.gph end },
  withoutTop = { label = "GPH w/o top drop", copper = function(d) return d.gphWithoutTop end },
  netGph = { label = "Net GPH", copper = function(d) return d.netGph end },
  active = { label = "Active time", text = function(d) return ns.activeTimeText(d.activeTime) end },
  safe = { label = "Safe", copper = function(_, haul) return haul.safe end },
  ah = { label = "Needs the AH", copper = function(_, haul) return haul.ah end },
  days = {
    label = "Time to sell",
    text = function(_, haul) return haul.days and ns.Haul.daysText(haul.days) or "—" end,
  },
  kills = { label = "Kills", text = function(d) return countOf(d.kills) end },
  nodes = { label = "Nodes", text = function(d) return countOf(d.nodes) end },
  killsPerHour = {
    label = "Kills an hour",
    text = function(d) return d.kills and ns.Money.rateText(d.killsPerHour, d.kills) or "—" end,
  },
  valuePerKill = { label = "Value per kill", copper = function(d) return d.valuePerKill end },
  costsPerKill = { label = "Costs per kill", copper = function(d) return d.costsPerKill end },
  netPerKill = { label = "Net per kill", copper = function(d) return d.netPerKill end },
  deaths = { label = "Deaths", text = function(d) return countOf(deaths(d)) end },
}

-- The figures that go together in a tooltip, and what it says of them.
local GROUPS = {
  net = {
    title = "Net gold", ids = { "total", "spent", "consumed", "net" },
    about = "What the session brought, less what you spent and the consumables you used.",
  },
  haul = {
    title = "What it brought", ids = { "rawGold", "items", "total" },
    about = "Raw gold is coin. Looted items count at Kezan's item values. The total has the Reals too, if there"
      .. " are any.",
  },
  rate = {
    title = "Gold per hour", ids = { "gph", "withoutTop", "netGph", "active" },
    about = "Over the active time, which leaves pauses out. GPH is before costs, net GPH after them. Without the"
      .. " top drop, GPH leaves out its most valuable single drop.",
  },
  kills = {
    title = "Kills", ids = { "kills", "killsPerHour", "valuePerKill", "costsPerKill", "netPerKill", "nodes", "deaths" },
    about = "A kill counts when you loot its corpse.",
  },
  safe = {
    title = "Safe versus AH", ids = { "safe", "ah", "days" },
    about = "Safe: the raw gold, and the items valued at their vendor value, which a merchant pays. Needs the AH:"
      .. " the items valued at an AH value, a fixed price or a disenchant value.",
  },
}
local GROUP_OF = {
  net = "net", costs = "net", total = "haul", rawGold = "haul", items = "haul", gph = "rate", withoutTop = "rate",
  active = "rate", safe = "safe", ah = "safe", days = "safe", kills = "kills", nodes = "kills",
  killsPerHour = "kills", netPerKill = "kills", deaths = "kills",
}

local function shownText(id, state, moneyText)
  local figure = FIGURES[id]
  if figure.text then
    return figure.text(state.detail, state.haul)
  end
  return moneyText(figure.copper(state.detail, state.haul))
end

local function short(id, state)
  return shownText(id, state, ns.shortMoneyText)
end

-- Writes a figure in the text that stands for it, a loss in its colour.
local function showFigure(text, id, state)
  local figure = FIGURES[id]
  text:SetText(short(id, state))
  text:SetTone(ns.moneyTone(figure.copper and figure.copper(state.detail, state.haul), "value"))
end

local function showGroup(owner, id, state)
  local group = GROUPS[id]
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:SetText(group.title)
  for _, each in ipairs(group.ids) do
    -- Known from TradeSkillMaster alone.
    if each ~= "days" or state.haul.days then
      GameTooltip:AddDoubleLine(FIGURES[each].label, shownText(each, state, ns.signedMoneyText), 1, 0.82, 0, 1,
        1, 1)
    end
  end
  GameTooltip:AddLine(group.about, 0.6, 0.6, 0.6, true)
  if id == "safe" and state.haul.days then
    GameTooltip:AddLine(("Time to sell: the units of each such item over how many sell a day across the region (TSM"
      .. " region). %s is the slowest."):format(state.haul.slowest), 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(ns.priceSourceCredit("tsm"), 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

local function showUsual(owner, state)
  local usual = state.usual
  GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText("Your usual here")
  if not usual then
    GameTooltip:AddLine(("It takes %d earlier sessions of 10 minutes or more that started in this zone."):format(
      ns.Compare.MIN_SESSIONS), 1, 1, 1, true)
    GameTooltip:Show()
    return
  end
  GameTooltip:AddLine(("The middle net GPH of your %d earlier sessions that started in %s, every character's,"
    .. " each of 10 minutes or more. Raid nights are left out."):format(usual.sessions,
    ns.startZoneText(state.detail.startZone)), 1, 1, 1, true)
  if usual.tooShort then
    GameTooltip:AddLine("This session is compared from 10 minutes of active time on.", 1, 1, 1, true)
  elseif usual.toCheck then
    GameTooltip:AddLine("This session has a price to check, so it isn't compared until you accept the price or give"
      .. " the item a rule.", 1, 1, 1, true)
  end
  if usual.sessions < ns.Compare.SOLID_SESSIONS then
    GameTooltip:AddLine(("With %d sessions it is a rough guide."):format(usual.sessions), 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

function ns.usualHereText(detail)
  local usual = ns.tracker:usualHere(detail)
  return usual and ns.Compare.line(usual, ns.shortMoneyText)
end

-- A region with a tooltip that lets clicks through, so that the window can
-- still be dragged by it.
local function hoverOnly(frame, onEnter)
  frame:SetMouseMotionEnabled(true)
  frame:SetMouseClickEnabled(false)
  frame:SetScript("OnEnter", onEnter)
  frame:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Net GPH in large letters with your usual here under it, and the chart
-- under that: `state` is what the figures show, for its tooltips.
local function newHeadline(parent, state)
  local headline = { gph = newText(parent, "headline"), label = newText(parent, "dim") }
  headline.label:SetPoint("BOTTOMLEFT", headline.gph, "BOTTOMRIGHT", 7, 3)
  headline.usual = newText(parent, "value")
  headline.who = newText(parent, "dim", "RIGHT")
  headline.hover = CreateFrame("Frame", nil, parent)
  hoverOnly(headline.hover, function(owner)
    -- Beside a gauge it says what that goes by, which a raid night has none of.
    if state.usual or ns.design().figures == "gauge" and state.detail.raid == nil then
      showUsual(owner, state)
    else
      showGroup(owner, "rate", state)
    end
  end)
  headline.chart = ns.ChartView.new(parent)

  -- At (x, y) of the parent, `width` wide, its chart `chartHeight` high.
  function headline:place(x, y, width, chartHeight)
    self.gph:SetPoint("TOPLEFT", x, y)
    self.usual:SetPoint("TOPLEFT", x, y - HEADLINE_HEIGHT - 1)
    self.who:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + width, y - HEADLINE_HEIGHT - 1)
    self.width = width
    self.hover:SetPoint("TOPLEFT", x, y)
    self.hover:SetSize(width, HEADLINE_HEIGHT + USUAL_HEIGHT - 2)
    self.chart.frame:SetPoint("TOPLEFT", x, y - HEADLINE_HEIGHT - USUAL_HEIGHT - 6)
    self.chart:setSize(width, chartHeight)
    self.chartHeight = chartHeight
  end

  -- How high it is, with its chart or without.
  function headline:show()
    local detail, usual = state.detail, state.usual
    -- Marked while it rests on a price to check, which a line under it names.
    self.gph:SetText(ns.shortMoneyText(detail.netGph) .. (detail.doubtfulItems and ns.CHECK_MARK or ""))
    self.gph:SetTone(detail.doubtfulItems and "warning" or ns.moneyTone(detail.netGph, "title"))
    self.label:SetText(detail.activeTime < ns.Money.RATE_SECONDS and "net GPH, from the first minute on"
      or "net GPH")
    self.usual:SetText(usual and ns.Compare.line(usual, ns.shortMoneyText) or "")
    self.usual:SetTone(usual and usual.tone or "value")
    self.who:SetText(detail.current
      and ("%s, %s"):format(ns.characterText(detail.character), ns.playedText(detail.startedAt)) or "")
    self.who:SetWidth(self.width - (usual and self.usual:GetStringWidth() + GAP or 0))
    self.chart.frame:SetShown(detail.current == true)
    if not detail.current then
      return HEADLINE_HEIGHT + (usual and USUAL_HEIGHT or 0)
    end
    self.chart:refresh(detail, usual)
    return HEADLINE_HEIGHT + USUAL_HEIGHT + 6 + self.chartHeight + ns.ChartView.AXIS_HEIGHT
  end
  return headline
end

-- A bar of the haul, its safe part in gold.
local function newSplit(parent)
  local split = CreateFrame("Frame", nil, parent)
  split:SetHeight(BAR_HEIGHT)
  local safe, rest = CreateFrame("Frame", nil, split), CreateFrame("Frame", nil, split)
  safe:SetPoint("TOPLEFT")
  safe:SetPoint("BOTTOMLEFT")
  rest:SetPoint("TOPRIGHT")
  rest:SetPoint("BOTTOMRIGHT")
  Art.nine(safe, "ARTWORK"):set("Meter", { corner = BAR_HEIGHT / 2 })
  local back = Art.nine(rest, "ARTWORK")
  ns.onDesign(function()
    back:set("Round", { color = ns.color("rest"), corner = BAR_HEIGHT / 2 })
  end)
  local haul
  local function show()
    local width = split:GetWidth()
    if not haul or width <= 0 then
      return
    end
    local share = haul.haul > 0 and haul.safe / haul.haul or 0
    -- Each part that is there at all is wide enough to see.
    local safeWidth = share > 0 and math.max(BAR_HEIGHT, width * share) or 0
    if share < 1 then
      safeWidth = math.min(safeWidth, width - BAR_HEIGHT - 2)
    end
    safe:SetShown(safeWidth > 0)
    safe:SetWidth(math.max(1, safeWidth))
    rest:SetShown(share < 1)
    rest:SetWidth(math.max(1, width - (safeWidth > 0 and safeWidth + 2 or 0)))
  end
  split:SetScript("OnSizeChanged", show)
  function split:SetHaul(given)
    haul = given
    show()
  end
  return split
end

-- A card with a figure on it: what it is, how much, and what belongs to it.
local function newCard(parent, group, state)
  local card = CreateFrame("Frame", nil, parent)
  ns.panel(card, "card")
  hoverOnly(card, function(owner)
    showGroup(owner, group, state)
  end)
  card.label, card.figure, card.more = newText(card, "label"), newText(card, "figure"), newText(card, "dim")
  for index, text in ipairs({ card.label, card.figure, card.more }) do
    text:SetPoint("LEFT", card, "TOPLEFT", CARD_PADDING, ({ -13, -30, -46 })[index])
    text:SetPoint("RIGHT", card, "TOPRIGHT", -4, ({ -13, -30, -46 })[index])
  end
  return card
end
local CARD_HEIGHT = 57
-- The haul's line on a card of its own.
local HAUL_CARD_HEIGHT = 26

-- Puts cards side by side over `width`.
local function placeCards(cards, y, width, gap)
  local each = (width - (#cards - 1) * gap) / #cards
  for index, card in ipairs(cards) do
    card:SetPoint("TOPLEFT", (index - 1) * (each + gap), y)
    card:SetSize(each, CARD_HEIGHT)
  end
end

local function killsLabel(detail)
  if not detail.kills then
    return "Kills"
  end
  local text = ns.countText(detail.kills, "kill")
  return (detail.nodes or 0) > 0 and ("%s, %s"):format(text, ns.countText(detail.nodes, "node")) or text
end

-- The two counts in one place, told apart as their names are.
local KILLS_AND_NODES = "Kills · nodes"
local function killsAndNodesText(detail)
  return ("%s · %s"):format(countOf(detail.kills), countOf(detail.nodes))
end

local function deathsText(detail)
  local count = deaths(detail)
  return count and ns.countText(count, "death") or "deaths unknown"
end

-- The haul's line: Safe and its amount at the left, what needs the auction
-- house at the right.
local function newHaulLine(parent, state)
  local line = CreateFrame("Frame", nil, parent)
  hoverOnly(line, function(owner)
    showGroup(owner, "safe", state)
  end)
  line.safe, line.ah = newText(line, "value"), newText(line, "value", "RIGHT")
  line.split = newSplit(line)
  function line:show()
    self.safe:SetText("|cffffd100Safe|r  " .. short("safe", state))
    self.ah:SetText("|cffffd100Needs the AH|r  " .. short("ah", state))
    self.split:SetHaul(state.haul)
  end
  return line
end

-- The layouts: each builds its parts in `frame` and returns a function that
-- fills them from `state` and gives their height.

local LAYOUTS = {}

function LAYOUTS.cards(frame, state)
  local hero = CreateFrame("Frame", nil, frame)
  hero:SetPoint("TOPLEFT")
  ns.panel(hero, "card")
  local headline = newHeadline(hero, state)
  frame.actions:SetPoint("TOPRIGHT", hero, "TOPRIGHT", -CARD_PADDING, -CARD_PADDING)
  local net, items, rate, kills = newCard(frame, "net", state), newCard(frame, "haul", state),
    newCard(frame, "rate", state), newCard(frame, "kills", state)
  local haul = newHaulLine(frame, state)
  ns.panel(haul, "card")
  haul.safe:SetPoint("LEFT", CARD_PADDING, 0)
  haul.days = newText(haul, "dim", "RIGHT")
  haul.days:SetPoint("RIGHT", -CARD_PADDING, 0)
  haul.split:SetPoint("LEFT", haul.safe, "RIGHT", 12, 0)
  haul.split:SetPoint("RIGHT", haul.ah, "LEFT", -12, 0)

  return function(width)
    headline:place(CARD_PADDING + 2, -CARD_PADDING, width - 2 * CARD_PADDING - 4, 62)
    local height = headline:show() + 2 * CARD_PADDING - (state.detail.current and 4 or 0)
    hero:SetSize(width, height)
    local y = -height - GAP
    placeCards({ net, items, rate, kills }, y, width, GAP)
    net.label:SetText("Net gold")
    showFigure(net.figure, "net", state)
    net.more:SetText(("after %s costs"):format(short("costs", state)))
    items.label:SetText("Looted item value")
    showFigure(items.figure, "items", state)
    items.more:SetText(("and %s raw gold"):format(short("rawGold", state)))
    rate.label:SetText("GPH")
    showFigure(rate.figure, "gph", state)
    rate.more:SetText(("%s w/o top drop"):format(short("withoutTop", state)))
    kills.label:SetText(killsLabel(state.detail))
    showFigure(kills.figure, "netPerKill", state)
    kills.figure:SetText(("%s|cff999999 each|r"):format(short("netPerKill", state)))
    kills.more:SetText(("%s an hour, %s"):format(short("killsPerHour", state), deathsText(state.detail)))
    y = y - CARD_HEIGHT - GAP
    haul:SetPoint("TOPLEFT", 0, y)
    haul:SetSize(width, HAUL_CARD_HEIGHT)
    haul:show()
    local days = state.haul.days and ("%s to sell"):format(ns.Haul.daysText(state.haul.days)) or ""
    haul.days:SetText(days)
    haul.ah:ClearAllPoints()
    if days == "" then
      haul.ah:SetPoint("RIGHT", -CARD_PADDING, 0)
    else
      haul.ah:SetPoint("RIGHT", haul.days, "LEFT", -10, 0)
    end
    return -y + HAUL_CARD_HEIGHT
  end
end

-- What the column at the right lists under the haul.
local RAIL = {
  { "rawGold", "items", "total", "costs", "net" },
  { "active", "gph", "withoutTop" },
  { "kills", "killsPerHour", "netPerKill", "nodes", "deaths" },
}

-- What parts its groups.
local RAIL_GROUP_GAP = 12

local function gridOf(frame, idColumns, options, state)
  local columns = {}
  for index, ids in ipairs(idColumns) do
    columns[index] = {}
    for _, id in ipairs(ids) do
      table.insert(columns[index], { id = id, label = FIGURES[id].label })
    end
  end
  options.onEnter = function(row, figure)
    showGroup(row, GROUP_OF[figure.id], state)
  end
  local grid = ns.figureGrid(frame, columns, options)
  function grid:show()
    for _, cell in ipairs(self.cells) do
      showFigure(cell.value, cell.figure.id, state)
    end
  end
  return grid
end

local function railWidth()
  return RAIL_WIDTH
end

function LAYOUTS.column(frame, state)
  local headline = newHeadline(frame, state)
  local rail = CreateFrame("Frame", nil, frame)
  rail:SetWidth(RAIL_WIDTH)
  local title = newText(rail, "heading")
  title:SetPoint("TOPLEFT")
  local split = newSplit(rail)
  split:SetPoint("TOPLEFT", 0, -20)
  split:SetPoint("TOPRIGHT", 0, -20)
  local haul = gridOf(rail, { { "safe", "ah" } }, { width = railWidth, isPlain = true }, state)
  haul:SetPoint("TOPLEFT", 0, -32)
  -- Only TradeSkillMaster tells how long the haul takes to sell.
  local days = gridOf(rail, { { "days" } }, { width = railWidth, isPlain = true }, state)
  days:SetPoint("TOPLEFT", haul, "BOTTOMLEFT")
  local grids = {}
  for index, ids in ipairs(RAIL) do
    grids[index] = gridOf(rail, { ids }, { width = railWidth }, state)
  end

  return function(width)
    local left = width - RAIL_WIDTH - RAIL_GAP
    rail:SetPoint("TOPLEFT", left + RAIL_GAP, 0)
    headline:place(0, 0, left, 104)
    title:SetText("Haul " .. ns.shortMoneyText(state.haul.haul))
    split:SetHaul(state.haul)
    haul:show()
    days:show()
    days:SetShown(state.haul.days ~= nil)
    local y = -32 - haul.height - (state.haul.days and days.height or 0)
    for _, grid in ipairs(grids) do
      y = y - RAIL_GROUP_GAP
      grid:SetPoint("TOPLEFT", 0, y)
      grid:show()
      y = y - grid.height
    end
    rail:SetHeight(-y)
    return headline:show() + 2
  end
end

local LEDGER = {
  { "rawGold", "items", "costs", "net" },
  { "gph", "withoutTop", "safe", "ah" },
  { "kills", "killsPerHour", "netPerKill", "deaths" },
}

function LAYOUTS.ledger(frame, state)
  local headline = newHeadline(frame, state)
  frame.actions:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
  local grid = gridOf(frame, LEDGER, {}, state)
  return function(width)
    headline:place(0, 0, width, 72)
    local y = -headline:show() - GAP
    grid:SetPoint("TOPLEFT", 0, y)
    grid:show()
    for _, cell in ipairs(grid.cells) do
      if cell.figure.id == "kills" and (state.detail.nodes or 0) > 0 then
        cell.label:SetText(KILLS_AND_NODES)
        cell.value:SetText(killsAndNodesText(state.detail))
      elseif cell.figure.id == "kills" then
        cell.label:SetText("Kills")
      end
    end
    return -y + grid.height
  end
end

-- The gauge: the part of its drawing used, its hub, and how long the needle
-- is, in the game's units.
local GAUGE_WIDTH, GAUGE_HEIGHT = 190, 116
local HUB_X, HUB_Y = 95, 96
local NEEDLE_LENGTH, NEEDLE_WIDTH, HUB_SIZE = 62, 5, 18
-- Its words, inside the coloured arc: how far from the hub's middle those at
-- the ends are, and how high over it the usual's and the reason for no needle.
local END_X, USUAL_Y, REASON_Y = 46, 47, 24

local function newGauge(parent, state)
  local gauge = CreateFrame("Frame", nil, parent)
  gauge:SetSize(GAUGE_WIDTH, GAUGE_HEIGHT)
  local dial = Art.picture(gauge, "Gauge", "BACKGROUND")
  dial:SetAllPoints()
  dial:SetTexCoord(0, 2 * GAUGE_WIDTH / 512, 0, 2 * GAUGE_HEIGHT / 256)
  local needle = gauge:CreateLine(nil, "ARTWORK")
  needle:SetTexture(Art.FOLDER .. "Line")
  needle:SetVertexColor(0.17, 0.1, 0.01)
  needle:SetThickness(NEEDLE_WIDTH)
  local hub = Art.picture(gauge, "Hub", "OVERLAY")
  hub:SetSize(HUB_SIZE, HUB_SIZE)
  hub:SetPoint("CENTER", gauge, "TOPLEFT", HUB_X, -HUB_Y)
  hoverOnly(gauge, function(owner)
    showUsual(owner, state)
  end)
  local function word(justify)
    local text = ns.text(gauge, "small", "main")
    text:SetTone("value")
    text:SetJustifyH(justify)
    return text
  end
  local least, most, middle, reason = word("CENTER"), word("CENTER"), word("CENTER"), word("CENTER")
  least:SetPoint("CENTER", hub, "CENTER", -END_X, 0)
  most:SetPoint("CENTER", hub, "CENTER", END_X, 0)
  reason:SetPoint("CENTER", hub, "CENTER", 0, REASON_Y)
  middle:SetText("usual")

  -- Upright at your usual here, full over at twice that, and flat at nothing
  -- or a loss; with a usual of nothing or a loss, full over or flat for better
  -- or worse. While there is no usual, or the session isn't compared, too
  -- short or with a price to check, a needle would say something nobody
  -- knows: there is none.
  function gauge:show()
    local usual = state.usual
    local isCompared = usual ~= nil and not usual.tooShort and not usual.toCheck
    local isGain = not usual or usual.median > 0
    dial:SetDesaturated(not isCompared)
    needle:SetShown(isCompared)
    least:SetText(isGain and "0" or "worse")
    most:SetText(isGain and "2x" or "better")
    reason:SetText(isCompared and "" or not usual and "no usual yet" or usual.toCheck and "price to check"
      or "from 10 min on")
    middle:ClearAllPoints()
    if not isCompared then
      middle:SetPoint("CENTER", hub, "CENTER", 0, USUAL_Y)
      return
    end
    local share
    if isGain then
      share = math.max(0, math.min(2, usual.netGph / usual.median)) / 2
    else
      share = usual.netGph > usual.median and 1 or usual.netGph == usual.median and 0.5 or 0
    end
    -- On the side of the mark the needle isn't, so that it never covers it.
    if share < 0.5 then
      middle:SetPoint("LEFT", hub, "CENTER", 4, USUAL_Y)
    else
      middle:SetPoint("RIGHT", hub, "CENTER", -4, USUAL_Y)
    end
    local turn = math.pi * (1 - share)
    needle:SetStartPoint("TOPLEFT", self, HUB_X - 8 * math.cos(turn), -HUB_Y - 8 * math.sin(turn))
    needle:SetEndPoint("TOPLEFT", self, HUB_X + NEEDLE_LENGTH * math.cos(turn), -HUB_Y + NEEDLE_LENGTH * math.sin(turn))
  end
  return gauge
end

function LAYOUTS.gauge(frame, state)
  local gauge = newGauge(frame, state)
  local headline = newHeadline(frame, state)
  local net, items, rate, top, kills, each = newCard(frame, "net", state), newCard(frame, "haul", state),
    newCard(frame, "rate", state), newCard(frame, "rate", state), newCard(frame, "kills", state),
    newCard(frame, "kills", state)
  local haul = newHaulLine(frame, state)
  haul.safe:SetPoint("LEFT")
  haul.ah:SetPoint("RIGHT")
  haul.split:SetPoint("LEFT", haul.safe, "RIGHT", 12, 0)
  haul.split:SetPoint("RIGHT", haul.ah, "LEFT", -12, 0)

  return function(width)
    local detail = state.detail
    -- A raid night isn't measured against your usual here.
    local hasGauge = detail.raid == nil
    gauge:SetPoint("TOPLEFT")
    gauge:SetShown(hasGauge)
    gauge:show()
    local left = hasGauge and GAUGE_WIDTH + 18 or 0
    headline:place(left, detail.current and 0 or hasGauge and -34 or 0, width - left, 52)
    local height = headline:show()
    if hasGauge then
      height = GAUGE_HEIGHT
    end
    local y = -height - GAP
    placeCards({ net, items, rate, top, kills, each }, y, width, 7)
    net.label:SetText("Net gold")
    showFigure(net.figure, "net", state)
    net.more:SetText(short("costs", state) .. " costs")
    items.label:SetText("Looted item value")
    showFigure(items.figure, "items", state)
    items.more:SetText(short("rawGold", state) .. " raw gold")
    rate.label:SetText("GPH")
    showFigure(rate.figure, "gph", state)
    rate.more:SetText("before costs")
    top.label:SetText("GPH w/o top drop")
    showFigure(top.figure, "withoutTop", state)
    top.more:SetText("before costs")
    local hasNodes = (detail.nodes or 0) > 0
    kills.label:SetText(hasNodes and KILLS_AND_NODES or "Kills")
    kills.figure:SetText(hasNodes and killsAndNodesText(detail) or countOf(detail.kills))
    kills.more:SetText(short("killsPerHour", state) .. " an hour")
    each.label:SetText("Net per kill")
    showFigure(each.figure, "netPerKill", state)
    each.more:SetText(deathsText(detail))
    y = y - CARD_HEIGHT - 6
    haul:SetPoint("TOPLEFT", 0, y)
    haul:SetSize(width, 16)
    haul:show()
    return -y + 16
  end
end

local SessionFigures = {}
SessionFigures.__index = SessionFigures

function SessionFigures:show(detail)
  self.state.detail = detail
  self.state.usual = ns.tracker:usualHere(detail)
  self.state.haul = ns.Haul.of(detail)
  local kind = ns.design().figures
  local layout = self.layouts[kind]
  if not layout then
    layout = { frame = CreateFrame("Frame", nil, self.frame) }
    layout.frame:SetAllPoints()
    layout.frame.actions = CreateFrame("Frame", nil, layout.frame)
    layout.frame.actions:SetSize(ACTIONS_WIDTH, ACTIONS_HEIGHT)
    layout.fill = LAYOUTS[kind](layout.frame, self.state)
    self.layouts[kind] = layout
  end
  for _, each in pairs(self.layouts) do
    each.frame:SetShown(each == layout)
  end
  self.actions = layout.frame.actions
  local height = layout.fill(ns.paneWidth())
  self.frame:SetSize(ns.paneWidth(), height)
  return height
end

ns.SessionFigures = {}

function ns.SessionFigures.new(parent)
  local figures = setmetatable({ layouts = {}, state = {} }, SessionFigures)
  figures.frame = CreateFrame("Frame", nil, parent)
  return figures
end

function ns.SessionFigures.railRoom()
  return ns.design().figures == "column" and RAIL_WIDTH + RAIL_GAP or 0
end
