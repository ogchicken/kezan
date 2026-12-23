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
    "AUCTION_EXPIRED_MAIL_SUBJECT",
    "AUCTION_REMOVED_MAIL_SUBJECT",
    "AUCTION_SOLD_MAIL_SUBJECT",
    "BACKPACK_CONTAINER",
    "C_AddOns",
    "C_AuctionHouse",
    "C_Bank",
    "C_ChatInfo",
    "C_CurrencyInfo",
    "C_ClassColor",
    "C_DateAndTime",
    "C_Spell",
    "C_Container",
    "C_Item",
    "C_MerchantFrame",
    "C_PlayerInfo",
    "C_Sound",
    "C_SpellBook",
    "ChatFrameUtil",
    "C_Timer",
    "C_TooltipInfo",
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
    "GetBuybackItemInfo",
    "GetCursorInfo",
    "GetDifficultyInfo",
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
    "GetNumBuybackItems",
    "GetNumLootItems",
    "GetRealmName",
    "GetRepairAllCost",
    "GetRealZoneText",
    "GetSendMailItem",
    "GetTradePlayerItemInfo",
    "GetZoneText",
    "GetTime",
    "GetTimePreciseSec",
    "GOLD_AMOUNT",
    "hooksecurefunc",
    "InCombatLockdown",
    "InRepairMode",
    "INSTANCE_RESET_SUCCESS",
    "IsFishingLoot",
    "IsInGroup",
    "IsInGuild",
    "IsInInstance",
    "IsInRaid",
    "IsXPUserDisabled",
    "issecretvalue",
    "ItemLocation",
    "ItemRefTooltip",
    "ITEM_CONJURED",
    "LE_PARTY_CATEGORY_HOME",
    "LE_PARTY_CATEGORY_INSTANCE",
    "LootFrame",
    "LOOT_ITEM_SELF",
    "LOOT_ITEM_SELF_MULTIPLE",
    "LOOT_MONEY_SPLIT",
    "LOOT_MONEY_SPLIT_GUILD",
    "LOOT_MONEY_SPLIT_MOD",
    "MenuUtil",
    "MerchantFrame",
    "Minimap",
    "NUM_BAG_SLOTS",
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
    "time",
    "TooltipDataProcessor",
    "TRANSFER_ABORT_TOO_MANY_INSTANCES",
    "UIParent",
    "UISpecialFrames",
    "UnitClass",
    "UnitFactionGroup",
    "UnitGUID",
    "UnitIsAFK",
    "UnitIsGhost",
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
        KEZAN_BACK_TO_SESSION = { read_only = false },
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

-- Other addons' public APIs (ADR 0001), not the game's. Only the files in
-- Integrations/ may read them: a call to a price addon from anywhere else
-- fails the lint.
stds.addons = {
  read_globals = {
    "AHledgerAPI", -- AHledger
    "Auctionator",
    "AuctionMaster", -- its public API is its API field
    "AuxForeverAPI", -- auxForever
    "GoldwrightAPI", -- Goldwright
    "LibStub", -- whichever addon embeds it; Integrations/DataBroker.lua checks it exists (ADR 0005)
    "Syndicator",
    "TSM_API", -- TradeSkillMaster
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

-- Integrations with other addons: the in-game layer's globals, and theirs.
files["Integrations/"] = { std = "+addons" }

files["spec/"] = { std = "lua51+busted" }
