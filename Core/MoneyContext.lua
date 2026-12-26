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
--   moment if no change comes. But several mails taken in quick
--   succession can have their money come as one change, which their notes
--   then explain together, each for its own mail's money. The same goes
--   for a purchase, an item bought back and a refund, whose price is
--   known: such a note explains that much money and no other. A quest
--   turned in or a coin loot line can come just after the change it
--   reports; when a window has already explained that change, the late
--   note is dropped, so it does not claim the next one;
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
  -- { category, at, sign, within, copper, isExact, isBack, itemID } each,
  -- oldest first. copper is the change expected, negative for money paid,
  -- when it is known; isExact, true when the note explains no other
  -- amount; isBack, true when the money takes back an earlier change;
  -- itemID, the item paid for, when known.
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
-- is "auction" for an auction house sale and "mail" for any other. `copper`,
-- optional, is the money it held.
function MoneyContext:mailTaken(category, copper)
  self:note(category, nil, GRACE)
  self.notes[#self.notes].copper = type(copper) == "number" and copper > 0 and copper or nil
end

-- The player bought an item from a merchant for `copper`; `itemID` is the
-- item, or nil when it isn't known.
function MoneyContext:buying(itemID, copper)
  self:priceNote({ copper = -copper, itemID = itemID })
end

-- The player bought back what they had sold for `copper`.
function MoneyContext:buyingBack(copper)
  self:priceNote({ copper = -copper, isBack = true })
end

-- The player gave a purchase back to a merchant, who returns `copper` for
-- it; `itemID` as for MoneyContext:buying.
function MoneyContext:refunding(itemID, copper)
  self:priceNote({ copper = copper, isBack = true, itemID = itemID })
end

-- A merchant's note whose amount is known. One of nothing moves no money.
function MoneyContext:priceNote(note)
  if note.copper ~= 0 then
    note.category, note.isExact = "merchant", true
    note.at, note.within = self.clock.now(), GRACE
    table.insert(self.notes, note)
  end
end

-- The player turned in a quest that pays or costs money.
function MoneyContext:questTurnedIn()
  self:lateNote("quest", nil, GRACE)
end

-- A coin loot line arrived: the player looted coin or got a share of it.
function MoneyContext:lootLine()
  self:lateNote("loot", GAINED, LOOT_LINE)
end

-- Whether a note is of a mail whose money is known.
local function isMailMoney(note)
  return note.copper ~= nil and not note.isExact
end

local function explains(note, delta)
  if note.isExact then
    return false -- MoneyContext:notesOf found none of its amount.
  end
  return note.sign == nil or (note.sign == GAINED and delta > 0) or (note.sign == SPENT and delta < 0)
end

-- Uses the notes from `first` to `last` up. A mail's money having come, the
-- server is answering: the other mails taken are waited for from now.
function MoneyContext:useNotes(first, last)
  local now = self.clock.now()
  local isMail = isMailMoney(self.notes[first])
  for _ = first, last do
    table.remove(self.notes, first)
  end
  for _, note in ipairs(isMail and self.notes or {}) do
    note.at = isMailMoney(note) and now or note.at
  end
end

-- Whether two notes' money can come as one change: mails with mails, and
-- purchases with purchases.
local function comeTogether(note, other)
  return other ~= nil and other.copper ~= nil and note.isExact == other.isExact
    and (note.copper > 0) == (other.copper > 0)
end

-- The notes made one after the other, such as mails taken, whose money adds
-- up to `delta`: from which note to which, or nil. One alone comes first.
function MoneyContext:notesOf(delta)
  local notes = self.notes
  for index, note in ipairs(notes) do
    if note.copper == delta then
      return index, index
    end
  end
  for first = 1, #notes do
    local sum, last = notes[first].copper or 0, first
    while sum * delta > 0 and math.abs(sum) < math.abs(delta) and comeTogether(notes[first], notes[last + 1]) do
      last = last + 1
      sum = sum + notes[last].copper
    end
    if last > first and sum == delta then
      return first, last
    end
  end
  return nil
end

-- What the notes that still count say of `delta`, using them up: a list of
-- parts, one for each category, and for each item bought or given back, or
-- nil when none explains it. Lapsed notes are dropped.
function MoneyContext:takeNotes(delta)
  local now = self.clock.now()
  for index = #self.notes, 1, -1 do
    if now - self.notes[index].at > self.notes[index].within then
      table.remove(self.notes, index)
    end
  end
  local first, last = self:notesOf(delta)
  if first then
    local parts, byKey = {}, {}
    for index = first, last do
      local note = self.notes[index]
      local key = ("%s:%s:%s"):format(note.category, tostring(note.itemID), tostring(note.isBack))
      local part = byKey[key]
      if not part then
        part = { category = note.category, delta = 0, isBack = note.isBack, itemID = note.itemID }
        byKey[key] = part
        table.insert(parts, part)
      end
      part.delta = part.delta + note.copper
    end
    self:useNotes(first, last)
    return parts
  end
  for index, note in ipairs(self.notes) do
    if explains(note, delta) then
      self:useNotes(index, index)
      return { { category = note.category, delta = delta } }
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

-- The money categories of a change of `delta` copper that the game reports
-- now, as a list of { category, delta, isBack, itemID } that adds up to it:
-- one, but for the money of several mails or purchases. isBack: true when it
-- takes back an earlier change, a sale bought back or a purchase refunded;
-- itemID: the item bought or refunded, when known. Nil when nothing open or just done explains it: the
-- caller may then ask lateCategories a moment later.
function MoneyContext:categories(delta)
  local parts = self:takeNotes(delta)
  if parts then
    return parts
  end
  local category = self:windowCategory()
  if category then
    self.explainedAt[category] = self.clock.now()
  end
  return category and { { category = category, delta = delta } } or nil
end

-- The categories of a change nothing explained when it came, asked a moment
-- later: a note made since, such as a coin loot line or a quest turned in
-- that the game reported after the change, else "other". A window opened
-- since does not count.
function MoneyContext:lateCategories(delta)
  return self:takeNotes(delta) or { { category = OTHER, delta = delta } }
end

ns.MoneyContext = MoneyContext
