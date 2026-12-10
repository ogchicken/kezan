# Sub-question 4: technical and policy feasibility of candidate Kezan features on WoW Forever (1.60.1)

## Summary
Forever runs Mainline's UI with "Camelot" overrides, so every candidate feature maps onto the modern Retail API: `C_AuctionHouse` with commodities and the Mainline AH frame, `C_TradeSkillUI` with the Mainline Professions frame (no Classic `GetTradeSkill*`), the Mainline mail and merchant frames, and `TooltipDataProcessor`. Blizzard's generated docs for the newest Forever build (1.60.1.71346, mirrored 9 Dec 2026) flag only AH post, cancel, bid and start-purchase as `HasRestrictions`, meaning they need a hardware event. Mail takes, vendor sells and buys, repairs, AH searches and `ReplicateItems` carry no flag, and shipped Forever addons call them from timers. A full scan (`ReplicateItems`) works on live, about once per 15 minutes: one addon saved a 313,085-auction scan. That contradicts the beta "empty after 162 s" report, but requests sometimes go unanswered. Each AH is per region, ruleset and faction. TSM publishes Forever data for the region and for the ruleset-faction markets (US/EU × Normal/PvP × Alliance/Horde): market value, min buyout, recent, historical, sale average, sale rate and sold per day. So the TSM `DBMarket`-type and `DBRegion*` sources should hold data, but no one has shown `TSM_API.GetCustomPriceValue` returning it in game. Most strong evidence is "shown working in a shipped addon", heavily from one developer's in-game-tested notes (ForeverMarket and siblings). Titan Panel on Forever, `isFromItem` and similar details stay unresolved.

**Verdicts (detail in claims):**
| Feature | Verdict | Key claims |
|---|---|---|
| (a) Tooltip item values | Feasible | C1, C2 |
| (b) Vendor-trash auto-sell / vendor-buy | Feasible (server rate-limits bursts) | C3–C5 |
| (c) Mail reading and collection | Feasible (out of combat; in-combat unverified) | C6–C9 |
| (d) AH sales/purchase accounting | Feasible with limits (some events never fire; owned list needs a query) | C10–C13 |
| (e) AH scan/post/cancel/buy | Scan: feasible with limits (15 min, unanswered requests). Post/cancel/buy: feasible only one hardware event per action | C14–C20 |
| (f) Crafting profit / craft queue | Feasible with limits (open profession only; `CraftRecipe` needs a key press) | C21–C24 |
| (g) Cross-character data | Feasible (no account bank) | C25, C26 |
| (h) Gathering node tracking | Feasible, but already done by GatherMate2 on Forever | C27, C28 |
| (i) Spending / net GPH | Feasible | C3, C29 |
| (j) Secrets on loot/money/system chat | Settled in the owner's earlier note; unchanged at 71346 | C30 |
| (k) TSM API and data | Data exists (High); in-game API values Unknown | C31–C33 |
| (l) Auctionator API v1; other sources | Feasible (Auctionator); others Unknown | C34, C35 |
| (m) LibDataBroker / Titan | LDB feasible; Titan Panel Unknown | C36 |
| Policy | Blizzard's add-on policy plus hardware-event gates; no blanket AH-automation ban found | C37 |

Sources: wow-ui-source `forever` branch at commit `733304d` (1.60.1.71346, 2026-12-09), cited as **WUS**. Ketho/BlizzardInterfaceResources `forever` at `bac2728` (1.60.1.71139), a dump of client globals, cited as **BIR**. matejkadlec/forever-addons at `8b47a67` (2026-12-10), cited as **FA**: its `docs/forever-api-notes.md` labels each fact "verified against the source" or "seen in game". Installed copies in the owner's `_forever_\Interface\AddOns` were read on 2026-12-10.

## Claims

### C1. `TooltipDataProcessor.AddTooltipPostCall` exists on Forever, and shipped Forever addons use it for item tooltips.
- Source: WUS `Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua` L177/L199 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua#L199
- Tier: 1   Data period: build 71346
- Evidence: "function TooltipDataProcessor.AddTooltipPostCall(tooltipType, func)"
- Also supported by: installed Auctionator 359 (Interface line includes 16001), `Source/Tooltips/Hooks.lua` L329: `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)`. EllesmereUI, EllesmereUIBags and BigWigs (installed) use it too. tony-cox/loot-logic `docs/technical-findings.md` lists "`TooltipDataProcessor.AddTooltipPostCall`... Used across installed Forever addons (EUI Bags, AHDB, Auctionator...)".
- Confidence: High. The doc and several shipped addons agree. Caveat: Auctionator already prints AH prices in tooltips on Forever, so a Kezan tooltip line duplicates it unless it adds something new.

### C2. Item-tooltip data functions have no secret predicates; only unit-aura tooltip getters do.
- Source: WUS `Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua` — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua
- Tier: 1   Data period: 71346
- Evidence: (grep of the file) the only secret predicates are `SecretWhenUnitAuraRestricted = true` on the aura getters (L1202–L1303). Item getters carry only `SecretArguments = "AllowedWhenUntainted"`.
- Also supported by: FA notes, "Tooltip data of restricted units" is the known secret tooltip case (#L22-L40).
- Confidence: Medium. Documented only. Owner's earlier note: AnotherLedger hit secret tooltip lines in dungeons, so guard with `issecretvalue`.

### C3. Merchant APIs on Forever: `C_MerchantFrame.SellAllJunkItems`, `GetNumJunkItems`, `GetItemInfo` and `GetBuybackItemID` are documented with no `HasRestrictions`. `BuyMerchantItem`, `GetRepairAllCost`, `RepairAllItems`, `CanMerchantRepair` and `BuybackItem` exist as undocumented globals. The old `GetMerchantItemInfo` global is absent.
- Source: WUS `MerchantFrameDocumentation.lua` L53–L88 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/MerchantFrameDocumentation.lua#L86 ; BIR GlobalAPI.lua L76, L5039, L5831, L6357, L2896 — https://github.com/Ketho/BlizzardInterfaceResources/blob/bac27281b3eefc8d1cce526c96ad63a2039d41ad/Resources/GlobalAPI.lua#L5831
- Tier: 1   Data period: 71139/71346
- Evidence: `Name = "SellAllJunkItems", Type = "Function",` (no restriction field); BIR lists `"GetRepairAllCost"`, `"RepairAllItems"`, `"BuyMerchantItem"`, `"C_MerchantFrame.SellAllJunkItems"`.
- Also supported by: FA notes #L473-L490: "None of the four is protected in the source".
- Confidence: High.

### C4. Shipped Forever addons auto-sell junk and auto-repair from event or timer code, with no click. The server throttles sell bursts.
- Source: installed Polestar 0.4.5 (`## Interface: 16001`), `QoL/Vendor.lua` header; installed EllesmereUIQoL 10.0.9 (16001 in TOC), `EllesmereUIQoL.lua` L1121–L1207
- Tier: 2 (shipped addon code)   Data period: Dec 2026 installs
- Evidence: Polestar: "Selling reads every bag... and goes a few slots per tick (the server throttles bursts)", using `C_Container.GetContainerItemInfo / UseContainerItem`. EllesmereUIQoL: "SellAllJunkItems() is fire-and-forget: the server drops sell requests past its rate limit... re-count after each pass and fire again". Both call `RepairAllItems` after `GetRepairAllCost`.
- Also supported by: WUS ContainerDocumentation `UseContainerItem` has no `HasRestrictions` (L584).
- Confidence: High. Two independent shipped addons. Note: in combat, `UseContainerItem` from tainted bag buttons hits `ADDON_ACTION_FORBIDDEN` (EllesmereUIBags comments), so sell only out of combat at a merchant.

### C5. Vendor-buy helper: shipped Forever addon Polestar buys from the merchant automatically with `BuyMerchantItem(index, n)`.
- Source: installed Polestar `QoL/Buy.lua` L19–L123
- Tier: 2   Data period: Dec 2026
- Evidence: "Client: GetMerchantNumItems, GetMerchantItemID, C_MerchantFrame.GetItemInfo ... BuyMerchantItem (Forever Vanilla MerchantFrame.lua: a split buys whole stacks, BuyMerchantItem(index, items))"; the call `BuyMerchantItem(i, n)`.
- Confidence: Medium-High. Single shipped addon, but the API has no restriction flag (C3).

### C6. Mail inbox reading works in game. `GetInboxNumItems`, `GetInboxHeaderInfo`, `GetInboxInvoiceInfo` and `GetInboxItem` are read on `MAIL_INBOX_UPDATE`. These functions are undocumented globals: no secret or restriction flag can be read for them.
- Source: FA `docs/forever-api-notes.md` L231 (Mail) — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md#L231
- Tier: 2 (developer's in-game-tested notes; tier 3 by publisher type, but with traceable code)   Data period: Nov 2026, client 1.60.1
- Evidence: "In game ForeverMarket already reads the inbox (`GetInboxNumItems`, `GetInboxHeaderInfo`, `GetInboxInvoiceInfo`, `GetInboxItem` on `MAIL_INBOX_UPDATE`)"
- Also supported by: BIR GlobalAPI L5487–L5492 lists them; WUS `Blizzard_MailFrame/MailFrame.lua` calls `GetInboxInvoiceInfo` (L576, L790).
- Confidence: High.

### C7. AH invoice mails carry the type (`seller`, `seller_temp_invoice`, `buyer`), item, buyer, bid, buyout, deposit and consignment. The buyer name can be missing on first read. One addon read 1,791 sale mails from these fields in game.
- Source: FA notes L403/L415 and the FRV-106 bullet; WUS MailFrame.lua L790 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L790
- Tier: 1 (signature) / 2 (behaviour)   Data period: 15–27 Nov 2026
- Evidence: WUS: "local invoiceType, itemName, playerName, bid, buyout, deposit, consignment, moneyDelay, etaHour, etaMin, count, commerceAuction = GetInboxInvoiceInfo(InboxFrame.openMailID);". FA: "of 1,149 sale mails 673 were read without a name, and 413 of those were read again seconds later with it".
- Confidence: High.

### C8. Taking money and items from mail in addon code works out of combat. Verified in game on 2026-11-25: one take per step from `OnUpdate`, at least 0.3 s apart, while `C_Mail.IsCommandPending()` is false. No hardware event is needed. Whether takes are allowed in combat is unverified.
- Source: FA notes L257 — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md#L257
- Tier: 2   Data period: 2026-11-25
- Evidence: "Verified in game (FRV-178, ForeverEnhancedMailbox 1.0.1, 2026-11-25): out of combat AddOn code may call both from its own `OnUpdate`, one take per step at least 0.3 s apart and only while no command is pending ... So whether the takes are allowed in combat is not yet verified in game"
- Also supported by: the same bullet says Parcel 1.8.1 (`Parcel_Camelot.toc`, 16001) "calls `TakeInboxItem` and `TakeInboxMoney` from `Core/Queue.lua`, 0.30 s apart".
- Confidence: High for out of combat.

### C9. Blizzard's own Forever mail frame already has "Open All" (`OpenAllMailMixin`, `C_Mail.SetOpeningAll`). It runs from `OnUpdate`, one take per step after at least 0.15 s. Inbox refreshes are throttled by `C_Mail.CanCheckInbox()`, and the inbox shows at most 100 mails.
- Source: WUS `Blizzard_MailFrame/MailFrame.lua` L1519–L1546 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L1519 ; FA notes L248
- Tier: 1   Data period: 71346
- Evidence: `OpenAllMailMixin = {};` ... `C_Mail.SetOpeningAll(true);`. FA: "after a call it waits at least `OPEN_ALL_MAIL_MIN_DELAY` = 0.15 s ... (so no hardware event per step)".
- Confidence: High. Implication: bulk collection is native, so Kezan's value is accounting, not collecting.

### C10. AH accounting events: `AUCTION_HOUSE_PURCHASE_COMPLETED`, `COMMODITY_PURCHASE_SUCCEEDED`, `AUCTION_CANCELED`, `AUCTION_HOUSE_AUCTION_CREATED` and `OWNED_AUCTIONS_UPDATED` fire in game. The documented `COMMODITY_PURCHASED` and `ITEM_PURCHASED` never fired in 30 purchases.
- Source: FA notes L446 — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md#L446
- Tier: 2   Data period: 2026-11-20
- Evidence: "`COMMODITY_PURCHASED(itemID, quantity)` and `ITEM_PURCHASED(itemID)` are documented ... seen in game they do not fire (FRV-54 ... 29 commodity purchases and one item purchase, none of either)"
- Also supported by: WUS AuctionHouseDocumentation declares all of these events (L1104–L1491).
- Confidence: Medium-High. One observer, but specific and logged. Accounting must hook the start/confirm calls and use `PLAYER_MONEY` and invoice mails, not the purchase events.

### C11. `GetOwnedAuctionInfo` gives status Active or Sold, quantity, `buyoutAmount` (a sale's total for a sold row) and `timeLeftSeconds`. Blizzard's frame asks for the list only from its Auctions tab, so an addon must call `QueryOwnedAuctions` itself.
- Source: FA notes L420–L421; WUS AuctionHouseDocumentation `QueryOwnedAuctions` L914 (no restriction)
- Tier: 2 / 1   Data period: 2026-11-22
- Evidence: "A sold row ... `status` Sold, `quantity` = the units of that sale, `buyoutAmount` = the sale's total"; "An AddOn that only listens to `OWNED_AUCTIONS_UPDATED` therefore holds a list as old as the last look at that tab".
- Confidence: Medium. In-game observed list contents; `QueryOwnedAuctions` from addon code is "not yet verified in game".

### C12. Sold and expired notices come as `AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION`. Blizzard writes the chat line itself, so `CHAT_MSG_SYSTEM` never carries "A buyer has been found".
- Source: FA notes L426
- Tier: 2   Data period: Nov–Dec 2026
- Evidence: "writes that line into the chat frame itself with `ChatFrameUtil.AddSystemMessage`, so `CHAT_MSG_SYSTEM` never carries it: the maintainer's saved data had no sold or expired chat line at all"
- Confidence: Medium. The source path is verified; that the event arrives on Forever is "not yet verified in game".

### C13. Forever AH economics seen in game: deposit is 20% (8 h) or 60% (24 h) of vendor price; durations are 2, 8 and 24 h; the cut is 5%; copper prices are allowed. A 1-silver deposit floor existed until 2026-11-18.
- Source: FA notes L403, L396; installed Auctionator 359 `Source_ModernAH/Tabs/Selling/Mixins/SaleItem.lua` (`NormalizePrice` returns the price unrounded `if Auctionator.Constants.IsForever`)
- Tier: 2   Data period: 15–28 Nov 2026
- Evidence: "the deposit is a share of the vendor sell price, 20% for 8 hours and 60% for 24 hours; the Auction House keeps 5% of a sale"
- Also supported by: loot-logic technical-findings: "AH cut: **5% at the faction AHs** ... There is no neutral AH that players can post on".
- Confidence: Medium-High.

### C14. Forever's AH is the modern `C_AuctionHouse` (item keys, commodities, quotes) driving Mainline's `Blizzard_AuctionHouseUI`. Camelot overrides only the category list.
- Source: WUS `Blizzard_AuctionHouseUI/Blizzard_AuctionHouseUI.toc` — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_AuctionHouseUI/Blizzard_AuctionHouseUI.toc
- Tier: 1   Data period: 71346
- Evidence: `[Game]\Blizzard_AuctionData.lua [AllowLoadGameType camelot]`; the `Camelot/` folder holds only `Blizzard_AuctionData.lua`.
- Also supported by: installed Auctionator loads `Source_ModernAH` for the mainline family, and FA notes L383: "Camelot's only own file is the category list"; "The Classic Era functions (`QueryAuctionItems`...) are called nowhere".
- Confidence: High.

### C15. Hardware-event (`HasRestrictions`) functions on Forever's AH are exactly `PostItem`, `PostCommodity`, `ConfirmPostItem`, `ConfirmPostCommodity`, `CancelAuction`, `PlaceBid` and `StartCommoditiesPurchase`. `ReplicateItems`, the search, browse and owned-auction queries and `ConfirmCommoditiesPurchase` are not flagged.
- Source: WUS `AuctionHouseDocumentation.lua` L62, L96, L110, L854, L866, L885, L1081 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L1081
- Tier: 1   Data period: 71346
- Evidence: `HasRestrictions = true,` on those seven entries only.
- Also supported by: warcraft.wiki.gg API_C_AuctionHouse.PostCommodity: "This requires a hardware event i.e. keyboard/mouse input." (Retail page) — https://warcraft.wiki.gg/wiki/API_C_AuctionHouse.PostCommodity
- Confidence: High. One post, cancel or buy per click or key press.

### C16. Shipped Forever addons post, cancel and buy from their own buttons: one action per click (or per mouse-wheel step via an override binding). Verified in game for `StartCommoditiesPurchase` (2026-11-21), `PlaceBid` (2026-11-26) and `CancelAuction` (2026-12-04).
- Source: FA notes L388, L424 — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md#L388
- Tier: 2   Data period: Nov–Dec 2026
- Evidence: "a wheel step on such a frame counts as a hardware event for that call"; "Verified in game by the maintainer's `qa1` of 1.88.3 on 2026-12-04 (FRV-51): the call is accepted from an AddOn button's click (`HasRestrictions`...)".
- Confidence: Medium-High. One developer. Posting from an addon button is "not yet verified in game" in those notes, though Auctionator's Forever build posts.

### C17. `ReplicateItems` full scans work on live Forever, about once per 15 minutes. One saved scan held 313,085 auctions (2026-11-19). Requests sometimes get no `REPLICATE_ITEM_LIST_UPDATE` at all.
- Source: FA notes L458–L464 — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md#L458
- Tier: 2   Data period: 19–23 Nov 2026
- Evidence: "Seen in game by ForeverMarket: the server allows it once per 15 minutes"; "in the deep scan of 2026-11-19 20:59, 46 of 313,085 auctions carried a seller"; "several times in a row no `REPLICATE_ITEM_LIST_UPDATE` came within 60 s".
- Also supported by: forever-addons PR #55 (merged 2026-11-24): "Deep scan stopped: no answer from the Auction House" — https://github.com/matejkadlec/forever-addons/pull/55. warcraft.wiki.gg ReplicateItems (Retail): "There's a 15 min account-wide throttle between each successful C_AuctionHouse.ReplicateItems() call". loot-logic: "One full AH scan per 15 minutes per client session, about 85K entries" (AHDB notes).
- Confidence: Medium-High. Consistent across sources. Scan sizes differ (85K vs 313K), probably by market. See Contradictions.

### C18. In a full scan, the seller name is given only for your own auctions.
- Source: FA notes L464
- Tier: 2   Data period: 2026-11-19
- Evidence: "46 of 313,085 auctions carried a seller, all of them his"
- Confidence: Medium. Rules out competitor tracking from scans.

### C19. Single-item searches (`SendSearchQuery`, `SendSellSearchQuery`) are documented as limited to 100 calls per minute and have no hardware-event flag.
- Source: WUS AuctionHouseDocumentation L1034 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L1034
- Tier: 1   Data period: 71346
- Evidence: "Search queries are restricted to 100 calls per minute. These should not be used to query the entire auction house. See ReplicateItems"
- Confidence: High (documented). The live rate was not measured.

### C20. Each AH market is per region, ruleset and faction (no realms). Auctionator keys its price database by ruleset and faction on Forever, and TSM publishes per ruleset-faction files.
- Source: installed Auctionator 359 `Source_ModernAH/Variables/Main.lua` L1–L25; TSM public data probe (C32)
- Tier: 2   Data period: Dec 2026
- Evidence: "-- Special case for regionally unique names, AHs are grouped by ruleset" ... `return Auctionator.Variables.GetRegionalRulesetName() .. GetFaction()` (faction appended `if Auctionator.Constants.IsForever`).
- Also supported by: Blizzard, "Choose Your Ruleset" (22 Oct): "Factions also remain separate." / "Cross-ruleset grouping is not supported" — https://worldofwarcraft.blizzard.com/news/24302070/ (does not mention the AH explicitly).
- Confidence: Medium-High. Blizzard's page doesn't state AH scope; addon and TSM structure do.

### C21. Forever's profession UI is Mainline `Blizzard_Professions` on `C_TradeSkillUI`, with Camelot overrides. The Classic globals `GetNumTradeSkills`, `GetTradeSkillInfo` and `GetCraftInfo` are absent.
- Source: WUS `Blizzard_Professions/Blizzard_Professions.toc` (`[Game]\Blizzard_ProfessionsCrafting.lua [AllowLoadGameType camelot]`); BIR GlobalAPI (no `GetTradeSkill*`, 147 `C_TradeSkillUI.*` entries)
- Tier: 1   Data period: 71139/71346
- Evidence: BIR lists `"C_TradeSkillUI.GetRecipeSchematic"` (L4388), `"C_TradeSkillUI.GetRecipeInfo"` (L4377), `"C_TradeSkillUI.GetRecipeCooldown"` (L4375), `"C_TradeSkillUI.GetAllRecipeIDs"` (L4329); grep for `GetNumTradeSkills|GetTradeSkillInfo|GetCraftInfo` returns nothing.
- Also supported by: FA notes L262ff: "the Classic Era functions (`GetNumTradeSkills`, `GetTradeSkillInfo`, `GetNumCrafts`, `GetCraftInfo`) appear nowhere in the branch".
- Confidence: High.

### C22. Recipes, reagents and outputs are readable: `GetRecipeSchematic` returns `outputItemID`, quantities and `reagentSlotSchematics`. Forever's window lists learned recipes only, and recipe data is reliable only while that profession is open.
- Source: FA notes L267 and the Professions section (L262–L301)
- Tier: 2   Data period: Nov 2026
- Evidence: "`C_TradeSkillUI.GetRecipeSchematic(recipeSpellID, isRecraft)` returns `outputItemID`, `quantityMin` / `quantityMax` and `reagentSlotSchematics`"; "Camelot calls `C_TradeSkillUI.SetShowUnlearned(false)` after every build".
- Confidence: Medium-High. Mostly verified against the source; ForeverMarket's craft log uses it in game.

### C23. Cooldowns: `C_TradeSkillUI.GetRecipeCooldown(recipeID)` returns `cooldown`, `isDayCooldown`, `charges` and `maxCharges`. Blizzard asks it only for the open profession's recipes, so closed professions need a remembered value.
- Source: FA notes L286
- Tier: 2   Data period: Nov 2026
- Evidence: "Blizzard asks it only for recipes of the open profession ... so what it answers for a closed profession's recipe is not known; ForeverCraftQueue 1.0.2 remembers the end of each cooldown it saw"
- Confidence: Medium.

### C24. A craft queue works only one batch per key press. `C_TradeSkillUI.CraftRecipe` from `OnUpdate` was blocked in game (`ADDON_ACTION_BLOCKED`, 2026-12-06, client 71139). From a key press, a click or a mouse-wheel step, 12 of 12 calls started their batch. `OpenTradeSkill` works from a press.
- Source: FA notes L290 — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/docs/forever-api-notes.md#L290
- Tier: 2   Data period: 6–7 Dec 2026
- Evidence: "`C_TradeSkillUI.CraftRecipe` from the AddOn's `OnUpdate` ... is **blocked**: `ADDON_ACTION_BLOCKED` fires inside the call"; "From a press ... every one of 12 calls started its batch".
- Also supported by: "ForeverFishing 0.9.251 ... asks for a press per meal" (same file, L294). Note: `CraftRecipe` is *not* flagged `HasRestrictions` in the docs, so the docs alone under-report.
- Confidence: Medium-High (one in-game trace). Craft casts are long on Forever (Dusky Boots 45 s per craft).

### C25. Cross-character data through SavedVariables works on Forever. Addons keep per-character bag and bank readings (bank only while open). Saved variables persist across client exits.
- Source: FA notes L184–L200; owner's note `2026-11-27-opened-items-reload-and-zone.md` §3 (ForeverPlusPlus and Shatter observations)
- Tier: 2   Data period: Nov 2026
- Evidence: "ForeverMarket scans the character bank slot by slot (`CharacterBankTab_1`..`9` through `C_Container`) only while the bank is open and keeps the last reading per character"
- Caveat: "An empty bags reading was seen in game ... the read at `PLAYER_LOGOUT` found nothing" (L200): snapshot on `BAG_UPDATE_DELAYED`, not at logout. FA also records "`GetMoney()` answers 0 at `PLAYER_LOGOUT`" (L449).
- Confidence: High (feasible); Medium on the logout pitfalls.

### C26. Forever has no account (warband) bank, though `Enum.BagIndex` still declares one.
- Source: tony-cox/loot-logic `docs/technical-findings.md` L20 — https://github.com/tony-cox/loot-logic/blob/HEAD/docs/technical-findings.md
- Tier: 3 (relays BetterBags commit #1092)   Data period: Nov 2026
- Evidence: "**No account (warband) bank on Forever.** `Enum.BagIndex` still declares `AccountBankTab_1..9`, but the bank does not exist."
- Contradicted (softly) by: FA L195: "Whether the live game gives characters an account bank is not yet verified in game: ask `CanViewBank` at runtime".
- Confidence: Medium. Call `C_Bank.CanViewBank` at runtime.

### C27. Minimap tracking APIs exist (`C_Minimap.GetNumTrackingTypes`, `GetTrackingInfo`, `SetTracking`, `MINIMAP_UPDATE_TRACKING`), and a shipped Forever addon switches tracking with them.
- Source: WUS `MinimapDocumentation.lua` L61/L103/L234; FA `addons/ForeverTrackingAid/ForeverTrackingAid.lua` L269 — https://github.com/matejkadlec/forever-addons/blob/8b47a67ce1e4d1057435b0e49cc1430ee4a730f3/addons/ForeverTrackingAid/ForeverTrackingAid.lua#L269
- Tier: 1 / 2   Data period: 71346
- Evidence: `C_Minimap.SetTracking(trackingIndex, true)`
- Confidence: High. No API exposes minimap node blips.

### C28. GatherMate2 1.52.7 ships for Forever (Interface 16001; "Add Forever-exclusive nodes", 2026-11-13). It records nodes from `UNIT_SPELLCAST_SENT`/`STOP` and player position, with the combat-log and loot hooks commented out.
- Source: installed GatherMate2 `CHANGELOG.md` and `Collector.lua` L80–L90; upstream tag https://github.com/Nevcairiel/GatherMate2/tree/1.52.7
- Tier: 2   Data period: Nov 2026
- Evidence: "- Add Forever-exclusive nodes"; `--self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED", "GasBuffDetector")`
- Confidence: High. Feasible, but already well served.

### C29. A spending ledger is feasible. `GetRepairAllCost` and `RepairAllItems` exist, and merchant buys and buybacks can be hooked (`hooksecurefunc` on `BuyMerchantItem`, `BuybackItem`, `PickupMerchantItem`). AH deposits are measured in game as the `GetMoney()` drop at `PLAYER_MONEY` after a post (22 of 22 multi-auction posts matched).
- Source: FA notes L414 (FRV-226/234) and Merchants section L486–L488
- Tier: 2   Data period: 27–28 Nov 2026
- Evidence: "the gold that leaves in those seconds adds up to the post's whole deposit, also for a post of several auctions (22 of 22)"
- Confidence: Medium-High.

### C30. At build 71346, `CHAT_MSG_LOOT` and `CHAT_MSG_MONEY` still have no secret predicate, while `CHAT_MSG_SYSTEM` keeps `SecretInChatMessagingLockdown = true`. This is unchanged from the owner's note at 71139.
- Source: WUS `ChatInfoDocumentation.lua` L1816, L1843, L2454 — https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua#L2454
- Tier: 1   Data period: 71346
- Evidence: `LiteralName = "CHAT_MSG_SYSTEM", SecretInChatMessagingLockdown = true,`; no such line for LOOT or MONEY.
- Confidence: High (documented); in-game behaviour still unverified per the owner's note.

### C31. TSM publishes Forever **region** data for US and EU, refreshed 2026-12-09. Columns: `marketValue, historical, avgSalePrice, saleRate, soldPerDay`.
- Source: https://public-data.tradeskillmaster.com/forever/us/region/items.csv (fetched 2026-12-10)
- Tier: 1   Data period: updatedAt 2026-12-09T08:21:47Z
- Evidence: header `itemId,name,marketValue,historical,avgSalePrice,saleRate,soldPerDay,updatedAt`; row `1081,Crisp Spider Meat,50,50,48,0.358,1248.167,...`
- Confidence: High (data exists). The mapping to `DBRegionMarketAvg`, `DBRegionHistorical` and `DBRegionSaleAvg` is inferred from names.

### C32. TSM also publishes Forever **market-level** ("realm") files per ruleset and faction: `normal-alliance`, `normal-horde`, `pvp-alliance` and `pvp-horde`, for US and EU. Columns: `marketValue, minBuyout, recent, historical`, updated 2026-12-10. RP, RP-PvP and Hardcore slugs return 404.
- Source: https://public-data.tradeskillmaster.com/forever/us/realm/normal-alliance/items.csv (and siblings; probed 2026-12-10)
- Tier: 1   Data period: updatedAt 2026-12-10T05:53:44Z
- Evidence: header `itemId,name,marketValue,minBuyout,recent,historical,updatedAt`; HTTP 200 for the 8 files, 404 for `rp-*`, `rppvp-*`, `hardcore-*`.
- Confidence: High that the data exists. This resolves the owner's open question: realm-type sources (`DBMarket`, `DBMinBuyout`, `DBRecent`, `DBHistorical`) almost certainly have values. Whether RP rulesets fall back to another market, or simply lack files, is unknown. The slugs were guessed, so other RP slug spellings may exist.

### C33. TSM has a Forever build (v4.15.11, 2 Dec 2026). Prices reach the addon through the TSM Desktop App: the user picks region, ruleset and faction under Market management. No source shows `TSM_API.GetCustomPriceValue` returning Forever values in game.
- Source: mmonster TSM guide (updated 2026-12-02) — https://mmonster.co/wow-forever/guides/addons/tradeskillmaster ; Wuild/TSM-App README (unofficial) — https://github.com/Wuild/TSM-App
- Tier: 3   Data period: Nov–Dec 2026
- Evidence: mmonster: "TradeSkillMaster (TSM) has a Forever version (version v4.15.11 of December 2)"; "Prices in tooltips and the rules come from market data that the TSM Desktop Application delivers." TSM-App: "Select your Forever region, ruleset, and faction under **Settings → General → Market management**."
- Also: mmonster's professions page: "We have not tested it in game yet." TSM's own site refuses automated fetches, so the official news post was not read.
- Confidence: Medium that it works; in-game API values remain **Unknown**.

### C34. Auctionator API v1 ships in the Forever build (installed 359, 2026-12-06) and Kezan already calls it. Forever-specific: random-suffix gear gets keys like `gr:<itemID>:<suffixIndex>`, so prefer `GetAuctionPriceByItemLink` for gear.
- Source: installed Auctionator `Source/API/v1/README.md`, `Source/Utilities/DBKeyFromLink.lua` L50; Kezan `AuctionatorPrices.lua` L12/L40
- Tier: 2   Data period: Dec 2026
- Evidence: README: "This API is intended to remain stable." / `Auctionator.API.v1.GetAuctionPriceByItemID(callerID, itemID)`. DBKeyFromLink: `if Auctionator.Constants.IsForever then ... callback({"gr:" .. itemID .. ":" .. index, basicKey})`.
- Confidence: High. Auctionator's prices come from the player's own scans; its full scan is gated at 15 min (`CanInitiate`, `Source_ModernAH/FullScan/Mixins/Frame.lua`).

### C35. Other price sources with APIs on Forever: AHDB ("WoW Forever edition") exposes an undocumented global `AuctionDB` (`LastPrice`, `Typical`, `SellablePrice`). No API was found for Bilgewater Trade Co. Oribos Exchange support on Forever is contradictory.
- Source: loot-logic technical-findings L166 — https://github.com/tony-cox/loot-logic/blob/HEAD/docs/technical-findings.md
- Tier: 3   Data period: Nov 2026
- Evidence: "**No documented API.** A global table `_G.AuctionDB` holds the methods ... `AuctionDB:LastPrice(itemID, house)`: `{ts, min, median, qty}`"
- Confidence: Low-Medium. **Unknown** for Bilgewater and OE.

### C36. LibDataBroker-1.1 is embedded in many shipped Forever addons (BigWigs, BugSack, GatherMate2, Simulationcraft, EllesmereUI). A Forever LDB display exists: EllesmereUIDataBars 10.0.9 (TOC includes 16001) has a "BROKER PLUGIN (LibDataBroker) -- one block type for every data source". No evidence was found either way that Titan Panel has a Forever build.
- Source: installed `EllesmereUIDataBars/Blocks/LDB.lua` header; GitHub code search hits for LDB in `Questie_Forever.toc` and `BetterBags_Camelot.toc`
- Tier: 2   Data period: Dec 2026
- Evidence: "--  BROKER PLUGIN (LibDataBroker) -- one block type for every data source"
- Confidence: High for LDB; Titan Panel **Unknown**.

### C37. Policy: Blizzard's add-on policy bars functions that "negatively impact" realms or players and reserves the right to disable functionality. Beyond that, the AH limits are technical: hardware events per post, cancel or buy, the 15-minute replicate throttle, and the 100-per-minute search limit.
- Source: Blizzard, "UI Add-On Development Policy" — https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534
- Tier: 1   Data period: policy dated 2009, reposted 2018; still the posted version
- Evidence: "Add-ons will perform no function which, in Blizzard Entertainment's sole discretion, negatively impacts the performance"; "Blizzard Entertainment reserves the right to disable any add-on functionality within World of Warcraft"
- Confidence: Medium. No Forever-specific policy found; scan-and-buy loops without a press are technically blocked anyway (C15, C24).

## Contradictions
- **Full-scan behaviour.** Beta report (mmonster, unnamed developer): "throttled for more than 162 seconds" and "returns an empty market instead of an error". Live: ForeverMarket saved full scans (313,085 auctions) and two scans 15 minutes apart on 2026-11-22. It also saw unanswered requests that cost the whole window until 1.41 added retries. Read: the beta report likely saw an unanswered or throttled request. On live, scans work about every 15 minutes but must be retried. Scan size: AHDB notes give about 85K entries against ForeverMarket's 313K, probably different markets or dates.
- **`C_TradeSkillUI.GetAllRecipeIDs`.** BIR's client-globals dump lists it (L4329) and ForeverArtisan reads it. FA notes say "treat it as missing" because Blizzard's Lua never calls it. Read: it exists in the client; use `GetFilteredRecipeIDs` (what Blizzard uses) as primary.
- **TSM on Forever.** loot-logic (written earlier): "Latest file (2026-10-14) has no 1.60.1 version". Superseded by TSM 4.15.x for Forever (Nov–Dec) and TSM's own public Forever files.
- **Account bank.** loot-logic/BetterBags say there is none; FA says it is unverified. Gate on `C_Bank.CanViewBank`.
- **Oribos Exchange.** A summary of the Price Answer CurseForge page listed OE as "Retail/Mainline and WoW Forever"; a search summary of the same page said Retail only. Not resolved; treat as Unknown.

## Gaps and leads
- No in-game proof that `TSM_API.GetCustomPriceValue("DBMarket"/"DBRegionMarketAvg", ...)` returns Forever values. Needs the owner's probe (item 6 of the earlier note).
- Mail takes in combat, `QueryOwnedAuctions` from addon code, and posting from an addon button: "not yet verified in game" in FA.
- Whether `AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION` arrives away from the AH on Forever.
- Titan Panel Forever build: unchecked (CurseForge and Wago blocked or 404).
- TSM files for RP, RP-PvP and Hardcore: none found under the guessed slugs.
- Much "seen in game" evidence comes from one developer's repo (matejkadlec/forever-addons). It is detailed and dated, but a single source. Independent confirmation came only for full-scan cadence (Stockist, AHDB, Auctionator code) and auto-sell (Polestar, EllesmereUI).

## Sources consulted but not used
- https://github.com/edloidas/wow-artisan/issues/1 — Oct 2026 open questions only, no in-game data.
- https://github.com/JamiePoole/Stockist/issues/64 — restates the 15-minute rule; no measurements.
- https://tradeskillmaster.com/news/tsm-4-15-brings-wow-forever-support-plus-new-desktop-app-1180 — blocks automated fetches.
- https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes — read; no AH, mail or tradeskill behaviour notes beyond added-function lists.
- https://azerothvault.com/forever, conquestcapped.com AH guide — third-party AH-structure claims, superseded by addon code and TSM files.
