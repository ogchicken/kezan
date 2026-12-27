# Coding standards

Read at review time. luacheck (`.luacheckrc`) and busted (`spec/`) run on every pull request and enforce what they can, including that a session-core file reads no WoW global; the checks below are what a reviewer still reads for. The first came from the platform research of 27 November 2026 (`research/2026-11-27-name-and-platform.md`). Add a check here when a defect passes every automated check.

## Modern API only

Forever runs the Mainline API (Interface 16001). Use `C_Item.GetItemInfo`, `C_Container.GetContainerItemInfo`, `C_AddOns.GetAddOnMetadata` and their siblings, never the removed globals. Item info can arrive late: handle a nil result and retry on `GET_ITEM_INFO_RECEIVED` or with `Item:ContinueOnItemLoad`.

## Register only events that exist

Registering an event the client does not have raises an error. A new event goes in only after it has been seen to fire on the Forever client, and the pull request says so. A patch can still take one away: `ns.on` then notes it in `ns.missingEvents` and the file runs on, so register through `ns.on`, not on a frame of your own.

## Check for a secret value before using it

A value the game may make secret, such as a unit's GUID or name, a chat line, an event's payload or a container read inside an instance, goes through `ns.isSecret` before any comparison, concatenation or use as a table key: each raises a Lua error on a secret value. A secret value counts as unknown. The specs run without secret values, so luacheck and busted pass either way; milestone 4's mob tooltip compared a unit's GUID before the check and raised an error on every unit tooltip inside instances, caught only in review (#65).

## Orders are explicit, never the TOC's

Where several files register into one list, its order is written down in one place: the sidebar's sections (`SECTION_ORDER`, UI/MainWindow.lua), the session detail's blocks and tabs (`BLOCK_ORDER` and `TAB_ORDER`, UI/SessionDetail.lua), the drop table's blocks and columns (`BLOCK_ORDER` and `COLUMN_ORDER`, UI/DropTable.lua) and `/kz help` (`HELP_ORDER`, Kezan.lua, whose groups `HELP_GROUPS` names by their first command). `spec/registries_spec.lua` checks that every registered id is in its list. A new section, block, tab or command is added to its list; an entry missing from it falls to the end.

## One global namespace

The addon exposes two globals of its own: the `Kezan` table and the `KezanDB` saved variable, plus the `SLASH_KEZAN*` names the slash-command system requires and three named frames: `KezanMainWindow`, the main window, and `KezanDialog`, the questions Kezan asks, which `UISpecialFrames` needs names for so that Escape closes them, and `KezanMinimapButton`, the minimap button, which minimap button collectors find by name (ADR 0005). Everything else is local or hangs off the namespace table passed to each file (`local _, ns = ...`). Slash commands are `/kezan` and `/kz`.

## A window takes its look from the design

Texts come from `ns.text`, grounds and buttons from UI/Widgets.lua, and colours from `ns.color` by name, so that all four designs (UI/Design.lua) can be read: a font string made with a game font, or a colour given as numbers, is white on the Account book's parchment. Some of the game's templates put their own colours back when the mouse comes over them, when they gain the focus or when they are given a text; hook that, as `ns.dropdown` and `ns.inputBox` do. Look at a change in all four.

## Money is an integer number of copper

Store, add and compare money as whole copper. Convert to gold, silver and copper only when formatting for display, with the helpers of `UI/Text.lua`, which part the thousands and say which of them keeps which coins where: `ns.signedMoneyText` in full for a tooltip, the chat and the settings, `ns.shortMoneyText` for a figure, a card or a cell, `ns.wholeMoneyText` where there is room for gold alone, `ns.feedMoneyText` for the data broker feed. luacheck allows the client's `GetMoneyString` in no other file. A loss takes `ns.moneyTone`. Text meant to leave the game, such as a session copied for Discord, uses the session core's `Money.text` instead, since coin textures don't paste.

## Price addons are guarded and never bundled

Every call into a price addon (Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever, AuctionMaster) first checks that its API table and the function called exist, goes through `pcall`, passes `"Kezan"` as the caller id where the API asks for one, and treats a nil or non-number price as "no data", not zero. No file from any of them is copied into this repository (ADR 0001 and its amendments). Those calls live in `Integrations/`: luacheck allows other addons' globals in no other folder.

## Saved variables are migrated, not reset

`KezanDB` carries a schema version, still 1. Changes to its shape so far have been additive: a new field or table is optional, and every reader treats it as missing on data saved before it, as a "stored before …" spec shows. A change that cannot be read that way, such as a renamed or reshaped field, raises the schema version and adds a migration step from the previous one. Neither ever wipes a player's session history.

A new table or field that a reader can't do without goes into the shapes of `Core/SavedData.lua` too, which moves a damaged record to `KezanDB.unreadable` at load; a field a stored record may lack is optional there, or players lose sight of their older records. A version that meets a higher schema version than its own stays off and writes nothing. `KezanDB` has to stay the only saved variable: the client writes back only those the TOC names, so an older version would drop another one. A time that is saved, or compared with a saved one, comes from `ns.now()`, never `time()`: the player's computer can be wrong by a year.
