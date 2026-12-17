-- Session core (ADR 0003): the money context. It puts each change of the
-- player's money in a money category from what was open when the change
-- came, or what the player had just done (ADR 0006). Plain Lua 5.1 that
-- reads no WoW global; Game/Money.lua tells it about windows, hooks and chat
-- lines as they happen and asks it about each change.
--
-- Two kinds of evidence, the more precise first:
-- - notes: something the player just did that moves money once: a
--   repair, a mail taken, a quest turned in, a coin loot line. A note
--   explains one change, the oldest note first, and lapses after a
--   moment if no change comes. A quest turned in or a coin loot line can
--   come just after the change it reports; when a window has already
--   explained that change, the late note is dropped, so it does not claim
--   the next one;
-- - windows: a merchant, flight master, mailbox, auction house, trade,
--   trainer, quest or loot window. A change while one is open falls in
--   its category; the window opened last wins. The game can report the
--   change just after the window has closed, so a window still counts
--   for a moment after it closes.

local _, ns = ...

local MoneyContext = {}
MoneyContext.__index = MoneyContext

-- How long, in seconds, a closed window or a note still counts. The
-- server's answer to a click comes within a round trip.
local GRACE = 2
-- How long a coin loot line counts, in seconds: it arrives with the
-- change it reports.
local LOOT_LINE = 1

local GAINED = "gained"
local SPENT = "spent"
local OTHER = "other"

-- ports: clock, whose now() gives seconds, fractions allowed (GetTime()
-- in game).
function MoneyContext.new(ports)
  local context = setmetatable({}, MoneyContext)
  context.clock = ports.clock
  -- By category: { openedAt = <sequence> } while open, plus closedAt
  -- (seconds) and closedOrder (sequence) once closed.
  context.windows = {}
  -- { category, at, sign, within } each, oldest first.
  context.notes = {}
  -- By category: when, in seconds, a window last explained a change, for
  -- the note of that change that may still come late.
  context.explainedAt = {}
  context.sequence = 0
  return context
end

function MoneyContext:nextSequence()
  self.sequence = self.sequence + 1
  return self.sequence
end

-- A window opened: `window` is the money category it stands for.
function MoneyContext:opened(window)
  self.windows[window] = { openedAt = self:nextSequence() }
end

-- A window closed. A close with no open before it, as when the game
-- reports a close twice, changes nothing.
function MoneyContext:closed(window)
  local state = self.windows[window]
  if state and not state.closedAt then
    state.closedAt = self.clock.now()
    state.closedOrder = self:nextSequence()
  end
end

-- Notes that the next change falls in `category`. `sign`, when given, is
-- the only direction it explains: GAINED or SPENT.
function MoneyContext:note(category, sign, within)
  table.insert(self.notes, { category = category, at = self.clock.now(), sign = sign, within = within })
end

-- Notes a change that the game can report before the note: unless a
-- window of the same category explained a change within `within`, in
-- which case this is that change's note, come late, and is dropped.
function MoneyContext:lateNote(category, sign, within)
  local explainedAt = self.explainedAt[category]
  self.explainedAt[category] = nil
  if explainedAt and self.clock.now() - explainedAt <= within then
    return
  end
  self:note(category, sign, within)
end

-- The player repaired, all items or one, paying it themselves.
function MoneyContext:repairing()
  self:note("repair", SPENT, GRACE)
end

-- The player took money or a cash-on-delivery item from a mail; `category`
-- is "auction" for an auction house sale and "mail" for any other.
function MoneyContext:mailTaken(category)
  self:note(category, nil, GRACE)
end

-- The player turned in a quest that pays or costs money.
function MoneyContext:questTurnedIn()
  self:lateNote("quest", nil, GRACE)
end

-- A coin loot line arrived: the player looted coin or got a share of it.
function MoneyContext:lootLine()
  self:lateNote("loot", GAINED, LOOT_LINE)
end

local function explains(note, delta)
  return note.sign == nil or (note.sign == GAINED and delta > 0) or (note.sign == SPENT and delta < 0)
end

-- The category of the oldest note that still counts and explains `delta`,
-- which it uses up; nil when none does. Lapsed notes are dropped.
function MoneyContext:takeNote(delta)
  local now = self.clock.now()
  local index = 1
  while index <= #self.notes do
    local note = self.notes[index]
    if now - note.at > note.within then
      table.remove(self.notes, index)
    elseif explains(note, delta) then
      table.remove(self.notes, index)
      return note.category
    else
      index = index + 1
    end
  end
  return nil
end

-- The category of the window that explains a change now: the open window
-- opened last, else the window closed last if it closed a moment ago.
function MoneyContext:windowCategory()
  local now = self.clock.now()
  local open, openOrder, closed, closedOrder
  for window, state in pairs(self.windows) do
    if not state.closedAt then
      if not openOrder or state.openedAt > openOrder then
        open, openOrder = window, state.openedAt
      end
    elseif now - state.closedAt <= GRACE and (not closedOrder or state.closedOrder > closedOrder) then
      closed, closedOrder = window, state.closedOrder
    end
  end
  return open or closed
end

-- The money category of a change of `delta` copper that the game reports
-- now, or nil when nothing open or just done explains it: the caller may
-- then ask lateCategory a moment later.
function MoneyContext:category(delta)
  local category = self:takeNote(delta)
  if category then
    return category
  end
  category = self:windowCategory()
  if category then
    self.explainedAt[category] = self.clock.now()
  end
  return category
end

-- The category of a change nothing explained when it came, asked a moment
-- later: a note made since, such as a coin loot line or a quest turned in
-- that the game reported after the change, else "other". A window opened
-- since does not count.
function MoneyContext:lateCategory(delta)
  return self:takeNote(delta) or OTHER
end

ns.MoneyContext = MoneyContext
