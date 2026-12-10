# Changelog

What changed in Kezan, newest first, by milestone (docs/PROJECT_PLAN.md, section 5). Versions 0.1.0 and 0.2.0 were not packaged; 0.3.0 is the first release built from a tag.

## 0.3.0: values players can trust, and the gold ledger (unreleased)

Milestone 3, built on the `milestone-3` branch. Its in-game checks are pending, in one verification pass at the end of the milestone (#40).

- More price sources: TradeSkillMaster, with a price string chosen in the settings or with `/kz tsm`, Goldwright, AHledger and auxForever, beside Auctionator. Each is offered only while its addon is loaded, and sources whose terms ask for credit show it. Auctionator is found by its API table.
- Item value rules: give any item a vendor value, a fixed price or no value, from the session detail or with `/kz value`, and list and remove rules in the main window's Values section. AH values can be taken net of the auction house cut, and stale prices can fall back to the vendor value. Every item keeps the price source and age its value came from, and the session detail shows them.
- The gold ledger: every change of the player's money is put in a category and totalled per character and day. The Gold section shows each character's gold and the total per faction; the Ledger section shows income and spending by category for today, 7 days, 30 days or all time.
- The Zones section compares the history by start zone: sessions, active time, total, average and best GPH.
- Net gold per hour: a session counts vendor purchases, repairs, flights and consumables used, and the frame and the session detail show spending, net gold, net GPH and GPH without the session's most valuable drop; the detail lists each category and each consumable used.
- Item tooltips show Kezan's item value and how it was found, behind a setting, and unbound uncommon and rare gear can be valued at its expected disenchant value.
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
