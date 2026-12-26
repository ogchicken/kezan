-- In-game layer: watched items and their dry streaks as the player sees
-- them (#74, Core/Watch.lua). Watches are account-wide, kept by the
-- tracker in KezanDB.watched.
-- - /kz watch <item> (shift-clicked, or its name or item ID), optionally
--   followed by a typed rate, 1/400 or 1 in 400, watches it: Kezan counts the kills of
--   the mobs whose drop tables hold it, else of the last mob or boss the
--   current session killed, else from its first drop, and says which.
--   /kz watch alone lists the watched items with their streaks;
--   /kz unwatch <item> stops watching one;
-- - when a watched item drops while a session runs, a chat line says
--   after how many kills, at the player's rate: "[Pattern] dropped after
--   61 kills (your rate 1 in 38)."; and which mob or boss Kezan now
--   counts for it, when the drop gave it a new one;
-- - a mob's drill-down (UI/DropTable.lua) has a Dry column, the kills since
--   each watched item last dropped, and right-clicking a row watches the
--   item from that mob, or stops watching it;
-- - item tooltips of a watched item add "Kezan: dry for 61 kills · your
--   rate 1 in 38 · about 1 streak in 5 lasts this long" (UI/Tooltip.lua
--   asks ns.watchTooltipLine), whatever the item value setting;
-- - the GPH frame's Watched row (UI/Frame.lua, ns.watchedFrameText) shows
--   the first watched item: "Pattern X: dry 61 · avg 38".

local _, ns = ...

-- How long the frame's characters of an item name run before "…".
local FRAME_NAME_SIZE = 14

local function mobNames(npcIDs)
  local names = {}
  for index, npcID in ipairs(npcIDs) do
    if index > 3 then
      table.insert(names, ("%d more"):format(#npcIDs - 3))
      break
    end
    table.insert(names, ns.mobName(npcID))
  end
  if #names <= 1 then
    return names[1] or ""
  end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- What /kz watch says it counts for a new watch.
local function watchedText(result, rate)
  local text
  if result.from == "history" or result.from == "mob" then
    text = ("Watching %s: counting kills of %s."):format(result.link, mobNames(result.mobs))
  elseif result.from == "lastKill" and result.encounter then
    text = ("Watching %s: counting kills of %s, the last boss you killed."):format(result.link,
      result.encounter.name or "that boss")
  elseif result.from == "lastKill" then
    text = ("Watching %s: counting kills of %s, the last mob you killed."):format(result.link,
      mobNames(result.mobs))
  else
    text = ("Watching %s. Its kills count from its first drop, from the mob that gives it."):format(result.link)
  end
  if rate then
    text = ("%s Rate %s."):format(text, ns.DropTables.chanceText({ chance = rate }))
  end
  return text
end

-- Watches the item with this link; rate and npcID as tracker:watch.
-- Says what happened and rebuilds the Mobs section's views. True, or
-- nil when the tracker refused.
local function watch(link, rate, npcID)
  local result, reason = ns.tracker:watch(link, rate, npcID)
  if not result then
    ns.print(reason)
    return nil
  end
  if result.already and rate then
    ns.print(("%s: rate set to %s."):format(result.link, ns.DropTables.chanceText({ chance = rate })))
  elseif result.already and npcID then
    ns.print(("%s: counting kills of %s too."):format(result.link, ns.mobName(npcID)))
  elseif result.already then
    ns.print(ns.Watch.listText(ns.tracker:watchStatus(result.itemID)))
  else
    local text = watchedText(result, rate)
    if ns.tracker:currentSession() and not ns.tracker:runningSession() then
      text = text .. " Kills count only while the session runs: /kz resume."
    elseif not ns.tracker:currentSession() then
      text = text .. " Kills count only while a session runs: /kz start."
    end
    ns.print(text)
  end
  ns.refreshMobs()
  ns.refreshItems()
  return true
end

-- Whether unwatching the item forgets streaks: its dry streak so far or
-- its longest.
local function hasStreaks(itemID)
  local status = ns.tracker:watchStatus(itemID)
  return status ~= nil and ((status.killsSince or 0) > 0 or (status.longest or 0) > 0)
end

local function unwatch(itemID, link)
  local streaks = hasStreaks(itemID)
  local ok, reason = ns.tracker:unwatch(itemID)
  if ok and streaks then
    ns.print(("No longer watching %s. Its dry streak and its longest streak are forgotten."):format(link))
  else
    ns.print(ok and ("No longer watching %s."):format(link) or reason)
  end
  ns.refreshMobs()
  ns.refreshItems()
end

local function printWatched()
  local items = ns.tracker:watchedItems()
  if #items == 0 then
    ns.print("No items watched. /kz watch and a shift-clicked item counts its dry streak.")
    return
  end
  ns.print("Watched items:")
  for _, status in ipairs(items) do
    print("  " .. ns.Watch.listText(status))
  end
end

-- The link of the item /kz watch names, Watch.parseCommand's; or nil and a
-- reason, as while the client has not loaded it.
local function linkOf(item)
  local found, reason = item, nil
  if item.name then
    found, reason = ns.itemNamed(item.name)
  end
  if not found then
    return nil, reason
  end
  local link = found.link or select(2, ns.itemInfo(found.itemID))
  if not link then
    return nil, ("The game has not sent item %d yet. Try again in a moment; if nothing changes, no item has that ID.")
      :format(found.itemID)
  end
  return link
end

-- The watched item /kz unwatch names, its item ID and link; or nil and a
-- reason.
local function watchedItem(item)
  if item.itemID then
    local status = ns.tracker:watchStatus(item.itemID)
    return item.itemID, item.link or status and status.link or ("Item %d"):format(item.itemID)
  end
  local rows, wanted = {}, ns.Letters.lower(item.name)
  for _, status in ipairs(ns.tracker:watchedItems()) do
    if ns.Letters.lower(status.name):find(wanted, 1, true) then
      table.insert(rows, status)
    end
  end
  if #rows == 0 then
    return nil, ("No watched item is called %s. /kz watch lists them."):format(item.name)
  end
  local status, reason = ns.ItemIndex.meant(rows, item.name)
  if not status then
    return nil, reason
  end
  return status.itemID, status.link
end

ns.addCommand("watch", "count the kills since an item last dropped: give its name, ID or link, then 1/400 if you"
  .. " know its rate; alone, list them",
  function(rest)
    if rest == "" then
      printWatched()
      return
    end
    local item, rate = ns.Watch.parseCommand(rest)
    if not item then
      ns.print(rate)
      return
    end
    local link, reason = linkOf(item)
    if not link then
      ns.print(reason)
      return
    end
    watch(link, rate)
  end)

ns.addCommand("unwatch", "stop watching an item, by name, ID or link", function(rest)
  local item, reason = ns.Watch.parseCommand(rest:match("^%s*(|c[^|]*|H.-|h|r)") or rest)
  if not item then
    ns.print(reason)
    return
  end
  local itemID, link = watchedItem(item)
  if not itemID then
    ns.print(link)
    return
  end
  unwatch(itemID, link)
end)

-- A watched item dropped (tracker:chatLine's report, through UI/Alerts.lua's
-- ns.dropLooted): the chat line, and its new source.
hooksecurefunc(ns, "dropLooted", function(drop)
  local report = drop.watch
  if not report then
    return
  end
  ns.print(ns.Watch.dropText(report))
  local source = report.newSource
  if source and source.kind == "mob" then
    ns.print(("Now counting kills of %s for it."):format(ns.mobName(source.id)))
  elseif source then
    ns.print(("Now counting kills of %s for it."):format(source.name or "that boss"))
  end
end)

-- The drill-down's Dry column: the kills since a watched item last
-- dropped, blank for an item not watched.
ns.addDropDetailColumn({
  id = "dry", kinds = { mob = true }, heading = "Dry", width = 40, justify = "RIGHT",
  text = function(row)
    local kills = ns.tracker:dryKills(row.itemID)
    return kills and tostring(kills) or ""
  end,
  sortValue = function(row) return ns.tracker:dryKills(row.itemID) or -1 end,
})

-- Adds Watch to an item's right-click menu, counting the kills of the mob
-- with this NPC ID, or, when nil, of the mobs its drop tables name; or
-- Unwatch, when it is watched. link may be nil, and then an item not
-- watched can't be.
function ns.addWatchButton(rootDescription, itemID, link, npcID)
  if ns.tracker:isWatched(itemID) then
    local label = hasStreaks(itemID) and "Unwatch (forgets its streaks)" or "Unwatch"
    rootDescription:CreateButton(label, function()
      unwatch(itemID, link or (ns.tracker:watchStatus(itemID) or {}).link or "that item")
    end)
  elseif link then
    rootDescription:CreateButton("Watch", function()
      watch(link, nil, npcID)
    end)
  end
end

-- A drop row's right-click menu in a drill-down (UI/Sections/Items.lua). For
-- a mob, whose `entry` has its npcID, Watch counts that mob's kills.
function ns.openDropRowMenu(row, element, entry)
  ns.openItemMenu(row, element.itemID, element.link, { npcID = entry.npcID })
end

-- Item tooltips are drawn several times a second while hovered: a watched
-- item's line is kept for a moment.
local CACHE_SECONDS = 1
local cached -- { itemID, at, line }

-- The tooltip line of the item with this item ID, nil when it is not
-- watched.
function ns.watchTooltipLine(itemID)
  if not ns.tracker or not ns.tracker:isWatched(itemID) then
    return nil
  end
  local now = GetTime()
  if not cached or cached.itemID ~= itemID or now - cached.at > CACHE_SECONDS then
    cached = { itemID = itemID, at = now, line = ns.Watch.tooltipText(ns.tracker:watchStatus(itemID)) }
  end
  return cached.line
end

-- The frame's Watched row: the first watched item, "" when none is.
function ns.watchedFrameText()
  if not ns.tracker or not ns.tracker:hasWatched() then
    return ""
  end
  return ns.Watch.frameText(ns.tracker:firstWatchStatus(), FRAME_NAME_SIZE)
end
