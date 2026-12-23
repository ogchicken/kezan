# Kezan advises, and never acts

Kezan now says what to do with the loot in the bags: the Bag plan section, the warning beside an open merchant, the line beside a loot window when the bags are full, and a line on item tooltips. Each is advice the player reads. Kezan sells, posts, moves, uses, equips and deletes nothing, presses none of the game's buttons, and stops no sale. The rules live in the session core (`Core/BagPlan.lua`) and are tested with busted; `Game/Bags.lua` only reads the bags.

An addon that sells junk or deletes the cheapest stack is one wrong price away from destroying something the player wanted, and other addons' users report just that: quest items sold, one strange auction price obeyed. Kezan's values are estimates, so a wrong one may cost a glance and never an item. It also keeps Kezan free of protected calls and out of the game's own windows.

## What follows from it

- **When in doubt, Look or No price, never Vendor.** Vendor is the answer a player acts on without a second look, and a sale to a merchant can cost the item for good. So a stale price, a trade good, a recipe or anything else of white quality or better that isn't gear turns a Vendor answer into Look. An item whose info has not loaded, or came secret, gets no answer.
- **What the game didn't tell is never read as "no".** When Kezan can't tell whether a stack is bound, in an equipment set, a quest's, unopened or conjured, the answer is Look. That beats every price and every item rule, the player's Vendor rule included: the rule says what the item is worth, not that this stack is safe to sell. Only the keep list, and a reason to keep the item that is known, come first. The same goes for the character: an answer that would change if it were Self-Found, or could disenchant, is Look while the game doesn't say.
- **A price of unknown age is a stale one here.** Some sources tell no ages. A session's value takes their prices as fresh, since nothing better is to be had, but advice to sell for good can't rest on that: an Auction answer says "price age unknown", and an uncommon or better item isn't sent to a merchant because of one. A source that does tell ages and failed to tell one, as when Auctionator's age call fails, isn't a source without ages: to advice that price is stale, though a session still takes it as fresh.
- **Disenchanting rests on prices too.** Its worth is the materials' prices, so it is as old as the oldest of them, and every text that names it says so. Neither a merchant nor disenchanting can be undone. So where an auction is possible, Disenchant is the answer only when its materials' prices are known as well as the auction's and neither is stale; else it is Look, with what waits for a better price. For a character who can disenchant, Vendor for uncommon or better gear needs the materials' prices to be fresh as well, all of them, and the classic table to have the item. Where no auction is possible, a Disenchant answer stands on old prices, marked with their age, as an Auction answer does.
- **Gear a character may want to wear is theirs to judge.** Uncommon or better gear that can't be auctioned is Look, "wear it or sell it", never Vendor: a bound piece, and any piece a Self-Found character finds, since that character can't buy its gear. A bound piece is Disenchant when that pays most. A Self-Found character can't sell the materials at the auction house either, so their prices are no reason for an answer and are shown to it nowhere in the advice: its Look names the choice, to wear the piece, disenchant it for its own use when it can, or sell it. Greys and white gear stay Vendor.
- **Each stack is judged by itself.** Stacks are posted, sold and dropped one at a time, and the least margin counts for the whole stack, so one ore can be worth a look where a stack of twenty is worth posting. The stacks of an item with the same answer for the same reason share a row, which adds them up.
- **The full-bags line names only what is certain.** It is the one place where the player may delete an item on Kezan's word. A stack it names has a clear answer, and isn't one whose worth hangs on a stale price, on one its source should have an age for and has not, or on a missing one, the materials' prices included for a character who can disenchant; when there is no such stack, there is no line. The exception is an Auction or Disenchant answer at prices from a source that tells no ages at all, such as TradeSkillMaster: it is ranked and named, its worth "about" and its tooltip saying "price age unknown", since the line would be of no use to those players otherwise. A Look answer is never named, so an uncommon or better item whose merchant pays more than such a price stays out.
- **No advice points at the wrong copy.** The full-bags line names an item and a count, so it names no stack the player could take another for that may not go, or that is worth something else: of two swords, one in an equipment set, neither. While a stack in the bags can't be read, it names none. The merchant panel says when it means only some of an item, and an item's tooltip is about the very stack hovered.
- **No advice where the facts aren't known.** What is said of an item someone holds needs what the plan needs of that very stack: whether it is bound, in an equipment set, a quest's, unopened or conjured. Kezan reads that of the bags of the logged-in character alone. So items in the bank, the mail or a trade, and another character's, get none. A list in Kezan's window names an item and not a stack: it says what the plan says of the character's own in the bags now, "In your bags, best: ...", and only when all of them have the same answer. The code asks for the facts: advice on a held item is looked up by its bag slot, or in the plan, and a row says so explicitly when it may show any.
- **No advice sells what isn't the player's.** What a merchant sells or bought, and what another player trades, wears or auctions, gets no advice on its tooltip. An item that is nobody's yet, such as a link clicked in chat, loot not taken or a quest's reward, reads "With one of these, best: ...", and is judged as one unbound unit. An item that a window or another addon's list shows by its link gets none: the auction house shows what is for sale that way, and nothing says whose the item is.
- **Every answer says why, and how sure it is.** A deposit from the reported shares, a price's age and the number of auctions behind a chance are shown, with the share of them that sold, in percent, when one sold in part. A reason stays the true one when a price is stale: "Auction sells too rarely, price age unknown". The chance an auction needs is rounded up, never to one that loses. Where the player's own auctions alone would say the opposite of an item tooltip's advice, it names what tipped it: the region sale rate, or that they are too few to go by. Where they sold often enough but not above the rounded figure, it says "just enough".
- **The keep list is the player's.** `KezanDB.keepItems` holds item IDs and comes before every other rule but loading. It is apart from the item rules, because a rule changes what an item is worth and this doesn't.
- **Kezan's frames sit beside the game's windows, never in them.** The merchant panel and the full-bags line are children of `UIParent`, anchored to `MerchantFrame` and `LootFrame` while those are to be seen, and at a fixed place when another addon shows its own. The panel lets clicks through, except on its close button. The full-bags line does one thing when clicked: it opens the Bag plan.

## Post or vendor

Posting pays when the chance to sell is above `D / (net - B + D)`: `net` is what the auction pays after the cut, `B` the best other way, `D` the deposit, which an unsold auction loses. The answer is the same whether an unsold item is posted again or sold to a merchant. Posting until it sells brings `net - D(1 - s)/s`, the figure an Auction answer is worth.

The chance to sell comes from the player's own finished auctions, blended with TradeSkillMaster's region sale rate when it is installed: `(sold + 2 x rate) / (finished + 2)`. Without the rate it starts from even odds, and only from three finished auctions. With too little to tell by, no chance is made up: Kezan says how often the auction has to sell, and answers Auction only when that is 1 time in 4 or less.

One duration is judged, the one the player last posted the item for, else 24 hours. How much likelier a longer auction is to sell is not known, so Kezan compares no durations.

## Auctions, not units

The sales record (ADR 0007) counts units. A chance to sell needs auctions: one post of 200 cloth that sells is one success, not 200. `Sales:auctionRecord` counts them beside the totals, which keep their meaning:

- a posting counts once none of its units is open, since otherwise sales, which come first, would count before expiries;
- an item's post counts each of its auctions; a commodity's post is one auction, and when it sold in part it counts by share, 150 of 200 as 0.75 sold and 0.25 expired;
- a cancelled auction is not a finished one: the player ended it, so it says nothing of whether it would have sold.

Postings folded into the archive keep these counts from now on. Those folded away before have none and count for nothing.

## Considered options

- **A sell-junk or delete button.** Rejected, for the reasons above. The game has a Sell All Junk button of its own.
- **Blocking a sale, or asking before it.** Rejected: it would mean stepping between the player and the game's own windows.
- **Marks on the bag's item buttons.** Rejected: they are the game's frames, and bag addons replace them.
- **Advice on which duration to post for.** Left out until Kezan's own sales can show how the chance to sell grows with time.

## What it can get wrong

- An auction price can be one seller's fancy. Kezan shows its source and age, and can't tell a strange price from a true one.
- The disenchant values are the classic table's, and Kezan doesn't check that the enchanter's skill is high enough for the item, nor how fast the materials sell.
- Tools are known by a list of item IDs. One not on it is judged as any other item.
- An item bound to the player that no merchant buys has no answer but No price.
