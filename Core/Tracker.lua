-- Session core (ADR 0003): plain Lua 5.1 that reads no WoW global. The
-- game reaches it only through the ports passed to Tracker.new.

local _, ns = ...

local Tracker = {}
Tracker.__index = Tracker

local SECONDS_PER_HOUR = 3600

-- Session states, as stored on a session and shown in the frame figures.
-- NO_SESSION is never stored: it is the state when there is no current
-- session.
local RUNNING = "running"
local PAUSED = "paused"
local NO_SESSION = "none"

-- ports: clock, itemFacts, lootStrings (each documented with its fake in
-- spec/support/tracker.lua), priceSources, and these options:
-- - priceSources: the price source ports of every price addon Kezan can
--   read, by id (such as "auctionator" or "tsm"). Each is shaped like
--   support.fakePriceSource and may have isLoaded(): a source whose
--   isLoaded() returns false, or that is missing from the table, is not
--   loaded. isLoaded is asked each time, so an addon that loads late is
--   picked up.
-- - priceSourceOrder: the ids in order of preference, for when the player
--   has made no choice or chose a source that is not loaded. Defaults to
--   the ids in alphabetical order.
-- - savedState: the table the in-game layer stores as KezanDB. The tracker
--   keeps its state there as it changes, so a tracker built later on the
--   same table carries on where this one left off.
-- - character: "Name-Realm", the key of this character's current session.
function Tracker.new(ports)
  local tracker = setmetatable({}, Tracker)
  tracker.ports = ports
  tracker.character = ports.character
  tracker.saved = ports.savedState
  tracker.saved.currentSessions = tracker.saved.currentSessions or {}
  tracker.saved.history = tracker.saved.history or {}
  tracker.priceSources = ports.priceSources or {}
  tracker.priceSourceOrder = ports.priceSourceOrder
  if not tracker.priceSourceOrder then
    tracker.priceSourceOrder = {}
    for id in pairs(tracker.priceSources) do
      table.insert(tracker.priceSourceOrder, id)
    end
    table.sort(tracker.priceSourceOrder)
  end
  tracker.lines = ns.LootLines.new(ports.lootStrings)
  return tracker
end

-- The character's current session (running or paused) in saved state, or
-- nil. A stored session is plain data: strings, numbers and tables.
function Tracker:currentSession()
  return self.saved.currentSessions[self.character]
end

function Tracker:setCurrentSession(session)
  self.saved.currentSessions[self.character] = session
end

-- The choice of no price source, kept in saved state like a source's id.
local NONE = "none"

-- Whether the price source with this id is loaded now.
function Tracker:isPriceSourceLoaded(id)
  local port = self.priceSources[id]
  if not port then
    return false
  end
  if port.isLoaded == nil then
    return true
  end
  return port.isLoaded() and true or false
end

-- The ids of the price sources loaded now, in order of preference.
function Tracker:loadedPriceSources()
  local loaded = {}
  for _, id in ipairs(self.priceSourceOrder) do
    if self:isPriceSourceLoaded(id) then
      table.insert(loaded, id)
    end
  end
  return loaded
end

-- The price source item values come from: a source's id, or "none". Then,
-- when no price addon is loaded, the reason, so that the settings panel
-- can say why no source can be chosen. The choice is kept in saved state
-- (account-wide). With no choice made, or when the source chosen is not
-- loaded now, it is the first loaded source in order of preference.
function Tracker:priceSource()
  local loaded = self:loadedPriceSources()
  if #loaded == 0 then
    return NONE, "No price addon is loaded."
  end
  local choice = self.saved.priceSource
  if choice == NONE then
    return NONE
  elseif choice and self:isPriceSourceLoaded(choice) then
    return choice
  end
  return loaded[1]
end

-- Keeps the price source choice, a source's id or "none", in saved state,
-- and re-values the current session's items from it at once.
function Tracker:setPriceSource(name)
  self.saved.priceSource = name
  self:refresh()
end

-- What valuing an item reads: the item facts port and the chosen price
-- source's port, nil for None.
function Tracker:valuationPorts()
  return {
    itemFacts = self.ports.itemFacts,
    priceSource = self.priceSources[self:priceSource()],
  }
end

-- The current session if it is counting loot, else nil.
function Tracker:runningSession()
  local session = self:currentSession()
  if session and session.state == RUNNING then
    return session
  end
  return nil
end

-- Active time is the seconds accumulated before the current run plus the
-- time since the current run started.
local function activeTime(session, now)
  local seconds = session.accumulatedSeconds
  if session.state == RUNNING then
    seconds = seconds + (now - session.runStartedAt)
  end
  return seconds
end

-- What frameFigures reads when there is no current session, so that every
-- figure is 0. Never stored, and never changed.
local NO_SESSION_RECORD = {
  state = NO_SESSION,
  accumulatedSeconds = 0,
  rawGold = 0,
  unreadableLines = 0,
}

-- The figures of a session at `now`. Each of them is also kept in the
-- history at stop (see Core/StoredSession.lua), except `state`.
local function figuresOf(session, now)
  local seconds = activeTime(session, now)
  local lootedItemValue = ns.Items.lootedItemValue(session)
  local total = session.rawGold + lootedItemValue
  local gph = 0
  if seconds > 0 then
    gph = math.floor(total * SECONDS_PER_HOUR / seconds)
  end
  return {
    state = session.state,
    activeTime = seconds,
    rawGold = session.rawGold,
    lootedItemValue = lootedItemValue,
    total = total,
    gph = gph,
    unreadableLines = session.unreadableLines,
  }
end

-- Commands return a true value on success, or nil and a reason the slash
-- command can print.
--
-- zone: the name of the zone the session starts in, kept for the history;
-- nil when the in-game layer could not tell.
function Tracker:start(zone)
  local current = self:currentSession()
  if current and current.state == PAUSED then
    return nil, "A session is already paused. Resume or stop it first."
  elseif current then
    return nil, "A session is already running."
  end
  local now = self.ports.clock.now()
  self:setCurrentSession({
    state = RUNNING,
    startZone = zone,
    startedAt = now,
    runStartedAt = now,
    accumulatedSeconds = 0,
    rawGold = 0,
    unreadableLines = 0,
  })
  return true
end

-- Pausing adds the current run to the accumulated seconds.
function Tracker:pause()
  local session = self:currentSession()
  if not session then
    return nil, "There is no session to pause."
  elseif session.state == PAUSED then
    return nil, "The session is already paused."
  end
  local now = self.ports.clock.now()
  session.accumulatedSeconds = activeTime(session, now)
  session.state = PAUSED
  return true
end

function Tracker:resume()
  local session = self:currentSession()
  if not session then
    return nil, "There is no session to resume."
  elseif session.state == RUNNING then
    return nil, "The session is already running."
  end
  session.runStartedAt = self.ports.clock.now()
  session.state = RUNNING
  return true
end

-- Ends the session and keeps it in the history (see Core/StoredSession.lua),
-- its item values frozen as they are now. Returns its session detail (see
-- Tracker:sessionDetail), with `state` as it was at stop ("running" or
-- "paused").
function Tracker:stop()
  local session = self:currentSession()
  if not session then
    return nil, "There is no session to stop."
  end
  local now = self.ports.clock.now()
  ns.Items.refresh(session, self:valuationPorts())
  local stored = ns.StoredSession.new(session, figuresOf(session, now), self.character, now)
  table.insert(self.saved.history, stored)
  self:setCurrentSession(nil)
  local detail = ns.StoredSession.detail(stored)
  detail.state = session.state
  return detail
end

-- The newest stored session in `history` that `matches`, and its position
-- there, or nil when none does.
local function newestStored(history, matches)
  for index = #history, 1, -1 do
    if matches(history[index]) then
      return history[index], index
    end
  end
  return nil
end

-- The stored session with this key, and its position in the history, or
-- nil when no session has it.
local function findStored(history, key)
  return newestStored(history, function(stored)
    return ns.StoredSession.key(stored) == key
  end)
end

-- The session detail of this character's most recently stopped session,
-- or nil and a reason when there is none.
function Tracker:latestDetail()
  local stored = newestStored(self.saved.history, function(candidate)
    return candidate.character == self.character
  end)
  if not stored then
    return nil, "No session has been stopped on this character yet."
  end
  return ns.StoredSession.detail(stored)
end

-- The session detail of the stopped session with this key (a history
-- row's `key`): its key, character, startZone (nil when unknown),
-- startedAt and stoppedAt; activeTime, rawGold, lootedItemValue, total,
-- gph and unreadableLines; and `items`, every item as { link, quantity,
-- itemValue, value, pricing }, most valuable first, equal values ordered
-- by link. Nil and a reason when no session has that key.
function Tracker:sessionDetail(key)
  local stored = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  return ns.StoredSession.detail(stored)
end

-- Removes the stopped session with this key (a history row's `key`) from
-- the history in saved state. The current session and every other stopped
-- session are left as they are, keys included. True, or nil and a reason
-- when no session has that key, as when it was already deleted.
function Tracker:deleteSession(key)
  local stored, index = findStored(self.saved.history, key)
  if not stored then
    return nil, "That session is not in the history."
  end
  table.remove(self.saved.history, index)
  return true
end

-- Every stopped session of every character, newest first by stop: the
-- reverse of the order the history keeps them in. Each row is a history
-- row (see Core/StoredSession.lua). The current session is not in it.
function Tracker:history()
  local rows = {}
  local history = self.saved.history
  for index = #history, 1, -1 do
    table.insert(rows, ns.StoredSession.historyRow(history[index]))
  end
  return rows
end

-- A notice that the game is unloading, just before the client writes the
-- saved variables. The current session records the time as its last save.
function Tracker:gameUnloading()
  local session = self:currentSession()
  if session then
    session.lastSavedAt = self.ports.clock.now()
  end
end

-- A notice that the game loaded. kind: "reload" (a UI reload) or "login"
-- (an initial login). A running session's run ends at its last save: the
-- time since was spent in a loading screen or logged out, so it never
-- counts. After a reload a new run starts now; after a login the session
-- is paused. A paused session is left as it is.
function Tracker:gameLoaded(kind)
  local session = self:runningSession()
  if not session then
    return
  end
  -- With no last save on record, the end of the run is unknown, so none of
  -- it counts rather than risk counting time logged out.
  local savedAt = session.lastSavedAt or session.runStartedAt
  session.accumulatedSeconds = session.accumulatedSeconds
    + math.max(0, savedAt - session.runStartedAt)
  session.lastSavedAt = nil
  if kind == "reload" then
    session.runStartedAt = self.ports.clock.now()
  else
    session.state = PAUSED
  end
end

-- kind: "coin" (CHAT_MSG_MONEY) or "loot" (CHAT_MSG_LOOT); text: the raw
-- chat text, already checked not to be secret.
function Tracker:chatLine(kind, text)
  local session = self:runningSession()
  if not session or self.windowFromOldStock then
    return
  end
  if kind == "coin" then
    local copper = self.lines:ownCoinCopper(text)
    if copper then
      session.rawGold = session.rawGold + copper
    end
  elseif kind == "loot" then
    local link, quantity = self.lines:ownDrop(text)
    if link then
      ns.Items.add(session, link, quantity, self:valuationPorts())
    end
  end
end

-- A notice that a loot window opened from an item (ADR 0004, opened
-- items): a clam, a lockbox or an item being disenchanted. itemID is that
-- item's item ID, or nil when the in-game layer could not tell which item
-- it was.
--
-- If the session holds a unit of the item, that unit leaves the session
-- and the window's contents count. If it holds none, the item was in the
-- bags before the session started, so no line counts until the window
-- closes. An unknown item removes nothing and its contents count. Only one
-- loot window is open at a time, so a new one replaces the last.
--
-- The window is not saved: a reload or logout closes it.
function Tracker:lootWindowOpened(itemID)
  self.windowFromOldStock = nil
  local session = self:runningSession()
  if session and itemID then
    self.windowFromOldStock = not ns.Items.remove(session, itemID)
  end
end

-- A notice that the loot window closed: lines count as usual again.
function Tracker:lootWindowClosed()
  self.windowFromOldStock = nil
end

-- A notice that a loot or coin line arrived secret, so its text could not
-- be read.
function Tracker:unreadableLine()
  local session = self:runningSession()
  if session then
    session.unreadableLines = session.unreadableLines + 1
  end
end

-- Re-values every item of the current session from the ports: item facts
-- that have loaded since, and prices that have changed. Called by the frame
-- and when late item info arrives.
function Tracker:refresh()
  local session = self:currentSession()
  if session then
    ns.Items.refresh(session, self:valuationPorts())
  end
end

-- The commands that apply in each state, in the order the frame shows
-- their buttons. Each is the name of a tracker method.
local COMMANDS = {
  [NO_SESSION] = { "start" },
  [RUNNING] = { "pause", "stop" },
  [PAUSED] = { "resume", "stop" },
}

-- The figures the frame shows, with `commands`: the commands that apply
-- now (see COMMANDS). Read after refresh, so that item values are current.
function Tracker:frameFigures()
  local session = self:currentSession() or NO_SESSION_RECORD
  local figures = figuresOf(session, self.ports.clock.now())
  figures.commands = COMMANDS[session.state]
  return figures
end

-- The history grouped by start zone, for `character` ("Name-Realm") or
-- for every character when it is nil: one row per zone, highest GPH first
-- (see Core/ZoneStats.lua). The current session is not in it.
function Tracker:zoneStats(character)
  return ns.ZoneStats.rows(self.saved.history, character)
end

ns.Tracker = Tracker
