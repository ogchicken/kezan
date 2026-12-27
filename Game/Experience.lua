-- In-game layer: XP per hour (#54). Below the level cap, the experience
-- the player gains while a session runs, per hour of the session's active
-- time, and the time to the next level at that rate. It is read from the
-- client (UnitXP, UnitXPMax, UnitLevel and PLAYER_XP_UPDATE, all in
-- UnitDocumentation.lua, and GetMaxPlayerLevel and IsXPUserDisabled in
-- PlayerScriptDocumentation.lua of the Forever UI source), so the session
-- core never sees it.
--
-- The XP gained is kept in KezanDB.experience[character] = { startedAt,
-- id, gained, aside }: the session it was gained in, by its start time and
-- its id (StoredSession.id), and how much; aside, the same three of the
-- session set aside (Core/SetAside.lua), if it gained any. Version 0.5.0
-- keeps no id and goes by the start time, so an entry without one does
-- too. An optional table, made on first use; no schema change. A new
-- session starts again from 0, and a reload carries on. XP gained while
-- paused or with no session never counts. A value that arrives secret
-- counts as unknown, and the row hides.

local _, ns = ...

-- The player's level, XP and XP needed for the next level, or nil when
-- one can't be read.
local function readExperience()
  local values = { UnitLevel("player"), UnitXP("player"), UnitXPMax("player") }
  -- By index, not ipairs: ipairs would stop at a missing value and let it by.
  for index = 1, 3 do
    if ns.isSecret(values[index]) or type(values[index]) ~= "number" then
      return nil
    end
  end
  return values[1], values[2], values[3]
end

-- Whether the player gains XP: below the level cap, and XP not turned
-- off. False when either can't be read.
function ns.isGainingExperience()
  local level = readExperience()
  if not level or IsXPUserDisabled() then
    return false
  end
  local maxLevel = GetMaxPlayerLevel()
  return not ns.isSecret(maxLevel) and type(maxLevel) == "number" and level < maxLevel
end

-- Whether this entry was kept for this session.
local function isFor(entry, session)
  if entry.id == nil then
    return entry.startedAt == ns.StoredSession.id(session)
  end
  return entry.id == ns.StoredSession.id(session)
end

-- The XP gained in the current session, kept with the session's id;
-- nil with no current session.
local function sessionExperience()
  local session = ns.tracker and ns.tracker:currentSession()
  if not session then
    return nil
  end
  local saved = ns.savedTable("experience", {})
  local character = ns.characterKey()
  local entry = saved[character]
  if not entry or not isFor(entry, session) then
    -- Another session is current: it may be back from being set aside, and
    -- the one before it may be set aside now.
    local before, setAside = entry, ns.tracker:sessionAside()
    local kept = before and before.aside
    entry = kept and isFor(kept, session) and kept
      or { startedAt = session.startedAt, id = ns.StoredSession.id(session), gained = 0 }
    for _, other in ipairs({ before or false, kept or false }) do
      if other and other ~= entry and setAside and isFor(other, setAside) then
        entry.aside = { startedAt = other.startedAt, id = other.id, gained = other.gained }
      end
    end
    saved[character] = entry
  end
  return entry
end

-- The level, XP and XP needed when PLAYER_XP_UPDATE last fired, or when
-- the player entered the world; nil until then.
local last

ns.on("PLAYER_ENTERING_WORLD", function()
  local level, xp, xpMax = readExperience()
  last = level and { level = level, xp = xp, xpMax = xpMax } or nil
end)

-- The XP gained since the last update, and the level to remember. A
-- level up gains the rest of the last level and the XP of the new one;
-- it shows as a higher level or as XP that went down, whichever the
-- client reports first, so that a level read late never counts twice.
local function gainedSince(level, xp)
  if level > last.level or xp < last.xp then
    return last.xpMax - last.xp + xp, math.max(level, last.level + 1)
  end
  return xp - last.xp, math.max(level, last.level)
end

ns.on("PLAYER_XP_UPDATE", function(unit)
  if ns.isSecret(unit) or unit ~= "player" then
    return
  end
  local level, xp, xpMax = readExperience()
  if not level then
    last = nil
    return
  end
  local remembered = level
  if last then
    local gained
    gained, remembered = gainedSince(level, xp)
    if gained > 0 and ns.tracker and ns.tracker:runningSession() then
      local entry = sessionExperience()
      entry.gained = entry.gained + gained
    end
  end
  last = { level = remembered, xp = xp, xpMax = xpMax }
end)

-- XP per hour over `activeTime`, the current session's active time in
-- seconds, and the seconds to the next level at that rate; nil for either
-- while no XP has been gained, and under a minute, as every rate per hour
-- (Core/Money.lua). Nil and nil with no session.
function ns.experienceRate(activeTime)
  local entry = sessionExperience()
  if not entry or entry.gained <= 0 or activeTime < ns.Money.RATE_SECONDS then
    return nil, nil
  end
  local perHour = entry.gained * 3600 / activeTime
  local _, xp, xpMax = readExperience()
  if not xp then
    return math.floor(perHour), nil
  end
  return math.floor(perHour), math.ceil((xpMax - xp) / perHour * 3600)
end

-- A whole number with its thousands grouped, as "45,210".
local function groupedNumber(number)
  local text = tostring(number)
  local grouped
  repeat
    text, grouped = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
  until grouped == 0
  return text
end

-- The frame's XP per hour as text over `activeTime`, the current
-- session's active time in seconds: "45,210, level in 42m", or "—"
-- while no XP has been gained.
function ns.experienceText(activeTime)
  local perHour, toLevel = ns.experienceRate(activeTime)
  if not perHour then
    return "—"
  elseif not toLevel then
    return groupedNumber(perHour)
  end
  return ("%s, level in %s"):format(groupedNumber(perHour), ns.durationText(toLevel))
end
