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
-- { [character] = { readAt = <s>, mails = { [<what a mail says>] = { <s>, ...
-- } } } }: when the inbox was last read, and when each mail was first seen,
-- the first first.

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
  }, Sightings)
end

-- What Kezan can know a mail by: mail = { kind, name, itemID, units, bid,
-- buyout }, units those it holds now.
function Sightings.key(mail)
  local parts = {}
  for index, field in ipairs({ "kind", "name", "itemID", "units", "bid", "buyout" }) do
    parts[index] = tostring(mail[field])
  end
  return table.concat(parts, "|")
end

local function askedOf(self, character)
  self.asking[character] = self.asking[character] or {}
  return self.asking[character]
end

-- The character's inbox holds these mails now, as Sightings.key takes them;
-- isPartial when it can hold more.
function Sightings:read(character, mails, isPartial, now)
  local counts, asked = {}, askedOf(self, character)
  for _, mail in ipairs(mails) do
    local key = Sightings.key(mail)
    counts[key] = (counts[key] or 0) + 1
  end
  local kept = {}
  for key, times in pairs(self.saved[character] and self.saved[character].mails or {}) do
    local gone = isPartial and 0 or math.max(#times - (counts[key] or 0), 0)
    kept[key] = gone < #times and { unpack(times, gone + 1) } or nil
    asked[key] = math.max((asked[key] or 0) - gone, 0)
  end
  for key, count in pairs(counts) do
    kept[key] = kept[key] or {}
    for _ = #kept[key] + 1, count do
      table.insert(kept[key], now)
    end
  end
  self.saved[character] = { readAt = now, mails = kept }
  self:prune(now)
end

-- When the `nth` of the mails with this key that aren't being taken was first
-- seen, or nil.
function Sightings:at(character, key, nth)
  local times = self.saved[character] and self.saved[character].mails[key]
  return times and times[(askedOf(self, character)[key] or 0) + nth]
end

-- A mail is being taken. Returns when it was first seen, or nil.
function Sightings:asks(character, key)
  local at, asked = self:at(character, key, 1), askedOf(self, character)
  asked[key] = (asked[key] or 0) + 1
  return at
end

-- A mail being taken was (isTaken), or wasn't after all. An inbox read before
-- this may have shown it gone already.
function Sightings:asked(character, key, isTaken)
  local asked = askedOf(self, character)
  if (asked[key] or 0) == 0 then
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
