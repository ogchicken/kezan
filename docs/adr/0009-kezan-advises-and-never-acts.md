# Kezan advises, and never acts

Kezan now says what to do with the loot in the bags: the Bag plan section, the warning beside an open merchant, the line beside a loot window when the bags are full, and a line on item tooltips. Each is advice the player reads. Kezan sells, posts, moves, uses, equips and deletes nothing, presses none of the game's buttons, and stops no sale. The rules live in the session core (`Core/BagPlan.lua`) and are tested with busted; `Game/Bags.lua` only reads the bags.

An addon that sells junk or deletes the cheapest stack is one wrong price away from destroying something the player wanted, and other addons' users report just that: quest items sold, one strange auction price obeyed. Kezan's values are estimates, so a wrong one may cost a glance and never an item. It also keeps Kezan free of protected calls and out of the game's own windows.

## What follows from it

- **When in doubt, Look or No price, never Vendor.** Vendor is the answer a player acts on without a second look, and a sale to a merchant can cost the item for good. So a stale price, an item whose quest or equipment set the game didn't tell, a trade good, a recipe or anything else of white quality or better that isn't gear turns a Vendor answer into Look. An item whose info has not loaded, or came secret, gets no answer.
- **Every answer says why, and how sure it is.** A deposit from the reported shares, a price's age and the number of auctions behind a chance are shown.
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
- The disenchant values are the classic table's, and Kezan doesn't check that the enchanter's skill is high enough for the item.
- Tools are known by a list of item IDs. One not on it is judged as any other item.
- An item bound to the player that no merchant buys has no answer but No price.
