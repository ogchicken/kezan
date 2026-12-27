# Sales are kept as postings and sales, tied to the sessions that looted them

A stopped session's estimate is checked against what its loot actually sold for. The ledger of ADR 0006 can't do it: it keeps totals per character, day and money category, and an auction house sale in it is only money in `auction`. So Kezan keeps a second, smaller record beside it, in `KezanDB.sales`, made on first use: the player's own postings and what became of each, sold, expired or cancelled. The ledger stays as it is. The rules live in the session core (`Core/Sales.lua`) and are tested with busted; `Game/Sales.lua` only tells it what the player did, and `UI/Sections/Sales.lua` shows it.

## Postings

A post at the auction house is seen from read-only hooks (`hooksecurefunc`) on `C_AuctionHouse.PostCommodity` and `PostItem`, and on `ConfirmPostCommodity` and `ConfirmPostItem`, which Blizzard's auction house UI calls when the player confirms a post it warned about. The hooks read the item from its bag slot before it leaves. A commodity's price is per unit; an item's is per auction, which holds a stack, so it is divided by the stack size, and the whole price of one auction is kept beside it, as the division rounds. A hook sees a request, not a result, so a post is kept as a posting only when the auction house confirms it: `AUCTION_HOUSE_AUCTION_CREATED`, which Blizzard's documentation says is there for addons, or the deposit falling from the player's money at the auction house, whichever comes first. The fall is the posting's deposit; when the client can work out the deposit beforehand (`CalculateCommodityDeposit`, `CalculateItemDeposit`), only a fall within a silver of it counts. The fall can be the deposits of several posts made one after the other, when it is what they were to cost together. `AUCTION_HOUSE_POST_ERROR` drops the post, and a post nothing confirms within 30 seconds is dropped too. A post the client warns about (`AUCTION_HOUSE_POST_WARNING`) is not made: `PostCommodity` and `PostItem` then return that they need a confirmation, which a hook can't see, and the event says it. Such a post waits for its Confirm call, and until then neither a new auction nor a deposit is taken for its own. The UI makes no call when the player dismisses the warning. The event names no post, and comes within the call or after it, so it is read as of the post asked for at the same moment, before or after, else of the last one asked for; an error the same.

A posting is tied to the sessions, stopped and current, of the same character that looted its item, by item ID, oldest session first. Each gives at most what it looted less what earlier postings took from it and did not get back; units that come back expired or cancelled are free to be posted again. What no session can give is unattributed: bought, crafted, or from before Kezan.

## Sales, expiries and cancellations

A sale counts when the player takes its money from the mailbox. Read-only hooks on `TakeInboxMoney` and `AutoLootMailItem` read the seller's invoice (`GetInboxInvoiceInfo`) while the mail is still in the inbox, the way the money context already does (ADR 0006): the item's name, units, sale price, buyout, deposit and AH cut. Blizzard's Open All and the open-all addons call the same global functions, so the hooks see their takes too. The take is only a request, which can fail and can be made twice before the server answers. Two things prove it, whichever comes first, and it counts once with the first (`Core/Takes.lua`; the amendment of 23 December 2026 on takes says how):

- its money: a rise in the player's money of as much as the mail's, or as several mails' taken one after the other;
- the inbox: its mail left, or the mail's money is gone.

A take whose invoice the client doesn't give still waits, when the mail's subject says that it is a sale (`AUCTION_SOLD_MAIL_SUBJECT`). An invoice of that mail read before or after fills it in. Without one, the name comes from the subject, and the units are those that bring the mail's money at the price a posting of that name asked, when only one number of units does. Else the sale is listed with its money, its units said to be unknown, and settles nothing.

An invoice names its item but gives no item ID, and the client finds no item by name, so a sale is matched to a posting by character, item name and price (the invoice's buyout when it has one, else the sale price, as a bid can win an auction that has a buyout), to the copper; which of several, the amendment of 23 December 2026 says. A sale of fewer units than a posting holds settles part of it, and one of more units than one holds can be of several commodity postings at its price, as one buyer's units come in one mail. A sale that matches no posting, such as one posted before Kezan or on another computer, is still listed, but settles nothing.

An expired or cancelled auction comes back as a mail with the item and no invoice. No structured field says which it is, so Kezan matches its subject against the client's own strings (`AUCTION_EXPIRED_MAIL_SUBJECT`, `AUCTION_REMOVED_MAIL_SUBJECT`), which are localised with the client, and reads the item's ID and name from the attachment (`GetInboxItem`). The subject of a stack that came back has its count after the name, "Silk Cloth (20)" (`AUCTION_MAIL_ITEM_STACK`); where the attachment can't be read, the name is the subject's without that count. Returns kept by a version before 0.6.0 have the count in their names, and are shown without it. Its units come back to open postings of that item when the player takes the item and the mail leaves the inbox (`MAIL_INBOX_UPDATE`); which posting, the amendment of 23 December 2026 says. Taking an item moves no money, so the inbox is the only proof here.

The client gives a mail no ID, its index shifts as mails go, and its days left stand still while the mailbox is open. So Kezan knows a mail by a signature of its subject, money, number of items and first item, never by its index alone, its days left or whether it was read. A take of the same mail at the same index with no change to the inbox in between is the same take and is ignored.

When Blizzard's Auctions tab or another addon has the client list the player's auctions (`OWNED_AUCTIONS_UPDATED`), the open postings still listed are marked as seen, by the auction IDs the auction house gave them, and keep when each ends where the client says (`timeLeftSeconds`). Kezan never asks for that list itself.

## Listings and mail awaited

A posting with units neither sold nor back is a listing only while its auction can still be up: until the end the owned auctions gave, else until its duration has run from when it was posted (2, 8 or 24 hours by the index the auction house was asked for, 24 when unknown). A look at the owned auctions before that end changes nothing; one that shows the auction still up a minute or more after it means that the end isn't known, and the posting stays a listing for an hour from that look. After that it is awaiting mail: its auction has ended, sold, expired or cancelled, and its mail has not been taken. The units of an auction the player cancelled await mail from the cancel on, while the posting's other auctions stay listed, unless the owned auctions still show it more than 30 seconds later; and so do the units of a commodity's auction that its returned mail didn't hold, which sold, their money still to come. So no unit is both. Listings count in net worth; postings awaiting mail did not until 26 December 2026, when the last amendment changed it. The Sales section shows the two apart.

## Session figures

A session's figures are worked out when asked, never frozen: units listed, sold, expired, cancelled and still listed; the money its units sold brought, net of the AH cut; and the estimate of those units, at the item values frozen when the session stopped. Re-pricing a session changes its item values, so the first re-pricing keeps the values from stop beside them (`stopValues`, by item ID), and the estimate goes on reading those. The running session's figures read its item values now; the Session section shows them as its loot sells.

Each share of a posting keeps its own counters, units sold, expired and cancelled and the money received. They are worked out from the posting's counts whenever a mail is counted on it or taken off: the units sold are those of the oldest shares, then those that expired, then those cancelled, the unattributed units last, and the money is split between shares by units sold. So a partial sale settles the oldest session's units first, and a session's figures don't depend on which of a posting's mails was taken first (until 23 December 2026 each mail was added to the shares as it came, and they did). Postings saved before shares kept counters are given them once, the same way. Deposits are not taken off: the ledger already counts them as auction house spending, and a sale gives its deposit back.

Postings settled, and postings made, more than 90 days ago are folded into an archive that keeps their counts per session and per item, by name, as before 0.6.0, and since then by item ID too, so that the item pages of two items of one name each count their own (what was folded by name alone before is shown on both, as either's), and per item the duration and deposits last posted for, so the figures and the bag plan's advice (ADR 0009) outlive them; the activity list keeps 90 days.

## What Kezan does not do

It does not scan the auction house, post, cancel, buy, query the owned auctions or open a mail to read it. It reads no other addon's sales records: none of the price addons offers one through a public API (ADR 0001).

## Considered options

- **Per-change entries in the ledger.** Rejected: ADR 0006 keeps the ledger to totals, and a sale needs its item, units and price, which a money change does not carry.
- **Keying a sale by its mail's days left.** Rejected: the value stands still while the mailbox is open, so every invoice still there after a while looks new and counts again. Another Forever tracker counted sales twice this way until it changed.
- **Counting a sale by its money alone.** This was the rule until 23 December 2026: a rise equal to one mail's money, and nothing else. A real save of 0.5.0 showed that most of its sales were never recorded, though the ledger had their money.
- **Counting a sale by its mail alone.** A mailbox closed at once after the takes is not read again, but the money still comes.
- **Asking the auction house for the owned auctions, or the player to switch tracking on per session.** Rejected: Kezan stays passive, and a switch that resets on reload loses postings.

## What it can get wrong

- A post made while Kezan is not loaded, or on another computer, is never seen; its sale is listed but settles nothing.
- An item post that makes several auctions (a multisell) is kept as one posting of every unit even if the client stops part way.
- Two items with the same name and price, such as two pieces of gear with the same random suffix, can settle each other's postings.
- A sale whose invoice the client never gives can be listed with its units unknown.
- A sale is missed when neither proof comes: its money arrives together with other money, and the mailbox was closed before it showed that the mail left.
- Takes that wait are not kept over a reload. A sale taken just before one and proven just after it is missed, and its units are then lost track of.
- A returned mail is counted by the inbox; a mail of the same signature that arrives just as one is taken can delay it until the next change.
- A sale on another character, of loot from this one, is not tied to its session: postings tie only to the poster's sessions.
- A deleted session keeps its shares in the postings; they count for nothing.
- A posting whose mail is taken while Kezan is not loaded, or whose sale Kezan misses, awaits mail until Kezan sees the whole mailbox without it; its units are then lost track of (amendment of 23 December 2026 on takes).
- The hours of each duration index are those Forever's auction house offers (2, 8 and 24); a client that gives other durations is corrected only when the owned auctions are listed.

## Amendment, 16 December 2026: which posting a return goes to

A return given to the oldest open posting goes wrong when the mailbox is emptied in another order than the auctions ended: an undercut repost that expired, taken before the older posting's sale money, settled the older posting, so its sale then matched nothing, and the repost awaited mail for 90 days. Cancelling the newer of two postings did the same. The rules this amendment gave for it, one for each order found, are replaced by those of 23 December 2026.

The items of an auction that came back are taken one attachment at a time, each known by the mail's subject, its item and its count, and each counts once that attachment has left the inbox: a take that leaves part of a mail behind, as when the bags are full, counts only what left. The takes of one loot of a mail say the mail's units of the item and name the loot, and each is read as the mail holding what that loot had not yet recorded, whichever stack left first. The inbox count is corrected too: when a returned mail is recorded, a later take of the same signature counts from one fewer only if it was made while that mail was still in the inbox (its count then at least the recorded take's). Two identical mails taken in one inbox update, the second after the first had left, both count.

A posting pruned while still open, 90 days after it was posted, has its open units lost track of: the archive reads every unit neither sold nor back as lost (worked out from its counts, so archives saved before read the same), never as still listed, and they are free to be posted again from their session.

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

## Amendment, 23 December 2026: which posting a mail is of

No mail says which auction it was of, and mail is taken in any order, in parts and days late. Rules for one order after another each missed the next one. So Kezan keeps the evidence, and works out from all of it which posting each mail was of (`Core/Settling.lua`).

Each unit of a posting is in one state:

| State | What puts it there |
| --- | --- |
| Listed | The auction house confirmed the post, and nothing below says otherwise |
| Awaiting mail, cancelled | The player asked to cancel its auction, whose mail isn't taken. It stays so from the time of the cancel, also past the auction's end |
| Awaiting mail, coming back | It is in a returned mail taken in part |
| Awaiting mail, sold | A commodity's auction came back without it, so it sold, and its money isn't taken |
| Awaiting mail | Its auction's time is up, and nothing says what became of it |
| Sold, expired or cancelled | Its mail was taken |
| Lost track of | Its auction's time is up, and the mailbox shows no mail for it (the amendment on takes, below) |

The evidence is the mails taken, the cancels the player asked for (by auction ID, so that one asked for twice is one), the looks at the owned auctions, and each auction's end. It is kept with the posting (`mails`, `cancels`, `seenUp`, `seenBefore`), and time passing undoes none of it. When each mail in a character's inbox was first seen is kept too, until it is taken or gone (`KezanDB.sales.inbox`, `Core/Sightings.lua`): a mail seen before a posting was made is not of it, however late it is taken. A mail has no ID, so mails that say the same are counted, and the first seen is taken first. The rest of a mail taken in part goes by when it was begun. A look that shows an auction still up 30 seconds or more after its cancel says that the cancel failed; a cancelled mail counted for it then goes to another posting's cancel, when that is less against the evidence.

A mail is seated on a posting it can be of: of its character and item, at its price for a sale, with room for its units, made before the mail was first seen, and no more than 32 days before it was taken: an auction lasts a day at most and its mail thirty. When it can be of several, or of none unless others make way, the seating that goes least against the evidence is taken; `Core/Settling.lua` lists what goes against it, the worst first. In short:

- A posting whose auction was seen up, or was there to cancel, had no mail before that.
- A cancelled mail goes to a cancel the player asked for before the mail was seen, and a sale to units not cancelled. A sale can't take a posting from its cancelled mail; without that mail it can, as a cancel can fail.
- A return goes to the posting whose open units it equals. An item's auction sells and comes back whole, and a commodity's comes back once.
- A sale's price fits to the copper: for a commodity the unit price times the units sold, for a stack its whole buyout. For a posting kept before 0.6.0, whose stack price was only kept per unit and rounded, a price that rounds to it fits too, but an exact one comes first.
- A sale of units of several commodity postings is split over them, the oldest first, its money by units. No part of it is of an item's auction, which sells whole, so a part is marked as one (`isPart`); those counted by a version before 0.8.0 have no mark, and can still be moved to one. A single posting with room for all of it comes first. Once counted, its parts keep their sizes and can move one by one. A return is of one auction, so it is never split.
- An invoice's buyout, when above 0, says which auction it was of. A sale price below it was a winning bid. An auction posted for bids alone (`pricedBy`) is known by an invoice with no buyout and a price of its opening bid or more. Postings kept before 0.6.0 don't say whether their price was a bid.
- When the whole inbox, seen 2 hours or more after a posting's end, shows no mail of its item, a mail that comes later is not of that posting (`unseenAt`, the first such look). A mail within a minute of that look says nothing, as the inbox may still have been loading, nor does a look that shows a mail of the item, whose invoice may come later.
- A return goes to a posting of the name it gives, as two items can share an ID.
- Between equals a sale and a cancelled mail go to the oldest posting, and an expiry to the one that ended last. Kezan then compares the postings two by two and lets up to three mails change places, so that it doesn't matter which was taken first.

A mail holds 16 attachments. An auction of more stacks may come back in several mails; whether Forever sends it so is not known. So a further return of the same auction is allowed when one before it was full, as weak evidence: any posting of its own comes first. Among the auctions that ended, which the login line counts, it is one however many mails it came back in.

Every mail stays movable while its posting is kept, so a wrong guess is put right by the mail, cancel or look that contradicts it. Postings that all their mail has settled are looked at again when the others have no good place for a mail. The counts of finished auctions (ADR 0009) wait until a posting has no open unit, and are worked out when asked, so they follow. A mail that is moved takes its units off each session's share and puts them on the other posting's. A session given units back may have had them posted again since: what its postings then hold beyond what it looted comes off the open units of its newest postings, and goes to another session of the first posting that has units free, else becomes unattributed. So a session is never tied to more units than it looted.

Net worth seats the mails it last saw in the inbox the same way, on copies: their units are listed no more, though the postings count them only once they are taken.

Versions before 0.6.0 go on reading and writing the counts. What they kept of guesses and cancels (`guessedReturns`, `cancelUnits`, `cancelAskedAt`) is turned into the new evidence once at each load. Units counted with no mail kept stay where they are.

What the evidence can't tell, and what Kezan says then:

- Which of several postings a mail that fits each was of. The item's units and coin are right, and the totals are once all mail is taken. How many auctions finished, and which session's units sold, can be another posting's. In few cases it still goes by which mail was taken first: when three postings or more would have to change places at once, when units were posted again between two takes, or when a mail is of an auction Kezan never saw posted.
- What became of an auction before its mail is seen. One that sold is a listing until its time is up.
- Whether a mail not seen before it was taken had been there long. The mailbox must have been opened with Kezan loaded before the later posting was made.
- Which of two mails that say the same was seen first. As many as were there before keep their time, and the first is taken first.
- Which of several postings for bids alone a higher bid won. It fits each that asked for less.
- A cancel that failed. Its units await mail until the owned auctions show it again or its mail comes.
- Whose a cancelled mail is when Kezan didn't see its cancel, and another auction of the item sold whole although the player had asked to cancel it. The mail is taken for that auction's, whose sale then settles nothing: its units and coin leave the figures, and only Activity still lists it. A look at the whole inbox between the two, well after that auction's end and with no mail of the item, tells them apart.
- A cancel Kezan didn't see, or of a posting with no auction ID. Its units are listed until its mail is seen or its time is up.
- Whether a returned mail is a new one or the rest of one taken in part, when it holds as many units as that one has left. It is read as the rest, of the one last taken from when there are several; when the other is taken, both are right.
- Which posting with no auction ID an owned auction is. It goes by the item and the end, each auction to one posting.
- A mail of a posting Kezan never saw, at another's price. It can settle that posting, whose own mail then fits nothing.

A search has an end: a take, a look at the inbox, and a burst of either share one amount of work (`Settling.MOST_WORK`), however the evidence contradicts itself. A look at the owned auctions has as much, and can contradict the mails of many postings: it puts right a few of them (`Settling.SHARE_AGAIN` each), and later looks the others, as long as they show those auctions still up. A mail no posting of the item can have costs next to nothing. With many postings of one item at one price, each sold in part, and all their mail taken at once, it can miss the one seating in which every mail fits: in a trial of 680 such postings over 85 days none was left with units open, but in another, made when a quarter as much was tried, eight postings within two days whose 17 mails were taken late, a stack was counted on the wrong ones. A mail is then listed as a sale or a return and settles nothing, and a posting awaits mail until it is pruned.

Not used as evidence, as nothing shows yet that Forever's client can be relied on for it:

- of the owned auctions, one missing from them, one they show as sold, and the units a row holds;
- `AUCTION_CANCELED`;
- a mail's days left, which would say when it arrived if every auction mail is given the same time;
- the deposit an invoice gives back, against the posting's;
- the mail that tells of a sale whose money is still to come;
- the order of the inbox.

Considered and rejected:

- **One more rule for each order found.** Three reviews in a row found the next order.
- **Leaving a mail unmatched until it fits one posting alone.** Most sales of a player who reposts at one price would wait for weeks, and nothing says when to stop waiting.

## Amendment, 23 December 2026: what proves a take, and mail taken unseen

The first rule for sales, one rise in money equal to one mail's, lost most sales of a player who empties the mailbox at once: in a real save, the ledger had several times the auction income that the recorded sales bring. Either their money came as one, or no invoice could be read at the take. Which of the two it was isn't known, so the rules hold for both, and for either proof coming first.

**The money.** A rise is of the takes it adds up to: those the inbox has proven before others, as their money is sure to come; then one take alone, then several in a row, then any choice of them, when only one choice of amounts adds up to it. When none does, other money came with it, and the inbox decides.

**The inbox.** A take counts when fewer mails like its own are there than when it was asked. Mails alike are told apart by their number alone, so when one goes, every other take asked while it was there counts from one fewer; and when more come in, or move up in an inbox that shows only a part of the mail, from as many more.

Stacks alike can be of several returned mails, some taken in part. Which of the takes asked for has gone is then read from the units each mail still holds, as a mail that lost a stack holds that much less. Where those don't add up, or the inbox doesn't show every mail, it is the last asked for. When the bags were full, the rest of a mail can be asked for while the first takes of it still wait: a mail asked for is the one begun when the inbox, shown whole, holds no other with as many units as that has left.

**Never twice.** A take counted by one proof waits 30 seconds for the other, which then counts nothing. When a mail leaves whose money was counted for another of as much that is still there, that one is taken back. So a take that failed or was asked for twice counts once its mail is really taken. The game's own message that a mail failed (`MAIL_FAILED`) is not used: it doesn't say which.

The ledger's categories go the same way (ADR 0006): one change that is the money of several mails taken is split between them.

**Mail taken unseen.** A posting whose mail was taken where Kezan wasn't loaded, or missed, would await it for 90 days. Now its units are lost track of from the first look at the character's whole inbox, 2 hours or more after the auction's end, that shows no mail for them: a sale's money comes an hour after it sold. With no such look, they are from 31 days after the end, as a mail lasts 30. This is worked out when asked, from the last whole look (`KezanDB.sales.inbox`) and the first one well after the posting's end, kept with it (`unseenAt`), and no units are moved for it. So:

- the login line, the Sales section's awaiting mail and a session's figures leave them out, the last two saying how many are lost track of;
- net worth doesn't count them, as nothing says what they became;
- the bag plan's record of finished auctions leaves them out, as nothing says how they ended;
- what became of a session's loot has them unaccounted, never still held, so that no unit in the bags is two sessions';
- they stay tied to their session until the posting is pruned, as their mail can still turn up, and then settles the posting as ever.

A mail in the inbox that could be of several postings keeps as many units awaited as it holds, on the postings it can be of. A mail counted on a posting still up at the look could have been of one that was over, so as many of that one's units stay awaited.

**What is taken for granted about the game.** Read in its UI's source: the arguments and returns of `GetInboxInvoiceInfo`, `PostCommodity` and `PostItem`; that a sale's mail holds the sale price and the deposit less the AH cut; that Open All takes one mail after another; that an inbox shows at most 100 mails and the rest later; that a stack's count is in the subject. Seen in a real save: subjects with a count, and sales missing. Not seen, and to be checked in game (#83):

- that the money of several mails can come in one change;
- that an invoice can be missing at the take;
- that units of several postings, bought at once, come in one mail, and that postings at two prices come in two;
- that the invoice gives the buyout of an auction won on a bid, and none for one posted for bids alone;
- when the warning's event comes, within the post's call or after it;
- that a sale's money comes an hour late at the most, and that an auction that came back is in the mailbox within 2 hours of its end;
- that each auction that came back has a mail of its own;
- that the mails that didn't fit in the inbox come up in an update of their own, after those taken have gone.

Where one of these is otherwise, the rules still hold: they allow both, and prefer neither where they can't tell. But one mail at mixed prices would be a sale that settles nothing.

## Amendment, 26 December 2026: net worth counts what ended until its mail is seen

Net worth left out postings awaiting mail, so it fell by an auction's whole value the moment it ended and rose again when the player next opened the mailbox: by hundreds of gold for a day, and into the day's snapshot, though nothing was lost. A note in the tooltip was considered, but the snapshots and the change over 7 and 30 days would have stayed wrong.

Units whose auction is over now count at their item value, as they did while listed, until Kezan sees their mail; they are a group of their own, "Ended". No unit counts twice:

- once the inbox shows a mail for them, the mail counts instead: a sale's money as mail gold, a return as the items that wait in the mailbox;
- where Syndicator gives a character's mail, the items that came back are in its mail group, and Kezan adds none of its own;
- units lost track of count nowhere, as before.

What it can get wrong: a sold auction counts at the item's value until its mail is seen, not at what it brought, so net worth can move a little then. An auction whose mail was taken on another computer counts until Kezan next sees the whole mailbox, or for 31 days.
