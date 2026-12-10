-- In-game layer: the Kezan panel in the game's Settings (Options >
-- AddOns). It chooses the price source, the AH cut and what stale prices
-- do, and shows or hides the frame and the minimap button. All are proxy settings: the tracker, Frame.lua and
-- MinimapButton.lua keep the values, so the panel never holds a copy that
-- could disagree with /kz show and hide.

local addonName, ns = ...

local PRICE_SOURCE_VARIABLE = "KEZAN_PRICE_SOURCE"
local AH_CUT_VARIABLE = "KEZAN_AH_CUT"
local STALE_PRICES_VARIABLE = "KEZAN_STALE_PRICES"
local FRAME_SHOWN_VARIABLE = "KEZAN_FRAME_SHOWN"
local MINIMAP_BUTTON_SHOWN_VARIABLE = "KEZAN_MINIMAP_BUTTON_SHOWN"

-- The price source dropdown: None and every price addon loaded now, by
-- the labels they registered with (Kezan.lua, ns.registerPriceSource).
-- With none loaded, the one option is None, labelled with the tracker's
-- reason, which the tooltip repeats. A source whose terms ask for credit
-- shows it in the tooltip.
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
    local source = ns.priceSources[current]
    if source and source.credit then
      text = text .. "\n\n" .. source.credit
    end
    return text
  end

  Settings.CreateDropdown(category, setting, options, tooltip)
end

-- A dropdown over a value the tracker keeps. dropdown: { variable,
-- varType, name, default, get(), set(value), tooltip, and choices, each
-- { value, label }, in order }. The tracker re-values the running session
-- when the value changes.
local function addTrackerDropdown(category, dropdown)
  local setting = Settings.RegisterProxySetting(category, dropdown.variable, dropdown.varType,
    dropdown.name, dropdown.default, dropdown.get, dropdown.set)
  local function options()
    local container = Settings.CreateControlTextContainer()
    for _, choice in ipairs(dropdown.choices) do
      container:Add(choice[1], choice[2])
    end
    return container:GetData()
  end
  Settings.CreateDropdown(category, setting, options, dropdown.tooltip)
end

-- The AH cut dropdown: tracker:ahCut, a whole percent.
local function addAhCut(category)
  addTrackerDropdown(category, {
    variable = AH_CUT_VARIABLE,
    varType = Settings.VarType.Number,
    name = "Auction house cut",
    default = 0,
    get = function()
      return ns.tracker:ahCut()
    end,
    set = function(percent)
      ns.tracker:setAhCut(percent)
    end,
    choices = { { 0, "None" }, { 5, "Faction auction house (5%)" }, { 15, "Blackwater (15%)" } },
    tooltip = "AH values are taken net of the share of a sale the auction house keeps."
      .. " Vendor values and fixed prices are not. Stopped sessions keep their values.",
  })
end

-- The stale prices dropdown: tracker:stalePrices.
local function addStalePrices(category)
  addTrackerDropdown(category, {
    variable = STALE_PRICES_VARIABLE,
    varType = Settings.VarType.String,
    name = "Stale prices",
    default = "use",
    get = function()
      return ns.tracker:stalePrices()
    end,
    set = function(policy)
      ns.tracker:setStalePrices(policy)
    end,
    choices = { { "use", "Use them" }, { "vendor", "Use the vendor value" } },
    tooltip = "An AH value last seen more than 3 days ago, or of unknown age, is stale."
      .. " Either use it, or value the item at its vendor value when it has one."
      .. " Stopped sessions keep their values.",
  })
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
  addAhCut(category)
  addStalePrices(category)
  addFrameShown(category)
  addMinimapButtonShown(category)
  Settings.RegisterAddOnCategory(category)
end)
