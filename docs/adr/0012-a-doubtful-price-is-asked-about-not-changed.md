# A doubtful price is asked about, not changed

One absurd auction, a stack of cloth at a thousand gold, is all it takes: the price addon passes it on as the item's price, and Kezan's session shows a GPH nobody made. It then stays: as the best GPH ever, as the zone's rate, as the farm a gold goal says to go to. The player may not notice for weeks.

So Kezan tells an auction house value that the evidence at hand speaks against, and asks the player to check it.

The rules live in the session core (`Core/PriceDoubt.lua`, `Core/Valuation.lua`) and are tested with busted.

## When a value is doubtful

What Kezan knows of an item, the stronger first:

1. **The player's own earlier values.** The auction house values the item had in the latest 10 stopped sessions, of any character, that hold one. With 2 or more of them, a value is doubtful when it is more than 10 times the highest and is 1g a unit or more. A price the player accepted counts as such a value, alone.
2. **Its vendor value**, when there is nothing earlier to go by. A value is doubtful when it is more than 10,000 times that and is 10g a unit or more.

An item with neither, such as a pet no merchant buys, is never doubted.

It is far worse to nag about a true price than to miss an odd one: a player told twice that their Black Lotus is suspect stops reading the warning. So the limits are wide. A Black Lotus sells for about 1,200 times its vendor value, and the dearest recipes and pets for up to about 4,000 times theirs; a jump of ten times over everything seen before is no market's swing. In the one real history these limits were tried on, no value comes near either.

A value that is itself doubtful is none to go by later, so an absurd listing that stays up doesn't become the usual.

## When a session is

An odd price on one item of many says little of the session. A session is doubtful when its doubtful items together make a quarter of its total or more. Only then is anything asked, and only then does it have consequences.

## What follows

- Nothing is changed. The item keeps its value and the session its figures: Kezan can't know the true price, and a figure that silently differs from the price addon's would be worse than the odd one.
- The player sees "Check price" on the item in the session, with the reason in its tooltip, one line in the session's detail, one in the chat when it stops, and a count in the line that says how the frame's number is priced.
- Until it is settled, the session sets no personal record, isn't a zone's best GPH, and is left out of the rates made of several sessions: a zone's GPH and net GPH, the usual a session is compared with (nor is it compared itself), the farming rate, a goal's recent rate, farms and weeks. The totals of what was looted and earned still count it. A zone with no other session keeps its rate, after the others.
- So are the rates of mobs, gathering nodes, bosses and dungeon runs: worth a kill, a node or a run, medians, the farm list's worth and place, the drop tables' values, the lines in a mob's tooltip. Kills, runs, drops and drop chances count every session, since a price says nothing of those. Where every session has a price to check, the rate counts them and its tooltip says so; an item only such sessions gave has no worth a kill while there are others.
- What Kezan learns for good learns nothing from it: the crate rate skips a crate with a doubtful price in it, and a listing whose estimate is doubtful is kept without one, so that it isn't in the estimated against sold. Neither is made up for when the price is accepted.
- **Net worth counts the item at its vendor value** until the player accepts the price, and the item's tooltip says so. A snapshot is kept for 90 days and can't be put right later, and nothing in net worth asks about one item. This is the one figure that doesn't follow the price source.
- The alert for a valuable drop still comes, and says to check the price.
- Today's prices leave a doubtful price out: the item keeps its value from stop. A zone's Today covers the sessions its GPH does.
- **The player accepts the price** in the item's right-click menu. It is kept in `KezanDB.acceptedPrices`, `{ [itemID] = <copper> }`, for every character, and settles every session that held the item in doubt. The price is the item's AH value before a percent rule takes its share, which is what is judged.
- **Or gives the item a rule**, from the same menu. The running session follows at once. A stopped one keeps its values, as every rule leaves it (`Core/Repricing.lua`), until the player re-prices it.

An item's `doubt` ("earlier" or "vendor") is kept with its price detail, and `doubtful` with a stored session. A session re-priced since keeps `doubtful` with the item's value at stop too (`stopValues`), so that your values at stop, and a zone's biggest faller, go on leaving it out until the price is accepted. All are optional: a session stored before has none, and nothing in it is asked about.

The bag plan reads the same answer from `Valuation.routes`: an auction route has `doubt` when its price should be checked (ADR 0009).

No value is counted above the most money the game itself can hold (`Money.MAX_COPPER`), whatever a price addon says.

## What was considered

| Option | Why not |
|---|---|
| Leaving a doubtful value out of the total, or capping it | Kezan would be guessing the true price, and the figure would no longer follow from the price source |
| Asking the price addon for a second price | Each has its own, and most have one only. A player with two addons already sees when they differ |
| Doubting by the item's quality | A grey never takes an auction house value, and white and green items are the ones that sell for anything from a copper to hundreds of gold |
| A limit the player sets | One more number to understand before the first warning. The item's menu settles the one case at hand |
| Asking before the session's figures are shown | The session may be running, and the answer can wait |

## What it can get wrong

- A price that is absurd, but not by the limits, is missed: 8g for a cloth a merchant buys at 13c, looted for the first time.
- A true price that rose more than tenfold since the player last looted the item is asked about, once.
- Disenchant values are built from the materials' prices, and what a consumable costs from its own; neither is checked.
- Sessions stopped before version 0.8.0 were never checked. One of them with an absurd price keeps its record until the player re-prices it, and counts as an earlier value.
