# R2: Price data on WoW: Forever. TSM in game, Auctionator freshness, other in-game price APIs, faction vs Blackwater AH

## Summary
One shipped Forever addon reports TSM's public API returning a Forever value in game. Marginator (Interface 16001, MIT) read `DBMinBuyout` = 28c for Linen Cloth on 2 Dec 2026. Two other developers read the TSM data that the desktop app delivers on Forever (AppHelper `AppData.lua`). It holds realm blocks (`DBMarket`, `DBMinBuyout`, `DBRecent`, `DBHistorical`, `DBNumAuctions`) and region blocks (`DBRegionMarketAvg`/`Historical`/`SaleAvg`/`SaleRate`/`SoldPerDay`). Realm data refreshes about hourly and region data about daily, but the game picks it up only at login or `/reload`. On Forever, a TSM "realm" means **ruleset + faction** (e.g. `Normal-Alliance`). "Region" (`Forever-US`) averages every US Forever AH: all rulesets, both factions, Hardcore kept separate. TSM has no Blackwater (neutral) market and prices all random-suffix variants of an item as the base item. At least six Forever addons call `TSM_API` (SkillUp Forever, Kiwi Farm, Naowh Forever, RareScanner, DeleteCheapestItem, TSMRestedXP), and players keep asking for it. So TSM support is a real, cheap integration for Kezan. Two things remain unconfirmed: whether TSM Premium is needed, and how many Forever players run TSM.

Auctionator gathers **only what the player sees at the AH**. Sources are its own "Full Scan" (summary mode by default; replicate mode is optional and limited to once per 15 min), passive capture of any browse results, and searches made while selling. Autoscan is off by default. It never receives outside data. In 359 it keys prices by ruleset + the player's faction, so prices scanned at Blackwater silently overwrite the faction AH's prices.

Three more addons ship documented, stable public Lua price APIs: **GoldwrightAPI** (daily data pack, no scan needed), **AHledgerAPI** (crowd-sourced, synced every 30 min) and **AuxForeverAPI** (player scans). A free JSON API, Umbral Market, also publishes bundleable Lua fallback tables. Bundling any Blizzard-API-derived prices sits uneasily with Blizzard's 30-day data-retention rule.

AH structure: Blizzard's (undocumented) Forever API lists five Alliance/Horde/Blackwater triples per region. Two independent third-party mappings agree these are per ruleset. Blizzard has published no statement on AH scope. Confidence: TSM data and keys High; TSM_API returning values in game Medium (one in-game report, consistent with code reads); AH structure Medium.

## Claims

### C1. TSM_API.GetCustomPriceValue returns Forever values in game. On 2 Dec 2026 the Forever addon Marginator read `DBMinBuyout` = 28c for Linen Cloth. A TSM scan in the same session does not change what TSM_API returns.
- Source: "Run with Auctionator, TSM, or both", slinkardbrandon/Marginator issue #8, comments 2 Dec 2026: https://github.com/slinkardbrandon/Marginator/issues/8 . Addon TOC: `## Interface: 16001`, `## OptionalDeps: TradeSkillMaster`, MIT.
- Tier: 3 (developer's own report)   Data period: 2026-12-02
- Evidence: "Confirmed in-game on 2026-12-02 with Linen Cloth (`2589`). `DBMinBuyout` read 28c before and after a TSM Shopping search, which listed 22c as the cheapest. No `/reload` in between. A TSM scan does not update the prices `TSM_API` returns."
- Also supported by: the same thread, from reading the installed source: "The scan is saved into the AppHelper data on logout or `/reload` … The desktop app uploads it and sends processed prices back on a later sync." TSM public CSV, US Linen Cloth: region marketValue 28; normal-alliance minBuyout 19, marketValue 27 (fetched 10 Dec). The value is plausible.
- Confidence: Medium. A single in-game report, but consistent with C2–C3 and with several shipped addons that call the API (C7).

### C2. On Forever, the TSM desktop app writes realm and region price blocks into `TradeSkillMaster_AppHelper/AppData.lua`. Realm blocks updated hourly and region blocks about daily (observed 10 Nov). The addon reads the file only at login or `/reload`.
- Source: ParogDev/ClaudeForever `docs/tsm/appdata-format.md`, "Checked against TSM v4.15, desktop app 1.0.10, Forever build 1.60.1.70888, on 2026-11-10": https://github.com/ParogDev/ClaudeForever/blob/HEAD/docs/tsm/appdata-format.md
- Tier: 3 (developer's read of a live install)   Data period: 2026-11-10
- Evidence: "realm DATA and SCAN_STAT at 22:22:39 then 23:22:40, so **hourly**; realm HISTORICAL, REGION_STAT and the commodity tag at 08:12:51 … so **about daily**"; "The addon loads AppData.lua once, at login or `/reload`; data that arrives later is rejected until then".
- Also supported by: velibkolay/CraftWise #434 comment (28 Nov), with desktop app 1.0.15 + AppHelper 4.15: "Realm data, 0.1 h old: NON_COMMODITY_DATA (minBuyout, numAuctions, marketValueRecent): 7,014 items … Forever-EU region data, 7.3 h old: REGION_SALE … 7,879 items … Empty: COMMODITY_HISTORICAL has 0 rows." https://github.com/velibkolay/CraftWise/issues/434
- Confidence: High that the data exists and reaches the addon. Medium on the exact cadence (one day observed).

### C3. Price-source keys with data on Forever: realm `DBMarket`, `DBMinBuyout`, `DBRecent`, `DBHistorical`, `DBNumAuctions`; region `DBRegionMarketAvg`, `DBRegionHistorical`, `DBRegionSaleAvg`, `DBRegionSaleRate`, `DBRegionSoldPerDay`. Commodity blocks are empty. Sale rate and sold-per-day are stored ×1000 and come back rounded when asked by plain name.
- Source: CraftWise #434 body (28 Nov), from reading installed TSM 4.15.9: https://github.com/velibkolay/CraftWise/issues/434 ; ParogDev appdata-format.md (table "Units and scaling")
- Tier: 3   Data period: Nov 2026
- Evidence: "AuctionDB registers these: realm: DBMarket, DBMinBuyout, DBRecent, DBHistorical, DBNumAuctions; region: DBRegionMarketAvg, DBRegionHistorical, DBRegionSaleAvg, DBRegionSaleRate, DBRegionSoldPerDay. The last two are stored ×1000." ParogDev: "`AUCTIONDB_COMMODITY_HISTORICAL` | `Forever-US` | commodity | `historical` | 0" and "stackables (cloth, leather, herbs) sit in the realm tags like everything else".
- Also supported by: CraftWise `docs/ingame-checks.md`: "(the plain source names come back rounded to whole numbers)". Its fix is to call `"DBRegionSaleRate * 1000"`. https://github.com/velibkolay/CraftWise/blob/HEAD/docs/ingame-checks.md
- Confidence: Medium-High. Two independent code reads agree. Not every key was confirmed to return a value in game.

### C4. A TSM "realm" on Forever is the ruleset plus the player's faction: `Normal`/`PvP`/`Roleplay`/`Roleplay PvP`/`Hardcore`, followed by `-Alliance` or `-Horde`. "Region" is `Forever-<region>`, covering every ruleset and both factions, with Hardcore kept separate under `Forever-HC-<region>`.
- Source: TylerHampton/aux-forever `docs/tsm-research-4.15.md` §7.2 (2026-11-24, from TSM 4.15.9's `SessionInfo.lua`): https://github.com/TylerHampton/aux-forever/blob/HEAD/docs/tsm-research-4.15.md
- Tier: 3   Data period: TSM 4.15.9–4.15.12
- Evidence: "On Forever, TSM completely ignores `GetRealmName()` and derives its realm label from `C_GameRules.IsGameRuleActive(...)`"; "TSM writes region keys `"Forever-US"` / `"Forever-HC-US"` and realm keys `"Normal-Alliance"`, `"PvP-Horde"`, etc."
- Also supported by: miyankooo/SimpleMarketValue `Modules/TSM.lua` (MIT, written against TSM v4.15.12): "The region is Forever in the player's region, every ruleset and both factions, hardcore apart: TSM publishes sales per region only". `realmKey()` returns `rulesetName() .. "-" .. UnitFactionGroup("player")`. https://github.com/miyankooo/SimpleMarketValue/blob/HEAD/Modules/TSM.lua . ParogDev: "`Forever-US`: the average over all US Forever auction houses."
- Confidence: High. Three independent code reads agree. Kezan implication (inference): `DBRegion*` mixes all rulesets and both factions. It's a good demand signal but a weaker price for one specific market.

### C5. TSM's public CSVs exist for all four live rulesets × two factions in US and EU. The slugs are `normal-`, `pvp-`, `roleplay-` and `roleplay-pvp-` followed by `alliance`/`horde`. No neutral/Blackwater file was found.
- Source: my probes of https://public-data.tradeskillmaster.com/forever/{us,eu}/realm/<slug>/items.csv, 2026-12-10
- Tier: 1 (TSM's own published files)   Data period: updatedAt 2026-12-10T02:53–06:18Z
- Evidence: HTTP 200 for `roleplay-alliance`, `roleplay-horde`, `roleplay-pvp-alliance`, `roleplay-pvp-horde`, `pvp-*`, `normal-*` (US). US roleplay-alliance has 7,365 rows, header `itemId,name,marketValue,minBuyout,recent,historical,updatedAt`. 404 for `normal-neutral`, `normal-blackwater`, `pvp-neutral`, `roleplay-neutral`, `hardcore-alliance`, `normal-goblin`, `normal-both`, `normal-shared` and similar.
- Also supported by: none (direct probe).
- Confidence: High for the RP files (this **corrects r1-forever-api C32**, which used wrong RP slugs). Medium that no neutral file exists, since a slug not tried could still exist.

### C6. TSM has no Blackwater handling: it keys markets only by the player's faction and assumes a 5% cut. Forever random-suffix gear is priced as its base item.
- Source: aux-forever tsm-research-4.15.md §7.2; ParogDev appdata-format.md "Item keys and the variant fallback"
- Tier: 3   Data period: TSM 4.15.9 (Nov 2026)
- Evidence: "TSM 4.15.9 contains **zero** Neutral AH detection, separate Neutral market keys, or 15% cut logic anywhere in its codebase; it hardcodes the 5% auction cut (`vendorSellPrice / 0.95`) and keys markets solely by `UnitFactionGroup("player")`." ParogDev: "**Random suffixes are not priced separately.** … every tooltip line is the base row `i:14165`."
- Confidence: Medium. Code reads of closed-source TSM, not checked by me.

### C7. Shipped Forever addons call `TSM_API.GetCustomPriceValue` as an optional source, and players ask for it.
- Source / Evidence (each read first-hand):
  - SkillUp Forever (4.89M DL per r1), issue #488: "Shipped in SkillUp 1.3.1 … with no Auctionator price, reagents and crafted items use TSM's AuctionDB market value, then lowest buyout, then the 14-day market value." https://github.com/cjber/skillup-forever/issues/488 . PR #500 calls `TSM_API.GetCustomPriceValue("first(DBRecent, DBMinBuyout, DBMarket)", "i:<itemID>")` https://github.com/cjber/skillup-forever/pull/500
  - Kiwi Farm (TOC `## Interface-Forever: 16001`, GPL-3.0): menu sources `DBMarket`, `DBHistorical`, `DBRecent`, `DBMinBuyout`, `Destroy`; call `TSM_API.GetCustomPriceValue(source, "i:"..itemID)`. https://github.com/michaelnpsp/KiwiFarm/blob/HEAD/KiwiFarm.lua (L688–689, L2040–2044)
  - Naowh Forever `AuctionPrices.lua`: `TSM_SOURCE = "dbminbuyout"`, `TSM_FALLBACK = "dbmarket"`, with an "Auto / TSM First / Auctionator First" setting. https://github.com/naowh-gaming/NaowhForever/blob/HEAD/NaowhForever_QoL/Loot/AuctionPrices.lua
  - Installed locally (owner's `_forever_`): RareScanner (`## Interface: 16001`) `pcall(TSM_API.GetCustomPriceValue, source, TSM_API.ToItemString(itemLink))`; DeleteCheapestItem Reloaded (TOC includes 16001) `TSM_API.GetCustomPriceValue("Dbminbuyout", TSM_API.ToItemString(itemLink))`.
  - TSMRestedXP (Forever-only, CurseForge 1860445): "**Price:** `TSM_API.GetCustomPriceValue("dbmarket", "i:<id>")`" https://github.com/byWulf/wow-tsm-restedxp/blob/HEAD/AGENTS.md
  - Requests: GearQuest Forever #23 (7 Dec) "A player who uses TSM instead of Auctionator gets no auction prices" https://github.com/Henrik8210/gear-quest-forever/issues/23 ; a Yield user posted "Fix to pick up TSM prices" (savine1, 25 Nov; CurseForge comments API for project 1722333); DeleteCheapestItem comment "An option to choose source from TSM would be great." (chronomarly, 7 Dec; project 1710300).
- Tier: 2–3   Data period: Nov–Dec 2026
- Confidence: High that integration is common. None of these posts quotes an in-game TSM value except C1.

### C8. TSM prices on Forever require the TSM Desktop App plus AppHelper. TSM_API has no data-age call, so addons hook `TSM_APPHELPER_LOAD_DATA` to read `downloadTime`. Whether Premium is needed on Forever was not established.
- Source: Wuild/TSM-App README (MIT, unofficial): https://github.com/Wuild/TSM-App ; Marginator `Data/DataAge.lua`: https://github.com/slinkardbrandon/Marginator/blob/HEAD/Data/DataAge.lua
- Tier: 3   Data period: Nov–Dec 2026
- Evidence: TSM-App: "WoW: Forever uses `_forever_` and requires TradeSkillMaster 4.15 or later with AppHelper. Select your Forever region, ruleset, and faction under **Settings → General → Market management**." Marginator: "TSM has no public API for the age of its data. … a post-hook here sees every data set and can read its download time."
- Also: CraftWise's owner "bought TSM Premium" (#434), which does not show Premium is required. A search snippet of TSM's 2024 blog says the free tier includes "the TSM Desktop Application with TSM Price data". It is not Forever-specific and was not read directly: TSM's terms bar automated access to its website, so I did not open tradeskillmaster.com or its blog.
- Confidence: High on app + AppHelper; **Unknown** on Premium.

### C9. Use `"i:<id>"` or `TSM_API.ToItemString(link)` for TSM item strings. A user report says bare numbers and raw links raise errors, so wrap calls in `pcall`.
- Source: GearQuest Forever #23 (user JanitorHead, 7 Dec) https://github.com/Henrik8210/gear-quest-forever/issues/23 ; Omes-Digital/azeroth-oracle `docs/preflight/04-addon-apis.md` (Wayback copy of TSM's addon API docs)
- Tier: 3
- Evidence: "TSM wants an item string (`"i:<itemID>"`); a bare number or an item link raises an error, so wrap the call in `pcall`". azeroth-oracle: "`TSM_API.GetCustomPriceValue(customPriceStr, itemString)` returns `number` (copper) or nil".
- Confidence: Medium.

### C10. Adoption: Forever-only download counts for TSM vs Auctionator cannot be separated. Signals favour Auctionator as the default.
- Source: r1-forever-addons inventory (CurseForge, 10 Dec): Auctionator 227.8M and TSM 65.6M, both multi-flavour. r1-forever-economy C28 (Blizzard forum "Must have addons", 5 Nov, lists Auctionator). r1-addon-landscape C3 (TSM's CurseForge count understates its use).
- Tier: 2–3
- Evidence: nearly every Forever price consumer read here treats Auctionator as primary and TSM as fallback (SkillUp #488, Marginator "Auctionator is the only hard dependency", Naowh "Auto prefers Auctionator right after it scans").
- Confidence: Low on actual Forever usage shares. CurseForge pages and its API returned 403 to me on 10 Dec, so I could not re-check.

### C11. Auctionator gets data only from the player's own AH activity. Sources: "Full Scan" (summary mode by default), optional replicate mode (15-min gate), passive capture of every browse result, and searches made while selling. Autoscan is off by default.
- Source: installed Auctionator 359 (owner's `_forever_\Interface\AddOns\Auctionator`, read 10 Dec): `Source_ModernAH/IncrementalScan/Mixins/Frame.lua`, `Tabs/Auctionator/Mixins/ScanButton.lua`, `FullScan/Mixins/Frame.lua` L43–48, `Source/Config/Main.lua` L89, `Source_ModernAH/Config/Main.lua` L32–33
- Tier: 1 (shipped code)   Data period: v359, 2026-12-06
- Evidence: ScanButton: `if Auctionator.Config.Get(Auctionator.Config.Options.REPLICATE_SCAN) then … FullScanFrameRef:InitiateScan() else … IncrementalScanFrameRef:InitiateScan()`. Defaults: `[REPLICATE_SCAN] = false`, `[AUTOSCAN] = false`, `AUTOSCAN_INTERVAL = 15`. Incremental frame listens to `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` / `_ADDED` and calls `AddPrices` (so any browse adds prices). Replicate: `time() - self.state.TimeOfLastReplicateScan > 60 * 15`. Sell searches call `Database:SetPrice` (`Tabs/Selling/Mixins/SaleItem.lua` L503, L562, L762).
- Also supported by: the owner's saved variables show `["autoscan_2"] = false`, `["replicate_scan_3"] = false`.
- Confidence: High.

### C12. Auctionator 359 keys its price DB by ruleset plus the **player's** faction. It has no Blackwater detection, so scans at a neutral AH overwrite the faction market's prices. Before 359 the key was the ruleset alone.
- Source: installed Auctionator 359 `Source_ModernAH/Variables/Main.lua`; owner's `WTF/.../SavedVariables/Auctionator.lua`; Krool/KroolWorldForever `docs/research/data-sources/prices_and_addon_api.md` (researched 2026-11-10)
- Tier: 1 (code) / 3 (Krool)
- Evidence: `return " " .. (UnitFactionGroup("player"))` when `IsForever`, returned by `GetRegionalRulesetName() .. GetFaction()`. The owner's DB has the single key `["PvP Horde"]`. A grep of Auctionator for "blackwater|neutral" finds nothing. Krool (older build): "the key has no faction, so on one ruleset an Alliance alt's scans and a Horde alt's scans (and Blackwater-house scans) all write the same `"PvE"` table."
- Confidence: High for 359. The version that added faction is unknown (the Auctionator GitHub repo returns 404).

### C13. The Auctionator API returns the **last seen minimum** buyout, not an average. Age is in whole days. History is kept 21 days by default.
- Source: installed Auctionator 359 `Source/Database/Mixin.lua` (`GetPrice` returns `self.db[dbKey].m`; `m` = "Last seen minimum price"), `Source/API/v1/GetAuctionAge.lua`, `Source/Config/Main.lua` L111
- Tier: 1
- Evidence: `m=0   -- Last seen minimum price`; "Returns the number of days since the item was seen in the auction house, except if the number of days exceeds 21, then it returns nil"; `[PRICE_HISTORY_DAYS] = 21`. `RegisterForDBUpdate(callerID, callback)` exists in `Source_ModernAH/API/v1`.
- Confidence: High. Implication (inference): one bait listing becomes Kezan's loot value. This fits the r1 "AH outliers inflate GPH" complaints.

### C14. Naowh Forever can install a stand-in `Auctionator.API.v1` when Auctionator is not installed. Addons that detect Auctionator by its API table get Naowh's prices. Kezan detects by addon name, so it would not see them.
- Source: naowh-gaming/NaowhForever `NaowhForever_QoL/Loot/PriceShare.lua` (last commit 2026-12-09) https://github.com/naowh-gaming/NaowhForever/blob/HEAD/NaowhForever_QoL/Loot/PriceShare.lua ; Kezan `AuctionatorPrices.lua` L11 (`C_AddOns.IsAddOnLoaded("Auctionator") and Auctionator ~= nil`)
- Tier: 1 (code)
- Evidence: "Prices for Other Addons, Auctionator's price API answered from Auction Prices while Auctionator is not installed."; setting help: "Addons that read Auctionator's prices get these prices while Auctionator is not installed."
- Also supported by: virasio/WoW-Lootoman #72 (2 Dec), a request to "Decide by the API table rather than the addon name" https://github.com/virasio/WoW-Lootoman/issues/72
- Confidence: High.

### C15. Goldwright exposes a documented, stable public API, `GoldwrightAPI.GetPrice(item, kind)` with kinds "normal", "min" and "disenchant". It was built for farm/GPH trackers and needs no scan (daily data pack). Licence: all rights reserved, read-and-use.
- Source: goldwrightapp/goldwright-addon `Goldwright/API.lua` (0.7.14, 2026-12-06) https://github.com/goldwrightapp/goldwright-addon/blob/HEAD/Goldwright/API.lua ; issue #92 https://github.com/goldwrightapp/goldwright-addon/issues/92 ; README
- Tier: 1 (author's code/docs)
- Evidence: "Prices for other add-ons (goldwright-addon #92): farm and gold-per-hour trackers such as Kiwi Farm value loot with them. The global `GoldwrightAPI` is the public part of Goldwright and keeps working the same way from version to version". "Prices are for the player's own auction house (region, realm type, faction) … the data pack, or the player's own full scan or search of the item when that is newer". README: "Goldwright Data … holds the daily prices for every WoW Forever region". "Copyright Goldwright. All rights reserved. You may read the code here and use the add-on in the game."
- Also supported by: Kiwi Farm added it on 2026-12-06 ("Add Goldwright as a price source"). Downloads: Goldwright 36,398, Goldwright Data 63,695 (r1 inventory).
- Confidence: High.

### C16. AHledger exposes `AHledgerAPI` with `GetPrice` (median, minBuyout, soldPerDay, snapshot) and `GetMedian`. Prices come from player scans pooled at ahledger.com and synced every 30 minutes. It is free to use if you show the credit.
- Source: DeepCapt/ahledger-sync `addon/AHledger/API.lua` (last change 2026-11-16) https://github.com/DeepCapt/ahledger-sync/blob/HEAD/addon/AHledger/API.lua
- Tier: 1 (author's code)
- Evidence: "refreshed every 30 minutes by AHledger sync from the scans players send to ahledger.com"; "Terms, the same as the web API's: free to use, and show the credit (AHledgerAPI.CREDIT)". README: "Source-available, all rights reserved".
- Also: 72,279 DL (r1). The price only refreshes for players who run the AHledger sync desktop app.
- Confidence: High.

### C17. auxForever exposes `AuxForeverAPI` (`IsReady`, `GetLatestPrice`, `GetUsualPrice`, each returning price and age in days), from the player's own scans. Random suffixes are priced separately.
- Source: TylerHampton/aux-forever `docs/api.md` https://github.com/TylerHampton/aux-forever/blob/HEAD/docs/api.md
- Tier: 1
- Evidence: "this table will not [change]. New functions may be added"; "Prices are in copper, per item, for the player's realm and faction. aux learns them when the player searches or runs a Full scan". Repo licence MIT (GitHub). r1 lists the CurseForge build as ARR with 60,582 DL.
- Also supported by: DeleteCheapestItem calls `AuxForeverAPI.GetLatestPrice` (installed copy).
- Confidence: High.

### C18. Other in-game data addons: Naowh Forever ships every Forever AH's lowest price, built from Blizzard's API at each release (evening price releases), but has no public API beyond the Auctionator stand-in (C14). Oribos Exchange-Forever has `OEMarketInfo`, but it is unmaintained and its data is frozen. GoldScout has no public API that I found.
- Source: NaowhForever `NaowhForever_AuctionData/README.md` and `LICENSE.md` (all rights reserved) https://github.com/naowh-gaming/NaowhForever ; ZiiMs/OribosExchange-Forever README (LGPL-3.0) https://github.com/ZiiMs/OribosExchange-Forever ; Alkhara/GoldScout-WoW README (code MIT)
- Tier: 1
- Evidence: Naowh: "a price release (`<version>-prices.<n>` …) goes out every evening"; "Blizzard lists five houses per faction and region, one of them empty. Which one is the player's is found in game, from the player's own scan". OE: "This Forever port is **no longer maintained**"; "Same data API for other addons: `OEMarketInfo(itemId, table)`"; "the data shipped here no longer changes". GoldScout: "about once an hour it brings Blizzard's auction house snapshot for your realm into GoldScout" (via its companion app).
- Confidence: High for what each ships. Medium that GoldScout has no API (code search only).

### C19. Umbral Market offers a free JSON API and **build-time fallback Lua tables** (per region × realm type, Alliance/Horde/Blackwater). Terms: visible "Data by Umbral Market" credit, no resale or re-publishing as a feed.
- Source: Cayan93/wow-forever-price-api README https://github.com/Cayan93/wow-forever-price-api ; https://umbralmarket.com/forever/data/fallback/us-pve.lua (fetched 10 Dec)
- Tier: 2 (provider's own terms)   Data period: scan 2026-12-10 06:00 UTC
- Evidence: "Free for hobby and commercial projects, on one condition: … show a visible link "Data by Umbral Market""; "An addon cannot ask the web in game. For players without a scan … bundle our table at build time and read it as the last price source"; the file header says "Market value in copper per unit (average of the cheapest 15% of units), profession reagents and crafted items". It has 1,600 Alliance, 1,608 Horde and 1,084 Blackwater items (US PvE).
- Confidence: High on terms and content. See C20 for the Blizzard-terms risk.

### C20. Blizzard's Developer API terms cap data retention at 30 days and bar transferring the data to third parties. Price tables derived from the Blizzard API and bundled in an addon release are therefore a compliance risk.
- Source: Blizzard Developer API Terms of Use, "Last updated October 1, 2019" https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use
- Tier: 1
- Evidence: "You must implement a maximum 30-day TTL (time-to-live) policy for all Data obtained through our APIs."; "You are not allowed to sell, license or otherwise transfer the Data to any third party."
- Also supported by: Krool research reaches the same reading ("Treat it as off-limits unless the owner accepts that reading"). SkillUp #561 rejected a bundled snapshot: "prices must be live, and a snapshot is not."
- Confidence: High on the text. How it applies to Umbral, Naowh or Goldwright bundles is my inference, not a ruling.

### C21. AH structure: Blizzard's undocumented Forever Game Data API lists 15 houses per region: five each named "Alliance Auction House", "Horde Auction House" and "Blackwater Auction House". The ruleset parameter does not filter them.
- Source: "WoW: Forever API: what works so far, plus a TS client", Blizzard API forum, vman-2993, 2026-11-06 (post 3) https://us.forums.blizzard.com/en/blizzard/t/wow-forever-api-what-works-so-far-plus-a-ts-client/60334/3
- Tier: 2 (developer probe of Blizzard's own API; no staff reply)
- Evidence: "House IDs are 110–121 and 123–125. That's five each of "Alliance Auction House", "Horde Auction House" and "Blackwater Auction House"."; "Every ruleset currently lists the same houses with identical auctions."; "Some houses are empty: 112, 115 and 118".
- Also supported by: Naowh AuctionData README (C18): "five houses per faction and region, one of them empty".
- Confidence: Medium-High on the API shape.

### C22. The five triples map to rulesets: US PvP 110/113/116, Normal 111/114/117, an empty "Reserved" set 112/115/118, RP 119/120/121 and RP-PvP 123/124/125, each as (Alliance, Horde, Blackwater). Blackwater is per ruleset and much thinner (US Normal: 60,593 listings vs 366,449 Alliance and 375,554 Horde).
- Source: Umbral Market `GET /api/forever/v1/houses?region=us` (fetched 2026-12-10, `updated` 1796882400 = 2026-12-10 06:00 UTC)
- Tier: 3 (third-party inference; the response itself says `"confirmed":false`)
- Evidence: `{"set":"B","ruleset":"normal","label":"PvE",…,"houses":{"alliance":111,"horde":114,"neutral":117},"listings":{"alliance":366449,"horde":375554,"neutral":60593}`; set C `"label":"Reserved","empty":true`.
- Also supported by: outof.games lists "US Normal" Alliance #111, Horde #114, Blackwater #117 (r1-forever-economy C2), which is an independent mapping. TSM `normal-alliance` Black Lotus marketValue 135,159c vs Umbral PvE-Alliance 132,533c (C23), so the data is consistent. Blizzard's ruleset article says only "Factions also remain separate" and does not mention the AH (re-read 10 Dec, https://news.blizzard.com/en-us/article/24302070/).
- Confidence: Medium. This is the best available confirmation of "one AH per region × ruleset × faction, plus a Blackwater AH per ruleset". No Blizzard statement exists.

### C23. Faction AH and Blackwater prices diverge for some items. In US PvE, Umbral market values on 10 Dec were: Iron Ore 390c Alliance, 437c Horde, **808c Blackwater**; Linen Cloth 26/26/21c; Black Lotus 132,533/124,647/126,250c.
- Source: https://umbralmarket.com/forever/data/fallback/us-pve.lua (fetched 2026-12-10); TSM https://public-data.tradeskillmaster.com/forever/us/realm/normal-alliance/items.csv (Iron Ore marketValue 357, Black Lotus 135,159, Linen 27)
- Tier: 2–3   Data period: 2026-12-10 snapshot
- Evidence: (parsed from the Lua table) `alliance[2772]=390`, `horde[2772]=437`, `blackwater[2772]=808`.
- Confidence: Medium (one snapshot).

### C24. The Blackwater AH takes a 15% cut and the faction AHs 5%. No C_AuctionHouse function in the Forever build reports which house is open or its cut.
- Source: r1-forever-economy C2 (ConquestCapped, TwistedVoxel, tier 3); Forever `AuctionHouseDocumentation.lua` @733304d (1.60.1.71346) https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua
- Tier: 3 (cut) / 1 (API)
- Evidence: a grep of the Forever AH docs for "Cut|Neutral|Faction|Fee|HouseType" finds no match. The `Get*` functions listed cover auctions, bids, search results and replicate items only.
- Contra: loot-logic said "There is no neutral AH that players can post on" (r1-forever-api C13). This is outweighed by Blizzard's API house names (C21) and the 60k Blackwater listings (C22).
- Confidence: Medium (cut); High (no API).

### C25. Addons that do handle Blackwater detect it from the auctioneer NPC or the zone, then keep separate price tables. Naowh Forever: NPC faction ≠ player faction and the zone isn't friendly; it also exposes "other house" prices. Goldwright: neutral map/zone list (Booty Bay, Gadgetzan, Everlook), tooltip lines for Alliance/Horde/Blackwater, and its API returns the player's faction house.
- Source: NaowhForever `AuctionPrices.lua` L108–113, L862–865; goldwright-addon `Goldwright/Scan.lua` L41–51 and L115–122, `Core.lua` L48 and L470
- Tier: 1 (code)
- Evidence: Naowh: `Visit(UnitExists("npc") and UnitFactionGroup("npc") ~= UnitFactionGroup("player") and C_PvP.GetZonePVPInfo() ~= FRIENDLY)`; Goldwright: "Q2 (open): which auction houses are Blackwater. Until confirmed, the neutral towns count"; `local NEUTRAL_ZONES = { ["Booty Bay"] = true, ["Gadgetzan"] = true, ["Everlook"] = true }`.
- Also supported by: per r1-forever-addons C12, Forever Profiteer, Forever Ledger, GoldScout and GoldCraftForever advertise Blackwater prices. Not handled: Auctionator (C12) and TSM (C6).
- Confidence: High (code). No addon was found that values an item as max(faction net, Blackwater net), i.e. price after the 5% vs 15% cut.

### C26. TSM's Forever region sale data is well populated. US has 7,904 items, of which 194 have zero `avgSalePrice` (EU: 155 of 7,907). This contradicts a third-party claim of "0 for 659 of 1,128 US items".
- Source: https://public-data.tradeskillmaster.com/forever/us/region/items.csv (and /eu/), fetched 2026-12-10, updatedAt 2026-12-09
- Tier: 1
- Evidence: (counted from the CSV) us 7904 rows, 194 with `avgSalePrice` 0, 680 with `soldPerDay` 0. Linen Cloth: `marketValue 28, avgSalePrice 24, saleRate 0.917, soldPerDay 7448.333`.
- Also supported by: CraftWise #434 comment: "7,616 of them have a non-zero sale average, so the "zero for half the items" report does not hold for EU."
- Confidence: High (today's file). The 659/1,128 claim probably came from an early file.

## Contradictions
- **Is TSM data in Forever "unverified"?** r1 (mmonster "not tested", wowcalc "not verified", r1-forever-addons C19) vs C1–C3 here. The r1 sources are earlier or untested guides. The code reads and Marginator's in-game read are later and first-hand, so I take TSM data as present.
- **RP rulesets in TSM:** r1-forever-api C32 found 404s for RP. Those slugs were wrong; `roleplay-*` and `roleplay-pvp-*` exist (C5).
- **Which ruleset owns which Blizzard house:** Umbral and outof.games label them (C22). Naowh says the player's house "is found in game, from the player's own scan", and Krool cites "The API doesn't say which group of three houses … is which ruleset". The labelling is inferred, not documented. Price agreement with TSM's normal-alliance file supports Umbral's mapping.
- **Region-wide vs ruleset AH:** the forum probe saw identical auctions under every ruleset ID. That reflects an API quirk (the ruleset parameter doesn't filter), not one shared AH: the house IDs within differ.
- **Auctionator key:** Krool (10–19 Nov) saw a ruleset-only key ("PvE"); 359 adds faction. This is a version difference, not a conflict.

## Gaps and leads
- **TSM Premium** requirement for Forever data: not established. TSM's site blocks automated access by its own terms, which I respected. The owner (as a human) can check tradeskillmaster.com pricing or Desktop App settings.
- **Second in-game confirmation** that `DBMarket` and `DBRegion*` return values (only `DBMinBuyout` is confirmed, by one developer). Cheap owner probe: `/run print(TSM_API.GetCustomPriceValue("DBMarket","i:2589"), TSM_API.GetCustomPriceValue("DBRegionSaleAvg","i:2589"))`.
- **Forever-only adoption** of TSM vs Auctionator: CurseForge (pages and API) returned 403 on 10 Dec. Wago/WowUp were not checked.
- **What TSM does at Blackwater:** whether TSM's in-game AH scan at a neutral house pollutes its upload. Not checked.
- **Blizzard statement on AH scope:** none found in news, the deep-dive recap, or hotfix searches.
- Not examined: Forever Profiteer, Midas, AuctionGoblin, AHDB (`_G.AuctionDB`, undocumented per r1), "Forever Price Broker", Goonberg Terminal (a guild price-sharing addon Naowh reads).
- Licensing (inference for the writer): reading `TSM_API`, `GoldwrightAPI`, `AHledgerAPI` and `AuxForeverAPI` at runtime is the use each author intends. Reading TSM's `AppData.lua` directly (as SimpleMarketValue does) or bundling Blizzard-derived tables (C20) is not.

## Sources consulted but not used
- https://wowforeveraddons.com/articles/tsm-wow-forever — tier 3, updated 23 Nov; says TSM works via desktop app but names no price sources.
- https://www.playnews.gg/en/news/wow-forever-blizzard-changes-everything-and-plans-to-link-auction-houses-if-a-ruleset-dries-up — 403; search snippet only ("link auction houses if a ruleset dries up").
- https://www.warcrafttavern.com/forever/guides/rulesets/ — no AH content.
- https://news.blizzard.com/en-us/article/24303313 — Deep Dive recap; no AH content.
- blog.tradeskillmaster.com / tradeskillmaster.com — not read: TSM's terms bar automated tools. Post titles were listed via a WP JSON index only: TSM v4.15.1–v4.15.12 changelogs, 4 Nov–4 Dec 2026.
- PonchoAndy/DayTrader #10 — restates TSM's DBMarket method; nothing Forever-specific.
- Tharavol/ShoppingConverter #43 — confirms TSM v4.15.9 declares 16001 and `WOW_PROJECT_ID` = 18 (CAMELOT); no price values.
