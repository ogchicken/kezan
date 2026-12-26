-- Session core (ADR 0003): watched items, their dry streaks and luck
-- (#74). Internal to the session core; only the tracker calls it.
--
-- The player watches items. Each counts the kills since it last dropped,
-- its dry streak, and says how often a streak that long happens at the
-- player's own rate. Watches are account-wide, kept in KezanDB.watched,
-- an optional table made on the first watch (no schema change):
--   KezanDB.watched = { [itemID] = {
--     link = <the item's link, for its name>,
--     addedAt = <s>, lastDropAt = <s or nil>,
--     killsSince = <n>,     -- kills of its sources since it last dropped
--     longest = <n>,        -- the longest streak ended while watched
--     streaks = { <n>, ... }, -- the last MAX_STREAKS streaks ended,
--                           -- oldest first
--     rate = <N or nil>,    -- a typed "1 in N"
--     sources = {
--       mobs = { [npcID] = true },
--       encounters = { [encounterID] = <name, or true when unknown> },
--     },
--     encounterKills = <n>, encounterDrops = <n>, -- boss kills of its
--                           -- encounters while watched, and drops
--                           -- credited to them
--     bossCorpses = { [npcID] = <n> }, -- corpse kills that were a boss
--                           -- kill already in encounterKills
--   } }
--
-- Counting happens only while a session runs: each kill the session
-- counts (Core/Kills.lua) raises killsSince of every watch whose sources
-- hold that mob; each boss kill raises it, and encounterKills, for
-- watches whose sources hold that encounter. A drop of the item ends the
-- streak: its kills go on `streaks` (a streak of 0, a second drop from
-- the same kill, is not kept) and `longest`, killsSince goes back to 0
-- and its source joins the watch's: the mob the drop was credited to,
-- or, for a drop credited to nothing (a hidden window in an
-- instance) within BOSS_SECONDS of a boss kill, that encounter.
--
-- A boss can be both: its NPC a source mob and its encounter a source,
-- as when the item drops from its corpse once and from a hidden window
-- once. Each of its kills is counted once, as its encounter's. The first
-- corpse window holding a new kill, or hidden window, that the session
-- opens within BOSS_SECONDS of a boss kill the watches counted is taken
-- as the boss's; a chest, node, Pick Pocket, fishing or reopened corpse
-- window is passed over (session.bossCorpse = { at, watches = {
-- [itemID] = true } } until then; not kept in the history):
-- when it is a corpse window holding a single kill, that kill raises no
-- streak of those watches, and goes in their bossCorpses under its NPC
-- ID, so that their rate counts it once too. A hidden window, or one with
-- several kills, tells no boss's corpse; a corpse looted first that was
-- not the boss's, as an add's, is taken as the boss's all the same.
--
-- Its rate is the typed one, else the player's own over the history and
-- the current sessions: the kills of its source mobs over the corpses
-- that gave it (the corpse counter; units for sessions from before it,
-- as Core/DropTables.lua counts them), with boss kills over drops for its
-- encounters added in, less each source mob's bossCorpses. Unknown until
-- it has dropped at least once.
--
-- Luck: at chance p = 1 / N per kill, a streak of n kills or more happens
-- with probability (1 - p)^n, so about 1 streak in K = 1 / that lasts as
-- long. Under the average streak, N, the line says so instead.

local _, ns = ...

local Watch = {}

Watch.MAX_STREAKS = 50
-- How long after a boss kill a drop credited to nothing is the
-- boss's, in seconds.
Watch.BOSS_SECONDS = 180
-- Past this, a streak's 1 in K reads as more than a million.
local MAX_ONE_IN = 1000000

-- An item's name from its link, "[Pattern: Runecloth Bag]" read as
-- "Pattern: Runecloth Bag".
function Watch.itemName(link)
  return type(link) == "string" and (link:match("|h%[(.-)%]|h") or link) or "?"
end

-- A number as a chance reads it: one decimal under 10 ("2.5", "2" for
-- 2.0), else whole ("38").
local function numberText(number)
  if number < 1.1 then
    local text = ("%.2f"):format(number)
    return (text:gsub("%.?0+$", ""))
  elseif number < 10 then
    local text = ("%.1f"):format(number)
    return (text:gsub("%.0$", ""))
  end
  return ("%d"):format(math.floor(number + 0.5))
end

local function killsText(kills)
  return kills == 1 and "1 kill" or ("%d kills"):format(kills)
end

-- Reads a typed rate, "1/400" or "1 in 400": its N, above 1. Nil and a
-- reason when it reads as neither.
function Watch.parseRate(text)
  local word = text:lower():match("^%s*(.-)%s*$")
  local number = word:match("^1%s*/%s*([%d%.]+)$") or word:match("^1%s+in%s+([%d%.]+)$")
  number = tonumber(number)
  if not number then
    return nil, ("%q is not a rate: type it as 1/400 or 1 in 400."):format(text)
  elseif number <= 1 or number ~= number or number == math.huge then
    return nil, "A rate of 1 in N needs N above 1."
  end
  return number
end

-- A typed rate at the end of a text, after white space.
local RATES = { "^(.-)%s+(1%s*/%s*[%d%.]+)$", "^(.-)%s+(1%s+[iI][nN]%s+[%d%.]+)$" }

-- Reads the arguments of /kz watch and /kz unwatch: an item, then for /kz
-- watch, optionally, a typed rate. The item is a link, as a shift-click puts
-- it in the chat box, an item ID, or a name, in brackets or not. Returns {
-- itemID, link, name }, itemID and link for a link, itemID alone for an item
-- ID and name alone for a name, and the rate (nil when none was typed), or
-- nil and a reason.
function Watch.parseCommand(text)
  text = text:match("^%s*(.-)%s*$")
  local link, rest = text:match("^(|c[^|]*|H.-|h|r)%s*(.-)$")
  if link then
    local itemID = ns.ItemLinks.itemID(link)
    if not itemID then
      return nil, "That link is not an item's."
    end
    local rate, reason
    if rest ~= "" then
      rate, reason = Watch.parseRate(rest)
      if not rate then
        return nil, reason
      end
    end
    return { itemID = itemID, link = link }, rate
  end
  local named, typed
  for _, pattern in ipairs(RATES) do
    if not named then
      named, typed = text:match(pattern)
    end
  end
  local rate, reason
  if named then
    rate, reason = Watch.parseRate(typed)
    if not rate then
      return nil, reason
    end
  end
  local name = (named or text):match("^%[(.-)%]$") or named or text
  if name == "" then
    return nil, "Shift-click an item after the command, or give its name or item ID."
  end
  local itemID = tonumber(name:match("^%d+$"))
  return { itemID = itemID, name = not itemID and name or nil }, rate
end

-- Starts watching the item with this item ID and link at `now`, in
-- `watched` (KezanDB.watched): rate a typed N or nil, mobs a list of the
-- NPC IDs of its first sources, encounter { encounterID, name } or nil.
-- Returns the watch.
function Watch.add(watched, itemID, link, now, rate, mobs, encounter)
  local watch = {
    link = link, addedAt = now, killsSince = 0, longest = 0, streaks = {}, rate = rate,
    sources = { mobs = {}, encounters = {} }, encounterKills = 0, encounterDrops = 0,
  }
  for _, npcID in ipairs(mobs or {}) do
    watch.sources.mobs[npcID] = true
  end
  if encounter and encounter.encounterID then
    watch.sources.encounters[encounter.encounterID] = encounter.name or true
  end
  watched[itemID] = watch
  return watch
end

-- A watch's sources, made if a watch kept without them is read.
local function sourcesOf(watch)
  watch.sources = watch.sources or {}
  watch.sources.mobs = watch.sources.mobs or {}
  watch.sources.encounters = watch.sources.encounters or {}
  return watch.sources
end

-- Whether a watch has any source yet.
function Watch.hasSources(watch)
  local sources = sourcesOf(watch)
  return next(sources.mobs) ~= nil or next(sources.encounters) ~= nil
end

-- A kill the running session counted, of the mob with this NPC ID.
-- bossWatches: the item IDs of the watches whose streaks already counted
-- it as a boss kill (Watch.bossCorpse), nil when it is no boss's corpse.
function Watch.killed(watched, npcID, bossWatches)
  for itemID, watch in pairs(watched or {}) do
    if bossWatches and bossWatches[itemID] then
      watch.bossCorpses = watch.bossCorpses or {}
      watch.bossCorpses[npcID] = (watch.bossCorpses[npcID] or 0) + 1
    elseif sourcesOf(watch).mobs[npcID] then
      watch.killsSince = (watch.killsSince or 0) + 1
    end
  end
end

-- The ID of the encounter among a watch's sources that is the one with this
-- ID and name (Runs.isSameBoss), or nil.
local function encounterSource(watch, encounterID, name)
  local encounters = sourcesOf(watch).encounters
  if encounterID and encounters[encounterID] then
    return encounterID
  end
  for id, known in pairs(encounters) do
    if ns.Runs.isSameBoss({ encounterID = id, name = type(known) == "string" and known or nil }, encounterID, name) then
      return id
    end
  end
  return nil
end

-- A boss kill at `now` while `session` runs, of the encounter with this ID
-- and name, each nil when unknown. The watches it counted for
-- wait for its corpse (Watch.bossCorpse); a session with none waits for
-- no corpse.
function Watch.bossKilled(watched, session, encounterID, name, now)
  session.bossCorpse = nil
  local counted
  for itemID, watch in pairs(watched or {}) do
    if encounterSource(watch, encounterID, name) then
      watch.killsSince = (watch.killsSince or 0) + 1
      watch.encounterKills = (watch.encounterKills or 0) + 1
      counted = counted or {}
      counted[itemID] = true
    end
  end
  if counted then
    session.bossCorpse = { at = now, watches = counted }
  end
end

-- A loot window the running session read at `now`, holding the kills
-- `kills` counted (NPC IDs; none for a hidden window), called for a
-- corpse window with a new kill or a hidden window: when it is the first
-- such since a boss kill the watches counted, within BOSS_SECONDS, and
-- holds a single kill, that kill is the boss's corpse. Returns the item
-- IDs of the watches that counted the boss kill, for Watch.killed; nil
-- when the window holds no boss's corpse.
function Watch.bossCorpse(session, kills, now)
  local wait = session.bossCorpse
  if not wait then
    return nil
  end
  session.bossCorpse = nil
  if #kills == 1 and type(wait.at) == "number" and now - wait.at <= Watch.BOSS_SECONDS then
    return wait.watches
  end
  return nil
end

-- Where a drop came from, for its watch: credits as Kills.creditDrop
-- returns them, lastBossKill the session's last boss kill { encounterID,
-- name, at } or nil. The first mob it was credited to, { kind = "mob",
-- id }; else, when nothing was credited with it and a boss died within
-- BOSS_SECONDS, { kind = "encounter", id, name }, id nil when the game gave
-- none; else nil.
function Watch.dropSource(credits, lastBossKill, now)
  for _, credit in ipairs(credits or {}) do
    if credit.kind == "mob" then
      return { kind = "mob", id = credit.id }
    end
  end
  if (credits == nil or #credits == 0) and lastBossKill and (lastBossKill.encounterID or lastBossKill.name) ~= nil
    and lastBossKill.at and now - lastBossKill.at <= Watch.BOSS_SECONDS then
    return { kind = "encounter", id = lastBossKill.encounterID, name = lastBossKill.name }
  end
  return nil
end

-- A drop of the watched item with this item ID at `now`, from `source`
-- (Watch.dropSource; nil when unknown): ends its streak and adds its
-- source. Returns { itemID, link, kills, newSource }, kills the streak
-- it ended and newSource the source it gained (nil when none), or nil
-- when the item is not watched.
function Watch.dropped(watched, itemID, source, now)
  local watch = watched and watched[itemID]
  if not watch then
    return nil
  end
  local kills = watch.killsSince or 0
  if kills > 0 then
    watch.streaks = watch.streaks or {}
    table.insert(watch.streaks, kills)
    while #watch.streaks > Watch.MAX_STREAKS do
      table.remove(watch.streaks, 1)
    end
    watch.longest = math.max(watch.longest or 0, kills)
  end
  watch.killsSince = 0
  watch.lastDropAt = now
  local sources = sourcesOf(watch)
  local newSource
  if source and source.kind == "mob" and not sources.mobs[source.id] then
    sources.mobs[source.id] = true
    newSource = source
  elseif source and source.kind == "encounter" and (source.id or encounterSource(watch, nil, source.name)) then
    -- One of no known ID is no source yet, but it can be one known by name.
    if source.id and not sources.encounters[source.id] then
      sources.encounters[source.id] = source.name or true
      newSource = source
    end
    watch.encounterDrops = (watch.encounterDrops or 0) + 1
    -- The kill that gave it counts, even when it came before the watch
    -- or before the encounter was a source.
    watch.encounterKills = math.max(watch.encounterKills or 0, watch.encounterDrops)
  end
  return { itemID = itemID, link = watch.link, kills = kills, newSource = newSource }
end

-- The NPC IDs of the mobs whose drop tables hold the item with this item
-- ID, across `sessions` as Kills.withCurrent gives them, lowest first.
function Watch.historySources(sessions, itemID)
  local seen, list = {}, {}
  for _, session in ipairs(sessions) do
    for npcID, tally in pairs(session.mobs or {}) do
      if not seen[npcID] and (tally.kills or 0) > 0 then
        for link in pairs(ns.Kills.lootedUnits(tally)) do
          if ns.HistoryIndex.itemID(link) == itemID then
            seen[npcID] = true
            table.insert(list, npcID)
            break
          end
        end
      end
    end
  end
  table.sort(list)
  return list
end

-- The player's own rate of the watched item with this item ID, N of "1
-- in N", over `sessions` (every character's): kills of its source mobs
-- over the corpses that gave it, boss kills over drops for its
-- encounters added in, a source mob's kills that were a boss kill
-- already counted (bossCorpses) left out, and how many drops it rests on.
-- Nil until it has dropped.
function Watch.ownRate(watch, itemID, sessions)
  local kills, drops = watch.encounterKills or 0, watch.encounterDrops or 0
  local mobs = sourcesOf(watch).mobs
  local mobKills = {}
  for _, session in ipairs(sessions) do
    for npcID in pairs(mobs) do
      local tally = session.mobs and session.mobs[npcID]
      if tally and (tally.kills or 0) > 0 then
        mobKills[npcID] = (mobKills[npcID] or 0) + tally.kills
        for link, units in pairs(ns.Kills.lootedUnits(tally)) do
          if ns.HistoryIndex.itemID(link) == itemID then
            drops = drops + (tally.drops and tally.drops[link] or math.min(units, tally.kills))
          end
        end
      end
    end
  end
  for npcID, count in pairs(mobKills) do
    local shared = watch.bossCorpses and watch.bossCorpses[npcID] or 0
    kills = kills + math.max(count - shared, 0)
  end
  if drops <= 0 then
    return nil
  end
  return kills / drops, drops
end

-- A watch's rate: the typed one, and true; else its own (Watch.ownRate),
-- and false; nil when neither is known. Then whether its own rests on so
-- few drops that a drop table would call it Rough (DropTables.mark).
function Watch.rate(watch, itemID, sessions)
  if watch.rate then
    return watch.rate, true, false
  end
  local rate, drops = Watch.ownRate(watch, itemID, sessions)
  return rate, false, rate ~= nil and drops < ns.DropTables.ROUGH_BELOW
end

-- The luck of a streak of `kills` at a rate of 1 in `rate`: { under =
-- true } when it is under the average streak, `rate` kills; else {
-- oneIn = K }, about 1 streak in K lasting this long, K = 1 / (1 - 1 /
-- rate)^kills, rounded, at most MAX_ONE_IN. Nil with no rate, or a rate
-- of 1 in 1 or less.
function Watch.luck(kills, rate)
  if not rate or rate <= 1 then
    return nil
  end
  if kills < rate then
    return { under = true }
  end
  local chance = (1 - 1 / rate) ^ kills
  local oneIn = chance > 0 and math.floor(1 / chance + 0.5) or MAX_ONE_IN
  return { oneIn = math.min(oneIn, MAX_ONE_IN) }
end

-- The status of the watched item with this item ID over `sessions`: {
-- itemID, link, name, addedAt, lastDropAt, killsSince, longest, streaks
-- (how many ended), waiting (true while it has no source), rate, typed and
-- isRough (Watch.rate), luck }. Nil when the item is not watched.
function Watch.status(watched, itemID, sessions)
  local watch = watched and watched[itemID]
  if not watch then
    return nil
  end
  local rate, typed, isRough = Watch.rate(watch, itemID, sessions)
  local kills = watch.killsSince or 0
  return {
    itemID = itemID, link = watch.link, name = Watch.itemName(watch.link), addedAt = watch.addedAt,
    lastDropAt = watch.lastDropAt, killsSince = kills, longest = watch.longest or 0,
    streaks = #(watch.streaks or {}), waiting = not Watch.hasSources(watch) or nil,
    rate = rate, typed = typed, isRough = isRough, luck = Watch.luck(kills, rate),
  }
end

-- Whether the item with item ID `a`, watched since `addedA`, was watched
-- before the one with item ID `b`: by addedAt, then item ID.
local function watchedBefore(a, addedA, b, addedB)
  if (addedA or 0) ~= (addedB or 0) then
    return (addedA or 0) < (addedB or 0)
  end
  return a < b
end

-- The item ID of the item watched first, nil when none is.
function Watch.first(watched)
  local first
  for itemID, watch in pairs(watched or {}) do
    if not first or watchedBefore(itemID, watch.addedAt, first, watched[first].addedAt) then
      first = itemID
    end
  end
  return first
end

-- Every watched item's status, the first watched first (by addedAt, then
-- item ID).
function Watch.list(watched, sessions)
  local list = {}
  for itemID in pairs(watched or {}) do
    table.insert(list, Watch.status(watched, itemID, sessions))
  end
  table.sort(list, function(a, b)
    return watchedBefore(a.itemID, a.addedAt, b.itemID, b.addedAt)
  end)
  return list
end

-- A status's rate as read: "your rate 1 in 38", "your rough rate 1 in 2"
-- from under 5 drops, "rate 1 in 400" when typed; nil when unknown.
function Watch.rateText(status)
  if not status.rate then
    return nil
  end
  local whose = status.typed and "rate" or status.isRough and "your rough rate" or "your rate"
  return ("%s 1 in %s"):format(whose, numberText(status.rate))
end

-- A status's luck as read: "about 1 streak in 5 lasts this long",
-- "under your average of 38" ("the average" for a typed rate); nil when
-- unknown.
function Watch.luckText(status)
  local luck = status.luck
  if not luck then
    return nil
  elseif luck.under then
    return ("under %s average of %s"):format(status.typed and "the" or "your", numberText(status.rate))
  elseif luck.oneIn >= MAX_ONE_IN then
    return "under 1 streak in a million lasts this long"
  end
  return ("about 1 streak in %d lasts this long"):format(luck.oneIn)
end

-- The parts after the streak, joined by " · ".
local function withRateAndLuck(text, status)
  local parts = { text }
  local rate = Watch.rateText(status)
  if rate then
    table.insert(parts, rate)
    table.insert(parts, Watch.luckText(status))
  else
    table.insert(parts, "no rate until it drops")
  end
  return table.concat(parts, " · ")
end

-- The item tooltip's line: "Kezan: dry for 61 kills · your rate 1 in 38
-- · about 1 streak in 5 lasts this long"; "Kezan: watched, its kills
-- count from its first drop" while it has no source.
function Watch.tooltipText(status)
  if status.waiting then
    return "Kezan: watched, its kills count from its first drop"
  end
  return withRateAndLuck("Kezan: dry for " .. killsText(status.killsSince), status)
end

-- The line /kz watch lists: "[Pattern] dry for 61 kills, longest 140 ·
-- your rate 1 in 38 · about 1 streak in 5 lasts this long", the item by
-- `itemText` (its link).
function Watch.listText(status, itemText)
  local item = itemText or status.link
  if status.waiting then
    return ("%s: waiting for its first drop to learn which mob gives it"):format(item)
  end
  local streak = ("%s: dry for %s"):format(item, killsText(status.killsSince))
  if status.longest > 0 then
    streak = ("%s, longest %d"):format(streak, status.longest)
  end
  return withRateAndLuck(streak, status)
end

-- A name cut to at most `size` characters, "…" in place of the rest; a
-- character of several bytes counts once and is never cut through
-- (SessionNote.firstCharacters).
local function shortened(name, size)
  local kept = ns.SessionNote.firstCharacters(name, size)
  if kept == name then
    return name
  end
  return ns.SessionNote.firstCharacters(name, size - 1) .. "…"
end

-- The frame's Watched row: "Pattern X: dry 61 · avg 38", the streak
-- beside the average one (the rate's 1 in N), the name at most
-- `nameSize` characters; nothing after the streak with no rate; "Pattern
-- X: no drop yet" while it has no source. Not "1 in 5" for how lucky the
-- streak is, which would read as a drop chance in so short a line.
function Watch.frameText(status, nameSize)
  local name = shortened(status.name, nameSize or 18)
  if status.waiting then
    return name .. ": no drop yet"
  end
  local text = ("%s: dry %d"):format(name, status.killsSince)
  if status.luck and status.rate then
    return ("%s · avg %s"):format(text, numberText(status.rate))
  end
  return text
end

-- The chat line when a watched item drops (Watch.dropped's report, with
-- the rate after it as rate and typed): "[Pattern] dropped after 61
-- kills (your rate 1 in 38)."; "[Pattern] dropped." when no kill was
-- counted for it.
function Watch.dropText(report)
  local text = report.link or "?"
  if report.kills > 0 then
    text = ("%s dropped after %s"):format(text, killsText(report.kills))
  else
    text = text .. " dropped"
  end
  local rate = Watch.rateText(report)
  if rate then
    text = ("%s (%s)"):format(text, rate)
  end
  return text .. "."
end

ns.Watch = Watch
