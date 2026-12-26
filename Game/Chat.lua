-- In-game layer: chat-event adapters. Each turns a chat event into the
-- tracker's chat line of one kind, or into an unreadable-line notice when
-- the text arrives secret (research/2026-11-27-loot-and-money-events.md).
-- A secret line that the event's sender name or GUID shows to be another
-- player's, as in a group, is no line of the player's and is not counted.

local _, ns = ...

local isSecret = ns.isSecret

-- A readable, non-empty string from an event's payload, or nil.
local function readableString(value)
  if isSecret(value) or type(value) ~= "string" or value == "" then
    return nil
  end
  return value
end

-- Whether a chat line's sender, its name (arg2) or its GUID (arg12), can
-- be read and is someone other than the player. False when neither
-- tells: the line may be the player's.
local function isOtherPlayers(senderName, senderGUID)
  local guid = readableString(senderGUID)
  if guid then
    local playerGUID = UnitGUID("player")
    if not isSecret(playerGUID) and playerGUID then
      return guid ~= playerGUID
    end
  end
  local name = readableString(senderName)
  if name then
    local playerName, surname = UnitName("player")
    if not isSecret(playerName) and playerName then
      -- The name may carry the surname and the realm: "Name Surname-Realm".
      local sender = name:match("^[^%-]+")
      surname = readableString(surname)
      if surname and sender ~= playerName then
        return sender ~= playerName .. " " .. surname
      end
      return sender ~= playerName
    end
  end
  return false
end

-- A handler for a chat event whose text is a line of the given kind
-- ("coin" or "loot").
local function chatAdapter(kind)
  return function(text, senderName, ...)
    local tracker = ns.tracker
    if not tracker then
      return
    end
    if isSecret(text) then
      -- The sender's GUID is the event's twelfth value.
      local senderGUID = select(10, ...)
      if not isOtherPlayers(senderName, senderGUID) then
        tracker:unreadableLine()
      end
    else
      -- A drop the session counted may call for the valuable-drop
      -- alert (UI/Alerts.lua).
      local drop = tracker:chatLine(kind, text)
      if kind == "coin" or drop then
        ns.changed("farm")
      end
      if drop then
        if drop.pending then
          ns.dropWaitsForInfo()
        end
        ns.dropLooted(drop)
      end
    end
  end
end

-- A patch can take away one of the client's own texts Kezan reads these lines
-- by. The rest still counts, and the player is told at each login that this
-- doesn't.
ns.addLoginText(function()
  local missing = ns.tracker:missingLootStrings()
  if #missing == 0 then
    return nil
  end
  return ("Some loot doesn't count: this version of the game no longer has the text Kezan reads it by (%s). Look for"
    .. " a newer Kezan."):format(table.concat(missing, ", "))
end)

ns.on("CHAT_MSG_MONEY", chatAdapter("coin"))
ns.on("CHAT_MSG_LOOT", chatAdapter("loot"))
