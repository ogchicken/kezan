# Kezan

An open-source gold-making addon for World of Warcraft: Forever. Terms are the gold-making and WoW terms used in the plan, the code and the issues. Extend this list when a new term settles.

## Terms

**Forever**:
World of Warcraft: Forever, Blizzard's level 60 Classic+ game launched on 4 November 2026, running the Mainline client (Interface 16001). Also called Camelot in the client's internals.

### Money

**copper**:
The smallest unit of money; 100 copper make a silver and 100 silver make a gold. All money in the code is whole copper.

**ledger**:
Every change of each character's money, whether or not a session runs, totalled per character, day and money category as income and spending, from the first day Kezan saw one. It is read for one character, for the characters of one faction (each faction has its own auction house), or for every character. It also keeps each character's money as last seen, with totals per faction kept apart.
_Avoid_: history (the stopped sessions)

**money category**:
Where a change of money came from or went: loot, merchant (vendor sales and purchases), repair, flight, auction (AH sales, deposits and purchases), mail (other mail money, postage and cash on delivery), quest, trade, training or other. Kezan finds it from what was open when the change came or what the player had just done (ADR 0006).
_Avoid_: source (said of price sources)

**net worth**:
What a character is worth: its gold plus the item value now of everything it holds in its bags, its bank and, where Kezan has them, its mail (from Syndicator) and its AH listings still up (postings awaiting mail are left out: what they became is in the mail). The Net worth section shows it per character, totalled per faction and overall; an account bank, where the game has one, counts in the overall total only. Once a day Kezan keeps each character's net worth, for 90 days, to show its change over 7 and 30 days.
_Avoid_: wealth, total gold

**inventory snapshot**:
What one of a character's groups, its bags or its bank, held when Kezan last saw it: each item ID with its count and how many are bound, and when it was seen. Kezan reads the bags at every change but the bank only while it is open, so a bank snapshot can be days old. Item values are not kept with it; for a character Syndicator knows, Syndicator's data takes its place.

**income**:
Money a character gained, as the ledger counts it: every rise of its money, in any money category. Loot coin is the loot category's income; vendor sales and AH sales are income but never loot.
_Avoid_: raw gold, earnings

**spending**:
Money a character paid, as the ledger counts it: every fall of its money, such as purchases, repairs, flights, AH deposits, postage and training. A session counts only the vendor purchases, repairs and flights paid while it runs, totalled per money category; a raid night that auto-start paused on leaving the raid counts them too while it can still resume.
_Avoid_: cost, loss

### Sessions

**session**:
One farming run of one character, started and stopped by the player, or by raid night auto-start. A session counts the loot that arrives while it is running. Each character has at most one current session, running or paused, until the player stops it, which keeps it in the history, or discards it.

**paused**:
The state of a session that is not running but not yet stopped. Loot arriving while paused is not counted, and paused time is not active time. A session found after logging back in is paused, and so is a running session when the player goes AFK, if the player turned AFK auto-pause on; only the player resumes those. A raid night that auto-start paused on leaving the raid resumes when the player goes back in (see raid night).

**active time**:
A session's duration excluding paused time and time spent logged out.
_Avoid_: duration, elapsed time

**loot**:
Items and coin the player receives from a loot window: corpses, gathering nodes, skinning, fishing, containers and won rolls. Quest rewards, crafted items, purchases, mail, trades, sales and other players' loot are not loot.
_Avoid_: income, earnings

**drop**:
One item stack received as loot in one go, such as one Black Lotus or three Peacebloom.
_Avoid_: arrival, pickup

**valuable drop**:
A drop looted while a session runs whose value, its quantity times its item value, is at least the threshold the player sets (10 gold by default). Kezan plays a sound and shows a message naming it, unless the player turned the alert off.

**opened item**:
An item that turns into loot when used: a clam, a lockbox, or an item being disenchanted. Its contents take its place in the session.
_Avoid_: container (when disenchanting is meant too)

**kill**:
A mob whose corpse the player loots while a session runs, counted once per corpse however often it is opened again, skinned or looted. Kezan reads no combat log, so a mob whose corpse holds nothing, or that someone else loots, is no kill; nor is a Pick Pocket, nor a corpse the player only skins. Inside instances the game can hide which mob a corpse was: its loot counts, no kill does, and the session detail says how many loot windows that was, except on a raid night.
_Avoid_: death (a mob can die without being a kill)

**node**:
A gathering node the player loots while a session runs, such as a herb, a vein or a chest, counted once per node however often it is opened. A node is never a kill, and fishing is neither.

**value per kill**:
What a session's kills were worth each: the item value of the loot and the coin that came from the corpses killed, their skinning included, divided by the kills. Loot that came from no kill, such as a Pick Pocket's or a node's, is not in it. Unknown with no kills. Kept per mob too: the Mobs section totals each mob over the history and the current sessions, with the start zone where its value per kill was highest, and a mob's tooltip shows it.

**raw gold**:
Coin received as loot during a session: coin the player loots, and the player's share of coin split in a group.

**looted item value**:
The sum over a session's drops of quantity times item value.

**gold per hour (GPH)**:
(Raw gold + looted item value) divided by the session's active time in hours. Gross: repairs, reagents and other spending are not subtracted; net GPH subtracts them.

**consumables used**:
Consumables and ammunition (items of the Consumable or Projectile class) used up from the bags while a session runs, such as potions drunk or arrows shot. Valued at their buying price or, as the player chooses, at their item value (the selling price), item rules first either way, kept per item like the session's drops, and frozen at stop. Units bought from a merchant during the session are used first and valued at 0, since their cost is already the session's spending; they are still listed, with how many were bought. Items sold, mailed, traded, posted, banked, handed in, opened or deleted are not used.

**net gold**:
A session's raw gold and looted item value, less its spending and the value of its consumables used. A consumable bought and used in the same session counts once, as spending. Can be below zero.
_Avoid_: profit

**costs**:
A session's spending and the value of its consumables used, together: Total less Costs is net gold. The GPH frame and the session detail show them as one figure.
_Avoid_: spent (said of spending alone)

**net GPH**:
Net gold divided by the session's active time in hours.

**top drop**:
A session's single most valuable item: of its drops added up per item, the one with the highest quantity times item value.

**GPH without top drop (GPH w/o top drop)**:
GPH with the session's top drop left out, so that one lucky drop doesn't flatter it.

**recent rate**:
GPH over the last 10 minutes of a session's active time: the raw gold and looted item value received in that window, divided by the active time in it. Paused time doesn't count. The GPH frame shows it as "Last 10 min"; the history doesn't keep it.
_Avoid_: current GPH

**XP per hour**:
The experience the player gains while a session runs, divided by its active time in hours, and the time to the next level at that rate. Shown only below the level cap; the history doesn't keep it.

**best GPH**:
Of a start zone's sessions, the highest GPH any one of them reached.

**start zone**:
The zone a session started in, by the client's zone name; inside an instance, the instance. A session keeps it even when the player moves on.

**history**:
Every stopped session, kept with its character and every item, its item values frozen at stop unless the player re-prices it. A discarded session is never in it.

**raid night**:
A session played in a raid: one started inside a raid instance, started with `/kz start raid`, or marked as one by the player. It counts loot, spending and consumables used like any session, and its detail also shows its pulls, the player's deaths, the cost per boss and what the night cost in hours of the character's own farming: its costs over the character's farming rate at the night's end (or now, while it runs). Only a raid night keeps its pulls in the history. The Raids section lists stopped raid nights by raid week. An opt-in setting starts one on entering a raid from outside with no current session, and pauses it on leaving; going back into the same raid within 12 hours of leaving, in the same raid week, resumes it, and spending meanwhile, such as the repair after the raid, is its cost. Going back in later, or into another raid, stops it and starts a new one.
_Avoid_: raid session, raid run

**farming rate**:
A character's net GPH from farming: the net gold of its sessions that aren't raid nights and stopped in the 30 days up to a moment, over their active time. Sessions stored before spending was counted are left out. None when there are no such sessions or the rate is not above zero. A raid night's cost is put in hours of it.

**pull**:
One attempt at a boss, from the encounter's start to its end: a kill or a wipe, or unknown when its end wasn't seen. The deaths, spending and consumables used that happen during a pull are its own; the rest of a raid night's are between pulls. A boss's cost adds up its pulls.
_Avoid_: attempt, fight

**raid week**:
The days from one weekly reset to the next, as the game gives the reset. The Raids section totals raid nights per raid week, each night in the week it started.
_Avoid_: lockout (said of the instance's saved state)

**session detail**:
Everything the history keeps of one stopped session: its figures, when it started and stopped, and every item by value, each with how it was priced. The current session has one too, shaped the same, that the Session section shows as it goes.
_Avoid_: summary

**discard**:
To end the current session without keeping it in the history, after the player confirms. Its loot, spending and consumables used are gone; item rules and the ledger are not the session's and stay as they are.
_Avoid_: delete (said of a stopped session)

**session note**:
A short text of at most 60 characters the player gives a session, such as what was farmed. Set on the current session or a stopped one; it goes into the history with the session at stop, and the history list shows and searches it.

**re-price**:
To value a stopped session's items and consumables used again at today's item values and settings: the item rules and every Item values setting as they are now (the price source, the AH cut, what stale prices do, how gear is valued, slow sellers and the price consumables used are valued at). Its figures follow; raw gold, spending and quantities never change. The session detail says when it was re-priced. The first re-pricing keeps the item values from stop, which estimated versus sold goes on comparing with.
_Avoid_: refresh (said of the current session's values)

### Goals

**gold goal**:
A sum of gold the player saves toward, such as 1,000 g for epic riding, for one character or for all characters. Its progress is that character's gold as last seen, or every character's together. Once its progress first reaches the sum it is reached, and stays reached until the player removes it, even after the gold is spent. The frame can show one, the pinned goal.
_Avoid_: savings goal, target (said of the sum alone)

**ETA**:
How long a gold goal still takes: what is left of it over the recent net GPH of its character, or of every character for a goal of all characters. That is the running session's net GPH once it has run 10 minutes of active time, else the net gold of the sessions stopped in the last 30 days over their active time. Raid nights are left out of both, as they are of the farming rate. There is none when that rate is zero or below, or when there are no such sessions.

### Windows

**main window**:
Kezan's own window, opened from its minimap button, the addon compartment or `/kz open`. A sidebar picks its sections, top to bottom: Session (the current session, live), History (the history and each session detail), Zones (the history by start zone), Mobs (the history by mob), Raids (the raid nights by raid week), Sales (the AH postings and what they sold for), Ledger (income and spending by money category), Net worth (each character's net worth), Goals (the gold goals) and Item rules (the item rules).
_Avoid_: menu

**GPH frame**:
Kezan's small movable window with the current session's figures and its Start, Pause, Resume and Stop buttons, shown or hidden with `/kz show` and `/kz hide`. Its rows are active time, raw gold, looted item value, total and GPH, then, each behind a setting, the recent rate (Last 10 min), GPH w/o top drop, costs and net GPH, and XP per hour; under its title a line says how its number is priced, and at its foot the pinned gold goal shows. Its layout is Full, every row and the buttons, or Compact, two lines (the state and active time with small buttons, and the total and GPH, or net GPH while costs are shown) with every row in its tooltip. Right-clicking it marks the current session as a raid night.
_Avoid_: tracker window, HUD

### Items and prices

**soulbound**:
Bound to the player when looted, so the item cannot be sold on the auction house.
_Avoid_: BoP

**tradable**:
Not soulbound when looted. Includes items that bind when equipped.

**price source**:
Where AH values come from: a price addon Kezan reads through its public API, one of Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever and AuctionMaster. With no price source, every item takes its vendor value.
_Avoid_: calling the vendor value a price source

**TSM price string**:
The TradeSkillMaster custom price string, such as `DBMarket`, that gives an item its AH value when TradeSkillMaster is the price source. The player chooses it; `DBMarket` by default.

**AH value**:
An item's auction house price from a price source. Missing when the item has not been scanned.

**vendor value**:
The price a merchant pays for one unit of an item. Zero for items that cannot be sold. Not the price a merchant charges for it.

**item value**:
The per-unit worth Kezan gives an item. Its item rule comes first. Without one: its vendor value if it is of poor quality or soulbound, otherwise its AH value net of the AH cut, falling back to its vendor value when the AH value is missing. A slow seller may take its vendor value instead. Tradable uncommon and rare armor and weapons may take their disenchant value instead, as the player chooses. Consumables used take their buying price unless the player chooses their item value.

**item rule**:
The player's overrule of how one item, by item ID, is valued: at its vendor value, at a fixed price the player gives, or ignored (worth zero but still listed). It changes item values from the moment it is set; stopped sessions keep theirs.
_Avoid_: override, filter

**AH cut**:
The share of a sale the auction house keeps: none, 5% at a faction auction house or 15% at Blackwater, as the player chooses. AH values are taken net of it, except at the buying price; vendor values and fixed prices are not.
_Avoid_: AH fee, deposit

**stale price**:
An AH value last seen more than 3 days ago, or of unknown age. A price source that can't tell ages at all, such as TradeSkillMaster or Goldwright, gives no stale prices; nor does AuctionMaster's market price, though the lowest price it gives when it has no market price can be stale. A stale price is used, or, if the player chooses, gives way to the vendor value when the item has one.

**price detail**:
Why an item has its item value: how it was priced (AH, stale, vendor, fixed, ignored, unpriced or disenchant), the price source and age of its AH value, the item rule applied, whether it is a slow seller or was taken at the buying price, and its sale rate and sales per day. Kept with each item of a session and frozen at stop.

**sale rate**:
The share of an item's auctions that sell, from TradeSkillMaster's region data, read whatever the price source while TradeSkillMaster is loaded. Unknown when TradeSkillMaster is not loaded or has no data for the item; never shown for soulbound or bound items.
_Avoid_: sell-through (said of the player's own postings)

**sales per day**:
How many units of an item sell a day across the region, from TradeSkillMaster's region data, known and unknown as the sale rate is.

**buying price**:
What a consumable used costs to replace: its AH value with no AH cut taken off, since the buyer pays the whole price. The slow-seller rule doesn't apply, as how fast an item sells doesn't change what buying it costs; item rules come first, and greys, soulbound items, stale prices and items with no AH value are valued as for the item value. Consumables used take it by default; the player can choose their item value instead.
_Avoid_: replacement cost, market price

**slow seller**:
A tradable item whose known sale rate is below the threshold the player sets (5% by default), under the opt-in setting "Value slow sellers at vendor value": it takes its vendor value instead of its AH value, when it has a vendor value. An item of unknown sale rate is never one, and an item rule comes first.

**disenchant value**:
The expected worth of disenchanting a tradable uncommon or rare piece of armor or a weapon: for each material the classic disenchant table gives at its item level, quality and class, its chance times its average quantity times its own item value. The player chooses whether such gear takes its AH value, its disenchant value or the higher of the two. A disenchant value of zero, when no material has a value, is never used.
_Avoid_: DE value

**unpriced item**:
An item with neither an AH value nor a vendor value. It counts at zero and is listed as unpriced, never dropped.

### Selling

**posting**:
One post of an item at the auction house by the player, kept from the moment the auction house confirms it: its character, item, units, price per unit, deposit and when. A posting is tied to the sessions of its character that looted the item, oldest first, each giving at most what it looted and has not yet posted; the rest is unattributed (ADR 0007). Each session's share keeps its own count of units sold, expired and cancelled, added to as each is recorded, the oldest share with units still out first.
_Avoid_: listing (said of what is still up), auction (said of the auction house's own)

**listing**:
A posting with units neither sold nor back whose auction can still be up: until its duration has run from when it was posted (48 hours when the duration is unknown), or the end the owned auctions gave, or while they showed it within the last hour. Counted in net worth.

**awaiting mail**:
A posting with units neither sold nor back whose auction has ended: sold, expired or cancelled, its mail not taken yet. Shown in the Sales section apart from the listings, and left out of net worth.

**sale**:
Units of a posting sold, counted once, when the player takes the money from the mailbox and it arrives. A sale is matched to a posting by character, item name and price per unit, the oldest posting first, and can settle part of one. Expired and cancelled auctions come back to the posting as units unsold.
_Avoid_: income (the ledger's)

**realised value**:
What a sale brought: its sale price less the AH cut, the deposit given back left out. Per unit, it is what the Sales section compares with the item value at posting.
_Avoid_: profit, proceeds

**sell-through**:
Of an item's units that left the auction house, the share that sold: units sold over units sold plus units expired. Cancelled units and units still listed are left out.

**estimated versus sold**:
A session's loot as its item values estimated it, beside what the units posted from it actually sold for: units posted, sold, expired, cancelled and still listed, the realised value of those sold and their estimate, worked out whenever it is read. The estimate is at the item values from stop, kept when the session is re-priced; for the running session, at its values now.
