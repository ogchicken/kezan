# Changelog

What changed in Kezan, newest first, by milestone (docs/PROJECT_PLAN.md, section 5). Versions 0.1.0 and 0.2.0 were not packaged; 0.3.0 is the first release built from a tag.

## 0.3.0: values players can trust, and the gold ledger (unreleased)

Milestone 3, built on the `milestone-3` branch. Its in-game checks are pending, in one verification pass at the end of the milestone (#40).

- More price sources: TradeSkillMaster, with a price string chosen in the settings or with `/kz tsm`, Goldwright, AHledger and auxForever, beside Auctionator. Each is offered only while its addon is loaded, and sources whose terms ask for credit show it. Auctionator is found by its API table, so another addon that answers its API counts; it then shows as "Auctionator*" beside items.
- Item rules: give any item its vendor value, a fixed price or no value, from the session detail's right-click menu or with `/kz value`, and list, add and remove rules in the main window's Values section. A rule comes before every other way of valuing the item, from the moment it is set; stopped sessions keep their values.
- Price detail: AH values can be taken net of the auction house cut (none, 5% or Blackwater's 15%), and stale prices can give way to the vendor value. Every item keeps how it was priced, the price source and the age of its AH value, and the session detail shows them in its Priced column and its tooltips.
- The gold ledger: every change of each character's money is put in a money category and totalled per character and day as income and spending. The Gold section shows each character's gold, with the total per faction and overall; the Ledger section shows income, spending and net by category for today, the last 7 days, the last 30 days or all time, for this character, this faction or all characters.
- The Zones section compares the history by start zone, for this character or all characters: sessions, active time, total, GPH and best GPH, sortable by each column.
- Net GPH: a session counts its spending (vendor purchases, repairs and flights paid while it runs) and its consumables used, at their item value; a consumable bought during the session counts once. The frame shows Costs, their sum, and Net GPH, and GPH w/o top drop, each row hidden by a setting; the History list shows net GPH; the session detail shows spending, consumables used, costs, net gold, net GPH and GPH w/o top drop, and lists each money category and each consumable used. `/kz stop` prints the net GPH too.
- Item tooltips show Kezan's item value and how it was found, behind a setting, and tradable uncommon and rare gear can be valued at its expected disenchant value, or the higher of that and its AH value.
- The settings are grouped under Item values, GPH frame and Display headers, with the frame's row checkboxes greyed while the frame is hidden. The price source has an Automatic choice, the default, which takes the first price addon loaded and picks up one installed later, and opening the settings in combat says why it can't.
- Trust and convenience: the frame says how its number is priced ("Auctionator · AH cut 5% · 3 stale", or "Vendor values only" with no price addon); the session detail's Copy button shows the session as plain text to paste into Discord or a forum; the History list can show this character's sessions alone; the frame can be locked, and Reset positions in the settings or `/kz reset` puts the frame and the main window back; and an opt-in AFK auto-pause pauses a running session when you go AFK, never resuming it on its own. A consumable used that was partly bought during the session says how many were bought, and the Values section says why a typed price can't be read.
- Money in the History, Zones and Ledger tables drops its smaller coins, and the History list's start time drops the year in the current year; hovering a History row shows them in full.
- A LibDataBroker feed, "Kezan", when another addon has loaded LibDataBroker: the session's GPH, with the minimap button's clicks and tooltip. Kezan ships neither LibStub nor LibDataBroker.
- Release packaging: a pushed `v*` tag builds the addon zip with the BigWigs packager and attaches it to a GitHub release, without the development files.

## 0.2.0: main window and session history

Milestone 2, 29 November 2026.

- The main window: a movable window with a sidebar of sections and a Settings button. It remembers its position, closes with Escape and toggles with `/kz open`.
- The History section lists every character's stopped sessions newest first: start time, character, start zone, active time, total and GPH.
- The session detail shows a stopped session's figures and every item by value, with a Back button and a confirmed Delete. Stopping a session and `/kz last` open it; it replaces milestone 1's summary window.
- A minimap button, which minimap button collectors can gather, and an addon compartment entry. Left-click toggles the main window and right-click opens the settings; the button is dragged around the minimap's edge and can be hidden in the settings.
- A coin line with a bonus, "You loot 1 silver (+20 copper)", counts the bonus.
- A character on a realm with an empty name shows without a trailing dash.

## 0.1.0: gold-per-hour tracker

Milestone 1, 27 November 2026.

- Sessions: `/kz start`, `pause`, `resume` and `stop`. Active time excludes paused time, and a session survives a reload or a logout, coming back paused.
- Raw gold from looted coin, including the player's share of split coin and of guild-bank coin, and never a groupmate's coin.
- Looted items, counted when they arrive, including items whose info loads late. An opened item, such as a clam, a lockbox or a disenchanted item, is replaced by its contents.
- Item values: tradable items take their AH value from Auctionator, or their vendor value when it has none, and stale prices are marked; poor-quality and soulbound items take their vendor value. With no Auctionator, every item takes its vendor value and the settings say why.
- The GPH frame: active time, raw gold, looted item value, total and gold per hour, with session buttons, a saved position and `/kz show` and `/kz hide`.
- Every stopped session is kept in `KezanDB`, totalled per item, and `/kz last` shows the latest again.
- A Settings panel chooses the price source and shows or hides the frame.
