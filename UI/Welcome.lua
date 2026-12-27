-- In-game layer: what a new player needs to begin, said once ever, in the
-- line at the first login (Game/Lifecycle.lua): how a session starts, where
-- the window and the commands are, and, while no price addon is loaded, that
-- one would help.
--
-- KezanDB.toWelcome is true from the making of KezanDB (Kezan.lua) until then.
-- A KezanDB from before it was kept has none, and its player needs none. An
-- addon can also load for the first time at a /reload, which says no such
-- line: who has had a session by the next login has found the way.

local _, ns = ...

ns.addLoginText(function()
  if not ns.db.toWelcome then
    return nil
  end
  ns.db.toWelcome = nil
  if ns.tracker:currentSession() or #ns.db.history > 0 then
    return nil
  end
  local text = "Welcome! Go where you farm and press Start on the frame, or type /kz start: Kezan then counts what"
    .. " you earn an hour. /kz opens the window, and /kz help lists the commands."
  if #ns.tracker:loadedPriceSources() == 0 then
    text = text .. " Loot counts at vendor prices for now: with Auctionator and a scan at the auction house, it"
      .. " counts at auction prices."
  end
  return text
end)
