-- In-game layer: chat-event adapters. Each turns a chat event into the
-- tracker's chat line of one kind, or into an unreadable-line notice when
-- the text arrives secret (research/2026-11-27-loot-and-money-events.md).

local _, ns = ...

local isSecret = ns.isSecret

-- A handler for a chat event whose text is a line of the given kind
-- ("coin" or "loot").
local function chatAdapter(kind)
  return function(text)
    local tracker = ns.tracker
    if not tracker then
      return
    end
    if isSecret(text) then
      tracker:unreadableLine()
    else
      -- A drop the session counted may call for the valuable-drop
      -- alert (Alerts.lua).
      local drop = tracker:chatLine(kind, text)
      if drop then
        ns.dropLooted(drop)
      end
    end
  end
end

ns.on("CHAT_MSG_MONEY", chatAdapter("coin"))
ns.on("CHAT_MSG_LOOT", chatAdapter("loot"))
