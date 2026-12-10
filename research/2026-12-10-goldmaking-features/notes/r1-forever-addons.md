# Sub-question 2: gold-relevant addon landscape on WoW: Forever, as of 2026-12-10

## Summary
I read the CurseForge project pages directly (raw HTML via curl, 10 Dec 2026) for about 75 addons that ship a Forever file, and pulled recent comments for about 30 of them from CurseForge's public comments endpoint. Forever's gold-addon market is crowded, not empty. There are at least 25 Forever-flavoured farm/GPH trackers, at least 15 AH tools, and at least 12 independent price-data services, usually a desktop companion app or a daily data addon. Farm/GPH tracking, tooltip prices, crafting profit, AH posting/sniping, mail, junk selling and alt inventory are all served by maintained addons, often by several. By Forever-only download counts, the biggest gold addons are profession tools (SkillUp Forever 4.9M, Mastercraft 2.6M), Blackthornes Tradeskills (711K), Blackthornes Farmer (557K) and GoldScout (494K). Gold Forever, which the 27 Nov note called the "closest competitor", has only 2,202 downloads, and every issue on its tracker was filed by its own developer. Yield (74K, MIT) is the closest functional match to Kezan's current tracker, and its comments carry concrete unmet requests. The gaps that recur across trackers are mostly about trusting the valuation: one-off price overrides, vendor-only pricing for greys/BoP/gear, AH-price outliers inflating GPH, and conversions (motes→primals, disenchants, crafted items) counted twice or not at all. Also recurring are group/party loot, plus secret-value Lua errors in older ports. Confidence: High on the per-addon facts (read first-hand). Medium on demand interpretation, because CurseForge totals include repeat downloads and multi-flavour counts are not Forever-only. Not resolved: Wago/WowUp-only addons, Reddit sentiment (Reddit blocked automated fetches), and TSM's Forever price-data status.

## Claims

### C1. CurseForge has a dedicated "Forever" flavour filter (gameVersionTypeId 88568). With it, Auction & Economy returns 2,336 projects and a "gold" text search returns 1,334
- Source: CurseForge search, Auction & Economy + Forever filter — https://www.curseforge.com/wow/search?class=addons&page=1&pageSize=50&sortBy=relevancy&categories=auction-economy&gameVersionTypeId=88568 ; "gold" search — https://www.curseforge.com/wow/search?class=addons&page=1&pageSize=50&sortBy=relevancy&search=gold&gameVersionTypeId=88568
- Tier: 1   Data period: 10 Dec 2026
- Evidence: (from filter list) "Forever | 88568"; (from results header) 2,336 projects / 1,334 projects. Read via WebFetch summariser, not raw HTML.
- Also supported by: none
- Confidence: Medium. The counts likely include multi-flavour Retail/Classic addons that merely tag Forever. Download/name pairing in the summarised listing was misaligned in places (e.g. it gave Yield 2.5M), so every per-addon number below comes from the project page itself.

### C2. CurseForge "total downloads" include repeat downloads, so totals overstate distinct users
- Source: "New Author Dashboard…" — CurseForge blog, 2 Jul 2026 — https://blog.curseforge.com/new-author-dashboard/
- Tier: 1   Data period: 2026
- Evidence: "Total downloads show overall activity, including repeat downloads." / "Unique downloads give a clearer view of individual user reach."
- Also supported by: none
- Confidence: High for the definition. My inference, not a sourced claim: addons that publish daily or several times a week accumulate counts faster. Examples: GoldScout v0.12.86, Blackthornes Tradeskills v1.71.0, Goldwright Data with a new file daily. Treat counts as ordinal signals only.

### C3. The largest Forever-only gold-relevant addons by downloads are profession/crafting and "advice" tools, not farm trackers
- Source: CurseForge project pages, fetched 10 Dec 2026: https://www.curseforge.com/wow/addons/skillup-forever , /mastercraft , /cheap-upgrades , /blackthornes-tradeskills , /blackthornes-farmer , /goldscout , /auctioneer-forever , /waylaidcost , /blackthornes-butler , /foreverforge-auction , /foreverartisan , /forevergold , /forevermail , /yield
- Tier: 1   Data period: lifetime to 10 Dec 2026 (projects created about Sep–Nov 2026)
- Evidence: (Downloads field) SkillUp Forever "4,890,173"; Mastercraft Forever "2,619,670"; Cheap Upgrades "1,351,275"; Blackthornes Tradeskills "711,230"; Blackthornes Farmer "557,543"; GoldScout "493,738"; Auctioneer (Forever) "375,727"; WaylaidCost "269,910"; Blackthornes Butler "247,713"; ForeverForge Auction "184,933" (via WebFetch); ForeverArtisan "142,947"; ForeverGold "135,863"; ForeverMail "107,043"; Yield "74,306".
- Also supported by: none
- Confidence: High for the numbers. Medium for "demand" (see C2).

### C4. Gold Forever (/gf) has a broad feature set but very low adoption: 2,202 downloads, All Rights Reserved and source-available, last update 4 Dec 2026. All 25 open GitHub issues were filed by the developer
- Source: https://www.curseforge.com/wow/addons/gold-forever ; GitHub `gold-forever/addon` (gh api + gh issue list, 10 Dec 2026)
- Tier: 1   Data period: 10 Dec 2026
- Evidence: "Downloads 2,202 … License All Rights Reserved … Flavors Retail Forever"; features: "Prices in every tooltip … Auction house panel: scan, then sell … cancel what is undercut … Gold per hour while you farm: a one-line HUD … Crafts that pay … craft queue … Mail in one press … Alerts for big drops, rares". Source link text: "github.com/gold-forever/addon (source-available, all rights reserved)". gh: `open_issues=25 pushed=2026-12-10`, licence NOASSERTION. Every listed issue author is `magnusev`.
- Also supported by: CurseForge comments (4): a profession-window popup and a mailbox overlay blocking UI ("there is a window from this addon blocking that switch").
- Confidence: High. Its roadmap issues overlap Kezan's list: #98 per-line tooltip toggles, #94 sale sound, #96 bags-full least-valuable marker, #99 "best farm at your level changed".

### C5. Yield (/yld) is the closest functional match to Kezan's tracker and already covers session history, per-zone comparison, Auctionator pricing, AFK-pausing clock, outlier removal, LDB feed and multi-character totals. MIT, 74,306 downloads, 0.8.6 on 7 Dec 2026
- Source: https://www.curseforge.com/wow/addons/yield
- Tier: 1   Data period: 10 Dec 2026
- Evidence: "License MIT License"; "Zone and subzone filters, and world map stats"; "Item values from Auctionator, falling back to the vendor price. AH prices count after the 5% cut"; "Right-click an outlier drop … to take it out"; "compare two side by side, rename or delete them, and export to CSV. History can add up all your characters"; "a LibDataBroker feed"; "Steady early gold/h".
- Also supported by: none. There is no public source repo linked: "Feedback and bug reports are welcome in the comments."
- Confidence: High. Not in Yield's feature list: spending/net GPH, AH/mail sales accounting, tooltip values for bag items, vendor auto-sell, crafting.

### C6. Yield users are asking for: crafted-item value net of materials, an AH-price blacklist (vendor-only for some items), disenchant de-duplication, group-loot tracking, a total-loot-value display, controls in the compact view, and TSM price fixes
- Source: CurseForge comments API for Yield (project 1722333) — https://www.curseforge.com/api/v1/mods/1722333/comments?pageSize=50&index=0 (rendered at https://www.curseforge.com/wow/addons/yield/comments)
- Tier: 3 (user comments)   Data period: 22 Nov – 8 Dec 2026
- Evidence: "BUG: The "Crafted items" gold per hour is wrong, it is NOT deducting the crafted material cost" (8 Dec); "is it possible we can have an excluded from AH pricing blacklist? … people will AH the food for 60s when it vendors for 2s" (7 Dec); "if i disenchant an item that i picked up will it know to remove the previous value" (6 Dec); "I really miss the ability to track all group loot" (28 Nov); "Fix to pick up TSM prices: diff …" (25 Nov); "AUTO DOESNT DETECT AUCTIONATOR INSTALLED" (22 Nov).
- Also supported by: C7
- Confidence: Medium. These are individual requests, but they recur across addons.

### C7. The same valuation-trust complaints appear on other Forever farm trackers: AH listings for greys or unsellable items inflate GPH, and users want per-item price overrides and vendor-only rules
- Source: comments APIs — Lootify (1737999), MoneyLooter (1098459), ForeverGold (1721260), Kiwi Farm — https://www.curseforge.com/api/v1/mods/<id>/comments
- Tier: 3   Data period: Nov–Dec 2026
- Evidence: Lootify: "no one's buying 50 grey watches for 3g ea, and when market resets happen during a scan … throws everything way out of wack" (8 Dec); "can you make it so all grey items can only contribute at vendor price?" (5 Dec). MoneyLooter: "Is there a way to set a fixed price for one item? Mote of Unstable Magic shows at 20s, but it can't be sold on the AH anymore" (7 Dec); "force vendor prices for gear and use ah prices for everything else?" (8 Dec). ForeverGold: "Is there a way to set an item's price manually" (5 Dec). Kiwi Farm (pre-Forever, Mar 2026): motes then primals counted twice.
- Also supported by: Blackthornes Farmer already advertises "Grey items always count at vendor price" (https://www.curseforge.com/wow/addons/blackthornes-farmer).
- Confidence: Medium. Consistent across 4+ independent addons.

### C8. Several Forever ports throw "secret value" taint errors on loot/money paths
- Source: comments — Lootify, MoneyLooter, Gold Capped
- Tier: 3   Data period: 25 Nov – 8 Dec 2026
- Evidence: Lootify "19986x Lootify/main.lua:1007: attempt to perform boolean test on a secret boolean value … event="PLAYER_FLAGS_CHANGED"" (8 Dec); MoneyLooter "220x attempt to perform string conversion on a secret string value (execution tainted by 'MoneyLooter')" (28 Nov); Gold Capped "attempt to compare local 'oldR' (a secret number value, while execution tainted by 'GoldCapped')" (25 Nov). Yield: "[ADDON_ACTION_FORBIDDEN] AddOn 'Yield' tried to call the protected function 'IsUserOAuthed()'" (30 Nov).
- Also supported by: none
- Confidence: Medium. Relevant to sub-question 4; the PLAYER_FLAGS_CHANGED/AFK path is a concrete hazard for an AFK-pause feature.

### C9. Spending/net-GPH and AH/mail income accounting on Forever are covered by ForeverGold (135,863 DL, updated 10 Dec), Journalator (Forever flavour, MIT), Midas "Trades", Time-Is-Money, Haul and smaller session trackers
- Source: https://www.curseforge.com/wow/addons/forevergold ; /journalator ; /midas ; /timeismoney ; /haul-gold-per-hour-farm-session-tracker ; /sakal-venture-co-gold ; /foreversessiongold ; /goldperhour-forever
- Tier: 1   Data period: 10 Dec 2026
- Evidence: ForeverGold: "where every gold came from and where it went, your gold per hour while farming and in dungeons, and the real profit on your Auction House trades"; "Income & Spending — every gold change by source, zone, character and day". Journalator: "keeps track of all your sales and postings on the Auction House, sales and purchases with vendors … quest rewards, item drops and mails" (Flavors include Forever; v173, 7 Dec). Midas: "Trades – reads your auction mail and keeps a profit/loss ledger". Haul: "Mail gold is tracked as its own category — returned auction items are never counted as new income". Sakal VCG: "separating raw income from hidden expenses like repair bills, flight paths, and auction deposits" (30 downloads, last update 6 Nov).
- Also supported by: ForeverGold critic (9 Dec): "Needing to manually enter prices is so laughably bad that this addon functionally serves no purpose"; ForeverGold values only realised coin ("Nothing is guessed or valued at market price").
- Confidence: High that it is covered. One gap: no tracker found ties realised net coin (ForeverGold/Journalator style) to farm-session loot value (Yield style) in one session view. Haul and Time-Is-Money come closest (Time-Is-Money: "Gold you've actually banked … Kept completely separate from the live estimate").

### C10. Per-zone/farm-spot guidance is crowded: Yield (zone/subzone + map), GoldScout (community drop rates, Farm tab), Blackthornes Farmer (/farm search, Grind tab), GoldFarmSpots (198 map spots), Farmin' Forever, Plunder Per Hour (heatmaps), Time-Is-Money, GoldSpots, Forever Profiteer routes
- Source: https://www.curseforge.com/wow/addons/goldscout ; /blackthornes-farmer ; /goldfarmspots ; /farmin-forever ; /plunder-per-hour ; /forever-profiteer
- Tier: 1   Data period: 10 Dec 2026
- Evidence: GoldScout: "Farms ranked by estimated gold per hour for your character: mobs with valuable drops, using real drop rates from players"; Blackthornes Farmer: "/farm wool cloth lists every mob that drops Wool Cloth, nearest first, with its level, drop rate and worth per kill"; GoldFarmSpots: "198 farming spots from level 10 to 60, each with its g[old/hour]"; Plunder Per Hour: "a Farm Ledger and heatmaps to compare your farming spots"; Forever Profiteer: "New in 0.6: gathering routes (beta)".
- Also supported by: none
- Confidence: High. Community/crowdsourced drop rates (GoldScout, Forever Profiteer) need an external companion app, which an addon alone cannot do.

### C11. Forever has at least 12 independent price-data sources besides Auctionator/TSM, most via an out-of-game companion app or a daily data addon
- Source: https://www.curseforge.com/wow/addons/goldwright-data ; /goldscout ; /forever-profiteer ; /gold-forever ; /goldcap-gg ; /auxforever ; /ahledger ; /midas ; /auctiongoblin ; /goldcraftforever ; /oribos-exchange
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Goldwright Data: "A new file comes out every day, with prices from every WoW Forever region (US, EU, KR, TW)"; GoldScout: "GoldScout gets Blizzard's hourly auction house snapshot for your realm and faction, plus the Blackwater (goblin) auction house"; Forever Profiteer: "hourly prices from every WoW Forever auction house in the US, EU, Korea and Taiwan (each faction's AH and Blackwater)"; AHledger: "The prices come from players' own scans, shared through ahledger.com"; Midas: "Full scan (server limit: about one every 15 minutes)"; AuctionGoblin: "Prices are refreshed once a day with addon updates" (search snippet). Oribos Exchange lists Flavors "Retail Forever", but its description does not mention Forever.
- Also supported by: none
- Confidence: High that they exist. Unverified: Oribos's actual Forever data content. GoldScout's claim implies Blizzard publishes Forever AH snapshots via its API (hand-off to sub-question 4).

### C12. Forever has three auction houses (Alliance, Horde, neutral "Blackwater"), and several addons price per AH. Single-AH pricing is a reported bug
- Source: https://www.curseforge.com/wow/addons/forever-profiteer ; /goldcraftforever ; GoldCap.gg comments (project 1668448)
- Tier: 1 (addon pages) / 3 (comment)   Data period: Dec 2026
- Evidence: Forever Profiteer: "using prices from the auction house you're actually standing at, Blackwater included"; GoldCraftForever: "across all three WoW Forever auction houses"; GoldCap.gg comment (3 Dec): "Does not account for the Blackwater Auctioneers now available at the Azeroth Commerce Authority."
- Also supported by: Forever Ledger "A Booty Bay view compares the neutral auction house with yours"
- Confidence: Medium. Kezan should check whether Auctionator's API returns per-AH prices (sub-question 4).

### C13. Crafting profit/queue on Forever is well served: Blackthornes Tradeskills (711K, queue→buy→craft→post), SkillUp Forever (4.9M, LGPLv3), Mastercraft (2.6M), ForeverArtisan (143K), Goldsmith, Gold Forever, GoldScout Craft tab, Forever Profiteer, Gold Matters, GoldCraftForever, Auctionator's crafting view, TSM
- Source: https://www.curseforge.com/wow/addons/blackthornes-tradeskills ; /skillup-forever ; /mastercraft ; /foreverartisan ; /goldsmith-crafting-profit-planner ; /auctionator
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Blackthornes Tradeskills: "it works out what each craft costs to make and what it sells for … queue them, buy what you need, craft them and post them, all from one window"; SkillUp Forever: "Skill-up chances, recipe costs, levelling routes and shopping lists"; Auctionator: "Crafting views show the cost of reagents and profits".
- Also supported by: Forever Ledger comment (6 Dec): "massive performance issues … stuttering every ~5s … when profession tab is open"; Goldsmith comment: "changed profession, addon cant recognize it".
- Confidence: High. Kezan has no differentiation room here.

### C14. AH posting/cancel/shopping/sniping is served by Auctionator (Forever file, 227.8M DL total, updated 7 Dec), TSM (v4.15.12, 4 Dec), Auctioneer (Forever), auxForever, ForeverForge Auction, Forever Ledger, Forever Profiteer, Countinghouse, Midas, Goldwright, Gold Matters and GoldCap.gg. The sniper/scan addons report recurring breakage
- Source: https://www.curseforge.com/wow/addons/auctionator ; /tradeskill-master ; /auctioneer-forever ; /auxforever ; /foreverforge-auction ; /countinghouse ; comment APIs
- Tier: 1 (pages) / 3 (comments)   Data period: 10 Dec 2026
- Evidence: Auctionator "Downloads 227,767,927 … Flavors Retail Forever …"; TSM "v4.15.12 … Dec 4, 2026", Flavors include Forever. Countinghouse: "about 79,000 listings of 2,100 items on the beta realm, in around 20 seconds". Comments: ForeverForge "Sniper isn't not purchasing anything anymore" (7 Dec); auxForever "the scan process takes over 10 minutes and times out" (5 Dec), "Sniper … Says 'needs 3 days of Full scans'" (8 Dec); Auctioneer "BeanCounter does not appear to be recording failed auctions" (7 Dec), "No replication event within 45 seconds" (1 Dec).
- Also supported by: none
- Confidence: High. Out of scope for Kezan by design (it does not scan the AH).

### C15. Mail: Postal (original) has no Forever file, but ForeverMail (107,043 DL, updated 9 Dec) and Postal Forever (37,207 DL, 30 Nov) fill the gap. Gold Forever, Forever Profiteer and Gold Capped also add AH-mail collection
- Source: https://www.curseforge.com/wow/addons/forevermail ; /postal-forever ; Rankedboost, 9–10 Nov 2026 — https://rankedboost.com/world-of-warcraft/forever/addons/gold-professions/
- Tier: 1 / 3   Data period: Nov–Dec 2026
- Evidence: ForeverMail: "Open All collection with safety checks … Auction House mail recognition … Mailing Rules"; Rankedboost: Postal "No Forever file", "Updated for Retail only".
- Also supported by: ForeverMail comment (3 Dec): "This addon hogs memory … fps drop massively in cities".
- Confidence: High.

### C16. Junk selling and alt inventory are covered by long-standing addons with Forever files: Scrap (34.4M, 3 Dec), Leatrix Plus (9 Dec), Extended Vendor Forever, Syndicator/Baganator (8 Dec). GatherMate2 (Forever flavour, 13 Nov) covers node maps
- Source: https://www.curseforge.com/wow/addons/scrap ; /leatrix-plus ; /syndicator ; /baganator ; /gathermate2 ; /extended-vendor-forever
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Syndicator: "keep track of, search for and show in tooltips where your items are in all your characters bags, banks, mail, and auctions, also … all your gold and currencies"; GatherMate2: "This is the Retail and Forever version of GatherMate2".
- Also supported by: Rankedboost: GatherMate2_Data "was not built for WoW Forever"; Extended Vendor Forever comment: "has been blocked from an action only available to the Blizzard UI" (9 Nov).
- Confidence: High.

### C17. Several named addons are low-traction or stale: Goblin Terminal (490 DL, single release 2 Oct 2026, GPLv3), Sakal Venture Co. Gold (30 DL, 6 Nov), Hyperspawn (Forever tag but last update 13 Oct), ForeverLooter (12 Oct), GoldGuideForever (276 DL, 9 Nov), Forever Gold Goals (107 DL, 9 Nov)
- Source: corresponding CurseForge pages (/goblin-terminal, /sakal-venture-co-gold, /hyperspawn, /foreverlooter, /goldguideforever, /forever-gold-goals)
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Goblin Terminal "Downloads 490 … Updated 2 months ago … GoblinTerminal-1.0.0.zip … Oct 2, 2026"; a comment (4 Dec) asks "Where is this assist mode" with no reply listed.
- Also supported by: none
- Confidence: High.

### C18. "Bilgewater Trade Co." could not be found on CurseForge
- Source: CurseForge search "bilgewater" with Forever filter — https://www.curseforge.com/wow/search?class=addons&page=1&pageSize=20&sortBy=relevancy&search=bilgewater&gameVersionTypeId=88568
- Tier: 1   Data period: 10 Dec 2026
- Evidence: "1 project found for "bilgewater"": MageWaterTrade (unrelated).
- Also supported by: a web search found nothing either
- Confidence: Low that it exists. It may be on Wago or GitHub only, renamed, or removed. Unverified.

### C19. TSM's Forever price-data status remains unverified. TSM blocks AI/automated access to its site, and third-party guides disagree
- Source: mmonster TSM page, updated 2 Dec 2026 — https://mmonster.co/wow-forever/guides/addons/tradeskillmaster ; Rankedboost (above)
- Tier: 3   Data period: Nov–Dec 2026
- Evidence: mmonster: "Prices in tooltips and the rules come from market data that the TSM Desktop Application delivers" (no specific price sources named; FAQ says "We have not tested it in game yet"). Fetching tradeskillmaster.com news returned: "TradeSkillMaster does not allow AI agents, scripts or other automated tools to access this website."
- Also supported by: a Yield comment posted a patch "to pick up TSM prices", which implies some TSM prices exist for at least one user
- Confidence: Low. Hand-off to sub-question 4.

## Coverage matrix (Forever, 10 Dec 2026)
Downloads are CurseForge totals (see C2); "multi" means the count spans other flavours. "Maint." uses the last-update date: ≤7 days ago = active.

| Feature | Forever addons covering it (DL, last update) | How well served | Gap for Kezan? |
|---|---|---|---|
| Farm/GPH session tracking | Yield 74K 7 Dec; Blackthornes Farmer 557K 10 Dec; Gathering 2.6M multi 8 Dec; Kiwi Farm 1.6M multi 9 Dec; MoneyLooter 332K multi 2 Dec; LootAppraiser Reloaded 809K multi 13 Nov; Gatherer Forever 65K; Per Hour 69K; Grind Tracker 27K; Haul 5.4K; Lootify 2.3K; Gold Forever 2.2K; Plunder Per Hour 309; Farmin' Forever 2.1K; GoldPerHour Forever 3K; Time-Is-Money 786; ForeverSessionGold 969 + about 10 more | Saturated (25+) | Only through better *trust in valuation* (C6, C7) |
| Session history / compare | Yield (compare 2, CSV), Haul (save/merge), Lootify (personal bests), Gatherer (last 20), Per Hour, Blackthornes Farmer stats | Well | Low |
| Per-zone / farm-spot guidance | Yield, GoldScout 494K, Blackthornes Farmer, GoldFarmSpots 4K, Plunder Per Hour, Farmin' Forever, Time-Is-Money, Forever Profiteer routes | Well, and crowdsourced versions use companion apps | Low |
| Tooltip prices | Auctionator, TSM, Goldwright 36K, Countinghouse, AHledger 72K, Midas 40K multi, ForeverForge, Goldmind, GoldScout, Forever Profiteer, Forever Ledger, Gold Forever, GoldCap.gg; mob-value tooltips: Yield, GoldScout, Blackthornes Farmer | Saturated | Avoid, or keep minimal |
| AH posting/cancelling | Auctionator, TSM, Auctioneer (Forever) 376K, auxForever 61K (beta), ForeverForge 185K, Countinghouse, Goldwright, Forever Profiteer, Gold Matters | Well (some bugs) | Out of scope |
| AH shopping/sniping/flips | ForeverForge sniper, auxForever, Forever Ledger (vendor flips, deals), Forever Profiteer (Blackwater flips), GoldScout Flip, GoldCap.gg, Gold Capped, MaxDPS Gold | Well, but sniper bugs reported | Out of scope |
| Sales/expense accounting (AH + mail) | Journalator 782K multi 7 Dec; ForeverGold 136K 10 Dec; Midas Trades; TSM Ledger; Auctioneer BeanCounter (failed-auction bug); Gold Forever ledger; Forever Ledger; AHledger; Time-Is-Money; GoldPerHour Forever; Haul (mail gold) | Well | Medium: unified "farm value + realised coin" view is thin (C9) |
| Net GPH (spending deducted) | Sakal VCG (30 DL, stale), ForeverSessionGold (969), Haul, GoldPerHour Forever, ForeverGold (daily net, not session GPH) | Thin | **Real gap**: no popular tracker shows net session GPH |
| Mail collection/sending | ForeverMail 107K, Postal Forever 37K, Gold Forever, Forever Profiteer, Gold Capped, TSM | Well | Out of scope |
| Crafting profit / queue | Blackthornes Tradeskills 711K, SkillUp Forever 4.9M, Mastercraft 2.6M, ForeverArtisan 143K, Goldsmith 3.7K, GoldScout, Gold Forever, Forever Profiteer, Gold Matters, GoldCraftForever, Auctionator, TSM | Saturated | Avoid; at most count crafted items correctly in GPH (C6) |
| Gathering node maps | GatherMate2 (13 Nov), GatherLite, Gatherer Forever (complaints: lag, hides nodes), Blackthornes Farmer, Forever Profiteer routes, Track Both | Well | Out of scope |
| Junk selling | Scrap 34.4M, Leatrix Plus, Extended Vendor Forever, Lootify, MoneyLooter, Time-Is-Money; Blackthornes Butler advises per item | Saturated | Avoid (users complain about duplicate junk sellers: MoneyLooter comment 5 Dec) |
| Alt/inventory/gold tracking | Syndicator/Baganator, GoldCounter 464K multi, Advanced Gold Tracker, Midas Net Worth, ForeverGold, Aurarium | Well | Low |
| Price data sources | Auctionator scans; TSM (Forever data unverified); Goldwright Data (daily); GoldScout/Forever Profiteer/Gold Forever/GoldCap.gg/auxForever/GoldCraft companions; AHledger/Midas shared scans; AuctionGoblin; Oribos Exchange (Forever tag, unverified) | Fragmented | Integration opportunity (read more than Auctionator/TSM?) |
| Crates/Writs/Merchant's Favor (Forever-specific) | WaylaidCost 270K, MaxDPS Gold, Countinghouse, Craftman's Helper, Waylaid Auction Helper | Well | Out of scope |

Unserved or weakly served requests seen in comments: per-item price override / AH-price blacklist / vendor-only for greys and gear (C7); disenchant and conversion-aware valuation (C6); group/party loot attribution (Yield, Lootify); colourblind g/s/c text (Yield 30 Nov, ForeverGold 5 Dec); mob kills/hour alongside GPH (ForeverGold 10 Dec, MoneyLooter 3 Dec).

## Addon inventory (CurseForge pages, fetched 10 Dec 2026; DL = total downloads)
| Addon | Slash | DL | Last update | Licence | Notes |
|---|---|---|---|---|---|
| Auctionator | – | 227.8M multi | 7 Dec (file 358) | ARR | comments disabled |
| TradeSkillMaster | – | 65.6M multi | 4 Dec (v4.15.12) | ARR | Forever data unverified |
| Gold Forever | /gf | 2,202 | 4 Dec | ARR, source-available | Retail+Forever |
| Yield | /yld | 74,306 | 7 Dec | MIT | 24 comments |
| Forever Ledger | /fl | 16,478 | latest file beta 0.32.1, "2 days ago" | MIT | "pre-release"; "last update removed all my data" (20 Nov) |
| Goblin Terminal | /gt | 490 | 2 Oct | GPLv3 | stale |
| Lootify | /lootify /ly | 2,289 | 9 Dec | ARR | secret-value errors |
| Haul | – | 5,435 | 1 Dec | ARR | Retail+Forever |
| Sakal Venture Co. Gold | /vcg | 30 | 6 Nov | ARR | stale |
| Forever Profiteer | /fp | 43,833 | 9 Dec | ARR | 79 comments; desktop app |
| Midas | /midas | 40,166 multi | 9 Dec | MIT | Classic Era/TBC/Forever |
| Countinghouse | /ch | 1,303 | 3 Dec | MIT | |
| Goldsmith | /gsm | 3,707 | 3 Dec | ARR | Retail+Forever |
| Time-Is-Money | /tim | 786 | 8 Nov | LGPLv3 (CF) / GPL-3.0 (GitHub) | |
| GoldScout | /gscout | 493,738 | 10 Dec | MIT | companion app |
| Blackthornes Farmer / Tradeskills / Butler | /farm /bts /bbutler | 557,543 / 711,230 / 247,713 | 9–10 Dec | ARR | comments disabled |
| ForeverGold (WolfyAddons) | /fg | 135,863 | 10 Dec | ARR | 91 comments |
| ForeverForge Auction | – | 184,933 | 10 Dec | ARR | 246 comments; suite of 10 addons |
| Auctioneer (Forever) | – | 375,727 | 8 Dec | GPLv2 | third-party port |
| auxForever | /aux | 60,582 | 10 Dec (beta) | ARR | 202 comments |
| AHledger | /ahl | 72,279 | 5 Dec | ARR | |
| Goldwright (+Data) | – | 36,398 (+63,695) | 6 Dec (data daily) | ARR | |
| Gold Matters | – | 5,831 | 10 Dec | ARR | |
| GoldCap.gg / Gold Capped | /gc / /gcapped | 30,740 / 10,431 | 9 Dec / 1 Dec | ARR | |
| GoldCraftForever | /gcf | 7,167 | 10 Dec | ARR | |
| MaxDPS.com Gold | /mdg | 1,817 | 9 Dec | MIT | |
| Journalator | /jnr | 781,756 multi | 7 Dec | MIT | |
| ForeverMail / Postal Forever | – | 107,043 / 37,207 | 9 Dec / 30 Nov | ARR | |
| Gathering | /gt /gather | 2,626,111 multi | 8 Dec | ARR | /gt clash with Goblin Terminal, Grind Tracker, Advanced Gold Tracker |
| Kiwi Farm | /kfarm | 1,641,801 multi | 9 Dec | GPLv3 | "Broken in WoW Forever … fonts" (29 Nov) |
| MoneyLooter | /ml | 332,068 multi | 2 Dec | MIT | |
| LootAppraiser Reloaded | /la | 809,037 multi | 13 Nov | CC 4.0 | WOW_TOKEN nil error on Forever (13 Nov) |
| Gatherer Forever | /gatherer | 64,883 | 6 Dec | MIT | |
| SkillUp Forever / Mastercraft / ForeverArtisan | /skillup /mc | 4.89M / 2.62M / 143K | 7–9 Dec | LGPLv3 / ARR / ARR | |

## Contradictions
- **Postal on Forever**: Rankedboost (9–10 Nov) says Postal has "No Forever file". Postal Forever (a different uploader, radmeetsworld) exists with a Forever file. Both are true: the original Postal is absent and a third-party port exists.
- **TSM on Forever**: CurseForge lists the Forever flavour and v4.15.12. Rankedboost says TSM prices come from the desktop app and recommends Auctionator instead; a search snippet of the same page said "Not confirmed". mmonster says "We have not tested it in game yet." Not resolved.
- **Time-Is-Money licence**: the CurseForge page says LGPLv3; the GitHub repo API says GPL-3.0.
- **Listing vs project page downloads**: the summarised CurseForge listing paired Yield with 2.5M and Postal Forever with 69.4K. The project pages say 74,306 and 37,207. Use project pages.
- **Gold Forever as "closest competitor"** (27 Nov note): it is close in features (tooltips + GPH + ledger + craft) but marginal in adoption (2,202 DL). By adoption, Yield and Blackthornes Farmer are closer competitors for the farm tracker, and GoldScout for "what to farm".

## Gaps and leads
- Wago/WowUp-only addons were not enumerated: the Wago category URLs 404'd or exposed no Forever filter to the fetcher.
- Reddit (r/woweconomy, Forever subs) blocked automated fetches, and site-restricted search returned no threads, so community sentiment rests on CurseForge comments only.
- Bilgewater Trade Co. (C18) was not found.
- Comments are disabled for Auctionator, TSM, Blackthornes, GoldScout, Syndicator and Journalator. Their issue trackers (GitHub for Journalator/Scrap/GatherMate2; Discord for others) were not checked.
- Only the first comments page (≤20 top-level) was read per addon. Forever Ledger (53), Forever Profiteer (79), ForeverGold (91), auxForever (202), ForeverForge (246) and Mastercraft (933) have more.
- Lead for sub-question 4: GoldScout claims "Blizzard's hourly auction house snapshot" exists for Forever; Midas cites a "server limit: about one every 15 minutes" on full scans; Countinghouse reports a full scan of about 79K listings in about 20 s on beta.
- Unique-download counts are not public. A per-file download breakdown could separate installs from auto-updates if needed.

## Sources consulted but not used
- https://www.curseforge.com/wow/addons/goldflow — Retail only (Mar 2026); its /gf clashes with Gold Forever but it is not on Forever.
- https://www.curseforge.com/wow/addons/track-my-stuff — Retail only, 2025.
- https://addons.wago.io/ — no Forever filter visible to the fetcher.
- https://overgear.com/guides/wow-forever/best-addons-for-every-activity/ and playerauctions/iggm guides — vendor/booster marketing, only generic picks.
- https://tradeskillmaster.com/news/… — blocked to automated tools by TSM policy; not circumvented.
