-- Session core (ADR 0003): the word a mistyped one was likely meant to be,
-- for the /kz commands (Kezan.lua).

local _, ns = ...

local Spelling = {}

-- How many single slips turn `a` into `b`: a letter left out, added, taken for
-- another, or two neighbours swapped.
local function slips(a, b)
  local before, row = nil, {}
  for column = 0, #b do
    row[column] = column
  end
  for line = 1, #a do
    local next = { [0] = line }
    for column = 1, #b do
      local same = a:byte(line) == b:byte(column)
      next[column] = math.min(row[column] + 1, next[column - 1] + 1, row[column - 1] + (same and 0 or 1))
      if before and column > 1 and a:byte(line) == b:byte(column - 1) and a:byte(line - 1) == b:byte(column) then
        next[column] = math.min(next[column], before[column - 2] + 1)
      end
    end
    before, row = row, next
  end
  return row[#b]
end

-- The one of `words` that `typed`, in lower case, is closest to, or nil when
-- none is close: one slip in a word of up to 4 letters, two in a longer
-- one, and never as many as half its letters. What only lacks its end
-- ("sett" for "settings") is close too. Of several as close, the first.
function Spelling.nearest(typed, words)
  local nearest, fewest
  for _, word in ipairs(words) do
    local count = slips(typed, word)
    if #typed >= 3 and #word > #typed and word:sub(1, #typed) == typed then
      count = 1
    end
    local allowed = #word <= 4 and 1 or 2
    if count <= allowed and count * 2 < #word and (not fewest or count < fewest) then
      nearest, fewest = word, count
    end
  end
  return nearest
end

ns.Spelling = Spelling
