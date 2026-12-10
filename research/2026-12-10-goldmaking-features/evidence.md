# Evidence appendix: Which features should Kezan build next for WoW: Forever gold-makers?

## Detailed findings

### 1. Forever feature coverage (10 Dec 2026)

Download counts are CurseForge lifetime totals, which include repeat downloads [1]. "Multi" means the count spans several game flavours. Treat the counts as rough rankings only.

| Feature | Forever addons (downloads) | How well served | Sources |
|---|---|---|---|
| Farm/GPH session tracking | Blackthornes Farmer 557,543; GoldScout 495,481; Yield 74,306; Kiwi Farm (~79K on Forever-only files); MoneyLooter 332K multi; Per Hour 68.8K multi; Gold Forever 2,202; Farmin' Forever 2,144; Plunder Per Hour 309; 201 search results for "gold per hour" | Saturated | [2][3][4][5][6][7][8][9][10][11] |
| Item value rules (fixed price, vendor-only, exclude) | Kiwi Farm (per-item price); ForeverGold (since v1.16, 5 Dec); Yield (exclude in 0.7.0, vendor-only in 0.8.6); Haul ("adjustable") | Served; partial in the leaders | [12][13][14][15] |
| Net of spending | Per Hour (consumables, repairs, flights); Plunder Per Hour; Time-Is-Money (net after repairs). Absent from Yield, GoldScout, Blackthornes Farmer and Kiwi | Mid-tier and micro only | [7][10][16][4] |
| Conversion-aware value | Farmin' Forever (crafting, smelting and DE records); Plunder ("Disenchanting doesn't count as income"). Yield counts crafted items and their materials | Micro only | [9][10][14] |
| Estimate vs realised | Farmin' Forever replaces the estimate with the sale payment | Micro only | [9] |
| Party/duo total | Yield's is opt-in and "approximate"; Lootify has a separate party tab; Gold per Second shares coin only | Not served accurately | [14][17][18] |
| Tooltip prices | Auctionator, TSM, Goldwright, AHledger, GoldScout, Forever Profiteer and others | Saturated | [19][20][21] |
| AH posting and sniping | Auctionator, TSM, AuctionMaster (3.34M multi), auxForever, ForeverForge, an Auctioneer port | Saturated | [19][22][23] |
| Sales accounting | Journalator (782K multi), ForeverGold, AuctionMaster's ledger, Forever Ledger | Well served | [24][25][23] |
| Mail | ForeverMail (107K); Blizzard's native Open All. The original Postal has no Forever file | Served | [26][27][28] |
| Crafting profit and queues | SkillUp Forever 4.89M, Mastercraft 2.62M, Blackthornes Tradeskills 711K, GoldCraftForever | Saturated | [29][30][31][32] |
| Gathering maps | GatherMate2 (Forever nodes) | Served | [33][34] |
| Junk selling | Scrap 34.4M multi | Saturated | [35] |
| Alt inventory and gold | Syndicator/Baganator | Served | [36] |
| Disenchant value | Disenchantry (1.2M); WorthIt calculators (1.33M multi) | Served outside sessions | [37][38] |
| Raid consumable lists | About 14 micro-planners (the largest has 906); Forever Ledger | Fragmented, low adoption | [39][40] |
| Crowd drop data | GoldScout (2,433 contributors, proprietary data) | One dominant player | [41][42] |

### 2. The leaders in detail

- **Yield** (MIT, 74,306 downloads) has zone and subzone filters with world-map stats, Auctionator pricing with a vendor fallback, outlier removal by right-click, two-session compare with CSV export, a LibDataBroker feed and multi-character history [4].
  - Its changelog shows a 7-day stale-price fallback in 0.5.0, TSM sources in 0.8.2, and a vendor-only list shipped the day it was requested (0.8.6, 7 Dec) [14].
  - Crafted items are "priced and counted like loot. The materials they use up stay counted too." A user reported this as a bug on 8 Dec [14][43].
  - The page lists no spending, repair or sales-accounting feature [4].
- **ForeverGold** (135,863 downloads) counts only realised coin: "Nothing is guessed or valued at market price" [25]. A user complained that their GPH read zero "even though i make 30g/h with materials" [44]. It added per-item prices in v1.16 [13].
- **Kiwi Farm** takes the highest price among the sources the player picks (vendor, Auctionator, TSM, Aux, RECrystallize, Goldwright), and lets the player set a price per item [12]. Its Forever-only files total 79,264 downloads [5].
- **GoldScout** reports 2,433 contributors and 3,930,684 recorded kills [41]. Its data licence forbids including the data "in another addon" or using it to build a competing product [42].
- **Per-release downloads** are much closer than lifetime totals: Yield 0.8.6 drew 16,746, GoldScout v0.12.85 16,595, Kiwi 2.30-forever 14,710, Blackthornes Farmer v1.53.0 13,627 and ForeverGold v1.18.0 12,172 [45].
- **MoneyLooter**'s author declined per-item filters: "that would be really hard for the user to maintain without an extra UI" [46].

### 3. Player demand

Themes are ranked by how many independent sources raise them. The sample was about 120 EU and 45 US forum threads, about 30 YouTube videos and about 800 comments.

| Theme | Sources | Served today? | Evidence |
|---|---|---|---|
| Raid consumable cost and shopping | ~18 | Micro-addons only | [47][48][49][39] |
| Vendor vs AH, anti-bait warnings | ~13 | Largely by Auctionator | [50] |
| Honest, AH-valued, outlier-aware GPH | ~9 | Many trackers; quality disputed | [51][52][53] |
| Mail and trades safe from economy holds | ~10 | Partly | [54][55] |
| Price trends and sale timing | ~7 | TSM, Gold Capped | [56] |
| Cooldown and alt profit | ~6 | Mastercraft claims it | [57][30] |
| Writ and crate costing | ~3 | Some addons | [58] |

Quotes that bear on Kezan's core:

- "Anyone has one that works that actually tells your real gold per hour with the items VALUE IN AH" (7 Dec). A reply said ForeverGold's GPH uses "just the vendor price" [53].
- "I've done 25 runs (5 hours) and tracked them all with money looter and a google spreadsheet. It's 40g an hour for a non enchanter." The video claimed 65–75 g/h without enchanting [52].
- "no one's buying 50 grey watches for 3g ea" [59].
- "Mote of Unstable Magic shows at 20s, but it can't be sold on the AH anymore" [60].
- "if i disenchant an item that i picked up will it know to remove the previous value" [43].

Player segments:

- Casual players want gold from short sessions and affordable raiding ("I get an hour or two at a time") [61].
- Dedicated players ask for sale rates and moving averages [56].
- Some viewers distrust paywalled suites ("So where is the free in this?") [62].
- Gold-source ledgers that score RMT risk draw hostility [63].

### 4. How gold is made on Forever

- **Structure.** Forever has no realms: players pick a ruleset, and factions stay separate [64]. There is one AH per region × ruleset × faction, plus a neutral Blackwater house per ruleset [65][66].
  - US Normal listings on 10 Dec: 366,449 Alliance, 375,554 Horde and 60,593 Blackwater [67].
  - Blackwater reportedly takes a 15% cut and a 5× deposit, against 5% at the faction houses [65][68].
- **No WoW Token.** Blizzard said there were "no plans" for one [69].
- **Blizzard limits gold income.** Dungeon resets were cut to 5 per hour on 21 Nov [70]. Gold from a Blackmaw Hold loot bug was removed, and abusers were suspended [71].
- **Ordinary goods sell near vendor price.** One player wrote, "nearly everything is going for just a few copper over the vendor price" [72].
- **The highest-value markets** (US Normal, all houses, price × units listed, 10 Dec) were Flask of Supreme Power, Refined Deeprock Salt, Arcanite Bar, Mooncloth and Flask of the Titans [73]. Boophie reports that the four biggest items by gold sold per day are cooldown crafts [56]. Arcanite made about 28 g per craft in mid-November [74].
- **Farming** is the most-cited method. Self-reported level-60 farms run 50–110 g/h [75], but viewers who replicated farms report 20–50 g/h [51][52].
- **Raid consumables.** One player spent "500 gold worth of consumables in a single night" [47]. Flasks went "from 15-20g to 50g tonight" when raids opened [49].
- **Vendor prices change without notice.** Golem Heart fell from 2g50 to 50s on 7 Dec [76][77].

### 5. Raid consumables coverage

- **Planners.** The largest priced planner, Raid Consumables Checklist, has 906 downloads. It scales amounts with raid length and prices what is missing through Auctionator [39].
- **Forever Ledger** names "raid consumables to buy" as a shopping-list use, but its make-vs-buy works only for "one of your recipes" [40].
- **GoldCraftForever** prices all 2,400+ recipes, including unlearned ones [32].
- **Forever Profiteer** keeps items in stock across characters [21].
- **The big consumable addons are unpriced.** Nova Consumes Helper (412,503 downloads) is an action bar with no prices [78].
- **Consumption cost.** Forever Consumable HUD (102 downloads) claims optional consumable expense tracking [79]. Per Hour and Plunder Per Hour value the consumables used in a farming session [7][10]. None of them shows cost per raid night with repairs.
- **A building block.** Gorloc Consumables has a stable Lua API that returns recommended consumables per spec [80].

### 6. Price data

| Source | Lua API | Data origin | Notes | Sources |
|---|---|---|---|---|
| Auctionator 359 | `Auctionator.API.v1` | Player's own scans and browsing | Last-seen minimum; 21-day history; keyed by ruleset + player faction; no Blackwater handling; autoscan off by default | [81] |
| TSM 4.15 | `TSM_API.GetCustomPriceValue` | Desktop App via AppHelper | Realm = ruleset-faction; region = all rulesets and factions; no Blackwater; random suffixes priced as the base item; loads at login or `/reload` | [82][83][84][85] |
| Goldwright | `GoldwrightAPI.GetPrice` | Daily data pack | Built for farm trackers; all rights reserved, read-and-use | [20] |
| AHledger | `AHledgerAPI.GetPrice` | Pooled player scans, synced every 30 min | Free with credit | [86] |
| auxForever | `AuxForeverAPI.GetLatestPrice` | Player's scans | Prices random suffixes separately | [87] |
| AuctionMaster | Addon API | AH scans | "Other addons can access AuctionMaster's prices" | [23] |
| Naowh Forever | Stand-in `Auctionator.API.v1` | Blizzard API, at each release | Answers Auctionator calls when Auctionator is absent | [88] |
| Oribos Exchange-Forever | `OEMarketInfo` | Frozen | "no longer maintained" | [89] |

**TSM.**

- Marginator read `DBMinBuyout` = 28c for Linen Cloth in game on 2 Dec [90].
- TSM's US region file has 7,904 items, 194 of them with a zero sale average [91].
- Realm files exist for the normal, pvp, roleplay and roleplay-pvp rulesets, each with alliance and horde. No Blackwater or Hardcore file was found [92].
- Region data refreshes about daily, and realm data about hourly [82][93].
- Users ask for TSM support in other Forever addons [94], and SkillUp Forever has shipped it [95].
- Whether TSM Premium is required on Forever is unknown.

**Blackwater.**

- Prices diverge between houses. In Umbral's 10 Dec table, Iron Ore was 390c at the Alliance AH, 437c at the Horde AH and 808c at Blackwater [67].
- Naowh detects Blackwater from the NPC's faction and the zone [96].
- The Forever AH documentation has no function that reports the house type or its cut [97].
- Umbral offers fallback price tables that addons can bundle, on condition of credit [98]. Blizzard's API terms, however, require a 30-day data TTL [99].

### 7. Feasibility on Forever (build 1.60.1.71346)

| Feature | Verdict | Sources |
|---|---|---|
| Tooltip lines | Feasible (`TooltipDataProcessor`) | [100] |
| Junk auto-sell, repair, vendor-buy | Feasible at a merchant, out of combat; the server throttles bursts | [101][102] |
| Mail reading and takes | Feasible out of combat; in combat unverified | [102][27] |
| AH accounting | Feasible with limits; purchase events never fired in 30 purchases | [102] |
| AH post, cancel, buy | One hardware event per action | [97] |
| Full scan | About once per 15 minutes; requests sometimes go unanswered | [102] |
| Crafting queue | One batch per key press; `CraftRecipe` blocked from `OnUpdate` | [102][103] |
| Cross-character data | Feasible; key by ruleset and region, since there is no realm list | [102][104] |
| Gathering nodes | Feasible but already served; minimap reading restricted | [34][105] |
| Net GPH | Feasible: repair cost is readable, and AH deposits show up as a `PLAYER_MONEY` drop | [102] |
| Secret values | `CHAT_MSG_SYSTEM` is secret; loot and money chat are not | [106] |
| Account bank | Probably absent; check `C_Bank.CanViewBank` at runtime | [107][102] |
| Policy | No AH-automation ban beyond the hardware gates; Blizzard may disable functions | [108] |

### 8. Retail and Classic reference

- Auctionator has 227,767,927 downloads and TSM 65,618,322, both with Forever files [19][22].
- Wowhead's economy column called TSM "very much king" in Classic in 2024 [109].
- Classic players have long called TSM hard to set up [110].
- Farm trackers such as MoneyLooter and WorthIt read prices from TSM, Auctionator or Oribos rather than scanning the AH [6][38]. Kezan's plan takes the same approach [111].

## Verification results

| Claim | Verdict | What was checked | Sources |
|---|---|---|---|
| Forever download leaders: SkillUp 4.89M, Mastercraft 2.62M, BT Tradeskills 711K, BT Farmer 557K, GoldScout, ForeverGold, Yield | Confirmed | Fresh page reads; GoldScout had grown to 495,481. AuctionMaster and Disenchantry were missing from the notes | [29][3][23] |
| Gold Forever: 2,202 downloads; all 25 issues filed by its developer | Confirmed | CurseForge page and `gh` | [8] |
| Yield's features and MIT licence | Confirmed | Page and changelog | [4][14] |
| Yield ships requests within days | Confirmed | Changelog dates | [14] |
| Yield double-counts crafted materials | Confirmed | Changelog 0.8.3 | [14] |
| Per-item price in Kiwi and ForeverGold | Confirmed | Source code and changelog; Haul also has it | [12][13][15] |
| No tracker offers conversion-aware value | Corrected | Farmin' Forever and Plunder offer parts of it | [9][10] |
| No tracker links the estimate to the realised sale | Refuted | Farmin' Forever does | [9] |
| No accurate party item total | Confirmed | 37 more trackers searched | [14][18] |
| Net GPH only in mid-tier trackers | Confirmed, with additions | Plunder, GoldTrail and others also have it | [7][10] |
| ForeverGold counts only realised coin | Confirmed | Page and changelog | [25] |
| Kiwi's Forever-only files ~80K | Confirmed | Files API: 79,264 | [5] |
| GoldScout counts and data licence | Confirmed | Homepage and licence | [41][42] |
| Per-release downloads | Confirmed | Files API | [45] |
| Raid Consumables Checklist features | Confirmed | Page | [39] |
| Forever Ledger raid lists; crafter-only make-vs-buy | Confirmed | Page and guide | [40] |
| Forever Consumable HUD is the only consumable-cost claimant | Corrected | Per Hour and Plunder also value consumables used | [79][7][10] |
| Non-crafter make-vs-buy only in GoldCraftForever | Confirmed (exhaustiveness unverified) | CurseForge search was blocked | [32] |
| Mastercraft has no raid-consumable feature | Confirmed | Page | [30] |
| Auctionator, TSM, Postal and WorthIt counts and flavours | Confirmed | Page reads | [22][28][38] |
| TSM's Forever price-data status | Unverified by verifier A | TSM blocks automated access; superseded by verifier B's checks below | [92] |
| Seven AH functions need a hardware event | Confirmed | Raw docs at build 71346 | [97] |
| Searches limited to 100 per minute | Confirmed | Docs | [97] |
| Full scan about every 15 minutes | Confirmed | FA notes; Auctionator's gate | [102][81] |
| Mail takes from code out of combat | Confirmed | FA notes; Blizzard's Open All | [102][27] |
| Purchase events never fire | Confirmed | FA notes (single observer) | [102] |
| Professions use `C_TradeSkillUI` | Confirmed | Globals dump | [103] |
| `CraftRecipe` blocked from `OnUpdate` | Confirmed | FA notes (single developer) | [102] |
| Secret chat events | Confirmed | Docs | [106] |
| Junk sell and repair are unrestricted | Confirmed | Docs and two shipped addons | [101] |
| TSM has no files for RP rulesets | Corrected | `roleplay-*` and `roleplay-pvp-*` files exist | [92] |
| `TSM_API` returned a Forever value | Confirmed | Marginator #8 (one report) | [90] |
| TSM realm = ruleset + faction | Confirmed | Code reads | [83][84] |
| TSM CSVs for all rulesets; region sale data populated | Confirmed | Probes and row counts | [92][91] |
| Auctionator uses only the player's scans; keyed by faction | Confirmed | Installed code | [81] |
| Goldwright, AHledger and auxForever APIs | Confirmed | Code and docs | [20][86][87] |
| No WoW Token | Confirmed | Warcraft Tavern | [69] |
| One AH per region × ruleset × faction, plus Blackwater | Confirmed (cut and deposit: Medium) | Guides, API probe, two mappings | [65][66][73] |
| Biggest markets were for US Normal Alliance | Corrected | The ranking covers all US Normal houses, by price × units listed | [73] |
| Farming dominates gold-making | Contested | Most cited, but AH value sits in cooldown crafts and flasks | [75][56] |
| 7 Dec vendor-price cut of 80% | Confirmed | Forum threads; absent from the hotfix notes | [76][70] |
| Raid spend 100–500 g; flasks to ~50 g | Confirmed (figures: Low) | Forum threads | [47][49] |
| Viewers ask for GPH addons and dispute advertised GPH | Confirmed | YouTube comments; forum | [52][51][53] |

## Claims that didn't check out

- **"No tracker links a farm session's estimated item value to what those items later sold for."** Refuted. Farmin' Forever moves the payment from a matching auction-sale mail into Farm Gold, where it "replaces the outstanding estimate", and does the same for vendor sales [9]. The addon has 2,144 downloads and is untested in game [9]. The feature exists, but almost nobody uses it.
- **"No tracker offers conversion-aware valuation."** Corrected. Farmin' Forever tracks crafting, smelting and disenchanting of farm items, and Plunder Per Hour does not count disenchanting as income [9][10]. No leading tracker does either.
- **"Forever Consumable HUD is the only addon tracking consumables used."** Corrected. Per Hour and Plunder Per Hour deduct the consumables used in a session [7][10].
- **"No popular tracker shows net session GPH" and "per-item price override is unserved"** (first-round notes). Superseded in round 2: Per Hour has net GPH, and Kiwi and ForeverGold have overrides [7][12][13].
- **"TSM has no files for RP rulesets."** Corrected. The slugs had been guessed wrongly [92].
- **"TSM's Forever region data is unresolved (404)."** Superseded. The region file exists [91].
- **"The biggest markets are on US Normal Alliance."** Corrected. The ranking covers all US Normal houses [73].
- **Early guides' claims that TSM on Forever is untested** are outdated [112][90].

## Sources
1. "New Author Dashboard" — CurseForge blog, 2 Jul 2026. Tier 1. https://blog.curseforge.com/new-author-dashboard/
2. Blackthornes Farmer — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/blackthornes-farmer
3. GoldScout — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/goldscout
4. Yield project page — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/yield
5. Kiwi Farm files API (per-file downloads) — CurseForge, 10 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/350500/files
6. MoneyLooter — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/moneylooter
7. Per Hour — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/per-hour
8. Gold Forever — CurseForge, and GitHub repo gold-forever/addon, 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/gold-forever
9. Farmin' Forever (v0.15.0, 15 Nov 2026) — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/farmin-forever
10. Plunder Per Hour — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/plunder-per-hour
11. CurseForge search, Forever flavour, "gold per hour" (201 results; count read by verifier A) — CurseForge, 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/search?class=addons&page=1&pageSize=50&sortBy=relevancy&search=gold%20per%20hour&gameVersionTypeId=88568
12. KiwiFarm.lua source (commit of 8 Dec 2026) — GitHub (michaelnpsp). Tier 1. https://github.com/michaelnpsp/KiwiFarm/blob/master/KiwiFarm.lua
13. ForeverGold v1.16.0 changelog — CurseForge, 5 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/1721260/files/10072574/change-log
14. Yield changelog 0.1.0–0.8.6 — CurseForge, 13 Oct–7 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/1722333/files/10123815/change-log
15. Haul — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/haul-gold-per-hour-farm-session-tracker
16. Time-Is-Money — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/timeismoney
17. Lootify — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/lootify
18. Gold per Second — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/gold-per-second
19. Auctionator — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/auctionator
20. Goldwright API.lua (GoldwrightAPI) — GitHub (goldwrightapp), 6 Dec 2026. Tier 1. https://github.com/goldwrightapp/goldwright-addon/blob/HEAD/Goldwright/API.lua
21. Forever Profiteer — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/forever-profiteer
22. TradeSkillMaster — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/tradeskill-master
23. AuctionMaster — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/auctionmaster
24. Journalator — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/journalator
25. ForeverGold project page — CurseForge (WolfyAddons), accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/forevergold
26. ForeverMail — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/forevermail
27. MailFrame.lua (OpenAllMailMixin), build 71346 — Gethe/wow-ui-source. Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L1519
28. Postal — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/postal
29. SkillUp Forever — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/skillup-forever
30. Mastercraft — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/mastercraft
31. Blackthornes Tradeskills — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/blackthornes-tradeskills
32. GoldCraftForever — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/goldcraftforever
33. GatherMate2 — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/gathermate2
34. GatherMate2 1.52.7 ("Add Forever-exclusive nodes") — GitHub (Nevcairiel). Tier 2. https://github.com/Nevcairiel/GatherMate2/tree/1.52.7
35. Scrap — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/scrap
36. Syndicator — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/syndicator
37. Disenchantry — CurseForge (cached copy), 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/disenchantry
38. WorthIt — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/worthit
39. Raid Consumables Checklist — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/raid-consume-checklist
40. Forever Ledger GUIDE.md — GitHub (ivellos/forever-ledger), 9 Dec 2026. Tier 1. https://github.com/ivellos/forever-ledger/blob/main/docs/GUIDE.md
41. GoldScout homepage (self-reported counts) — wowgoldscout.com, 10 Dec 2026. Tier 1. https://wowgoldscout.com/
42. GoldScout DATA_LICENSE.md — GitHub (Alkhara/GoldScout-WoW). Tier 1. https://github.com/Alkhara/GoldScout-WoW/blob/main/DATA_LICENSE.md
43. Yield comments — CurseForge, 22 Nov–8 Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/yield/comments
44. ForeverGold comments — CurseForge, Oct–Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/forevergold/comments
45. CurseForge files API, per-release downloads (Yield shown; same endpoint per project) — CurseForge, 10 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/1722333/files
46. "[FEATURE] Vendor only price option / blacklist", MoneyLooter issue #28 — GitHub (will0w7), Aug 2025. Tier 1. https://github.com/will0w7/MoneyLooter/issues/28
47. "Over 500g gone" — Blizzard US forums, 10 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2445491
48. "Consumables are BLOATED" — Blizzard US forums, 9 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2444802
49. "The Difficulty Is Great, But the Consumable Costs Aren't Sustainable" — Blizzard US forums, 10 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2445294
50. "Using Automation to scam people" — Blizzard US forums, 29 Nov 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2432999
51. Comments on Frostadamus, "I've Been Farming Gold WRONG All This Time!" — YouTube, 2–9 Dec 2026. Tier 3. https://www.youtube.com/watch?v=BjzXZkJ8RlU
52. Comments on Spottman, "This Gold Farm Feels ILLEGAL In WoW Forever" — YouTube, 4–9 Dec 2026. Tier 3. https://www.youtube.com/watch?v=ABQKm9HmS3s
53. "Anyone has an actual Gold per hour addons that works?" — Blizzard US forums, 7 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2442590
54. "Temporary Economy Holds For RMT" — Blizzard (Kaivax), 13 Oct 2026. Tier 1. https://us.forums.blizzard.com/en/wow/t/2381433
55. "What's a good addon that lets me open all mail from the AH and my own characters…" — r/wowforever via Pullpush archive, 3 Oct 2026. Tier 3. https://www.reddit.com/r/wowforever/comments/1wwqm2w/
56. "This Is the State of the WoW Forever Economy" — YouTube (Boophie), 9 Dec 2026. Tier 3. https://www.youtube.com/watch?v=fY4n4hTE6Aw
57. "This has to be the most alt unfriendly version of wow ever!" — Blizzard US forums, 8 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2443675
58. "Blizzard just ruined the Craftsman Writ system" — Blizzard US forums, 9 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2444526
59. Lootify comments — CurseForge, Nov–Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/lootify/comments
60. MoneyLooter comments — CurseForge, Oct–Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/moneylooter/comments
61. "Busy dad at 60: 10 ideas to respect our time" — Blizzard US forums, 6 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2441636
62. Comments on Boophie, "The Best Gold Making Addon for WoW Forever (Gold Capped Full Guide)" — YouTube, 23 Nov 2026. Tier 3. https://www.youtube.com/watch?v=l2pxned3Pa0
63. "The IRS Addon" — Blizzard US forums, 2 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2436889
64. "Choose Your Ruleset in World of Warcraft: Forever" — Blizzard News, Oct 2026. Tier 1. https://news.blizzard.com/en-us/article/24302070/
65. WoW Forever Auction House Guide — ConquestCapped, updated 16 Nov 2026. Tier 3. https://conquestcapped.com/guides/wow-forever/wow-forever-auction-house/
66. "WoW: Forever API: what works so far, plus a TS client" — Blizzard API forum (vman-2993), 6 Nov 2026. Tier 2. https://us.forums.blizzard.com/en/blizzard/t/wow-forever-api-what-works-so-far-plus-a-ts-client/60334/3
67. Umbral Market fallback price table, US PvE — umbralmarket.com, scan of 10 Dec 2026. Tier 3. https://umbralmarket.com/forever/data/fallback/us-pve.lua
68. "Gold in WoW Forever's first month" — TwistedVoxel (Ali Farooqi), 17 Nov 2026. Tier 3. https://twistedvoxel.com/gold-in-wow-forevers-first-month-what-the-auction-house-pays-before-the-first-raids/
69. "WoW Forever – No Plans for WoW Token or Character Boosts" — Warcraft Tavern (Val Hull), 14 Sep 2026. Tier 2. https://www.warcrafttavern.com/forever/news/wow-forever-no-plans-for-wow-token-or-character-boosts/
70. WoW: Forever Hotfixes thread — Blizzard (Kaivax), Nov–Dec 2026. Tier 1. https://us.forums.blizzard.com/en/wow/t/2403040
71. "Actions For Blackmaw Hold Abuse" — Blizzard (Kaivax), 17 Nov 2026. Tier 1. https://us.forums.blizzard.com/en/wow/t/2419757
72. "Nothing is valuable on AH?" — Blizzard US forums, 14 Nov 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2416037
73. Forever auctions, "Biggest markets" (US Normal, all houses) — outof.games, snapshot 10 Dec 2026. Tier 3. https://outof.games/realms/forever/auctions/
74. "WoW Forever Profession Cooldowns: Which Ones Make the Most Gold?" — YouTube (Boophie), 19 Nov 2026. Tier 3. https://www.youtube.com/watch?v=I2WAT9VhgDw
75. Forum thread listing players' level-60 farms and GPH — Blizzard US forums, 3 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2437629
76. "Endgame dungeon crafting reagents vendor price nerfed 80%" — Blizzard US forums, 7 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2442668
77. "Unannounced 80% Vendor Price Nerfs Are Destroying Player Confidence…" — Blizzard US forums, 8 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2443035
78. Nova Consumes Helper — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/nova-consumes-helper
79. Forever Consumable HUD — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/forever-consumable-hud
80. Gorloc Consumables — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/gorloc-consumables
81. Auctionator 359 source as installed in the Forever client (Database/Mixin.lua, Variables/Main.lua, Config/Main.lua), read 10 Dec 2026 — Auctionator / CurseForge. Tier 1. https://www.curseforge.com/wow/addons/auctionator
82. TSM AppData format notes, checked against TSM 4.15 on Forever — GitHub (ParogDev/ClaudeForever), 10 Nov 2026. Tier 3. https://github.com/ParogDev/ClaudeForever/blob/HEAD/docs/tsm/appdata-format.md
83. TSM 4.15 research notes, section 7.2 — GitHub (TylerHampton/aux-forever), 24 Nov 2026. Tier 3. https://github.com/TylerHampton/aux-forever/blob/HEAD/docs/tsm-research-4.15.md
84. SimpleMarketValue Modules/TSM.lua — GitHub (miyankooo). Tier 3. https://github.com/miyankooo/SimpleMarketValue/blob/HEAD/Modules/TSM.lua
85. TSM-App README (unofficial) — GitHub (Wuild). Tier 3. https://github.com/Wuild/TSM-App
86. AHledger API.lua (AHledgerAPI) — GitHub (DeepCapt/ahledger-sync), 16 Nov 2026. Tier 1. https://github.com/DeepCapt/ahledger-sync/blob/HEAD/addon/AHledger/API.lua
87. auxForever API docs (AuxForeverAPI) — GitHub (TylerHampton/aux-forever). Tier 1. https://github.com/TylerHampton/aux-forever/blob/HEAD/docs/api.md
88. Naowh Forever PriceShare.lua (stand-in Auctionator API) — GitHub (naowh-gaming), 9 Dec 2026. Tier 1. https://github.com/naowh-gaming/NaowhForever/blob/HEAD/NaowhForever_QoL/Loot/PriceShare.lua
89. OribosExchange-Forever README — GitHub (ZiiMs). Tier 1. https://github.com/ZiiMs/OribosExchange-Forever
90. "Run with Auctionator, TSM, or both", Marginator issue #8 — GitHub (slinkardbrandon), 2 Dec 2026. Tier 3. https://github.com/slinkardbrandon/Marginator/issues/8
91. TSM public data, Forever US region file — TradeSkillMaster, updated 9 Dec 2026. Tier 1. https://public-data.tradeskillmaster.com/forever/us/region/items.csv
92. TSM public data, Forever realm (ruleset-faction) files — TradeSkillMaster, updated 10 Dec 2026. Tier 1. https://public-data.tradeskillmaster.com/forever/us/realm/normal-alliance/items.csv
93. CraftWise issue #434 (TSM data on Forever) — GitHub (velibkolay), 28 Nov 2026. Tier 3. https://github.com/velibkolay/CraftWise/issues/434
94. GearQuest Forever issue #23 — GitHub (Henrik8210), 7 Dec 2026. Tier 3. https://github.com/Henrik8210/gear-quest-forever/issues/23
95. SkillUp Forever issue #488 (TSM prices shipped in 1.3.1) — GitHub (cjber). Tier 2. https://github.com/cjber/skillup-forever/issues/488
96. Naowh Forever AuctionPrices.lua (Blackwater detection) — GitHub (naowh-gaming), Dec 2026. Tier 1. https://github.com/naowh-gaming/NaowhForever/blob/HEAD/NaowhForever_QoL/Loot/AuctionPrices.lua
97. AuctionHouseDocumentation.lua, Forever build 1.60.1.71346 — Blizzard UI source mirror (Gethe/wow-ui-source), 9 Dec 2026. Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua
98. wow-forever-price-api README (Umbral Market terms) — GitHub (Cayan93). Tier 2. https://github.com/Cayan93/wow-forever-price-api
99. Blizzard Developer API Terms of Use, last updated 1 Oct 2019 — Blizzard Entertainment. Tier 1. https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use
100. TooltipDataHandler.lua, build 71346 — Gethe/wow-ui-source. Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua#L199
101. MerchantFrameDocumentation.lua, build 71346 — Gethe/wow-ui-source. Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/MerchantFrameDocumentation.lua#L86
102. forever-api-notes.md (in-game-tested API notes) — GitHub (matejkadlec/forever-addons), commit 8b47a67, 10 Dec 2026. Tier 2. https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md
103. GlobalAPI.lua client globals dump, Forever 1.60.1.71139 — GitHub (Ketho/BlizzardInterfaceResources). Tier 1. https://github.com/Ketho/BlizzardInterfaceResources/blob/bac27281b3eefc8d1cce526c96ad63a2039d41ad/Resources/GlobalAPI.lua
104. Accountant Classic — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/accountant-classic
105. "Recent Minimap API Restrictions Completely Broke Gathering…" — Blizzard US forums, 7 Nov 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2405311
106. ChatInfoDocumentation.lua, build 71346 — Gethe/wow-ui-source. Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua#L2454
107. technical-findings.md — GitHub (tony-cox/loot-logic), Nov 2026. Tier 3. https://github.com/tony-cox/loot-logic/blob/HEAD/docs/technical-findings.md
108. UI Add-On Development Policy — Blizzard forums (2009, reposted 2018). Tier 1. https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534
109. "Wowhead Economy Weekly Wrap-up #319" — Wowhead (Samadan), 17 Mar 2024. Tier 2. https://www.wowhead.com/news/wowhead-economy-weekly-wrap-up-319-338090
110. "How the flip do I use TSM" — Blizzard Classic forums, Apr 2021. Tier 3. https://us.forums.blizzard.com/en/wow/t/how-the-flip-do-i-use-tsm/941163
111. Kezan project plan (docs/PROJECT_PLAN.md), 27 Nov 2026 — GitHub (ogchicken/kezan). Tier 1. https://github.com/ogchicken/kezan/blob/main/docs/PROJECT_PLAN.md
112. TradeSkillMaster on WoW Forever guide — mmonster.co, updated 2 Dec 2026. Tier 3. https://mmonster.co/wow-forever/guides/addons/tradeskillmaster
