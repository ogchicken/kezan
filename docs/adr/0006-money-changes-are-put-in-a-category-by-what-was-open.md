# Money changes are put in a category by what was open when they happened

The ledger records every change of the player's money, and the game says only that the money changed: `PLAYER_MONEY` has no payload, and `GetMoney()` gives the new amount. Kezan therefore puts each change in a money category from what was open when it came, or what the player had just done. The rules live in the session core (`Core/MoneyContext.lua`) and are tested with busted; `Game/Money.lua` only tells it what opens, closes and happens.

Two kinds of evidence, the more precise first:

1. **Something the player just did** explains one change, the oldest first, and lapses after 2 seconds if no change comes:
   - repairing, from a read-only hook on `RepairAllItems` (not `RepairAllItems(true)`, which the guild bank pays) or from the repair cursor (`InRepairMode()`), explains money spent as `repair`. A "Repair All" click leaves a note only when `GetRepairAllCost()` reports a cost above nothing that the player's money covers: a click that repairs nothing would otherwise make the next purchase within 2 seconds a repair;
   - taking money or a cash-on-delivery item from a mail, from hooks on `TakeInboxMoney`, `AutoLootMailItem` and `TakeInboxItem`, explains a change as `auction` when the mail's invoice (`GetInboxInvoiceInfo`) is of type `"seller"`, or its subject says that an auction sold or that a bid was beaten, and as `mail` otherwise. A take of a plain item moves no money and leaves no note. Several mails taken before the first is answered can have their money come as one change: a change that is what several of these notes' mails hold is split between their categories (amended 23 December 2026);
   - buying from a merchant (`BuyMerchantItem`), buying an item back (`BuybackItem`) and giving a purchase back (`C_Container.ContainerRefundItemPurchase`), from read-only hooks, explain a change as `merchant` when it is exactly their price; any other amount is left to the window. Several bought before the first is answered are told apart as several mails are. Such a note names the item, which the session keeps with its largest purchases, and the last two say that the change takes back an earlier one (amended 26 December 2026, below);
   - turning in a quest that pays or costs money (`QUEST_TURNED_IN`) explains a change as `quest`;
   - a coin loot line (`CHAT_MSG_MONEY`) explains money gained in the next second as `loot`.
2. **A window open** puts a change in its category: merchant (`merchant`: sales gained, purchases spent), mailbox (`mail`: postage spent), auction house (`auction`: deposits and purchases spent), trainer (`training`), flight master (`flight`), trade (`trade`), quest reward (`quest`) and loot (`loot`). When two are open, the one opened last wins. The game can report a change just after the window closed, so a window still counts for 2 seconds after it closes; an open window beats one that has closed.

A change nothing explains is checked again one second later, because a coin loot line or a quest turned in can arrive after the change it reports; only a note made in between counts then, not a window opened since. Still unexplained, it is `other`. For the same reason, when the loot or quest reward window has already explained a change, a coin loot line or a quest turned in that comes within its lapse time (1 or 2 seconds) is taken as that change's note, come late, and dropped; otherwise it would claim the next, unrelated change.

Windows are read from `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` and `_HIDE` for the merchant, mailbox, auction house, trainer, flight master and trade, as Blizzard's own money receipt does on Forever (`Blizzard_MoneyReceipt`, which loads on `camelot`); a shipped Forever addon notes that `MAIL_CLOSED` no longer fires on the modern client. The flight master and trade also have `TAXIMAP_OPENED`/`TAXIMAP_CLOSED` and `TRADE_SHOW`/`TRADE_CLOSED`; the quest reward window is `QUEST_COMPLETE` to `QUEST_FINISHED`, and the loot window `LOOT_OPENED` to `LOOT_CLOSED`. `Game/Money.lua` also watches the bank and the guild bank, for the consumables used of a session (`Core/Consumption.lua`, spec #37), and tells other modules of every window through `ns.onWindow`; those two have no money category, so the money context never hears of them. Every hook is `hooksecurefunc`, runs after the call and only reads.

## Money that takes back an earlier change

*Added 26 December 2026.*

A player who sells an item by mistake and buys it back has lost nothing, but the ledger showed the price as income and as spending, and a running session counted the buyback among its costs. So a buyback and a refund take back what they undo: in the ledger, the change comes off the day's income (buyback) or spending (refund) of the merchant category as far as that goes, and only the rest is recorded as usual. The net is the same either way. The session counts no buyback as spending, and a refund comes off its spending only when the session holds the purchase of that item among those it keeps apart; a refund of anything bought before the session, or not kept apart, changes nothing in it.

The price of a buyback is the buyback list's, the price of a refund the one Blizzard's own frame shows (`C_Container.GetContainerItemPurchaseInfo`, its `money`), both read in the hook, while the item is still there. A refund that returns a currency and no money moves none.

A bid that was beaten comes back by mail. Its mail is known by its subject only, from the client's own text `AUCTION_OUTBID_MAIL_SUBJECT`. Blizzard's Lua source for Forever doesn't name that text, so whether the client has it needs a check in the game: where it doesn't, the money stays in `mail`, as before. It is income of `auction`, against the bid that was its spending on whatever day that was.

## Considered options

- **One entry per change, with its source.** Rejected: totals per character, day and category keep the saved variables small, and the ledger never needs a single change back.
- **Parsing chat lines for every source.** Rejected: vendor sales, repairs, postage and flights have no chat line, and quest money arrives on `CHAT_MSG_SYSTEM`, which is secret in dungeons (ADR 0004).
- **The auction house's own events.** Not needed: `AUCTION_HOUSE_PURCHASE_COMPLETED` and its siblings fire, but the documented `COMMODITY_PURCHASED` and `ITEM_PURCHASED` do not, per desk research of 10 December 2026 kept outside the repository, and every deposit and purchase happens with the auction house open. A deposit was measured in game as the drop in `GetMoney()` after a post.

## What it can get wrong

- Changes that cross: a group's coin share that reaches an open merchant before its loot line falls in `merchant`, and a sale within a second of a coin loot line that explained nothing falls in `loot`.
- A take noted from a mail whose money then fails to arrive is used up by the next change within 2 seconds, which is then counted as that mail's category.
- A change that comes more than 2 seconds after its window closed, on a slow connection, falls in `other`.
- A mail's invoice is read in the take's hook. If the client has already dropped the mail from the inbox by then, an auction house sale is counted as `mail`.
- Money from sources Kezan does not know, such as the barber, the guild bank or a duel wager, is `other`; the Ledger section says so where the category is hovered.
- An item sold on one day and bought back on another is income of the first and spending of the second.
- Changes while Kezan is not loaded, or on another computer, are never seen; the next reading after the UI loads sets the base only.
