-- In-game layer: the texts of Kezan's windows. A text is asked for by the
-- part it plays, and takes its size, face and colour from the design chosen
-- (UI/Design.lua), again whenever the player picks another.
--
-- ns.text(parent, role, ground) makes one and returns it, a font string of
-- the game's for the caller to place. ground: what it is on, "page" unless
-- given (UI/Design.lua). role, one of:
--   value, label, dim: a figure or a cell, what it is called, a remark;
--   small: a remark in the smallest letters, as under a chart;
--   strong, figure: a value that stands out, a little and more;
--   heading, title: over a part of a view, over a window;
--   headline: the one figure a view is about.
-- Beside a font string's own methods it has:
--   text:SetTone(name) gives it another of the palette's colours, by name;
--   text:SetGround(ground) puts it on another ground;
--   text:SetRole(role) has it play another part, for a row that is a heading
--     at one time and a line at another.
-- Its SetText and SetTextColor take what the game's take. The colours in a
-- text's own marks, and one given as numbers, become the design's
-- (ns.toneOf), an item's name loses its brackets, and coins grow with the
-- letters. A secret text goes to the game as it is.
--
-- ns.qualityColor(quality) is the colour of an item quality
-- (Enum.ItemQuality): the player's own where they changed it in the game's
-- settings.

local _, ns = ...

local toneOf, color = ns.toneOf, ns.color

-- Each role's font in the game, its tone, and how large its coins are when
-- they are to be smaller than its letters.
local ROLES = {
  value = { font = "GameFontNormalSmall2", tone = "value" },
  label = { font = "GameFontNormalSmall2", tone = "label" },
  dim = { font = "GameFontNormalSmall2", tone = "dim" },
  small = { font = "GameFontNormalSmall", tone = "dim" },
  strong = { font = "GameFontNormal", tone = "value" },
  figure = { font = "GameFontNormalMed2", tone = "value", coin = 12 },
  heading = { font = "GameFontNormal", tone = "title" },
  title = { font = "GameFontNormalLarge", tone = "title" },
  headline = { font = "GameFontNormalHuge2", tone = "title", coin = 15 },
}

-- The game's own letters throw a shadow, which on a light page only blurs
-- them.
local SHADOW_ALPHA = 0.9

local QUALITY_COLORS = {
  [0] = { r = 0.62, g = 0.62, b = 0.62 },
  { r = 1, g = 1, b = 1 },
  { r = 0.12, g = 1, b = 0 },
  { r = 0, g = 0.44, b = 0.87 },
  { r = 0.64, g = 0.21, b = 0.93 },
  { r = 1, g = 0.5, b = 0 },
  { r = 0.9, g = 0.8, b = 0.5 },
  { r = 0, g = 0.8, b = 1 },
}

function ns.qualityColor(quality)
  local own = ColorManager and ColorManager.GetColorDataForItemQuality(quality)
  return own or QUALITY_COLORS[quality] or QUALITY_COLORS[1]
end

local texts = {}

-- The colour marks of a text, in the design's colours.
local function recoloured(given, ground)
  local toneCode = ns.Design.toneCode
  given = given:gsub("|cff(%x%x%x%x%x%x)", function(code)
    return "|cff" .. toneCode(code:lower(), ground)
  end)
  -- An item's name is coloured by its quality's number.
  return (given:gsub("|cnIQ(%d+):", function(quality)
    local tone = ns.qualityColor(tonumber(quality))
    return "|cff" .. toneCode(("%02x%02x%02x"):format(tone.r * 255, tone.g * 255, tone.b * 255), ground)
  end))
end

local function asShown(state, given)
  if type(given) ~= "string" or not given:find("|", 1, true) then
    return given
  end
  given = given:gsub("|h%[(.-)%]|h", "|h%1|h")
  if state.role.coin then
    given = given:gsub("(MoneyFrame\\UI%-%a+Icon):0:0:", ("%%1:%d:%d:"):format(state.role.coin, state.role.coin))
  end
  return recoloured(given, state.ground)
end

local function showColor(state)
  local tone = state.tone and color(state.tone, state.ground)
    or state.rgb and toneOf(state.rgb.r, state.rgb.g, state.rgb.b, state.ground)
    or color(state.role.tone, state.ground)
  state.setColor(state.text, tone.r, tone.g, tone.b)
end

local function showText(state)
  if state.given ~= nil then
    state.setText(state.text, asShown(state, state.given))
  end
end

local function showFont(state, design)
  local text = state.text
  text:SetFontObject(design.fonts and design.fonts[state.roleName] or state.role.font)
  local onLight = design.colors[state.ground].isLight
  text:SetShadowOffset(1, -1)
  text:SetShadowColor(0, 0, 0, onLight and 0 or SHADOW_ALPHA)
  showColor(state)
end

function ns.text(parent, roleName, ground)
  local role = ROLES[roleName]
  local text = parent:CreateFontString(nil, "OVERLAY", role.font)
  local state = {
    text = text, role = role, roleName = roleName, ground = ground or "page",
    setText = text.SetText, setColor = text.SetTextColor,
  }

  function text:SetText(given)
    if ns.isSecret(given) then
      state.given = nil
      state.setText(self, given)
      return
    end
    state.given = given
    state.setText(self, asShown(state, given))
  end

  function text:SetTextColor(r, g, b)
    state.tone, state.rgb = nil, { r = r, g = g, b = b }
    showColor(state)
  end

  function text:SetTone(name)
    if state.tone ~= name then
      state.tone, state.rgb = name, nil
      showColor(state)
    end
  end

  function text:SetGround(name)
    if state.ground ~= name then
      state.ground = name
      showFont(state, ns.design())
      showText(state)
    end
  end

  function text:SetRole(name)
    if state.roleName ~= name then
      state.role, state.roleName = ROLES[name], name
      showFont(state, ns.design())
      showText(state)
    end
  end

  table.insert(texts, state)
  showFont(state, ns.design())
  return text
end

ns.onDesign(function(design)
  for _, state in ipairs(texts) do
    showFont(state, design)
    showText(state)
  end
end)
