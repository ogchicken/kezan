# Verification B: r1-forever-api.md, r1-forever-economy.md, r2-price-data.md, r2-demand-signals.md

## Summary
Checked 22 claims: 19 Confirmed, 2 Corrected, 0 Outdated, 1 Contested, 0 Unsupported, 0 Refuted, 0 Unverified. (Each entry that pairs related claims, such as C8 and C9, counts once.)
The feasibility picture stands. Blizzard's Forever docs at build 71346 flag only seven AH calls as hardware-event calls. A full scan every 15 minutes, mail takes without a key press, purchase events that never fire, and `CraftRecipe` blocked from `OnUpdate` are all quoted exactly in the cited notes. The "seen in game" parts rest on one developer's notes (FA), so treat them as Medium, not High. TSM data exists for **all** rulesets: the RP 404s in r1-forever-api C32 came from guessed slugs, and `roleplay-*` and `roleplay-pvp-*` return 200. The "farming dominates" ranking is a count of how often each method is mentioned. AH value is concentrated in cooldown crafts and flasks, and since 9 Dec, raid-consumable talk dominates, so the farmer-first conclusion should be stated with that caveat.

## Results

### r1-forever-api.md#C15: Confirmed
Claim: AH `HasRestrictions` functions are exactly PostItem, PostCommodity, ConfirmPostItem, ConfirmPostCommodity, CancelAuction, PlaceBid and StartCommoditiesPurchase. ReplicateItems, searches, QueryOwnedAuctions and ConfirmCommoditiesPurchase are not flagged.
Checked: raw `AuctionHouseDocumentation.lua` @733304d (commit message "1.60.1 (71346)", 2026-12-09). Exactly 7 `HasRestrictions = true` entries, on those seven names. `ReplicateItems`, `QueryOwnedAuctions`, `SendSearchQuery` and `ConfirmCommoditiesPurchase` have none (the last carries only `SecretArguments = "AllowedWhenUntainted"`).
Independent support: warcraft.wiki.gg PostCommodity page (Retail): needs a hardware event. FA L388 (in game: Start/PlaceBid/Cancel accepted from a click).
Confidence after check: High

### r1-forever-api.md#C19: Confirmed
Claim: Single-item searches are documented as limited to 100 calls/min, with no hardware flag.
Checked: same file, L1034: "Search queries are restricted to 100 calls per minute. These should not be used to query the entire auction house. See ReplicateItems"
Confidence after check: High (documented; the live rate was not measured)

### r1-forever-api.md#C17: Confirmed
Claim: `ReplicateItems` works on live Forever about once per 15 min. One scan held 313,085 auctions. Some requests get no `REPLICATE_ITEM_LIST_UPDATE`.
Checked: FA notes @8b47a67 L458: "Seen in game by ForeverMarket: the server allows it once per 15 minutes". L459: "several times in a row no `REPLICATE_ITEM_LIST_UPDATE` came within 60 s … Two scans 15 minutes apart both got their lists on 2026-11-22". L464: "46 of 313,085 auctions carried a seller, all of them his".
Independent support: warcraft.wiki.gg ReplicateItems: "There's a 15 min account-wide throttle between each successful C_AuctionHouse.ReplicateItems() call" (Retail). Installed Auctionator 359 `FullScan/Mixins/Frame.lua` L46: `time() - self.state.TimeOfLastReplicateScan > 60 * 15`. That is a client-side gate, not a measurement.
Confidence after check: Medium-High (the in-game measurements come from a single developer)

### r1-forever-api.md#C8 and #C9: Confirmed
Claim: Mail money and item takes work from addon `OnUpdate` without a hardware event, out of combat (≥0.3 s apart, no pending command). In combat is unverified. Blizzard's own Open All runs from OnUpdate with a 0.15 s delay.
Checked: FA L257: "Verified in game (FRV-178, ForeverEnhancedMailbox 1.0.1, 2026-11-25): out of combat AddOn code may call both from its own `OnUpdate` … So whether the takes are allowed in combat is not yet verified in game". WUS `MailFrame.lua`: L1517 `local OPEN_ALL_MAIL_MIN_DELAY = 0.15;`, L1519 `OpenAllMailMixin = {};`, L1532 `C_Mail.SetOpeningAll(true);`. BIR lists `GetInboxInvoiceInfo` and `TakeInboxMoney`.
Independent support: FA cites Parcel 1.8.1 (a separate addon) doing the same. Blizzard's own code does takes without a press.
Confidence after check: High (out of combat)

### r1-forever-api.md#C10: Confirmed
Claim: `COMMODITY_PURCHASED` and `ITEM_PURCHASED` never fired in 30 purchases. Other AH events do fire.
Checked: FA L446: "Blizzard's Lua on the branch never registers them, and seen in game they do not fire (FRV-54 … on 2026-11-20, 29 commodity purchases and one item purchase, none of either)". WUS docs declare both events (L1388, L1445) and `COMMODITY_PURCHASE_SUCCEEDED` (L1382).
Independent support: none found (single observer)
Confidence after check: Medium

### r1-forever-api.md#C21: Confirmed
Claim: Forever professions use `C_TradeSkillUI` (147 entries in BIR). Classic `GetNumTradeSkills`/`GetTradeSkillInfo`/`GetCraftInfo` are absent.
Checked: BIR GlobalAPI.lua @bac2728: 147 `"C_TradeSkillUI.*"` entries, including `CraftRecipe` (L4322) and `GetRecipeSchematic` (L4388). Grep for the three Classic globals returns nothing.
Confidence after check: High

### r1-forever-api.md#C24: Confirmed
Claim: `C_TradeSkillUI.CraftRecipe` from `OnUpdate` is blocked (`ADDON_ACTION_BLOCKED`, 6 Dec). From a press, 12 of 12 calls started a batch.
Checked: FA L290: "`C_TradeSkillUI.CraftRecipe` from the AddOn's `OnUpdate` … is **blocked**: `ADDON_ACTION_BLOCKED` fires inside the call … Seen twice (2026-12-06 20:35 and 20:38". L291: "From a press … every one of 12 calls started its batch".
Independent support: none found (single developer's trace). The docs do not flag CraftRecipe, as the note says.
Confidence after check: Medium

### r1-forever-api.md#C30: Confirmed
Claim: At 71346, `CHAT_MSG_SYSTEM` has `SecretInChatMessagingLockdown = true`. `CHAT_MSG_LOOT` and `CHAT_MSG_MONEY` have no secret predicate.
Checked: `ChatInfoDocumentation.lua` @733304d: L2454–2455 `LiteralName = "CHAT_MSG_SYSTEM", SecretInChatMessagingLockdown = true`. L1816 (LOOT) and L1843 (MONEY) go straight to `SynchronousEvent = true`.
Confidence after check: High for the documentation; in-game behaviour is not tested

### r1-forever-api.md#C3 and #C4: Confirmed
Claim: Merchant sell-junk, repair and buy APIs carry no restriction flag. Shipped Forever addons auto-sell and repair without a click, and the server throttles sell bursts.
Checked: `MerchantFrameDocumentation.lua` @733304d: `SellAllJunkItems` (L86) and `GetNumJunkItems` have no restriction field. BIR: `BuyMerchantItem` (L76), `RepairAllItems` (L6357). Installed Polestar `QoL/Vendor.lua` L4: "server throttles bursts)". Installed EllesmereUIQoL L1121: "SellAllJunkItems() is fire-and-forget: the server drops sell…" and L1207 `C_MerchantFrame.SellAllJunkItems()`.
Independent support: two separate shipped addons plus the docs
Confidence after check: High (auto-sell is feasible at a merchant, out of combat)

### r1-forever-api.md#C32: Corrected
Claim: TSM realm files exist for normal/pvp × alliance/horde. RP, RP-PvP and Hardcore return 404.
Finding: The RP slugs were wrong. Probed 2026-12-10: `forever/us/realm/roleplay-alliance/items.csv` 200 and `roleplay-pvp-horde` 200. `rp-alliance`, `rppvp-alliance`, `hardcore-alliance`, `normal-neutral` and `normal-blackwater` return 404. So TSM has files for all four live rulesets × 2 factions. No Hardcore or Blackwater file was found. This agrees with r2-price-data C5.
Confidence after check: High

### r2-price-data.md#C1: Confirmed
Claim: `TSM_API.GetCustomPriceValue` returned a Forever value in game (Marginator, `DBMinBuyout` = 28c for Linen Cloth, 2 Dec).
Checked: GitHub API, slinkardbrandon/Marginator issue #8 comments (2026-12-02, author = repo owner): "Confirmed in-game on 2026-12-02 with Linen Cloth (`2589`). `DBMinBuyout` read 28c before and after a TSM Shopping search, which listed 22c as the cheapest."
Independent support: TSM public CSV US region Linen Cloth `marketValue 28` (updated 2026-12-09), consistent. Several shipped addons call the API (r2 C7, not re-checked).
Confidence after check: Medium (one in-game report; only `DBMinBuyout` is confirmed in game)

### r2-price-data.md#C4: Confirmed
Claim: On Forever, a TSM "realm" = ruleset + player faction (e.g. `Normal-Alliance`). "Region" = `Forever-US`, all rulesets and both factions, with Hardcore apart.
Checked: aux-forever `docs/tsm-research-4.15.md` L401: "`GetRealmName()` and derives its realm label from `C_GameRules.IsGameRuleActive(...)`". L543: "TSM writes region keys `"Forever-US"` / `"Forever-HC-US"` and realm keys `"Normal-Alliance"`". SimpleMarketValue `Modules/TSM.lua` L11: "every ruleset and both factions, hardcore [apart]". L38: `realmKey() return rulesetName() .. "-" .. UnitFactionGroup("player")`.
Independent support: TSM's public CSV paths are per ruleset-faction (above).
Confidence after check: High

### r2-price-data.md#C5 and #C26: Confirmed
Claim: TSM CSVs exist for all live rulesets × factions. The region file has 7,904 US items, of which 194 have avgSalePrice 0.
Checked: probes above. `us/region/items.csv`: 7,905 lines (7,904 rows), 194 rows with avgSalePrice 0, header `itemId,name,marketValue,historical,avgSalePrice,saleRate,soldPerDay,updatedAt`, updatedAt 2026-12-09T08:21:47Z.
Confidence after check: High

### r2-price-data.md#C11 and #C12: Confirmed
Claim: Auctionator data comes only from the player's own AH activity. Replicate scan is off by default and gated at 15 min, and autoscan is off. In 359 the DB key is ruleset + player faction, with no Blackwater handling.
Checked: installed Auctionator (TOC `## Version: 359`, Interface includes 16001). `Source/Config/Main.lua` L89 `[REPLICATE_SCAN] = false`. `Source_ModernAH/Config/Main.lua` L32–33 `AUTOSCAN = false`, `AUTOSCAN_INTERVAL = 15`. `Variables/Main.lua`: `GetFaction()` returns `" " .. UnitFactionGroup("player")` `if Auctionator.Constants.IsForever`. Comment: "AHs are grouped by ruleset".
Confidence after check: High

### r2-price-data.md#C15, #C16 and #C17: Confirmed
Claim: GoldwrightAPI, AHledgerAPI and AuxForeverAPI exist as stable public Lua price APIs.
Checked: `goldwright-addon/Goldwright/API.lua`: "The global `GoldwrightAPI` is the public part of Goldwright and keeps…" and `GoldwrightAPI.GetPrice(itemLinkOrID, "min")`, with kinds normal, min and disenchant. `ahledger-sync/addon/AHledger/API.lua`: "AHledgerAPI: AHledger's prices for other addons … refreshed every 30 minutes by AHledger sync" and "free to use, and show the credit". `aux-forever/docs/api.md`: "`AuxForeverAPI`. Everything else in aux is private and may change at any time; this table will not." `GetLatestPrice` also confirmed.
Confidence after check: High that they exist. Install base is not re-checked (CurseForge 403 per r2).

### r1-forever-economy.md#C6: Confirmed
Claim: Forever has no WoW Token, and Blizzard said there are "no plans".
Checked: Warcraft Tavern (Val Hull, 14 Sep 2026): "there won't be WoW Tokens or Character Boosts in WoW Forever on launch" and "there currently are no plans to implement these things".
Independent support: TwistedVoxel (17 Nov): "Forever has no WoW Token, so gold has to be earned in the game." A search result (gamertagmythras, 6 Dec) reports that Blizzard's support article lists Forever as having no Tokens. That article itself was not opened.
Confidence after check: High

### r1-forever-economy.md#C2 (+ r2-price-data.md#C21–C24): Confirmed
Claim: There is one AH per region × ruleset × faction, plus a neutral Blackwater AH (Gadgetzan, Booty Bay, Everlook) shared by both factions. It takes a 15% cut (faction AH: 5%) and a 5× deposit.
Checked: ConquestCapped (updated 16 Nov): "There is one house for each region, ruleset and faction"; "The Forever client lists it as the Blackwater Auction House"; "The neutral house keeps 15% of the sale instead of 5%, and its deposit rate is five times higher". Its changelog shows the 15 Nov cross-faction claim reverted on 16 Nov after an in-game test. TwistedVoxel (Ali Farooqi, 17 Nov): "There is one house per region, ruleset and faction"; neutral houses "keep a 15% cut and charge five times the deposit". TwistedVoxel does not use the name "Blackwater".
Independent support: Blizzard API forum post vman-2993 (6 Nov): "five each of "Alliance Auction House", "Horde Auction House" and "Blackwater Auction House"" and "Some houses are empty: 112, 115 and 118". Umbral `/houses` API maps PvP 110/113/116 and Normal 111/114/117 (`"confirmed":false`). outof.games independently lists US Normal Alliance #111, Horde #114, Blackwater #117 (366,448 / 375,553 / 60,593 listings).
Confidence after check: High on structure (API house names plus two mappings). Medium on the 15% cut and 5× deposit (tier 3 only, and the two articles came out a day apart and may share an origin; no Blizzard statement).

### r1-forever-economy.md#C12: Corrected
Claim: On 10 Dec (**US Normal Alliance**), the largest AH markets by value were Flask of Supreme Power, Flask of the Titans, Mooncloth, Arcanite, Refined Deeprock Salt, Cured Rugged Hide, Black Lotus and Nexus Crystal.
Finding: outof.games "Biggest markets" measures **market price × units listed, across all US Normal houses combined** (Alliance + Horde + Blackwater). It is not one faction, and it is not sales. Current ranking: 1 Flask of Supreme Power 35,995g (36g50), 2 Refined Deeprock Salt 34,571g, 3 Arcanite Bar 28,082g, 4 Mooncloth 27,287g, 5 Flask of the Titans 24,520g, 6 Cured Rugged Hide, 7 Nexus Crystal, 8 Black Lotus, 9 Flask of Distilled Wisdom, 10 Malleable Essence of Nature (100g). The direction holds (cooldown crafts and flasks lead), and it matches Boophie's sales-based claim (r2-demand C17).
Confidence after check: Medium on the ranking direction; Low on any figure (hourly snapshot)

### r1-forever-economy.md "Ranking of methods" (farming dominates): Contested
Claim: The most-cited level-60 income is dungeon and open-world farming (40–110 g/h), so the evidence leans to a farmer-first tool.
Finding: Re-read US forum 2437629 (3 Dec): "making 110 gold per hour", "50-60g per hour", "80 gold per hour", all self-reported. The ranking counts how often methods are mentioned, not how much gold each produces. On the other side: AH value concentrates in cooldown crafts and flasks (outof.games, above; Boophie: "The four biggest items by gold sold a day are all cooldown crafts"). r2-demand-signals itself finds that since 9 Dec, consumable *buying* talk outweighs farming talk. Viewers' replicated GPH is 20–40 g/h (confirmed below), well under creator claims. Read: farming is the most common way casual players earn gold and the strongest explicit addon ask. It is not shown to be where most gold is made.
Confidence after check: Medium that farming is the most-discussed earning method; Low that it "dominates" gold generation

### r2-demand-signals.md#C9: Confirmed
Claim: An undocumented 7 Dec hotfix cut the vendor price of endgame-dungeon reagents by about 80% (Golem Heart 2g50 → 50s; Frilled Lich Finger 50g → 10g per 20).
Checked: US forum 2442668 (created 2026-12-07 23:31Z): "the green crafting reagents from endgame dungeon bosses were nerfed from vendoring for 2 gold 50 silver to only 50 silver". 2443035 (8 Dec, 290 posts) links Wowhead and cites Golem Hearts at 2g 50s. 2442599: "Frilled Lich Finger vendor price slashed from 50g for a stack of 20 to 10g". Both are 80%. Wowhead article title confirmed; its body was not retrievable.
Undocumented: Kaivax's hotfix posts 17–22 in thread 2403040 (1–9 Dec) were scanned. Their only "vendor" mentions concern a pattern's visibility and the Moonsilver Blade. No reagent sell-price change appears.
Confidence after check: Medium-High

### r2-demand-signals.md#C7 and #C19: Confirmed
Claim: Raid-night consumable spend on 9–10 Dec was about 100–500 g per player, and flasks went from 15–20 g to about 50 g on 9 Dec.
Checked: US 2445491 (10 Dec, 64 posts): "I went through 500 gold worth of consumables in a single night." US 2445294 (10 Dec): "watching flask prices skyrocket from 15-20g to 50g tonight". US 2444802 ("Consumables are BLOATED", 9 Dec): "managing and tracking your buffs will be tedious!"
Independent support: several separate threads per the note (not all re-read). outof.games shows Flask of Supreme Power at 36g50 and Flask of the Titans at 41g20 (US Normal, 10 Dec), between the reported pre- and post-raid prices.
Confidence after check: Medium on direction; Low on figures (self-reported, first night)

### r2-demand-signals.md#C1 and #C2 (+ r1-forever-economy.md#C20): Confirmed
Claim: Farm-video viewers ask which addon tracks loot and GPH with AH values, and dispute creators' GPH with their own tracking (~20–40 g/h). A forum user says Gold Forever's GPH uses only vendor price.
Checked: YouTube comments pulled via the innertube endpoint. Spottman ABQKm9HmS3s (published 2026-12-04; description: "around 100 gold per hour with enchanting, and 65 to 75 gold per hour without"): "I've done 25 runs (5 hours) and tracked them all with money looter and a google spreadsheet. It's 40g an hour for a non enchanter." Frostadamus BjzXZkJ8RlU (2026-12-02): "what UI do you use? … mainly the loot and gold per hour stuff", "whats that moneylooter addon? cant find it on curse", "I barely made 20g/h", "30-40g/hour max". US forum 2442590 (7 Dec), post 1: "real gold per hour with the items VALUE IN AH". Post 2: "Try forevergold". Post 3: "it dosent add the price of the consumables im looting from the AH but just the vendor price."
Confidence after check: Medium (several independent commenters, each tier 3)

## Other issues noticed
- **Single-source concentration.** Almost every in-game API behaviour claim (mail takes, purchase events, CraftRecipe block, scan cadence, owned-auction contents) traces to one repo, matejkadlec/forever-addons. The quotes match exactly, and the notes are detailed and dated. Still, a feature verdict that rests only on FA should stay at Medium. Exceptions with independent backing: scan cadence (wiki, Auctionator gate) and auto-sell (Polestar, EllesmereUIQoL, docs).
- **Stale gap in r1-forever-economy.** Its Gaps section says TSM region data for Forever is "unresolved (404)". That is superseded: the `forever/us/region/items.csv` and per-ruleset files return 200 (r1-api C31, r2-price C5, this check).
- **Shared origin in the price data.** outof.games, Umbral, Timesaver and Naowh all derive from Blizzard's Game Data API, so they agree on listing counts by construction (366,448 vs 366,449). They count as one source for listing data. Their ruleset labels are independent inferences.
- **Blackwater naming.** TwistedVoxel calls them "neutral houses", and ConquestCapped and Blizzard's API say "Blackwater". These are the same houses (Gadgetzan, Booty Bay, Everlook). The note's wording is fine.
- **Kezan detection.** r2-price C14 is correct about Kezan's own code: `AuctionatorPrices.lua` L11 requires `C_AddOns.IsAddOnLoaded("Auctionator")`, so it would not pick up Naowh's stand-in API.
