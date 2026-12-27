# Kezan: project plan

Version of 27 November 2026. This plan starts small: milestone 1 is a working gold-per-hour tracker. Later milestones are listed so that early design choices leave room for them, not as commitments.

## 1. Goal

A farming player sees, while farming, how much gold the session is earning per hour, counting both raw gold and the value of looted items at auction house prices. Later, Kezan grows into a broader open-source gold-making toolkit for Forever.

## 2. Landscape

Forever's addon scene filled quickly after launch. The closest existing addons, which Kezan should stand apart from rather than copy:

- Gold Forever: auction values in tooltips, gold per hour, craft queue.
- Yield: farm and loot tracker with gold per hour, drop rates and Auctionator pricing.
- WorthIt, Haul, LootAppraiser (Retail/Classic), MoneyLooter: loot valuation and session tracking.
- Forever Profiteer, Midas, Countinghouse: auction house and market tools.

Kezan's position: open source (MIT) from day one, modular, and farmer-first. Sources and the full survey are in `research/2026-11-27-name-and-platform.md`.

## 3. Platform

- **Client:** World of Warcraft: Forever, patch 1.60.1, Blizzard's official Classic+ game. It shares Mainline's UI architecture and most of the 12.1.5 API.
- **TOC:** `## Interface: 16001`. The client also reads flavour-suffixed files (`Kezan_Forever.toc`, `Kezan_Camelot.toc`); a single `Kezan.toc` is used until a second client is supported. A `Kezan_Mainline.toc` would win over the plain file on Forever, so a Retail TOC needs a `Kezan_Forever.toc` beside it. `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` (18) identifies Forever in Lua.
- **API:** modern only: `C_Container`, `C_Item`, `C_AddOns`, `Settings`. The old globals are gone.
- **Restrictions:** the Midnight "secret values" rules apply; `COMBAT_LOG_EVENT_UNFILTERED` never fires for addons; registering a missing event raises an error. Full auction house scans were reported to be throttled during beta, so Kezan reads prices from Auctionator's or TSM's data rather than scanning itself.
- **Distribution:** CurseForge (Forever flavour), Wago Addons and GitHub releases, all from one pushed tag (`docs/RELEASING.md`). Addons install into the `_forever_` folder.

## 4. Price sources

A price source gives an item's AH value, or none, and how many days old that value is, or unknown. The player chooses one in settings:

1. **Auctionator** (`Auctionator.API.v1`): `GetAuctionPriceByItemLink(callerID, itemLink)` and `GetAuctionPriceByItemID(callerID, itemID)` return the last minimum buyout seen, in copper, or nil. These two (and `MultiSearch`) are the only functions Auctionator's README supports; it says the others may break without warning. Kezan also calls the undocumented `GetAuctionAgeByItemLink` (whole days since the item was last seen, nil when never seen or older than the price history, 21 days by default) to mark stale prices, and `GetAuctionAgeByItemID` for a price found by item ID, guarded so that Kezan works without them. It does not rely on `RegisterForDBUpdate`: item values are re-read at every display refresh. Read from Auctionator version 354 as installed in the Forever client on 27 November 2026; its GitHub repository returned 404 that day.
2. **TradeSkillMaster** (`TSM_API`): `GetCustomPriceValue(priceString, itemString)` with `ToItemString(itemLink)`; the player chooses the price string (for example `DBMarket`). Which TSM sources are populated on Forever is not yet verified.
3. **None**: vendor values only.

The vendor value (`sellPrice` from `C_Item.GetItemInfo`) is not a price source but a fact about the item, always available. Item value follows fixed rules (see `GLOSSARY.md`): poor-quality and soulbound items take their vendor value; tradable items take their AH value, or the vendor value when the AH value is missing, marked as such in the display. Both price addons are optional (ADR 0001). TSM's public data terms ask for credit and a link when its prices are shown.

Milestone 1 supports Auctionator and None; TradeSkillMaster follows later. When Auctionator is not loaded, the setting shows None and says why. Decided on 27 November 2026: the owner plays with Auctionator, so it is the source that can be tested in game, and which TSM price sources hold data on Forever is still unverified (section 6). Every price source answers the same question, so TSM arrives as one more source rather than a rewrite.

## 5. Milestones

### Milestone 1: gold-per-hour tracker

| Ticket | Acceptance |
|---|---|
| Session start, stop, pause and resume | Duration excludes paused time; state survives `/reload`. |
| Raw gold tracking | Matches the change in `GetMoney()` from looting over a test session, excluding vendor sales, mail and trades. |
| Looted items | Every looted item and quantity is recorded from the loot events, including items whose info loads late. |
| Price lookup | Values come from Auctionator with the vendor price as fallback; a missing Auctionator causes no Lua error. |
| GPH display | A small movable frame shows duration, raw gold, item value, total and gold per hour, updating at least every 5 seconds. |
| Session summary | On stop, a summary lists the top items by value; every session is kept in `KezanDB`, totalled per item. |
| Settings | A `Settings` panel chooses the price source and toggles the frame. |

### Milestone 2: main window and session history

Added 29 November 2026. The main window is where later features live; milestone 2 gives it the history. Settings stay in the game's `Settings` panel, and the main window opens it. In-game checks are deferred to one verification pass at the end of the milestone, as in milestone 1.

| Ticket | Acceptance |
|---|---|
| History and session detail in the core | The tracker lists every character's stopped sessions newest first, gives a stopped session's detail with every item by value, and deletes a session by its key; `KezanDB` keeps its shape. |
| Minimap button and addon compartment | A hand-rolled minimap button (ADR 0005), shown by default and hidden by a setting, and an addon compartment entry each toggle the main window on left-click and open the settings on right-click; the button is dragged around the minimap's edge and stays where it is put. |
| Main window | A movable window with a sidebar of sections, History the first, and a Settings button; it remembers its position, closes with Escape and toggles with `/kz open`. |
| History list | The History section lists stopped sessions newest first: start time, character, start zone, active time, total and GPH. |
| Session detail | Clicking a row shows that session's detail, with a Back button; a confirmed Delete removes the session. Stopping a session and `/kz last` open the detail; the summary window is gone. |

### Milestone 3: values players can trust, and the gold ledger

Added 10 December 2026 from gold-making research of that day, kept outside the repository. Gold per hour is a crowded field on Forever (201 CurseForge projects), so Kezan wins on numbers players can trust and explain rather than on feature count: every item value says where it came from, the player can overrule it, and the session counts what it cost as well as what it earned. The ledger and the per-zone view make the history useful beyond one session. In-game checks are deferred to one verification pass at the end of the milestone, as in milestones 1 and 2.

| Ticket | Acceptance |
|---|---|
| More price sources | TradeSkillMaster (with a chosen price string), Goldwright, AHledger and auxForever are price sources beside Auctionator, each read only through its public API and offered only while loaded; Auctionator is found by its API table, so Naowh Forever's stand-in counts; a missing or failing API causes no Lua error; sources whose terms ask for credit show it. |
| Item value rules and price detail | The player can give any item a rule (vendor value, a fixed price, or ignore) from the session detail or `/kz value`, and list and remove rules in the main window's Values section; AH values can be taken net of the auction house cut (none, faction 5%, Blackwater 15%); stale prices can fall back to the vendor value; every item keeps the price source and age its value came from, and the session detail shows them. |
| Gold ledger and characters | Every change of the player's money is put in a category (loot, vendor sales, AH sales, mail, quests, trade, vendor purchases, repairs, flights, AH fees and purchases, training, other) and totalled per character and day; the Gold section shows each character's gold and the total per faction; the Ledger section shows income and spending by category for today, 7 days, 30 days or all time, for one character or all. |
| Per-zone comparison | A Zones section compares the history by start zone: sessions, active time, total, average GPH and best GPH, sortable by each. |
| Net gold per hour | A session counts its spending: vendor purchases, repairs and flights paid while it runs, and consumables used at their item value; the frame, the history and the session detail show spending, net gold and net GPH, and GPH without the session's most valuable drop. |
| Item tooltips and disenchant value | Item tooltips show Kezan's item value and how it was found (source, age, rule), behind a setting; unbound uncommon and rare gear can be valued at its expected disenchant value. |
| Trust and convenience extras | Added 10 December 2026 from the product review of the finished branch (#42). The frame says how its number is priced; a session can be copied as plain text; the History list filters by character; the frame can be locked and both windows reset; an opt-in AFK auto-pause pauses a running session without ever reading `PLAYER_FLAGS_CHANGED`. |
| LibDataBroker feed and release packaging | When another addon has loaded LibDataBroker, Kezan publishes a feed with the session's GPH and the minimap button's clicks and tooltip (ADR 0005); a tagged release builds the addon zip without development files. |

### Milestone 4: the farm in view, raid nights, and gold actually made

Added 10 December 2026 from gold-making research of that day, kept outside the repository. Milestone 3 made Kezan's numbers the most explainable on Forever; the leading trackers still show more of the farm while it runs (a live loot list, kills and value per mob, goals), raids opened on 9 December with players reporting 100–500 g of consumables a night and almost no addon pricing it, and no maintained tracker ties a session's loot to what it later sold for. Milestone 4 closes those three gaps while staying passive: Kezan still never scans, posts, cancels or buys at the auction house, and never opens a mail. Its tickets (#47 to #54, from spec #46) and the review fixes that followed them (#65) have merged into the `milestone-4` integration branch. In-game checks were deferred to one verification pass at the end of the milestone, #55, as in milestones 1 to 3, on the owner's decision of 10 December 2026; the owner reported it done on 11 December 2026. The review fixes renamed two sections: Gold became Net worth, and Values became Item rules.

| Ticket | Acceptance |
|---|---|
| The running session in view | A Session section in the main window shows the running session live: its figures, its items grouped by item with quantity, value and how each was priced, and its costs; a session can be discarded without being kept and given a note shown in the history; a stopped session can be re-priced at today's values. |
| Kills and value per mob | Each corpse looted counts once as a kill of its mob, whatever is looted from it again (skinning, a reopened window); gathering nodes count as nodes, not kills; a session keeps kills, kills per hour and value per kill, and per mob its kills and loot value; the session detail shows them, a Mobs section totals the history per mob, and unit tooltips can show a mob's average value per kill. |
| Raid-night cost | A session started in a raid, or marked as a raid night, records each boss pull (encounter, result, duration) and the player's deaths, and puts its consumables used, repairs and other spending under the pull it happened in or between pulls; its detail shows the cost per boss and per night and what the night cost in hours of the player's own farming; a Raids section totals raid nights per raid week; an opt-in setting starts a raid night on entering a raid; consumables used can be valued at their buying price. |
| Gold goals | The player sets goals (a sum of gold for one character or for all), each with its progress and an ETA at the player's recent net GPH; a Goals section lists them, the frame can show one, `/kz goal` adds one, and reaching a goal says so once. |
| Estimated versus sold | Kezan records the player's own AH postings and the sales, cancellations and expiries that follow, each sale counted once whatever addon opens the mail; postings of looted items are tied to the sessions that looted them, oldest first, so a stopped session shows what its loot actually sold for beside its estimate; a Sales section lists listings, sales and expiries with each item's sell-through and realised price against Kezan's estimate (ADR 0007). |
| Prices that say how fast they sell | AuctionMaster is a price source through its public API; where TradeSkillMaster is loaded, an item's price detail and tooltip show its region sale rate and sales per day, and an opt-in setting values items that rarely sell at their vendor value. |
| Net worth | The Gold section (now Net worth) shows, for each character, its gold, the value of its bags and bank and, where Kezan has them, its AH listings, at Kezan's item values; Syndicator, when loaded, supplies other characters' inventories through its public API; a daily snapshot shows each character's change over 7 and 30 days. |
| Frame and alerts | The frame has a compact layout beside the full one, a recent rate (GPH over the last 10 minutes) and, below level 60, XP per hour; a valuable drop (at or above a value the player sets) plays a sound and shows a message, behind a setting. |

### Milestone 5: insights from your own play

Added 16 December 2026 from research of that day, kept outside the repository. The value per mob kill of milestone 4 is the kind of number players act on: it comes from their own play, not from anyone else's data. Players on the forums count kills since a drop and work out their odds by hand, and watch their farm's loot lose value, and none of the large Forever trackers answers either. Kezan already keeps most of what these insights need. Milestone 5 adds fourteen of them while staying passive and registering no new event. Its tickets (#73 to #78, from spec #72) merge into the `milestone-5` integration branch; its in-game checks were listed in one verification pass, #79, which the owner closed on 17 December 2026, reporting that the testing so far looked good.

| Ticket | Acceptance |
|---|---|
| Drop data | Each mob and node tally counts the corpses or nodes that gave each item, so a chance per kill reads "1 in N"; a session's loot is split by source (mobs, skinning, pick pocket, herbalism, mining, other nodes, fishing, other) in a Sources tab; a mob's drill-down in the Mobs section shows its drop table across the history with Rough, Fair or Solid marks, and the mob tooltip its top drops; a Nodes section shows each node's yields, value per node and nodes per hour. |
| Dry streaks, drops across session time, net per kill | The player watches items, each counting the kills since it last dropped, with how often a streak that long happens at the player's own rate or a typed one, on the frame, in tooltips and in the drill-down; a session keeps its kills, drops and loot per 15 minutes of active time, shown in an Over time tab, and a mob's drill-down tests whether drops fall late in sessions; sessions keep costs and net per kill, the Mobs section shows net per kill, and the Zones section net GPH and deaths. |
| Today's prices, safe versus AH, price history, realised-price rule | A stopped session's detail and the Zones section show GPH at today's item values beside the values at stop, with the biggest faller; a session says how much of its haul is safe (coin and vendor value) and how much needs the AH, with days to sell at TSM region rates; item tooltips show the player's own values at stop over recent sessions; an item rule can value an item at the share of its estimate it actually sold for. |
| Net-worth change split | The daily snapshot keeps gold and item counts and values, for 31 days, so a 7- or 30-day change splits into gold, new goods and price moves. |
| Reals | Reals (currency 3469) earned and spent while a session runs count in it, per boss in dungeons, valued at the player's own crate rate or a value the player sets, and count in its total and GPH. |
| Goal planner and personal records | Each goal shows the hours it takes in the player's best farms and the weeks to it after raid costs; personal records (best GPH and net GPH overall and per zone, most kills, best value per kill per mob, biggest drop, longest session, goals reached) are worked out from the history, listed in a Records section and announced when beaten. |

### Milestone 6: what to do with your loot

Added 22 December 2026 from research of that day, kept outside the repository. Kezan knew what every item is worth but never helped the player decide what to do with it: not at a merchant, not with full bags, not before a post at the auction house. It also didn't follow a real evening of play: dungeon runs blurred into one session, a farm had to be stopped to enter a raid, and loot that was vendored, traded or destroyed was never accounted for. Milestone 6 closes those gaps while staying passive: Kezan advises, and never sells, deletes, posts, buys, cancels or opens anything (ADR 0009). It also corrects the auction durations, which are 2, 8 and 24 hours on Forever. Whatever it adds beside a session's figures leaves raw gold, item value, costs, total and GPH as they are. Its six tickets, from spec #82, merge into the `milestone-6` integration branch. Its in-game checks were listed in one verification pass, #83, closed on 23 December 2026 (section 6).

| Ticket | Acceptance |
|---|---|
| Foundations and small additions | Auctions last 2, 8 or 24 hours; two characters who share a first name keep separate data, with nothing saved renamed (ADR 0008); quest and trade gold show beside a session and in no total; Listings show when auctions end, and at most one line at login names ended auctions and mail that runs out; Items show lost deposits; the AH cut is explained once and set with `/kz cut`; `/kz report` sends one line to chat, only when typed. |
| What to do with your loot | A Bag plan section gives each item in the bags one answer with a reason, by 13 rules in order; posting is advised only when the item sells often enough to pay for the deposits it loses; a panel warns beside an open merchant, a line names the least valuable stack when the bags are full, and item tooltips give a line of advice, each behind a setting; when in doubt the answer is Look or No price, never Vendor; Kezan sells, posts, moves and deletes nothing (ADR 0009). |
| Dungeon runs | A session keeps each run of a five-player dungeon with its time, loot, costs, net gold, deaths and bosses, told apart by the game's reset line, an hour outside or a boss dying twice (ADR 0010); a Runs tab lists them with medians over the last 10 complete runs, and joins those of one difficulty or splits them without changing the session's totals; a Dungeons section compares dungeons by median net, time and net GPH with resets; the frame shows the copies entered this hour beside the limit of 5, never how many are left; `/kz run new` starts a run by hand. |
| Insights that lead somewhere | An Items section finds any item Kezan knows and opens its page: value, holders, what drops it, sales against the estimate, dry streak, rule and latest sessions; a Zones row opens the zone's page, and Back retraces the way; a session's detail and `/kz stop` say how its net GPH stands against the median of at least 3 earlier sessions in the same start zone; Zones, Mobs and Nodes can count only the sessions since the latest hotfix that changed what farms give, and a drop table says when it mixes both sides. |
| What became of the loot | A session's detail has a line, and a tab with every part, that split the units looted into sold, listed, vendored (with the coin), traded, mailed, destroyed, used, still held and unaccounted, which always add up to what was looted; sales and outcomes share one tally, so no unit counts twice; an item counts as gone only once the bags lost it; no session figure changes (ADR 0007). |
| Set a session aside | `/kz aside` puts the current session aside and `/kz back` brings it back in the state it was in, stopping the current one; one per character, kept across reloads and logouts; raid auto-start sets a session aside instead of refusing, and a setting, off by default, gives each five-player dungeon a session of its own and goes on with the first on leaving; a session set aside counts in mobs, nodes, dungeon runs, item pages, sales and goals, and nothing counts twice; the frame, the Session section and the login line name it (ADR 0011). |

### 0.8.0: the first public release

Added 26 December 2026. No version before it was released: milestones 1 to 6 and the four designs (versions 0.1.0 to 0.7.0) ran from this repository only, and `docs/HISTORY.md` has their history. A review of 0.7.0 that day found no Lua error, no blocked action and no broken store or Blizzard rule, but wrong or overconfident figures in some common cases, a rough first hour for a stranger, and nothing to release with. 0.8.0 puts those right and adds no farming feature.

| Part | Acceptance |
|---|---|
| Figures to trust | A first look into a bank or a mailbox is no gain in net worth; one item at an absurd price sets no record and is marked; a zone's best and the records follow one least length; gear that is bound never reads "vendor", unless it is grey. |
| A stranger's first hour | `/kz` opens the window and a typo prints one line; Kezan says when loot isn't counted because the session is paused or none runs; it says when the price addon has no prices yet, and when it could not start; `/kz info` opens a text for bug reports; newer saved data is never overwritten by an older Kezan. |
| How it looks | Large sums have separators, no gauge or rate shows a figure it has no ground for, and the frame doesn't start on top of the quest tracker. |
| The release | A tag that isn't the TOC's version stops the release; one tag uploads to CurseForge, Wago and GitHub; the changelog, README, troubleshooting page and issue forms are written for players. |

Its in-game checks are listed in its pull request, #88. The owner closed them on 27 December 2026, reporting that after some testing in game the evening before everything seems to work fine, without a separate answer to each. `docs/RELEASING.md` has the steps: a beta tag first, as the release workflow had never run. 1.0.0 waits until strangers have used Kezan for some weeks.

### Later (unordered)

Crafting queues and plain AH prices in item tooltips. Both were ruled out because maintained addons do them well. Since 22 December 2026 that alone is no reason to leave something out, so they are open again: neither planned nor ruled out.

### Not planned

As decided on 22 December 2026:

- **Acting for the player:** scanning, posting, cancelling or buying at the auction house, a junk-sell button, auto-repair, deleting items and opening mail. The game or other addons do them, and they would break Kezan's promise to advise and never act (ADR 0009).
- **Boss loot left behind for the mailbox:** its rule on Forever is unconfirmed, and a session counts loot when it arrives (ADR 0004).
- **A farm map, a "what should I farm" recommender and a party total of the group's loot:** no clear demand. Charts were on this list until 25 December 2026, when the owner asked for one: the frame's Live layout and the Session section have it.

## 6. Open questions

Desk research of 27 November 2026 (`research/2026-11-27-loot-and-money-events.md` and `research/2026-11-27-opened-items-reload-and-zone.md`) answered questions 1 to 5 on paper from Blizzard's generated API documentation for the Forever build and from shipped Forever addons. Each needed a check in the live client; the note's last section lists the checks. The owner reported them done on 10 December 2026, in verification passes #28 (milestones 1 and 2) and #40 (milestone 3).

1. **Loot and money data: confirmed in game.** Forever's API documentation makes `CHAT_MSG_SYSTEM` and 46 other chat events secret in dungeons, raids, encounters, keystones and PvP matches, but not `CHAT_MSG_LOOT` or `CHAT_MSG_MONEY`; `GetMoney()`, `PLAYER_MONEY` and the `LOOT_*` events carry no secret tag. The checks, solo and in a group dungeon, were: the text arrives readable; its exact wording; which payload fields, if any, name the looter; whether a won roll gives one "You receive loot" line or two; and that nothing changes with the `addon*RestrictionsForced` CVars set. If the chat events turn out secret after all, the fallback is diffing `GetMoney()` and bag contents. Quest money arrives on `CHAT_MSG_SYSTEM`, so it is secret in dungeons either way. The owner reported these checks done in #28.
2. **Plain TOC: confirmed in game.** A single `Kezan.toc` with `## Interface: 16001` loads on Forever without an "out of date" warning; ForeverPlusPlus confirmed it in the live client and most Forever addons ship that way. Checked on 27 November 2026: Kezan's plain TOC loads on the live Forever client with no warning, and `/kezan` prints the version.
3. **TSM price sources: confirmed in game.** TSM publishes region data for Forever (US and EU). Two independent reads of TSM 4.15 find the realm sources (`DBMarket`, `DBMinBuyout`, `DBRecent`, `DBHistorical`) and region sources such as `DBRegionMarketAvg` holding values on Forever; Kezan's TSM presets are built from them. The owner reported the check done in milestone 3's verification pass, #40.
4. **`/kz`: answered, low risk.** No Blizzard command and no Forever addon found uses it; `/kezan` stays registered as well. Check `SlashCmdList` with popular addons loaded.
5. **Opened items: confirmed in game.** Desk research of 27 November 2026 (`research/2026-11-27-opened-items-reload-and-zone.md`): on Forever, disenchanting opens a loot window and its materials arrive as "You receive loot", per traces recorded by Forever addon authors; on `LOOT_READY`, `GetLootSourceInfo` names the opened item's `Item-` GUID, which Kezan maps to an item ID from the bags (ADR 0004, opened items). The note's disenchant checks (1 to 4) and its other checks (5 to 10: containers, the use hook, login and reload events, zone calls) were reported done by the owner in #28 and #40; if the opened item can't be identified, ADR 0004's fallback applies.
6. **Milestone 4: reported done in #55.** Milestone 4 was written against Blizzard's generated API documentation and UI source for build 1.60.1.71346. The owner played it in the live client and reported the verification pass #55 done on 11 December 2026, without separate answers to the questions below, so the code keeps its fallbacks for each. Its first use of these events needs them seen to fire on Forever: `ENCOUNTER_START`, `ENCOUNTER_END`, `PLAYER_DEAD`, `PLAYER_XP_UPDATE`, `PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, `BANKFRAME_OPENED`, `BANKFRAME_CLOSED`, `PLAYERBANKSLOTS_CHANGED`, `AUCTION_HOUSE_AUCTION_CREATED`, `AUCTION_HOUSE_POST_ERROR`, `OWNED_AUCTIONS_UPDATED` and `MAIL_INBOX_UPDATE`. The open questions: whether the game hides loot sources inside dungeons and raids, so that kills there go uncounted; whether the bags stay readable during an encounter, so that consumables used count under their pull; whether each sale counts once with Blizzard's Open All and with open-all addons; whether the auction durations are 12, 24 and 48 hours (they are not: the client's own menu says 2, 8 and 24, found on 22 December 2026 and corrected in milestone 6); whether Forever has an account bank; and which fields Syndicator's records carry. #55 lists every check.
7. **Milestone 5: closed in #79.** The owner closed the pass on 17 December 2026, reporting that the testing so far looked good, without separate answers to its questions, so the code keeps its fallbacks.
8. **Milestone 6: pass #83 closed, its questions still open.** The owner closed the pass on 23 December 2026, reporting that after some checks in game everything seems to work fine, without separate answers to its questions. The milestone was written against Blizzard's generated API documentation and UI source for build 1.60.1.71542. Its first use of these events has not been confirmed one by one on Forever: `CHAT_MSG_SYSTEM`, `UI_ERROR_MESSAGE`, `TRADE_ACCEPT_UPDATE` and `PLAYER_UNGHOST`. Until each question is answered, the code keeps the fallback given with it:
   - **Dungeon resets.** Does the "has been reset" line reach Kezan, also for a group member who isn't the leader, and does it name the dungeon as `GetInstanceInfo` does? If not, an hour outside, a boss dying twice or the player ends the run.
   - **Dungeon bosses.** Do the bosses of level 20 to 60 dungeons fire `ENCOUNTER_END`? One that doesn't is not listed in a run and can't show a missed reset.
   - **Wings.** Is walking from one Scarlet Monastery wing to another one copy or a new one? Kezan counts one run until a reset.
   - **Ghosts.** With the dungeon setting on, is `UnitIsGhost` already true at the loading screen out of a dungeon, and does `PLAYER_UNGHOST` fire when the player comes back to life outside? If the first is false, a corpse run swaps the two sessions and the way back in swaps them again; if the event doesn't fire, the first session comes back only at the next loading screen outside a dungeon or raid.
   - **The hourly limit.** Is a refused entry a red error or a system line? Kezan reads both. Whether the limit of 5 counts per character or account, and when the hour starts, is not published, so Kezan never says how many are left.
   - **Buying back.** Does buying back a Bind on Equip item make it soulbound, and can junk sold with Sell All Junk really not be bought back? The panel at a merchant says so.
   - **Vendor coin.** Is the buyback list filled by the time the bags change, and is its price for the whole stack? If not, the coin is worked out from the vendor value and marked "about".
   - **Trades.** Does `TRADE_ACCEPT_UPDATE` fire whoever accepts first? A trade Kezan misses shows as unaccounted.
   - **Deposits.** Is the deposit near 5, 20 and 60% of the vendor value for 2, 8 and 24 hours? Kezan uses these shares, marked "about", until the player has posted the item for that duration.
   - **Conjured items.** Does the client have the `ITEM_CONJURED` string? Without it a conjured item reads Look, "Kezan couldn't check it: look first", instead of Keep, and so does any other item no merchant buys, unless something else keeps it.
