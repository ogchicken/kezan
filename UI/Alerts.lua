-- In-game layer: the valuable-drop alert (#54). When the tracker reports
-- a drop worth the alert (Core/Tracker.lua, chatLine), it plays the raid
-- warning sound and shows a raid-warning-style message naming the item
-- and its value, through RaidWarningUtil.AddMessage: RaidNotice_AddMessage
-- is a deprecated wrapper of it on Forever, defined only with the
-- loadDeprecationFallbacks CVar set (Blizzard_RaidWarning and
-- Blizzard_DeprecatedRaidWarning in the Forever UI source). Should the
-- message fail, it goes to the chat frame instead.
--
-- A drop whose value can't be known yet (the report's `pending`), as its
-- item info or a disenchant material's hasn't loaded, is worth 0 when it
-- arrives, a partial value, or the last value of an item the session
-- holds already. It waits, for a short while, valued again at each
-- GET_ITEM_INFO_RECEIVED until its value can be known, whatever its value
-- on arrival.
--
-- One whose price should be checked (Core/PriceDoubt.lua) says so: the alert is
-- where an absurd listing is seen first.
--
-- The alert's on/off and threshold are the tracker's, account-wide.
-- /kz alert and the settings both go through ns.setValuableDrops.

local _, ns = ...

local MESSAGE_COLOR = { r = 1, g = 0.82, b = 0 }
local MESSAGE_SECONDS = 6

-- How long a drop waits for its value to be known, in seconds.
local WAIT_SECONDS = 10

local function announce(link, quantity, value, doubt)
  local item = quantity > 1 and ("%s x%d"):format(link, quantity) or link
  local text = ("Valuable drop: %s, worth %s%s"):format(item, ns.signedMoneyText(value),
    doubt and " (check this price)" or "")
  if SOUNDKIT and SOUNDKIT.RAID_WARNING then
    pcall(PlaySound, SOUNDKIT.RAID_WARNING)
  end
  local shown = RaidWarningUtil and RaidWarningUtil.AddMessage
    and pcall(RaidWarningUtil.AddMessage, text, MESSAGE_COLOR, MESSAGE_SECONDS)
  if not shown then
    ns.print(text)
  end
end

-- Drops waiting for their value to be known: { link, quantity,
-- waitUntil }, waitUntil in GetTime seconds.
local waiting = {}

-- A drop the tracker counted (see Tracker:chatLine). Game/Chat.lua calls it.
function ns.dropLooted(drop)
  if drop.pending then
    table.insert(waiting, {
      link = drop.link,
      quantity = drop.quantity,
      waitUntil = GetTime() + WAIT_SECONDS,
    })
  elseif drop.valuable then
    announce(drop.link, drop.quantity, drop.value, drop.doubt)
  end
end

-- Any item's info may be the one a waiting drop's value reads: the drop's
-- own, or a disenchant material's.
ns.on("GET_ITEM_INFO_RECEIVED", function()
  if #waiting == 0 then
    return
  end
  local now = GetTime()
  for index = #waiting, 1, -1 do
    local drop = waiting[index]
    if now > drop.waitUntil then
      table.remove(waiting, index)
    else
      local copper, known, _, doubt = ns.tracker:itemValueKnown(drop.link)
      if known then
        table.remove(waiting, index)
        local value = drop.quantity * copper
        if ns.tracker:isValuableDrop(value) then
          announce(drop.link, drop.quantity, value, doubt)
        end
      end
    end
  end
end)

-- Turns the alert on or off and, when given, sets its threshold in
-- copper, for /kz alert and the settings. True, or nil and a reason.
function ns.setValuableDrops(on, threshold)
  return ns.tracker:setValuableDrops(on, threshold)
end

-- Whether the alert is on, and its threshold in copper.
function ns.valuableDrops()
  return ns.tracker:valuableDrops()
end

local function printAlert()
  local on, threshold = ns.valuableDrops()
  if on then
    ns.print(("Valuable-drop alert on, for drops worth %s or more."):format(ns.signedMoneyText(threshold)))
  else
    ns.print(("Valuable-drop alert off. Its threshold is %s."):format(ns.signedMoneyText(threshold)))
  end
end

ns.addCommand("alert", "show or set the valuable-drop alert, such as /kz alert 25g or /kz alert off", function(rest)
  local word = rest:lower()
  if word == "" then
    printAlert()
    return
  elseif word == "on" or word == "off" then
    ns.setValuableDrops(word == "on")
    printAlert()
    return
  end
  local copper, reason = ns.Money.parse(rest)
  -- An amount below 1 copper is no alert price either: the alert says why.
  if reason == ns.Money.BELOW_COPPER then
    copper = 0
  end
  local ok
  if copper then
    ok, reason = ns.setValuableDrops(true, copper)
  end
  if ok then
    printAlert()
  else
    ns.print(reason)
  end
end)
