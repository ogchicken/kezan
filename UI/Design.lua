-- In-game layer: the designs, the four looks the player can choose between
-- in the settings (UI/Settings.lua), with /kz design, or from the coin in the
-- main window: Strongbox, Vault, Account book and Goblin workshop. A design is
-- data: its colours, which drawings (UI/Art.lua) its windows, panels and
-- buttons use, how its main window is laid out and how it shows tables and a
-- session's figures. The files that draw something ask for what they need by
-- name and never by design, and are told when the player picks another, so
-- that it changes at once, without a reload.
--
-- A palette is the colours of one kind of ground: `page`, what lists and
-- figures are on; `cover`, a window's title and sections; `button` and
-- `main`, the two kinds of button. The names of its colours:
--   value, label, dim, title: text; accent: a chart's line, a mark;
--   better, worse, warning: a figure that says so; line: what parts two
--   rows; card, cardEdge, well: a card, its edge and a box to type in;
--   hover: a row under the mouse; link: a text that is clicked.
-- `ground` is the shade of the ground a text is hardest to read on: the
-- lightest of a dark one, the darkest of a light one. Every colour a text is
-- written in stands out from it by LEAST_CONTRAST or more.
--
-- The choice is KezanDB.design, a design's id; absent, or an id this version
-- hasn't got, it is the first.
--
-- For other modules:
--   ns.design() is the design chosen, a table as below.
--   ns.onDesign(run) calls run(design) now and each time another is chosen,
--     in the order asked, for a file to colour and place what it built.
--   ns.paneWidth() is how wide a section's pane is in it.
--   ns.color(name, ground) is one of the palette's colours, { r, g, b, a };
--     ground is "page" unless given.
--   ns.toneOf(r, g, b, ground) is the colour that stands for one the game or
--     the rest of Kezan gave: white, the game's label yellow and its grey are
--     the palette's own, and any other, such as an item quality's, is lifted
--     on a dark ground and darkened on a light one until it can be read.
--   ns.Design.LIST, the designs in the order offered; ns.Design.choose(id)
--     picks one and keeps it; ns.Design.load() reads the choice, once the
--     saved variables are there.

local _, ns = ...

-- A colour from its code, as "f8eed8", with its alpha.
local function hex(code, alpha)
  return {
    r = tonumber(code:sub(1, 2), 16) / 255,
    g = tonumber(code:sub(3, 4), 16) / 255,
    b = tonumber(code:sub(5, 6), 16) / 255,
    a = alpha or 1,
  }
end

-- A palette from another, with some of its colours changed.
local function with(palette, changes)
  local copy = {}
  for name, color in pairs(palette) do
    copy[name] = color
  end
  for name, color in pairs(changes) do
    copy[name] = color
  end
  return copy
end

local LEATHER = {
  value = hex("f8eed8"), label = hex("c9b088"), dim = hex("a58d66"), title = hex("ffe9a8"),
  accent = hex("eebb48"), better = hex("a5dc68"), worse = hex("f2917a"), warning = hex("ffab4a"),
  line = hex("b07a24", 0.25), card = hex("140903", 0.65), cardEdge = hex("b07a24", 0.4),
  well = hex("000000", 0.45), wellEdge = hex("b07a24", 0.5), hover = hex("eebb48", 0.10),
  chosen = hex("c98d16", 0.35), chosenEdge = hex("c98d16", 0.6), chosenText = hex("ffe9a8"),
  bar = hex("eebb48", 0.55), rest = hex("8f6d43"), link = hex("eebb48"), ground = hex("35220f"),
}
local VAULT = with(LEATHER, {
  ground = hex("261c14"),
  card = hex("ffffff", 0.03), cardEdge = hex("b07a24", 0.24), line = hex("b07a24", 0.2),
})
local WORKSHOP = with(LEATHER, { accent = hex("e6a23c"), better = hex("a6e34f"), ground = hex("251910") })
local PAPER = {
  value = hex("2d1b0a"), label = hex("553818"), dim = hex("604222"), title = hex("4a2904"),
  accent = hex("a8730f"), better = hex("24540f"), worse = hex("862610"), warning = hex("783800"),
  line = hex("7a5223", 0.24), card = hex("fff6d8", 0.45), cardEdge = hex("7a5223", 0.4),
  well = hex("fff6d8", 0.55), wellEdge = hex("7a5223", 0.55), hover = hex("7a5223", 0.14),
  chosen = hex("7a5223", 0.22), chosenEdge = hex("7a5223", 0), chosenText = hex("4a2904"),
  bar = hex("c08a24", 0.6), rest = hex("9c7c4d"), link = hex("654300"), ground = hex("d4b67d"),
  isLight = true,
}
local BUTTON = with(LEATHER, { value = hex("f8eed8"), label = hex("f8eed8"), ground = hex("543716") })
local MAIN = with(PAPER, { value = hex("3a2203"), label = hex("3a2203"), ground = hex("c4862e") })

-- What a design says beside its colours and drawings:
--   window: the main window's size, its least height, its title bar's height;
--   pane: how far a section's pane is in from the window's edges;
--   nav: how the sections are listed (UI/Navigation.lua), and navWidth, the
--     width that takes; coin: the size of the coin in the corner; hasBand:
--     whether the title bar is lit from above;
--   tabs: what marks the chosen one of a row of choices (UI/Widgets.lua);
--   table: how far a table's rows are in from its edges, and hasCard, whether
--     it lies on a card (UI/ListView.lua); hasBars: whether money that is
--     compared has a bar beside it;
--   figures: how a session's figures are laid out (UI/SessionFigures.lua),
--     and heroActions, whether Pause and Stop are among them;
--     sessions: how the History lists sessions, a table unless "cards";
--   fonts: other fonts of the game's than the usual, by a text's role
--     (UI/Lettering.lua).
local LIST = {
  {
    id = "strongbox", label = "Strongbox", about = "Brass and leather, with every figure on a card of its own.",
    colors = { page = LEATHER, cover = LEATHER, button = BUTTON, main = MAIN },
    art = { window = "WindowStrongbox", panel = "PanelStrongbox", button = "ButtonBrown", main = "ButtonGold" },
    window = { width = 826, height = 646, minHeight = 600, title = 50 },
    pane = { left = 172, right = 14, top = 60, bottom = 14 },
    nav = "list", navWidth = 150, coin = 58, hasBand = true, tabs = "pill",
    table = { inset = 10, hasCard = true }, figures = "cards", heroActions = true, sessions = "cards",
  },
  {
    id = "vault", label = "Vault", about = "Dark and slim: symbols down the side and the widest tables.",
    colors = { page = VAULT, cover = VAULT, button = BUTTON, main = MAIN },
    art = { window = "WindowVault", panel = "PanelVault", button = "ButtonDark", main = "ButtonGold" },
    window = { width = 826, height = 646, minHeight = 632, title = 46 },
    pane = { left = 72, right = 16, top = 58, bottom = 14 },
    nav = "rail", navWidth = 56, coin = 34, tabs = "line",
    table = { inset = 2 }, hasBars = true, figures = "column", fonts = { headline = "GameFontNormalHuge4" },
  },
  {
    id = "book", label = "Account book", about = "A parchment page in a leather cover, ruled like a ledger.",
    colors = { page = PAPER, cover = LEATHER, button = BUTTON, main = MAIN },
    art = { window = "WindowBook", panel = "PanelBook", button = "ButtonBrown", main = "ButtonGold", page = true },
    window = { width = 826, height = 646, minHeight = 600, title = 48 },
    pane = { left = 164, right = 28, top = 62, bottom = 24 },
    nav = "pages", navWidth = 138, coin = 34, tabs = "page",
    table = { inset = 2 }, figures = "ledger", heroActions = true,
    fonts = { title = "QuestTitleFont", heading = "Fancy14Font" },
  },
  {
    id = "workshop", label = "Goblin workshop", about = "Riveted brass with tabs along the top and a pressure gauge.",
    colors = { page = WORKSHOP, cover = WORKSHOP, button = BUTTON, main = MAIN },
    art = { window = "WindowWorkshop", panel = "PanelWorkshop", button = "ButtonBrown", main = "ButtonGold" },
    window = { width = 826, height = 690, minHeight = 660, title = 46 },
    pane = { left = 24, right = 24, top = 104, bottom = 60 },
    nav = "tabs", coin = 36, tabs = "pill",
    table = { inset = 2 }, hasBars = true, figures = "gauge",
  },
}

local byId = {}
for _, design in ipairs(LIST) do
  byId[design.id] = design
end

local chosen = LIST[1]
local listeners = {}

function ns.design()
  return chosen
end

function ns.onDesign(run)
  table.insert(listeners, run)
  run(chosen)
end

function ns.paneWidth()
  return chosen.window.width - chosen.pane.left - chosen.pane.right
end

function ns.color(name, ground)
  return chosen.colors[ground or "page"][name]
end

-- The colours that stand for one of the palette's own, by their code: the
-- game's white, label yellow and greys, and the greens and reds Kezan's own
-- texts are written in.
local STANDS_FOR = {
  ffffff = "value", ffd100 = "label", ["999999"] = "dim", ["808080"] = "dim",
  ["40c040"] = "better", ["40ff40"] = "better", e04040 = "worse", ff4040 = "worse", ff3333 = "worse",
  ff9933 = "warning",
}

-- How far a text's colour stands out from its ground at least, as the Web
-- Content Accessibility Guidelines measure it and ask for letters this small.
local LEAST_CONTRAST = 4.5
-- How much nearer to white or black a colour is taken at a time until it does.
local STEP = 0.04

local function lightOf(color)
  local function part(value)
    return value <= 0.03928 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * part(color.r) + 0.7152 * part(color.g) + 0.0722 * part(color.b)
end

local function contrast(one, other)
  local a, b = lightOf(one), lightOf(other)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

-- A colour that can be read on the palette's ground, as near to the one given
-- as can be.
local function readable(r, g, b, palette)
  local goal = palette.isLight and 0 or 1
  local tone, share = { r = r, g = g, b = b, a = 1 }, 0
  while contrast(tone, palette.ground) < LEAST_CONTRAST and share < 1 do
    share = share + STEP
    tone.r, tone.g, tone.b = r + (goal - r) * share, g + (goal - g) * share, b + (goal - b) * share
  end
  return tone
end

-- The colours found so far, by palette and then by code: a list asks for the
-- same few with every row.
local found = {}

local function byteOf(part)
  return math.floor(math.max(0, math.min(1, part)) * 255 + 0.5)
end

local function codeOf(r, g, b)
  return ("%02x%02x%02x"):format(byteOf(r), byteOf(g), byteOf(b))
end

function ns.toneOf(r, g, b, ground)
  local palette = chosen.colors[ground or "page"]
  local code = codeOf(r, g, b)
  local name = STANDS_FOR[code]
  if name then
    return palette[name]
  end
  found[palette] = found[palette] or {}
  local tone = found[palette][code]
  if not tone then
    tone = readable(r, g, b, palette)
    found[palette][code] = tone
  end
  return tone
end

local Design = { LIST = LIST }

-- The code of a tone, for a text's colour marks.
function Design.toneCode(code, ground)
  local tone = ns.toneOf(tonumber(code:sub(1, 2), 16) / 255, tonumber(code:sub(3, 4), 16) / 255,
    tonumber(code:sub(5, 6), 16) / 255, ground)
  return codeOf(tone.r, tone.g, tone.b)
end

local function show(design)
  if design ~= chosen then
    chosen = design
    ns.callEach(listeners, design)
  end
end

function Design.choose(id)
  local design = byId[id]
  if design then
    KezanDB.design = design.id
    show(design)
  end
end

function Design.load()
  show(byId[KezanDB.design] or LIST[1])
end

-- The design a player's word names: its id, its name or the start of either.
function Design.find(word)
  word = word:lower()
  for _, design in ipairs(LIST) do
    if design.id:find(word, 1, true) == 1 or design.label:lower():find(word, 1, true) then
      return design
    end
  end
  return nil
end

ns.Design = Design

ns.addCommand("design", "show the designs, or choose one, such as /kz design vault", function(rest)
  if (rest or "") == "" then
    ns.print("The designs, chosen with /kz design and a name:")
    for _, design in ipairs(LIST) do
      ns.print(("  %s%s: %s"):format(design.label, design == chosen and " (chosen)" or "", design.about))
    end
    return
  end
  local design = Design.find(rest)
  if not design then
    ns.print(("There is no design %s. /kz design lists them."):format(rest))
    return
  end
  Design.choose(design.id)
  ns.print(("%s it is."):format(design.label))
end)
