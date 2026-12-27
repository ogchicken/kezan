-- Session core (ADR 0003): patch markers, the hotfixes that changed what
-- farms give, so that figures from before one can be told from figures
-- since. Internal to the session core; the tracker calls it, and the
-- sections read its list for their "Since 17 Dec" filter.
--
-- A session is on the side of a marker its start is on: one that ran
-- across it counts as before. Nothing is saved: the sides are worked out
-- from the start times the history keeps.
--
-- To add the next marker, add a line at the end of PatchMarkers.LIST. The
-- filter offers the latest one; a drop table says when its figures mix
-- the two sides of any of them.

local _, ns = ...

local PatchMarkers = {}

-- Oldest first. Each is { at, label, mobs, nodes }: at the first second,
-- since the epoch, that counts as after it; label the day as the player
-- reads it; mobs and nodes what it changed for mobs and for gathering
-- nodes, nil when nothing.
PatchMarkers.LIST = {
  -- The hour of the 17 December 2026 hotfix isn't known, so its sessions
  -- count as after it from the start of the next day, UTC.
  {
    at = 1797552000, label = "17 Dec",
    mobs = "mana potions drop from mobs twice as often",
    nodes = "ordinary herbs give twice as many per node",
  },
}

-- The marker the filter offers: the latest.
function PatchMarkers.latest()
  return PatchMarkers.LIST[#PatchMarkers.LIST]
end

-- The filter's choice as read: "Since 17 Dec".
function PatchMarkers.sinceText(marker)
  return "Since " .. marker.label
end

-- Whether a session started at `since` or later; any one when `since` is
-- nil. One with no start time counts as before.
function PatchMarkers.isSince(session, since)
  return since == nil or (session.startedAt ~= nil and session.startedAt >= since)
end

-- The sessions of a list, stored or as Kills.withCurrent gives them, that
-- started at `since` or later (PatchMarkers.isSince).
function PatchMarkers.sessionsSince(sessions, since)
  if since == nil then
    return sessions
  end
  local list = {}
  for _, session in ipairs(sessions) do
    if PatchMarkers.isSince(session, since) then
      table.insert(list, session)
    end
  end
  return list
end

-- How a drop table's count splits at a marker, for the kills of one mob
-- (field "mobs", countField "kills") or the nodes of one kind opened
-- ("objects", "count") over `sessions`, of `character` or of every one
-- when it is nil: { marker, field, before, after }, for the latest marker
-- with some on both sides. Nil when every one is on one side of each.
function PatchMarkers.sides(sessions, field, countField, id, character)
  for index = #PatchMarkers.LIST, 1, -1 do
    local marker = PatchMarkers.LIST[index]
    local before, after = 0, 0
    for _, session in ipairs(sessions) do
      local tally = session[field] and session[field][id]
      if tally and (character == nil or session.character == character) then
        if session.startedAt and session.startedAt >= marker.at then
          after = after + tally[countField]
        else
          before = before + tally[countField]
        end
      end
    end
    if before > 0 and after > 0 then
      return { marker = marker, field = field, before = before, after = after }
    end
  end
  return nil
end

-- The drop table's line on a split (PatchMarkers.sides): "Mixes both
-- sides of the 17 Dec hotfix: 312 kills before, 588 since".
function PatchMarkers.sidesText(sides)
  local noun = sides.field == "mobs" and "kill" or "node"
  return ("Mixes both sides of the %s hotfix: %d %s before, %d since"):format(sides.marker.label, sides.before,
    sides.before == 1 and noun or noun .. "s", sides.after)
end

ns.PatchMarkers = PatchMarkers
