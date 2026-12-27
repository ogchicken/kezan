-- Money as the player types it, money per hour, and money as plain text.
-- Plain functions, so that /kz value and the Item rules section read prices
-- the same way, and every per-hour figure is computed alike, and shown from
-- the same moment on. Money shown in the game is written by UI/Text.lua;
-- Money.text is only for text that leaves the game, such as a session copied
-- into Discord.

local _, ns = ...

local Money = {}

local COPPER_PER = { g = 10000, s = 100, c = 1 }
local SECONDS_PER_HOUR = 3600

-- The most copper a typed price may be: the largest whole number the
-- client keeps money in (2^31 - 1), about 214,748 gold.
Money.MAX_COPPER = 2147483647

local NOT_A_PRICE = "Type a price such as 1g20s, 1g 20s 5c or 1.5 (gold)."
local TOO_MUCH = "A price is at most 214748g 36s 47c."
local BELOW_COPPER = "A price below 1 copper can't be kept; type 0 for no value."
-- The reason Money.parse gives for such a price, so that a caller that
-- takes no 0 can say its own reason instead.
Money.BELOW_COPPER = BELOW_COPPER

-- The copper of an amount typed as gold, silver and copper ("1g20s", "1g
-- 20s 5c"), each a whole number followed by g, s or c, in any order and
-- each at most once, or nil when the text is not one. Not capped: a price
-- is (Money.parse), a gold goal has its own cap (Core/Goals.lua).
function Money.coinAmounts(text)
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

-- A price as typed, in whole copper, or nil and a reason the player can
-- read. A price is either amounts of gold, silver and copper, each a whole
-- number followed by g, s or c, in any order and each at most once
-- ("1g20s", "1g 20s 5c"); or a bare number of gold, rounded to the nearest
-- copper ("1.5"). It is at most Money.MAX_COPPER, and a bare number that
-- rounds to 0 copper is refused unless it is 0 itself, so that a price
-- typed as "0.00001" never becomes a fixed 0 by surprise.
function Money.parse(text)
  text = text:lower():match("^%s*(.-)%s*$")
  local copper
  if text:match("^%d+%.?%d*$") or text:match("^%.%d+$") then
    local gold = tonumber(text)
    copper = math.floor(gold * COPPER_PER.g + 0.5)
    if copper == 0 and gold ~= 0 then
      return nil, BELOW_COPPER
    end
  elseif text ~= "" then
    copper = Money.coinAmounts(text)
  end
  if not copper then
    return nil, NOT_A_PRICE
  elseif copper > Money.MAX_COPPER then
    return nil, TOO_MUCH
  end
  return copper
end

-- `copper` over `seconds` of active time, as whole copper per hour,
-- rounded toward zero, so that a loss is never shown bigger than it is;
-- 0 with no active time. Used for GPH, net GPH and GPH without the top
-- drop.
function Money.perHour(copper, seconds)
  if seconds <= 0 then
    return 0
  end
  local exact = copper * SECONDS_PER_HOUR / seconds
  local whole = math.floor(math.abs(exact))
  if exact < 0 and whole > 0 then
    return -whole
  end
  return whole
end

-- The least active time, in seconds, a rate per hour is shown for. Over less,
-- one drop reads as thousands of gold an hour.
Money.RATE_SECONDS = 60

-- What a session's figures and details call their rates per hour.
local RATES = { "gph", "netGph", "gphWithoutTop", "recentGph", "killsPerHour", "realsPerHour" }

-- Figures as the player is to see them: those of less than RATE_SECONDS of
-- active time lose their rates per hour, which then read "—". Changes
-- `figures`, which hold their activeTime, and returns them. The history
-- keeps its rates whatever the time; every table given out of the tracker
-- goes through here, so that no window decides this for itself.
function Money.withoutEarlyRates(figures)
  if figures.activeTime < Money.RATE_SECONDS then
    for _, name in ipairs(RATES) do
      figures[name] = nil
    end
  end
  return figures
end

-- A count's rate per hour as text (Money.perHour rounds it toward zero):
-- "<1" while some were counted but fewer than one an hour, so that kills
-- or Reals that happened never read as 0 an hour; "—" when there is no rate.
function Money.rateText(perHour, count)
  if perHour == nil then
    return "—"
  elseif perHour == 0 and (count or 0) > 0 then
    return "<1"
  end
  return tostring(perHour)
end

-- Money as plain text, without coin textures, for text the player copies
-- out of the game: "12g 34s 5c", coins that are 0 left out, "0c" for
-- nothing and a minus sign for a loss.
function Money.text(copper)
  local sign = copper < 0 and "-" or ""
  copper = math.abs(copper)
  local parts = {}
  for _, unit in ipairs({ "g", "s", "c" }) do
    local amount = math.floor(copper / COPPER_PER[unit])
    copper = copper - amount * COPPER_PER[unit]
    if amount > 0 then
      table.insert(parts, amount .. unit)
    end
  end
  if #parts == 0 then
    return "0c"
  end
  return sign .. table.concat(parts, " ")
end

ns.Money = Money
