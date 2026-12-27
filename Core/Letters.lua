-- Session core (ADR 0003): lower case for text in any of the game's
-- languages. Lua's own lower() is promised for A to Z alone, so a search
-- for "ä" or a Cyrillic name would find only what was typed with the same
-- capitals. This one knows the two-byte UTF-8 letters the game's names
-- use besides: Latin with accents and Cyrillic.

local _, ns = ...

local Letters = {}

-- The code point of the small letter of a capital from U+0080 to U+07FF, or
-- nil for any other character.
local function smallOf(code)
  if code >= 0xC0 and code <= 0xDE and code ~= 0xD7 then
    return code + 0x20 -- À to Þ, but for the multiplication sign
  elseif code == 0x178 then
    return 0xFF -- Ÿ
  elseif code >= 0x410 and code <= 0x42F then
    return code + 0x20 -- А to Я
  elseif code >= 0x400 and code <= 0x40F then
    return code + 0x50 -- Ѐ to Џ, Ё among them
  elseif code == 0x130 or code == 0x138 or code == 0x149 then
    return nil -- İ, ĸ and ŉ, which are no half of a pair
  elseif (code >= 0x139 and code <= 0x148) or (code >= 0x179 and code <= 0x17E) then
    return code % 2 == 1 and code + 1 or nil -- Ĺ to ň and Ź to ž, capitals odd
  elseif code >= 0x100 and code <= 0x177 then
    return code % 2 == 0 and code + 1 or nil -- the rest of Ā to ŷ, capitals even
  end
  return nil
end

local small = {}
for code = 0xC0, 0x42F do
  local other = smallOf(code)
  if other then
    small[string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)] =
      string.char(0xC0 + math.floor(other / 64), 0x80 + other % 64)
  end
end

-- `text` in lower case, for comparing and searching. Text that is not whole
-- UTF-8 comes back with only its whole letters changed.
function Letters.lower(text)
  text = text:gsub("[A-Z]+", string.lower)
  return (text:gsub("[\195-\208][\128-\191]", small))
end

ns.Letters = Letters
