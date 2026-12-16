-- In-game layer: the valuable-drop alert (#54). When the tracker reports
-- a drop worth the alert (Core/Tracker.lua, chatLine), it plays the raid
-- warning sound and shows a raid-warning-style message naming the item
-- and its value, through RaidWarningUtil.AddMessage: RaidNotice_AddMessage
-- is a deprecated wrapper of it on Forever, defined only with the
-- loadDeprecationFallbacks CVar set (Blizzard_RaidWarning and
-- Blizzard_DeprecatedRaidWarning in the Forever UI source). Should the
-- message fail, it goes to the chat frame instead.
--
-- A drop whose item info hasn't loaded is worth 0 when it arrives, or the
-- last value of an item the session holds already (the report's
-- `pending`). It waits for GET_ITEM_INFO_RECEIVED, for a short while,
-- and is valued again then, whatever its value on arrival.
--
-- The alert's on/off and threshold are the tracker's, account-wide.
-- /kz alert and the settings both go through ns.setValuableDrops.

local _, ns = ...

local MESSAGE_COLOR = { r = 1, g = 0.82, b = 0 }
local MESSAGE_SECONDS = 6

-- How long a drop waits for its item info, in seconds.
local WAIT_SECONDS = 10

local function announce(link, quantity, value)
  local item = quantity > 1 and ("%sx%d"):format(link, quantity) or link
  local text = ("Valuable drop: %s, worth %s"):format(item, GetMoneyString(value))
  if SOUNDKIT and SOUNDKIT.RAID_WARNING then
    pcall(PlaySound, SOUNDKIT.RAID_WARNING)
  end
  local shown = RaidWarningUtil and RaidWarningUtil.AddMessage
    and pcall(RaidWarningUtil.AddMessage, text, MESSAGE_COLOR, MESSAGE_SECONDS)
  if not shown then
    ns.print(text)
  end
end

-- Drops waiting for their item info: { link, itemID, quantity, waitUntil },
-- waitUntil in GetTime seconds.
local waiting = {}

-- A drop the tracker counted (see Tracker:chatLine). Chat.lua calls it.
function ns.dropLooted(drop)
  if drop.pending and not ns.itemFacts.lookup(drop.link) then
    table.insert(waiting, {
      link = drop.link,
      itemID = ns.ItemLinks.itemID(drop.link),
      quantity = drop.quantity,
      waitUntil = GetTime() + WAIT_SECONDS,
    })
  elseif drop.valuable then
    announce(drop.link, drop.quantity, drop.value)
  end
end

ns.on("GET_ITEM_INFO_RECEIVED", function(itemID)
  if #waiting == 0 or ns.isSecret(itemID) then
    return
  end
  local now = GetTime()
  for index = #waiting, 1, -1 do
    local drop = waiting[index]
    if now > drop.waitUntil then
      table.remove(waiting, index)
    elseif drop.itemID == itemID and ns.itemFacts.lookup(drop.link) then
      table.remove(waiting, index)
      local value = drop.quantity * ns.tracker:itemValue(drop.link)
      if ns.tracker:isValuableDrop(value) then
        announce(drop.link, drop.quantity, value)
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
    ns.print(("Valuable-drop alert on, for drops worth %s or more."):format(GetMoneyString(threshold)))
  else
    ns.print(("Valuable-drop alert off. Its threshold is %s."):format(GetMoneyString(threshold)))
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
