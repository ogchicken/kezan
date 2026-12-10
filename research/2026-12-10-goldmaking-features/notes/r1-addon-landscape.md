# R1 — Feature landscape of established WoW gold-making addons (Retail + Classic), with adoption evidence

## Summary
CurseForge download counts (read 2026-12-10) give the clearest demand signal: Auctionator (227.8M) far outranks TSM (65.6M), though TSM's count is understated because many users install it through TSM's own app. Next come Titan Panel (53.7M), Baganator (48.7M), GatherMate2 (36.8M + 10.7M Classic), Postal (35.7M), Scrap (34.4M), Syndicator (34.3M), Auctioneer (33.5M, stale since 2024) and Altoholic (26.6M). Single-purpose gold tools are an order of magnitude smaller: CraftSim 10.4M (Retail only), BagSync 5.1M, Routes 4.4M, Oribos Exchange 3.4M, LootAppraiser 3.1M (abandoned) plus Reloaded 0.8M, WorthIt 1.3M, Accountant Classic 1.0M, Journalator 0.78M, MoneyLooter 0.33M and FarmLog 0.23M. In short, AH posting/shopping, price tooltips, gathering maps, mail, junk selling and cross-character inventory are mass-market. Farm/GPH trackers, ledgers and gold-per-hour comparison are niche, with 0.2–3M downloads each. Goldmaker sources (Wowhead Economy column by Samadan, 2019/2023/2024) say TSM's distinctive value is bulk posting through groups and operations, crafting lists, mailing and inventory management, and that TSM is "king" in Classic while Retail uses CraftSim + TSM. The most common complaint about TSM is its steep learning curve and errors, documented 2019–2026 (Medium confidence: forum and creator sources). Farm-tracker and ledger addons almost all consume TSM, Auctionator or Oribos prices rather than scanning the AH themselves. That is the same design Kezan uses. Unresolved: no usage survey shows which TSM modules people actually use. Reddit (r/woweconomy wiki and threads) could not be fetched. Wago counts were not collected.

## Taxonomy table (feature → addons → adoption evidence)
| Feature | Main addons (flavors) | Adoption evidence |
|---|---|---|
| AH posting / undercut / cancel-repost | Auctionator (all incl. Forever), TSM Auctioning (all incl. Forever), Auctioneer Appraiser (stale), aux (Classic/TBC) | Auctionator 227.8M; TSM 65.6M; Auctioneer 33.5M; aux 1.6M (C1–C2, C23–C24) |
| Shopping lists / search | Auctionator, TSM Shopping, aux, Auctioneer SearchUI | same as above |
| Sniping | TSM Sniper, PointBlankSniper (Retail), Saddlebag AAA (web/standalone) | creator mentions only (C7, C26, C29) |
| Price data / tooltips | TSM AuctionDB via Desktop App, Auctionator full-scan, Oribos Exchange (Retail+Forever), Auctioneer, aux history; web: Undermine Exchange, Saddlebag | Oribos 3.4M; TUJ defunct (C22, C25) |
| Accounting / ledger | TSM Ledger (Accounting), Journalator, Accountant Classic, Auctioneer BeanCounter, Postal Rake (mail gold summary) | Journalator 0.78M; Accountant Classic 1.0M (C9, C18) |
| Mail collection / send | Postal, TSM Mailing | Postal 35.7M (C10) |
| Crafting profit / queue | TSM Crafting, CraftSim (Retail), Auctionator crafting view, Lazy Gold Classic | CraftSim 10.4M; LGC 2.2K (C11, C32) |
| Gathering maps / routes | GatherMate2 (+Classic), Routes, FarmHUD; Gatherer (dead since 2017) | 36.8M + 10.7M; Routes 4.4M; Gatherer 16.6M historic (C12–C13) |
| Junk selling / auto-repair | Scrap, Vendor, Peddler, TSM Vendoring, LootAppraiser and MoneyLooter options | Scrap 34.4M; Vendor 0.58M; Peddler 0.27M (C21) |
| Vendor-buy (bulk / limited supply) | TSM Vendoring, BuyEmAll, Limited Supply (Retail map) | Limited Supply 143K (C33) |
| Farm/loot session tracker with GPH | LootAppraiser(+Reloaded), MoneyLooter, FarmLog, WorthIt MyFarms, Gold Maker's Paradise | 3.1M+0.8M; 0.33M; 0.23M; 1.3M; 614 (C14–C17, C32) |
| GPH comparison of farms | WorthIt (farm comparison, shareable farm library) | 1.3M (C17) |
| Alt / inventory / bank / gold across characters | Altoholic, Syndicator/Baganator, BagSync, TSM BankUI, Titan Panel Gold | 26.6M; 34.3M/48.7M; 5.1M; 53.7M (C19–C20) |
| Destroying (DE/mill/prospect) | TSM Destroying, Auctioneer Enchantrix, WorthIt conversions, aux disenchant value tooltip | creator recommendations (C7, C23) |
| Goals / budget trackers | none of note found | gap |

## Claims

### C1. Auctionator: 227,767,927 CurseForge downloads, last updated Dec 7 2026, supports Retail, Forever, MoP Classic, Titan Reforged Classic and Classic. Features: price tooltips with full scan, posting protection, crafting cost/profit view, shopping lists, undercut scan with one-click cancel.
- Source: Auctionator — CurseForge, accessed 2026-12-10 — https://www.curseforge.com/wow/addons/auctionator
- Tier: 1 (product page)   Data period: cumulative to Dec 2026
- Evidence: "Auction prices in item tooltips (with an AH full scan function to update the prices)"; "Undercut scan and one-click cancelling for your auctions"; "Crafting views show the cost of reagents and profits"
- Also supported by: none needed
- Confidence: High — the counts come straight from the product page

### C2. TradeSkillMaster: 65,618,322 CurseForge downloads, updated Dec 4 2026, supports Retail, Forever, MoP Classic, Classic and Classic TBC. Modules described: groups/operations, Ledger (sales and expenses), Crafting with queue and gathering, Tasklist, Destroying, Mailing, Vendoring, BankUI, sniping.
- Source: TradeSkillMaster — CurseForge, accessed 2026-12-10 — https://www.curseforge.com/wow/addons/tradeskill-master
- Tier: 1   Data period: cumulative to Dec 2026
- Evidence: "manage your sales & expense data and track your incoming gold with the Ledger tab"; "sniping that low-hanging auction house fruit!"
- Confidence: High

### C3. TSM's CurseForge count understates its use: TSM community voices tell users not to install it through CurseForge or WowUp.
- Source: "Don't use Tradeskillmaster" — Blizzard forums, reply by Faustus, 2 Oct 2023 — https://us.forums.blizzard.com/en/wow/t/dont-use-tradeskillmaster/1680769
- Tier: 3   Data period: 2023
- Evidence: "neither of which should be used with TSM as they overwrite and corrupt the addon."
- Confidence: Medium. The direction is clear, but the size of the undercount is unknown.

### C4. Goldmaking creator Samadan (Wowhead) called TSM "the one that does it all" with "a steep learning curve". His 2019 must-have list also included Auctioneer, Auctionator, The Undermine Journal addon, GatherMate2+Data, Routes, FarmHUD, LootAppraiser, WorthIt, BuyEmAll, Easy Disenchant and Postal.
- Source: "WoW Economy Weekly Wrap-up 102nd edition: Useful Addons for Goldmaking" — Wowhead (Samadan), 8 Dec 2019 — https://www.wowhead.com/news/wow-economy-weekly-wrap-up-102nd-edition-useful-addons-for-goldmaking-299126 (article body read from the page source; it is not in the rendered text)
- Tier: 2/3 (creator column on a major site)   Data period: late 2019 (BfA)
- Evidence: "Trade Skill Master - The one that does it all. Data is stored through the app, so no scans. Requires free signup and a separate app. Has a steep learning curve and can be daunting on first try. Once setup however, this addon completely streamlines the gold making process."
- Confidence: Medium. The source is credible but dated.

### C5. The same 2019 list describes LootAppraiser as valuing everything you loot against AH data, with a community of streamer "LootAppraiser challenges". It describes WorthIt as "checking prices of farms and flips before you commit".
- Source: as C4
- Evidence: "This lovely addon tracks everything you loot and matches it against AH database data to give you a potential value to decide what to sell... many streamers do LootAppraiser challenges you can join in on."
- Confidence: Medium. Dated, but it shows a social or competitive use for farm trackers.

### C6. Classic players describe TSM as very hard to set up and recommend aux, Auctionator or FarmLog instead.
- Source: "How the flip do I use TSM" — Blizzard Classic forum, Apr 2021 — https://us.forums.blizzard.com/en/wow/t/how-the-flip-do-i-use-tsm/941163
- Tier: 3   Data period: Apr 2021
- Evidence: "100% impossible to figure out how to do anything"; "It's just too painful."; "Aux = best AH addon."; "auctionator and farmlog"
- Also supported by: C4 (2019); timesaver.gg Sep 2026, which calls TSM "the professional's tool" with a steeper learning curve and Auctionator "the beginner's choice" (https://timesaver.gg/blog/wow-classic-era-auction-house-flipping-gold, tier 3)
- Confidence: Medium. This is anecdotal, but it repeats across 2019–2026.

### C7. A player who wanted to drop TSM because of its errors said the only thing keeping them was groups/operations. This points to TSM's bulk posting rules, not its data, as the feature that is hard to replace.
- Source: "Goblins who aren't using TSM, what are you using?" — Blizzard forums, 3 Sep 2023 — https://us.forums.blizzard.com/en/wow/t/goblins-who-arent-using-tsm-what-are-you-using/1663483
- Tier: 3   Data period: Sep 2023
- Evidence: "I would use only Journalator and Auctionator if there was a group/operation mechanism."
- Confidence: Low. This is one user, but the claim is specific.

### C8. In 2024 the Wowhead Economy column said Retail goldmaking now uses CraftSim and TSM together, while in Classic "TSM is very much king". It credits TSM with crafting lists, bulk posting, inventory management and mailing.
- Source: "Wowhead Economy Weekly Wrap-up #319" — Wowhead (Samadan), 17 Mar 2024 — https://www.wowhead.com/news/wowhead-economy-weekly-wrap-up-319-338090 (body read from page source)
- Tier: 2/3   Data period: Dragonflight / Wrath Classic, 2024
- Evidence: "TSM is great for creating crafting lists and posting large amounts of items on the Auction House. This still works great for transmog and non commodities as well as being essential for all forms of Classic AH play."; "Retail has a combination of CraftSim and TSM, in Classic TSM is very much king of the gold making empire."; "a lot more to TSM as well in terms of managing inventory and mailing between characters"
- Also supported by: the same article quotes a Reddit user who uses PBS and API snipers to find realms, then a targeted TSM scan, plus Saddlebag "best deals". It also recommends "TSM disenchant searches" as an easy start "especially all forms of Classic".
- Confidence: Medium

### C9. Retail commodity listings have been region-wide since patch 9.2.7 (Aug 2022), while non-commodities stay per realm. This is a structural reason Retail posting and undercutting of stackables differs from Classic.
- Source: Auction House — warcraft.wiki.gg — https://warcraft.wiki.gg/wiki/Auction_House
- Tier: 2 (wiki that quotes patch notes)   Data period: patch 9.2.7, 2022-08-16
- Evidence: "Auction Houses across all realms on a given region will now share commodity listings"; "Items that aren't commodities — like armor and weapons — will continue to be realm-specific."
- Confidence: High

### C10. Journalator (ledger) has 781,756 downloads, was updated Dec 7 2026 and supports Forever. It tracks AH mail, posting, sale rates, expired and cancelled auctions, vendor buys and sells, repairs, flight costs, quest rewards, looting, player mail gold and trades, and exports CSV.
- Source: Journalator — CurseForge — https://www.curseforge.com/wow/addons/journalator
- Tier: 1   Data period: cumulative to Dec 2026
- Evidence: "Auction mail, posting, sale rates, expired/cancelled items"; "Drops (gold, items and currency) from monsters and chests"
- Also supported by: GamersDecide DF list ranks Journalator #4, "Gives you data on what items are selling and at what prices" (tier 3, 2023)
- Confidence: High for the counts. Adoption of ledgers is modest, about 1/290th of Auctionator's downloads.

### C11. Postal has 35,739,261 downloads and was updated Oct 2 2026. Its listed flavors are Retail, MoP Classic, Classic and Classic TBC, with no Forever. Modules: OpenAll, Rake (gold-from-mail summary), BlackBook, QuickAttach and others.
- Source: Postal — CurseForge — https://www.curseforge.com/wow/addons/postal
- Tier: 1
- Evidence: "OpenAll: Allows you to open all mails of selected types at one go"; "Rake: Displays summary of money gained from opening mail."
- Confidence: High. Forever is absent from the flavor list as of 2026-12-10; the R2 researcher should verify.

### C12. CraftSim has 10,466,163 downloads, was updated Sep 28 2026 and is Retail only. It optimizes reagents, profession gear and concentration, runs a craft queue, auto-creates Auctionator shopping lists and keeps a craft log.
- Source: CraftSim — CurseForge — https://www.curseforge.com/wow/addons/craftsim
- Tier: 1
- Evidence: "Queue any Recipe into a Crafting Queue and craft everything in one place!"; it automatically creates an Auctionator shopping list for the craft queue
- Confidence: High. It depends on Retail's quality/concentration crafting system, so it doesn't transfer to Classic-style professions.

### C13. GatherMate2 has 36,791,710 downloads and supports Retail and Forever, updated Nov 14 2026. GatherMate2 Classic has 10,717,911 and supports MoP Classic, Classic and TBC. Routes has 4,446,415 and supports all flavors including Forever, with TSP route optimisation.
- Sources: https://www.curseforge.com/wow/addons/gathermate2 ; https://www.curseforge.com/wow/addons/gathermate2-classic ; https://www.curseforge.com/wow/addons/routes
- Tier: 1
- Evidence: "Display of all collected data on the World Map and the MiniMap"; "Optimize your route using the traveling salesmen problem (TSP)"
- Confidence: High. Gathering maps are mass-market and already exist on Forever.

### C14. Gatherer (16.6M downloads) was last updated Sep 20 2017. It is a dead competitor in the gathering-map category.
- Source: https://www.curseforge.com/wow/addons/gatherer — Tier 1 — Evidence: last file 7.3.1 dated Sep 20, 2017 (from file list)
- Confidence: High

### C15. LootAppraiser (3,109,656 downloads, Retail 10.2.7, last update May 9 2024) was abandoned by ProfitzTV. Its successor LootAppraiser Reloaded (809,037 downloads, updated Nov 13 2026) supports Forever and all Classic flavors. Features: loot value from a selected price source (Auctionator, Oribos Exchange or TSM), quality filter, total items, gold alert threshold, opt-in gray auto-sell and auto-repair. Neither page describes a GPH counter or session history beyond "clear session".
- Sources: https://www.curseforge.com/wow/addons/lootappraiser ; https://www.curseforge.com/wow/addons/lootappraiser-reloaded
- Tier: 1
- Evidence: "Tracks total gold in assets looted based upon a pricing source you selected above"; "Audible gold alert threshold for x amount of gold you specify"; "Auto-sell gray items (opt-in)"
- Confidence: High for the features listed. The absence of GPH is inferred from the description only.

### C16. MoneyLooter has 332,068 downloads, was updated Dec 2 2026 and supports Retail, Forever and all Classic flavors. It tracks raw gold and looted-item value from TSM, Auctionator, Auctioneer, OribosExchange or RECrystallize, with "reload protection", EMA-based GPH, per-quality minimum prices, and Scrap/AllTheThings integration with a vendor-sell button.
- Source: https://www.curseforge.com/wow/addons/moneylooter — Tier 1
- Evidence: "A lightweight and fast World of Warcraft addon designed to track your gold farms."; "with reload protection so you don't need to worry about disconnections."
- Confidence: High. It is a direct functional competitor to Kezan's current tracker.

### C17. FarmLog has 230,202 downloads and supports Retail, Classic and TBC, updated Oct 26 2026. It offers session GPH, named saved sessions, the option to ignore items in GPH calculations, and Classic-specific Black Lotus pick logging with respawn timers.
- Source: https://www.curseforge.com/wow/addons/farmlog — Tier 1
- Evidence (paraphrased by the fetch tool, not verbatim): GPH for the active session; "save and switch between named farm sessions"; ignore specific items for GPH; logs Black Lotus pick time, zone and coordinates
- Confidence: Medium. The feature list is paraphrased and the verifier should re-read it.

### C18. WorthIt has 1,328,565 downloads, was updated Nov 24 2026 and supports Forever. It compares farming opportunities (gathering, cloth, raw gold, transmog), conversions (DE, prospect, mill, inks) and has MyFarms, which records loot and duration, estimates GPH, saves a library of farms and exports/imports farms shared by the community. Pricing comes from TSM (including Desktop App data), Auctionator or Oribos.
- Source: https://www.curseforge.com/wow/addons/worthit — Tier 1
- Evidence: "Calculate your session's estimated Gold Per Hour."; "Export farms to share with other players." "Import farms shared by the community."
- Confidence: High. This is the existing tool for "compare farms by GPH" and it is already on Forever.

### C19. Accountant Classic has 1,008,016 downloads, was updated Dec 2 2026 and supports Retail, Forever, Era, TBC and MoP. It provides session and period income/expense per character, an all-characters view, zone/sub-zone breakdown per category, a currency tracker and LDB/Titan display.
- Source: https://www.curseforge.com/wow/addons/accountant-classic — Tier 1
- Evidence: "Click a category row to open the zone breakdown and see in which zones and sub-zones you earned or spent that money."
- Confidence: High

### C20. Cross-character inventory and gold tracking is mass-market: Altoholic 26,623,364 (updated Oct 14 2026), Syndicator 34,349,406 (Dec 8 2026; tracks bags, bank, mail, auctions, warband, guild, "all your gold and currencies"), Baganator 48,712,384 and BagSync 5,105,301 (has "/bgs gold" per-character gold). All list Forever. Titan Panel (53,660,845 downloads, Forever) ships a TitanGold plugin.
- Sources: https://www.curseforge.com/wow/addons/altoholic ; https://www.curseforge.com/wow/addons/syndicator ; https://www.curseforge.com/wow/addons/baganator ; https://www.curseforge.com/wow/addons/bagsync ; https://www.curseforge.com/wow/addons/titan-panel
- Tier: 1
- Evidence: Syndicator: "also warbands, guilds and all your gold and currencies"; BagSync: "Displays a tooltip with the amount of gold on each character."
- Confidence: High. Kezan should integrate with these, not rebuild them.

### C21. Junk-selling addons: Scrap has 34,418,830 downloads (Forever; smart junk filters, auto-repair, LDB). Vendor has 576,338 (Forever; rule-based sell/keep, TSM extension). Peddler has 268,815 (Forever; manual flag and auto-sell).
- Sources: https://www.curseforge.com/wow/addons/scrap ; https://www.curseforge.com/wow/addons/vendor ; https://www.curseforge.com/wow/addons/peddler — Tier 1
- Evidence: Scrap "sells all your junk when you visit a merchant, but not just grays."
- Confidence: High. Auto-selling vendor trash is well served, which weakens the case for it on Kezan's "later" list.

### C22. Oribos Exchange has 3,382,392 downloads, was updated Dec 9 2026 and is Retail + Forever only. It shows tooltip prices as the 4-day median of the lowest price, by realm and region.
- Source: https://www.curseforge.com/wow/addons/oribos-exchange — Tier 1
- Evidence: "Commodity (stackable) items show the median lowest price of that item over the past 4 days in your region"
- Confidence: High. Whether it has Forever data is for R2/R4 to check.

### C23. Auctioneer has 33,538,599 downloads, but it was last updated Sep 29 2024 and covers Retail, Classic and TBC with no Forever. It bundles Appraiser posting, SearchUI deal-finder, BeanCounter (bids, posts and mail profit tracking) and Enchantrix (DE, mill and prospect values). In 2019 it was called beginner-friendly but slow to scan.
- Sources: https://www.curseforge.com/wow/addons/auctioneer (Tier 1); Wowhead 2019 (C4): "very beginner friendly, but has the disadvantage of scans of the AH take a long time to complete."
- Confidence: High

### C24. aux (Classic auction replacement) has 1,603,907 downloads, was updated Jan 19 2026 and covers Classic and TBC. Features: multi-page search with saved and favorite searches, sorting by % of historical value, real-time mode, post tab with undercut, and history-based tooltips with vendor and disenchant values. A separate "auxForever" fork exists.
- Source: https://www.curseforge.com/wow/addons/aux — Tier 1
- Evidence (fetch summary): "sorts results by historical value percentage and unit price"; "Collects historical price data from scans and shows it in tooltips along with vendor and disenchant values."
- Also supported by: a search snippet for https://www.curseforge.com/wow/addons/auxforever says "Full scans are allowed once every 15 minutes". Not opened; left for R2/R4.
- Confidence: Medium. The fetch paraphrased the description.

### C25. The Undermine Journal is permanently closed. It points users to Undermine Exchange for prices.
- Source: https://theunderminejournal.com/ — Tier 1
- Evidence: "The Undermine Journal is permanently closed."
- Confidence: High. The closure date was not stated.

### C26. Saddlebag Exchange is a web tool suite, not an in-game feature set. It offers best deals, the Azeroth Auction Assassin sniper, cross-realm import/export searches, marketshare, shortage finders, price alerts and a region-wide undercut checker backed by a CurseForge "Undercut Alerts" addon. It claims no Classic support.
- Source: https://saddlebagexchange.com/wow — Tier 1 (product page)
- Evidence: "Region Wide Undercut Checker"; "Undercut Alerts Curseforge Addon: The addon for our Undercut Checks and Alerts!"
- Confidence: High

### C27. Classic-flavor price data has been fragile. Blizzard acknowledged in March 2025 that "Classic and Classic Era Auction House data missing or not properly publishing", and users said the non-Retail AH API had been broken since October 2024. In SoD, TSM said region data such as sale rate and sold per day was not available.
- Sources: "Current Open API Issues" — Blizzard API forum, Korakk 19 Mar 2025 + replies to 29 Jun 2025 — https://us.forums.blizzard.com/en/blizzard/t/current-open-api-issues/54410 ; TSM statement quoted in Wowhead #305 (3 Dec 2023) — https://www.wowhead.com/news/tradeskillmaster-and-season-of-discovery-wowhead-economy-weekly-wrap-up-305-336539
- Tier: 1 (Blizzard staff post) / 2 (quoted TSM statement)
- Evidence: "Auction House API has been broken on non-retail since October."; "Similar to Hardcore, region data such as sale rate and sold per day is not available for Season of Discovery"
- Confidence: Medium. Status after June 2025 is unknown, which matters for whether TSM data exists on Forever (R4).

### C28. In Classic, players lean on in-game scanning addons (Auctionator, aux, Auctioneer) and TSM, and newer Classic tools are built on Auctionator data. Lazy Gold Classic (2,241 downloads; Classic and TBC) requires Auctionator and covers essence and element flips, crafting profit, gathering prices, SoD Waylaid Supplies and War Effort, and reputation turn-ins. Gold Maker's Paradise (614 downloads; TBC Anniversary) offers GPH that deducts consumable and repair costs, per-mob drop statistics, session history, a DE allocator and a beta sales velocity tracker.
- Sources: https://www.curseforge.com/wow/addons/lazy-gold-classic ; https://www.curseforge.com/wow/addons/gold-makers-paradise — Tier 1
- Evidence: LGC "Essence Flip: Compare Lesser and Greater Essence prices to find profitable conversions."; GMP records consumable and repair costs, which "can optionally be deducted from session totals" (fetch paraphrase)
- Confidence: High for the features; adoption of both is negligible.

### C29. Third-party "top addons" lists for Retail Dragonflight dropped TSM in favour of Auctionator, Journalator, PointBlankSniper and CraftSim.
- Source: "Top 10 WoW Dragonflight Best Gold Making Addons" — GamersDecide (Paul Meister), updated 9 Mar 2023 — https://gamersdecide.com/articles/wow-dragonflight-best-gold-making-addons
- Tier: 3 (listicle)
- Evidence: "Auctionator has, for the time being, replaced TSM as the go-to auction house all-purpose addon."
- Confidence: Low. It is a listicle, but it is consistent with C1 and C8.

### C30. Several farm, crafting and ledger addons read prices from TSM, Auctionator, Oribos or Auctioneer instead of scanning. This makes "price source" a shared layer that tools plug into.
- Sources: LootAppraiser Reloaded (C15), MoneyLooter (C16), WorthIt (C18), CraftSim ("using prices from TSM or Auctionator", C12), Gold Maker's Paradise (C28) — Tier 1
- Confidence: High. This supports Kezan's design principle of not scanning the AH itself.

### C31. TSM monetizes analytics, not the addon. Per 2024 TSM material, the free tier includes the Desktop App and price data. Gold ($3/mo annual) adds basic Ledger analysis of recent sales and purchases and email alerts. Platinum ($7.50/mo) adds extensive Ledger analysis, Discord alerts and region sale charts.
- Source: TSM blog/help-center pages surfaced by search (blog.tradeskillmaster.com, support.tradeskillmaster.com/what-are-the-benefits-of-tsm-premium). **Origin not directly read**: tradeskillmaster.com states it "does not allow AI agents, scripts or other automated tools to access this website", so I did not fetch its pages.
- Tier: 1 if the verifier can read it manually; currently search snippet only
- Evidence (snippet): "TSM Gold will start at just $3.00 US per month, while TSM Platinum ... will start at just $7.50 US per month, each while billed annually."
- Confidence: Low. Snippet only, and it dates from 2024.

### C32. Limited Supply (143,382 downloads, Retail only) maps recipe vendors and their items. No Classic-flavor equivalent was found for limited-supply or vendor-flip tracking.
- Source: https://www.curseforge.com/wow/addons/limitedsupply — Tier 1
- Confidence: Medium. Absence of a Classic equivalent is only weakly established.

## Contradictions
- **TSM vs Auctionator as the "default" tool.** Auctionator's downloads are 3.5x TSM's, and DF listicles say Auctionator replaced TSM (C1, C29). Wowhead's 2024 column says TSM is "king" in Classic and still paired with CraftSim in Retail (C8). These are probably both true: Auctionator wins casual and mass use, while TSM wins among serious and Classic goldmakers. CurseForge also undercounts TSM (C3).
- **TSM data on Classic.** Some tier-3 guides say Classic Era has "no TSM API" (search snippet, gamingcy.com, not used). TSM supports Era, SoD and Hardcore with realm data but limited region data (C27), and Blizzard's non-Retail AH API was broken Oct 2024 to at least Jun 2025. The guides are probably reflecting outages or the missing region stats.

## Gaps and leads
- **No quantitative usage data per TSM module** (Accounting vs Auctioning vs Crafting). Reddit (r/woweconomy wiki, "what addons do you use" threads, weekly TSM threads) was unfetchable, since the reddit domain is blocked. A manual check could give "most used / rarely used" evidence.
- **TSM's own docs and premium pages** were not read, because of their AI-access policy (C31).
- **Wago download counts** were not collected, so CurseForge counts alone understate addons that are distributed mainly on Wago or GitHub (and TSM via its app).
- **Icy Veins Classic goldmaking guide** returned 403, and the Wowhead pages needed source scraping.
- **CurseForge comment threads** (LootAppraiser Reloaded, MoneyLooter) need a login and couldn't be read, so feature requests from farm-tracker users are thin. LootAppraiser Reloaded GitHub has only 2 open issues (frame strata, window resize).
- **No "goals/budget tracker" addon** with meaningful adoption was found. This could be an open niche or a lack of demand; unverified.
- **Leads for R2:** Postal's CF flavors don't include Forever (C11), Auctioneer has no Forever version (C23), CraftSim is Retail-only, and an auxForever fork exists (C24). Mail collection on Forever may be under-served; verify.

## Sources consulted but not used
- https://wow-power-leveling.pages.dev/articles/best-gold-farming-addons-2026.html — SEO content farm, unsourced GPH figures
- https://dev.to/denis_gorevoy_e34489417d8/how-tsm-and-wow-gold-changed-the-economy-of-modern-world-of-warcraft-3alb — promotional, links to a gold seller
- https://gamingcy.com/blog/wow-classic-gold-addons — tier-3, claims "no TSM API" on Era without a source
- https://www.warcrafttavern.com/wow-classic/guides/gold-and-trading-guide/ — no addon recommendations, pre-launch Classic
- https://westernweekender.com.au/?p=128562 — generic guide (search snippet only)
- https://www.curseforge.com/wow/addons/broker_gold — 404
- https://www.patreon.com/posts/98109347 — 403 (paid TSM Classic profiles; would show people paying for TSM setups)
