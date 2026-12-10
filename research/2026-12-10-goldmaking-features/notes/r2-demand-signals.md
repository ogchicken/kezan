# R2: What WoW: Forever gold-makers need from tools, and how gold is made after raids opened (9 Dec 2026)

## Summary
This round adds sources r1 lacked: the EU Blizzard forum (Discourse JSON API, about 120 Forever threads scanned and about 30 read), roughly 45 more US-forum threads from 1–10 Dec, the titles and descriptions of about 30 Forever gold videos on YouTube, about 800 YouTube comments on 14 of those videos, and three Forever guide sites. Reddit after 13 Oct is still unreachable (reddit.com 403, the Pullpush archive ends 13 Oct, the redlib mirrors are bot-walled, and the search tool blocks reddit.com). Bluesky's public API returned 403.

**Findings**

1. **Raid consumable cost is the dominant economy topic since raids opened.** Players report 100–500 g spent per raid night, and flasks jumped from about 15–20 g to about 50 g on 9 Dec. Players explicitly describe consumables as a "grocery list" they keep in documents. The need this creates is planning consumables and deciding whether to make or buy them, which no Forever addon is reported to cover.
2. **Viewers of farm videos repeatedly ask which addon tracks loot and GPH.** They also dispute creators' GPH claims ("tracked them all with money looter and a google spreadsheet. It's 40g an hour"). That is direct demand for honest, AH-valued, outlier-aware GPH, which is Kezan's core.
3. **Vendor-versus-AH selling safety is the most widely raised tool theme by source count**, but players already point to Auctionator's low-price warning as the remedy.
4. **Fear of RMT and economy holds shapes how people handle mail, trades and splits.**
5. **An undocumented 7 Dec hotfix cut the vendor price of endgame dungeon reagents by 80%**, so vendor-value fallbacks can go stale.
6. **Guides overwhelmingly tell players to install Auctionator.** Only Boophie's Gold Capped (a commercial suite) and Mastercraft bundle farm or loot appraisal.
7. **Farm content draws far more YouTube views than AH or addon content.** This is a proxy for interest, not for tool need.

Confidence is medium on theme ranking (tier-3 only, forum-skewed) and low on every GPH or price figure.

## Claims

### Part A: Tool demand themes (quotes)

### C1. Viewers of Forever farm videos repeatedly ask which addon tracks loot, gold and GPH, and whether it values loot from AH prices.
- Source: YouTube comments on "I've Been Farming Gold WRONG All This Time! - WoW Forever" (Frostadamus, published 2 Dec 2026, about 320k views) — https://www.youtube.com/watch?v=BjzXZkJ8RlU
- Tier: 3   Data period: comments 3–9 Dec 2026 (retrieved via the YouTube comments endpoint, 10 Dec)
- Evidence: "what UI do you use? so clean! I want it all. mainly the loot and gold per hour stuff." / "Hello what addon u used to track kills and loot" / "whats that moneylooter addon? cant find it on curse" / "wich mod do you use to track the ah values? I think I need one with a desktop app so I don't have the need for scanning the ah continously"
- Also supported by: NickTew "The Best Gold Farm I've Tested BY FAR" (7 Dec, about 108k views) https://www.youtube.com/watch?v=9HzgUE12z2E — comments say "What addon do you use to track gold?" and "that moneylooter addon, does it include an addon that scan the auction house to determine the value of items or do you have to use another paired with it?"; r1 C20 (US forum 2442590, "items VALUE IN AH adding up to the gold per hour").
- Confidence: Medium. The questions recur across independent videos, but each comment is a single user.

### C2. Players dispute creators' GPH claims and measure their own results, which runs well below the advertised figures. They object specifically to GPH inflated by AH valuation or rare drops.
- Source: comments on Spottman, "This Gold Farm Feels ILLEGAL In WoW Forever" (4 Dec 2026; the description claims "around 100 gold per hour with enchanting, and 65 to 75 gold per hour without") — https://www.youtube.com/watch?v=ABQKm9HmS3s
- Tier: 3   Data period: comments 5–9 Dec 2026
- Evidence: "I've done 25 runs (5 hours) and tracked them all with money looter and a google spreadsheet. It's 40g an hour for a non enchanter." / "Stop with these million gold farm per hour if it's relied oh AH. It's just a straight clickbait" / "The math on this is completely off. I was making 40G/hr (5 lockouts) consistently"
- Also supported by: TempOH DM East video comment (https://www.youtube.com/watch?v=aCdunKp3fp8, 9 Dec): "No way it's 400g an hour… Itested it and it's barerly 40g/h like Mara with sometimes 400g drop like 1 in 700 runs". On Frostadamus (C1), a creator claim of 800 g in 10 h drew replies of "barely made 20g/h" and "30-40g/hour max". On NickTew, replies reported "barley 30 gold per hour… VERY crowded across multiple layers" and "80 Minutes and Left with 36G per hour".
- Confidence: Medium. The pattern is consistent across four videos. It supports Kezan's planned "GPH without the biggest drop" and AH-versus-vendor-valued GPH.

### C3. Players want to know, at the moment they vendor, whether an item sells for more on the AH.
- Source: "Searching for a specific addon…can you help?" — EU Blizzard forum, 13 Nov 2026 — https://eu.forums.blizzard.com/en/wow/t/642297
- Tier: 3
- Evidence: "I hate vendoring things without checking the AH if it has a good selling price… whenever you mouseed over an item it could tell you the AH price. Is there an addon like that in Forever?" The answer was "I personally use Auctionator." A reply warns that tooltip prices go stale: "every AH addon have their data updated only when scanning the entire AH or searching for specific item, thus the price displayed in tooltip might no longer be t[rue]".
- Also supported by: "Is the auction house economy borked?" (EU 645544, 24 Nov), "how do you know if an item is available at the auction house and for what price? Especially if you're doing quests and leveling and your bags have gotten full?"; "AH ruined!" (EU 649409, 9 Dec), "If I can't get at least double the vend value on the AH, id[…]" and "I do check vendor price, if an item price + deposit is to close to vendor I just vendor stuf[f]"; r1 C24.
- Confidence: Medium. The need is real, but Auctionator tooltips already serve the basic version.

### C4. Selling below vendor value and "bait" listings are a top complaint. Several players name Auctionator's low-price warning as the existing fix.
- Source: "Using Automation to scam people" — US Blizzard forum, 29 Nov 2026 (39 posts) — https://us.forums.blizzard.com/en/wow/t/2432999
- Tier: 3
- Evidence: "just get auctionator, it says "this price is low are you sure you want to post it at this price?""; "this make a popup if the sale price is at or below vendor value. easy"
- Also supported by: "Market Price Poisoning (AH)" (US 2425465, 22 Nov), "Auctionator does this and should be used by everyone."; "Auction House being automated by something" (US 2413977, 13 Nov), "PS: use auctionator, it will warn you if you are about to post something at a price that is too low."; EU "Auction house "bait listing" scam — what I built to counter it" (EU 646137, 26 Nov), where the author built "Bargain Sniper" and asks Blizzard for "A warning to the seller before posting far below the current lowest price"; "Auction House PSA – Please Stop Selling Items on AH at Vendor Value!" (US 2422527, 19 Nov).
- Confidence: Medium-High that the need exists. The evidence is high that the basic warning is already served by Auctionator.

### C5. Random-suffix gear ("of the Owl/Beast") misleads sellers, because the default Sell tab shows competing prices for all variants.
- Source: top comment (48 likes) on "How the WoW Forever Auction House Actually Works (I Tested Everything)" — Merchant Class Gaming, 25 Nov 2026, about 70k views — https://www.youtube.com/watch?v=8_zCsRtzNww
- Tier: 3
- Evidence: "the default Auction House Sell tab displays competing prices for ALL variants of an item, not just the specific variant you're selling… This can lead to players unknowingly underc[utting]"
- Also supported by: the same video's comments: "Is there a rough guide on how to price items? Green levelling items seem to be going all over the place."; "What addon are you using to show vendor prices and accurate is it?"
- Confidence: Low-Medium. Only one source, though it is the most-liked comment. This is relevant to BoE and green valuation in GPH.

### C6. After raids opened, players describe the raid consumable list as a burdensome "grocery list". Some keep it in external documents and find the tracking tedious.
- Source: "Consumables are BLOATED" — US forum, 9 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2444802
- Tier: 3
- Evidence: "managing and tracking your buffs will be tedious! As a Mage, if you actually want to use everything available, I'm looking at 11 or 12 different consumables per raid… raiding 2-3 nights a week will burn 250+ gold minimum."
- Also supported by: "Raid Consumables Grind is Ridiculous" (US 2437712, 3 Dec), "let me just give Boomy's list cause I have it on a document"; "The raid consumables list is not approachable or familiar" (US 2442546, 7 Dec), "I went through the list of potions, flasks, elixirs, imbues, and food… now I need to buy bigger bags and spend days each week farming mats or gold". The Azeroth Moments video (8 Dec, 13k views, https://www.youtube.com/watch?v=WqDU9T3-ep0) describes Savix calling "his list a grocery list". Araphorgaming's video (8 Dec, https://www.youtube.com/watch?v=4wizCqiuY68) offers "a cheap kit and a full kit for one raid night, and a shopping list for the auction house" (7g versus 83g).
- Confidence: Medium. Volume is high, but the explicit requests are for game changes, not for addons. The shopping-list and make-vs-buy need is inferred.

### C7. Reported raid-night consumable spend on 9–10 Dec ranged from about 100 to 500 g per player. Players frame it against a farm income of about 50 g/h.
- Source: "Over 500g gone" — US forum, 10 Dec 2026 (63 posts, OP 17 likes) — https://us.forums.blizzard.com/en/wow/t/2445491
- Tier: 3   Data period: raid opening, 9–10 Dec
- Evidence: "I went through 500 gold worth of consumables in a single night." Reply: "So on average if you farm 50g an HR you expect people to farm 10 hours a week consistently just to afford consumes?"
- Also supported by: "Barrow Deeps 10 Man Raid Night Results: 300g in consumes, 0 loot, 0 reals" (US 2445342); "I can't afford to raid" (US 2445437), "I spent 200g on consumes today (I only had 300g)", "Multiple people in my guild spent 100g+ on consumes for Hyjal"; "300g in consumes for 4hrs worth of raiding?" (US 2445199, 117 posts, OP 70 likes); EU "Raid consumables getting expensive day by day" (EU 647547, 2 Dec), "600g bill in one raid incoming. Flasks are doubled in 2 days."
- Confidence: Medium on direction. Figures are self-reported, from the first night, and come from progression wipes.

### C8. Fear of the anti-RMT economy hold makes players avoid trades, tips, splits and cross-faction transfers. Some route everything through the AH instead.
- Source: "Economy hold false positives in Forever" — EU forum, 6 Dec 2026 — https://eu.forums.blizzard.com/en/wow/t/648738
- Tier: 3
- Evidence: A player helping a friend with Dire Maul chest runs "had an agreement that if he got hide of the wild recipe from the chest, he'd give me a split of the profits from selling it in the AH" (the post is about the resulting hold).
- Also supported by: "Tips = ban?" (US 2426103, 22 Nov), "Only way to be safe is use AH and don't enage with players for trading"; "Crafting Scams WARNING" (EU 649421, 9 Dec), where gold sellers now "send materials like Arcanite Bar… Flask of Supreme Power etc. instead of gold" and a reply says "I'm never selling anyone anything I can post on the AH"; "Can I trade gold to myself cross faction?" (EU 649343, 9 Dec), "every large gold transaction is now instantly flagged"; "Auction house use results in ban?" (EU 645059, 22 Nov), a 30-day ban after selling Cerulean Dye; "Unsolicited Gold – How Can Players Avoid RMT Penalties?" (EU 637338, 24 Oct). One EU player's must-have list includes an addon that "not only disables, but also hides the open all mail button" (EU 634933, 26 Nov). Mechanic: r1 C7.
- Confidence: Medium. The sentiment is widespread, and the ban stories are unverified. The tool implications (mail opening only from the AH and own alts, a provenance or gold-source ledger, and splits recorded as AH sales) are inferred.

### C9. An undocumented 7 Dec hotfix cut vendor prices of endgame dungeon crafting reagents by about 80%, for example Golem Heart from 2g50 to 50s and Frilled Lich Finger from 50 g to 10 g per 20. One player first thought their addons were broken.
- Source: "Unannounced 80% Vendor Price Nerfs Are Destroying Player Confidence…" — US forum, 8 Dec 2026 (290 posts; OP 40 likes) — https://us.forums.blizzard.com/en/wow/t/2443035
- Tier: 3 (players), with a Wowhead news headline as corroboration
- Evidence: "They reduced the vendor price of Golem Hearts from 2g 50s to 50s, an 80% reduction, without any advance notice or even mentioning it in the official hotfix notes"
- Also supported by: "Endgame dungeon crafting reagents vendor price nerfed 80%" (US 2442668, 7 Dec); "Why are you changing VENDOR prices for items?" (US 2442599), "Frilled Lich Finger vendor price slashed from 50g for a stack of 20 to 10g" and "I just noticed the change and was so shocked I thought my addons were bugging out…"; Wowhead news headline "Vendor Price Nerfed on Some End-Game Dungeon Crafting Materials in WoW: Forever" (https://www.wowhead.com/forever/news/vendor-price-nerfed-on-some-end-game-dungeon-crafting-materials-in-wow-forever-384132; body and item list not retrievable); Gamingcy guide (updated 9 Dec): "Vendor prices for the new end-game boss materials were cut by 80% on December 7" (paraphrase from fetch).
- Confidence: Medium-High that it happened. No Blizzard note was found. The Dec hotfix posts in https://us.forums.blizzard.com/en/wow/t/2403040 (1–9 Dec) do not mention it. Implication: Kezan must read vendor prices live from the client, not from shipped tables.

### C10. Players want price history and trend data rather than point-in-time scans, and they worry about timing sales around raid launch.
- Source: "Will I get banned for playing the AH?" — US forum, 24 Nov 2026 — https://us.forums.blizzard.com/en/wow/t/2426522
- Tier: 3
- Evidence: "what if I use addons to see moving averages of prices based on the open blizzard api thingy? what if I try to calculate risk?" / "so I can see moving averages of prices without manually checking each item and taking notes on it?"
- Also supported by: comments on Boophie's market report (9 Dec, https://www.youtube.com/watch?v=fY4n4hTE6Aw): "you think i should sell all my herbs at lunch today? i have a weird feeling they gonna plummet tonight" (4 likes) and "flasks are alredy plummiting in price"; "So Alchemy+Herbalism is just so you can be poor now?" (US 2445434, 10 Dec), "Raids opened. Prices shot up for maybe 4 hours. Then they plummeted"; a Pathalerix video comment, "What addon tracks sale rates of items? I can't find it in TSM." (https://www.youtube.com/watch?v=s2F5yX6yIH0); C1 ("desktop app so I don't have the need for scanning").
- Confidence: Low-Medium. Several independent mentions exist. TSM and Gold Capped (desktop app) already target this for dedicated players.

### C11. Cooldown crafting is spread across alts, and players find Forever's professions "alt unfriendly". That creates cross-character cooldown and profit tracking needs.
- Source: "This has to be the most alt unfriendly version of wow ever!" — US forum, 8 Dec 2026 (77 posts, OP 38 likes) — https://us.forums.blizzard.com/en/wow/t/2443675
- Tier: 3
- Evidence: "Classic didn't have 5 different kinds of currency you had to earn for each toon separately."
- Also supported by: a Gillee video comment (https://www.youtube.com/watch?v=8EFnb27DXB8), "thinking about dropping 3 professions on my two 35lvl Alts, to do the Cooldowns crafts" and "pivoting to double crafting at 35 (alchemy/Leatherworking for Arcanite and Salt Shaker cooldowns) plus dual boxing a second account"; "Economy troubles" (US 2445319, 10 Dec), where Mooncloth fell "20+ gold" after two crafts; EU "Legionite and Arcanite bars" (EU 646633), shared transmute cooldown; Mastercraft is promoted for "Account-wide profession tracking, cooldowns, and alt management" (Jedith video, 12 Nov, about 58k views, https://www.youtube.com/watch?v=slYXzldCjqY).
- Confidence: Medium for the need. An existing addon (Mastercraft) claims to cover it.

### C12. Writ and crate players install addons to manage material costs, and are confused by the December rework.
- Source: "Can someone explain writs and crates to me like I'm a simpleton?" — US forum, 9 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2444436
- Tier: 3
- Evidence: "I even installed an addon to help costs down for when I go to up my rep, but after these changes I'm confused what is the quickest way, or most cost effective way to get rep now?"
- Also supported by: r1 C25. A reply in the same thread advises waiting: "the best approach right now is to wait for the revamp they announced."
- Confidence: Low-Medium. The system is in flux.

### C13. Group-farming and consumable cost-sharing needs exist, but GDKP is banned and splits risk economy holds.
- Source: "I can't afford to raid" — US forum, 10 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2445437
- Tier: 3
- Evidence: "If only there was a loot format that allowed people to get paid for their consumes" (3 likes). A reply: "Your entire guild's supposed to pool in materials, collectively"
- Also supported by: EU 648738 (C8, a profit split that ended in a hold); a TempOH comment about duo-boxing a route. GDKP ban: r1 sources-not-used (GamesRadar headline).
- Confidence: Low. The signal is thin, and any split tool risks policy problems.

### C14. Casual and "busy dad" players frame their need as gold per limited session and affordable raiding. Dedicated gold-makers frame theirs as market data and investments.
- Source: "Busy dad at 60: 10 ideas to respect our time…" — US forum, 6 Dec 2026 (222 posts; OP 18 likes; top reply 80 likes) — https://us.forums.blizzard.com/en/wow/t/2441636
- Tier: 3
- Evidence: "I get an hour or two at a time, and since hitting 60 I'm finding a big chunk of that goes into travelling, waiting and grinding"; top reply: "if there was ever a moment to say "retail is more for busy dads" then its now."
- Also supported by: US 2445434, "I'm not unemployed. I can't grind 24/7 to make 100g in a reasonable amount of time."; US 2443431 "Gold making and cost of game" (86 posts), "hitting 60 and needing approximately 2500g for everything and then another 100g+ weekly". Dedicated side: Gillee "These Items Are WAY Too Cheap Right Now" (27 Nov, about 152k views) and Boophie "21 Items to Buy Now Before Raids Open" (18 Nov, about 102k views), both investment-focused.
- Confidence: Medium for the segmentation. The relative sizes of the two groups are unknown.

### C15. A minority of players reject addons outright or call TSM and AH addons harmful, so some casual players won't install AH tools.
- Source: "Best addons for new players?" — US forum, 28 Nov 2026 — https://us.forums.blizzard.com/en/wow/t/2431315
- Tier: 3
- Evidence: "None. Play the game addon free." / "Vanilla needed addons. Forever does not. At all."
- Also supported by: "TradeSkillMaster Has Become Unhealthy for WoW's Economy" (US 2379645, revived 7 Dec); US 2432999, "TSM is bad for this game, and it needs to be banned"; r1 C28.
- Confidence: Medium.

### C16. Commercial AH suites face paywall skepticism: viewers ask whether Gold Capped's free addon works without a subscription.
- Source: comments on "The Best Gold Making Addon for WoW Forever (Gold Capped Full Guide)" — Boophie, 23 Nov 2026 (about 18k views) — https://www.youtube.com/watch?v=l2pxned3Pa0
- Tier: 3
- Evidence: "So where is the free in this? It needs Sub in order to work?" (2 likes); "Is this addon viable in its free version? Or are all the good features paywalled?"; "Looks like it's just doing the same thing as TSM" (3 likes)
- Also supported by: TSM complaints, "TSM caused me to spend 400 gold after enabling itself" (US 2444798, 9 Dec, r1 C22); "I installed TSM last week, but largely didn't use it because everything was confusing from a ux perspective" (Gillee comment, C11 URL).
- Confidence: Low-Medium. This is relevant to Kezan's free/MIT positioning.

### Part B: How gold is made now (post-raid launch)

### C17. On the eve of raids, Boophie's market report says about 2.6 million gold a day is spent on consumables and trade goods per region. It says the four biggest items by gold sold per day are cooldown crafts.
- Source: "This Is the State of the WoW Forever Economy" — Boophie (YouTube), 9 Dec 2026 — https://www.youtube.com/watch?v=fY4n4hTE6Aw
- Tier: 3 (creator with a commercial interest in Gold Capped; the data is Gold Capped's own)   Data period: one day before raids
- Evidence: "Players spend about 2.6 million gold a day on consumables and trade goods in each region… The four biggest items by gold sold a day are all cooldown crafts: Arcanite Bar, Refined Deeprock Salt, Mooncloth and Cured Rugged Hide."
- Also supported by: r1 C12 (outof.games top markets, the same items).
- Confidence: Medium on ranking, Low on the absolute figure (opaque method).

### C18. Cooldown-craft profit per craft after the 5% cut (sales 12–18 Nov), per Boophie: Arcanite about 28 g (about 100 g/week), Legionite about 27–30 g, Refined Deeprock Salt 38–42 g (about 90 g/week), Mooncloth 27–29 g (about 50 g/week). Alchemy ranked the #1 profession, and Enchanting becomes the sole source of Malleable Essence of Nature (97 raid recipes) from 9 Dec.
- Source: "WoW Forever Profession Cooldowns: Which Ones Make the Most Gold?" (19 Nov) https://www.youtube.com/watch?v=I2WAT9VhgDw; "Every WoW Forever Profession Ranked for Gold (Real Sales Data)" (19 Nov, about 58k views) https://www.youtube.com/watch?v=plNsFyw7lQk
- Tier: 3   Data period: 12–19 Nov
- Evidence: "Transmute: Arcanite: 28g / 28g, about 100g a week"; "from December 9th enchanters are the only source of Malleable Essence of Nature (97 raid recipes need it)"
- Also supported by: r1 C15 (KamiLabs, 13–20 g/day). Contra: a comment from about 4 Dec, "arcanite bars still cost 12-13g to make and only sell for 35 so a 22ish g profit"; "Economy troubles" (US 2445319), Mooncloth down 20+ g.
- Confidence: Low-Medium (prices move daily).

### C19. Flask prices rose before and on raid night. Flask of the Titans or Supreme Power was about 15 g (EU, 2 Dec), about 25 g (US, 30 Nov) and "30g +" (EU, 8 Dec), then "15-20g to 50g tonight" on 9–10 Dec.
- Source: "The Difficulty Is Great, But the Consumable Costs Aren't Sustainable" — US forum, 10 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2445294
- Tier: 3
- Evidence: "watching flask prices skyrocket from 15-20g to 50g tonight… Gromsblood over 1g"
- Also supported by: "Elixirs are too expensive!" (US 2433896, 30 Nov), "Flasks are 25g"; "Consumes; flasks" (EU 649274, 8 Dec), "30g + for flasks"; "Most Expensive Raids…" (EU 647372, 2 Dec), "Now it's like 15g or something like that". Counter-signal: a comment on the Boophie report, "flasks are alredy plummiting in price" (9 Dec).
- Confidence: Low (anecdotes, ruleset and faction unspecified).

### C20. Post-raid farm claims (6–10 Dec): DM East books 150–250 g/h (70–80 without books); BRD rogue 95–105 g/h; ZF feral 65–100 g/h; Felwood Toxic Horrors 75–100 g/h; herbalism 90–140 g/h. Viewers' replicated figures are mostly 30–50 g/h.
- Source: "If you can farm 2000-3000 gold in 1 day farming instances will this get you banned?" — US forum, 6 Dec 2026 — https://us.forums.blizzard.com/en/wow/t/2441063
- Tier: 3
- Evidence: "ppl printing 150-250g per hour in dire maul east killing the 3 bosses for books"; "ignoring book prices its 70-80 gold an hour with enchanting / herbing / vendoring blues"
- Also supported by: TempOH (8 Dec) "can make up to 200g per hour" https://www.youtube.com/watch?v=aCdunKp3fp8; KonradWoW (8 Dec) "95-105G Per Hour As A Rogue" https://www.youtube.com/watch?v=wn2usNPtYTQ; Boophie (8 Dec) "around 75 to 100 gold an hour" https://www.youtube.com/watch?v=7no2Zh4wbDo; EU 649409, "Doing 90g/h with Herb atm" (9 Dec); US 2445491, "I'm making in-between 100g-140g an hour merely selling herbs". For replicated figures, see C2.
- Confidence: Low. The ranges are self-reported, survivorship-biased, and contradicted by replicators.

### C21. YouTube interest in Forever gold content is dominated by farm videos. AH and investment videos come second, and gold-addon videos draw an order of magnitude less.
- Source: YouTube search results and video pages fetched 10 Dec 2026 (view counts as of that day)
- Tier: 3 (proxy)
- Evidence (titles and views): farming — Frostadamus "I've Been Farming Gold WRONG" 319,551; "This Gold Farm Is WAY Better Than I Expected" 292,827; "This Is BY FAR My Best Gold Farm Yet!" 245,991; NickTew 108,453; Spottman 109,529. AH and investing — Pathalerix "My Quest For Gold-Cap" 283,805; Gillee "These Items Are WAY Too Cheap" 152,179; Boophie "21 Items" 102,100; Merchant Class AH explainer 70,206. Gold addons — Boophie Gold Capped guide 17,890; Manthieus "17 Top Goldmaking Addons" 5,266; Sugarbeard 1,523; Merchant Class "Gold Making Addons You NEED" 1,224. Profession addons do better: Jedith Mastercraft 58,339; Calooseeus 40,528.
- Confidence: Medium as a measure of content interest. It is not a measure of tool demand.

### Part C: What guides tell Forever gold-makers to install

### C22. Guide sites name Auctionator as the AH pick and recommend no GPH tracker, gold-goal tool or accounting tool.
- Source: "Best WoW Forever Gold and Profession Addons" — RankedBoost, published 9 Nov, updated 10 Nov 2026 — https://rankedboost.com/world-of-warcraft/forever/addons/gold-professions/
- Tier: 3
- Evidence: Auctionator: "Prices from your own scans show in item tooltips, and shopping lists keep the mats you buy often." ForeverMail: "Made for WoW Forever to take over from Postal, which has no WoW Forever file." TSM's Forever file "arrived November 9, 2026"; "Its prices come from the TSM desktop app." GPH trackers, gold goals and accounting are absent (per fetch).
- Also supported by: Gamingcy Forever gold guide (Zaaid el-Greiss, updated 9 Dec; the publisher sells gold), Auctionator "shows price trends and warns you about underpriced listings" https://gamingcy.com/blog/wow-forever-gold-farming-guide; US forum list "New Flawless Addon list" (2405466), "Auctionator - Gold standard auction helper"; Sugarbeard's list (14 Oct), "Blackthornes Tradeskills / Bagnon / Better Fishing / DFL Dungeon Journal / Auctionator / Forever IRS / TellMeWhen / Tradeskill Queue / What's Training?" https://www.youtube.com/watch?v=ZPnlw6TPW-Y.
- Confidence: Medium-High (consistent across sources).

### C23. Creator-promoted all-in-one suites already bundle farm and loot appraisal with AH tools: Gold Capped (free addon plus a desktop app synced to a paid site) and Mastercraft (Loot Advisor for vendor, auction or keep; crafting profit; alt cooldowns).
- Source: Boophie, "The Best Gold Making Addon for WoW Forever (Gold Capped Full Guide)", 23 Nov 2026 — https://www.youtube.com/watch?v=l2pxned3Pa0
- Tier: 3 (vendor self-description)
- Evidence: "Tooltip prices: min buyout, … region value, region sold, daily sales, sell chance…"; "List Generator, Accounting, Scan, Prices, Vendoring…"; "Farming: Loot Appraiser, herb and ore nodes with prices on the map, auto-swapping tracking, the Farm HUD and Routes"
- Also supported by: Jedith on Mastercraft (C11 URL), "Loot Advisor to help you decide what to vendor, auction, or keep" and "Angler — a complete fishing toolkit with catch tracking and gold-per-hour estimates"; Pathalerix (14 Nov) uses "Tradeskillmaster / Blackthornes Farmer"; Merchant Class (5 Nov) promotes "PocketCFO" and "Gold Tracking Income and Expenses", with a chapter titled "Why no AH tools?" https://www.youtube.com/watch?v=7vzZcUS_-vw.
- Confidence: Medium (features are vendor-claimed; hand off to SQ2).

## Theme ranking (independent sources raising each; forum threads, videos and guides counted once each)

| # | Theme | Indep. sources | Explicit tool asks? | Served today? |
|---|---|---|---|---|
| 1 | Raid consumable cost: shopping list, make vs buy, weekly raid spend (post-9 Dec) | ~18 (C6, C7, C19) | Mostly game-change asks; "on a document", "shopping list" | No known Forever addon reported |
| 2 | Vendor vs AH, below-vendor and bait-listing protection | ~13 (C3–C5) | Yes | Largely Auctionator (warning, tooltips) |
| 3 | Real, AH-valued, outlier-aware GPH / "which farm is best now" | ~9 (C1, C2, r1 C20–21) | Yes (repeated "what addon tracks gold/loot") | Many trackers exist (r1/SQ2); quality disputed (r1 C20) |
| 4 | RMT and economy-hold-safe mail, trades and splits | ~10 (C8, r1 C7, C23) | Few (r1 C23 mail filter; "Disable Open all mail") | Partly (ForeverMail claims filters) |
| 5 | Price trends, staleness and sale timing | ~7 (C10, C3) | Some | TSM and Gold Capped (dedicated players) |
| 6 | Cooldown and alt profit tracking | ~6 (C11, C18) | Implicit | Mastercraft claims it |
| 7 | Vendor-value changes / stale static data | 4–5 (C9) | Implicit ("thought my addons were bugging out") | n/a (design constraint) |
| 8 | Gold goals (mount, dual spec, 2,500 g at 60) | ~4 (C14; US 2424791, 465 posts) | Implicit | Coinpurse / Forever Gold Goals exist |
| 9 | Writ and crate costing | ~3 (C12, r1 C25) | Yes | Some addons and sites |
| 10 | Group farming / consumable splits | ~3 (C13) | Weak | Policy-risky |
| 11 | Mail and AH sales accounting | ~3 (US 2444118 missing AH money with Open All; EU 640038/640597 delays) | Mostly bug reports | Gold Capped and others claim it |

**Farm vs crafting/AH:** By volume of player talk since 9 Dec, consumable *buying* (a cost and planning problem) now outweighs farming talk. Farming is still the most-watched way to *earn* gold (C21), and the most explicit addon questions concern farm tracking (C1). Crafting and AH tools are wanted mainly by dedicated players, who already have TSM, Gold Capped and Auctionator. **Casual vs dedicated:** casual players ask "is this worth selling", "can I afford to raid", and want time efficiency; dedicated players ask for sale rates, moving averages and snipers.

## Contradictions
- **GPH:** Creators claim 65–250 g/h; replicating viewers report 20–50 g/h (C2, C20). Likely causes are layer crowding, AH-valued versus realized sales, rare drops, class and gear, and stealth nerfs.
- **Flask price direction on 9 Dec:** Some report a spike to about 50 g (C19); others say "flasks are alredy plummiting". Timing, ruleset and faction likely explain it.
- **Are consumables required?** Many replies say they are optional ("Nobody's holding a shotgun"); the OPs say pug culture forces them. The thread votes split.
- **Is the anti-bait need unmet?** The EU and US OPs ask Blizzard for warnings; replies say Auctionator already warns (C4).
- **Vendor nerf documentation:** Players say it was undocumented, and I found nothing in the Dec hotfix posts. The Wowhead article body could not be read.

## Gaps and leads
- **Reddit after 13 Oct is still unreachable** by every route tried (direct, old.reddit JSON, Pullpush, redlib/safereddit, search tool). **X/Bluesky** were also blocked (Bluesky public API 403). Coverage is therefore skewed to the Blizzard forums and YouTube.
- **Wowhead and CurseForge comment sections** (on key items like Flask of Supreme Power, and on gold addons) did not render through fetch and are not covered. CurseForge comments on Gold Forever, Mastercraft and Auctionator Forever would be strong demand evidence.
- **Icy Veins and Destructoid** returned 403, and Overgear was not retried. No Forever-specific Wowhead gold guide was found.
- **MoneyLooter and KillsTracker** appear in top creators' UIs (C1, C2). Viewers can't find MoneyLooter on CurseForge. SQ2 should check what it is and whether it is on Forever.
- Reported **YouTube comment counts are capped** at about 80 per video (4 pages), so a frequency count of the asks is a lower bound.
- Boophie promised a "Part 2… one week after the raids open" (about 16 Dec) market report, which would give the first post-raid price data.

## Sources consulted but not used
- https://www.destructoid.com/fastest-ways-to-farm-gold-in-wow-forever/ — 403.
- https://www.wowhead.com/forever/news/vendor-price-nerfed-…-384132 — only the headline is retrievable (used as corroboration only).
- https://rankedboost.com/world-of-warcraft/forever/gold-farming/level-60/ (updated 24 Nov) — GPH figures are original-game vendor estimates (for example DM North tribute "≈7s 87c vendor"), not Forever data. It recommends no addons.
- EU "WoW Forever – Recommended Addons" (https://eu.forums.blizzard.com/en/wow/t/638001) — a pre-launch generic list.
- YouTube "AUCTION HOUSE GOLD FARM! 200G per hour" (Swellz, https://www.youtube.com/watch?v=HV62kzLjNa8) — no method in the description; clickbait.
- Studen Albatroz videos — sell a paid gold guide; no data in the descriptions.
- Pullpush API — ends 13 Oct 2026 (beta), already used in r1.
