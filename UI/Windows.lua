-- In-game layer: what Kezan's windows share beside their looks
-- (UI/Widgets.lua): the dragging of the frame and the main window, and the
-- placing of a small frame beside one of the game's windows.
--
-- For other modules, beside what each function below says:
--   ns.readFrame(frame, method) asks a frame that isn't Kezan's for its
--     place, size, scale, alpha or whether it shows. Every such read goes
--     through it: the client may keep any of them secret.

local _, ns = ...

-- Lets the player drag a window with the left button. `onMoved`, when given,
-- runs after each drag. `isLocked`, when given, is asked at the start of each
-- drag: while it returns true the window stays put.
function ns.makeMovable(window, onMoved, isLocked)
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", function()
    if not (isLocked and isLocked()) then
      window:StartMoving()
    end
  end)
  window:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    if onMoved then
      onMoved()
    end
  end)
end

-- What a frame answers to `method`, one of its getters that takes nothing,
-- such as "GetEffectiveScale" or "GetCenter": its first two results, or nil
-- when either is secret.
function ns.readFrame(frame, method)
  local first, second = frame[method](frame)
  if ns.isSecret(first) or ns.isSecret(second) then
    return nil
  end
  return first, second
end

local readFrame = ns.readFrame

-- The sides a frame can sit on beside another: its point, the other's
-- point, and the way the gap goes.
local SIDES = {
  right = { "TOPLEFT", "TOPRIGHT", 1, 0 },
  left = { "TOPRIGHT", "TOPLEFT", -1, 0 },
  above = { "BOTTOMLEFT", "TOPLEFT", 0, 1 },
  below = { "TOPLEFT", "BOTTOMLEFT", 0, -1 },
}

-- The edges of a frame in the screen's pixels, left, right, bottom and top,
-- then the screen's width and height; nil when it is hidden, see-through,
-- tiny or off the screen, as another addon leaves a window of the game's
-- that it replaces, and when any of it can't be read.
local function shownEdges(frame)
  if type(frame) ~= "table" or not readFrame(frame, "IsVisible") then
    return nil
  end
  local alpha, scale = readFrame(frame, "GetEffectiveAlpha"), readFrame(frame, "GetEffectiveScale")
  local left, right = readFrame(frame, "GetLeft"), readFrame(frame, "GetRight")
  local bottom, top = readFrame(frame, "GetBottom"), readFrame(frame, "GetTop")
  local screenScale = readFrame(UIParent, "GetEffectiveScale")
  local width, height = readFrame(UIParent, "GetWidth"), readFrame(UIParent, "GetHeight")
  if not (alpha and scale and left and right and bottom and top and screenScale and width and height)
    or alpha < 0.1 then
    return nil
  end
  left, right, bottom, top = left * scale, right * scale, bottom * scale, top * scale
  width, height = width * screenScale, height * screenScale
  if right - left < 50 or top - bottom < 50 or right <= 0 or left >= width or top <= 0 or bottom >= height then
    return nil
  end
  return left, right, bottom, top, width, height
end

-- Puts one of Kezan's frames beside a window of the game's, on the first of
-- `sides` ("right", "left", "above" or "below") with room for it, `gap`
-- pixels away; when there is none, or that window isn't to be seen or its
-- place can't be read, `fallback`'s x and y from the top of the screen. The
-- game's window is only read and anchored to, never changed.
function ns.placeBeside(frame, window, sides, gap, fallback)
  local left, right, bottom, top, screenWidth, screenHeight = shownEdges(window)
  frame:ClearAllPoints()
  -- Kezan's own frame takes its scale from the screen's.
  local scale = left and readFrame(frame, "GetEffectiveScale")
  if scale then
    local width, height = (frame:GetWidth() + gap) * scale, (frame:GetHeight() + gap) * scale
    local hasRoom = {
      right = right + width <= screenWidth,
      left = left - width >= 0,
      above = top + height <= screenHeight,
      below = bottom - height >= 0,
    }
    for _, name in ipairs(sides) do
      if hasRoom[name] then
        local side = SIDES[name]
        frame:SetPoint(side[1], window, side[2], side[3] * gap, side[4] * gap)
        return
      end
    end
  end
  frame:SetPoint("TOP", UIParent, "TOP", fallback.x, fallback.y)
end
