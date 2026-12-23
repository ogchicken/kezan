# Sales are kept as postings and sales, tied to the sessions that looted them

A stopped session's estimate is checked against what its loot actually sold for. The ledger of ADR 0006 can't do it: it keeps totals per character, day and money category, and an auction house sale in it is only money in `auction`. So Kezan keeps a second, smaller record beside it, in `KezanDB.sales`, made on first use: the player's own postings and what became of each, sold, expired or cancelled. The ledger stays as it is. The rules live in the session core (`Core/Sales.lua`) and are tested with busted; `Game/Sales.lua` only tells it what the player did, and `UI/Sections/Sales.lua` shows it.

## Postings

A post at the auction house is seen from read-only hooks (`hooksecurefunc`) on `C_AuctionHouse.PostCommodity` and `PostItem`, and on `ConfirmPostCommodity` and `ConfirmPostItem`, which Blizzard's auction house UI calls when the player confirms a post it warned about. The hooks read the item from its bag slot before it leaves. A commodity's price is per unit; an item's is per auction, which holds a stack, so it is divided by the stack size. A hook sees a request, not a result, so a post is kept as a posting only when the auction house confirms it: `AUCTION_HOUSE_AUCTION_CREATED`, which Blizzard's documentation says is there for addons, or the deposit falling from the player's money at the auction house, whichever comes first. The fall is the posting's deposit; when the client can work out the deposit beforehand (`CalculateCommodityDeposit`, `CalculateItemDeposit`), only a fall within a silver of it counts. `AUCTION_HOUSE_POST_ERROR` drops the post, and a post nothing confirms within 30 seconds is dropped too.

A posting is tied to the sessions, stopped and current, of the same character that looted its item, by item ID, oldest session first. Each gives at most what it looted less what earlier postings took from it and did not get back; units that come back expired or cancelled are free to be posted again. What no session can give is unattributed: bought, crafted, or from before Kezan.

## Sales, expiries and cancellations

A sale counts when the player takes its money from the mailbox. Read-only hooks on `TakeInboxMoney` and `AutoLootMailItem` read the seller's invoice (`GetInboxInvoiceInfo`) while the mail is still in the inbox, the way the money context already does (ADR 0006): the item's name, units, sale price, buyout, deposit and AH cut. The take is only a request; the sale counts when the money arrives, a rise in the player's money equal to the mail's. Money can only be taken once, so this is the dedupe: however often a take is asked for, by the player or by an open-all addon that asks again before the server answers, a mail's money arrives once and its sale counts once. Two identical sales each bring their money, so each counts. Blizzard's Open All and the open-all addons call the same global functions, so the hooks see their takes too.

An invoice names its item but gives no item ID, and the client finds no item by name, so a sale is matched to a posting by character, item name and price per unit (the sale price or the buyout, within a copper a unit for rounding), the oldest posting first. A sale of fewer units than a posting holds settles part of it. A sale that matches no posting, such as one posted before Kezan or on another computer, is still listed, but settles nothing.

An expired or cancelled auction comes back as a mail with the item and no invoice. No structured field says which it is, so Kezan matches its subject against the client's own strings (`AUCTION_EXPIRED_MAIL_SUBJECT`, `AUCTION_REMOVED_MAIL_SUBJECT`), which are localised with the client, and reads the item ID from the attachment (`GetInboxItem`). Its units come back to open postings of that item when the player takes the item and the mail leaves the inbox (`MAIL_INBOX_UPDATE`): the oldest first, as amended on 16 December 2026 below. Taking an item moves no money, so the inbox is the proof here.

The client gives a mail no ID, its index shifts as mails go, and its days left stand still while the mailbox is open. So Kezan knows a mail by a signature of its subject, money, number of items and first item, never by its index alone, its days left or whether it was read. A take of the same mail at the same index with no change to the inbox in between is the same take and is ignored.

When Blizzard's Auctions tab or another addon has the client list the player's auctions (`OWNED_AUCTIONS_UPDATED`), the open postings still listed are marked as seen, by the auction IDs the auction house gave them, and keep when each ends where the client says (`timeLeftSeconds`). Kezan never asks for that list itself.

## Listings and mail awaited

A posting with units neither sold nor back is a listing only while its auction can still be up: until the end the owned auctions gave, else until its duration has run from when it was posted (2, 8 or 24 hours by the index the auction house was asked for, 24 when unknown). A look at the owned auctions before that end changes nothing; one that shows the auction still up a minute or more after it means that the end isn't known, and the posting stays a listing for an hour from that look. After that it is awaiting mail: its auction has ended, sold, expired or cancelled, and its mail has not been taken. The units of an auction the player cancelled await mail from the cancel on, while the posting's other auctions stay listed, unless the owned auctions still show it more than 30 seconds later. So no unit is both. Listings count in net worth; postings awaiting mail do not, since what they became is in the mail, which Syndicator may already count, and a sale Kezan missed would otherwise stay in net worth until the posting is pruned. The Sales section shows the two apart.

## Session figures

A session's figures are worked out when asked, never frozen: units listed, sold, expired, cancelled and still listed; the money its units sold brought, net of the AH cut; and the estimate of those units, at the item values frozen when the session stopped. Re-pricing a session changes its item values, so the first re-pricing keeps the values from stop beside them (`stopValues`, by item ID), and the estimate goes on reading those. The running session's figures read its item values now; the Session section shows them as its loot sells.

Each share of a posting keeps its own counters, units sold, expired and cancelled and the money received, added to when each sale or return is recorded: the oldest share with units still out first, the unattributed units last, and a sale's money split between shares by units. So a partial sale settles the oldest session's units first, and what was recorded stays where it was: a return recorded before a later sale of the same posting is not moved onto another share by it. Postings saved before shares kept counters are given them once, as their totals were then read, sold first, then expired, then cancelled, in share order. Deposits are not taken off: the ledger already counts them as auction house spending, and a sale gives its deposit back.

Postings settled, and postings made, more than 90 days ago are folded into an archive that keeps their counts per session and per item, by name, as before 0.6.0, and since then by item ID too, so that the item pages of two items of one name each count their own (what was folded by name alone before is shown on both, as either's), and per item the duration and deposits last posted for, so the figures and the bag plan's advice (ADR 0009) outlive them; the activity list keeps 90 days.

## What Kezan does not do

It does not scan the auction house, post, cancel, buy, query the owned auctions or open a mail to read it. It reads no other addon's sales records: none of the price addons offers one through a public API (ADR 0001).

## Considered options

- **Per-change entries in the ledger.** Rejected: ADR 0006 keeps the ledger to totals, and a sale needs its item, units and price, which a money change does not carry.
- **Keying a sale by its mail's days left.** Rejected: the value stands still while the mailbox is open, so every invoice still there after a while looks new and counts again. Another Forever tracker counted sales twice this way until it changed.
- **Counting a sale when its invoice leaves the inbox.** Not needed for sales: the money is surer proof, and comes on its own. Kept for returned items, which bring no money.
- **Asking the auction house for the owned auctions, or the player to switch tracking on per session.** Rejected: Kezan stays passive, and a switch that resets on reload loses postings.

## What it can get wrong

- A post made while Kezan is not loaded, or on another computer, is never seen; its sale is listed but settles nothing.
- An item post that makes several auctions (a multisell) is kept as one posting of every unit even if the client stops part way.
- Two items with the same name and price, such as two pieces of gear with the same random suffix, can settle each other's postings.
- An invoice the client won't give at the take is looked for among the invoices it gave since the mailbox opened; failing that, the sale is not seen.
- A sale whose money arrives more than 30 seconds after the take, or together with other money in one change, is not counted.
- A returned mail is counted by the inbox; a mail of the same signature that arrives just as one is taken can delay it until the next change.
- A sale on another character, of loot from this one, is not tied to its session: postings tie only to the poster's sessions.
- A deleted session keeps its shares in the postings; they count for nothing.
- A posting whose mail is taken while Kezan is not loaded, or whose sale Kezan misses, awaits mail until it is pruned, 90 days after it was posted; its units are then lost track of (amendment of 16 December 2026).
- The hours of each duration index are those Forever's auction house offers (2, 8 and 24); a client that gives other durations is corrected only when the owned auctions are listed.

## Amendment, 16 December 2026: which posting a return goes to

A return given to the oldest open posting goes wrong when the mailbox is emptied in another order than the auctions ended: an undercut repost that expired, taken before the older posting's sale money, settled the older posting, so its sale then matched nothing, and the repost awaited mail for 90 days. Cancelling the newer of two postings did the same. So:

- An expired mail goes first to the open postings whose auction has ended (by the end the owned auctions gave, else by its duration), the one that ended last first, taking none of their units pending a cancel, and only then to the other open postings, oldest first.
- A cancelled mail goes first to the postings the player asked to cancel an auction of, by the auction ID the auction house gave the posting (`Sales:auctionCancelled`, called from a read-only hook on `C_AuctionHouse.CancelAuction` in Game/Sales.lua; a cancel made while Kezan wasn't loaded is not named, and its cancellation is a guess), and only then to the other open postings, oldest first. A posting counts the units of the auctions cancelled (its units over the auctions its post made) and takes no more than those first; of two postings with a cancel pending, the one with as many units pending as the mail still holds at the take goes first, and a posting of one auction with fewer pending than that is passed over, since its cancel comes back in one mail; each cancelled return it is given so uses as many up, so a posting whose cancelled auction has come back, in one take or several, no longer takes the next cancellation. A posting of one auction, as a commodity's, comes back in one mail, so no more of its units stay named than that mail still holds: units that sold before the cancel never come back.
- Every return is a guess but a cancellation given to the one posting with a cancel pending: with two pending, the mail may be either's. The posting keeps a guess, with what each session's share took. A sale that finds no open posting at its price, where a posting at its price holds a guessed return, moves that return to another open posting of the item made before the return was taken (a return moved twice keeps that time), in the order it had then, and settles the posting it fits; a moved return stays a guess. An item's auction sells whole or not at all, so such a sale settles a posting's units pending a cancel only after moving its guesses. What was recorded moves whole: each share gives back the units it took. A session given its units back this way may have had them posted again since; what its postings then hold beyond what it looted comes off the open units of its newest postings, which become unattributed, so a session is never tied to more units than it looted.

The items of an auction that came back are taken one attachment at a time, each known by the mail's subject, its item and its count, and each counts once that attachment has left the inbox: a take that leaves part of a mail behind, as when the bags are full, counts only what left. The takes of one loot of a mail say the mail's units of the item and name the loot, and each is read as the mail holding what that loot had not yet recorded, whichever stack left first. The inbox count is corrected too: when a returned mail is recorded, a later take of the same signature counts from one fewer only if it was made while that mail was still in the inbox (its count then at least the recorded take's). Two identical mails taken in one inbox update, the second after the first had left, both count.

A posting pruned while still open, 90 days after it was posted, has its open units lost track of: the archive reads every unit neither sold nor back as lost (worked out from its counts, so archives saved before read the same), never as still listed, and they are free to be posted again from their session.

What it can still get wrong:

- With no cancel seen and several postings of an item open, a cancellation, or an expiry of a posting whose end Kezan doesn't know, may go to the wrong posting until a sale moves it; one that no sale contradicts stays where it went.
- A sale that matches no posting Kezan saw, such as one posted before Kezan, can move a guessed return when another posting of the item is open.
- With two postings of an item cancelled, a cancelled mail may be either's: it goes by the units each has pending, a guess that only a later sale can move. When one of them is a commodity some of which sold before the cancel, and the other's cancel was not seen, the other's mail can be taken for sure as the commodity's; the commodity's sale then matches nothing, and the other awaits its mail.

## Amendment, 22 December 2026: the durations are 2, 8 and 24 hours

This ADR was written with the durations 12, 24 and 48 hours. Forever's auction house offers 2, 8 and 24: its client's texts for the three choices say so. A posting without an end from the owned auctions stayed a listing for up to a day after its auction had ended, and counted in net worth meanwhile. A posting keeps the duration's index, not its hours, so the postings already saved read right with no change to them.

## Amendment, 22 December 2026: one tally with what else became of the loot

Kezan now keeps what else became of a session's loot (`Core/Outcomes.lua`): sold to a merchant, traded, mailed, destroyed, used or disenchanted. With two records of units leaving, one unit could count in both: ten cloth vendored, ten more bought and posted, and the session that looted the first ten would read as twenty gone. So the two share one tally for each session and item:

- `Sales.allot` ties units to sessions for both, oldest session first, each up to what it looted less what both records already hold: `Sales:unitsTaken`, the units posted that have not come back, and `Outcomes:unitsGone`. A posting made after some of the loot was vendored therefore takes fewer units from that session than it did before, and the rest of it is unattributed.
- A guessed return that a sale moves gives a session its units again. What the session then holds beyond its loot, what else became of it counted, comes off its postings' open units, as before.
- Units mailed to another of the player's characters may come back. When a character posts, sells or uses more of an item than its sessions have left, the units it mailed are taken to be here again, and are taken off that record first.

The Sales section's own figures go by postings, not by shares, so none of them changes. Neither does a session's value, total or GPH: vendored or destroyed loot was still looted.

An item counts as gone only once the bags hold fewer of it. What the player did, a right click at a merchant or a trade accepted, is a hint (`Core/Departures.lua`), and a hint the bags don't bear out within its time is dropped. So is that of an acceptance taken back, a cancelled trade or a mail the game says failed. The server answers in the order things were done, but one bag update can hold several answers and nothing names a refusal, so a fall goes to the hints whose units add up to it. Of one kind, those done first count: whatever was refused, and however the answers were gathered, every later answer then still finds its own. Of several kinds, a deletion or a disenchanting comes first, as neither can be refused, then the last thing done: a deletion outranks a sale that a merchant refused just before. A buyback in the same update as a sale is reckoned against it. A fall in the bags that no hint explains is recorded nowhere: the session's detail shows those units as still held, when the bags or the bank have them, or as unaccounted.

The account bank's units belong to every character, so to none: were each character's sessions to count them, one unit would be held twice. They are left unaccounted, with a note of how many the account bank may hold. Net worth and an item's page give the account bank a line of its own for the same reason.

Records are kept 90 days, then folded into their sessions' totals, as postings are.

Considered and rejected:

- **Reading the vendor sale from the money received.** One change of money can be a whole bag of junk, and says nothing of which items.
- **Guessing what became of unaccounted units.** Worn, crafted with, handed in and sold on another character all look the same from the bags. Kezan says it doesn't know.

What it can get wrong:

- Units bought or crafted are the same as units looted: when the player has both, the looted ones are taken to leave first.
- Two things done to one item within one bag update, such as a stack sold and another bought back, are seen as their difference. When that is nothing, neither is recorded.
- Before a sale is answered, a deletion and something else done after it can add up to its units. They are then taken to be what left, and that sale is missing.
- A sale the merchant refused waits half a minute. An item that leaves in that time by a way nothing tells of, such as one worn, can be recorded as sold.
- Loot mailed to another character and sold there stays mailed: that sale is another character's.

## Amendment, 22 December 2026: a session is named by its id

A share named its session by the character and the time the session was started. Two sessions started within one second had one name, and each showed what became of the other's loot. Setting a session aside (ADR 0011) made that easy to do.

A session now keeps an id: the second it was started, or the next free number when the character's last session already has that one. `KezanDB.sessionIds` keeps the last one given to each character, as a session discarded or deleted leaves its shares behind and its id must not come again. Shares, a stopped session's key and everything else that names a session go by it. A session stored without an id goes by its start time, which is what its shares were given, so nothing saved changes; and a version that knows no ids still finds the shares of every session that has a second to itself.

Such a version stores a session it stops without its id. So while a current session's id isn't the second it was started, `KezanDB.currentIds` keeps both beside it, and the next load of a version with ids gives a session stopped meanwhile its own back. What that version itself tied to the session's start stays with the other session of that second.
