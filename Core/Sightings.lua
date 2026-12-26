-- Session core (ADR 0003, ADR 0007): when Kezan first saw each auction house
-- mail that is still in a character's inbox. A mail seen before a posting was
-- made can't be of it, however late it is taken. Plain Lua 5.1 that reads no
-- WoW global: Game/Sales.lua reads the inbox, and Core/Sales.lua asks here.
--
-- A mail has no ID, so mails that say the same are counted, not told apart:
-- of as many as were seen before, the first ones are still there, and the
-- first seen is taken first. When fewer are left, the last seen are kept: a
-- sighting is never earlier than the mail's own, but for one taken, and
-- another like it come, where Kezan wasn't loaded.
--
-- Its state is KezanDB.sales.inbox, optional, made on first use:
-- { [character] = { readAt = <s>, fullAt = <s or nil>, mails = { [<what a mail
-- says>] = { <s>, ... } } } }: when the inbox was last read, when all of it
-- was, and when each mail was first seen, the first first.

local _, ns = ...

local Sightings = {}
Sightings.__index = Sightings

-- How long a mail stays, in seconds, and a day more.
local LONGEST = 31 * 86400

-- saved: KezanDB.sales.
function Sightings.new(saved)
  saved.inbox = saved.inbox or {}
  return setmetatable({
    saved = saved.inbox,
    -- By character and mail, how many of the first seen are being taken.
    asking = {},
    -- And how many asked for an inbox read since shows gone, until each is told
    -- to be taken.
    gone = {},
    -- By character, true when the last read can have missed some: one in the
    -- same second as a whole one has its times.
    isPartial = {},
  }, Sightings)
end

-- What a mail says, in the order its key has it: name last, as it can hold
-- anything.
local FIELDS = { "kind", "itemID", "units", "bid", "buyout" }

-- What Kezan can know a mail by: mail = { kind, name, itemID, units, bid,
-- buyout }, units those it holds now, nil for a sale without an invoice.
function Sightings.key(mail)
  local parts = {}
  for index, field in ipairs(FIELDS) do
    parts[index] = tostring(mail[field])
  end
  table.insert(parts, tostring(mail.name))
  return table.concat(parts, "|")
end

-- The mail a key is of; nil for one a version made while 0.6.0 was gave.
local function mailOf(key)
  local kind, itemID, units, bid, buyout, name = key:match("^(%a+)|([%dnil]+)|([%dnil]+)|([%dnil]+)|([%dnil]+)|(.*)$")
  return kind and {
    kind = kind, itemID = tonumber(itemID), units = tonumber(units), bid = tonumber(bid), buyout = tonumber(buyout),
    name = name,
  }
end

local function askedOf(self, character)
  self.asking[character] = self.asking[character] or {}
  return self.asking[character]
end

local function goneOf(self, character)
  self.gone[character] = self.gone[character] or {}
  return self.gone[character]
end

-- The character's inbox holds these mails now, as Sightings.key takes them;
-- isPartial when it can hold more.
function Sightings:read(character, mails, isPartial, now)
  local counts, asked, askedGone = {}, askedOf(self, character), goneOf(self, character)
  for _, mail in ipairs(mails) do
    local key = Sightings.key(mail)
    counts[key] = (counts[key] or 0) + 1
  end
  local kept = {}
  for key, times in pairs(self.saved[character] and self.saved[character].mails or {}) do
    local gone = isPartial and 0 or math.max(#times - (counts[key] or 0), 0)
    kept[key] = gone < #times and { unpack(times, gone + 1) } or nil
    local shown = math.min(asked[key] or 0, gone)
    asked[key], askedGone[key] = (asked[key] or 0) - shown, (askedGone[key] or 0) + shown
  end
  for key, count in pairs(counts) do
    kept[key] = kept[key] or {}
    for _ = #kept[key] + 1, count do
      table.insert(kept[key], now)
    end
  end
  local fullAt = now
  if isPartial then
    fullAt = self:lookedAt(character)
  end
  self.saved[character] = { readAt = now, fullAt = fullAt, mails = kept }
  self.isPartial[character] = isPartial or nil
  self:prune(now)
end

-- When the `nth` of the mails with this key that aren't being taken was first
-- seen, or nil.
function Sightings:at(character, key, nth)
  local times = self.saved[character] and self.saved[character].mails[key]
  return times and times[(askedOf(self, character)[key] or 0) + nth]
end

-- The mails the character's inbox held when it was last read, less those taken
-- since; one being taken is still there: { kind, name, itemID, units, bid, buyout, at } each, `at` when
-- it was read.
function Sightings:mails(character)
  local list, inbox = {}, self.saved[character]
  for key, times in pairs(inbox and inbox.mails or {}) do
    for _ = 1, #times do
      local mail = mailOf(key)
      if mail then
        mail.at = inbox.readAt
        table.insert(list, mail)
      end
    end
  end
  table.sort(list, function(a, b) return Sightings.key(a) < Sightings.key(b) end)
  return list
end

-- Whether the last read showed the whole of the character's inbox.
function Sightings:isWhole(character)
  local inbox = self.saved[character]
  return inbox ~= nil and inbox.fullAt == inbox.readAt and not self.isPartial[character]
end

-- When the whole of the character's inbox was last read, or nil.
function Sightings:lookedAt(character)
  return self.saved[character] and self.saved[character].fullAt
end

-- A mail is being taken. Returns when it was first seen, or nil. When more are
-- asked for than are there, one is asked for again: the last of them.
function Sightings:asks(character, key)
  local times = self.saved[character] and self.saved[character].mails[key]
  local at, asked = self:at(character, key, 1) or times and times[#times], askedOf(self, character)
  asked[key] = (asked[key] or 0) + 1
  return at
end

-- A mail being taken was (isTaken), or wasn't after all. An inbox read before
-- this may have shown it gone already.
function Sightings:asked(character, key, isTaken)
  local asked, gone = askedOf(self, character), goneOf(self, character)
  if (asked[key] or 0) == 0 or isTaken and (gone[key] or 0) > 0 then
    gone[key] = math.max((gone[key] or 0) - 1, 0)
    return
  end
  asked[key] = asked[key] - 1
  local times = isTaken and self.saved[character] and self.saved[character].mails[key]
  if times then
    table.remove(times, 1)
  end
end

-- The rest of a mail begun was taken, the last time before now at `begunAt`.
-- It was shown with those units only since then: of the mails with this key
-- it is the first seen from then on.
function Sightings:restTaken(character, key, begunAt)
  local times = self.saved[character] and self.saved[character].mails[key] or {}
  for index, at in ipairs(times) do
    if at >= begunAt then
      table.remove(times, index)
      return
    end
  end
end

-- Forgets a character's sightings when mail was taken after the last read:
-- by a version that doesn't keep them, which others like it can have followed.
function Sightings:takenAt(character, at)
  if self.saved[character] and at > self.saved[character].readAt then
    self.saved[character] = nil
  end
end

-- Forgets mails that must be gone by now.
function Sightings:prune(now)
  for character, inbox in pairs(self.saved) do
    for key, times in pairs(inbox.mails) do
      while times[1] and now - times[1] > LONGEST do
        table.remove(times, 1)
      end
      inbox.mails[key] = times[1] and times or nil
    end
    if now - inbox.readAt > LONGEST then
      self.saved[character] = nil
    end
  end
end

ns.Sightings = Sightings
