# R2: feature-by-feature deep dive of the leading Forever farm/GPH trackers and gold ledgers, looking for where Kezan can differentiate (as of 2026-12-10)

## Summary
I read the CurseForge project pages, per-file download data (`/api/v1/mods/<id>/files`) and file changelogs (`/files/<fid>/change-log`) on 10 Dec 2026. I also read every top-level comment the comments API returned (`/api/v1/mods/<id>/comments?page=N`) for 14 addons, plus GitHub repos and issues for GoldScout, MoneyLooter, KiwiFarm, Forever Ledger, Per Hour, Journalator and Accountant Classic. I read KiwiFarm's source.

The field is more mature than round 1 suggested. Yield ships community requests within days: a vendor-only list, a group-loot total, total loot, pause/reset buttons, TSM sources and colourblind coins, all between 27 Nov and 7 Dec. ForeverGold shipped per-item price overrides on 5 Dec. Kiwi Farm has had per-item custom prices for years, and its Forever-only files alone have about 80K downloads, more than Yield's total. Net-of-spending GPH exists in mid-tier trackers (Per Hour, Time-Is-Money, Haul, GoldPerHour Forever) but not in the four leaders (Yield, GoldScout, Blackthornes Farmer, Kiwi).

I found nobody who offers conversion-aware valuation: disenchant, mote→primal, or crafted value net of materials. Users ask for it on Yield, MoneyLooter and Kiwi. I also found no tracker that ties a farm session's estimated loot value to the coin those items actually realised later. GoldScout's crowd-sourced drop data is a real moat: 2,433 contributors, 3.93M kills, a daily data release and a proprietary data licence. Kezan cannot replicate it without a companion app and server, and cannot legally reuse it.

Confidence: High on feature facts, which come from pages, changelogs and code. Medium on the demand reading, since the comments are self-selected. Low on the active-user estimates, which are inferred from per-file downloads.

## Claims

### C1. Yield (MIT, 74,306 DL, 0.8.6 on 7 Dec) is the most complete Forever farm tracker and implements community requests within days
- Source: Yield changelog 0.1.0–0.8.6 — https://www.curseforge.com/api/v1/mods/1722333/files/10123815/change-log (rendered on https://www.curseforge.com/wow/addons/yield/files)
- Tier: 1   Data period: 13 Oct – 7 Dec 2026
- Evidence: 0.8.6: "New "Vendor price only" list (community suggestion): items on it always count at their vendor price, never their AH or disenchant price". 0.8.3: "Most of this release comes straight from community suggestions". 0.5.0: "AH prices older than 7 days fall back to the vendor price"; "Gear at vendor price" values BoE weapons and armor at vendor". 0.7.0: "Exclude items from value … Excluded items are worth nothing everywhere, past sessions included"; "the single popup threshold is now an editable list of up to 6 alerts". 0.8.2: TSM "market value … recent value, minimum buyout, historical price, region market value or region sale average".
- Also supported by: the Yield comments. The vendor-only list request was posted 7 Dec (junoshama) and shipped in 0.8.6 the same day. The group-loot request came 28 Nov (Kweyd) and shipped in 0.8.3 on 1 Dec. "Total loot" (27 Nov) and colourblind g/s/c (30 Nov) also shipped in 0.8.3. https://www.curseforge.com/wow/addons/yield/comments
- Confidence: High. Implication: matching Yield's feature list is not a differentiator, because its author closes gaps quickly.

### C2. Yield's crafted-item tracking double-counts by design, and a user flagged it as a bug. Yield has no fixed per-item price, no spending/net GPH and no sales accounting
- Source: Yield changelog 0.8.3 (as C1); Yield comments (id 100090274, 8 Dec; id 100079361, 6 Dec)
- Tier: 1 / 3   Data period: Dec 2026
- Evidence: changelog: "items you create yourself are priced and counted like loot. The materials they use up stay counted too." Comment: "BUG: The "Crafted items" gold per hour is wrong, it is NOT deducting the crafted material cost on the AH." Comment: "if i disenchant an item that i picked up will it know to remove the previous value of the item that was disenchanted?" (no reply visible in the API).
- Also supported by: the Yield page has no spending, repair or mail/AH-sale feature (https://www.curseforge.com/wow/addons/yield).
- Confidence: High for the behaviour. Medium that nothing for it is planned, since author replies were not retrievable.

### C3. Yield's group-loot support is approximate and opt-in. Lootify and Blackthornes Farmer separate group loot from personal GPH, and GoldPerHour Forever counts roll wins and shared coin
- Source: Yield changelog 0.8.3; Lootify page https://www.curseforge.com/wow/addons/lootify ; Blackthornes Farmer changelog https://www.curseforge.com/api/v1/mods/1710618/files/10180925/change-log ; GoldPerHour Forever page https://www.curseforge.com/wow/addons/goldperhour-forever
- Tier: 1   Data period: Nov–Dec 2026
- Evidence: Yield: "Groupmates' loot (off by default) … Needs the game's Loot chat messages on; items only, and approximate since it's matched by name." Lootify: "Dedicated Party Loot tab that monitors group member drops … keeping group wealth cleanly separated from your personal Gold-per-Hour". BT Farmer: "Grouped, the session gold and the Stats tab count your share of the coin, not the whole drop." GoldPerHour: "including items won by Need/Greed roll and shared party gold".
- Also supported by: Lootify comment, 9 Dec: "is there an option to disable party loot value pls?"
- Confidence: High. A combined duo/party farm total that counts every member's items accurately is not offered. Yield's chat-based version is labelled approximate.

### C4. Manual per-item price override exists in Kiwi Farm (long-standing) and ForeverGold (added 5 Dec). Users keep requesting it on Yield-adjacent trackers that lack it: MoneyLooter, Lootify, Per Hour and LootAppraiser
- Source: KiwiFarm source — https://github.com/michaelnpsp/KiwiFarm/blob/master/KiwiFarm.lua ; ForeverGold v1.16.0 changelog — https://www.curseforge.com/api/v1/mods/1721260/files/10072574/change-log
- Tier: 1   Data period: code as of commit 8 Dec 2026; changelog 5 Dec 2026
- Evidence: Kiwi: `priceByItem = {}` and the dialog string "Set a custom price for:", with `if source == 'user' then price = userPrice`. Each item or quality takes the max over the chosen sources (vendor, Auctionator, TSM, Aux, RECrystallize, Goldwright). ForeverGold: "Set your own price for an item. Right-click an item in a loot list and choose "Set my price...". Your price replaces Auctionator's for that item in every AH value".
- Also supported by: requests on MoneyLooter: "Is there a way to set a fixed price for one item? Mote of Unstable Magic … can't be sold on the AH anymore, so it inflates my farm totals" (7 Dec); "Can you add a function to set prices manually for items" (20 Oct). Lootify: "Please allow for custom amounts / amounts to be adjusted, no one's buying 50 grey watches for 3g ea" (8 Dec). Per Hour: "Would it be possible to add a manual setting for items to specify which price source should be used?" (4 Dec). ForeverGold: "Is there a way to set an item's price manually" (5 Dec, before v1.16). URLs: https://www.curseforge.com/wow/addons/{moneylooter,lootify,per-hour,forevergold}/comments
- Confidence: High. This corrects round 1 (r1#C7), which treated this as unserved. It is served, but only by Kiwi (buried in nested right-click menus) and ForeverGold (coin ledger first, loot value second).

### C5. MoneyLooter's author declined per-item filters as too hard to maintain without a UI and offers per-quality minimum thresholds instead
- Source: MoneyLooter GitHub issue #28 "[FEATURE] Vendor only price option / blacklist" — https://github.com/will0w7/MoneyLooter/issues/28 ; MoneyLooter page https://www.curseforge.com/wow/addons/moneylooter
- Tier: 1   Data period: Aug 2025; page Dec 2026
- Evidence: owner: "There are filters for each quality but not for each items (that would be really hard for the user to maintain without an extra UI)." Page: "Minimum prices: One threshold per quality (Poor through Epic)"; "Force disenchant value: One toggle per quality".
- Also supported by: MoneyLooter comment, 8 Dec: "is it possible to force vendor prices for gear and use ah prices for everything else?"
- Confidence: High. A good per-item value-rules UI is the hard part. Implementing it is easy.

### C6. Conversion-aware valuation (disenchant results, mote→primal, crafted items net of materials) is requested across addons, and I found no tracker that offers it
- Source: comments — Kiwi Farm (8 Jul 2026, 30 Mar 2026), MoneyLooter (20 Aug 2026), Yield (6 and 8 Dec 2026)
- Tier: 3   Data period: Mar–Dec 2026
- Evidence: Kiwi: "If i Farm Motes of any Element, then it Counts the Mote but it adds the Primal Value also when i convert 10 Motes into one Primal and dont substackt the Value of the Mote. So it Counte the value double." MoneyLooter: "when i disenchant an item, both the item and the result of it (shards, etc.) are counted in the GPH. Could you fix it ?" Yield: see C2.
- Also supported by: the closest existing handling covers sales, not conversions. ForeverGold: "Selling loot to a vendor mid-run is not counted twice" (v1.16 changelog). Haul: "returned auction items are never counted as new income" (https://www.curseforge.com/wow/addons/haul-gold-per-hour-farm-session-tracker).
- Confidence: Medium. The absence is inferred from pages, changelogs and Kiwi's source; I did not read every tracker's code.

### C7. Spending/net GPH exists in mid-tier Forever trackers, not in the leaders. Per Hour deducts consumables, repairs and flights. Time-Is-Money shows the live run net after repairs
- Source: Per Hour — https://www.curseforge.com/wow/addons/per-hour (MIT, 68,804 DL multi; Forever-only files 24,656 DL) ; Time-Is-Money — https://www.curseforge.com/wow/addons/timeismoney ; GoldPerHour Forever — https://www.curseforge.com/wow/addons/goldperhour-forever
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Per Hour: "Expenses: used consumables, items handed in for quests, personal repairs and paid flights. Excluded: trades, mail, purchases, bank transfers and vendor-sale receipts. Selling loot doesn't count it twice." Time-Is-Money: "a per-source breakdown … shown net after repairs". GoldPerHour: "Cashflow: income and expenses by category (AH, mob and dungeon loot, quests, vendors, repairs, flight paths, trainers, mail, trade)".
- Also supported by: Per Hour request, 4 Dec: "As a Hunter, would it be possible to track arrows and bullets as expenses? Maybe also if i feed my pet". None of the pages for Yield, GoldScout, Blackthornes Farmer, Kiwi, MoneyLooter, Lootify or LootAppraiser mentions spending deduction.
- Confidence: High. This corrects r1's matrix row "no popular tracker shows net session GPH": Per Hour does, but it is mid-tier.

### C8. ForeverGold (135,863 DL, Forever-only) leads Forever gold ledgers. It counts only realised coin, and its raw-coin GPH drew complaints until it added AH-valued loot as a separate "potential" figure
- Source: https://www.curseforge.com/wow/addons/forevergold ; comments https://www.curseforge.com/wow/addons/forevergold/comments
- Tier: 1 / 3   Data period: Oct–Dec 2026
- Evidence: page: "Every figure is coin you actually gained or spent. Nothing is guessed or valued at market price." and "These are always labelled "potential" and never counted in your gold". Comment (28 Nov): "since it only accounts for raw gold in the gold/h it is quite limiting if you farm materials. Often my Earned, Net and Gold/h is zero even though i make 30g/h with materials." Comment (19 Oct): "seomtimes people put a stupid items at 800g so everytime i loot it they destroy my Gold/hour!" Critic (9 Dec): "Needing to manually enter prices is so laughably bad that this addon functionally serves no purpose."
- Also supported by: Forever-tagged file downloads: Journalator 73,663 (files tagged for 7–8 flavours), Accountant Classic 50,470 (5–6 flavours), ForeverGold 135,859 (Forever only). From the files API.
- Confidence: High. Users want both numbers: realised coin and estimated loot value.

### C9. No tracker found links a farm session's estimated item value to what those items later realised (AH/vendor sale), i.e. "estimate vs actual" per farm
- Source: ForeverGold v1.16.0 changelog (as C4); Time-Is-Money page; Haul page
- Tier: 1   Data period: Dec 2026
- Evidence: ForeverGold: "Realized P/L stays blank for items you never bought on the AH. The addon only reports profit it can prove from your own trades; for farmed stock, Received is your number." Its new Loot view "shows prices for one item and never a total, since most of those items are long sold or used." Time-Is-Money: "Banked totals count realized gold, and the live estimate never mixes into them."
- Also supported by: none
- Confidence: Medium-Low. This is an absence across pages and changelogs. Ledgers record per-item sales, and trackers record per-session loot, but none joins the two.

### C10. Kiwi Farm (GPLv3, michaelsp) has a sizeable Forever user base: its Forever-only files have about 80K downloads, and 2.29-forever got 33,001 between 4 and 9 Dec. It offers 5 price-source families including Goldwright, per-item and per-quality rules, zone/daily stats and quality/price notifications
- Source: files API https://www.curseforge.com/api/v1/mods/350500/files ; KiwiFarm.lua (as C4); page https://www.curseforge.com/wow/addons/kiwifarm
- Tier: 1   Data period: 25 Sep – 9 Dec 2026
- Evidence: files: "2.27-forever" 31,553; "2.29-forever" 33,001; "2.30-forever" 14,710, each tagged with only the Forever version type. Menu strings: "Goldwright: Normal Price", "Specific Items", "Gold by Quality", "Zone Stats", "Daily Stats", "Notifications".
- Also supported by: Forever complaints: "Broken in WoW Forever now … trouble loading any fonts?" (29 Nov); "In wow forever it does not seem to count mobs killed" (18 Nov).
- Confidence: Medium. The downloads are real, but auto-updates inflate them (r1#C2).

### C11. GoldScout (MIT code, 495,481 DL) crowd-sources drop rates. Players share an export through a desktop companion (automatic), a web paste form or a GitHub issue form; submissions are validated, and the data ships in a daily addon release
- Source: GoldScout page https://www.curseforge.com/wow/addons/goldscout ; FAQ https://wowgoldscout.com/faq ; share page https://wowgoldscout.com/share ; issues https://github.com/Alkhara/GoldScout-WoW/issues?q=%22Drop+data+submission%22
- Tier: 1   Data period: 7 Nov – 10 Dec 2026
- Evidence: FAQ: "Only drop data: creature and item IDs, kill and drop counts, levels and where you looted, plus a random ID. … The addon itself never connects to anything; sharing happens through the companion or the share page". Share page: "if some of its drop rates are far off what other players see, it waits for a person to review it". Issue #802 bot reply: "Your export (74 mobs) passed every check and will be included in the next community data update." gh: 44 of 50 issues are titled "Drop data submission".
- Also supported by: the companion also pulls prices. Page: "GoldScout gets Blizzard's hourly auction house snapshot for your realm and faction".
- Confidence: High.

### C12. GoldScout's data is a growing moat: 2,433 contributors, 4,296 mobs with drop rates and 3,930,684 kills recorded. The data is under a proprietary licence that forbids reuse in other addons
- Source: https://wowgoldscout.com/ (homepage, "Last updated December 10, 2026") ; DATA_LICENSE.md — https://github.com/Alkhara/GoldScout-WoW/blob/main/DATA_LICENSE.md
- Tier: 1 (self-reported counts)   Data period: to 10 Dec 2026
- Evidence: "2,433 contributors 4,296 mobs with drop rates 3,930,684 kills recorded"; licence: "you may not … include the Data, or anything derived from it, in another addon, app, website, database, data set, API or service" and "use the Data to build or improve a product or service that competes with GoldScout".
- Also supported by: GoldScout keeps its code in a private addon namespace (`local ADDON_NAME, ns = ...`, Core.lua). A code search for a public API global returned 0 hits, so Kezan can't read its data at runtime either.
- Confidence: High for the licence. Medium for the counts, which are self-reported. Medium for "no public API", based on a code search plus the namespace pattern.

### C13. Other peer-sharing exists on Forever: Gold Forever pools users' AH scans and loot counts through its companion; Gatherer Forever shares gathering nodes over an in-game channel; Blackthornes Farmer imports pasted data from other players
- Source: https://www.curseforge.com/wow/addons/gold-forever ; Gatherer Forever comments https://www.curseforge.com/wow/addons/gatherer-forever/comments ; BT Farmer changelog 1.36.0 (as C3)
- Tier: 1 / 3   Data period: Nov–Dec 2026
- Evidence: Gold Forever: "Uploaded auction scans and loot counts become everyone's prices, without your name". Gatherer author (12 Nov): "Glad people have started to use the node sharing feature too." Another user asks how to stop the "Gathererjournal" chat channel. BT Farmer: "Pasting another player's data no longer freezes the game."
- Also supported by: Yield comment (22 Nov): "What i wanna know is how much money other people have been making so i don't need to bother gathering data to see what is and isn't worth killing".
- Confidence: High. Crowd data is already contested, and GoldScout has the scale lead.

### C14. Blackthornes Farmer's popularity looks like suite and brand bundling plus a very fast release cadence. Its non-gold siblings have similar download counts, and all its addons share one docked window
- Source: https://www.curseforge.com/wow/addons/blackthornes-farmer (author panel) ; BT Farmer changelog (as C3) ; files API https://www.curseforge.com/api/v1/mods/1710618/files
- Tier: 1   Data period: 19 Nov – 10 Dec 2026
- Evidence: author panel: "11 Projects 1.9M Downloads"; Blackthornes Equipment "244.1K", Blackthornes Pets "184.6K", Tradeskills "711.2K", Butler "247.7K". Changelog: "One Window: All your Blackthornes addons share one window." Files: 50 Forever files between 19 Nov and 10 Dec (v1.50.3 through v1.54.1 in three days).
- Also supported by: GoldScout also publishes daily (50 files, 20 Nov – 10 Dec), because its data ships in releases.
- Confidence: Medium. The bundling explanation is my inference from the parallel download counts. Comments are disabled for both, so there is no direct user testimony.

### C15. By per-release downloads, the leaders' active Forever bases look similar in size (roughly 10–30K updaters each), far closer than lifetime totals suggest
- Source: files API for each project (`/api/v1/mods/<id>/files`), 10 Dec 2026
- Tier: 1 (data) / inference   Data period: 1–10 Dec 2026
- Evidence: Yield 0.8.6 (7 Dec): 16,746. GoldScout v0.12.85 (9 Dec): 16,595. BT Farmer v1.53.0 (9 Dec): 13,627. Kiwi 2.30-forever (9 Dec): 14,710. ForeverGold v1.18.0 (8 Dec): 12,172. Per Hour v2.4.0 (6 Dec): 5,194. Haul 2026.12.01.1: 1,524. Lootify 1.0.5: 349. Gold Forever 0.25.2: 408.
- Also supported by: none
- Confidence: Low. Files that overlap and auto-updates make this only ordinal. Still, "557K vs 74K" overstates BT Farmer's lead over Yield.

### C16. LootAppraiser Reloaded's Forever file (3.5.3, 13 Nov, shared with 5 other flavours) is a stale-ish legacy port. It offers quality filter, vendor pricing for soulbound/grey, a gold alert, and auto-sell/auto-repair, but no session history or zone stats
- Source: https://www.curseforge.com/wow/addons/lootappraiser-reloaded ; comments
- Tier: 1 / 3   Data period: 13 Nov – 27 Nov 2026
- Evidence: "Support for Soulbound and Gray items leveraging Vendor Sell pricing"; "Audible gold alert threshold"; "Auto-sell gray items (opt-in)"; "Auto-repairing (opt-in)". Comments: "attempt to concatenate field 'WOW_TOKEN' (a nil value)" (13 Nov); "the gray vendor sale stay at 0 even if i loot one grey item" (27 Nov).
- Also supported by: Lootify presents itself as a Forever rebuild: "draws heavy inspiration from the retail LootAppraiser addon"
- Confidence: High.

### C17. Trackers that add panels to the AH, mailbox or profession windows draw complaints. Users prefer passive trackers
- Source: comments — Gatherer Forever (9, 21 and 25 Nov), Gathering (20 Nov), Gold Forever (20 Nov, 4 Dec), Per Hour GitHub #22
- Tier: 3   Data period: Nov–Dec 2026
- Evidence: Gatherer: "This addon noticeably lags auction house. Please give us option to skip AH scanning." Gathering: "Gathering "scan prices" button blocks purchase button." Gold Forever: "there is a window from this addon blocking that switch". Per Hour #22: "Opening the auction house drops FPS: every item-data event rescans all bags" (https://github.com/eavidaze/wow-addon-per-hour/issues/22).
- Also supported by: MoneyLooter: "turn off your 'sell junk' feature i have an addon i already use for that" (5 Dec).
- Confidence: Medium. This supports Kezan's no-AH-scan principle, and suggests making auto-sell optional or skipping it.

### C18. Forever's 20 Nov client update broke character/realm keying in ledgers. Forever has no realm list, so trackers key by ruleset and region (and users ask for faction splits)
- Source: ForeverGold comments (20 Nov, several); Accountant Classic page https://www.curseforge.com/wow/addons/accountant-classic and issue #11 https://github.com/arithmandar/Accountant-Classic/issues/11 ; GoldScout issue #329
- Tier: 1 / 3   Data period: 20 Nov – 10 Dec 2026
- Evidence: ForeverGold user: "Suspect the recent client changes to `GetRealmName()` may be preventing character key identification." Accountant: "On WoW Forever, the game has no realm list and character names are unique per region. Characters are therefore saved under their ruleset and region, for example "PvE (US)"". GoldScout #329: "Tooltips show only manual scans on servers with region-wide unique names (empty realm name)". ForeverGold (27 Nov): "It's grouping total gold for Horde and Alliance."
- Also supported by: none
- Confidence: High. This is a concrete design constraint for Kezan's cross-character feature.

### C19. Other recurring small requests: kills/h next to GPH, grouped loot lists, session recovery after a disconnect, idle-based pause, compact-view controls, colourblind coin letters
- Source: comments — ForeverGold (10 Dec), MoneyLooter (3 and 7 Dec), Yield (24 Nov, 3 and 5 Dec, 30 Nov); Accountant Classic issue #26 https://github.com/arithmandar/Accountant-Classic/issues/26
- Tier: 3   Data period: Nov–Dec 2026
- Evidence: ForeverGold: "add a mob count when im farming … 55 kills, 72g/hour". MoneyLooter: "just say 264x Blindweed". Accountant #26: "any disconnect because of server hiccups … clear out the current session data". Yield: "can it work backwards from idle time when there has been no kills".
- Also supported by: Yield 0.8.3/0.8.4 already ship idle pause, pause/reset buttons and g/s/c letters. Kiwi has "Start/Resume session on Login". Per Hour: "After a normal logout, your session returns paused".
- Confidence: Medium. These are table stakes, not differentiators.

## Feature matrix (Forever, 10 Dec 2026)
Legend: Y = yes; ~ = partial or approximate; – = not found on page/changelog/code; ? = unverified. AN = Auctionator, TSM = TradeSkillMaster, V = vendor. DL = CurseForge total (multi = spans flavours). Sources: project pages, plus changelogs and code where cited above.

| | Yield | GoldScout | BT Farmer | Kiwi Farm | MoneyLooter | Lootify | Haul | LootAppraiser R | Per Hour | ForeverGold (ledger) | Journalator / Accountant (ledgers) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| DL / licence / last update | 74K MIT 7 Dec | 495K MIT code + proprietary data, 10 Dec | 557K ARR 10 Dec | 1.64M multi (Forever ~80K) GPLv3 9 Dec | 332K multi MIT 2 Dec | 2.3K ARR 9 Dec | 5.4K ARR 1 Dec | 809K multi CC4.0 13 Nov | 69K multi (Forever 25K) MIT 6 Dec | 136K ARR 10 Dec | 782K / 1.0M multi; MIT / GPLv2 |
| Price sources | AN, TSM (6 kinds), V | own AH scan + companion Blizzard snapshot, regional estimates | V, TSM, AN, BT Tradeskills scans | AN, TSM, Aux, RECrystallize, Goldwright, V, user | TSM, AN, Auctioneer, Oribos, REC (one, no fallback) | AN, V | AN, TSM, V | AN, Oribos, TSM | TSM DBMarket→AN→V | V, own last sale; AN "potential" | n/a (realised only) |
| Greys at vendor | ? (AH cut, vendor floor) | n/a | Y | Y (per-quality default V) | Y | requested (5 Dec) | Y | Y | Y | Y | n/a |
| Soulbound/BoP at vendor | Y (BoP DE only with Enchanting) | – | ~ | per quality | per quality threshold | – | Y | Y | – | – | n/a |
| BoE gear rule | "Gear at vendor" option | – | TSM BoE source | per quality | per-quality min + DE | – | – | quality filter | – | – | n/a |
| Manual per-item price | – | – | – | Y | – (declined, C5) | requested | "adjustable" (page) | – | requested | Y (v1.16) | n/a |
| Ignore/exclude list | Y + vendor-only list | – | Exclude Rarity | per item | Scrap junk integration | – | Y (click to exclude) | quality filter | uncheck type per session | Y (exclude ≤200) | category monitors |
| Outlier handling | manual remove, steady early GPH, 7-day stale→V | "few listed" warning | Stats ignore odd prices | – | EMA smoothing | – | – | – | – | labelled "potential" | n/a |
| Net of spending | – | – | – | – | – | – | vendor/mail spend | – | Y (consumables, repairs, flights) | coin net | Y (ledger) |
| Group loot | ~ opt-in approx | – | your coin share | – | – | separate tab | – | – | – | – | n/a |
| Conversion (DE/craft/motes) | DE value option; crafted double-counts | – | – | DE price source; motes double (C6) | DE value; double count reported | – | – | – | – | – | – |
| Session history / compare | Y, compare 2, CSV | hunt history (last 5) | Stats tab per session | session/daily/total | – | Y + personal bests | save/merge | – | Y, compare, cross-char | runs | periods |
| Per-zone / farm stats | Y + world map | crowd Farm tab | Grind/Rankings | Zone Stats | – | top GPH zone | – | – | – | GPH by zone/dungeon | Accountant zone breakdown |
| Goals | Y | – | item goals + arrow | – | – | Y | – | – | – | gold goal | – |
| Valuable-drop alerts | Y (6 tiers) | – | – | Y (quality/price, chat) | – | Y | – | Y | – | loot toast | – |
| Cross-character | History sums all | per char | – | profile per char | – | – | – | – | Y | Y (per ruleset) | Y |
| LDB/Titan | Y | – | – | launcher only | – | Y | template bar | – | – | asked (22 Nov) | Accountant Y |
| Auto-sell junk | – | – | Butler (separate addon) | – | Y (sell button) | Y | – | Y | – | – | – |
| Sales accounting | – | – | – | – | – | – | mail gold | – | excluded by design | Y (AH P/L, ROI) | Y |
| UI style | full / medium / compact bar, skinnable | tabs + Hunt panel | one shared Blackthornes window | small text window | list window | modern stream | custom template bar | classic list | Focused/Extended/Full | finance dashboard | tabbed ledger |
| Crowd/shared data | – | Y (moat, C12) | paste import | – | – | – | website sync (GEC Uplink) | – | – | – | – |

## Kezan "later" list against the field
- **Standard (don't lead with these; build only for parity):** TSM price source (8+ trackers); per-zone comparison (Yield map, ForeverGold, BT Farmer, Kiwi, Lootify, Gatherer, Time-Is-Money); LDB feed (Yield, Lootify, Gathering, Accountant); tooltip values (saturated, r1#C11); cross-character totals (Yield, Per Hour, ForeverGold, Accountant, GoldPerHour); crafting/flipping helpers (saturated, r1#C13). Vendor auto-sell is common and has drawn "duplicate feature" complaints (C17).
- **Present but rare among leaders:** spending/net GPH (mid-tier only, C7); mail/AH sales accounting inside a farm tracker (ledgers have it, trackers don't, C8); fixed per-item price (Kiwi, ForeverGold only, C4); stale-price marking (Yield 7-day rule, Forever Ledger days-of-scans).
- **"GPH without the biggest drop" (automatic):** not found. The closest are Yield's manual "Remove a loot" and steady early GPH, BT Farmer's Stats outlier filter, and MoneyLooter's EMA smoothing.
- **Requested and not offered by anyone found:** conversion-aware valuation (C6); estimate-vs-realised per farm (C9); an accurate duo/party combined total (C3); ammo and pet food as expenses (C7); a per-item value-rules UI good enough that a maintainer will support it (C5). Shared drop/price data is wanted (C13), but GoldScout owns it (C12).

## Contradictions
- **Round 1 vs this round on manual price override and net GPH:** r1#C7/C9 called these gaps. Kiwi and ForeverGold do offer overrides (C4), and Per Hour, Time-Is-Money and GoldPerHour offer net (C7). They remain absent from Yield, GoldScout and BT Farmer.
- **GoldScout licence:** CurseForge says "MIT License". GitHub's API reports NOASSERTION because the repo also carries a proprietary DATA_LICENSE. Both are true: the code is MIT and the data is proprietary.
- **Popularity:** lifetime totals make BT Farmer and GoldScout look 7× Yield, while per-release downloads look comparable (C15). Release cadence explains most of the gap.

## Gaps and leads
- Comments are disabled for GoldScout, Blackthornes (Discord only), Journalator (Discord) and Auctionator, so no user voice was available for the top two except GoldScout's GitHub. Discord was not read.
- The comments API returned only top-level comments (`page=` works; `index=` is ignored). Author replies inside threads were mostly not retrievable, so "author plans X" is unknown except where an author posted top-level (WolfyAddons, Iveilos).
- Yield has no public repo, so its exclusion and valuation logic was read from the changelog only. Haul's "adjustable" per-item value is from its page, not verified in code.
- The files API returned at most 50 files (pagination via `index` was ignored), so GoldScout and BT Farmer Forever totals from files are partial. Use the project-page totals.
- Not covered in depth: Gathering (2.6M multi; minimal own-scan GPH bar), Grind Tracker, Gatherer Forever and Forever Profiteer's session features. r1 covers Forever Profiteer.
- Lead: ask whether Auctionator's API exposes per-AH (Blackwater vs faction) prices. This is relevant to the valuation-trust angle (r1#C12).

## Sources consulted but not used
- https://goblineng.co/vote — Haul's feature-vote board; every item shows "0 votes · 0 voters", so there is no demand signal.
- https://www.curseforge.com/wow/addons/goblin-terminal — single 1.0.0 release, 2 Oct (already in r1#C17).
- https://github.com/Auctionator/Journalator/issues — Forever-support requests #128/#131 (Sep–Oct) predate the Forever file; not material.
