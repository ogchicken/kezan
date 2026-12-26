-- Session core (ADR 0003): your usual here. How a session's net GPH stands
-- against the median of the player's earlier sessions in the same start
-- zone, worked out whenever it is read and never saved. Internal to the
-- session core; only the tracker calls Compare.usual.
--
-- Earlier sessions are the stopped ones, of every character, that started
-- before this one: a session stopped long ago is measured against what
-- was usual then. Left out are raid nights, whose costs are not a
-- farm's, those under 10 minutes of active time, whose GPH says little,
-- those with a price to check (Core/PriceDoubt.lua), and
-- those stored before spending was counted, which have no net GPH.
-- The median, so that one lucky drop doesn't move what is usual.

local _, ns = ...

local Compare = {}

-- The fewest earlier sessions to compare with, and the fewest to colour
-- the line by.
Compare.MIN_SESSIONS = 3
Compare.SOLID_SESSIONS = 5

-- The least active time, in seconds, of a session that counts, and of one
-- that is compared.
Compare.MIN_SECONDS = 600

-- From this change up (10 = 1000%) the line says "over 10 times" rather
-- than a percent nobody reads.
local MAX_CHANGE = 10

-- The median of a list of whole copper amounts, whole copper; sorts the
-- list.
local function medianOf(amounts)
  table.sort(amounts)
  local middle = math.floor(#amounts / 2)
  if #amounts % 2 == 1 then
    return amounts[middle + 1]
  end
  return math.floor((amounts[middle] + amounts[middle + 1]) / 2)
end

-- The usual net GPH where a session started, and how it stands against
-- it. session: a session detail or a stored session, { startZone,
-- startedAt, activeTime, netGph, kind, doubtfulItems }. Returns { median,
-- sessions, netGph, change, tooShort, toCheck, tone }: median the usual net GPH, sessions how
-- many it is of; change the session's net GPH over it as a share, 0.12 for
-- 12% more, nil when the median is 0 or below, since a share of a loss
-- says nothing; tooShort true while the session is under MIN_SECONDS, and
-- then it has no change or tone, and netGph is nil under a minute
-- (Money.withoutEarlyRates), nor has it while toCheck is true, as its
-- figures rest on a price to check (Core/PriceDoubt.lua); tone "better" or "worse", nil with fewer
-- than SOLID_SESSIONS sessions or no difference to see. Nil for a raid
-- night, an unknown start zone, a session with no net GPH, and with fewer
-- than MIN_SESSIONS earlier sessions.
function Compare.usual(history, session)
  local hasNoRateYet = session.activeTime < ns.Money.RATE_SECONDS
  if session.startZone == nil or session.netGph == nil and not hasNoRateYet or ns.Raid.isRaidNight(session) then
    return nil
  end
  local amounts = {}
  for _, stored in ipairs(history) do
    if stored.startZone == session.startZone and stored.startedAt < session.startedAt and stored.netGph ~= nil
      and stored.activeTime >= Compare.MIN_SECONDS and not ns.Raid.isRaidNight(stored) and not stored.doubtful then
      table.insert(amounts, stored.netGph)
    end
  end
  if #amounts < Compare.MIN_SESSIONS then
    return nil
  end
  local usual = { median = medianOf(amounts), sessions = #amounts, netGph = session.netGph }
  if session.activeTime < Compare.MIN_SECONDS then
    usual.tooShort = true
    return usual
  elseif session.doubtful or session.doubtfulItems then
    usual.toCheck = true
    return usual
  end
  local difference = usual.netGph - usual.median
  if usual.median > 0 then
    usual.change = difference / usual.median
  end
  -- A change that rounds to 0% is none.
  local same = difference == 0 or (usual.change and ns.TodayValues.percentText(usual.change) == "0%")
  if usual.sessions >= Compare.SOLID_SESSIONS and not same then
    usual.tone = difference > 0 and "better" or "worse"
  end
  return usual
end

-- The line on it: "+12% on your usual 54g here (9 sessions)"; "Over 10
-- times your usual 2g here (3 sessions)"; with a usual of 0 or below,
-- "Better than your usual -2g here (4 sessions)"; and for a session too
-- short to compare, or with a price to check, "Your usual here: 54g/h (9 sessions)".
-- moneyText(copper): money as the line shows it.
function Compare.line(usual, moneyText)
  local money = moneyText(usual.median)
  local count = ("(%d sessions)"):format(usual.sessions)
  if usual.tooShort or usual.toCheck then
    return ("Your usual here: %s/h %s"):format(money, count)
  elseif usual.change and usual.change >= MAX_CHANGE then
    return ("Over %d times your usual %s here %s"):format(MAX_CHANGE, money, count)
  elseif usual.change then
    return ("%s on your usual %s here %s"):format(ns.TodayValues.percentText(usual.change), money, count)
  end
  local standing = "The same as"
  if usual.netGph ~= usual.median then
    standing = usual.netGph > usual.median and "Better than" or "Worse than"
  end
  return ("%s your usual %s here %s"):format(standing, money, count)
end

ns.Compare = Compare
