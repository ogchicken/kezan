-- In-game layer: the Kezan panel in the game's Settings (Options >
-- AddOns). It chooses the price source and shows or hides the frame and
-- the minimap button. All are proxy settings: the tracker, Frame.lua and
-- MinimapButton.lua keep the values, so the panel never holds a copy that
-- could disagree with /kz show and hide.

local addonName, ns = ...

local PRICE_SOURCE_VARIABLE = "KEZAN_PRICE_SOURCE"
local FRAME_SHOWN_VARIABLE = "KEZAN_FRAME_SHOWN"
local MINIMAP_BUTTON_SHOWN_VARIABLE = "KEZAN_MINIMAP_BUTTON_SHOWN"

local PRICE_SOURCE_LABELS = {
  auctionator = "Auctionator",
  none = "None",
}

-- The price source dropdown. Auctionator is offered only while it is
-- loaded; otherwise the one option is None, labelled with the tracker's
-- reason, which the tooltip repeats.
local function addPriceSource(category)
  local function getValue()
    return (ns.tracker:priceSource())
  end

  local function setValue(name)
    ns.tracker:setPriceSource(name)
  end

  -- The default is what the tracker picks with no choice made: Auctionator
  -- whenever it is loaded.
  local default = ns.auctionatorPrices.isLoaded() and "auctionator" or "none"
  local setting = Settings.RegisterProxySetting(category, PRICE_SOURCE_VARIABLE,
    Settings.VarType.String, "Price source", default, getValue, setValue)

  local function options()
    local container = Settings.CreateControlTextContainer()
    local _, reason = ns.tracker:priceSource()
    if reason then
      container:Add("none", ("%s. %s"):format(PRICE_SOURCE_LABELS.none, reason))
    else
      container:Add("auctionator", PRICE_SOURCE_LABELS.auctionator)
      container:Add("none", PRICE_SOURCE_LABELS.none)
    end
    return container:GetData()
  end

  local function tooltip()
    local text = "Where tradable items take their AH value from. With None,"
      .. " every item takes its vendor value."
    local _, reason = ns.tracker:priceSource()
    if reason then
      text = text .. "\n\n" .. reason
    end
    return text
  end

  Settings.CreateDropdown(category, setting, options, tooltip)
end

-- The frame checkbox. /kz show and /kz hide also go through
-- ns.setFrameShown; the hook tells the checkbox to read the value again.
local function addFrameShown(category)
  local setting = Settings.RegisterProxySetting(category, FRAME_SHOWN_VARIABLE,
    Settings.VarType.Boolean, "Show the frame", Settings.Default.True,
    ns.isFrameShown, ns.setFrameShown)
  Settings.CreateCheckbox(category, setting,
    "The small frame with the session's figures and its buttons. /kz show and /kz hide do the same.")
  hooksecurefunc(ns, "setFrameShown", function()
    setting:NotifyUpdate()
  end)
end

-- The minimap button checkbox. Its value is KezanDB.minimapButton.shown,
-- kept by MinimapButton.lua; showing the button again never moves it.
local function addMinimapButtonShown(category)
  local setting = Settings.RegisterProxySetting(category, MINIMAP_BUTTON_SHOWN_VARIABLE,
    Settings.VarType.Boolean, "Show minimap button", Settings.Default.True,
    ns.isMinimapButtonShown, ns.setMinimapButtonShown)
  Settings.CreateCheckbox(category, setting,
    "The Kezan button on the minimap's edge. Kezan stays in the addon compartment either way.")
end

local category -- registered at ADDON_LOADED

-- Opens Kezan's category in the game's Settings, for the main window's
-- Settings button. Call it after ADDON_LOADED.
function ns.openSettings()
  Settings.OpenToCategory(category:GetID())
end

-- After Kezan.lua, Frame.lua and MinimapButton.lua have handled
-- ADDON_LOADED: this file loads after them, so its handler runs after
-- theirs, once the tracker, the frame and the minimap button exist.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  category = Settings.RegisterVerticalLayoutCategory("Kezan")
  addPriceSource(category)
  addFrameShown(category)
  addMinimapButtonShown(category)
  Settings.RegisterAddOnCategory(category)
end)
