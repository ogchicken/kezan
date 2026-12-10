# Verification A: r1-addon-landscape.md, r1-forever-addons.md, r2-competitor-deepdive.md, r3-consumables-coverage.md

Method: I re-fetched CurseForge project pages as raw HTML with curl on 10 Dec 2026 and extracted the text. I also used the CurseForge files, changelog and comments APIs, the Kiwi Farm source on GitHub, the Forever Ledger GUIDE.md, the GoldScout DATA_LICENSE and homepage, and `gh` for the Gold Forever repo. I also read 37 more Forever "gold per hour" trackers from the CurseForge Forever-filtered search, which reports 201 results; I read the first page of 46 via WebFetch. Note: the scratchpad already held cached `p_*.html` copies of about 78 pages from a researcher's session. I used them only where my own fresh fetch got a 403 (Auctionator, Disenchantry), and I say so below.

## Summary
Checked 20 claims: 13 Confirmed, 4 Corrected, 0 Outdated, 0 Contested, 0 Unsupported, 1 Refuted, 2 Unverified (partly).

Per-addon facts and download counts hold up well: every number I re-read matched, or had drifted by under 0.5% since the researcher's fetch. Three of the load-bearing "nobody offers X" claims are wrong as worded:

- **Estimate-vs-realised per farm (r2#C9, r1-forever#C9 gap) is refuted.** Farmin' Forever (2,144 DL) ties AH postings, vendor sales and trades back to the farm session. It replaces the estimate with the received payment.
- **Conversion-aware valuation (r2#C6) exists in two micro-addons.** Farmin' Forever tracks crafting, smelting and disenchanting of farm items. Plunder Per Hour (309 DL) says "Disenchanting doesn't count as income."
- **Consumable cost per session (r3#C6) is offered by Per Hour (68.8K multi) and Plunder Per Hour.** Both deduct used consumables per session. Forever Consumable HUD is not the only claimant.

The defensible versions are: none of these is offered by a *popular or leading* tracker (Yield, GoldScout, BT Farmer, Kiwi, ForeverGold), and none is framed for raids. The Kezan differentiation argument should rest on "unserved at scale and done badly", not "unserved".

Party totals (r2#C3) and non-crafter make-vs-buy (r3) held up under a wider search.

The notes also leave out several sizeable Forever-flavoured gold addons:
- **AuctionMaster:** 3.34M multi, "WoW Forever as the main focus", with a ledger and a public price API.
- **Disenchantry:** 1.2M, Retail+Forever.
- **WorthIt:** 1.33M multi, Forever flavour, with MyFarms.
- **Hammerprice**, **GoldETA** (7.6K) and **Grinding Made Simple** (7.2K).

## Results

### r1-forever-addons.md#C3: Confirmed
Claim: Forever-only download leaders are SkillUp Forever 4,890,173; Mastercraft 2,619,670; BT Tradeskills 711,230; BT Farmer 557,543; GoldScout 493,738; ForeverGold 135,863; Yield 74,306.
Checked: fresh curl of each project page, 10 Dec 2026. The Downloads fields read SkillUp "4,890,173", Mastercraft "2,619,670", BT Tradeskills "711,230", BT Farmer "557,543", GoldScout "495,481" (grown since the researcher's read), ForeverGold "135,863", Yield "74,306". Flavors on all of them: "Forever" only.
Independent support: the CurseForge files API per-file counts are consistent (see r2#C15).
Caveat: the "largest gold-relevant" ranking leaves out AuctionMaster (3,344,315, Retail/Forever/MoP, "WoW Forever as the main focus") and Disenchantry (1,200,214, Retail+Forever, created 2 months ago; cached page). Both are multi-flavour, so "Forever-only" is technically intact.
Confidence after check: High

### r1-forever-addons.md#C4: Confirmed
Claim: Gold Forever has 2,202 DL, is All Rights Reserved and source-available, and all 25 open GitHub issues are by the developer.
Checked: https://www.curseforge.com/wow/addons/gold-forever — "2,202", "All Rights Reserved", Flavors "Retail Forever", updated 5 days ago. `gh api repos/gold-forever/addon` gives open_issues_count 25, licence NOASSERTION, pushed 2026-12-10. `gh issue list` authors: magnusev ×25.
Independent support: n/a (first-party data)
Confidence after check: High

### r1-forever-addons.md#C5: Confirmed
Claim: Yield is MIT with 74,306 DL, and offers zone/subzone + world map stats, Auctionator pricing with vendor fallback, outlier removal, compare two sessions + CSV, LDB, and multi-character history.
Checked: https://www.curseforge.com/wow/addons/yield — "Zone and subzone filters, and world map stats"; "Item values from Auctionator , falling back to the vendor price"; "Right-click an outlier drop…"; "compare two side by side … export to CSV. History can add up all your characters"; "a LibDataBroker feed"; "Steady early gold/h". Licence "MIT License".
Independent support: Yield changelog (API file 10123815) adds TSM in 0.7.4 and 0.8.2.
Note: the page says "Only your own loot … Items other group members win are never counted" and also "Group loot counts toward gold/h". The changelog's opt-in "Groupmates' loot" is a separate tooltip total.
Confidence after check: High

### r2-competitor-deepdive.md#C1: Confirmed
Claim: Yield ships community requests within days (vendor-only list in 0.8.6, group loot in 0.8.3, 7-day stale→vendor in 0.5.0, TSM sources in 0.8.2).
Checked: https://www.curseforge.com/api/v1/mods/1722333/files/10123815/change-log — 0.8.6: "New "Vendor price only" list (community suggestion)"; 0.8.3: "Most of this release comes straight from community suggestions"; 0.5.0: "AH prices older than 7 days fall back to the vendor price"; 0.8.2: "market value … region market value or region sale average". File dates from the files API: 0.8.6 on 2026-12-07, 0.8.3 on 2026-12-01.
Independent support: none (first-party changelog)
Confidence after check: High

### r2-competitor-deepdive.md#C2: Confirmed
Claim: Yield's crafted-items tracking double-counts materials by design.
Checked: Yield changelog 0.8.3 — "items you create yourself are priced and counted like loot. The materials they use up stay counted too." The Yield page has 0 matches for repair, expense or spend.
Confidence after check: High

### r2-competitor-deepdive.md#C4: Confirmed
Claim: Per-item manual price exists in Kiwi Farm (long-standing) and in ForeverGold (v1.16.0).
Checked: KiwiFarm.lua (raw GitHub) — line 150 `priceByItem = {}`, line 669 `if source == 'user' then`, line 2111 "Set a custom price for:". ForeverGold changelog (file 10072574) — "Set your own price for an item. Right-click an item in a loot list and choose "Set my price..."".
Independent support: two more trackers have it, which the notes don't list. Haul's page says values are "per item, visible, and adjustable". Resource Farmer (89 DL) has "/rf price [item] 1g20s".
Confidence after check: High

### r2-competitor-deepdive.md#C6: Corrected
Claim: Conversion-aware valuation (disenchant, mote→primal, crafted net of materials) is requested and no tracker offers it.
Finding: two Forever micro-trackers offer parts of it:
- Farmin' Forever (2,144 DL, ARR, v0.15.0 of 15 Nov 2026) — https://www.curseforge.com/wow/addons/farmin-forever — "For selling, mailing to alts, crafting, smelting or disenchanting, press Enable auto tracking … tracks matching farm items"; "Use Sales, Crafting / DE and Mail to view your records. Enter extra material costs through Needs attention". Its changelog says: "Record crafting costs manually with tracked materials used from AH or Vendors."
- Plunder Per Hour (309 DL, MIT) — "Disenchanting doesn't count as income."

Converter tools outside sessions also exist: Disenchantry (1.2M, Retail+Forever, cached page) — "compare the auction value of received materials with the recorded auction value of disenchanted items". WorthIt (Forever flavour) has DE, prospect and mill calculators. None of the leaders (Yield, GoldScout, BT Farmer, Kiwi, MoneyLooter, ForeverGold) handles conversions within a session. The requests quoted in the note are real.
Corrected wording: "No popular tracker offers it; two micro-addons (≤2.2K DL) do in part."
Confidence after check: Medium (Farmin' Forever's valuation logic is described only briefly; not tested)

### r2-competitor-deepdive.md#C9 (and r1-forever-addons.md#C9 "gap"): Refuted
Claim: No tracker links a farm session's estimated item value to what those items later realised.
Finding: Farmin' Forever does exactly this. https://www.curseforge.com/wow/addons/farmin-forever — "New eligible postings contribute to Incoming Auction Gold (Est.)"; "When you collect matching auction-sale mail, the recorded payment moves into Farm Gold and replaces the outstanding estimate"; "Grey items contribute their vendor value … When a matching vendor sale is recorded, its payment replaces that value"; "Sales are limited to the quantity actually found in that session"; and player trades are credited to the session.
Context: 2,144 DL total; latest file 0.15.0 (15 Nov) has 1,468 downloads; single developer; last update 24 days ago; the user must click "Track auctions" before posting. The feature exists, but nobody has adopted it. Kezan could still do it better, but the note should not say "nobody offers it".
Confidence after check: High that the feature is described. Untested in game.

### r2-competitor-deepdive.md#C3: Confirmed
Claim: No tracker offers an accurate combined duo/party total that counts every member's items. Yield's version is chat-based and approximate, and Lootify separates party loot.
Checked: Yield changelog 0.8.3 — "approximate since it's matched by name". Lootify page — "Dedicated Party Loot tab that monitors group member drops … separated from your personal Gold-per-Hour". BT Farmer — "count your share of the coin".
Independent support / nuance: Gold per Second (45 DL) — https://www.curseforge.com/wow/addons/gold-per-second — offers a "Details-style meter to race your group on gold looted". It shares data over addon comms, but "Only your looted gold and session time are shared", so it counts coin, not items. Grep of 37 more Forever GPH trackers found no item-accurate party total.
Confidence after check: High (Medium on exhaustiveness: 155 of the 201 search results were not read)

### r2-competitor-deepdive.md#C7: Confirmed (with additions)
Claim: Net-of-spending GPH exists in mid-tier trackers (Per Hour, Time-Is-Money, Haul, GoldPerHour Forever), not in the leaders.
Checked: Per Hour — "Expenses: used consumables, items handed in for quests, personal repairs and paid flights". Time-Is-Money — "a per-source breakdown … shown net after repairs". Leader pages (Yield, GoldScout, BT Farmer, Kiwi, MoneyLooter, Lootify, LootAppraiser R) have 0 matches for repair, expense or spend. KiwiFarm.lua has no repair or MERCHANT handling.
Additions: Plunder Per Hour — "repair bills, and the consumables you use (potions, flasks, food, ammo) at what they'd cost to replace, are subtracted from gold/hr". GoldTrail (300 DL) — "records loot, coin, time and expenses … gold per hour, net". pH: Per Hour Metrics (1,774 DL) also tracks expenses.
Minor correction: GoldPerHour Forever's expenses are in its Cashflow dashboard. Its session meter is "split by where the gold came from" and is not stated to be net, so it doesn't clearly belong in a "net GPH" row.
Confidence after check: High

### r2-competitor-deepdive.md#C8: Confirmed
Claim: ForeverGold counts only realised coin, and shows AH value only as a separate "potential" figure.
Checked: https://www.curseforge.com/wow/addons/forevergold — "Every figure is coin you actually gained or spent. Nothing is guessed or valued at market price."; "These are always labelled "potential" and never counted in your gold". Changelog: "Realized P/L stays blank for items you never bought on the AH."
Confidence after check: High

### r2-competitor-deepdive.md#C10: Confirmed
Claim: Kiwi Farm's Forever-only files have about 80K downloads, and 2.29-forever got 33,001.
Checked: https://www.curseforge.com/api/v1/mods/350500/files — 2.30-forever 14,710 (9 Dec); 2.29-forever 33,001 (4 Dec); 2.27-forever 31,553 (14 Oct, pre-launch). Sum 79,264. Each is tagged only with 1.60.1. Project total is now 1,642,623.
Confidence after check: Medium (auto-update inflation, as the note says)

### r2-competitor-deepdive.md#C12: Confirmed
Claim: GoldScout reports 2,433 contributors, 4,296 mobs and 3,930,684 kills, and its data licence forbids reuse in other addons.
Checked: https://wowgoldscout.com/ — "2,433 contributors", "4,296 mobs with drop rates", "3,930,684 kills recorded", "Last updated December 10, 2026". DATA_LICENSE.md: "include the Data, or anything derived from it, in another addon, app," and "use the Data to build or improve a product or service that competes with".
Confidence after check: High for the licence; Medium for the self-reported counts

### r2-competitor-deepdive.md#C15: Confirmed
Claim: Per-release downloads are Yield 0.8.6 16,746 and BT Farmer v1.53.0 13,627.
Checked: the files API — Yield "0.8.6 16746 2026-12-07"; BT Farmer "v1.53.0-forever 13627 2026-12-09". BT Farmer shipped 6 Forever files between 8 and 10 Dec.
Confidence after check: Low as an active-user estimate (per the note); the numbers themselves are accurate

### r3-consumables-coverage.md#C3: Confirmed
Claim: Raid Consumables Checklist has 906 DL, was created about 4 Dec, scales amounts with raid length and prices the missing items via Auctionator.
Checked: https://www.curseforge.com/wow/addons/raid-consume-checklist — Downloads "906", Created "6 days ago"; "Amounts scale with the raid and its length (1 to 6 hours)"; "Price of every item and the total cost of what you're missing"; "One-click Auctionator shopping list". Spot-checked ConsumableGuide "384" ("AH prices and the list's cost come from Auctionator's scans") and ForeverRaidConsumables "151" ("cheapest combination of elixirs").
Confidence after check: High

### r3-consumables-coverage.md#C7/C8: Confirmed
Claim: Forever Ledger (16,478 DL, MIT) names "raid consumables to buy" as a shopping-list use, and its make-vs-buy is limited to your own recipes.
Checked: https://www.curseforge.com/wow/addons/forever-ledger — "Twink gear to watch for or raid consumables to buy". GUIDE.md (raw GitHub) — "Craft or buy: hover an item one of your recipes makes…"; "tick Any price (bottom of the list) for the whole list, for raid prep".
Confidence after check: High

### r3-consumables-coverage.md#C6 + "What is precisely missing" #2: Corrected
Claim: Forever Consumable HUD (102 DL) is the only addon that claims to track the gold cost of consumables consumed. Consumption-based cost per raid night is unserved.
Finding: FCH's page is confirmed: "Consumable Costs — Optional expense tracking…", "disabled by default", 102 DL, created 2 days ago. But two session trackers already value *consumed* consumables:
- Per Hour (68,804 DL multi, Forever) — "Expenses: used consumables … personal repairs".
- Plunder Per Hour — consumables used "at what they'd cost to replace" plus repairs, and "Kits" per farm listing what to buy.

Neither is framed around raids. Plunder auto-pauses "in a dungeon during an open-world session". Shmoney tracks "A session inside an instance … so new raids and 5-mans get real gold/hour numbers", but that figure is gross.
Corrected wording: "Consumption-based cost exists per farming session (Per Hour, Plunder), but no addon presents it as per raid night or per week, together with repairs."
Confidence after check: Medium

### r3-consumables-coverage.md#C13 / "make-vs-buy for non-crafters unserved": Confirmed (Unverified on exhaustiveness)
Claim: Only GoldCraftForever prices every recipe, including unlearned ones. No addon offers make-vs-buy for a non-crafter in a consumer or raid context.
Checked: https://www.curseforge.com/wow/addons/goldcraftforever — "All 2,400+ WoW Forever recipes are built in, so you can see what a profession earns before you train it"; "Every recipe with cost to buy, cost if you farm, sale price, profit both ways". Counter-candidates checked:
- AuctionMaster: "lists all recipes known across your characters".
- Forever Ledger: "one of your recipes".
- Mastercraft: "Crafters … craft orders" with no costing.
- Hammerprice (cached page): "a Training view for unlearned recipes", which is crafter-oriented.

None is a consumer make-vs-buy.
Tried: the CurseForge search API returned a Cloudflare 403 via curl, so I could not run a "craft or buy" search on the Forever flavour. The absence rests on the pages above.
Confidence after check: Medium

### r3-consumables-coverage.md#C10: Confirmed
Claim: Mastercraft has no raid-consumable feature. Its shopping list is for profession levelling.
Checked: https://www.curseforge.com/wow/addons/mastercraft — "Shopping list - what your guide still needs, minus what you already own, with prices"; "Crafters finds players with Mastercraft who craft, online now on your server". The description has no consumable, flask or raid terms.
Confidence after check: High

### r1-addon-landscape.md#C1/C2/C11/C18: Confirmed
Claim: Auctionator has 227,767,927 DL (Forever); TSM has 65,618,322 (Forever); Postal has 35,739,261 with no Forever flavour; WorthIt has 1,328,565 (Forever) with conversions and MyFarms.
Checked:
- TSM fresh: "65,618,322", Flavors "Retail Forever MoP Classic".
- Postal fresh: "35,739,261", Flavors "Retail, MoP Classic, Classic, Classic TBC".
- WorthIt fresh: "1,328,565", Flavors include "Forever"; "Disenchanting, Prospecting, Milling…"; MyFarms "Calculate your session's estimated Gold Per Hour".
- Auctionator: fresh fetch got a 403. The cached p_auctionator copy shows "227,767,927".

Note: WorthIt's conversions are flip calculators, not in-session conversion accounting, so they don't affect r2#C6.
Confidence after check: High

### r1-forever-addons.md#C19 / TSM Forever data: Unverified (not attempted beyond scope)
Claim: TSM's Forever price-data status is unverified.
Tried: not re-checked. tradeskillmaster.com blocks automated access by policy (the note's own finding), and that is outside this verifier's focus. Indirect evidence, without confirming TSM's data feed: Yield's 0.8.2 TSM region sources, Plunder and Shmoney defaulting to "TSM's region sale average", and Hammerprice's "hourly WoW: Forever network prices".
Confidence after check: Low (unchanged)

## Other issues noticed
- **Omitted sizeable Forever addons.** The researcher's own cache contains these pages, but no notes file mentions them:
  - AuctionMaster: 3.34M multi; "WoW Forever as the main focus"; AH scan, Sell Advisor, a Trading Ledger "factoring in what you paid for bought, crafted, and looted goods", and an "Addon API: Other addons can access AuctionMaster's prices" (a possible extra price source for Kezan).
  - Disenchantry: 1.2M, Retail+Forever, DE profit estimates.
  - Hammerprice: 1,959; TSM-style with Forever network prices.

  Not in the r1-forever or r2 matrices:
  - WorthIt: Forever flavour, 1.33M multi, MyFarms recorder.
  - GoldETA: 7.6K.
  - Grinding Made Simple: 7.2K.
  - Shmoney: tracks raid/instance sessions and has a guild leaderboard.
  - GoldTrail: net per run.
  - Gold per Second: party coin meter.
- **Saturation is understated if anything.** The Forever-filtered CurseForge search for "gold per hour" returns 201 projects (WebFetch, 10 Dec). r1-forever's "25+" trackers is a floor.
- **The "nobody offers X" claims all rest on reading leader pages plus a handful of mid-tier ones.** The micro-addon long tail (most under 2K DL and days to weeks old, often AI-assisted) contains most of the "missing" features on paper. The defensible claim is about adoption and quality, not existence.
- **Auctioneer contradiction between notes:** r1-addon-landscape#C23 ("no Forever") and r1-forever ("Auctioneer (Forever) 375,727") are both right. The original project has no Forever file, and a separate GPLv2 port exists (confirmed: Flavors "Forever", 375,727).
- **r2 matrix:** Plunder Per Hour should appear in several rows: net-of-spending (Y), conversion (DE not income), greys/soulbound at vendor (Y), per-item exclude (Y), and "solo vs group rates". Farmin' Forever should appear under sales accounting and estimate-vs-realised (Y).
