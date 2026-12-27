-- Session core (ADR 0003): the ledger. Every change of a character's
-- money, totalled per character, day and money category, whether or not
-- a session runs, and each character's money as last seen. Plain Lua 5.1
-- that reads no WoW global; Game/Money.lua tells it what happened.
--
-- Its state is KezanDB.ledger, an optional table made on first use, so
-- it needs no schema change:
-- {
--   totals = { [character] = { [day] = { [category] = { gained = <copper>, spent = <copper> } } } },
--   characters = { [character] = { money = <copper>, faction = <tag>, class = <token>, seenAt = <s> } },
--   leftOut = { [character] = true }, optional: the characters the player
--     left out of net worth (Ledger:leaveOut),
-- }
-- Totals are kept per day, never one entry per change, so the saved
-- variables stay small however much the player trades; days more than
-- KEEP_MONTHS months back are folded into one total per month, keyed
-- "YYYY-MM", which sorts before every day of its month, so that years of
-- play don't grow them without end. The periods the Ledger section shows
-- (today, 7 and 30 days, all time) read the same either way. `spent` is
-- kept as a positive amount.

local _, ns = ...

local Ledger = {}
Ledger.__index = Ledger

-- The money categories, in the order the Ledger section lists them. A
-- change of any other category is put in "other".
Ledger.CATEGORIES = {
  "loot", "merchant", "repair", "flight", "auction", "mail", "quest", "trade", "training", "other",
}

local OTHER = "other"

-- Months of day totals kept before they are folded into month totals.
Ledger.KEEP_MONTHS = 13

-- A "YYYY-MM-DD" day's or a "YYYY-MM" month's count of months, or nil.
local function monthNumber(key)
  local year, month = tostring(key):match("^(%d%d%d%d)%-(%d%d)")
  if not year then
    return nil
  end
  return tonumber(year) * 12 + tonumber(month)
end

-- Folds a character's day totals more than KEEP_MONTHS months before
-- `day` into their month's total.
local function foldOldDays(days, day)
  local now = monthNumber(day)
  if not now then
    return
  end
  local old = {}
  for key in pairs(days) do
    local number = #key == 10 and monthNumber(key)
    if number and now - number > Ledger.KEEP_MONTHS then
      table.insert(old, key)
    end
  end
  for _, key in ipairs(old) do
    local month = key:sub(1, 7)
    local into = days[month] or {}
    days[month] = into
    for category, total in pairs(days[key]) do
      local sum = into[category] or { gained = 0, spent = 0 }
      into[category] = sum
      sum.gained = sum.gained + (total.gained or 0)
      sum.spent = sum.spent + (total.spent or 0)
    end
    days[key] = nil
  end
end

local isCategory = {}
for _, category in ipairs(Ledger.CATEGORIES) do
  isCategory[category] = true
end

-- ports: savedState, the table the in-game layer stores as KezanDB. The
-- ledger keeps its state there as it changes, so a ledger built later on
-- the same table carries on where this one left off.
function Ledger.new(ports)
  local ledger = setmetatable({}, Ledger)
  local saved = ports.savedState.ledger or {}
  saved.totals = saved.totals or {}
  saved.characters = saved.characters or {}
  ports.savedState.ledger = saved
  ledger.saved = saved
  return ledger
end

-- Adds one change of money to the character's totals for `day`. `delta`
-- is whole copper, positive when gained and negative when spent; `day` is
-- "YYYY-MM-DD". A category the ledger does not know goes to "other", and
-- a change of nothing is ignored. isBack, optional: true when the change
-- takes back an earlier one, as an item bought back takes back its sale, so
-- it comes off what the day gained or spent in the category as far as that
-- goes, and only the rest is spent or gained. The net is the same. Returns
-- the category it was recorded under.
function Ledger:record(character, category, delta, day, isBack)
  if not isCategory[category] then
    category = OTHER
  end
  if delta == 0 then
    return category
  end
  local days = self.saved.totals[character] or {}
  self.saved.totals[character] = days
  local categories = days[day]
  if not categories then
    -- A new day: once a day, older days fold into months.
    foldOldDays(days, day)
    categories = {}
    days[day] = categories
  end
  local total = categories[category] or { gained = 0, spent = 0 }
  categories[category] = total
  if isBack then
    local field = delta > 0 and "spent" or "gained"
    local back = math.min(total[field], math.abs(delta))
    total[field] = total[field] - back
    delta = delta > 0 and delta - back or delta + back
  end
  if delta > 0 then
    total.gained = total.gained + delta
  else
    total.spent = total.spent - delta
  end
  return category
end

-- Notes a character's money now, from info = { money, faction, class,
-- seenAt }: whole copper, the faction's tag ("Alliance" or "Horde"), the
-- class's token ("MAGE") and when, in seconds since the epoch. A field
-- left out keeps what the character had, so that a value the game could
-- not read does not erase a known one. Only the character played is
-- seen, so a character seen is no longer left out of net worth. A
-- Syndicator name left out for it stays saved, but the net worth report
-- keys the character by this key once Syndicator's record merges into
-- it, so the name no longer leaves it out; another character of the same
-- name, a row of its own, stays out.
function Ledger:seen(character, info)
  if self.saved.leftOut then
    self.saved.leftOut[character] = nil
  end
  local known = self.saved.characters[character] or {}
  self.saved.characters[character] = known
  for _, field in ipairs({ "money", "faction", "class", "seenAt" }) do
    if info[field] ~= nil then
      known[field] = info[field]
    end
  end
end

local function inPeriod(day, filter)
  return (filter.fromDay == nil or day >= filter.fromDay) and (filter.toDay == nil or day <= filter.toDay)
end

-- Adds one character's totals over the filter's period into `sums`. A
-- saved category the ledger does not know, as after a downgrade or an
-- edited file, is counted under "other".
local function addCharacter(sums, days, filter)
  for day, categories in pairs(days) do
    if inPeriod(day, filter) then
      for category, total in pairs(categories) do
        local sum = sums[category] or sums[OTHER]
        sum.gained = sum.gained + total.gained
        sum.spent = sum.spent + total.spent
      end
    end
  end
end

-- Whether a character's totals are in the filter's scope: its character,
-- or the characters of its faction (by the faction last seen; a character
-- whose faction is unknown is in none), or every character.
local function inScope(ledger, character, filter)
  if filter.character ~= nil and character ~= filter.character then
    return false
  end
  if filter.faction ~= nil then
    local known = ledger.saved.characters[character]
    return known ~= nil and known.faction == filter.faction
  end
  return true
end

-- Totals by category over a period. filter = { fromDay, toDay, character,
-- faction }, each optional: the days are "YYYY-MM-DD", both included, and
-- an open end reaches the first or the last day; a character keeps that
-- character's totals, a faction's tag ("Alliance" or "Horde") those of
-- the characters of that faction, and neither every character's.
-- Returns { categories, gained, spent, net }: categories lists every
-- category in Ledger.CATEGORIES order as { category, gained, spent, net },
-- those with no money at zero; net is gained minus spent.
function Ledger:summary(filter)
  local sums = {}
  for _, category in ipairs(Ledger.CATEGORIES) do
    sums[category] = { gained = 0, spent = 0 }
  end
  for character, days in pairs(self.saved.totals) do
    if inScope(self, character, filter) then
      addCharacter(sums, days, filter)
    end
  end

  local summary = { categories = {}, gained = 0, spent = 0 }
  for _, category in ipairs(Ledger.CATEGORIES) do
    local sum = sums[category]
    table.insert(summary.categories, {
      category = category, gained = sum.gained, spent = sum.spent, net = sum.gained - sum.spent,
    })
    summary.gained = summary.gained + sum.gained
    summary.spent = summary.spent + sum.spent
  end
  summary.net = summary.gained - summary.spent
  return summary
end

-- The earliest day the ledger has a total for, of any character, as
-- "YYYY-MM-DD": the day it started counting, or the first of its month
-- once that month was folded. Nil before its first change.
function Ledger:firstDay()
  local first
  for _, days in pairs(self.saved.totals) do
    for day in pairs(days) do
      if first == nil or day < first then
        first = day
      end
    end
  end
  if first and #first == 7 then
    return first .. "-01"
  end
  return first
end

-- Leaves a character out of net worth, as one deleted or renamed: the
-- Net worth section and every character's gold (Ledger:characters) no
-- longer count it, until it is brought back or played again. Its ledger
-- totals stay, since its gains and spending were real. `character` is a
-- key the Net worth section lists, Kezan's own or Syndicator's.
function Ledger:leaveOut(character)
  local leftOut = self.saved.leftOut or {}
  self.saved.leftOut = leftOut
  leftOut[character] = true
end

-- Counts a character left out of net worth again.
function Ledger:bringBack(character)
  if self.saved.leftOut then
    self.saved.leftOut[character] = nil
  end
end

-- The characters left out of net worth, as a set: { [character] = true }.
-- A copy, so that a caller can't change what is saved.
function Ledger:leftOut()
  local copy = {}
  for character in pairs(self.saved.leftOut or {}) do
    copy[character] = true
  end
  return copy
end

-- Every character seen, with its money and the totals per faction, for
-- the Net worth section. Returns { characters, factions, total }:
-- - characters: { character, money, faction, class, seenAt, leftOut }
--   each, the richest first, then by key; leftOut is true for a character
--   left out of net worth (Ledger:leaveOut), which is still listed, for
--   the report to know whose Syndicator data to leave out with it;
-- - factions: { faction, money, characters } each, by faction tag. Totals
--   per faction are kept apart, since each faction has its own auction
--   house; a character whose faction is unknown is in no faction;
-- - total: every character's money.
-- Factions and the total leave out the characters left out.
function Ledger:characters()
  local characters, byFaction, total = {}, {}, 0
  local leftOut = self.saved.leftOut or {}
  for character, known in pairs(self.saved.characters) do
    local money = known.money or 0
    table.insert(characters, {
      character = character, money = money, faction = known.faction, class = known.class, seenAt = known.seenAt,
      leftOut = leftOut[character] or nil,
    })
    if not leftOut[character] then
      total = total + money
      if known.faction then
        local faction = byFaction[known.faction] or { faction = known.faction, money = 0, characters = 0 }
        byFaction[known.faction] = faction
        faction.money = faction.money + money
        faction.characters = faction.characters + 1
      end
    end
  end
  table.sort(characters, function(a, b)
    if a.money ~= b.money then
      return a.money > b.money
    end
    return a.character < b.character
  end)

  local factions = {}
  for _, faction in pairs(byFaction) do
    table.insert(factions, faction)
  end
  table.sort(factions, function(a, b)
    return a.faction < b.faction
  end)
  return { characters = characters, factions = factions, total = total }
end

ns.Ledger = Ledger
