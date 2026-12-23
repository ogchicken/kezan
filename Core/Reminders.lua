-- Session core (ADR 0003): what waits for the player in the mail. When an
-- auction ends, as the Sales section shows it; and the one line Kezan says
-- at login: the auctions that ended since a character's mailbox was last
-- looked at, and the mail that soon runs out, of every character. Plain
-- Lua 5.1 that reads no WoW global: Game/Reminders.lua tells it what the
-- mailbox shows and prints the line.
--
-- Its state is KezanDB.mailboxes, an optional table made on first use:
-- { [character] = { seenAt = <s>, expiresAt = <s or nil>, expiries = { <s>,
-- ... } or nil } }: when the character's mailbox was last looked at, when
-- the first of its mails that hold items or gold runs out, nil when none
-- does, and when each of the first MAX_EXPIRIES of them does, soonest first:
-- once the first has run out, the next is what matters. One kept before
-- 23 December 2026 has no expiries.

local _, ns = ...

local Reminders = {}

local SECONDS_PER_MINUTE = 60
local SECONDS_PER_HOUR = 3600
local SECONDS_PER_DAY = 86400

-- Mail that runs out within this many seconds is worth a line.
local RUNS_OUT_SOON = 5 * SECONDS_PER_DAY
-- How long a mail stays, so that an auction that ended longer ago has no
-- mail left to take.
local MAIL_SECONDS = 30 * SECONDS_PER_DAY
-- How many of a mailbox's expiry times are kept: twice the mails an inbox
-- shows.
local MAX_EXPIRIES = 100
-- How many characters the line names for each kind; the rest are counted.
local MOST_NAMED = 3

-- A span of time ahead, short: "45m", "2h", "3 days". Rounded down, so that
-- it never says more than is left, but never to nothing.
local function spanText(seconds)
  if seconds < SECONDS_PER_HOUR then
    return ("%dm"):format(math.max(1, math.floor(seconds / SECONDS_PER_MINUTE)))
  elseif seconds < 2 * SECONDS_PER_DAY then
    return ("%dh"):format(math.floor(seconds / SECONDS_PER_HOUR))
  end
  return ("%d days"):format(math.floor(seconds / SECONDS_PER_DAY))
end

-- When a listing's auction ends (Sales:openListings): "in 2h" as the owned
-- auctions said, "about 2h" when worked out from when it was posted, "ended",
-- or "—" when it isn't known, as they showed it still up after its end.
function Reminders.endsText(listing, now)
  if listing.endIsUnknown then
    return "—"
  elseif now < listing.endsAt then
    return (listing.endIsRead and "in " or "about ") .. spanText(listing.endsAt - now)
  end
  return "ended"
end

-- Keeps what a character's mailbox showed. mails: one entry for each
-- mail, { holds, daysLeft }: whether it holds items or gold, and the days
-- it has left, with a fraction, as the client gives them. That number
-- stands still while the mailbox is open, so it counts from `openedAt`,
-- when it was opened; `now` is the time of this look. False when a mail
-- can't be read, and nothing is kept then.
function Reminders.lookedAt(savedState, character, mails, openedAt, now)
  local expiries = {}
  for _, mail in ipairs(mails) do
    if mail.holds == nil or (mail.holds and type(mail.daysLeft) ~= "number") then
      return false
    end
    if mail.holds then
      table.insert(expiries, openedAt + math.floor(mail.daysLeft * SECONDS_PER_DAY))
    end
  end
  table.sort(expiries)
  for index = #expiries, MAX_EXPIRIES + 1, -1 do
    expiries[index] = nil
  end
  local mailboxes = savedState.mailboxes or {}
  savedState.mailboxes = mailboxes
  mailboxes[character] = {
    seenAt = now, expiresAt = expiries[1], expiries = #expiries > 0 and expiries or nil,
  }
  return true
end

-- When the first of a mailbox's mails that has not run out by `now` does,
-- or nil.
local function nextExpiry(mailbox, now)
  for _, expiresAt in ipairs(mailbox.expiries or { mailbox.expiresAt }) do
    if expiresAt > now then
      return expiresAt
    end
  end
  return nil
end

-- When a character's mailbox was last looked at, or nil. Before
-- KezanDB.mailboxes was kept, net worth kept when it last read the gold in
-- a character's mail (Core/NetWorth.lua).
local function lastLook(savedState, character)
  local mailbox = savedState.mailboxes and savedState.mailboxes[character]
  if mailbox then
    return mailbox.seenAt
  end
  local characters = savedState.inventory and savedState.inventory.characters
  local mailGold = characters and characters[character] and characters[character].mailGold
  return type(mailGold) == "table" and mailGold.seenAt or nil
end

-- What waits in the mail of every character but those in `leftOut`, {
-- [character] = true }, as { ended, runsOut }:
-- - ended: { character, count }, the auctions that ended since the
--   character's mailbox was last looked at, most first. awaiting: the
--   postings awaiting mail (Sales:awaitingMail) of every character;
-- - runsOut: { character, expiresAt }, the mail that runs out within 5
--   days, soonest first; mail that has already run out is gone.
function Reminders.waiting(savedState, awaiting, leftOut, now)
  local waiting, counts = { ended = {}, runsOut = {} }, {}
  for _, posting in ipairs(awaiting) do
    local since = math.max(lastLook(savedState, posting.character) or 0, now - MAIL_SECONDS)
    if posting.endsAt > since and not leftOut[posting.character] then
      counts[posting.character] = (counts[posting.character] or 0) + (posting.auctions or 1)
    end
  end
  for character, count in pairs(counts) do
    table.insert(waiting.ended, { character = character, count = count })
  end
  table.sort(waiting.ended, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.character < b.character
  end)
  for character, mailbox in pairs(savedState.mailboxes or {}) do
    local expiresAt = nextExpiry(mailbox, now)
    if expiresAt and expiresAt - now <= RUNS_OUT_SOON and not leftOut[character] then
      table.insert(waiting.runsOut, { character = character, expiresAt = expiresAt })
    end
  end
  table.sort(waiting.runsOut, function(a, b)
    if a.expiresAt ~= b.expiresAt then
      return a.expiresAt < b.expiresAt
    end
    return a.character < b.character
  end)
  return waiting
end

-- A list of characters, each as text(entry) says it, "Grim 3, Zap 2 and 1
-- more": MOST_NAMED at most.
local function named(entries, text)
  local parts = {}
  for index = 1, math.min(#entries, MOST_NAMED) do
    parts[index] = text(entries[index])
  end
  local list = table.concat(parts, ", ")
  if #entries > MOST_NAMED then
    list = ("%s and %d more"):format(list, #entries - MOST_NAMED)
  end
  return list
end

-- What waits (Reminders.waiting) as one line, or nil when nothing does:
-- "5 auctions ended since you last checked the mail (Grim 3, Zap 2). Mail
-- runs out on Zap in 3 days." characterText(character): the character as
-- the player reads it.
function Reminders.line(waiting, now, characterText)
  local parts, auctions = {}, 0
  for _, entry in ipairs(waiting.ended) do
    auctions = auctions + entry.count
  end
  if auctions > 0 then
    table.insert(parts, ("%d %s ended since you last checked the mail (%s)."):format(auctions,
      auctions == 1 and "auction" or "auctions", named(waiting.ended, function(entry)
        return ("%s %d"):format(characterText(entry.character), entry.count)
      end)))
  end
  if #waiting.runsOut > 0 then
    table.insert(parts, ("Mail runs out on %s."):format(named(waiting.runsOut, function(entry)
      return ("%s in %s"):format(characterText(entry.character), spanText(entry.expiresAt - now))
    end)))
  end
  if #parts == 0 then
    return nil
  end
  return table.concat(parts, " ")
end

ns.Reminders = Reminders
