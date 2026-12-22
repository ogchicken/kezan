-- Session core (ADR 0003): a session's other gold, the money that quests
-- and trades moved while it ran. None of it was farmed, so it is in no
-- figure of the session: not raw gold, not costs, not the total nor any
-- GPH. Internal to the session core; the in-game layer reads
-- OtherGold.text.
--
-- A session keeps it as `otherGold` = { [category] = <copper> }, received
-- less given by money category (Core/Ledger.lua), nil until there is any.
-- Sessions stored before it was counted have none, and read as such.

local _, ns = ...

local OtherGold = {}

-- The money categories counted, in the order they are shown, and how each
-- reads.
local CATEGORIES = { "quest", "trade" }
local TEXT = { quest = "quests", trade = "trades" }

-- Adds a change of money, `delta` whole copper, positive when received
-- and negative when given, to a session. Any other category is ignored.
function OtherGold.add(session, category, delta)
  if not TEXT[category] or type(delta) ~= "number" or delta == 0 or delta ~= math.floor(delta) then
    return
  end
  local otherGold = session.otherGold or {}
  session.otherGold = otherGold
  otherGold[category] = (otherGold[category] or 0) + delta
end

-- A copy of a session's other gold, or nil when it has none.
function OtherGold.copy(otherGold)
  if type(otherGold) ~= "table" then
    return nil
  end
  local copy = {}
  for _, category in ipairs(CATEGORIES) do
    copy[category] = otherGold[category]
  end
  return next(copy) ~= nil and copy or nil
end

-- Other gold as the player reads it: "quests 3g 20s · trades 15g (not in
-- GPH)", with a minus sign where more was given than received. Nil when
-- there is none, or when what was given and received came to nothing.
-- money(copper): an amount that can be negative as text.
function OtherGold.text(otherGold, money)
  local parts = {}
  for _, category in ipairs(CATEGORIES) do
    local copper = otherGold and otherGold[category] or 0
    if copper ~= 0 then
      table.insert(parts, ("%s %s"):format(TEXT[category], money(copper)))
    end
  end
  if #parts == 0 then
    return nil
  end
  return table.concat(parts, " · ") .. " (not in GPH)"
end

ns.OtherGold = OtherGold
