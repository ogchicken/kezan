-- Money as the player types it, and money per hour. Plain functions, so
-- that /kz value and the Values section read prices the same way, and
-- every per-hour figure is computed alike. Money is shown with the
-- client's GetMoneyString, never from here.

local _, ns = ...

local Money = {}

local COPPER_PER = { g = 10000, s = 100, c = 1 }
local SECONDS_PER_HOUR = 3600

-- A price as typed, in whole copper, or nil when the text is not one. A
-- price is either amounts of gold, silver and copper, each a whole number
-- followed by g, s or c, in any order and each at most once ("1g20s",
-- "1g 20s 5c"); or a bare number of gold, rounded to the nearest copper
-- ("1.5").
function Money.parse(text)
  text = text:lower():match("^%s*(.-)%s*$")
  if text:match("^%d+%.?%d*$") or text:match("^%.%d+$") then
    return math.floor(tonumber(text) * COPPER_PER.g + 0.5)
  end
  if text == "" then
    return nil
  end
  local copper, seen = 0, {}
  while text ~= "" do
    local amount, unit, rest = text:match("^(%d+)%s*([gsc])%s*(.*)$")
    if not amount or seen[unit] then
      return nil
    end
    seen[unit] = true
    copper = copper + tonumber(amount) * COPPER_PER[unit]
    text = rest
  end
  return copper
end

-- `copper` over `seconds` of active time, as whole copper per hour,
-- rounded down; 0 with no active time. Used for GPH, net GPH and GPH
-- without the top drop.
function Money.perHour(copper, seconds)
  if seconds > 0 then
    return math.floor(copper * SECONDS_PER_HOUR / seconds)
  end
  return 0
end

ns.Money = Money
