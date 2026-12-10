# R3: Does any Forever addon already do raid-consumable shopping lists, make-vs-buy, net raid spend and restocking? (as of 2026-12-10)

## Summary
The contradiction comes from r2 saying no addon is *reported* to cover this need. It does not mean none *exists*. CurseForge's Forever filter returns 96 projects for "consumable", 80 for "consumes" and 40 for "flask". Most are buff bars and reminders, but about 14 build raid-consumable shopping lists for a class and spec, and at least 9 of those price the list with live AH data. That covers need (1), and several also cover restocking to a target (4). Every one of these is tiny and brand-new. The biggest, Raid Consumables Checklist, has 906 downloads and was created about 4 Dec. Most have under 200 downloads and were created 1–18 days ago. Together they have about 1.7–2.0K downloads.

Among established addons, Forever Ledger (16.5K downloads, MIT) is the only gold addon whose documentation names "raid consumables to buy" as a shopping-list use. Forever Profiteer (43.9K) and Countinghouse (1.3K) offer "keep in stock" restock lists. The big crafting addons do not target raid consumables at all: Mastercraft (2.6M), Blackthornes Tradeskills (711K), Goldsmith and Auctionator. Their shopping lists serve profession levelling or crafting queues, and their make-vs-buy only works for recipes your own characters know.

For a **non-crafter**, make-vs-buy is essentially unserved. Only GoldCraftForever (7.2K) prices every recipe, including unlearned ones, as cost to buy against sale price, and nothing ties that to a raid list or to paying a crafter. **Net spend per raid night** (3) is not served as such. Generic ledgers record repairs and AH or vendor purchases by day: ForeverGold 136K, Forever Ledger, Journalator, MyAccountant and others. Forever Ledger can even filter purchases to a built-in "Consumables" group. But no popular addon reports "tonight's raid cost X g in consumables used plus Y g in repairs". The only claimant is Forever Consumable HUD (102 downloads, 2 days old, one-line claim).

**Verdict:** partly served, and fragmented. The pieces exist, mostly in micro-addons, but nobody has adoption. Unserved: make-vs-buy for non-crafters, consumption-based cost per raid night or week, and a plan, shop and actual-spend loop in one tool. Confidence is high on what each addon describes (first-hand page reads). It is medium on whether the features work, because none was tested in game and most of these addons are days old.

## Claims

### C1. CurseForge's Forever-flavour search returns 96 projects for "consumable", 80 for "consumes" and 40 for "flask". About 14 are raid-consumable planners or shopping lists. Most of the rest are buff bars, macros and reminders without prices
- Source: CurseForge search with gameVersionTypeId=88568 (Forever) — https://www.curseforge.com/wow/search?class=addons&page=1&pageSize=50&sortBy=relevancy&search=consumable&gameVersionTypeId=88568 (also page=2, search=consumes, search=flask)
- Tier: 1   Data period: 10 Dec 2026
- Evidence: (results headers via WebFetch summariser) "96 projects" / "80" / "40 projects found for "flask"". For "flask": "None of the 40 … have a short description that mentions auction house, price, cost, gold, budget, shopping, restock, craft, or spend".
- Also supported by: per-project pages below (C3–C9), read as raw HTML.
- Confidence: Medium. The counts come from a summariser, and these are relevance searches, not a census.

### C2. The large consumable addons on Forever are action bars or buff checkers with no gold or price features: Nova Consumes Helper (412,503 DL), BuffRadar (134,768 DL) and ForeverPlus (260.8K)
- Source: https://www.curseforge.com/wow/addons/nova-consumes-helper ; https://www.curseforge.com/wow/addons/buffradar
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Nova: "Nova Consumes Helper with clickable hotbar for all your consumables." (Downloads 412,503; Flavors Forever; updated 18 hours ago). BuffRadar: "See who needs buffs, split buffing duties, and check raid readiness in WoW: Forever." A keyword grep of both descriptions found no price, cost, auction, gold or shopping terms.
- Also supported by: ForeverPlus listing, "buff and consumable warning bars" (search result, 260.8K).
- Confidence: High.

### C3. Raid Consumables Checklist (906 DL, created about 4 Dec, updated 9 Dec) makes a per-raid-night shopping list for a spec. Amounts scale with raid length and the list shows the price and total cost of what is missing, via Auctionator. This is the most-downloaded priced consumable planner found
- Source: https://www.curseforge.com/wow/addons/raid-consume-checklist (project 1848661)
- Tier: 1   Data period: 10 Dec 2026
- Evidence: "how many of everything you need for tonight's raid and what's still missing from your bags"; "Amounts scale with the raid and its length (1 to 6 hours)… combat potions (one per boss plus one per hour for wipes)"; "Price of every item and the total cost of what you're missing / One-click Auctionator shopping list". The header reads "Downloads 906", "Created 6 days ago".
- Also supported by: none. Its 2 comments are bug and feature requests, not demand evidence.
- Confidence: High for the claimed feature. It has no make-vs-buy and no spend tracking.

### C4. At least eight more micro-addons price a raid-consumable list from AH data. Each has 8–384 downloads, and all were created between 22 Nov and 9 Dec 2026
- Source (all fetched 10 Dec, Flavors "Forever"):
  - ConsumableGuide 384 DL — https://www.curseforge.com/wow/addons/consumableguide — "AH prices and the list's cost come from Auctionator's scans."
  - ForeverRaidConsumables 151 DL, created about 4 Dec — https://www.curseforge.com/wow/addons/foreverraidconsumables — "works out the cheapest combination of elixirs and other buffs that gets each stat to its highest value"; "Set your raid length, boss pulls and extras for deaths; amounts are worked out for you."
  - Forever Raid Consumables (neturi) 95 DL, created 9 Dec — https://www.curseforge.com/wow/addons/forever-raid-consumables — "Build Auctionator searches for missing supplies, with optional TradeSkillMaster prices."
  - Raidma 94 DL, created 9 Dec — https://www.curseforge.com/wow/addons/raidma — "Each slot has a Best option and a Cheaper option… If you have Auctionator installed, Raidma shows current prices".
  - Forever Supplies – BiS Consumables 51 DL, created about 22 Nov — https://www.curseforge.com/wow/addons/forever-supplies-bis-consumables — "Shopping total. What it costs to top up your stock (10 of each by default) with everything marked "buy"."
  - Quinta's Raid Consumables 30 DL, GPLv3 — https://www.curseforge.com/wow/addons/quintas-raid-consumables — "set how long you raid and it calculates how many of each buff you need"; "If Auctionator is installed it shows prices, can make a shopping list with the missing amounts".
  - Neutze's Best Buys 21 DL, MIT — https://www.curseforge.com/wow/addons/neutzes-best-buys — "Prices come from Auctionator (auction house) and the vendors you've visited".
  - Refill – Consumable Belt 8 DL — https://www.curseforge.com/wow/addons/refill-consumable-belt-restock-one-button-buffs — "shows the exact total before you spend a copper"; "more than your budget per visit (50 gold by default)".
- Tier: 1   Data period: 10 Dec 2026
- Also supported by: unpriced planners exist too: NAG Consumables 162 DL ("what is left to buy… bags / bank / mail / alts counted"), Nay's Consumable Companion 124 DL (AH search, no prices stated) and Raid Consumables Planner 13 DL (weekly amounts, no prices).
- Confidence: High that these features are described. Medium that they work: several say they were built with AI help (ForeverRaidConsumables, Neutze's) and none has more than 5 comments.

### C5. VG Consumables (183 DL, created about 2 Dec) tracks consumables across bags, bank and alts, keeps target-based shopping lists and records **usage counts** per day in dungeons and raids. It records counts, not gold. Its summary claims it "compares buy vs. craft prices", but the body describes only reagent counts
- Source: https://www.curseforge.com/wow/addons/vg-consumables
- Tier: 1   Data period: 10 Dec 2026
- Evidence: summary: "compares buy vs. craft prices and turns class presets into Auction House shopping lists"; body: "Shopping lists: as many as you like, each item with a target and live Have / Missing / Alts"; "113 crafted consumables show their reagents in the tooltip… and how many you can craft from your materials"; "Usage history: today, 7 days, 30 days or all, per character, only in dungeons/raids – with CSV export".
- Also supported by: Raid Consumables Planner (13 DL), "Automatically counts every consumable you use, per character" (https://www.curseforge.com/wow/addons/raid-consumables-planner).
- Confidence: Medium. The make-vs-buy price claim is unsubstantiated in the page body.

### C6. Forever Consumable HUD (102 DL, created 8 Dec) is the only addon found that claims to track the gold cost of consumables consumed. The claim is one line, and the feature is off by default
- Source: https://www.curseforge.com/wow/addons/forever-consumable-hud
- Tier: 1   Data period: 10 Dec 2026
- Evidence: "Personal & Raid Statistics — Optional consumption tracking, raid synchronization, and historical data. / Consumable Costs — Optional expense tracking with auction pricing integrations and manual prices." Also: "All advanced tracking features are optional and disabled by default."
- Also supported by: a CurseForge "raid cost" search (41 results) found no other addon that tracks raid cost; the rest are crate and writ costers and roster tools (https://www.curseforge.com/wow/search?…search=raid%20cost&gameVersionTypeId=88568).
- Confidence: Medium. The feature exists on paper only, with no detail or comments.

### C7. Forever Ledger (16,478 DL, MIT, beta 0.32.1, 7 Dec) is the established gold addon closest to the raid-shopping need. Its documented use case is "raid consumables to buy": lists with a Want amount, a max price, Have counted across characters, a cost-of-the-rest total, "Buy again" for the next raid and an "any price" mode for raid prep
- Source: CurseForge https://www.curseforge.com/wow/addons/forever-ledger ; guide https://github.com/ivellos/forever-ledger/blob/main/docs/GUIDE.md (last commit 9 Dec 2026)
- Tier: 1   Data period: 10 Dec 2026
- Evidence: CurseForge: "Shopping lists. Twink gear to watch for or raid consumables to buy: search the whole list at once, see what you already own, buy with a tick." GUIDE: "the bottom line says about what buying the rest would cost… next raid, check Have, adjust Want and click Buy again"; "tick Any price… for raid prep where you just have to eat the cost"; sample list "Forever Ledger shopping list: Raid prep … 13510 Flask of the Titans | want 2".
- Caveat (restock): "Want is how many to *buy*, whatever you already have… it doesn't change what's bought". So this is buy N, not top up to a target. The ROADMAP lists "a restock planner" as future work (https://github.com/ivellos/forever-ledger/blob/main/ROADMAP.md).
- Confidence: High.

### C8. Forever Ledger's make-vs-buy works only for items your own recipes make ("Craft or buy"). Its ledger can filter purchases by a built-in "Consumables" group and by time range, which comes close to a consumable-purchase spend view. It does not cover consumption or raids
- Source: GUIDE (C7 URL)
- Tier: 1
- Evidence: "Craft or buy: hover an item one of your recipes makes to see what buying it would cost against buying the materials to craft it"; "Built-in groups (Materials, Cloth, Herbs, Consumables, Recipes, Gear and so on) sort themselves by the game's item type"; the Ledger can "Filter by time, character or a word… and on Sales, Purchases and By item by group"; Dashboard "trading profit (… less what you bought there, fees and repairs)".
- Also supported by: none
- Confidence: High for the documentation. Whether a "Day" filter maps cleanly onto a raid night is untested.

### C9. Forever Profiteer (43,866 DL, 9 Dec) and Countinghouse (1,303 DL, MIT) offer generic restock-to-target buying. Profiteer has "keep items in stock across all your characters"; Countinghouse has shopping lists with a quantity and a max price. Neither is aimed at raid consumables or offers make-vs-buy for consumables
- Source: https://www.curseforge.com/wow/addons/forever-profiteer ; https://www.curseforge.com/wow/addons/countinghouse
- Tier: 1   Data period: 10 Dec 2026
- Evidence: Profiteer: "Keep items in stock across all your characters: the shopping list buys only what's missing"; "Shopping lists… buy with Buy list: everything at or under each item's max price". Countinghouse: "Shopping lists with a quantity and the most you will pay, bought one "Buy next" press at a time. Anything waiting in your mailbox counts toward the list." Its "Keep in stock" (Sell tab) is for items you sell, not consume.
- Also supported by: Profiteer's "Income and spending by source (AH, vendors, mail, trades, quests and loot)… CSV export" is generic spend tracking.
- Confidence: High.

### C10. Mastercraft (2,619,670 DL, 8 Dec) has no raid-consumable feature. Its shopping list is for profession levelling ("what your guide still needs"), and its profit and cost views are per recipe in your profession window. Its "Crafters" feature, which finds players who can craft an item and supports craft orders, is the only non-crafter route, and it shows no make-vs-buy
- Source: https://www.curseforge.com/wow/addons/mastercraft ; comments API (455 comments read, https://www.curseforge.com/api/v1/mods/1711528/comments?pageSize=20&page=N)
- Tier: 1 (page) / 3 (comments)   Data period: 10 Dec 2026
- Evidence: "Shopping list - what your guide still needs, minus what you already own, with prices"; "Profit - what each recipe makes at your prices"; "Crafters finds players with Mastercraft who craft, online now on your server… Craft orders and a shop view". A grep of all fetched comments for consum, flask, elixir, raid and restock found only levelling or recipe-naming threads, none about raid consumable costs.
- Also supported by: none
- Confidence: High.

### C11. Blackthornes Tradeskills (711,230 DL, 9 Dec) covers make-vs-buy and restocking only for crafts you know: "Keep on Hand keeps a number of a craft in stock for your own use". There is nothing for non-crafters or raid lists
- Source: https://www.curseforge.com/wow/addons/blackthornes-tradeskills
- Tier: 1
- Evidence: "Every craft you know is listed with its cost, what it sells for and the profit"; "If a material is cheaper to make than to buy, it's priced as made"; "Keep on Hand keeps a number of a craft in stock for your own use." Comments are disabled.
- Also supported by: none
- Confidence: High. An alchemist could use Keep on Hand to keep, say, 6 flasks for raids. A non-crafter cannot.

### C12. Goldsmith (3,707 DL, ARR, beta 2.11.2, 3 Dec) is a crafter's profit planner. It shows buy, craft, mill or prospect per material, and its "stock-ups" are for materials. It has no consumable or raid feature
- Source: https://www.curseforge.com/wow/addons/goldsmith-crafting-profit-planner
- Tier: 1
- Evidence: "Planner: For any craft, shows whether to buy, craft, mill or prospect each material"; "Cheap materials: stock-ups based on what you actually use, queued for Buy next"; "Plans only mill or prospect on a character with that profession, and buy otherwise".
- Also supported by: none. Its 15 fetched comments have nothing on consumables.
- Confidence: High.

### C13. GoldCraftForever (7,167 DL, 10 Dec) is the only addon found that prices every recipe, including unlearned ones, as cost to buy, cost if farmed and sale price. A non-crafter can read a flask's mat cost against its AH price there, but nothing links it to a raid list or to a crafter's fee
- Source: https://www.curseforge.com/wow/addons/goldcraftforever
- Tier: 1
- Evidence: "All 2,400+ WoW Forever recipes are built in, so you can see what a profession earns before you train it"; "Every recipe with cost to buy, cost if you farm, sale price, profit both ways and gold per hour". It also has "Where your gold goes: flights, repairs, training and more, for a period or any single day of the last two weeks" and a "Budget planner ("I have 40 silver, what should I craft?")".
- Also supported by: none
- Confidence: Medium. It is designed for selling crafts; using it as a consumer's make-vs-buy is my inference.

### C14. Auctionator, the guides' default pick (227.8M DL multi-flavour), offers shopping lists and a crafting view of reagent cost against profit. The crafting view sits in the profession window, so the user has to know the recipe. It has no consumption or spend tracking; it defers that to Journalator
- Source: https://www.curseforge.com/wow/addons/auctionator
- Tier: 1
- Evidence: "Crafting views show the cost of reagents and profits, with a button to find the wanted reagents on the AH"; "Searches containing lots of filters… organised into shopping lists"; "To keep track of AH usage, crafting orders, questing, mails, loot (and more) use Journalator."
- Also supported by: several consumable micro-addons export to Auctionator lists with quantities ("Search shopping list" searches your list in Auctionator, "with the amount to buy already filled in", ForeverRaidConsumables), so Auctionator is the de facto buying back end.
- Confidence: High.

### C15. Generic expense ledgers on Forever already record repairs and purchases by day. None separates consumables or reports per raid. Examples: ForeverGold (135,863 DL) breaks down repair bills by zone or day; Journalator (781,756 DL multi) logs vendor purchases, repairs and AH buys; MyAccountant (33,827 DL multi, Forever flavour) tracks by source and zone with weekly views
- Source: https://www.curseforge.com/wow/addons/forevergold ; /journalator ; /myaccountant
- Tier: 1
- Evidence: ForeverGold: "every gold change by source, zone, character and day… (including a repair bill broken down by character, zone or day)"; "merchant buying and selling by item". Journalator: "Vendors: Items sold to and purchased from vendors, gear repairs and flight master costs." MyAccountant: "a breakdown of incomings and outgoings by category… Set which day of the week your weekly data starts".
- Also supported by: the CurseForge "spending" search (40 results) lists about 12 more ledgers (Coffers, HansB, BlueLedger, Torbag, Forever Financial Advisor and others). Their descriptions are about source categories, not consumables.
- Confidence: High that repairs and purchases are tracked. "Per raid night consumable spend" is not offered as a view by any of them.

### C16. Gorloc Consumables (778 DL) has a stable public Lua API that returns recommended consumable item IDs per spec, including Forever data. Another addon could build on it
- Source: https://www.curseforge.com/wow/addons/gorloc-consumables
- Tier: 1
- Evidence: "Gorloc Consumables has a small, stable Lua API"; "GetItemIDs(specID [, group [, includeOptions]]) The item IDs to buy, without duplicates"; "In WoW Forever the same functions answer with the Forever data; a spec there is a string such as "druid-feral-tank"". It notes "Arcane, Fire and Frost Mage are still being written".
- Also supported by: none
- Confidence: High that the API is documented. Its Forever coverage is incomplete.

### C17. TSM's restock tools (Shopping and Crafting operations with a max restock quantity) target buying or crafting up to a stock level. They are group and operation based and need recipes for crafting. TSM's Forever price data is still unverified (r1 C19)
- Source: TSM support docs, per search-result snippets only. They were not opened, because TSM's site forbids automated access (r1 C19): https://support.tradeskillmaster.com/tsm-addon-documentation/1236068-tsm-addon-crafting-operations ; https://support.tradeskillmaster.com/tsm-addon-shopping-operations
- Tier: 1 (origin not directly read)
- Evidence (snippet): "Max restock quantity is the maximum number of items you want to have in stock. If you have more than this number then the items would not be added to your crafting queue." The CurseForge page says: "manage your sales & expense data and track your incoming gold with the Ledger tab" (https://www.curseforge.com/wow/addons/tradeskill-master).
- Also supported by: r2 C16 (TSM's UX found confusing by casual players).
- Confidence: Medium. Power users can build a restock in TSM; it is not a consumer raid tool.

## Coverage matrix (need × addon), Forever, 10 Dec 2026

| Addon (DL) | (1) priced raid list | (2) make-vs-buy, consumables | (2b) for non-crafter | (3) actual spend per raid/week | (4) restock to target |
|---|---|---|---|---|---|
| Raid Consumables Checklist (906) | **Yes**, scales with raid hours, total cost | No | No | No | Yes (need minus have) |
| ConsumableGuide (384) | Yes (Auctionator) | No | No | No | Quantities to Auctionator |
| VG Consumables (183) | List with targets; prices unclear | Claimed in summary only | No | Usage *counts* only | Yes (targets) |
| ForeverRaidConsumables (151) | Yes, cheapest stat combo | No | No | No | Yes |
| Forever Consumable HUD (102) | No | No | No | **Claimed** ("expense tracking") | No |
| Other micro-addons (C4, 8–95 each) | Yes (most) | No | No | No | Several (Forever Supplies, Neutze, Quinta, Refill) |
| Forever Ledger (16.5K) | **Yes** ("raid consumables to buy", Buy again) | Crafter only | No | Purchases by "Consumables" group and day; repairs | Buy N, not top-up; restock planner on roadmap |
| Forever Profiteer (43.9K) | Generic lists | Crafter ("craft stocks") | No | Spending by source | **Yes**, across characters |
| Countinghouse (1.3K) | Generic lists | Crates only | No | Money in/out by place | Quantity + max price |
| GoldCraftForever (7.2K) | Generic shopping run | Yes, all recipes | **Partly** (reads unlearned recipes) | Spending by category or day | Spending limit |
| Mastercraft (2.6M) | No (levelling lists) | Crafter only | Crafters / craft orders, no costing | No | Item tracker |
| Blackthornes Tradeskills (711K) | No | Crafter only | No | Sales only | Keep on Hand (crafter) |
| Goldsmith (3.7K) | No | Crafter (materials) | No | Crafting profit history | Material stock-ups |
| Auctionator (227.8M multi) | Lists, no costing UI | Crafter (profession view) | No | No (→ Journalator) | Quantities via other addons |
| ForeverGold (136K) / Journalator / MyAccountant | No | No | No | Repairs and purchases by day or zone; no consumables view | No |

## Contradictions
- **r2 says "no Forever addon is reported to cover" this need; r1 lists strong crafting addons.** Both are right about different things. The crafting addons (r1) serve *crafters selling*, not *raiders consuming*. Consumer raid-consumable planners do exist (C3, C4), but they appeared in the last 1–3 weeks and have about 2K downloads combined, so they are invisible in the forum, guide and YouTube sources r2 sampled.
- **VG Consumables' summary against its body** on buy-vs-craft prices (C5): treat the claim as unverified.
- **TSM restock defaults**: the snippets disagree on whether the shopping operation has a default restock cap (C17). This is not material here.

## What is precisely missing (for the coordinator)
1. **Make-vs-buy for non-crafters.** For example: "Flask of the Titans: AH 50 g vs mats 38 g + typical crafter tip". No addon has it. GoldCraftForever shows mat cost for unlearned recipes, but not in a raid or consumer context.
2. **Consumption-based cost per raid night or week.** For example: "Tonight: 4 flasks, 9 elixirs, 6 potions used = 212 g at cost basis or market, + 38 g repairs". The only claimant is FCH, at 102 downloads with no detail. Ledgers record *purchases* and repairs, not *use*. VG Consumables and Raid Consumables Planner count *use*, not gold.
3. **One loop: plan → priced list → buy → actual spend versus budget, weekly.** No popular addon has it. Forever Ledger comes closest, but it does not track usage, has no non-crafter make-vs-buy and offers no raid framing beyond lists.
4. **Adoption.** The micro-addons are AI-assisted, untested and days old. A well-integrated, trusted version in an established addon does not exist yet.

## Gaps and leads
- No addon was installed or tested in game, so all features are as described by the authors.
- Wago and WowUp-only addons were not searched; only CurseForge was.
- The CurseForge search API is behind Cloudflare. Listings were read through a summariser and truncated, so a few results beyond about 45 per page were not seen.
- Comment volume on consumable addons is nearly zero (0–4 each), so there are no demand signals there. Mastercraft's 455 fetched comments have no raid-consumable asks.
- Quinta's Raid Consumables is GPLv3 on GitHub (https://github.com/johnnyquint123/QuintasRaidConsumables), and Forever Ledger is MIT on GitHub. Both could be referenced for implementation, since their code was not checked here.
- Lead: whether ForeverGold or Forever Ledger can attribute AH purchases to a raid "session". Forever Ledger sessions count "gold in and out by where it came from" and could be checked in code.

## Sources consulted but not used
- https://www.curseforge.com/wow/addons/skillup-forever, /goldscout, /blackthornes-butler — grep found no consumable, raid or spend features.
- https://www.curseforge.com/wow/addons/midas — no consumable features.
- https://www.curseforge.com/wow/addons/stockcheck (33 DL) — vendor-only restock ("Buy Missing Supplies" at merchants), no AH prices.
- https://www.curseforge.com/wow/addons/consume-tracker (88 DL) — guild officer target quantities, no prices.
- https://www.curseforge.com/wow/addons/forever-warlockbis — budget combos measured in DPS and herbs saved, not gold.
- https://www.curseforge.com/wow/addons/craft-consumables — which consumables to craft for alts; no prices.
- https://www.curseforge.com/wow/addons/wow-tools-forever and /coffers — 403 on fetch, not read.
