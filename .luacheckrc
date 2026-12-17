-- luacheck configuration. Run from the repository root: `luacheck .`

-- The WoW globals the in-game layer may use. Add one here when an
-- in-game file needs it; a session-core file never may (ADR 0003).
-- Before adding one, find where it is defined in the Forever UI source,
-- along with every field or method the code uses on it: the `forever`
-- branch of https://github.com/Gethe/wow-ui-source, where C API functions
-- are documented in Interface/AddOns/Blizzard_APIDocumentationGenerated/.
-- A name defined there is known to exist on Forever. List any other name
-- in the pull request as an in-game check.
stds.wow = {
  globals = {
    "Kezan",
    "KezanDB",
    "SLASH_KEZAN1",
    "SLASH_KEZAN2",
  },
  read_globals = {
    "AddonCompartmentFrame",
    "AHledgerAPI", -- AHledger's public API, not Blizzard's (ADR 0001)
    "Auctionator",
    "AUCTION_EXPIRED_MAIL_SUBJECT",
    "AUCTION_REMOVED_MAIL_SUBJECT",
    "AUCTION_SOLD_MAIL_SUBJECT",
    "AuctionMaster", -- AuctionMaster's public API is its API field, not Blizzard's (ADR 0001)
    "AuxForeverAPI", -- auxForever's public API, not Blizzard's (ADR 0001)
    "BACKPACK_CONTAINER",
    "C_AddOns",
    "C_AuctionHouse",
    "C_Bank",
    "C_CurrencyInfo",
    "C_ClassColor",
    "C_DateAndTime",
    "C_Spell",
    "C_Container",
    "C_Item",
    "C_Sound",
    "ChatFrameUtil",
    "C_Timer",
    "COPPER_AMOUNT",
    "CreateDataProvider",
    "CreateFrame",
    "CreateScrollBoxListLinearView",
    "CreateSettingsButtonInitializer",
    "CreateSettingsListSectionHeaderInitializer",
    "date",
    "DeleteCursorItem",
    "Enum",
    "GameTooltip",
    "GetCursorInfo",
    "geterrorhandler",
    "GetCursorPosition",
    "GetInstanceInfo",
    "GetInboxHeaderInfo",
    "GetInboxInvoiceInfo",
    "GetInboxItem",
    "GetInboxItemLink",
    "GetInboxNumItems",
    "GetLootSlotLink",
    "GetLootSlotType",
    "GetLootSourceInfo",
    "GetMaxPlayerLevel",
    "GetMinimapShape",
    "GetMoney",
    "GetMoneyString",
    "GetNumLootItems",
    "GetRealmName",
    "GetRepairAllCost",
    "GetRealZoneText",
    "GetZoneText",
    "GetTime",
    "GOLD_AMOUNT",
    "GoldwrightAPI", -- Goldwright's public API, not Blizzard's (ADR 0001)
    "hooksecurefunc",
    "InCombatLockdown",
    "InRepairMode",
    "IsFishingLoot",
    "IsInInstance",
    "IsXPUserDisabled",
    "issecretvalue",
    "ItemLocation",
    "ItemRefTooltip",
    -- From other addons, not the game: Integrations/DataBroker.lua checks it exists.
    "LibStub",
    "LOOT_ITEM_SELF",
    "LOOT_ITEM_SELF_MULTIPLE",
    "LOOT_MONEY_SPLIT",
    "LOOT_MONEY_SPLIT_GUILD",
    "LOOT_MONEY_SPLIT_MOD",
    "MenuUtil",
    "Minimap",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS",
    "PlaySound",
    "RaidWarningUtil",
    "ScrollBoxConstants",
    "ScrollUtil",
    "Settings",
    "SILVER_AMOUNT",
    "SOUNDKIT",
    "StaticPopup_Hide",
    "StaticPopup_Show",
    "Syndicator", -- Syndicator's public API, not Blizzard's (ADR 0001)
    "time",
    "TooltipDataProcessor",
    "TSM_API", -- TradeSkillMaster's public API, not Blizzard's (ADR 0001)
    "UIParent",
    "UISpecialFrames",
    "UnitClass",
    "UnitFactionGroup",
    "UnitGUID",
    "UnitIsAFK",
    "UnitLevel",
    "UnitName",
    "UnitXP",
    "UnitXPMax",
    "UNKNOWNOBJECT",
    "YOU_LOOT_MONEY",
    "YOU_LOOT_MONEY_GUILD",
    "YOU_LOOT_MONEY_MOD",
    SlashCmdList = { fields = { KEZAN = { read_only = false } } },
    -- Kezan's own dialogs, each added at file load.
    StaticPopupDialogs = {
      fields = {
        KEZAN_DISCARD_SESSION = { read_only = false },
        KEZAN_LEAVE_OUT_CHARACTER = { read_only = false },
        KEZAN_REMOVE_GOAL = { read_only = false },
        KEZAN_REPRICE_SESSION = { read_only = false },
        KEZAN_DELETE_SESSION = { read_only = false },
        KEZAN_STOP_SESSION = { read_only = false },
      },
    },
  },
}

-- In-game layer: every file outside Core/ and spec/.
std = "lua51+wow"
-- .lua/, .luarocks/ and .install/ are where the CI actions install Lua and the rocks.
exclude_files = { ".release/", ".claude/", "lua_modules/", ".lua/", ".luarocks/", ".install/" }
-- A method that ignores its implicit self is normal.
self = false

-- Session core: plain Lua 5.1 that also loads in the client unchanged, so
-- no WoW global and none of the standard libraries the client lacks.
files["Core/"] = {
  std = "lua51",
  not_globals = { "debug", "dofile", "io", "loadfile", "module", "os", "package", "require" },
}

files["spec/"] = { std = "lua51+busted" }
