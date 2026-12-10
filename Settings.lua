-- In-game layer: the Kezan panel in the game's Settings (Options >
-- AddOns). It chooses the price source and TradeSkillMaster's price
-- string, and shows or hides the frame and the minimap button. All are
-- proxy settings: the tracker, TsmPrices.lua, Frame.lua and
-- MinimapButton.lua keep the values, so the panel never holds a copy that
-- could disagree with /kz tsm, show and hide.

local addonName, ns = ...

local PRICE_SOURCE_VARIABLE = "KEZAN_PRICE_SOURCE"
local TSM_PRICE_STRING_VARIABLE = "KEZAN_TSM_PRICE_STRING"
local FRAME_SHOWN_VARIABLE = "KEZAN_FRAME_SHOWN"
local MINIMAP_BUTTON_SHOWN_VARIABLE = "KEZAN_MINIMAP_BUTTON_SHOWN"

-- The price source dropdown: None and every price addon loaded now, by
-- the labels they registered with (Kezan.lua, ns.registerPriceSource).
-- With none loaded, the one option is None, labelled with the tracker's
-- reason, which the tooltip repeats. A source whose terms ask for credit
-- shows it in the tooltip. Returns the dropdown's initializer.
local function addPriceSource(category)
  local function getValue()
    return (ns.tracker:priceSource())
  end

  local function setValue(name)
    ns.tracker:setPriceSource(name)
  end

  -- The default is what the tracker picks with no choice made: the first
  -- loaded source in order of preference.
  local loaded = ns.tracker:loadedPriceSources()
  local default = loaded[1] or "none"
  local setting = Settings.RegisterProxySetting(category, PRICE_SOURCE_VARIABLE,
    Settings.VarType.String, "Price source", default, getValue, setValue)

  local function options()
    local container = Settings.CreateControlTextContainer()
    local _, reason = ns.tracker:priceSource()
    if reason then
      container:Add("none", ("None. %s"):format(reason))
    else
      for _, id in ipairs(ns.tracker:loadedPriceSources()) do
        container:Add(id, ns.priceSourceLabel(id))
      end
      container:Add("none", "None")
    end
    return container:GetData()
  end

  local function tooltip()
    local text = "Where tradable items take their AH value from. With None,"
      .. " every item takes its vendor value."
    local current, reason = ns.tracker:priceSource()
    if reason then
      text = text .. "\n\n" .. reason
    end
    local credit = ns.priceSourceCredit(current)
    if credit then
      text = text .. "\n\n" .. credit
    end
    return text
  end

  return Settings.CreateDropdown(category, setting, options, tooltip)
end

-- TradeSkillMaster's price string, under the price source and greyed out
-- while another source is chosen; offered only while TSM is loaded, by
-- its API or its folder name, should TSM make its API after Kezan loads.
-- Its options are the presets and, when /kz tsm set another string, that
-- one. /kz tsm goes through ns.setTsmPriceString; the hook tells the
-- dropdown.
local function addTsmPriceString(category, priceSourceInitializer)
  if not ns.tsmPrices.isLoaded() and not C_AddOns.IsAddOnLoaded("TradeSkillMaster") then
    return
  end
  local setting = Settings.RegisterProxySetting(category, TSM_PRICE_STRING_VARIABLE,
    Settings.VarType.String, "TSM price string", ns.tsmPriceStringPresets[1],
    ns.tsmPriceString, ns.setTsmPriceString)

  local function options()
    local container = Settings.CreateControlTextContainer()
    local current = ns.tsmPriceString()
    local isPreset = false
    for _, priceString in ipairs(ns.tsmPriceStringPresets) do
      container:Add(priceString, priceString)
      isPreset = isPreset or priceString == current
    end
    if not isPreset then
      container:Add(current, current)
    end
    return container:GetData()
  end

  local initializer = Settings.CreateDropdown(category, setting, options,
    "The TradeSkillMaster price string items are valued by. /kz tsm sets any other.")
  initializer:SetParentInitializer(priceSourceInitializer, function()
    return (ns.tracker:priceSource()) == "tsm"
  end)
  hooksecurefunc(ns, "setTsmPriceString", function()
    setting:NotifyUpdate()
  end)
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
  local priceSourceInitializer = addPriceSource(category)
  addTsmPriceString(category, priceSourceInitializer)
  addFrameShown(category)
  addMinimapButtonShown(category)
  Settings.RegisterAddOnCategory(category)
end)
