-- In-game layer: the Kezan panel in the game's Settings (Options >
-- AddOns): at its top the design and the main window's scale, then six
-- sections under headers:
-- - Item values: the price source, TradeSkillMaster's price string, the
--   AH cut, what stale prices do, how uncommon and rare gear is valued,
--   whether slow sellers take their vendor value and the price
--   consumables used are valued at;
-- - GPH frame: whether the frame is shown, and under it its layout, its
--   scale, its optional rows and its lock, greyed while the frame is hidden;
--   and a button that resets both windows' positions and scales;
-- - Sessions: AFK auto-pause, raid night auto-start, a session of its own
--   for each dungeon, the reminder that loot isn't counted and following
--   what becomes of the loot;
-- - Alerts: the valuable-drop alert and its threshold, and the line at
--   login on what waits in the mail;
-- - Bags: the warning before vendoring and its least gain, the full-bags
--   line, and the free slots and bags' worth figures;
-- - Display: values and advice in item tooltips, value per kill in mob
--   tooltips and the minimap button.
-- All are proxy settings: the tracker, Integrations/TsmPrices.lua,
-- UI/Design.lua, UI/MainWindow.lua, UI/Tooltip.lua, Game/Bags.lua,
-- UI/MerchantWarning.lua, UI/FullBags.lua, UI/Sections/Mobs.lua, UI/Frame.lua,
-- Game/AfkPause.lua, Game/Outcomes.lua, Game/Reminders.lua, UI/Raid.lua,
-- UI/SetAside.lua, UI/Uncounted.lua and UI/MinimapButton.lua keep the values,
-- so the panel never holds a copy that could disagree with /kz design, tsm,
-- cut, show, hide, alert and reset.

local addonName, ns = ...

local DESIGN_VARIABLE = "KEZAN_DESIGN"
local PRICE_SOURCE_VARIABLE = "KEZAN_PRICE_SOURCE"
local TSM_PRICE_STRING_VARIABLE = "KEZAN_TSM_PRICE_STRING"
local AH_CUT_VARIABLE = "KEZAN_AH_CUT"
local STALE_PRICES_VARIABLE = "KEZAN_STALE_PRICES"
local GEAR_VALUE_VARIABLE = "KEZAN_GEAR_VALUE"
local SLOW_SELLERS_VARIABLE = "KEZAN_SLOW_SELLERS"
local SLOW_SELLER_THRESHOLD_VARIABLE = "KEZAN_SLOW_SELLER_THRESHOLD"
local CONSUMABLE_VALUE_VARIABLE = "KEZAN_CONSUMABLE_VALUE"
local RAID_AUTO_START_VARIABLE = "KEZAN_RAID_AUTO_START"
local DUNGEON_ASIDE_VARIABLE = "KEZAN_DUNGEON_ASIDE"
local UNCOUNTED_REMINDER_VARIABLE = "KEZAN_UNCOUNTED_REMINDER"
local TOOLTIP_VALUES_SHOWN_VARIABLE = "KEZAN_TOOLTIP_VALUES_SHOWN"
local MOB_TOOLTIPS_SHOWN_VARIABLE = "KEZAN_MOB_TOOLTIPS_SHOWN"
local FRAME_SHOWN_VARIABLE = "KEZAN_FRAME_SHOWN"
local FRAME_SCALE_VARIABLE = "KEZAN_FRAME_SCALE"
local WINDOW_SCALE_VARIABLE = "KEZAN_WINDOW_SCALE"
local FRAME_PARTS_VARIABLE = "KEZAN_FRAME_PARTS"
local FRAME_SPENDING_VARIABLE = "KEZAN_FRAME_SPENDING"
local FRAME_WITHOUT_TOP_VARIABLE = "KEZAN_FRAME_WITHOUT_TOP"
local FRAME_LOCKED_VARIABLE = "KEZAN_FRAME_LOCKED"
local FRAME_LAYOUT_VARIABLE = "KEZAN_FRAME_LAYOUT"
local FRAME_RECENT_VARIABLE = "KEZAN_FRAME_RECENT"
local FRAME_EXPERIENCE_VARIABLE = "KEZAN_FRAME_EXPERIENCE"
local FRAME_REALS_VARIABLE = "KEZAN_FRAME_REALS"
local FRAME_WATCHED_VARIABLE = "KEZAN_FRAME_WATCHED"
local FRAME_DUNGEON_HOUR_VARIABLE = "KEZAN_FRAME_DUNGEON_HOUR"
local VALUABLE_DROPS_VARIABLE = "KEZAN_VALUABLE_DROPS"
local VALUABLE_DROP_THRESHOLD_VARIABLE = "KEZAN_VALUABLE_DROP_THRESHOLD"
local LOGIN_REMINDER_VARIABLE = "KEZAN_LOGIN_REMINDER"
local TOOLTIP_ADVICE_VARIABLE = "KEZAN_TOOLTIP_ADVICE"
local MERCHANT_WARNING_VARIABLE = "KEZAN_MERCHANT_WARNING"
local MERCHANT_WARNING_GAIN_VARIABLE = "KEZAN_MERCHANT_WARNING_GAIN"
local FULL_BAGS_VARIABLE = "KEZAN_FULL_BAGS"
local BAG_FIGURES_VARIABLE = "KEZAN_BAG_FIGURES"
local FOLLOW_LOOT_VARIABLE = "KEZAN_FOLLOW_LOOT"
local AFK_PAUSE_VARIABLE = "KEZAN_AFK_PAUSE"
local MINIMAP_BUTTON_SHOWN_VARIABLE = "KEZAN_MINIMAP_BUTTON_SHOWN"

-- The price source dropdown: Automatic, every price addon loaded now, by
-- the labels they registered with (Kezan.lua, ns.registerPriceSource),
-- and None. With none loaded, the options are Automatic and None, None
-- labelled with the tracker's reason, which the tooltip repeats. A source
-- whose terms ask for credit shows it in the tooltip. Returns the
-- dropdown's initializer.
--
-- Automatic, the default, is no saved choice: the tracker then takes the
-- first loaded source each time it asks, so a price addon installed later
-- is picked up. Any other option is kept as the player's choice.
local AUTOMATIC = "auto"

local function addPriceSource(category)
  local function getValue()
    if ns.tracker:priceSourceChoice() == nil then
      return AUTOMATIC
    end
    return (ns.tracker:priceSource())
  end

  local function setValue(name)
    if name == AUTOMATIC then
      name = nil
    end
    ns.tracker:setPriceSource(name)
  end
  local setting = Settings.RegisterProxySetting(category, PRICE_SOURCE_VARIABLE,
    Settings.VarType.String, "Price source", AUTOMATIC, getValue, setValue)

  local function options()
    local container = Settings.CreateControlTextContainer()
    local _, reason = ns.tracker:priceSource()
    local loaded = ns.tracker:loadedPriceSources()
    -- Automatic names what it would pick, not the player's choice.
    local automatic = "Automatic"
    if loaded[1] then
      automatic = ("Automatic (%s)"):format(ns.priceSourceLabel(loaded[1]))
    end
    container:Add(AUTOMATIC, automatic)
    if reason then
      container:Add("none", ("None. %s"):format(reason))
    else
      for _, id in ipairs(loaded) do
        container:Add(id, ns.priceSourceLabel(id))
      end
      container:Add("none", "None")
    end
    return container:GetData()
  end

  local function tooltip()
    local text = "Where tradable items take their AH value from. Automatic takes the"
      .. " first price addon loaded, and picks up one installed later. With None,"
      .. " every item takes its vendor value."
    local current, reason = ns.tracker:priceSource()
    if reason then
      text = ("%s\n\n%s Kezan reads %s."):format(text, reason, ns.priceAddonNames())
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

-- A dropdown over a value the tracker keeps. dropdown: { variable,
-- varType, name, default, get(), set(value), tooltip, and choices, each
-- { value, label }, in order }, and optionally label(value), for a value
-- set some other way that is none of the choices, which is then one more.
-- The tracker re-values the running session when the value changes.
-- Returns the setting.
local function addTrackerDropdown(category, dropdown)
  local setting = Settings.RegisterProxySetting(category, dropdown.variable, dropdown.varType,
    dropdown.name, dropdown.default, dropdown.get, dropdown.set)
  local function options()
    local container = Settings.CreateControlTextContainer()
    local current, isChoice = dropdown.get(), false
    for _, choice in ipairs(dropdown.choices) do
      container:Add(choice[1], choice[2])
      isChoice = isChoice or choice[1] == current
    end
    if not isChoice and dropdown.label then
      container:Add(current, dropdown.label(current))
    end
    return container:GetData()
  end
  Settings.CreateDropdown(category, setting, options, dropdown.tooltip)
  return setting
end

-- The AH cut dropdown: tracker:ahCut, a whole percent. /kz cut also goes
-- through ns.setAhCut (UI/AhCut.lua); the hook tells the dropdown.
local function addAhCut(category)
  local setting = addTrackerDropdown(category, {
    variable = AH_CUT_VARIABLE,
    varType = Settings.VarType.Number,
    name = "Auction house cut",
    default = ns.Valuation.DEFAULT_PLAN_CUT,
    get = function()
      return ns.tracker:ahCut()
    end,
    set = function(percent)
      ns.setAhCut(percent)
    end,
    choices = { { 0, "None" }, { 5, "Faction auction house (5%)" }, { 15, "Blackwater (15%)" } },
    label = function(percent)
      return ("%d%%"):format(percent)
    end,
    tooltip = "AH values are taken net of the share of a sale the auction house keeps."
      .. " Vendor values and fixed prices are not. Stopped sessions keep their values. With None, unless you chose it,"
      .. " the advice on what to do with an item still counts 5%. /kz cut sets any cut, 0 included.",
  })
  hooksecurefunc(ns, "setAhCut", function()
    setting:NotifyUpdate()
  end)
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
    tooltip = ns.staleText
      .. " Either use it, or value the item at its vendor value when it has one."
      .. " Stopped sessions keep their values.",
  })
end

-- The gear value dropdown: tracker:gearValue.
local function addGearValue(category)
  addTrackerDropdown(category, {
    variable = GEAR_VALUE_VARIABLE,
    varType = Settings.VarType.String,
    name = "Value uncommon and rare gear at",
    default = "ah",
    get = function()
      return ns.tracker:gearValue()
    end,
    set = function(policy)
      ns.tracker:setGearValue(policy)
    end,
    choices = {
      { "ah", "AH value" }, { "disenchant", "Disenchant value" }, { "best", "The higher of the two" },
      { "vendor", "Vendor value" },
    },
    tooltip = "How tradable uncommon and rare armor and weapons are valued: as any other item, at their"
      .. " disenchant value (the materials disenchanting is expected to give, each at its own value),"
      .. " at the higher of the two, or at their vendor value. Soulbound gear and items with"
      .. " an item rule keep their usual value."
      .. " Stopped sessions keep their values.",
  })
end

-- The thresholds the slow-seller dropdown offers, whole percents; the
-- default is the session core's.
local SLOW_SELLER_THRESHOLDS = { 1, 2, 5, 10, 20 }

-- The slow-seller checkbox (tracker:slowSellers) and, under it and greyed
-- while it is off, its threshold. Sale rates come from TradeSkillMaster,
-- so both are offered only while TSM is loaded, as its price string is.
local function addSlowSellers(category)
  if not ns.tsmPrices.isLoaded() and not C_AddOns.IsAddOnLoaded("TradeSkillMaster") then
    return
  end
  local function isOn()
    return (ns.tracker:slowSellers())
  end
  local function threshold()
    return select(2, ns.tracker:slowSellers())
  end

  local onSetting = Settings.RegisterProxySetting(category, SLOW_SELLERS_VARIABLE,
    Settings.VarType.Boolean, "Value slow sellers at vendor value", Settings.Default.False,
    isOn, function(on)
      ns.tracker:setSlowSellers(on)
    end)
  local onInitializer = Settings.CreateCheckbox(category, onSetting,
    "A tradable item that rarely sells on the AH takes its vendor value, when it has one, and is marked"
      .. " slow seller. Sale rates come from TradeSkillMaster's region data; an item of unknown sale rate"
      .. " keeps its value, and item rules come first. Stopped sessions keep their values.")

  local thresholdSetting = Settings.RegisterProxySetting(category, SLOW_SELLER_THRESHOLD_VARIABLE,
    Settings.VarType.Number, "Slow below a sale rate of", ns.SaleRate.DEFAULT_THRESHOLD,
    threshold, function(percent)
      ns.tracker:setSlowSellers(isOn(), percent)
    end)
  local function options()
    local container = Settings.CreateControlTextContainer()
    for _, percent in ipairs(SLOW_SELLER_THRESHOLDS) do
      container:Add(percent, ("%d%%"):format(percent))
    end
    return container:GetData()
  end
  local thresholdInitializer = Settings.CreateDropdown(category, thresholdSetting, options,
    "The sale rate is the share of an item's auctions that sell."
      .. " An item selling less often than this is a slow seller.")
  thresholdInitializer:SetParentInitializer(onInitializer, isOn)
end

-- The dropdown of the price consumables used are valued at:
-- tracker:consumableValue.
local function addConsumableValue(category)
  addTrackerDropdown(category, {
    variable = CONSUMABLE_VALUE_VARIABLE,
    varType = Settings.VarType.String,
    name = "Value consumables used at",
    default = "buying",
    get = function()
      return ns.tracker:consumableValue()
    end,
    set = function(policy)
      ns.tracker:setConsumableValue(policy)
    end,
    choices = { { "buying", "Buying price (no AH cut)" }, { "selling", "Selling price (after AH cut)" } },
    tooltip = "What a potion, flask or arrow you use costs you. The buying price is what replacing it costs:"
      .. " its AH value, with no AH cut taken off, and slow sellers keep theirs. The selling price is the"
      .. " value any item you loot takes. Item rules come first either way, except a percent rule: it says what an"
      .. " item sells for, so it applies only at the selling price. Stopped sessions keep their values.",
  })
end

-- The item tooltip checkbox. Its value is KezanDB.tooltipValues, kept by
-- UI/Tooltip.lua. Under it, and greyed while it is off, the line of advice's
-- (KezanDB.tooltipAdvice).
local function addTooltipValuesShown(category)
  local setting = Settings.RegisterProxySetting(category, TOOLTIP_VALUES_SHOWN_VARIABLE,
    Settings.VarType.Boolean, "Show values in item tooltips", Settings.Default.True,
    ns.areTooltipValuesShown, ns.setTooltipValuesShown)
  local initializer = Settings.CreateCheckbox(category, setting,
    "Lines on item tooltips with the item's value as a session would give it now and how it was found, how"
      .. " fast it sells, your values at stop and how many this session looted. A watched item's dry streak"
      .. " shows either way.")

  local adviceSetting = Settings.RegisterProxySetting(category, TOOLTIP_ADVICE_VARIABLE,
    Settings.VarType.Boolean, "Say what to do with the item", Settings.Default.True,
    ns.isTooltipAdviceShown, ns.setTooltipAdviceShown)
  local adviceInitializer = Settings.CreateCheckbox(category, adviceSetting,
    "A line under the value with the best way to part with the item: a merchant, the auction house, and how"
      .. " often an auction has to sell for its deposit to pay, or disenchanting. Kezan only advises.")
  adviceInitializer:SetParentInitializer(initializer, ns.areTooltipValuesShown)
end

-- The least gains the merchant warning's dropdown offers, in copper; the
-- default is the session core's, 50 silver.
local MERCHANT_WARNING_GAINS = { 1000, 2500, 5000, 10000, 20000, 50000 }

-- The merchant warning's checkbox and, under it and greyed while it is off,
-- the least gain, both kept by UI/MerchantWarning.lua.
local function addMerchantWarning(category)
  local onSetting = Settings.RegisterProxySetting(category, MERCHANT_WARNING_VARIABLE,
    Settings.VarType.Boolean, "Warn at a merchant", Settings.Default.True,
    ns.isMerchantWarningOn, ns.setMerchantWarning)
  local onInitializer = Settings.CreateCheckbox(category, onSetting,
    "While a merchant is open, a small panel beside the window names what in your bags is worth clearly more"
      .. " at the auction house or disenchanted. Hidden when there is nothing to name. It stops no sale.")

  local gainSetting = Settings.RegisterProxySetting(category, MERCHANT_WARNING_GAIN_VARIABLE,
    Settings.VarType.Number, "Warn when a stack gains at least", ns.BagPlan.DEFAULT_MIN_GAIN,
    ns.merchantWarningGain, ns.setMerchantWarningGain)
  local function options()
    local container = Settings.CreateControlTextContainer()
    for _, copper in ipairs(MERCHANT_WARNING_GAINS) do
      container:Add(copper, ns.signedMoneyText(copper))
    end
    return container:GetData()
  end
  local gainInitializer = Settings.CreateDropdown(category, gainSetting, options,
    "What a stack has to bring elsewhere, over what the merchant pays, to be named. Food, potions and other"
      .. " supplies, and what your professions work with, have to bring 20 times that.")
  gainInitializer:SetParentInitializer(onInitializer, ns.isMerchantWarningOn)
end

-- The full-bags line's checkbox, kept by UI/FullBags.lua.
local function addFullBagsLine(category)
  local setting = Settings.RegisterProxySetting(category, FULL_BAGS_VARIABLE,
    Settings.VarType.Boolean, "Say what is worth least when my bags are full", Settings.Default.True,
    ns.isFullBagsLineOn, ns.setFullBagsLine)
  Settings.CreateCheckbox(category, setting,
    "While you loot with full bags, a line beside the loot window names the least valuable stack you could do"
      .. " without. It deletes nothing: click it for the bag plan.")
end

-- The free slots and bags' worth checkbox, kept by Game/Bags.lua.
local function addBagFigures(category)
  local setting = Settings.RegisterProxySetting(category, BAG_FIGURES_VARIABLE,
    Settings.VarType.Boolean, "Show free slots and what my bags are worth", Settings.Default.True,
    ns.areBagFiguresShown, ns.setBagFiguresShown)
  Settings.CreateCheckbox(category, setting,
    "A line in the Session section and in the frame's tooltips with your free bag slots and about what is in"
      .. " your bags would bring, what you keep left out.")
end

-- The loot outcomes checkbox, kept by Game/Outcomes.lua.
local function addFollowLoot(category)
  local setting = Settings.RegisterProxySetting(category, FOLLOW_LOOT_VARIABLE,
    Settings.VarType.Boolean, "Follow what becomes of my loot", Settings.Default.True,
    ns.isFollowingLoot, ns.setFollowingLoot)
  Settings.CreateCheckbox(category, setting,
    "A session shows how much of its loot you sold, vendored, traded, mailed, destroyed or used, and how much"
      .. " you still hold. It changes no total and no GPH.")
end

-- The mob tooltip checkbox. Its value is KezanDB.mobTooltips, kept by
-- UI/Sections/Mobs.lua.
local function addMobTooltipsShown(category)
  local setting = Settings.RegisterProxySetting(category, MOB_TOOLTIPS_SHOWN_VARIABLE,
    Settings.VarType.Boolean, "Show value per kill in mob tooltips", Settings.Default.True,
    ns.areMobTooltipsShown, ns.setMobTooltipsShown)
  Settings.CreateCheckbox(category, setting,
    "A line on a mob's tooltip with what one kill of it has been worth over your sessions, and how many you"
      .. " killed, and a line with the three items it gives that are worth most per kill. Not shown inside"
      .. " instances, where the game hides which mob it is.")
end

-- The frame checkbox. /kz show and /kz hide also go through
-- ns.setFrameShown; the hook tells the checkbox to read the value again.
-- Returns the checkbox's initializer, the parent of the row checkboxes.
local function addFrameShown(category)
  local setting = Settings.RegisterProxySetting(category, FRAME_SHOWN_VARIABLE,
    Settings.VarType.Boolean, "Show the frame", Settings.Default.True,
    ns.isFrameShown, ns.setFrameShown)
  local initializer = Settings.CreateCheckbox(category, setting,
    "The small frame with the session's figures and its buttons. /kz show and /kz hide do the same.")
  hooksecurefunc(ns, "setFrameShown", function()
    setting:NotifyUpdate()
  end)
  return initializer
end

-- The scales a window can have, in percent (UI/Windows.lua).
local LEAST_PERCENT, MOST_PERCENT, PERCENT_STEP = 70, 150, 5

-- The settings of the two scales, which Reset positions changes too.
local scaleSettings = {}

-- A slider for a window's scale: getScale() gives it as a share, and
-- setScale(percent) sets it.
local function addScale(category, variable, name, tooltip, getScale, setScale)
  local setting = Settings.RegisterProxySetting(category, variable, Settings.VarType.Number, name, 100,
    function()
      return math.floor(getScale() * 100 + 0.5)
    end, setScale)
  local options = Settings.CreateSliderOptions(LEAST_PERCENT, MOST_PERCENT, PERCENT_STEP)
  options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(percent)
    return ("%d%%"):format(math.floor(percent + 0.5))
  end)
  table.insert(scaleSettings, setting)
  return Settings.CreateSlider(category, setting, options, tooltip)
end

-- A checkbox for a group of the frame's optional rows, kept by UI/Frame.lua
-- (ns.setFrameRowsShown), under the frame checkbox and greyed while the
-- frame is hidden. isExtra: whether a new save starts without them.
local function addFrameRows(category, frameShownInitializer, variable, group, name, tooltip, isExtra)
  local setting = Settings.RegisterProxySetting(category, variable,
    Settings.VarType.Boolean, name, isExtra and Settings.Default.False or Settings.Default.True,
    function()
      return ns.areFrameRowsShown(group)
    end,
    function(shown)
      ns.setFrameRowsShown(group, shown)
    end)
  local initializer = Settings.CreateCheckbox(category, setting, tooltip)
  initializer:SetParentInitializer(frameShownInitializer, ns.isFrameShown)
end

-- The frame layout dropdown, kept by UI/Frame.lua (ns.setFrameLayout),
-- under the frame checkbox and greyed while the frame is hidden.
local function addFrameLayout(category, frameShownInitializer)
  local setting = Settings.RegisterProxySetting(category, FRAME_LAYOUT_VARIABLE,
    Settings.VarType.String, "Frame layout", "full", ns.frameLayoutChoice, ns.setFrameLayout)
  local function options()
    local container = Settings.CreateControlTextContainer()
    container:Add("full", "Full")
    container:Add("compact", "Compact")
    container:Add("live", "Live")
    return container:GetData()
  end
  local initializer = Settings.CreateDropdown(category, setting, options,
    "Full shows every figure and the buttons. Compact shows two lines: the active time, the total and GPH"
      .. " (net GPH while costs are shown), with small buttons. Live charts net GPH across the session, beside"
      .. " your usual here, over what you kill, gather and loot. Hover the compact frame, or the live one's"
      .. " headline, for every figure.")
  initializer:SetParentInitializer(frameShownInitializer, ns.isFrameShown)
end

-- The design dropdown, kept by UI/Design.lua. The coin's menu and /kz design
-- pick one too; the hook tells the dropdown.
local function addDesign(category)
  local designs = ns.Design.LIST
  local setting = Settings.RegisterProxySetting(category, DESIGN_VARIABLE,
    Settings.VarType.String, "Design", designs[1].id,
    function()
      return ns.design().id
    end, ns.Design.choose)
  local function options()
    local container = Settings.CreateControlTextContainer()
    for _, design in ipairs(designs) do
      container:Add(design.id, design.label, design.about)
    end
    return container:GetData()
  end
  Settings.CreateDropdown(category, setting, options,
    "The look of every window of Kezan's, which changes at once. The coin in the main window's corner, and"
      .. " /kz design, choose one too.")
  ns.onDesign(function()
    setting:NotifyUpdate()
  end)
end

-- The frame lock checkbox, kept by UI/Frame.lua (ns.setFrameLocked), under
-- the frame checkbox and greyed while the frame is hidden.
local function addFrameLocked(category, frameShownInitializer)
  local setting = Settings.RegisterProxySetting(category, FRAME_LOCKED_VARIABLE,
    Settings.VarType.Boolean, "Lock the frame", Settings.Default.False,
    ns.isFrameLocked, ns.setFrameLocked)
  local initializer = Settings.CreateCheckbox(category, setting,
    "A locked frame can't be dragged. Its buttons still work.")
  initializer:SetParentInitializer(frameShownInitializer, ns.isFrameShown)
end

-- The Reset positions button (ns.resetPositions, UI/MainWindow.lua). The
-- game's settings search finds it by its name and its button text.
local function addResetPositions(layout)
  local function reset()
    ns.resetPositions()
  end
  hooksecurefunc(ns, "resetPositions", function()
    for _, setting in ipairs(scaleSettings) do
      setting:NotifyUpdate()
    end
  end)
  layout:AddInitializer(CreateSettingsButtonInitializer("Reset positions", "Reset", reset,
    "Puts the frame and the main window back in their default places, both at 100%, and the main window back to"
      .. " its default height. /kz reset does the same.", true))
end

-- The AFK auto-pause checkbox, kept by Game/AfkPause.lua.
local function addAfkPause(category)
  local setting = Settings.RegisterProxySetting(category, AFK_PAUSE_VARIABLE,
    Settings.VarType.Boolean, "Pause the session when I go AFK", Settings.Default.False,
    ns.isAfkPauseOn, ns.setAfkPause)
  Settings.CreateCheckbox(category, setting,
    "Pauses a running session within a few seconds of your going AFK. Resume it yourself when you are back.")
end

-- The raid night auto-start checkbox, kept by the tracker (UI/Raid.lua).
local function addRaidAutoStart(category)
  local setting = Settings.RegisterProxySetting(category, RAID_AUTO_START_VARIABLE,
    Settings.VarType.Boolean, "Start a raid night when I enter a raid", Settings.Default.False,
    ns.isRaidAutoStartOn, ns.setRaidAutoStart)
  Settings.CreateCheckbox(category, setting,
    "Starts a raid night when you enter a raid, pauses it when you leave the raid, and resumes it when you go"
      .. " back into the same raid within 12 hours, in the same raid week; later or elsewhere, it stops that"
      .. " night and starts a new one. A session you had is set aside, and /kz back returns to it.")
end

-- The dungeon checkbox, kept by the tracker (UI/SetAside.lua).
local function addDungeonAside(category)
  local setting = Settings.RegisterProxySetting(category, DUNGEON_ASIDE_VARIABLE,
    Settings.VarType.Boolean, "Give each dungeon a session of its own", Settings.Default.False,
    ns.isDungeonAsideOn, ns.setDungeonAside)
  Settings.CreateCheckbox(category, setting,
    "When you enter a five-player dungeon, sets your session aside and starts one for the dungeon. When you"
      .. " leave, yours goes on, and the dungeon's waits an hour for your next run. Does nothing with no"
      .. " session running or paused.")
end

-- The checkbox of the reminder that loot isn't counted, kept by the tracker
-- (UI/Uncounted.lua).
local function addUncountedReminder(category)
  local setting = Settings.RegisterProxySetting(category, UNCOUNTED_REMINDER_VARIABLE,
    Settings.VarType.Boolean, "Remind me when loot isn't counted", Settings.Default.True,
    ns.isUncountedReminderOn, ns.setUncountedReminder)
  Settings.CreateCheckbox(category, setting,
    "Says so in chat at the third corpse or node you loot while your session is paused, once a pause, or with no"
      .. " session, once a login; and when you enter a dungeon or a raid with your session paused.")
end

-- The minimap button checkbox. Its value is KezanDB.minimapButton.shown,
-- kept by UI/MinimapButton.lua; showing the button again never moves it.
local function addMinimapButtonShown(category)
  local setting = Settings.RegisterProxySetting(category, MINIMAP_BUTTON_SHOWN_VARIABLE,
    Settings.VarType.Boolean, "Show the minimap button", Settings.Default.True,
    ns.isMinimapButtonShown, ns.setMinimapButtonShown)
  Settings.CreateCheckbox(category, setting,
    "The Kezan button on the minimap's edge. Kezan stays in the addon compartment either way.")
end

-- The thresholds the valuable-drop dropdown offers, in copper; the
-- default is the session core's, 10 gold.
local VALUABLE_DROP_THRESHOLDS = { 10000, 50000, 100000, 250000, 500000, 1000000 }

-- The valuable-drop checkbox and, under it and greyed while it is off,
-- its threshold, both kept by the tracker (UI/Alerts.lua,
-- ns.setValuableDrops). /kz alert also goes through ns.setValuableDrops;
-- the hook tells both. The dropdown's options are the presets and, when
-- /kz alert set another amount, that one.
local function addValuableDrops(category)
  local function isOn()
    return (ns.valuableDrops())
  end
  local function threshold()
    return select(2, ns.valuableDrops())
  end

  local onSetting = Settings.RegisterProxySetting(category, VALUABLE_DROPS_VARIABLE,
    Settings.VarType.Boolean, "Alert on valuable drops", Settings.Default.True,
    isOn, function(on)
      ns.setValuableDrops(on)
    end)
  local onInitializer = Settings.CreateCheckbox(category, onSetting,
    "While a session runs, a drop worth at least the amount below plays a sound and shows a message"
      .. " with the item and its value.")

  local thresholdSetting = Settings.RegisterProxySetting(category, VALUABLE_DROP_THRESHOLD_VARIABLE,
    Settings.VarType.Number, "Alert for drops worth at least", ns.ValuableDrop.DEFAULT_THRESHOLD,
    threshold, function(copper)
      ns.setValuableDrops(isOn(), copper)
    end)
  local function options()
    local container = Settings.CreateControlTextContainer()
    local current = threshold()
    local isPreset = false
    for _, copper in ipairs(VALUABLE_DROP_THRESHOLDS) do
      container:Add(copper, ns.signedMoneyText(copper))
      isPreset = isPreset or copper == current
    end
    if not isPreset then
      container:Add(current, ns.signedMoneyText(current))
    end
    return container:GetData()
  end
  local thresholdInitializer = Settings.CreateDropdown(category, thresholdSetting, options,
    "A drop's value is its quantity times its item value. /kz alert sets any other amount, such as /kz alert 7g50s.")
  thresholdInitializer:SetParentInitializer(onInitializer, isOn)

  hooksecurefunc(ns, "setValuableDrops", function()
    onSetting:NotifyUpdate()
    thresholdSetting:NotifyUpdate()
  end)
end

-- The login reminder checkbox, kept by Game/Reminders.lua.
local function addLoginReminder(category)
  local setting = Settings.RegisterProxySetting(category, LOGIN_REMINDER_VARIABLE,
    Settings.VarType.Boolean, "Say at login what waits in the mail", Settings.Default.True,
    ns.isLoginReminderOn, ns.setLoginReminder)
  Settings.CreateCheckbox(category, setting,
    "Kezan's chat line at login says when auctions ended since you last checked a character's mail, and when"
      .. " mail that holds items or gold runs out within 5 days. It covers all your characters but those left out"
      .. " of net worth.")
end

local category -- registered at ADDON_LOADED

-- Opens Kezan's category in the game's Settings, for the main window's
-- Settings button, the minimap button and /kz settings. Opening the Settings panel is
-- restricted in combat (C_SettingsUtil.OpenSettingsPanel), so in combat
-- it says so instead. Call it after ADDON_LOADED.
function ns.openSettings()
  if InCombatLockdown() then
    ns.print("Settings can't be opened in combat. Try again once it ends.")
    return
  end
  Settings.OpenToCategory(category:GetID())
end

ns.addCommand("settings", "open Kezan's settings", ns.openSettings)

-- After Kezan.lua, UI/Frame.lua and UI/MinimapButton.lua have handled
-- ADDON_LOADED: this file loads after them, so its handler runs after
-- theirs, once the tracker, the frame and the minimap button exist.
ns.on("ADDON_LOADED", function(loadedName)
  if loadedName ~= addonName then
    return
  end
  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory("Kezan")

  addDesign(category)
  addScale(category, WINDOW_SCALE_VARIABLE, "Main window size",
    "How large the main window is drawn. It is never larger than fits on the screen.",
    ns.mainWindowScale, ns.setMainWindowScale)

  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Item values"))
  local priceSourceInitializer = addPriceSource(category)
  addTsmPriceString(category, priceSourceInitializer)
  addAhCut(category)
  addStalePrices(category)
  addGearValue(category)
  addSlowSellers(category)
  addConsumableValue(category)

  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("GPH frame"))
  local frameShownInitializer = addFrameShown(category)
  addFrameLayout(category, frameShownInitializer)
  local frameScaleInitializer = addScale(category, FRAME_SCALE_VARIABLE, "Frame size", "How large the frame is drawn.",
    ns.frameScale, ns.setFrameScale)
  frameScaleInitializer:SetParentInitializer(frameShownInitializer, ns.isFrameShown)
  addFrameRows(category, frameShownInitializer, FRAME_PARTS_VARIABLE, "parts", "Show raw gold and looted items",
    "Raw gold and Looted item value: the two parts of the total, which hovering the total shows too.", true)
  addFrameRows(category, frameShownInitializer, FRAME_SPENDING_VARIABLE, "costs", "Show costs on the frame",
    "Costs: the session's spending (vendor purchases, repairs and flights) and the value of its"
      .. " consumables used, so that Total less Costs is its net gold. Net GPH: net gold per hour.")
  addFrameRows(category, frameShownInitializer, FRAME_WITHOUT_TOP_VARIABLE, "withoutTop", "Show GPH w/o top drop",
    "GPH w/o top drop: the session's GPH with its most valuable single drop left out,"
      .. " so one lucky drop doesn't flatter it.", true)
  addFrameRows(category, frameShownInitializer, FRAME_RECENT_VARIABLE, "recent", "Show the last 10 minutes' GPH",
    "Last 10 min: GPH over the last 10 minutes of active time, so you see how the farm goes now."
      .. " Paused time doesn't count.", true)
  addFrameRows(category, frameShownInitializer, FRAME_EXPERIENCE_VARIABLE, "xp", "Show XP per hour",
    "XP per hour: the experience gained while the session runs, per hour of active time, and the time"
      .. " to your next level at that rate. Hidden at the level cap.")
  addFrameRows(category, frameShownInitializer, FRAME_REALS_VARIABLE, "reals", "Show Reals",
    "Reals: the Tarnished Undermine Reals the session gained, less those spent, and about what they are"
      .. " worth. They count in the total. Shown only while the session has any.")
  addFrameRows(category, frameShownInitializer, FRAME_WATCHED_VARIABLE, "watched", "Show the watched item",
    "Watched: the first item you watch with /kz watch, the kills since it last dropped and how often a"
      .. " streak that long happens. Shown only while an item is watched.")
  addFrameRows(category, frameShownInitializer, FRAME_DUNGEON_HOUR_VARIABLE, "dungeonHour",
    "Show dungeons entered this hour",
    "How many copies of a dungeon this character entered in the last 60 minutes, beside Blizzard's limit"
      .. " of 5 an hour. Shown in a dungeon and up to an hour after.")
  addFrameLocked(category, frameShownInitializer)
  addResetPositions(layout)

  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Sessions"))
  addAfkPause(category)
  addRaidAutoStart(category)
  addDungeonAside(category)
  addUncountedReminder(category)
  addFollowLoot(category)

  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Alerts"))
  addValuableDrops(category)
  addLoginReminder(category)

  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Bags"))
  addMerchantWarning(category)
  addFullBagsLine(category)
  addBagFigures(category)

  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Display"))
  addTooltipValuesShown(category)
  addMobTooltipsShown(category)
  addMinimapButtonShown(category)
  Settings.RegisterAddOnCategory(category)
end)
