-- In-game layer: AFK auto-pause, opt-in and off by default. While it is
-- on, a ticker checks every few seconds whether the player has gone AFK
-- during a running session; when they have, it pauses the session and
-- says so. It never resumes the session: the player does.
--
-- It polls UnitIsAFK("player") rather than listening to
-- PLAYER_FLAGS_CHANGED, whose secret payload raised thousands of errors
-- in a report on another addon (#42). A secret result counts as not AFK.
-- Only a change to AFK pauses: a session started or resumed while already
-- AFK runs until the player comes back and goes AFK again.
--
-- The choice is KezanDB.afkPause, true when on; the settings go through
-- ns.setAfkPause.

local addonName, ns = ...

-- How often the ticker checks, in seconds.
local CHECK_SECONDS = 2.5

-- The ticker runs only while it is shown, so it is shown only while AFK
-- auto-pause is on.
local ticker = CreateFrame("Frame")
ticker:Hide()

-- Whether the player was AFK at the last check during a running session;
-- nil when there was none, so that the next check only takes note.
local wasAfk

local function isAfk()
  local afk = UnitIsAFK("player")
  return not ns.isSecret(afk) and afk == true
end

local function check()
  if not ns.tracker or not ns.tracker:runningSession() then
    wasAfk = nil
    return
  end
  local afk = isAfk()
  if afk and wasAfk == false then
    local paused = ns.tracker:pause()
    if paused then
      ns.print("Session paused: you went AFK. /kz resume, or Resume on the frame, continues it.")
    end
    wasAfk = nil
    return
  end
  wasAfk = afk
end

local sinceCheck = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
  sinceCheck = sinceCheck + elapsed
  if sinceCheck >= CHECK_SECONDS then
    sinceCheck = 0
    check()
  end
end)

-- Whether AFK auto-pause is on. Call it after ADDON_LOADED.
function ns.isAfkPauseOn()
  return ns.db.afkPause == true
end

-- Turns AFK auto-pause on or off, for the settings. The choice is saved.
-- Call it after ADDON_LOADED.
function ns.setAfkPause(on)
  ns.db.afkPause = on and true or nil
  wasAfk = nil
  ticker:SetShown(on)
end

ns.on("ADDON_LOADED", function(loadedName)
  if loadedName == addonName then
    ticker:SetShown(ns.isAfkPauseOn())
  end
end)
