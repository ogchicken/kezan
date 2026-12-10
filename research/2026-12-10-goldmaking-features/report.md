# Which features should Kezan build next for WoW: Forever gold-makers?

*As of 10 December 2026 · 42 claims independently verified (6 corrected, 1 refuted, 1 contested) · Full evidence: evidence.md*

## Bottom line

- **Kezan's core feature is already a commodity, so it has to win on trust, not on feature count.** A Forever-filtered CurseForge search for "gold per hour" returns 201 projects [1]. Kezan's closest match, Yield (MIT), shipped five community requests between 27 Nov and 7 Dec, one of them on the day it was asked for [2]. (High)
- **Next: make the valuation believable.** That means per-item value rules (vendor-only, fixed price, exclude), price age and outlier handling with an automatic "without the biggest drop" figure, net-of-spending GPH, and TSM as a second price source. Users of at least four trackers ask for these [3][4][5][6]. A viewer who tracked his own runs measured 40 g/h, where the creator claimed 65–75 g/h for non-enchanters [7]. Auctionator gives Kezan only the last minimum buyout it saw [8]. (Medium)
- **Soon: conversions and realised gold.** Valuation that accounts for disenchants and crafts, and "estimated versus actually sold", exist only in small trackers: Plunder Per Hour (309 downloads) and Farmin' Forever (2,144) [9][10]. None of the leaders has them [11][12][13]. These features already exist; no addon people actually use does them well. That is the opening. (Medium)
- **A raid-night cost view is the best new opportunity, but it is early and small.** Raid consumables have dominated economy talk since raids opened on 9 Dec, with 100–500 g a night reported [14][15]. Priced shopping-list addons already exist, but the largest has 906 downloads [16]. Per-session consumable cost exists only for farming sessions, so no addon reports what a raid night actually cost in consumables used plus repairs [17][9]. (Low)
- **Don't build** AH scanning or posting, crafting queues, gathering maps, junk selling or plain tooltip prices. Maintained addons already serve each of these on Forever, some with millions of downloads. Every AH post, cancel or buy also needs its own click [18][19][20][21]. (High)
- **Forever's API supports every recommended feature.** TSM publishes data for all four live rulesets × both factions [22], and one developer has confirmed `TSM_API` returning a Forever value in game [23]. (Medium)

## The market Kezan is entering

Forever's gold-addon field filled within five weeks of launch. The leading farm trackers and ledgers by lifetime downloads are:

- Blackthornes Farmer: 557,543 [12]
- GoldScout: 495,481 [24]
- ForeverGold: 135,863 [25]
- Yield: 74,306 [11]

Kiwi Farm's Forever-only files have about 79K downloads [26]. Lifetime totals overstate the gaps. The latest releases of Yield, GoldScout, Blackthornes Farmer and Kiwi each drew roughly 13–17K downloads, and Blackthornes and GoldScout publish almost daily [27]. Gold Forever, which Kezan's plan names as a close competitor, has 2,202 downloads, and its own developer filed every one of its 25 open GitHub issues [28].

The first round of research missed several sizeable Forever-flavoured addons:

- AuctionMaster (3.34M downloads across flavours) calls Forever its "main focus" and offers a price API to other addons [29].
- Disenchantry (1.2M) covers disenchant value [30].
- WorthIt (1.33M) records farms and has conversion calculators [31].

Two lessons follow:

1. **"Nobody offers X" almost never holds.** Every feature first reported as missing turned up in a micro-addon on a second look. Farmin' Forever replaces a session's estimate with the actual payment when an item sells [10]. Per Hour (68.8K downloads) and Plunder Per Hour deduct the consumables used [17][9]. No leader does any of this: not Yield, GoldScout, Blackthornes Farmer or Kiwi [11][12][13].
2. **Shipping speed is not a moat.** Yield shipped a vendor-only list the same day a user asked for it [2]. A fast competitor can copy anything Kezan ships within a week, and Kezan's MIT licence makes that legal.

### Positioning for an open-source MIT addon

This section is my synthesis of the evidence. Kezan's lasting advantages are the ones its rivals have chosen not to have:

- **Public code and a public issue tracker.** Yield is MIT but links no source repository [11]. GoldScout's code is MIT, but its drop data is under a licence that forbids reuse [32]. Gold Forever is all rights reserved [28]. Kezan can be the tracker that other authors read, fork and contribute to.
- **Free, with no companion app.** Viewers of a Gold Capped guide asked whether that addon works without a subscription [33].
- **Passive.** Users complain about trackers that add panels to the AH, mailbox or profession windows [34][35]. Kezan never scans the AH, so it already fits.
- **An explainable number.** Kezan should show why each item has the value it has: the price source, the price's age and any rule applied. That explanation is the product.

Kezan should stay out of GoldScout's lane. A crowd-sourced "what should I farm" service needs a companion app and a server. GoldScout already has 2,433 contributors and 3.93M recorded kills, and its licence forbids derived use [36][32].

## Roadmap

Build means Kezan implements the feature itself. Integrate means Kezan reads another addon's API.

| Order | Feature | Verdict | Why | Confidence |
|---|---|---|---|---|
| Next | Item value rules: vendor-only list, fixed price, exclude, per-quality defaults | Build | Requested on MoneyLooter, Lootify and ForeverGold [3][4][5]. Kiwi and ForeverGold have it, but hidden in menus [13][37]. MoneyLooter's author declined to add it because the UI is the hard part [38] | Medium-High |
| Next | Price trust: show each item's price source and age, fall back when a price is stale, resist bait listings, compute "GPH without biggest drop" automatically | Build | A single bait listing becomes Auctionator's price [8]. Players dispute advertised GPH [7][39]. No tracker drops the top item automatically; in Yield, removing it is manual [11] | Medium |
| Next | TSM price source | Integrate | At least six Forever addons call `TSM_API`, and users ask for it [40][13]. Data exists for every live ruleset-faction market [22] | Medium |
| Next | Net GPH: repairs, consumables used, ammo, flights | Build | Per Hour and Plunder have it; no leader does [17][9]. Repair costs and money changes can be read [41] | Medium-High |
| Soon | More price sources: GoldwrightAPI, AHledgerAPI, AuxForeverAPI, AuctionMaster. Detect Auctionator by its API table, not its addon name | Integrate | Each publishes a stable Lua API for other addons [42][43][44][29]. Naowh Forever installs a stand-in Auctionator API that Kezan's addon-name check misses [45] | High that the APIs exist |
| Soon | Blackwater-aware value, net of the 5% or 15% AH cut | Build | Auctionator and TSM ignore Blackwater [8][46]. Prices diverge: Iron Ore was 390c at the Alliance AH and 808c at Blackwater [47] | Medium |
| Soon | Conversion-aware value: disenchants, motes, crafts net of materials | Build | Requested on Yield and MoneyLooter [6][3]. Only micro-addons handle parts of it [10][9]. Kezan's existing opened-items handling is a head start [48] | Medium |
| Soon | Raid-night mode: consumables used plus repairs, per night and per week | Build | Reuses the net-GPH code. Reported spend is 100–500 g a night [14] | Low-Medium |
| Soon | LibDataBroker feed | Build | Cheap parity: Yield has one [11] | High |
| Later | Mail and AH sales tied to sessions ("estimated vs sold") | Build | ForeverGold users want both coin and loot value [5]. Invoice mails can be read, but AH purchase events never fire [41] | Medium |
| Later | Cross-character profit | Build | Common in ledgers [25][49]. Must follow the keying rule in the constraints below | Medium |
| Later | Per-zone comparison | Build (parity) | Saturated: Yield already has world-map stats [11]. Cheap to build from existing history | High |
| Later | Party/duo combined item total | Explore | No accurate version exists; Yield calls its own "approximate" [2]. Demand is thin | Low |
| Skip | Consumable shopping lists; make-vs-buy | Skip for now | About 14 micro-planners already hand lists off to Auctionator [16][50]. Make-vs-buy for non-crafters is unserved except by GoldCraftForever [51], but it falls outside Kezan's mission | Low |

The plan's opt-in "GPH without the most valuable drop" is folded into the price-trust row. Vendor auto-sell, tooltip values, and crafting and flipping helpers are in the list below.

## Don't build

- **AH scanning, posting, cancelling or sniping.** Auctionator, TSM, auxForever, ForeverForge and others already do this. Every post, cancel or buy needs a hardware event (a click or key press) [18]. Full scans are allowed about once per 15 minutes and sometimes get no answer [41].
- **Crafting profit and queues.** Blackthornes Tradeskills (711K downloads), SkillUp Forever (4.89M) and Mastercraft (2.62M) cover it [21][52]. Crafting from a queue needs one key press per batch [41].
- **Gathering maps.** GatherMate2 ships Forever nodes [20], and Blizzard restricted minimap reading in November [53].
- **Vendor-trash auto-sell.** Scrap (34.4M) has a Forever file [19], and a MoneyLooter user asked to turn off its junk seller because they already had one [3].
- **Plain AH tooltip prices.** Auctionator already shows them on Forever [8]. Add a tooltip line only if it says something Kezan-specific, such as the value rule applied.
- **Open-all mail.** Blizzard's Forever mail frame has it built in [54].
- **Crowd drop rates or a farm recommender.** This is GoldScout's moat (see above).
- **RMT "risk scores" or chat automation.** A gold-source "IRS" addon drew hostile replies [55]. Keep the ledger factual.
- **Bundled price tables built from Blizzard's API.** They conflict with Blizzard's 30-day data-retention rule [56].

## Design constraints the research surfaced

- **Key cross-character data by region + ruleset + faction.** Forever has no realm list. A 20 Nov client change broke ledgers keyed on `GetRealmName()`, and users complained that one ledger lumped Horde and Alliance gold together [5][49].
- **Read vendor prices live.** An undocumented hotfix on 7 Dec cut the vendor price of some endgame reagents by 80%: Golem Heart fell from 2g50 to 50s [57].
- **Auctionator data is only as fresh as the player's own scans.** Autoscan is off by default, the API returns the last-seen minimum, and history lasts 21 days. Prices are keyed by ruleset plus the player's faction, so a scan at Blackwater overwrites the faction market's prices [8].
- **TSM needs its Desktop App and AppHelper, and its data loads only at login or `/reload`** [58].
  - TSM's "region" figure averages every ruleset and both factions [46].
  - It has no Blackwater market, prices random-suffix gear as the base item, and needs `"i:<id>"` item strings [58][46].
  - It is unclear whether TSM Premium is required.
- **Blackwater takes a 15% cut; the faction AHs take 5%** [59][60]. No API reports which house is open, so detect it from the auctioneer NPC or the zone, as Naowh does [61][18].
- **One hardware event per AH action.** Addon code can take mail and sell to vendors on its own, out of combat; it cannot post, cancel or buy [18][41].
- **Secret values.** `CHAT_MSG_SYSTEM` is secret in instances; loot and money chat are not [62]. A Lootify user hit one secret-boolean error 19,986 times, raised from `PLAYER_FLAGS_CHANGED`, the event an AFK pause listens to [4]. Guard any AFK-pause feature against secret values.
- **Base AH accounting on invoice mails and `PLAYER_MONEY`.** In one developer's tests, `COMMODITY_PURCHASED` and `ITEM_PURCHASED` never fired across 30 purchases [41].

## Where sources disagree

- **Does farming dominate? This is contested.**
  - For: forum posts and guides cite farming most often, at a self-reported 40–110 g/h [63].
  - Against: AH value concentrates in cooldown crafts and flasks [64][65], and since 9 Dec, talk about buying consumables has outweighed talk about farming [14][15].
  - Verdict: the evidence supports farming as the most common way to earn gold and the subject of the strongest addon requests [39]. It does not show that most gold is made by farming. Kezan should stay farmer-first while adding a raid-cost view.
- **How much do farms pay?** Creators claim 65–250 g/h. Viewers who replicated the farms report 20–50 g/h [7][39]. That gap is the case for Kezan's honest number.
- **Is TSM data on Forever real?** Early guides said it was untested [66]. Code reads, TSM's own files and one in-game read say it is [22][23][58]. The later, first-hand evidence wins.

## Limitations and open questions

- Reddit after 13 Oct was unreachable, so the demand evidence leans on the Blizzard forums, YouTube and CurseForge comments. All of these are tier 3 and self-selected.
- Most in-game API behaviour (mail takes, purchase events, scan cadence) traces to one developer's notes [41]. Treat it as Medium until Kezan's own in-game pass confirms it.
- Only `DBMinBuyout` has been seen returning a value in game [23]. Run `TSM_API.GetCustomPriceValue("DBMarket","i:2589")` before building TSM support.
- The Blackwater 15% cut rests on two tier-3 guides published a day apart [59][60].
- Only 46 of the 201 "gold per hour" results were read, and Wago was not searched. A small addon may already offer a feature this report calls rare.
- No competitor was tested in game. Yield has no public repository, so its plans are unknown.

## Methodology

Three rounds of research covered the addon landscape, Forever's API, the economy and player demand, a competitor deep-dive, price data and consumables coverage. Sources were CurseForge pages and APIs, GitHub code, Blizzard's generated UI documentation, the Blizzard forums, YouTube and guide sites. Two verifiers re-checked 42 claims: 32 confirmed, 6 corrected, 1 refuted, 1 contested and 2 unverified. Details are in evidence.md.

## Sources
1. CurseForge search, Forever flavour, "gold per hour" (201 results; count read by verifier A) — CurseForge, 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/search?class=addons&page=1&pageSize=50&sortBy=relevancy&search=gold%20per%20hour&gameVersionTypeId=88568
2. Yield changelog 0.1.0–0.8.6 — CurseForge, 13 Oct–7 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/1722333/files/10123815/change-log
3. MoneyLooter comments — CurseForge, Oct–Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/moneylooter/comments
4. Lootify comments — CurseForge, Nov–Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/lootify/comments
5. ForeverGold comments — CurseForge, Oct–Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/forevergold/comments
6. Yield comments — CurseForge, 22 Nov–8 Dec 2026. Tier 3. https://www.curseforge.com/wow/addons/yield/comments
7. Comments on "This Gold Farm Feels ILLEGAL In WoW Forever" — YouTube (Spottman), 4–9 Dec 2026. Tier 3. https://www.youtube.com/watch?v=ABQKm9HmS3s
8. Auctionator 359 source as installed in the Forever client (Database/Mixin.lua, Variables/Main.lua, Config/Main.lua), read 10 Dec 2026; project page — Auctionator / CurseForge. Tier 1. https://www.curseforge.com/wow/addons/auctionator
9. Plunder Per Hour — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/plunder-per-hour
10. Farmin' Forever (v0.15.0, 15 Nov 2026) — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/farmin-forever
11. Yield project page — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/yield
12. Blackthornes Farmer — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/blackthornes-farmer
13. KiwiFarm.lua source (commit of 8 Dec 2026) — GitHub (michaelnpsp). Tier 1. https://github.com/michaelnpsp/KiwiFarm/blob/master/KiwiFarm.lua
14. "Over 500g gone" — Blizzard US forums, 10 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2445491
15. "Consumables are BLOATED" — Blizzard US forums, 9 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2444802
16. Raid Consumables Checklist — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/raid-consume-checklist
17. Per Hour — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/per-hour
18. AuctionHouseDocumentation.lua, Forever build 1.60.1.71346 — Blizzard UI source mirror (Gethe/wow-ui-source), 9 Dec 2026. Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua
19. Scrap — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/scrap
20. GatherMate2 — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/gathermate2
21. Blackthornes Tradeskills — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/blackthornes-tradeskills
22. TSM public data, Forever region and per ruleset-faction realm files — TradeSkillMaster, updated 9–10 Dec 2026. Tier 1. https://public-data.tradeskillmaster.com/forever/us/realm/normal-alliance/items.csv
23. "Run with Auctionator, TSM, or both", Marginator issue #8 — GitHub (slinkardbrandon), 2 Dec 2026. Tier 3. https://github.com/slinkardbrandon/Marginator/issues/8
24. GoldScout — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/goldscout
25. ForeverGold project page — CurseForge (WolfyAddons), accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/forevergold
26. Kiwi Farm files API (per-file downloads) — CurseForge, 10 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/350500/files
27. CurseForge files API, per-release downloads for Yield, GoldScout, Blackthornes Farmer and Kiwi Farm (Yield endpoint shown) — CurseForge, 10 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/1722333/files
28. Gold Forever — CurseForge, and its GitHub repo gold-forever/addon, 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/gold-forever
29. AuctionMaster — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/auctionmaster
30. Disenchantry — CurseForge, accessed 10 Dec 2026 (cached copy). Tier 1. https://www.curseforge.com/wow/addons/disenchantry
31. WorthIt — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/worthit
32. GoldScout DATA_LICENSE.md — GitHub (Alkhara/GoldScout-WoW). Tier 1. https://github.com/Alkhara/GoldScout-WoW/blob/main/DATA_LICENSE.md
33. Comments on "The Best Gold Making Addon for WoW Forever (Gold Capped Full Guide)" — YouTube (Boophie), 23 Nov 2026. Tier 3. https://www.youtube.com/watch?v=l2pxned3Pa0
34. Gatherer Forever comments — CurseForge, Nov 2026. Tier 3. https://www.curseforge.com/wow/addons/gatherer-forever/comments
35. "Opening the auction house drops FPS", Per Hour issue #22 — GitHub (eavidaze). Tier 3. https://github.com/eavidaze/wow-addon-per-hour/issues/22
36. GoldScout homepage (self-reported contributor and kill counts) — wowgoldscout.com, 10 Dec 2026. Tier 1. https://wowgoldscout.com/
37. ForeverGold v1.16.0 changelog — CurseForge, 5 Dec 2026. Tier 1. https://www.curseforge.com/api/v1/mods/1721260/files/10072574/change-log
38. "[FEATURE] Vendor only price option / blacklist", MoneyLooter issue #28 — GitHub (will0w7), Aug 2025. Tier 1. https://github.com/will0w7/MoneyLooter/issues/28
39. Comments on "I've Been Farming Gold WRONG All This Time!" — YouTube (Frostadamus), 2–9 Dec 2026. Tier 3. https://www.youtube.com/watch?v=BjzXZkJ8RlU
40. SkillUp Forever issue #488 (TSM prices shipped in 1.3.1) — GitHub (cjber), Nov–Dec 2026. Tier 2. https://github.com/cjber/skillup-forever/issues/488
41. forever-api-notes.md (in-game-tested API notes) — GitHub (matejkadlec/forever-addons), commit 8b47a67, 10 Dec 2026. Tier 2. https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md
42. Goldwright API.lua (GoldwrightAPI) — GitHub (goldwrightapp), 6 Dec 2026. Tier 1. https://github.com/goldwrightapp/goldwright-addon/blob/HEAD/Goldwright/API.lua
43. AHledger API.lua (AHledgerAPI) — GitHub (DeepCapt/ahledger-sync), 16 Nov 2026. Tier 1. https://github.com/DeepCapt/ahledger-sync/blob/HEAD/addon/AHledger/API.lua
44. auxForever API docs (AuxForeverAPI) — GitHub (TylerHampton/aux-forever). Tier 1. https://github.com/TylerHampton/aux-forever/blob/HEAD/docs/api.md
45. Naowh Forever PriceShare.lua (stand-in Auctionator API) — GitHub (naowh-gaming), 9 Dec 2026. Tier 1. https://github.com/naowh-gaming/NaowhForever/blob/HEAD/NaowhForever_QoL/Loot/PriceShare.lua
46. TSM 4.15 research notes, section 7.2 — GitHub (TylerHampton/aux-forever), 24 Nov 2026. Tier 3. https://github.com/TylerHampton/aux-forever/blob/HEAD/docs/tsm-research-4.15.md
47. Umbral Market fallback price table, US PvE — umbralmarket.com, scan of 10 Dec 2026. Tier 3. https://umbralmarket.com/forever/data/fallback/us-pve.lua
48. Kezan project plan (docs/PROJECT_PLAN.md), 27 Nov 2026 — GitHub (ogchicken/kezan). Tier 1. https://github.com/ogchicken/kezan/blob/main/docs/PROJECT_PLAN.md
49. Accountant Classic — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/accountant-classic
50. Forever Ledger GUIDE.md — GitHub (ivellos/forever-ledger), 9 Dec 2026. Tier 1. https://github.com/ivellos/forever-ledger/blob/main/docs/GUIDE.md
51. GoldCraftForever — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/goldcraftforever
52. SkillUp Forever — CurseForge, accessed 10 Dec 2026. Tier 1. https://www.curseforge.com/wow/addons/skillup-forever
53. "Recent Minimap API Restrictions Completely Broke Gathering…" — Blizzard US forums, 7 Nov 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2405311
54. MailFrame.lua (OpenAllMailMixin), Forever build 1.60.1.71346 — Blizzard UI source mirror (Gethe/wow-ui-source). Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L1519
55. "The IRS Addon" — Blizzard US forums, 2 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2436889
56. Blizzard Developer API Terms of Use, last updated 1 Oct 2019 — Blizzard Entertainment. Tier 1. https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use
57. "Endgame dungeon crafting reagents vendor price nerfed 80%" — Blizzard US forums, 7 Dec 2026 (also thread 2443035, 8 Dec). Tier 3. https://us.forums.blizzard.com/en/wow/t/2442668
58. TSM AppData format notes, checked against TSM 4.15 on Forever — GitHub (ParogDev/ClaudeForever), 10 Nov 2026. Tier 3. https://github.com/ParogDev/ClaudeForever/blob/HEAD/docs/tsm/appdata-format.md
59. WoW Forever Auction House Guide — ConquestCapped, updated 16 Nov 2026. Tier 3. https://conquestcapped.com/guides/wow-forever/wow-forever-auction-house/
60. "Gold in WoW Forever's first month" — TwistedVoxel (Ali Farooqi), 17 Nov 2026. Tier 3. https://twistedvoxel.com/gold-in-wow-forevers-first-month-what-the-auction-house-pays-before-the-first-raids/
61. Naowh Forever AuctionPrices.lua (Blackwater detection) — GitHub (naowh-gaming), Dec 2026. Tier 1. https://github.com/naowh-gaming/NaowhForever/blob/HEAD/NaowhForever_QoL/Loot/AuctionPrices.lua
62. ChatInfoDocumentation.lua, Forever build 1.60.1.71346 — Blizzard UI source mirror (Gethe/wow-ui-source). Tier 1. https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua#L2454
63. Forum thread listing players' level-60 farms and GPH — Blizzard US forums, 3 Dec 2026. Tier 3. https://us.forums.blizzard.com/en/wow/t/2437629
64. Forever auctions, "Biggest markets" (US Normal, all houses) — outof.games, snapshot 10 Dec 2026. Tier 3. https://outof.games/realms/forever/auctions/
65. "This Is the State of the WoW Forever Economy" — YouTube (Boophie), 9 Dec 2026. Tier 3. https://www.youtube.com/watch?v=fY4n4hTE6Aw
66. TradeSkillMaster on WoW Forever guide — mmonster.co, updated 2 Dec 2026. Tier 3. https://mmonster.co/wow-forever/guides/addons/tradeskillmaster
