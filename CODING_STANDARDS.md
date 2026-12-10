# Coding standards

Read at review time. luacheck (`.luacheckrc`) and busted (`spec/`) run on every pull request and enforce what they can, including that a session-core file reads no WoW global; the checks below are what a reviewer still reads for. The first came from the platform research of 27 November 2026 (`research/2026-11-27-name-and-platform.md`). Add a check here when a defect passes every automated check.

## Modern API only

Forever runs the Mainline API (Interface 16001). Use `C_Item.GetItemInfo`, `C_Container.GetContainerItemInfo`, `C_AddOns.GetAddOnMetadata` and their siblings, never the removed globals. Item info can arrive late: handle a nil result and retry on `GET_ITEM_INFO_RECEIVED` or with `Item:ContinueOnItemLoad`.

## Register only events that exist

Registering an event the client does not have raises an error. A new event goes in only after it has been seen to fire on the Forever client, and the pull request says so.

## One global namespace

The addon exposes two globals of its own: the `Kezan` table and the `KezanDB` saved variable, plus the `SLASH_KEZAN*` names the slash-command system requires and two named frames: `KezanMainWindow`, the main window, which `UISpecialFrames` needs a name for so that Escape closes it, and `KezanMinimapButton`, the minimap button, which minimap button collectors find by name (ADR 0005). Everything else is local or hangs off the namespace table passed to each file (`local _, ns = ...`). Slash commands are `/kezan` and `/kz`.

## Money is an integer number of copper

Store, add and compare money as whole copper. Convert to gold, silver and copper only when formatting for display, with `GetMoneyString` or `C_CurrencyInfo.GetCoinTextureString`. Text meant to leave the game, such as a session copied for Discord, uses the session core's `Money.text` instead, since coin textures don't paste.

## Price addons are guarded and never bundled

Every call into a price addon (Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever, AuctionMaster) first checks that its API table and the function called exist, goes through `pcall`, passes `"Kezan"` as the caller id where the API asks for one, and treats a nil or non-number price as "no data", not zero. No file from any of them is copied into this repository (ADR 0001 and its amendments).

## Saved variables are migrated, not reset

`KezanDB` carries a schema version. A change to its shape adds a migration step from the previous version; it never wipes a player's session history.
