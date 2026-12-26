-- Session core (ADR 0003): gold goals (#50). A goal is a sum of gold the
-- player saves toward, for one character or for all of them, with its
-- progress and an ETA at the player's recent net GPH. Plain Lua 5.1 that
-- reads no WoW global; the in-game layer passes in each character's gold
-- and the sessions.
--
-- Its state is KezanDB.goals, an optional table made when the first goal
-- is added or pinned, so it needs no schema change:
-- {
--   list = { { id = <n>, name = <text>, target = <copper>,
--     character = <"Name-Realm", or nil for all characters>,
--     addedAt = <s>, reachedAt = <s, once reached>,
--     untold = <true while the player wasn't told so> }, ... },
--   nextID = <n>,
--   pinned = <id of the goal the frame shows, or nil>,
-- }
-- Goals are kept in the order they were added. A goal once reached stays
-- reached until it is removed, whatever its gold does after: the player
-- has usually just spent it on what the goal was for.
--
-- A goal not yet reached also has a plan (#78), worked out from the
-- history whenever the goals are listed, never stored: the hours each of
-- the scope's best farms takes to make what is left, and the weeks it
-- takes at what the scope farms a week, less what its raid nights cost a
-- week.

local _, ns = ...

local Goals = {}
Goals.__index = Goals

local COPPER_PER_GOLD = 10000
local SECONDS_PER_DAY = 86400

-- How far back the sessions go that give the ETA when none runs.
Goals.RECENT_DAYS = 30

-- The active time a rate needs before it gives an ETA, of the running
-- session or of the stopped ones together: until then a single drop swings
-- it too far.
Goals.MIN_RATE_SECONDS = 600

-- A goal's plan: how far back its farms go, the active time a start zone
-- needs over those days to be one, and how many of the best are listed.
Goals.FARM_DAYS = 30
Goals.FARM_MIN_SECONDS = 30 * 60
Goals.FARM_COUNT = 3

-- How far back the weeks of a goal's plan go: four whole weeks.
Goals.WEEK_DAYS = 28

-- The longest name kept; a longer one is cut.
Goals.MAX_NAME_LENGTH = 40

-- A goal's name when the player gives none.
Goals.DEFAULT_NAME = "Gold goal"

-- The largest goal: ten million gold, far beyond any character's gold,
-- so that a mistyped amount can't overflow the sums.
local MAX_TARGET = 10000000 * COPPER_PER_GOLD

local NOT_AN_AMOUNT = "Type the goal in gold, such as 1000, or as 250g 50s."
local TOO_SMALL = "A goal is at least 1 gold."
local TOO_LARGE = "A goal is at most 10,000,000 gold."
local NO_SUCH_GOAL = "That goal is not in the list."

-- ports:
-- - savedState: the table the in-game layer stores as KezanDB.
-- - clock: now(), in seconds since the epoch.
-- - character: the key of the logged-in character, whose goals are added
--   by default; Goals:playAs gives it another.
-- - money(character): a character's gold in copper as last seen, or nil
--   when it has never been seen; with character nil, the sum over every
--   character seen, those left out of net worth aside.
-- - history(): the stopped sessions, as KezanDB.history keeps them (see
--   Core/StoredSession.lua).
-- - setAside(), optional: the sessions set aside, as
--   Tracker:setAsideAsStored gives them, or nil. They count with the
--   stopped ones.
-- - runningSession(): { character, activeTime, net, raidNight } of the
--   session running now, raidNight true when it is a raid night, or nil
--   when none runs. A paused session is not running.
function Goals.new(ports)
  return setmetatable({ ports = ports }, Goals)
end

-- Takes `character`, a key, as the one logged in (see Tracker:playAs).
function Goals:playAs(character)
  self.ports.character = character
end

-- The saved goals, made the first time they are written.
function Goals:saved()
  local saved = self.ports.savedState.goals
  if not saved then
    saved = { list = {}, nextID = 1 }
    self.ports.savedState.goals = saved
  end
  return saved
end

-- Whether a saved goal can be read: an entry edited into nonsense is
-- left out rather than raising an error.
local function isReadable(goal)
  return type(goal) == "table" and type(goal.target) == "number" and goal.target > 0
end

-- The saved goals that can be read, in the order they were added.
local function storedGoals(goals)
  local saved = goals.ports.savedState.goals
  local list = {}
  for _, goal in ipairs(saved and saved.list or {}) do
    if isReadable(goal) then
      table.insert(list, goal)
    end
  end
  return list
end

-- The readable saved goal with this id and its index in the saved list,
-- or nil.
local function findGoal(goals, id)
  local saved = goals.ports.savedState.goals
  for index, goal in ipairs(saved and saved.list or {}) do
    if isReadable(goal) and goal.id == id then
      return goal, index
    end
  end
  return nil
end

-- A goal's amount as the player types it, in whole copper, or nil and a
-- reason the player can read. A bare number of gold, decimals and
-- thousands separators allowed and "g" after it optional ("1000",
-- "1,000", "1000g", "2.5"), or gold, silver and copper as a price is
-- typed ("250g50s"; see Money.coinAmounts), without a price's cap. From 1
-- gold to 10,000,000 gold.
function Goals.parseTarget(text)
  text = tostring(text or ""):lower():gsub(",", ""):match("^%s*(.-)%s*$")
  local gold = text:match("^(%d+%.?%d*)%s*g?$") or text:match("^(%.%d+)%s*g?$")
  local copper
  if gold then
    copper = math.floor(tonumber(gold) * COPPER_PER_GOLD + 0.5)
  elseif text ~= "" then
    copper = ns.Money.coinAmounts(text)
  end
  if copper == nil or copper ~= copper then
    return nil, NOT_AN_AMOUNT
  elseif copper < COPPER_PER_GOLD then
    return nil, TOO_SMALL
  elseif copper > MAX_TARGET then
    return nil, TOO_LARGE
  end
  return copper
end

-- What follows /kz goal: an amount, as Goals.parseTarget reads it, then
-- an optional name. Returns the amount in whole copper and the name, or
-- nil and a reason the player can read. An amount typed in coins may
-- take several words ("250g 50s Epic riding"): each word after the first
-- that is a whole number with g, s or c is part of it, while the words
-- before it end in one too.
function Goals.parseCommand(text)
  local words = {}
  for word in tostring(text or ""):gmatch("%S+") do
    table.insert(words, word)
  end
  local amount, used = words[1] or "", 1
  while words[used + 1] and amount:lower():match("%d[gsc]$") and words[used + 1]:lower():match("^%d+[gsc]$") do
    used = used + 1
    amount = amount .. " " .. words[used]
  end
  local target, reason = Goals.parseTarget(amount)
  if not target then
    return nil, reason
  end
  return target, table.concat(words, " ", used + 1)
end

-- A name as kept: without the client's colour, link and texture codes, a
-- shift-clicked link reading as its name (SessionNote.plainText),
-- trimmed, at most MAX_NAME_LENGTH characters, and the default name when
-- nothing is left.
local function cleanName(name)
  name = ns.SessionNote.plainText(tostring(name or "")):match("^%s*(.-)%s*$")
  name = ns.SessionNote.firstCharacters(name, Goals.MAX_NAME_LENGTH):match("^(.-)%s*$")
  if name == "" then
    return Goals.DEFAULT_NAME
  end
  return name
end

-- Adds a goal. goal = { name, target, allCharacters }: target in whole
-- copper, as Goals.parseTarget gives it; allCharacters true for a goal
-- over every character's gold, else it is the logged-in character's.
-- Returns the goal as kept, or nil and a reason.
function Goals:add(goal)
  local target = goal.target
  if type(target) ~= "number" or target ~= target or target % 1 ~= 0 then
    return nil, NOT_AN_AMOUNT
  elseif target < COPPER_PER_GOLD then
    return nil, TOO_SMALL
  elseif target > MAX_TARGET then
    return nil, TOO_LARGE
  end
  local saved = self:saved()
  local added = {
    id = saved.nextID,
    name = cleanName(goal.name),
    target = target,
    character = not goal.allCharacters and self.ports.character or nil,
    addedAt = self.ports.clock.now(),
  }
  saved.nextID = saved.nextID + 1
  table.insert(saved.list, added)
  return added
end

-- Removes the goal with this id, and its pin. Returns the goal removed,
-- or nil and a reason.
function Goals:remove(id)
  local goal, index = findGoal(self, id)
  if not goal then
    return nil, NO_SUCH_GOAL
  end
  local saved = self:saved()
  table.remove(saved.list, index)
  if saved.pinned == id then
    saved.pinned = nil
  end
  return goal
end

-- Pins the goal with this id to the frame, in place of any other, or
-- unpins it when id is nil. Returns true, or nil and a reason.
function Goals:pin(id)
  if id ~= nil and not findGoal(self, id) then
    return nil, NO_SUCH_GOAL
  end
  if id == nil and not self.ports.savedState.goals then
    return true
  end
  self:saved().pinned = id
  return true
end

-- The id of the pinned goal, or nil when none is.
function Goals:pinnedID()
  local saved = self.ports.savedState.goals
  local id = saved and saved.pinned
  if id ~= nil and findGoal(self, id) then
    return id
  end
  return nil
end

-- The scope's gold now: the character's, or every character's when
-- character is nil. A character never seen has none.
local function goldOf(goals, character)
  local money = goals.ports.money(character)
  if type(money) ~= "number" or money ~= money then
    return 0
  end
  return money
end

-- Iterates over the stopped sessions, then those set aside: they are
-- farming the player did, though not in the history yet. No list is made of
-- the two, as the frame's goal line asks every second.
local function eachSession(goals)
  local list, index = goals.ports.history() or {}, 0
  local aside = goals.ports.setAside and goals.ports.setAside()
  return function()
    index = index + 1
    if list[index] == nil and aside then
      list, aside, index = aside, nil, 1
    end
    return list[index]
  end
end

-- The scope's recent net GPH, what it comes from and the active time and
-- number of sessions it rests on: { rate, from, seconds, sessions }. The
-- running session's, if one runs in the scope and has run MIN_RATE_SECONDS
-- ("session"); else the net gold of the scope's sessions stopped in the
-- last RECENT_DAYS days over their active time ("history"), with no rate
-- when that is under MIN_RATE_SECONDS too. Empty when
-- there is neither. Raid nights are left out, as the farming rate leaves
-- them out (Raid.farmingRate): they cost gold rather than make it. So are
-- sessions stored before net gold was counted, since theirs is unknown, and
-- those whose figures rest on a price to check (Core/PriceDoubt.lua), here
-- as in the plan.
local function recentRate(goals, character)
  local running = goals.ports.runningSession()
  if running and (character == nil or running.character == character) and not running.raidNight
      and not running.doubtful and running.activeTime >= Goals.MIN_RATE_SECONDS then
    return { rate = ns.Money.perHour(running.net, running.activeTime), from = "session",
      seconds = running.activeTime, sessions = 1 }
  end
  local since = goals.ports.clock.now() - Goals.RECENT_DAYS * SECONDS_PER_DAY
  local net, seconds, count = 0, 0, 0
  for stored in eachSession(goals) do
    if (character == nil or stored.character == character) and not ns.Raid.isRaidNight(stored)
        and not stored.doubtful and type(stored.net) == "number" and type(stored.activeTime) == "number"
        and (stored.stoppedAt or 0) >= since then
      net = net + stored.net
      seconds = seconds + stored.activeTime
      count = count + 1
    end
  end
  if count == 0 then
    return {}
  end
  return { rate = seconds >= Goals.MIN_RATE_SECONDS and ns.Money.perHour(net, seconds) or nil, from = "history",
    seconds = seconds, sessions = count }
end

-- Whether a stored session belongs to the scope of `character`: its own,
-- or every character's when it is nil.
local function inScope(stored, character)
  return character == nil or stored.character == character
end

-- Whether a stored session stopped at or after `since`. One edited into
-- nonsense, with no stop time, never did.
local function stoppedSince(stored, since)
  return type(stored.stoppedAt) == "number" and stored.stoppedAt >= since
end

-- The scope's best farms for what is left of a goal: of its start zones
-- farmed at least FARM_MIN_SECONDS of active time in the last FARM_DAYS
-- days, by sessions that are not raid nights, those whose net GPH is above
-- 0, highest first (equal rates by name), at most FARM_COUNT. Each is
-- { zone, netGph, activeTime, sessions, seconds }, seconds being how long farming
-- there takes to make `remaining`, rounded up. Sessions stored before net
-- gold was counted, or with no start zone, are left out: there is no
-- rate, or no place to go back to.
local function farmsOf(goals, character, remaining)
  local since = goals.ports.clock.now() - Goals.FARM_DAYS * SECONDS_PER_DAY
  local zoneByName, zones = {}, {}
  for stored in eachSession(goals) do
    if inScope(stored, character) and not ns.Raid.isRaidNight(stored) and not stored.doubtful
        and type(stored.startZone) == "string"
        and type(stored.net) == "number" and type(stored.activeTime) == "number" and stoppedSince(stored, since) then
      local zone = zoneByName[stored.startZone]
      if not zone then
        zone = { zone = stored.startZone, net = 0, activeTime = 0, sessions = 0 }
        zoneByName[stored.startZone] = zone
        table.insert(zones, zone)
      end
      zone.net = zone.net + stored.net
      zone.activeTime = zone.activeTime + stored.activeTime
      zone.sessions = zone.sessions + 1
    end
  end
  local farms = {}
  for _, zone in ipairs(zones) do
    local netGph = ns.Money.perHour(zone.net, zone.activeTime)
    if zone.activeTime >= Goals.FARM_MIN_SECONDS and netGph > 0 then
      table.insert(farms, {
        zone = zone.zone, netGph = netGph, activeTime = zone.activeTime, sessions = zone.sessions,
        seconds = math.ceil(remaining * 3600 / netGph),
      })
    end
  end
  table.sort(farms, function(a, b)
    if a.netGph ~= b.netGph then
      return a.netGph > b.netGph
    end
    return a.zone < b.zone
  end)
  for index = #farms, Goals.FARM_COUNT + 1, -1 do
    farms[index] = nil
  end
  return farms
end

-- What the scope farms and its raid nights cost a week, over the last
-- WEEK_DAYS days, and the weeks to make `remaining` at what is left:
-- { farmedPerWeek, raidCostPerWeek, raidNights, weeks }. farmedPerWeek is
-- the net gold of its sessions that are not raid nights over those days,
-- a week's share; raidCostPerWeek the costs (spending and consumables
-- used) of its raid nights, likewise, nil when they cost nothing or there
-- were none. A week's share is over the days since the scope's first
-- session stopped, at most WEEK_DAYS, so that a player
-- new to Kezan isn't read as farming a quarter of what they do, while one
-- back from a break is read over the whole WEEK_DAYS. In the first week
-- after it there is no week to go by: isTooSoon is true, and the amounts
-- are those of the days so far. weeks is
-- nil when nothing is left over a week. Amounts in whole copper, rounded
-- down.
local function weeklyOf(goals, character, remaining)
  local now = goals.ports.clock.now()
  local since = now - Goals.WEEK_DAYS * SECONDS_PER_DAY
  local farmed, raidCost, raidNights = 0, 0, 0
  local oldest = now
  for stored in eachSession(goals) do
    if inScope(stored, character) and type(stored.stoppedAt) == "number" then
      oldest = math.min(oldest, stored.stoppedAt)
    end
    if inScope(stored, character) and stoppedSince(stored, since) then
      if ns.Raid.isRaidNight(stored) then
        raidNights = raidNights + 1
        raidCost = raidCost + (tonumber(stored.spent) or 0) + (tonumber(stored.consumedValue) or 0)
      elseif type(stored.net) == "number" and not stored.doubtful then
        farmed = farmed + stored.net
      end
    end
  end
  local days = math.min(Goals.WEEK_DAYS, (now - oldest) / SECONDS_PER_DAY)
  local weeks = math.max(1, days / 7)
  local weekly = { farmedPerWeek = math.floor(farmed / weeks), raidNights = raidNights }
  if raidCost > 0 then
    weekly.raidCostPerWeek = math.floor(raidCost / weeks)
  end
  if oldest < now and days < 7 then
    weekly.isTooSoon = true
    return weekly
  end
  local left = weekly.farmedPerWeek - (weekly.raidCostPerWeek or 0)
  if left > 0 then
    weekly.weeks = remaining / left
  end
  return weekly
end

-- A goal with its progress now: { id, name, target, character (nil for
-- all characters), pinned, progress, remaining, percent, reached, rate,
-- rateFrom, rateSeconds, rateSessions, etaSeconds }. progress is the scope's gold; remaining what is
-- left, 0 once reached; percent whole, from 0 to 100. rate is the scope's
-- recent net GPH, nil with too little to go by, rateFrom "session" or
-- "history", and rateSeconds and rateSessions the active time and sessions
-- it rests on, the three nil with no sessions. etaSeconds is how long farming at that rate takes to make
-- what is left, rounded up; nil when reached or when the rate is not
-- above 0.
local function progressOf(goals, goal, pinnedID)
  local progress = goldOf(goals, goal.character)
  local reached = goal.reachedAt ~= nil or progress >= goal.target
  local remaining = reached and 0 or goal.target - progress
  local percent = reached and 100 or math.floor(math.max(progress, 0) * 100 / goal.target)
  local recent = recentRate(goals, goal.character)
  local rate = recent.rate
  local etaSeconds
  if not reached and rate and rate > 0 then
    etaSeconds = math.ceil(remaining * 3600 / rate)
  end
  return {
    id = goal.id,
    name = goal.name or Goals.DEFAULT_NAME,
    target = goal.target,
    character = goal.character,
    pinned = goal.id == pinnedID,
    progress = progress,
    remaining = remaining,
    percent = percent,
    reached = reached,
    -- Whether Records' Goals reached holds it: reached after it was added.
    inRecords = type(goal.reachedAt) == "number" and type(goal.addedAt) == "number"
      and goal.reachedAt > goal.addedAt,
    rate = rate,
    rateFrom = recent.from,
    rateSeconds = recent.seconds,
    rateSessions = recent.sessions,
    etaSeconds = etaSeconds,
  }
end

-- Every goal with its progress (see progressOf), in the order they were
-- added. A goal not yet reached has its plan too: `farms`, the scope's
-- best farms with the time each takes to make what is left (see farmsOf),
-- and `weekly`, the weeks it takes at what the scope farms a week less
-- what its raid nights cost (see weeklyOf).
function Goals:list()
  local pinnedID = self:pinnedID()
  local list = {}
  for _, goal in ipairs(storedGoals(self)) do
    local entry = progressOf(self, goal, pinnedID)
    if not entry.reached then
      entry.farms = farmsOf(self, goal.character, entry.remaining)
      entry.weekly = weeklyOf(self, goal.character, entry.remaining)
    end
    table.insert(list, entry)
  end
  return list
end

-- The pinned goal with its progress, or nil when none is pinned.
function Goals:pinned()
  local id = self:pinnedID()
  if id == nil then
    return nil
  end
  return progressOf(self, findGoal(self, id), id)
end

-- Marks every goal whose scope's gold has reached its target and that was
-- not reached before. Returns those goals with their progress; an empty
-- list when none. Marked at once, whenever the player can be told: the gold
-- may be spent by then. Goals:takeUntold gives them to tell.
function Goals:checkReached()
  local newlyReached = {}
  local pinnedID = self:pinnedID()
  for _, goal in ipairs(storedGoals(self)) do
    if goal.reachedAt == nil and goldOf(self, goal.character) >= goal.target then
      goal.reachedAt, goal.untold = self.ports.clock.now(), true
      table.insert(newlyReached, progressOf(self, goal, pinnedID))
    end
  end
  return newlyReached
end

-- The goals reached that the player wasn't told of yet, with their
-- progress, each given once. Kept in the saved state until then, so that
-- one reached just before a logout is told at the next login.
function Goals:takeUntold()
  local untold = {}
  local pinnedID = self:pinnedID()
  for _, goal in ipairs(storedGoals(self)) do
    if goal.untold then
      goal.untold = nil
      table.insert(untold, progressOf(self, goal, pinnedID))
    end
  end
  return untold
end

-- How many goals the line at login names.
local LOGIN_GOALS = 2

-- What the line at login says of the goals reached by then: their names,
-- the first two when there are more. Nil for none.
function Goals.loginText(reached)
  if #reached == 0 then
    return nil
  end
  local names = {}
  for index = 1, math.min(#reached, LOGIN_GOALS) do
    names[index] = reached[index].name
  end
  local last = #reached > LOGIN_GOALS and ("%d more"):format(#reached - LOGIN_GOALS)
    or #names > 1 and table.remove(names)
  local text = table.concat(names, ", ") .. (last and " and " .. last or "")
  return ("%s reached: %s."):format(#reached == 1 and "Goal" or "Goals", text)
end

-- Whole gold, rounded down, as the goal texts show amounts.
local function wholeGold(copper)
  return math.floor(math.max(copper, 0) / COPPER_PER_GOLD)
end

-- How long an ETA is: "45m", "6h 20m", "3d 4h", as every estimate reads
-- (SessionText.duration).
function Goals.durationText(seconds)
  return ns.SessionText.duration(seconds)
end

-- A goal's progress for the frame's line beside its name: "640g / 1000g ·
-- 6h 20m", without the ETA when it has none, or "reached". moneyText(copper)
-- formats the amounts, each in whole gold, as the in-game layer shows money.
function Goals.progressText(entry, moneyText)
  if entry.reached then
    return "reached"
  end
  local text = ("%s / %s"):format(moneyText(wholeGold(entry.progress) * COPPER_PER_GOLD),
    moneyText(wholeGold(entry.target) * COPPER_PER_GOLD))
  if entry.etaSeconds then
    text = text .. " · " .. Goals.durationText(entry.etaSeconds)
  end
  return text
end

-- What a rate rests on, as read: "3 sessions, 4h 10m".
local function basisText(sessions, seconds)
  return ("%d session%s, %s"):format(sessions, sessions == 1 and "" or "s", Goals.durationText(seconds))
end

-- A goal's ETA as a sentence: "ETA 6h 20m of farming at 55g/h net (3
-- sessions, 4h 10m)", "Reached", or why there is no ETA. moneyText(copper)
-- formats the rate, as the in-game layer shows money.
function Goals.etaText(entry, moneyText)
  if entry.reached then
    return "Reached"
  elseif entry.rate == nil and entry.rateSeconds then
    return ("No ETA yet: under %d minutes farmed in the last %d days"):format(Goals.MIN_RATE_SECONDS / 60,
      Goals.RECENT_DAYS)
  elseif entry.rate == nil then
    return ("No ETA: no farming sessions with net gold in the last %d days"):format(Goals.RECENT_DAYS)
  elseif entry.etaSeconds == nil then
    return ("No ETA at %s/h net"):format(moneyText(entry.rate))
  end
  return ("ETA %s of farming at %s/h net (%s)"):format(Goals.durationText(entry.etaSeconds), moneyText(entry.rate),
    basisText(entry.rateSessions, entry.rateSeconds))
end

-- Whole gold, rounded toward 0, a loss keeping its sign.
local function signedWholeGold(copper)
  local gold = math.floor(math.abs(copper) / COPPER_PER_GOLD) * COPPER_PER_GOLD
  return copper < 0 and -gold or gold
end

-- A goal's best farms as a phrase, each with what its rate rests on: "7h in
-- Felwood (12 sessions, 14h) or 10h in Winterspring (1 session, 40m)", or
-- why there are none. isShort, optional: without what the rates rest on. Nil
-- for a goal with no plan, as a reached one.
function Goals.farmsText(entry, isShort)
  if not entry.farms then
    return nil
  elseif #entry.farms == 0 then
    return ("no zone farmed %d minutes at a profit in the last %d days"):format(Goals.FARM_MIN_SECONDS / 60,
      Goals.FARM_DAYS)
  end
  local parts = {}
  for _, farm in ipairs(entry.farms) do
    local text = ("%s in %s"):format(Goals.durationText(farm.seconds), farm.zone)
    if not isShort then
      text = ("%s (%s)"):format(text, basisText(farm.sessions, farm.activeTime))
    end
    table.insert(parts, text)
  end
  local last = table.remove(parts)
  if #parts == 0 then
    return last
  end
  return table.concat(parts, ", ") .. " or " .. last
end

-- Past this many weeks, a plan reads "over 10 years".
local MAX_WEEKS = 520

-- Weeks as read: "under a week", "about 1 week", "about 3 weeks", "over
-- 10 years".
local function weeksPhrase(weeks)
  if weeks < 1 then
    return "under a week"
  elseif weeks > MAX_WEEKS then
    return "over 10 years"
  end
  local whole = math.floor(weeks + 0.5)
  return ("about %d week%s"):format(whole, whole == 1 and "" or "s")
end

-- A goal's weeks while raiding as a phrase: "raids cost you 180g a week ·
-- about 3 weeks", "you farm 300g a week · about 3 weeks" with no raid
-- nights in the last WEEK_DAYS days, "raids cost more than you farm (180g
-- a week against 120g)", "you lost 50g a week in the last 28 days" with
-- no raid nights, "no net gold farmed in the last 28 days", or in the first
-- week "known a week after your first session". Nil
-- for a goal with no plan. moneyText(copper) formats the amounts, each in
-- whole gold, as the in-game layer shows money.
function Goals.weeksText(entry, moneyText)
  local weekly = entry.weekly
  if not weekly then
    return nil
  elseif weekly.isTooSoon then
    return "known a week after your first session"
  end
  -- Whole gold from 1 gold up; a smaller amount as it is, not as 0g.
  local function amount(copper)
    if math.abs(copper) < COPPER_PER_GOLD then
      return moneyText(copper)
    end
    return moneyText(signedWholeGold(copper))
  end
  local farmed = amount(weekly.farmedPerWeek)
  local raidCost = weekly.raidCostPerWeek
  if weekly.weeks then
    if raidCost then
      return ("raids cost you %s a week · %s"):format(amount(raidCost), weeksPhrase(weekly.weeks))
    end
    return ("you farm %s a week · %s"):format(farmed, weeksPhrase(weekly.weeks))
  elseif raidCost and raidCost > 0 and raidCost == weekly.farmedPerWeek then
    return ("raids cost as much as you farm (%s a week)"):format(farmed)
  elseif raidCost and raidCost > 0 then
    return ("raids cost more than you farm (%s a week against %s)"):format(amount(raidCost), farmed)
  elseif weekly.farmedPerWeek < 0 then
    return ("you lost %s a week in the last %d days"):format(amount(-weekly.farmedPerWeek), Goals.WEEK_DAYS)
  end
  return ("no net gold farmed in the last %d days"):format(Goals.WEEK_DAYS)
end

ns.Goals = Goals
