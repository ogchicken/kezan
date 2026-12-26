-- In-game layer: the parts Kezan's windows are made of, each in the look of
-- the design chosen (UI/Design.lua), and in another's as soon as the player
-- picks it: panels, buttons, choices, boxes to type and tick in, meters,
-- lines. Texts are in UI/Lettering.lua, lists in UI/ListView.lua.
--
-- For other modules:
--   ns.panel(frame, kind, corner) draws a frame's ground and returns the pieces
--     (UI/Art.lua's nine). kind: "window", the main window; "popup", any
--     other window, with the design's page in it; "card", a card on a page;
--     "well", a box something is typed in. corner: how round a card's or
--     a well's corners are, when not as usual.
--   ns.button(parent, kind, text, onClick) is a button, "main" for the one
--     that does what a view is for, "normal" for the rest; ns.closeButton
--     (parent) one that hides `parent`, for the caller to place.
--   ns.iconButton(parent, glyph, size, ground) is one of a symbol alone.
--   ns.choiceButton(parent, label, height, onClick) is one of a set of
--     choices, as wide as its label: button:SetSelected(isSelected),
--     button:SetLabel(text).
--   ns.choiceRow(parent, choices, height, onChoose) is a row of them, side
--     by side: choices is a list of { id, label }, onChoose(id) runs when one
--     is picked. row:SetChoice(id) marks one; row.buttons[id] is its button;
--     row.width, its width now. Place the row by its left side.
--   ns.addRowHighlight(row) lights a row under the mouse, and returns the
--     light, which a row that does nothing hides.
--   ns.fill(texture, name, ground) colours a texture with one of the
--     palette's colours; ns.rule(parent, ground) is a thin line, for the
--     caller to place.
--   ns.labelledLine(parent, place, label) is a line of a session's detail,
--     as wide as `parent`: line.label, then line.value, in the column all of
--     them share. place: 1 for its first line; each is ns.LINE_HEIGHT high.
--   ns.fillLine(line, text) gives a line that is alone in its block its
--     value, on as many rows as it needs, and returns the block's height.
--   ns.meter(parent) is a bar that fills: meter:SetValue(share, isDone).
--   ns.checkBox(parent, label, onClick), ns.inputBox(parent, template) and
--     ns.dropdown(parent) are the game's own, dressed; onClick(isChecked)
--     runs when the player ticks it. ns.typedText(editBox, holder) gives the
--     text typed in an edit box of another kind the look of theirs; holder:
--     the game's scrolling edit box it is in, if it is in one.
-- A file that gives a button of these a script of its own for the mouse over
-- it hooks it (HookScript), since the button has one already.

local _, ns = ...

local Art = ns.Art

local BUTTON_LIGHT = { r = 1, g = 0.93, b = 0.7, a = 0.14 }
local DISABLED_ALPHA = 0.45
-- A choice's width past its label's, and when the label can't be measured.
local CHOICE_PADDING = 22
local FALLBACK_LABEL_WIDTH = 60
local CHOICE_GAP = 4

-- Textures of one colour.
local fills = {}

local function showFill(fill)
  local tone = ns.color(fill.name, fill.ground)
  fill.texture:SetColorTexture(tone.r, tone.g, tone.b, tone.a)
end

function ns.fill(texture, name, ground)
  local fill = { texture = texture, name = name, ground = ground }
  table.insert(fills, fill)
  showFill(fill)
  return texture
end

ns.onDesign(function()
  for _, fill in ipairs(fills) do
    showFill(fill)
  end
end)

function ns.rule(parent, ground)
  local rule = parent:CreateTexture(nil, "BORDER")
  rule:SetHeight(1)
  return ns.fill(rule, "line", ground)
end

-- A line of a detail: what it says and what that is.

ns.LINE_HEIGHT = 16
-- Where the values start, and how much of that a label leaves free.
local VALUE_LEFT, LABEL_GAP = 110, 6
-- What parts a value on several rows from the next line.
local WRAPPED_GAP = 4

function ns.labelledLine(parent, place, label)
  local y = -(place - 1) * ns.LINE_HEIGHT
  local line = { label = ns.text(parent, "label"), value = ns.text(parent, "value") }
  line.label:SetPoint("TOPLEFT", 0, y)
  line.label:SetWidth(VALUE_LEFT - LABEL_GAP)
  line.value:SetPoint("TOPLEFT", VALUE_LEFT, y)
  line.value:SetPoint("TOPRIGHT", 0, y)
  for _, text in pairs(line) do
    -- Both from the top, so that a value on two rows starts level with its
    -- label.
    text:SetJustifyV("TOP")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
  end
  line.label:SetText(label or "")
  return line
end

function ns.fillLine(line, text)
  line.value:SetWordWrap(true)
  line.value:SetText(text)
  local height = line.value:GetStringHeight()
  if ns.isSecret(height) or not height or height <= ns.LINE_HEIGHT then
    return ns.LINE_HEIGHT
  end
  return math.ceil(height) + WRAPPED_GAP
end

function ns.addRowHighlight(row)
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  return ns.fill(highlight, "hover")
end

-- Panels.

-- How far a pop-up's page is in from its edges, in a design whose page is
-- not its cover.
local PAGE_INSET = 6

-- A sheet of the design's page on `frame`, `inset` in from its edges, hidden
-- in a design whose page is its cover.
function ns.sheet(frame, inset)
  local paper = Art.picture(frame, "Parchment", "BACKGROUND", 2)
  paper:SetPoint("TOPLEFT", inset, -inset)
  paper:SetPoint("BOTTOMRIGHT", -inset, inset)
  local edge = Art.nine(frame, "BACKGROUND", 3)
  edge:around(frame, -inset, -inset, -inset, -inset)
  edge:set("PageEdge")
  ns.onDesign(function(design)
    paper:SetShown(design.art.page == true)
    edge:setShown(design.art.page == true)
  end)
end

function ns.panel(frame, kind, corner)
  local pieces = Art.nine(frame, "BACKGROUND", 0)
  if kind == "window" then
    ns.onDesign(function(design)
      pieces:set(design.art.window)
    end)
    return pieces
  elseif kind == "popup" then
    ns.onDesign(function(design)
      pieces:set(design.art.panel)
    end)
    ns.sheet(frame, PAGE_INSET)
    return pieces
  end
  local edge = Art.nine(frame, "BACKGROUND", 1)
  ns.onDesign(function()
    pieces:set("Round", { color = ns.color(kind), corner = corner })
    edge:set("RoundEdge", { color = ns.color(kind .. "Edge"), corner = corner })
  end)
  return pieces, edge
end

-- Buttons.

local function dimWhenDisabled(button)
  button:HookScript("OnEnable", function(self)
    self:SetAlpha(1)
  end)
  button:HookScript("OnDisable", function(self)
    self:SetAlpha(DISABLED_ALPHA)
  end)
end

function ns.button(parent, kind, text, onClick)
  local button = CreateFrame("Button", nil, parent)
  local back = Art.nine(button, "BACKGROUND")
  local art = kind == "main" and "main" or "button"
  ns.onDesign(function(design)
    back:set(design.art[art])
  end)
  Art.nine(button, "HIGHLIGHT"):set("Round", { color = BUTTON_LIGHT })

  local label = ns.text(button, "value", art)
  label:SetPoint("CENTER")
  button:SetFontString(label)
  button:SetPushedTextOffset(0, -1)
  function button:SetText(given)
    label:SetText(given)
  end
  button:SetText(text or "")
  dimWhenDisabled(button)
  if onClick then
    button:SetScript("OnClick", onClick)
  end
  return button
end

function ns.iconButton(parent, glyph, size, ground)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.icon = Art.glyph(button, glyph, size - 6)
  button.icon:SetPoint("CENTER")
  local function tint(name)
    local tone = ns.color(name, ground)
    button.icon:SetVertexColor(tone.r, tone.g, tone.b)
  end
  ns.onDesign(function()
    tint("label")
  end)
  button:HookScript("OnEnter", function()
    tint("title")
  end)
  button:HookScript("OnLeave", function()
    tint("label")
  end)
  return button
end

function ns.closeButton(parent, ground)
  local button = ns.iconButton(parent, "close", 22, ground)
  button:SetScript("OnClick", function()
    parent:Hide()
  end)
  return button
end

-- Choices.

local function labelWidth(text)
  local width = text:GetStringWidth()
  if ns.isSecret(width) or not width or width <= 0 then
    return FALLBACK_LABEL_WIDTH
  end
  return width
end

-- How a choice looks in each of the designs' kinds: what marks the chosen
-- one, what lights the one under the mouse, and the chosen text's colour.
local CHOICE_LOOKS = {
  pill = function(button, height)
    button.mark:set("Pill", { color = ns.color("chosen"), corner = height / 2 })
    button.edge:set("PillEdge", { color = ns.color("chosenEdge"), corner = height / 2 })
    button.light:set("Pill", { color = ns.color("hover"), corner = height / 2 })
  end,
  page = function(button)
    button.mark:set("TabTop", { color = ns.color("chosen") })
    button.edge:set("TabTop", { color = ns.color("chosenEdge") })
    button.light:set("TabTop", { color = ns.color("hover") })
  end,
  -- Its mark is the line under it.
  line = function(button)
    button.light:set("Round", { color = ns.color("hover"), corner = 2 })
  end,
}

function ns.choiceButton(parent, label, height, onClick)
  local button = CreateFrame("Button", nil, parent)
  button.mark, button.edge = Art.nine(button, "BACKGROUND", 0), Art.nine(button, "BACKGROUND", 1)
  button.light = Art.nine(button, "HIGHLIGHT")
  button.underline = ns.fill(button:CreateTexture(nil, "ARTWORK"), "accent")
  button.underline:SetHeight(2)
  button.underline:SetPoint("BOTTOMLEFT")
  button.underline:SetPoint("BOTTOMRIGHT")
  button.label = ns.text(button, "value")
  button.label:SetPoint("CENTER")
  button.label:SetWordWrap(false)

  local isSelected = false
  local function show()
    local isLine = ns.design().tabs == "line"
    button.mark:setShown(isSelected and not isLine)
    button.edge:setShown(isSelected and not isLine)
    button.underline:SetShown(isSelected and isLine)
    button.label:SetTone(isSelected and "chosenText" or "label")
  end
  function button:SetSelected(selected)
    if isSelected ~= (selected == true) then
      isSelected = selected == true
      show()
    end
  end
  function button:SetLabel(text)
    self.label:SetText(text)
    self:SetSize(math.ceil(labelWidth(self.label)) + CHOICE_PADDING, height)
  end

  ns.onDesign(function(design)
    CHOICE_LOOKS[design.tabs](button, height)
    show()
  end)
  button:SetLabel(label)
  button:SetScript("OnClick", onClick)
  return button
end

function ns.choiceRow(parent, choices, height, onChoose)
  local row = CreateFrame("Frame", nil, parent)
  row.buttons = {}
  local before
  for _, choice in ipairs(choices) do
    local button = ns.choiceButton(row, choice.label, height, function()
      onChoose(choice.id)
    end)
    if before then
      button:SetPoint("LEFT", before, "RIGHT", CHOICE_GAP, 0)
    else
      button:SetPoint("LEFT")
    end
    row.buttons[choice.id] = button
    before = button
  end
  function row:SetChoice(id)
    for each, button in pairs(self.buttons) do
      button:SetSelected(each == id)
    end
  end
  -- Another design may have wider letters.
  ns.onDesign(function()
    local width = -CHOICE_GAP
    for _, choice in ipairs(choices) do
      local button = row.buttons[choice.id]
      button:SetLabel(choice.label)
      width = width + button:GetWidth() + CHOICE_GAP
    end
    row.width = width
    row:SetSize(width, height)
  end)
  return row
end

-- A bar that fills.

function ns.meter(parent)
  local meter = CreateFrame("Frame", nil, parent)
  local well = Art.nine(meter, "BACKGROUND")
  local filled = CreateFrame("Frame", nil, meter)
  filled:SetPoint("TOPLEFT")
  filled:SetPoint("BOTTOMLEFT")
  local gold = Art.nine(filled, "ARTWORK")
  local share, isDone = 0, false

  local function show()
    local width, height = meter:GetWidth(), meter:GetHeight()
    local corner = height / 2
    well:set("Round", { color = ns.color("well"), corner = corner })
    -- Its round ends need its height; less than that is no more to see.
    filled:SetWidth(math.max(height, width * share))
    filled:SetShown(share > 0 and width > 0)
    gold:set("Meter", { color = isDone and ns.color("better") or nil, corner = corner })
  end
  function meter:SetValue(newShare, done)
    share, isDone = math.max(0, math.min(1, newShare or 0)), done
    show()
  end
  meter:SetScript("OnSizeChanged", show)
  ns.onDesign(show)
  return meter
end

-- What the player types and ticks in. The game's own frames, their art
-- hidden, on Kezan's.

-- How far a box's ground reaches past the text in it.
local WELL_SIDE, WELL_EDGE = 7, 1

function ns.typedText(box, holder)
  ns.onDesign(function(design)
    local tone = ns.color("value")
    box:SetFontObject("GameFontNormalSmall2")
    box:SetTextColor(tone.r, tone.g, tone.b)
    -- The template goes back to the font and the colour it knows of with
    -- every text it is given.
    if holder then
      box.fontName = "GameFontNormalSmall2"
      holder:SetTextColor(CreateColor(tone.r, tone.g, tone.b))
    end
    box:SetShadowColor(0, 0, 0, design.colors.page.isLight and 0 or 0.9)
  end)
end

local function well(frame, side, edge, corner)
  for _, pieces in ipairs({ ns.panel(frame, "well", corner) }) do
    pieces:around(frame, side, side, edge, edge)
  end
end

function ns.inputBox(parent, template)
  local box = CreateFrame("EditBox", nil, parent, template or "InputBoxInstructionsTemplate")
  for _, name in ipairs({ "Left", "Right", "Middle" }) do
    box[name]:SetAlpha(0)
  end
  well(box, WELL_SIDE, WELL_EDGE)
  ns.typedText(box)
  box.Instructions:SetJustifyH("LEFT")
  -- The template gives a search box's symbol its own colours as it gains and
  -- loses the focus, and with every text.
  local function tintSymbol()
    if box.searchIcon then
      local tone = ns.color("dim")
      box.searchIcon:SetVertexColor(tone.r, tone.g, tone.b)
    end
  end
  box:HookScript("OnEditFocusGained", tintSymbol)
  box:HookScript("OnEditFocusLost", tintSymbol)
  box:HookScript("OnTextChanged", tintSymbol)
  ns.onDesign(function(design)
    local tone = ns.color("dim")
    box.Instructions:SetFontObject("GameFontNormalSmall2")
    box.Instructions:SetTextColor(tone.r, tone.g, tone.b)
    box.Instructions:SetShadowColor(0, 0, 0, design.colors.page.isLight and 0 or 0.9)
    tintSymbol()
  end)
  return box
end

function ns.dropdown(parent)
  local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  dropdown.Background:SetAlpha(0)
  dropdown.Arrow:SetAlpha(0)
  well(dropdown, 0, 0)
  local arrow = Art.glyph(dropdown, "open", 14, "OVERLAY")
  arrow:SetPoint("RIGHT", -6, 0)
  Art.nine(dropdown, "HIGHLIGHT"):set("Round", { color = BUTTON_LIGHT })
  dropdown.Text:ClearAllPoints()
  dropdown.Text:SetPoint("LEFT", 9, 0)
  dropdown.Text:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
  local function tintText()
    local tone = ns.color("value")
    dropdown.Text:SetTextColor(tone.r, tone.g, tone.b)
  end
  -- The template makes it white whenever the mouse comes, goes or presses.
  hooksecurefunc(dropdown, "OnButtonStateChanged", tintText)
  ns.onDesign(function(design)
    local mark = ns.color("label")
    dropdown.Text:SetFontObject("GameFontNormalSmall2")
    tintText()
    dropdown.Text:SetShadowColor(0, 0, 0, design.colors.page.isLight and 0 or 0.9)
    arrow:SetVertexColor(mark.r, mark.g, mark.b)
  end)
  return dropdown
end

local CHECK_SIZE, CHECK_CORNER = 16, 4

function ns.checkBox(parent, label, onClick)
  local box = CreateFrame("CheckButton", nil, parent)
  box:SetSize(CHECK_SIZE, CHECK_SIZE)
  well(box, 0, 0, CHECK_CORNER)
  local mark = Art.glyph(box, "check", CHECK_SIZE, "OVERLAY")
  mark:SetPoint("CENTER")
  ns.onDesign(function()
    local tone = ns.color("accent")
    mark:SetVertexColor(tone.r, tone.g, tone.b)
  end)
  box.label = ns.text(box, "value")
  box.label:SetPoint("LEFT", box, "RIGHT", 6, 0)
  box.label:SetText(label)

  local setChecked = box.SetChecked
  function box:SetChecked(checked)
    setChecked(self, checked)
    mark:SetShown(checked == true)
  end
  box:SetScript("OnClick", function(self)
    mark:SetShown(self:GetChecked())
    onClick(self:GetChecked())
  end)
  box:SetChecked(false)
  -- A click on what it says ticks it too.
  box:SetHitRectInsets(0, -math.ceil(labelWidth(box.label)) - 8, -2, -2)
  return box
end
