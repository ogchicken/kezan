-- In-game layer: the way back through the main window. A row that leads to
-- a view in another section, as a zone's mob to its drop table or a drop to
-- its item page, is followed with ns.followLink, which remembers the view
-- it was on; Back there returns to it, and Back again to the one before,
-- however many sections the player went through. Clicking a section in
-- the sidebar forgets the way: Back then goes to that section's own list.
--
-- For other modules:
--   ns.followLink(open) remembers the view on screen, then calls open(),
--     which shows another.
--   ns.goBack() returns to the view the last link was followed from. False
--     when there is none: the caller then shows its own list.
--   ns.clearTrail() forgets the way, as when a section is picked in the
--     sidebar, a view goes back to its list or a row of a list is opened.
--     It has no effect on the way when open() or a return calls it.
--   ns.addTrailPlace(id, place) says how to return to section `id` when
--     links can change what it shows: place() returns a function that puts
--     back the view it shows now. A section without one is opened as it
--     was left.

local _, ns = ...

-- The longest way kept; the oldest view of a longer one is forgotten.
local MAX_STEPS = 30

local places = {} -- place functions by section id
local trail = {} -- the views to return to, the last one followed from last

function ns.addTrailPlace(id, place)
  places[id] = place
end

function ns.clearTrail()
  trail = {}
end

function ns.followLink(open)
  local id = ns.mainWindowSection()
  local steps = trail
  if id then
    table.insert(steps, places[id] and places[id]() or function()
      ns.openMainWindow(id)
    end)
    if #steps > MAX_STEPS then
      table.remove(steps, 1)
    end
  end
  open()
  trail = steps
end

function ns.goBack()
  local steps = trail
  local restore = table.remove(steps)
  if not restore then
    return false
  end
  restore()
  trail = steps
  return true
end
