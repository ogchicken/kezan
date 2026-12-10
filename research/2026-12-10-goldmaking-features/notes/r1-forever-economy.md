# SQ3: How gold is made in WoW: Forever (as of 2026-12-10), and what tools players say they want

## Summary
Forever's economy runs on a **retail-style commodity Auction House shared region-wide per ruleset and faction**, with a neutral cross-faction "Blackwater" house. There are **no realms and no WoW Token**. Blizzard is deliberately keeping gold scarce. It cut instance resets to 5/hour, gives no XP-to-gold at 60, hotfixed lucrative farms and clawed back gold from them, and runs a vendor that sells Black Lotus and Arcane Crystal at a 50g cap. Players agree that most non-endgame goods sell for close to vendor price on the megaserver AHs. Undercutting and "bait listing" manipulation are common complaints. Across guides and forum threads, the most-cited level-60 income is **solo or group dungeon farming and open-world mob farming (about 40–110 g/h reported)**. AH crafting and flipping are discussed mostly as frustrating or thin-margin, apart from raid consumables and cooldown crafts. So the evidence leans toward a **farmer-first tool** for Forever, with consumables/cooldown crafting second (it may grow now that raids opened on 9 Dec). The clearest player requests are: (1) a GPH tracker that values loot at **AH price**, not vendor price (one player says Gold Forever's GPH only uses vendor value); (2) AH price data without scanning; (3) safe mail handling under RMT "economy holds"; (4) vendor-vs-AH and low-price warnings; (5) helpers for the new Writ/Waylaid Crate system. Confidence: Blizzard mechanics are high; GPH and prices are low–medium (tier-3, single snapshots). The post-launch Reddit archive was unreachable, so most player quotes are from the official US Forever forum (posted after launch) and from pre-launch beta Reddit.

## Claims

### C1. Forever has no realms: players choose a ruleset (Normal, PvP, Roleplay, Roleplay PvP; Hardcore later). Each ruleset is a large shared ecosystem, and Horde and Alliance cannot group.
- Source: Choose Your Ruleset in World of Warcraft: Forever — Blizzard News (undated in extract) — https://news.blizzard.com/en-us/article/24302070/
- Tier: 1   Data period: pre-launch Sept–Oct 2026
- Evidence: "moving away from the traditional realm-selection screen and introducing rulesets instead"; each ruleset is "a broad player ecosystem than a single traditional realm"; "Horde and Alliance players still cannot group together."
- Also supported by: Blizzard Deep Dive Panel Recap https://news.blizzard.com/en-us/article/24303313 — "Each ruleset functions more like its own large ecosystem than a single traditional realm."
- Confidence: High

### C2. There is one AH market per region × ruleset × faction, so every capital city of a faction shares it. A neutral "Blackwater" AH (Gadgetzan, Booty Bay, Everlook) is shared by both factions, takes a 15% cut (faction AH: 5%) and charges 5× the deposit.
- Source: WoW Forever Auction House Guide — ConquestCapped (Dmitro), updated 16 Nov 2026 — https://conquestcapped.com/guides/wow-forever/wow-forever-auction-house/
- Tier: 3 (sells gold)   Data period: Nov 2026
- Evidence: "the Auction Houses in the capitals are not cross-faction"; neutral house fee: 15% of each sale, with a deposit rate five times the base (paraphrased from the fetched page). Also quotes Nora Mills: "realmless but not regionless."
- Also supported by: TwistedVoxel (Ali Farooqi, 17 Nov 2026) https://twistedvoxel.com/gold-in-wow-forevers-first-month-what-the-auction-house-pays-before-the-first-raids/ (one AH per region, ruleset and faction; neutral houses 15% cut, 5× deposit); outof.games https://outof.games/realms/forever/auctions/ lists separate "US Normal" Alliance (#111), Horde (#114) and Blackwater (#117) houses, and calls Blackwater "The goblin auction house both sides share."
- Confidence: Medium. Several independent tier-3 sources agree. ConquestCapped's changelog briefly claimed the capitals were cross-faction (15 Nov) and reverted that on 16 Nov. No Blizzard document on AH scope was found.

### C3. The Forever AH uses retail-style commodity trading: stackables are sold by quantity, the cheapest units fill first, and identical prices are collapsed. Gear is listed per item.
- Source: ConquestCapped AH guide (above)
- Tier: 3   Data period: Nov 2026
- Evidence: commodities ("ore, herbs, cloth, leather, dust, essences, potions") are sold by quantity and orders fill from the cheapest units first; gear, bags and most recipes are listed one auction per item (paraphrased from the fetched page).
- Also supported by: Blizzard forum OP 1 Dec 2026, "With the new auction house system that automatically buys the cheapest items for you, undercutting has become rampant" https://us.forums.blizzard.com/en/wow/t/2434403; beta Reddit comment, "commodities auctions are handled in the retail auction house which appears to have been brought over to forever… all auctions within a specific price are collapsed" https://www.reddit.com/r/woweconomy/comments/1wypsqq/ (read via the Pullpush archive)
- Confidence: Medium-High

### C4. The minimum AH deposit was 1 silver at launch. Blizzard announced 1 copper on 10 Nov, pulled it, and shipped it with the 17 Nov (US) maintenance.
- Source: WoW: Forever Hotfixes thread — Kaivax (Blizzard), posts dated 10–12 Nov 2026 — https://us.forums.blizzard.com/en/wow/t/2403040
- Tier: 1   Data period: Nov 2026
- Evidence: "We've temporarily removed Auction House changes from yesterday's update, as they will go live with scheduled weekly maintenance on November 17." The 10 Nov note read "Adjusted the minimum deposit amount to 1 copper (was 1 silver)" (quoted by Warcraft Tavern https://www.warcrafttavern.com/forever/news/class-economy-changes-wow-forever-hotfixes-for-november-10/).
- Also supported by: TwistedVoxel 17 Nov ("The November 17 maintenance lowered the minimum deposit from 1 silver to 1 copper", paraphrased); KamiLabs 16 Nov https://kami-labs.fr/en/wow-forever/hotel-des-ventes-wow-forever-depot-1-cuivre/
- Confidence: High that it was announced and scheduled. Medium that it went live: confirmation comes from tier-3 sources only.

### C5. Hourly Forever AH price data appears to be available from Blizzard's Game Data API. Third-party sites publish hourly prices per region/ruleset/faction from it, but the API is not documented for Forever.
- Source: Timesaver Forever auction prices — https://timesaver.gg/wow-forever/auction-prices
- Tier: 3   Data period: scanned 10 Dec 2026
- Evidence: "Blizzard's Game Data API for World of Warcraft: Forever"; "Prices come from the Blizzard API once an hour."; "The API is not officially documented for WoW Forever, so a scan can be late."
- Also supported by: outof.games, "Prices from the US Normal Alliance, Horde and Blackwater auction houses, checked every hour… Updated 46 minutes ago, by Blizzard." https://outof.games/realms/forever/auctions/
- Contra (pre-launch): the CraftPath dev wrote "No API data for Forever yet, so it runs entirely on uploaded AH scans" (6 Oct, beta) https://www.reddit.com/r/woweconomy/comments/1wyzqtd/
- Confidence: Medium. Two sites claim it independently, but there is no Blizzard documentation. This matters for SQ2/4 (TSM/price data).

### C6. Forever has no WoW Token, and Blizzard said there are "no plans" for Tokens or boosts. Gold cannot pay for the subscription.
- Source: WoW Forever – No Plans for WoW Token or Character Boosts — Warcraft Tavern (Val Hull), 14 Sep 2026 — https://www.warcrafttavern.com/forever/news/wow-forever-no-plans-for-wow-token-or-character-boosts/
- Tier: 2/3   Data period: Sep 2026
- Evidence: "there won't be WoW Tokens or Character Boosts in WoW Forever on launch." Clay Stone (Blizzard): "you get better at the game by playing the game."
- Also supported by: GamesRadar headline "World of Warcraft Forever devs have no plans to implement tokens or level boosts" https://www.gamesradar.com/games/world-of-warcraft/world-of-warcraft-forever-devs-have-no-plans-to-implement-tokens-or-level-boosts-confirms-blizzard-as-the-journey-is-so-important/; TwistedVoxel 17 Nov, "Forever has no WoW Token, so gold has to be earned in the game."
- Player demand for one exists: forum thread "Wow token is needed badly" (2 Dec, 66 posts) https://us.forums.blizzard.com/en/wow/t/2435770
- Confidence: High

### C7. Blizzard's anti-RMT "Temporary Economy Hold" restricts trade, mail, guild banks and the AH on suspected accounts, and Blizzard admits false positives. Players now fear mail, trade tips and AH selling.
- Source: Temporary Economy Holds For RMT — Kaivax (Blizzard), 13 Oct 2026 — https://us.forums.blizzard.com/en/wow/t/2381433
- Tier: 1
- Evidence: "You will have restricted use of trade, mail, guild banks and the Auction House while this economic hold is in place." "There may be false positives while things are fine tuned."
- Player effect: "I've decided to never open a trade window, never go to the AH, and will just vendor everything" (forum, 23 Nov) https://us.forums.blizzard.com/en/wow/t/2426644
- Confidence: High (mechanic). The player fear is anecdotal.

### C8. Blizzard actively limits gold income. Instance resets were cut to 5 per dungeon per hour (was 10) on 21 Nov. There is no XP-to-gold conversion at 60, but most quests at level 48+ gained gold rewards on 10 Nov. After the Blackmaw Hold loot bug, Blizzard removed the gold and suspended accounts.
- Source: WoW: Forever Hotfixes thread — Kaivax — https://us.forums.blizzard.com/en/wow/t/2403040
- Tier: 1   Data period: Nov 2026
- Evidence: "Players can now reset and enter each dungeon a maximum of 5 times per hour (was 10)." "Most quests level 48 and higher now additionally reward gold." "WoW Forever does not include the XP-to-gold conversion for level 60 quests…"
- Also supported by: Actions For Blackmaw Hold Abuse (Kaivax, 17 Nov) https://us.forums.blizzard.com/en/wow/t/2419757: "When a single location proves so lucrative that it overshadows all other sources, we generally adjust it"; "we are in the process of removing all such gold earned, as well as applying account suspensions to significant abusers."
- Confidence: High

### C9. Players widely report that ordinary goods sell at or near vendor price on the megaserver AHs, and that gold is scarce.
- Source: "Nothing is valuable on AH?" — Blizzard Forever forum, 14 Nov 2026 (115 posts) — https://us.forums.blizzard.com/en/wow/t/2416037
- Tier: 3   Data period: Nov 2026
- Evidence: "nearly everything is going for just a few copper over the vendor price."
- Also supported by: "The state of the pve ruleset economy" (17 Nov), "everything except high end mats are sold for the exact price as you get for just vendoring" https://us.forums.blizzard.com/en/wow/t/2419848; "So what is the Blizzard-approved method of farming gold?" (22 Nov), "Gathering professions? Market is flooded and even max level materials sell for a few silver. Even the coveted Black Lotus goes for a whopping 5 gold." https://us.forums.blizzard.com/en/wow/t/2425675; TwistedVoxel price table (Runecloth 20s→7s, Devilsaur Leather 12g→69s, Thorium Bar 1g→under 19s).
- Confidence: Medium. The direction is consistent across many posts, but the magnitudes come from snapshots.

### C10. A Forever Black Market vendor (Mister Graphed, Riverglades) sells Black Lotus, Arcane Crystal, Death Lotus and Fel Crystal for 50g each with no limit. That effectively caps those prices. A BMAH (Madam Swyndle) also auctions rare items as a gold sink (e.g. Deathcharger's Reins at 3,000g during beta).
- Source: TwistedVoxel, 17 Nov 2026 (above); KamiLabs Black Market, 26 Sep 2026 — https://kami-labs.fr/en/wow-forever/marche-noir-wow-forever-riverglades/
- Tier: 3   Data period: beta (Sep) and post-launch scan (17 Nov)
- Evidence: TwistedVoxel says Mister Graphed sells those four items for 50 gold each, unlimited, which caps rare-material prices (paraphrased). KamiLabs: "Blizzard rotates them in at random, and the highest bidder wins"; Deathcharger's Reins 3,000g.
- Also supported by: forum, "We may even see Black Lotus for under 50g again. Just because the new vendor sells them for that price…" https://us.forums.blizzard.com/en/wow/t/2434403. Icy Veins headline "WoW Forever Just Landed One of Retail's More Controversial Systems" (403, not read).
- Confidence: Medium

### C11. The main gold sinks are riding and training: Apprentice Riding 100g at 40, Journeyman Riding 1,000g, class training 1–60 about 206g, dual spec 50g. Blizzard moved mount cost into riding training.
- Source: TwistedVoxel, 17 Nov 2026
- Tier: 3
- Evidence: Apprentice Riding at 40 costs 100 gold (90 at Honored); Journeyman Riding costs 1,000 gold; training 1–60 about 206 gold; dual spec 50 gold (paraphrased from article).
- Also supported by: Blizzard Deep Dive recap, "shifting the up-front mount cost into training and granting a mount when players learn the riding skill" https://news.blizzard.com/en-us/article/24303313; forum "How are people affording riding at 40?" (81 posts) https://us.forums.blizzard.com/en/wow/t/2417744
- Confidence: Medium

### C12. Endgame raid consumables and cooldown crafts are the highest-value AH markets. On 10 Dec (US Normal Alliance), the largest markets by value were Flask of Supreme Power (36g50), Flask of the Titans (41g20), Mooncloth (41g98), Arcanite Bar (29g07), Refined Deeprock Salt (26g23), Cured Rugged Hide (14g56), Black Lotus (13g02) and Nexus Crystal (54g75).
- Source: outof.games Forever auctions, "Biggest markets" — https://outof.games/realms/forever/auctions/
- Tier: 3   Data period: one hourly snapshot, fetched 10 Dec 2026
- Evidence: (from "Biggest markets" list) "Flask of Supreme Power: 35,995 gold total, 986 units, 36 gold 50 silver"; "Mooncloth … 41 gold 98 silver."
- Also supported by: TwistedVoxel 17 Nov (Flask of the Titans about 30g with materials about 15g; Arcanite Bar 57g41; Mooncloth 36g), which shows the same items at the top.
- Confidence: Medium on which items rank highest. Exact prices are Low.

### C13. Forever-specific crafting content: 600+ new recipes, profession "campfire" objects (blueprints from dungeon bosses), reagent bags, account-wide profession Legacy talents, and Tauren Cultivation. Jewelcrafting is absent.
- Source: Blizzard Deep Dive Panel Recap — https://news.blizzard.com/en-us/article/24303313
- Tier: 1
- Evidence: "over 600 new recipes across professions and level ranges"; "advanced Blueprint recipes from dungeon bosses."
- Also supported by: Warcraft Tavern Professions guide https://www.warcrafttavern.com/forever/guides/professions/ (campfire objects, Seed Hybridizer, Fishing Rack, reagent bag slot, Legacy talents; a commenter notes there is no Jewelcrafting).
- Confidence: High (recipes and campfires). Medium for the rest.

### C14. A Forever-only profession currency (Merchant's Favor) is earned by filling Waylaid Crates with materials. Craftsman's Writs give reputation. Both factions sell recipes and a mount. In December, Writs became one-time completions with higher reputation, and Blizzard said it is "taking a hard look" and will add recipes every patch.
- Source: WoW: Forever Hotfixes thread — Kaivax — https://us.forums.blizzard.com/en/wow/t/2403040
- Tier: 1   Data period: Dec 2026
- Evidence: "Craftsman's Writs are now one-time completion quests (were daily)." "Artisan writs now give 300 reputation (was 200) and up to 6 gold (was 2 gold)."
- Also supported by: Warcraft Tavern, 19 Nov https://www.warcrafttavern.com/forever/news/blizzard-taking-a-hard-look-at-merchants-favor-factions-in-wow-forever/ (more recipes in "_every_ future patch"); outof.games Waylaid Crates page, which ranks crates by gold per Favor from AH prices https://outof.games/realms/forever/auctions/waylaid-crates/?tier=artisan; forum "Please remove the merchant favor system" (26 Nov, 216 posts) https://us.forums.blizzard.com/en/wow/t/2429887 (title only read).
- Confidence: High

### C15. Profession cooldowns differ from Classic. Iron→Gold and Mithril→Truesilver are 1h, Arcanite 47h, the new Transmute: Legionite 47h, Mooncloth 95h and Salt Shaker 71h. The long cooldowns are worth about 13–20 g per day of cooldown each.
- Source: WoW Forever profession cooldowns — KamiLabs (Kami), 24 Nov 2026 — https://kami-labs.fr/en/wow-forever/temps-de-recharge-metiers-wow-forever/
- Tier: 3   Data period: prices from one EU PvP AH, 24 Nov (Auctionator scan)
- Evidence: (table) Transmute: Iron to Gold, Forever 1h vs Classic 1 day, about 0.07g net. Salt Shaker about 20 gold per day of cooldown; Mooncloth about 13.4 gold per day. The author: "these amounts hold for one day, on one realm."
- Also supported by: RankedBoost crafting guide, 23 Nov, "The cooldown is 1 hour, down from 24 hours in the original game" https://rankedboost.com/world-of-warcraft/forever/gold-farming/crafting-and-trading/
- Confidence: Medium-Low. Durations come from tooltips and were not timed in game. Whether transmutes share a cooldown is unverified.

### C16. The most-cited level-60 solo dungeon farms yield about 40–60 g/h, with up to about 100 g/h for some Hunter, Rogue and caster runs (DM North tribute 55–90, DM East 60–90, Maraudon about 45–55, BRD pickpocket 45–55). The 5-resets-per-hour cap limits them.
- Source: WoW Forever Solo Dungeon Gold Farming at Level 60 — ConquestCapped (undated, no author) — https://conquestcapped.com/guides/wow-forever/solo-dungeon-farming/
- Tier: 3 (gold seller)
- Evidence: Expect 40 to 60 gold an hour from most farms, up to about 100 (paraphrased); "You can reset and enter each dungeon at most 5 times per hour."
- Also supported by: forum OP listing player farms (3 Dec): Shaper's Terrace frost mage "110 gold per hour", Blackmaw Hold warrior "80 gold per hour", Maraudon "50-60g per hour", Sunken Temple "60 gold an hour" https://us.forums.blizzard.com/en/wow/t/2437629; WoW Community Council member, "I made around 450 gold today just running endgame dungeons" https://us.forums.blizzard.com/en/wow/t/2428699
- Confidence: Low-Medium. The figures are self-reported, and Blizzard keeps nerfing loot (Shaper's Terrace and Blackmaw trash loot reportedly gutted, https://us.forums.blizzard.com/en/wow/t/2442732).

### C17. Open-world farming is the other main cited method: Zul'Mashar trolls (EPL) at about 50–150 g/h (about 100 g/h without lucky drops), Surf Gliders in Tanaris at about 42 g/h at level 47 with Skinning and Mining, and group level-60 dungeons at about 24 g/h per player.
- Source: Up to 150 gold per hour in WoW Forever — Mein-MMO (Karsten Scholz), 4 Dec 2026, from Frostadamus's video https://www.youtube.com/watch?v=BjzXZkJ8RlU — https://mein-mmo.de/en/up-to-150-gold-per-hour-in-wow-forever-classic-pro-finds-currently-the-best-gold-farm,1598935/
- Tier: 3
- Evidence: initially just over 50 GPH, later about 150 GPH, with an epic world drop likely inflating that figure (paraphrased).
- Also supported by: TwistedVoxel, 17 Nov (Surf Gliders about 42 g/h; group dungeons about 24 g/h per player; Scarlet Monastery chest farm about 40 g/h, since hotfixed). RankedBoost's 138-method table ranks DM East/Stratholme dungeon farms and skinning (Rugged Leather, scorpids) highest, though with vendor-value-only estimates (DM East imp farm about 27g59/h) https://rankedboost.com/world-of-warcraft/forever/gold-farming/
- Confidence: Low-Medium

### C18. Players describe AH crafting and flipping on Forever as thin-margin and manipulated: rampant 1c undercuts, "bait" single-unit listings exploiting the default UI's auto-price, and bots relisting.
- Source: "Market Manipulation" — Blizzard Forever forum, 30 Nov 2026 (74 posts) — https://us.forums.blizzard.com/en/wow/t/2433649
- Tier: 3
- Evidence: "People make AH posts on accounts, well under the market value to bait others to post at that price, to buy those listings… Can't even make gold trying to play this game fairly. Guess I need to go learn the skinning loop in Shapers for 100g/ hour"
- Also supported by: "AH Scam - Baits and Bots" (27 Nov, 70 posts) https://us.forums.blizzard.com/en/wow/t/2430548; "Undercutting is killing crafting sales" (23 Nov, 114 posts) https://us.forums.blizzard.com/en/wow/t/2426578; beta goblin on Reddit, "i'm leaning more into gathering and crafting margins for forever instead of trying to out-flip a region-wide AH" https://www.reddit.com/r/woweconomy/comments/1wypsqq/
- Counter-view: top replies say "Free market is free market" (33 likes), and "Take the half-second to look at how much you're listing an item for" (28 likes).
- Confidence: Medium (the sentiment is widespread). Impact is unquantified.

### C19. Enchanters cannot sell enchants on the AH (no vellums), so they work for tips. A chat-scanning addon that auto-invites/whispers enchant requesters has become widespread enough to spark a 174-post thread.
- Source: "Ban the Enchanting Bot Addon or ADD VELLUMS!" — Blizzard Forever forum, 7 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2442364
- Tier: 3
- Evidence: "there is actually an Addon that scans chat constantly for anyone saying anything about wanting an Enchant and it automates the invite/message for you"; top reply (69 likes): "Enchanting is the ONLY profession that we cannot use to benefit our own alts. It's the ONLY profession that cannot make money on the AH."
- Confidence: Medium. This is a ToS-grey area Kezan should avoid (automation).

## Part B: Player tool demand (quotes)

### C20. A player asked for a GPH addon that values looted items at AH price, and said Gold Forever's farm GPH uses only vendor price.
- Source: "Anyone has an actual Gold per hour addons that works?" — Blizzard Forever forum, 7 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2442590
- Tier: 3
- Evidence: "Every addon that claims to calculate my gold per hours is just not working… Anyone has one that works that actually tells your real gold per hour with the items VALUE IN AH adding up to the gold per hour when you loot them ??" Reply after being pointed to "forevergold": "the gold per hour farm in that one dont work it dosent add the price of the consumables im looting from the AH but just the vendor price."
- Confidence: Medium (one user, but it maps directly onto Kezan's core feature)

### C21. The "what should I farm" recommender GoldScout (crowd-sourced Forever drop rates, AH-priced GPH ranking, a hunt mode with a kill/drop/GPH panel, Blackwater price tooltips, a desktop companion) reported 38 data-sharing players and 20,420 recorded kills by 16 Nov.
- Source: "I made a free addon that tells you what your character should farm for gold" (10 Nov, 30 posts) https://us.forums.blizzard.com/en/wow/t/2409046; "Community goal: 300 mobs…" (16 Nov) https://us.forums.blizzard.com/en/wow/t/2417391
- Tier: 3 (developer self-report)
- Evidence: "ranks what it can farm or craft for the most gold per hour, using prices from your own auction house"; "38 of you now share your loot data, and together you've recorded over 20,000 kills"; "Every drop rate in GoldScout comes from players looting in game. Nothing is copied from Wowhead." A skeptic replied: "If it doesn't have data, how could it possibly be useful?"
- Confidence: Medium. This shows both demand and an existing competitor for farm recommendation and drop-rate data.

### C22. Players want AH pricing without manual scanning (TSM-style). Pre-launch, TSM wasn't working on Forever, and alternatives (AHLedger, Forever Ledger) appeared. Post-launch, one complaint says TSM auto-enabled after an update with buyout confirmation off, costing the player 400g.
- Source: "Auction House Ledger/AH data addon alternatives" — r/wowforever, 24 Sep 2026 (via Pullpush archive) — https://www.reddit.com/r/wowforever/comments/1wonwhx/
- Tier: 3
- Evidence: "usually I use TSM as i LOVE not needing to always scan AH data but it doesn't seem to be updated for WoW Forever yet." The AHLedger dev replied: "I'm working hard to create something that is new in the space… different from TSM too."
- Also supported by: "TSM caused me to spend 400 gold after enabling itself" (9 Dec) https://us.forums.blizzard.com/en/wow/t/2444798, "by default does not have the confirm buyout price button enabled"; r/woweconomy "has anyoone got TSM wokring for wow forever??" (22 Sep, removed) https://www.reddit.com/r/woweconomy/comments/1wn9i03/
- Confidence: Medium

### C23. Players want safe mail handling: open-all only from the AH and their own characters, because they fear RMT bans from gold sent by strangers.
- Source: "What's a good addon that lets me open all mail from the AH and my own characters and not from randoms?" — r/wowforever, 3 Oct 2026 (Pullpush) — https://www.reddit.com/r/wowforever/comments/1wwqm2w/
- Tier: 3
- Evidence: "I keep seeing posts about people randomly sending small amounts of bought gold to troll others and get them banned… Are there any addons to safeguard against this and still be able to open all?"
- Also supported by: Blizzard forum "Looking for a Forever addon" (2 Dec), "That will hold my money on one character until I open the mailbox and can set another toon as the recipient" https://us.forums.blizzard.com/en/wow/t/2435741 (ambiguous request, likely mail/gold routing)
- Confidence: Medium (low volume, but tied to the documented economy-hold mechanic in C7)

### C24. Players ask for pricing safeguards: a warning when vendoring beats the AH, and a warning when the default posting price is far below the usual price (anti-bait).
- Source: "The state of the pve ruleset economy" — Blizzard forum, 17 Nov 2026 — https://us.forums.blizzard.com/en/wow/t/2419848
- Tier: 3
- Evidence: "one of my favourite features of Auctioneer on other game versions has been the mod warning 'Hey! You would make more money by vendoring this!'"
- Also supported by: "AH Scam - Baits and Bots", "A warning when the default price is well below what the item usually sells for would also help players catch it before they post." https://us.forums.blizzard.com/en/wow/t/2430548; "Request for Minimum Listing Price Safeguards" (16 Nov) https://us.forums.blizzard.com/en/wow/t/2417399
- Confidence: Medium

### C25. The Writ and Waylaid Crate system creates tool demand: a zone filter for writs, and crate cost calculators fed by live AH prices.
- Source: "Blizzard just ruined the Craftsman Writ system…" — Blizzard forum, 9 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2444526
- Tier: 3
- Evidence: "you had to use an addon to filter writs by zone"; "there's no indication if you've already turned in any particular writ until AFTER you buy it and click it."
- Also supported by: WaylaidCrates.com dev (r/woweconomy, 25 Sep), "I would eventually love to pull current prices directly from the Auction House… perhaps an addon could eventually serve as middleware" https://www.reddit.com/r/woweconomy/comments/1wq8mj6/; a reply: "figure out the average cost of that Kodo mount for 5k merchants favor"
- Confidence: Medium

### C26. There is demand for gold-source ledgers, but it is mixed with suspicion. "Haanko Gold Guard" (logs gold sources and assigns an RMT "risk level") and an "IRS addon" drew skeptical replies.
- Source: r/wowforever, 4 Oct 2026 (Pullpush) https://www.reddit.com/r/wowforever/comments/1wxinzb/; Blizzard forum "The IRS Addon" (2 Dec) https://us.forums.blizzard.com/en/wow/t/2436889
- Tier: 3
- Evidence: Dev: "I wanted a better way to keep track of where gold was actually coming from… trades, mail, Auction House, quests, vendors, loot". Replies: "We already have these. Whats different or better about yours?"; "now we'll get randos getting attacked with pitchforks because an addon said they cheated."
- Confidence: Medium. Income-source accounting is valued, but RMT-policing features are toxic.

### C27. The minimap API was restricted in early November, breaking the NodeSight gathering addon (it showed node types on minimap dots). Players asked Blizzard for an accessible alternative.
- Source: "Recent Minimap API Restrictions Completely Broke Gathering for Controller and Accessibility Users" — Blizzard forum, 7 Nov 2026 — https://us.forums.blizzard.com/en/wow/t/2405311
- Tier: 3
- Evidence: "the recent patch that disabled the automated minimap-reading API functionality—the change that unfortunately broke the Node Sight addon."
- Also supported by: bug report "Minimap tracking dot names hidden from addons since Nov 13 - intended?" https://us.forums.blizzard.com/en/wow/t/2415650 (title only)
- Confidence: Medium. Relevant to SQ4: gathering-helper features are constrained.

### C28. A vocal minority opposes AH addons outright, though Auctionator appears in community must-have lists.
- Source: "Please stop killing addons" — Blizzard forum, 9 Nov 2026 — https://us.forums.blizzard.com/en/wow/t/2407409
- Tier: 3
- Evidence: "They 100% need to kill of AH addons IMO." (6 likes). From "Must have addons" (5 Nov): "Elvui, Leatrix Plus, Questie, BugGrabber, BugSack, Details, NovaInstanceTracker, ItemRack, and Auctionator." https://us.forums.blizzard.com/en/wow/t/2401529
- Confidence: Medium

## Ranking of methods (by how often cited, with reported GPH)
1. **Level-60 dungeon farming, solo or group** (Maraudon, DM N/E, BRD, Strat/Scholo, the new Shaper's Terrace/Blackmaw/Krol'dok): most cited in forums and guides, with the highest reported GPH (40–110). Blizzard repeatedly nerfs it (C8, C16).
2. **Open-world mob farming plus skinning** (Zul'Mashar, Surf Gliders, devilsaurs, Rugged Leather): heavily cited, 40–150 g/h claims (C17).
3. **Gathering and selling raw mats**: universal leveling advice, but post-launch players say prices are near vendor because of megaserver oversupply (C9). It has value mainly for crate turn-ins and endgame mats.
4. **Raid consumables and cooldown crafts** (flasks, Arcanite/Legionite, Mooncloth, Salt Shaker): the biggest AH markets by value (C12). Cooldown crafts give about 13–20 g/day each (C15). Demand should rise with raids opening on 9 Dec. One forum claim says "titans flask or supreme power flask can make 1000g a day" (2428699, unverified).
5. **AH flipping and arbitrage** (including faction ↔ Blackwater): discussed, but contested and seen as manipulation-heavy (C18). No GPH figures.
6. **Services** (enchanting tips, summons, lockpicking): exist, but feel risky under economy holds (C7, C19).
7. **Fishing**: low (RankedBoost: Elemental Water about 3.7 g/h; a "Fishing at 300" thread exists).

## Contradictions
- **Black Lotus price**: about 40g (10 Nov), 15g (12 Nov), 8g46 (17 Nov, EU PvP, TwistedVoxel), "5 gold" (22 Nov forum), 13g02 (10 Dec, US Normal, outof.games). The differences come from ruleset/region and timing. The 50g vendor caps the top.
- **Whether gold-making is viable**: "Impossible to make gold" (https://us.forums.blizzard.com/en/wow/t/2426611, 195 posts) vs. "I made around 450 gold today just running endgame dungeons" and "I've had no problem at all making gold". Class (mage/hunter vs plate), level and nerf timing likely explain the split.
- **Capital AH cross-faction?**: ConquestCapped flip-flopped between 15 and 16 Nov. The current consensus (it, TwistedVoxel, outof.games) is faction-separate with Blackwater neutral.
- **Writs**: guides (GameLeap, 14 Nov) describe daily turn-ins. Blizzard's December hotfix made them one-time. Guides are stale.
- **Forever AH API**: CraftPath (beta, 6 Oct) said no API. Timesaver and outof.games (December) say they pull hourly from Blizzard's API.

## Gaps and leads
- **Post-launch Reddit is unreachable**: reddit.com is blocked, and the Pullpush archive ends 13 Oct 2026 (beta). r/wowforever and r/woweconomy after 4 Nov are uncovered, so player quotes are skewed toward the official US forum. The EU forums were not searched.
- No **Blizzard document** on AH scope, cut and deposit formula. Third-party AH-scope claims depend partly on client-table inspection.
- No rigorous GPH data. All figures are self-reported or from gold-seller sites. GoldScout's crowd data (wowgoldscout site) could supply drop rates but wasn't read.
- Icy Veins (403) has several relevant Forever economy articles (deposit, BMAH, campfire, weekly hotfix summaries) that were not read.
- TSM: public-data page lists "Forever" in its nav, but /public-data/forever/us returned 404. Whether TSM's region data for Forever exists is unresolved (hand to SQ2/SQ4).
- Raid opening (9 Dec) will shift demand to consumables. There is no post-raid price data yet.
- Leads: forum threads "Gold Forever"/"Auctionator" complaints (https://us.forums.blizzard.com/en/wow/t/2415836), "AH 'Fishing' Exploit" (c171, 2425065), "Auction House Display Bug - Expired auctions still showing" (2440241), and Massively OP "Blizzard Can't Ban Its Way Out of WoW Forever's Gold Problem".

## Sources consulted but not used
- https://www.tentonhammer.com/articles/what-a-realmless-classic-economy-means-for-gold — pre-launch (1 Oct), body not readable; superseded.
- https://www.mmogah.com/price-tracker/wow-forever-gold, timesaver gold price, playerauctions — RMT storefronts.
- https://overgear.com/guides/wow-forever/earning-gold/ — 403.
- https://www.gamesradar.com/…wow-forever-doesnt-allow-gdkp… — body not retrievable (headline only: GDKP banned, "something we're taking very seriously").
- https://www.gameleap.com/articles/wow-forever-professions-gold-guide — automated content; writ info stale.
- https://www.reddit.com/r/woweconomy/comments/1wqd4lb/ — speculative pre-launch "economic analysis".
