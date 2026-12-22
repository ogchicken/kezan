-- In-game layer: /kz report, which sends one line about a session to chat
-- (SessionText.reportLine): the current session, else the last one this
-- character stopped. It goes to the group the player names, else to the
-- raid in a raid and to the party otherwise, and only ever because the
-- player typed the command.
--
-- The game can keep addons from sending chat, as during a boss fight
-- (C_ChatInfo.InChatMessagingLockdown): it then says so and sends nothing.

local _, ns = ...

local isSecret = ns.isSecret

-- Where a line can go, by the word typed.
local CHAT_TYPES = { party = "PARTY", raid = "RAID", guild = "GUILD", say = "SAY" }

-- Whether the player is in a group made by the group finder and in no
-- other, whose chat is INSTANCE_CHAT rather than PARTY or RAID.
local function isInInstanceGroupOnly()
  return not IsInGroup(LE_PARTY_CATEGORY_HOME) and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
end

-- The chat type for what the player typed, or nil and why it can't go
-- there.
local function chatTypeFor(word)
  if word == "" then
    word = IsInRaid() and "raid" or "party"
  end
  local chatType = CHAT_TYPES[word]
  if not chatType then
    return nil, "/kz report sends a line about your session to your group; /kz report party, raid, guild or say"
      .. " picks where."
  elseif word == "raid" and not IsInRaid() then
    return nil, "You aren't in a raid. /kz report party, guild or say sends it elsewhere."
  elseif word == "party" and not IsInGroup() then
    return nil, "You aren't in a group. /kz report guild or /kz report say sends it elsewhere."
  elseif word == "guild" and not IsInGuild() then
    return nil, "You aren't in a guild. /kz report party or /kz report say sends it elsewhere."
  end
  if (word == "raid" or word == "party") and isInInstanceGroupOnly() then
    return "INSTANCE_CHAT"
  end
  return chatType
end

local function isChatBlocked()
  if type(C_ChatInfo.InChatMessagingLockdown) ~= "function" then
    return false
  end
  local isRestricted = C_ChatInfo.InChatMessagingLockdown()
  return isSecret(isRestricted) or isRestricted == true
end

-- The session reported: the current one with its values now, else the last
-- one stopped; nil and a reason with neither.
local function reportedDetail()
  if ns.tracker:currentSession() then
    ns.refreshTracker(true)
    return ns.tracker:currentDetail()
  end
  return ns.tracker:latestDetail()
end

ns.addCommand("report", "send a line about your session to your group; /kz report guild or say sends it there",
  function(rest)
    local chatType, reason = chatTypeFor(rest:lower())
    if not chatType then
      ns.print(reason)
      return
    end
    local detail
    detail, reason = reportedDetail()
    if not detail then
      ns.print(reason)
      return
    end
    if isChatBlocked() then
      ns.print("The game doesn't let addons send chat right now, as during a boss fight. Try again after it.")
      return
    end
    local ok = pcall(C_ChatInfo.SendChatMessage, ns.SessionText.reportLine(detail), chatType)
    if not ok then
      ns.print("The game didn't take the line. Try again in a moment.")
    end
  end)
