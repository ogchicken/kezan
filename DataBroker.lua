-- In-game layer: the LibDataBroker feed. When another addon has loaded
-- LibDataBroker-1.1, Kezan publishes a data source named "Kezan" that
-- broker displays, such as a panel of datatexts, can show: its text is the
-- running session's gold per hour, "Paused" or "No session", and its
-- clicks and tooltip are the minimap button's (MinimapButton.lua).
--
-- Kezan never ships LibDataBroker or LibStub (ADR 0005): it looks the
-- library up only when a LibStub global exists, and does nothing when
-- either is missing. It looks at PLAYER_LOGIN, after every addon has
-- loaded, so that a broker display that loads after Kezan has registered
-- the library by then.

local _, ns = ...

-- How often the feed's text is refreshed. The tracker re-values the
-- session's items on each refresh, and has nothing to do without one.
local UPDATE_SECONDS = 5

local COPPER_PER_SILVER = 100

-- Gold per hour as the feed shows it, "12g 30s/h": without copper from a
-- silver up, and shortened further from 100 gold (ns.shortMoneyText), since
-- copper would change the width of a panel every few seconds.
local function gphText(gph)
  if gph >= COPPER_PER_SILVER then
    gph = gph - gph % COPPER_PER_SILVER
  end
  return ns.shortMoneyText(gph) .. "/h"
end

local function feedText()
  local tracker = ns.tracker
  tracker:refresh()
  local figures = tracker:frameFigures()
  if figures.state == "running" then
    return gphText(figures.gph)
  elseif figures.state == "paused" then
    return "Paused"
  end
  return "No session"
end

local function publish(broker)
  local feed = broker:NewDataObject("Kezan", {
    type = "data source",
    label = "Kezan",
    icon = ns.kezanIcon,
    text = feedText(),
    OnClick = function(_, mouseButton)
      ns.onKezanClick(mouseButton)
    end,
    -- The display owns the tooltip and shows it once this has filled it.
    OnTooltipShow = ns.fillKezanTooltip,
  })
  if not feed then
    -- Another data object already has the name.
    return
  end

  -- A frame of its own for the refresh: OnUpdate runs while a frame is
  -- shown, and this one is never hidden. Setting the text to what it was
  -- already tells no display.
  local ticker = CreateFrame("Frame")
  local sinceUpdate = 0
  ticker:SetScript("OnUpdate", function(_, elapsed)
    sinceUpdate = sinceUpdate + elapsed
    if sinceUpdate >= UPDATE_SECONDS then
      sinceUpdate = 0
      feed.text = feedText()
    end
  end)
end

ns.on("PLAYER_LOGIN", function()
  local broker = LibStub and LibStub("LibDataBroker-1.1", true)
  if broker and broker.NewDataObject then
    publish(broker)
  end
end)
