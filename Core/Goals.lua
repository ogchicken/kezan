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
--     addedAt = <s>, reachedAt = <s, once reached> }, ... },
--   nextID = <n>,
--   pinned = <id of the goal the frame shows, or nil>,
-- }
-- Goals are kept in the order they were added. A goal once reached stays
-- reached until it is removed, whatever its gold does after: the player
-- has usually just spent it on what the goal was for.

local _, ns = ...

local Goals = {}
Goals.__index = Goals

local COPPER_PER_GOLD = 10000
local SECONDS_PER_DAY = 86400

-- How far back the sessions go that give the ETA when none runs.
Goals.RECENT_DAYS = 30

-- The active time a running session needs before its own rate gives the
-- ETA: until then a single drop swings its GPH too far.
Goals.MIN_SESSION_SECONDS = 600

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
-- - character: "Name-Realm", the logged-in character, whose goals are
--   added by default.
-- - money(character): a character's gold in copper as last seen, or nil
--   when it has never been seen; with character nil, the sum over every
--   character seen.
-- - history(): the stopped sessions, as KezanDB.history keeps them (see
--   Core/StoredSession.lua).
-- - runningSession(): { character, activeTime, net, raidNight } of the
--   session running now, raidNight true when it is a raid night, or nil
--   when none runs. A paused session is not running.
function Goals.new(ports)
  return setmetatable({ ports = ports }, Goals)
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
-- typed ("250g50s"; see Money.parse). From 1 gold to 10,000,000 gold.
function Goals.parseTarget(text)
  text = tostring(text or ""):lower():gsub(",", ""):match("^%s*(.-)%s*$")
  local gold = text:match("^(%d+%.?%d*)%s*g?$") or text:match("^(%.%d+)%s*g?$")
  local copper
  if gold then
    copper = math.floor(tonumber(gold) * COPPER_PER_GOLD + 0.5)
  elseif text ~= "" then
    copper = ns.Money.parse(text)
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

-- A name as kept: trimmed, without the escape character the client reads
-- as a colour or link code, at most MAX_NAME_LENGTH characters, and the
-- default name when nothing is left.
local function cleanName(name)
  name = tostring(name or ""):gsub("|", ""):match("^%s*(.-)%s*$")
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

-- The scope's recent net GPH and what it comes from: the running
-- session's, if one runs in the scope and has run MIN_SESSION_SECONDS
-- ("session"); else the net gold of the scope's sessions stopped in the
-- last RECENT_DAYS days over their active time ("history"). Nil when
-- there is neither. Raid nights are left out, as the farming rate leaves
-- them out (Raid.farmingRate): they cost gold rather than make it. So are
-- sessions stored before net gold was counted, since theirs is unknown.
local function recentRate(goals, character)
  local running = goals.ports.runningSession()
  if running and (character == nil or running.character == character) and not running.raidNight
      and running.activeTime >= Goals.MIN_SESSION_SECONDS then
    return ns.Money.perHour(running.net, running.activeTime), "session"
  end
  local since = goals.ports.clock.now() - Goals.RECENT_DAYS * SECONDS_PER_DAY
  local net, seconds, count = 0, 0, 0
  for _, stored in ipairs(goals.ports.history() or {}) do
    if (character == nil or stored.character == character) and not ns.Raid.isRaidNight(stored)
        and type(stored.net) == "number" and type(stored.activeTime) == "number"
        and (stored.stoppedAt or 0) >= since then
      net = net + stored.net
      seconds = seconds + stored.activeTime
      count = count + 1
    end
  end
  if count == 0 then
    return nil
  end
  return ns.Money.perHour(net, seconds), "history"
end

-- A goal with its progress now: { id, name, target, character (nil for
-- all characters), pinned, progress, remaining, percent, reached, rate,
-- rateFrom, etaSeconds }. progress is the scope's gold; remaining what is
-- left, 0 once reached; percent whole, from 0 to 100. rate is the scope's
-- recent net GPH and rateFrom "session" or "history", both nil with no
-- sessions. etaSeconds is how long farming at that rate takes to make
-- what is left, rounded up; nil when reached or when the rate is not
-- above 0.
local function progressOf(goals, goal, pinnedID)
  local progress = goldOf(goals, goal.character)
  local reached = goal.reachedAt ~= nil or progress >= goal.target
  local remaining = reached and 0 or goal.target - progress
  local percent = reached and 100 or math.floor(math.max(progress, 0) * 100 / goal.target)
  local rate, rateFrom = recentRate(goals, goal.character)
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
    rate = rate,
    rateFrom = rateFrom,
    etaSeconds = etaSeconds,
  }
end

-- Every goal with its progress (see progressOf), in the order they were
-- added.
function Goals:list()
  local pinnedID = self:pinnedID()
  local list = {}
  for _, goal in ipairs(storedGoals(self)) do
    table.insert(list, progressOf(self, goal, pinnedID))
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
-- not reached before. Returns those goals with their progress, so that
-- the in-game layer says so once; an empty list when none.
function Goals:checkReached()
  local newlyReached = {}
  local pinnedID = self:pinnedID()
  for _, goal in ipairs(storedGoals(self)) do
    if goal.reachedAt == nil and goldOf(self, goal.character) >= goal.target then
      goal.reachedAt = self.ports.clock.now()
      table.insert(newlyReached, progressOf(self, goal, pinnedID))
    end
  end
  return newlyReached
end

-- Whole gold, rounded down, as the goal texts show amounts.
local function wholeGold(copper)
  return math.floor(math.max(copper, 0) / COPPER_PER_GOLD)
end

-- How long an ETA is, for a sentence: "45 min", "6 h 20 min", "3 d 4 h".
-- Rounded up to the minute, so that what is nearly done never reads 0.
function Goals.durationText(seconds)
  local minutes = math.max(1, math.ceil(seconds / 60))
  if minutes < 60 then
    return ("%d min"):format(minutes)
  end
  local hours = math.floor(minutes / 60)
  if hours < 48 then
    local rest = minutes % 60
    if rest == 0 then
      return ("%d h"):format(hours)
    end
    return ("%d h %d min"):format(hours, rest)
  end
  local days = math.floor(hours / 24)
  if hours % 24 == 0 then
    return ("%d d"):format(days)
  end
  return ("%d d %d h"):format(days, hours % 24)
end

-- How long an ETA is, for the frame: "45m", "6h20m", "3d4h", as
-- durationText without spaces.
function Goals.shortDurationText(seconds)
  return (Goals.durationText(seconds):gsub(" min", "m"):gsub(" ", ""))
end

-- A goal's progress for the frame's line beside its name: "640/1000 g ·
-- 6h20m", without the ETA when it has none, or "reached".
function Goals.progressText(entry)
  if entry.reached then
    return "reached"
  end
  local text = ("%d/%d g"):format(wholeGold(entry.progress), wholeGold(entry.target))
  if entry.etaSeconds then
    text = text .. " · " .. Goals.shortDurationText(entry.etaSeconds)
  end
  return text
end

-- A goal's ETA as a sentence: "ETA 6 h 20 min of farming at 55g/h net",
-- "Reached", or why there is no ETA. moneyText(copper) formats the rate,
-- as the in-game layer shows money.
function Goals.etaText(entry, moneyText)
  if entry.reached then
    return "Reached"
  elseif entry.rate == nil then
    return ("No ETA: no sessions in the last %d days"):format(Goals.RECENT_DAYS)
  elseif entry.etaSeconds == nil then
    return ("No ETA at %s/h net"):format(moneyText(entry.rate))
  end
  return ("ETA %s of farming at %s/h net"):format(Goals.durationText(entry.etaSeconds), moneyText(entry.rate))
end

ns.Goals = Goals
