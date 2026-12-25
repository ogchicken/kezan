-- In-game layer: Kezan's own drawings (Media/Design, drawn by
-- Media/source/draw_design.py), and how each is cut and put on a frame. The
-- designs (UI/Design.lua) say which drawing goes where.
--
-- A drawing with round corners is shown as nine pieces, so that its corners
-- keep their shape at any size: four corners, four edges that stretch one
-- way, and a middle that stretches both. A drawing is made at two pixels for
-- each unit of the game's UI, so that it stays sharp on a large screen.
--
-- For other modules, ns.Art:
--   nine(frame, layer, sublevel) puts nine pieces on `frame`, showing
--     nothing until it is given a drawing, and returns them:
--     nine:set(name, options) shows the drawing `name`. options, each may be
--       left out: color, a tint { r, g, b, a }; bottom, the colour the tint
--       runs to from top to bottom; corner, the corners' size, in place of
--       the drawing's own, for a small frame; outset, how far it reaches
--       past the frame, in place of the drawing's own.
--     nine:setShown(shown); nine:around(region, left, right, top, bottom)
--       puts it around another region of the frame than the frame itself,
--       that many units past each side.
--   glyph(parent, name, size, layer) is a texture of one of the symbols, for
--     the caller to place and to tint with SetVertexColor; setGlyph(texture,
--     name) makes it another.
--   picture(parent, name, layer) is a texture of a whole drawing.
--   FOLDER is where the drawings are, for a texture that is made otherwise.
--   gradient(texture, top, bottom) fills a texture with a colour that runs
--     to another from top to bottom.

local _, ns = ...

local FOLDER = "Interface\\AddOns\\Kezan\\Media\\Design\\"

-- The drawings cut in nine: the drawing's side in pixels, its corner's, and
-- how many units of it, its shadow, lie outside the frame.
local NINES = {
  WindowStrongbox = { side = 128, corner = 48, outset = 6 },
  WindowVault = { side = 128, corner = 48, outset = 6 },
  WindowBook = { side = 128, corner = 56, outset = 6 },
  WindowWorkshop = { side = 128, corner = 48, outset = 6 },
  PanelStrongbox = { side = 64, corner = 26, outset = 3 },
  PanelVault = { side = 64, corner = 26, outset = 3 },
  PanelBook = { side = 64, corner = 26, outset = 3 },
  PanelWorkshop = { side = 64, corner = 26, outset = 3 },
  ButtonBrown = { side = 64, corner = 16 },
  ButtonGold = { side = 64, corner = 16 },
  ButtonDark = { side = 64, corner = 16 },
  Round = { side = 32, corner = 14 },
  RoundEdge = { side = 32, corner = 14 },
  Pill = { side = 64, corner = 24 },
  PillEdge = { side = 64, corner = 24 },
  TabTop = { side = 32, corner = 14 },
  TabLeft = { side = 32, corner = 14 },
  Meter = { side = 32, corner = 14 },
  PageEdge = { side = 64, corner = 24 },
}
local PIXELS_PER_UNIT = 2

-- The symbols of the Glyphs drawing, eight in a row, row by row.
local GLYPHS = {
  "session", "bags", "history", "zones", "dungeons", "mobs", "nodes", "items",
  "raids", "sales", "ledger", "gold", "goals", "records", "values", "settings",
  "close", "search", "open", "back", "check",
}
local GLYPH_COLUMNS, GLYPH_ROWS = 8, 4
local glyphPlace = {}
for index, name in ipairs(GLYPHS) do
  glyphPlace[name] = index - 1
end

local WHITE = { r = 1, g = 1, b = 1 }

local Art = { FOLDER = FOLDER }

local function colorOf(color)
  return CreateColor(color.r, color.g, color.b, color.a or 1)
end

local Nine = {}
Nine.__index = Nine

-- Where the pieces lie: column by column, 1 to 3, and row by row.
local function eachPiece(nine, run)
  for row = 1, 3 do
    for column = 1, 3 do
      run(nine.pieces[(row - 1) * 3 + column], column, row)
    end
  end
end

-- Puts the nine pieces around the region.
function Nine:place()
  local region, corner, outset = self.region, self.corner, self.outset
  local left, right = -outset - self.left, outset + self.right
  local top, bottom = outset + self.top, -outset - self.bottom
  local xs = { { "LEFT", left }, { "LEFT", left + corner }, { "RIGHT", right - corner }, { "RIGHT", right } }
  local ys = { { "TOP", top }, { "TOP", top - corner }, { "BOTTOM", bottom + corner }, { "BOTTOM", bottom } }
  eachPiece(self, function(piece, column, row)
    local x, y, toX, toY = xs[column], ys[row], xs[column + 1], ys[row + 1]
    piece:ClearAllPoints()
    piece:SetPoint("TOPLEFT", region, y[1] .. x[1], x[2], y[2])
    piece:SetPoint("BOTTOMRIGHT", region, toY[1] .. toX[1], toX[2], toY[2])
  end)
end

function Nine:set(name, options)
  options = options or {}
  local art = NINES[name]
  local cut = art.corner / art.side
  local cuts = { 0, cut, 1 - cut, 1 }
  local top = options.color or WHITE
  local bottom = options.bottom
  eachPiece(self, function(piece, column, row)
    piece:SetTexture(FOLDER .. name)
    piece:SetTexCoord(cuts[column], cuts[column + 1], cuts[row], cuts[row + 1])
    if bottom then
      -- The corners and the edges beside them keep one colour each; the
      -- middle runs from the one to the other.
      piece:SetVertexColor(1, 1, 1, 1)
      piece:SetGradient("VERTICAL", colorOf(row == 1 and top or bottom), colorOf(row == 3 and bottom or top))
    else
      piece:SetVertexColor(top.r, top.g, top.b, top.a or 1)
    end
  end)
  self.corner = options.corner or art.corner / PIXELS_PER_UNIT
  self.outset = options.outset or art.outset or 0
  self:place()
end

function Nine:setShown(shown)
  for _, piece in ipairs(self.pieces) do
    piece:SetShown(shown)
  end
end

function Nine:around(region, left, right, top, bottom)
  self.region = region
  self.left, self.right, self.top, self.bottom = left or 0, right or 0, top or 0, bottom or 0
  if self.corner then
    self:place()
  end
end

function Art.nine(frame, layer, sublevel)
  local nine = setmetatable({ pieces = {} }, Nine)
  nine:around(frame)
  for index = 1, 9 do
    nine.pieces[index] = frame:CreateTexture(nil, layer, nil, sublevel)
  end
  return nine
end

function Art.setGlyph(texture, name)
  local place = glyphPlace[name]
  local column, row = place % GLYPH_COLUMNS, math.floor(place / GLYPH_COLUMNS)
  texture:SetTexCoord(column / GLYPH_COLUMNS, (column + 1) / GLYPH_COLUMNS, row / GLYPH_ROWS, (row + 1) / GLYPH_ROWS)
end

function Art.glyph(parent, name, size, layer)
  local texture = parent:CreateTexture(nil, layer or "ARTWORK")
  texture:SetTexture(FOLDER .. "Glyphs")
  texture:SetSize(size, size)
  Art.setGlyph(texture, name)
  return texture
end

function Art.picture(parent, name, layer, sublevel)
  local texture = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
  texture:SetTexture(FOLDER .. name)
  return texture
end

function Art.gradient(texture, top, bottom)
  texture:SetColorTexture(1, 1, 1, 1)
  texture:SetGradient("VERTICAL", colorOf(bottom), colorOf(top))
end

ns.Art = Art
