# Kezan

An open-source gold-making addon for World of Warcraft: Forever. Terms are the gold-making and WoW terms used in the plan, the code and the issues. Extend this list when a new term settles.

## Terms

**Forever**:
World of Warcraft: Forever, Blizzard's level 60 Classic+ game launched on 4 November 2026, running the Mainline client (Interface 16001). Also called Camelot in the client's internals.

### Money

**copper**:
The smallest unit of money; 100 copper make a silver and 100 silver make a gold. All money in the code is whole copper.

**ledger**:
Every change of each character's money, whether or not a session runs, totalled per character, day and money category as income and spending, from the first day Kezan saw one; days more than 13 months back are folded into one total per month, which leaves today, 7 days, 30 days and all time unchanged. It is read for one character, for the characters of one faction (each faction has its own auction house), or for every character. It also keeps each character's money as last seen, with totals per faction kept apart.
_Avoid_: history (the stopped sessions)

**money category**:
Where a change of money came from or went: loot, merchant (vendor sales and purchases), repair, flight, auction (AH sales, deposits and purchases), mail (other mail money, postage and cash on delivery), quest, trade, training or other. Kezan finds it from what was open when the change came or what the player had just done (ADR 0006).
_Avoid_: source (said of price sources)

**net worth**:
What a character is worth: its gold plus the item value now of everything it holds in its bags, its bank and, where Kezan has them, its mail's items (from Syndicator), its AH listings still up and its auctions that ended, plus the gold its mail held the last time Kezan saw its mailbox open, sales' money included, less what was taken since, for as long as a mail lasts, 30 days. An item with a doubtful price counts at its vendor value until the player accepts the price. An auction that ended counts at its item value until Kezan sees its mail; from then on the mail counts instead, a sale's money as mail gold and units that came back as items (units lost track of count nowhere). The Net worth section shows it per character, totalled per faction and overall; an account bank, where the game has one, counts in the overall total only. Once a day Kezan keeps a snapshot of each character's net worth and gold (mail gold included), for 90 days, and of the items it holds with their values, for 31 days, to show its change over 7 and 30 days. A snapshot notes which groups Kezan knew then (bags, bank, mail, listings, ended auctions, mail gold) and which it knew for the first time; what was first seen since is no gain and is left out of the change, which then says so. A snapshot kept before they were noted can't tell, and a change from it says that too. A change splits into gold (gold now less gold then) and goods (the rest: what the items held are worth now against then), and of the goods, price moves; the rest of the goods are new goods, items sold off included. A change read from a snapshot without its items, one older than 31 days or kept before items were, is not split. A faction's total, or the overall one, splits only when every character in it with a change can. A character the player left out of net worth, as one deleted or renamed, counts in none of it, nor in a goal's gold of all characters, and gets no snapshot, until the player brings it back or logs in to it; its ledger totals stay.
_Avoid_: wealth, total gold

**price moves**:
Of a change of net worth, the part of the goods that came from item values moving rather than from goods gained or lost: for each item a character held both then and now, its units then times how its value per unit changed.
_Avoid_: market change, inflation

**inventory snapshot**:
What one of a character's groups, its bags or its bank, held when Kezan last saw it: each item ID with its count and how many are bound, and when it was seen. Kezan reads the bags at every change but the bank only while it is open, so a bank snapshot can be days old. Item values are not kept with it; for a character Syndicator knows, Syndicator's data takes its place.

**damaged record**:
A record of the saved data that Kezan can't read, such as a session without its items. Checked at each login and set aside in the saved data (`KezanDB.unreadable`), never deleted; it counts in no figure.
_Avoid_: corrupt session, set aside (alone, said of a session the player set aside)

**other gold**:
What quests brought and what trades brought less what was given, while a session ran. Shown beside the session's figures and in none of them, as it was not farmed.
_Avoid_: income (the ledger's), raw gold

**character key**:
The id Kezan keeps a character's data under, found by its GUID, else by its full name (first name and surname). Once given it never changes, and the player sees the name instead (ADR 0008).
_Avoid_: character name

**income**:
Money a character gained, as the ledger counts it: every rise of its money, in any money category. Loot coin is the loot category's income; vendor sales and AH sales are income but never loot.
_Avoid_: raw gold, earnings

**spending**:
Money a character paid, as the ledger counts it: every fall of its money, such as purchases, repairs, flights, AH deposits, postage and training. Buying back an item sold to a vendor is none: it takes its sale off the day's income, as giving a purchase back to the vendor takes it off the day's spending, so that both cancel out. A session counts only the vendor purchases, repairs and flights paid while it runs, totalled per money category, less what the player left out of it; a raid night that auto-start paused on leaving the raid counts them too while it can still resume.
_Avoid_: cost, loss

**purchase left out**:
A vendor purchase made during a session that the player left out of its costs, such as a mount bought on the way: it stays listed under the session's spending, but no figure counts it, nor a record or a gold goal, until the player puts it back. Units of it used up in the session still count 0 among the consumables, as every unit bought in the session does, and their tooltip says so. A session keeps its 8 largest purchases apart to choose from. The ledger counts it as any other.
_Avoid_: excluded purchase, ignored purchase

### Sessions

**session**:
One farming run of one character, started and stopped by the player, or by raid night auto-start. A session counts the loot that arrives while it is running. Each character has at most one current session, running or paused, until the player stops it, which keeps it in the history, or discards it; and at most one more that is set aside.

**set aside**:
Said of a session put away so that another can be the current one: with `/kz aside`, or by entering a raid with raid night auto-start on, or a five-player dungeon with the setting for it on. It counts nothing until it is brought back, and it has not stopped, so it isn't in the history. One per character, kept across reloads and logouts. Mobs, nodes, dungeon runs, item pages, sales tied to loot and goals count it as they do the current session (ADR 0011).
_Avoid_: parked, suspended, background session, paused (it can have been running)

**bring back**:
Make the session set aside current again, in the state it was in, with `/kz back`. A session current by then stops and is kept in the history. One set aside for a dungeon comes back by itself when the player leaves the dungeon alive.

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
A drop looted while a session runs whose value, its quantity times its item value, is at least the threshold the player sets (10 gold by default). Kezan plays a sound and shows a message naming it, unless the player turned the alert off. A drop whose item hasn't loaded yet waits up to 10 seconds for its value; if the value still isn't known by then, it doesn't alert.

**opened item**:
An item that turns into loot when used: a clam, a lockbox, or an item being disenchanted. Its contents take its place in the session.
_Avoid_: container (when disenchanting is meant too)

**kill**:
A mob whose corpse the player loots while a session runs, counted once per corpse however often it is opened again, skinned or looted. Kezan reads no combat log, so a mob whose corpse holds nothing, or that someone else loots, is no kill; nor is a Pick Pocket, nor a corpse the player only skins. Inside instances the game can hide which mob a corpse was: its loot counts, no kill does, and the session detail says how many loot windows that was, except on a raid night.
_Avoid_: death (a mob can die without being a kill)

**node**:
A gathering node the player loots while a session runs, such as a herb, a vein or a chest, counted once per node however often it is opened. A node is never a kill, and a fishing window is neither: its loot is the fishing income source. Kinds of node are told apart by object ID and named by the item each gave most units of.

**value per kill**:
What a session's kills were worth each: the item value of the loot and the coin that came from the corpses killed, their skinning included, divided by the kills. Loot that came from no kill, such as a Pick Pocket's or a node's, is not in it. Unknown with no kills. Kept per mob too: the Mobs section totals each mob over the history and the current sessions, with the start zone where its value per kill was highest, and a mob's tooltip shows it, with the three items of its drop table worth most per kill.

**income source**:
Where a session's loot came from, by what opened its loot window: mob loot (a corpse counted as a kill), skinning, Pick Pocket, herbalism and mining (a node opened with Herb Gathering or Mining), other nodes (chests and other objects opened with no gathering cast) or fishing. What no source can be told for, such as won rolls, opened items' contents and windows whose source the game hid, is other; a hidden window opened by a Skinning, Herb Gathering, Mining or Pick Pocket cast still goes to that cast's source. A source is valued with the session's own item values, and its share is of the session's raw gold and looted item value, Reals left out. Sessions stored before sources were kept have none.
_Avoid_: price source, money category

**drop table**:
Of a mob, or a kind of node, over the history and the current sessions, for one character or all: each item it gave, by item ID, with its units per kill (or node), its chance per kill as "1 in N", N being its kills over the corpses that gave the item at least once, its mark and its value per kill. An item opened since, such as a clam, keeps its units and corpses but counts only the units kept in its value. A session stored before Kezan counted corpses counts the item's units instead, at most its kills, and the chance reads "~1 in N".
_Avoid_: loot table (the game's own)

**mark**:
How far to trust a drop table's chance, by the corpses or nodes that gave the item: Rough under 5, Fair under 20, Solid from 20.
_Avoid_: confidence

**watched item**:
An item the player asked Kezan to watch with `/kz watch`, shared by all the player's characters. Kezan counts its dry streak while a session runs and says how lucky it is, at the player's own rate of the item, called rough while it rests on fewer than 5 drops, or a rate the player typed, such as 1 in 400. Its kills are those of its sources: the mobs whose drop tables hold it, and the bosses it dropped from (a drop credited to nothing, within three minutes of a boss kill). A boss that is both, by its corpse and by its kill, counts each kill once: the first corpse window with a new kill, or hidden window that can be a corpse's (one no cast or item opened), opened within three minutes of a boss kill decides it: a corpse window holding that one kill is the boss's corpse, while such a hidden window or a corpse window with several kills names none.
_Avoid_: tracked item

**dry streak**:
The kills of a watched item's sources since it last dropped. A streak the item ended counts the kill that dropped it, so "dropped after 61 kills" means on the 61st, and the longest streak is the most kills a drop took; a running streak counts the dry kills so far, so it passes the longest only once it reaches it. Its luck is how often a streak that long happens at its rate: about 1 streak in K, K being 1 over the chance of that many kills in a row without it. Under the average streak, the rate's N, it is said to be under the average instead.
_Avoid_: bad luck protection (the game's own)

**quarter hour**:
Fifteen minutes of a session's active time, counted from its start: 0–15 min, 15–30 min and on. A session keeps each quarter hour's active time, kills, corpses that gave an item and loot value. A mob's drop table groups them into the bands 0–15, 15–30, 30–60 and 60+ minutes, to tell whether drops fall off late in sessions; it counts corpses, not value.

**node yield**:
What a kind of node gives over the history and the current sessions, for one character or all: how many were opened, in how many sessions, value per node, and time per node and nodes per hour over the active time of the sessions that opened one, with its drop table per node.

**raw gold**:
Coin received as loot during a session: coin the player loots, and the player's share of coin split in a group.

**looted item value**:
The sum over a session's drops of quantity times item value.

**Reals**:
Tarnished Undermine Reals, Forever currency 3469, looted from dungeon bosses. The game gives no loot line for them, so a session counts the change of the character's Reals while it runs, those spent taken off; their value, net Reals times the value of a Real, is in its total. A Real gained within 120 seconds of a boss kill is that boss's. A crate bought with the session's Reals and opened in it counts its contents as loot.
_Avoid_: currency (said of every currency), tokens

**crate rate**:
What a Real is worth unless the player sets a value with `/kz real`: what the Damaged Undermine Supply Crates opened in sessions gave, item value and coin, over the 5 Reals each cost, crates with a doubtful price in them left out. The Session detail's Reals and `/kz real` say on how many crates it rests, and `/kz real reset` forgets those opened so far, to learn it afresh. With neither a crate rate nor a value set, a Real's value is unknown and Reals count 0.

**gold per hour (GPH)**:
(Raw gold + looted item value + the value of its Reals), the session's total, divided by its active time in hours. Gross: repairs, reagents and other spending are not subtracted; net GPH subtracts them. This and every other rate per hour of a session, kills an hour included, reads "—" until the session has a minute of active time: one coin in the first seconds would make it huge. Totals show at once.

**consumables used**:
Consumables and ammunition (items of the Consumable or Projectile class) used up from the bags while a session runs, such as potions drunk or arrows shot. Valued at their buying price or, as the player chooses, at their item value (the selling price), item rules first either way (a percent rule only at the selling price, as it says what the item sells for), kept per item like the session's drops, and frozen at stop. Units bought from a merchant during the session are used first and valued at 0, since their cost is already the session's spending; they are still listed, with how many were bought. Items sold, mailed, traded, posted, banked, handed in, opened or deleted are not used.

**net gold**:
A session's raw gold, looted item value and the value of its Reals, less its spending and the value of its consumables used. A consumable bought and used in the same session counts once, as spending. Can be below zero.
_Avoid_: profit

**costs**:
A session's spending and the value of its consumables used, together: Total less Costs is net gold. The GPH frame and the session detail show them as one figure.
_Avoid_: spent (said of spending alone)

**net GPH**:
Net gold divided by the session's active time in hours. Of a start zone, the net gold of its sessions over their active time, sessions stored before spending was counted left out.

**net per kill**:
Value per kill less the session's costs shared over its kills; on a session detail, "34s per kill · 6s costs · 28s net". Of a mob in the Mobs section, its value per kill less each session's costs per kill, over the sessions that killed it.

**top drop**:
The most valuable single thing a session looted: the highest item value of one unit, however many of the item dropped.

**GPH without top drop (GPH w/o top drop)**:
GPH with the session's top drop, that one unit, left out, so that one lucky drop doesn't flatter it.

**recent rate**:
GPH over the last 10 minutes of a session's active time: the raw gold, looted item value and Reals received in that window, valued as GPH values them, divided by the active time in it. Paused time doesn't count. The GPH frame shows it as "Last 10 min"; the history doesn't keep it.
_Avoid_: current GPH

**session chart**:
The current session's net GPH along its active time, in the Session section and in the GPH frame's Live layout: each point is the 10 minutes of active time before it (from 2 hours on, a twelfth of the chart's time, so that a long session shows how its hours went), as in the recent rate, but with Reals counted and costs taken off, so that it can be read against your usual here, its dashed line. It starts after 3 minutes, and marks the uncommon or better items looted, 8 at most, the best by quality and then by worth. The history doesn't keep it.
_Avoid_: graph, timeline (the recent rate's record)

**farm list**:
The mobs the current session killed and the nodes it opened, each with its count and worth this session beside those of all time, its rank by worth among the player's mobs (or nodes) killed or opened 10 times or more, and the watched items that wait on it. The Live layout's Mobs & nodes tab shows it.

**XP per hour**:
The experience the player gains while a session runs, divided by its active time in hours, and the time to the next level at that rate. Shown only below the level cap; the history doesn't keep it.

**best GPH**:
Of a start zone's sessions, the highest GPH any one of them reached in 15 minutes of active time or more, the time a session needs to set a personal record; none when no session there lasted that long. A zone whose sessions last less than that in all is marked with a `*` and listed after the others by any rate.

**start zone**:
The zone a session started in, by the client's zone name; inside an instance, the instance. A session keeps it even when the player moves on; `/kz zone` corrects it, except a raid night's, which goes by its raid.

**history**:
Every stopped session, kept with its character and every item, its item values frozen at stop unless the player re-prices it. A discarded session is never in it, nor is one that lasted under a minute with nothing looted, spent, killed or noted and no quest or trade gold.

**raid night**:
A session played in a raid: one started inside a raid instance, started with `/kz start raid`, or marked as one by the player. It counts loot, spending and consumables used like any session, and its detail also shows its pulls, the player's deaths, the cost per boss and what the night cost in hours of the character's own farming: its costs over the character's farming rate at the night's end (or now, while it runs). Only a raid night keeps its pulls in the history. The Raids section lists stopped raid nights by raid week. An opt-in setting starts one on entering a raid from outside, and pauses it on leaving; going back into the same raid within 12 hours of leaving, in the same raid week, resumes it, and spending meanwhile, such as the repair after the raid, is its cost. Going back in later, or into another raid, stops it and starts a new one.
_Avoid_: raid session, raid run

**farming rate**:
A character's net GPH from farming: the net gold of its sessions that aren't raid nights and stopped in the 30 days up to a moment, over their active time. Sessions stored before spending was counted are left out. None when there are no such sessions or the rate is not above zero. A raid night's cost is put in hours of it.

**pull**:
One attempt at a boss, from the encounter's start to its end: a kill or a wipe, or unknown when its end wasn't seen. The deaths, spending and consumables used that happen during a pull are its own; the rest of a raid night's are between pulls. A boss's cost adds up its pulls.
_Avoid_: attempt, fight

**raid week**:
The days from one weekly reset to the next, as the game gives the reset. The Raids section totals raid nights per raid week, each night in the week it started.
_Avoid_: lockout (said of the instance's saved state)

**dungeon run**:
One copy of a five-player dungeon, from the first entry to the last exit, with what its session counted inside. It repeats the session's figures and never adds to them. Going back in goes on with the same run, until the game reports a reset, an hour passes outside, a boss already killed dies again, the player starts a new one by hand or the session stops (ADR 0010).
_Avoid_: instance, clear

**partial run**:
A dungeon run its session can't have seen whole: the session started, resumed or was paused inside it, the player logged out there, or a boss died twice in it with no entry between. Listed with a `*`, and left out of every median.

**between runs**:
What a session with dungeon runs counted outside them. The repairs paid there are shared evenly over the runs.

**full cycle**:
The active time from one dungeon run's entry to the next run's: the run, the way out, the reset and the way back. Where the session was set aside outside between them, that time counts by the clock, up to 10 minutes; after a longer break the run has none. Shown as the time with resets; a dungeon's net GPH is its median net gold over its median full cycle.

**this hour**:
The copies of a dungeon a character entered in the last 60 minutes, shown beside Blizzard's limit of 5. Never how many are left, as Blizzard hasn't said how it counts.

**your usual here**:
The median net GPH of the player's stopped sessions, of every character, that started in the same start zone before this one, each of 10 minutes of active time or more, raid nights and sessions with a doubtful price left out. Shown from 3 such sessions, and coloured from 5.
_Avoid_: average

**patch marker**:
A dated hotfix that changed what farms give, the first that of 17 December 2026. A session is on the side its start is on; one started on the day itself counts as before.

**session detail**:
Everything the history keeps of one stopped session: its figures, when it started and stopped, and every item by value, each with how it was priced. The current session has one too, shaped the same, that the Session section shows as it goes.
_Avoid_: summary

**discard**:
To end the current session without keeping it in the history, after the player confirms. Its loot, spending and consumables used are gone; item rules and the ledger are not the session's and stay as they are.
_Avoid_: delete (said of a stopped session)

**session note**:
A short text of at most 60 characters the player gives a session, such as what was farmed. Set on the current session or a stopped one; it goes into the history with the session at stop, and the history list shows and searches it.

**re-price**:
To value a stopped session's items, consumables used and Reals again at today's item values, settings and value of a Real: the item rules and every Item values setting as they are now (the price source, the AH cut, what stale prices do, how gear is valued, slow sellers and the price consumables used are valued at). Its figures follow; raw gold, spending and quantities never change. An item the client hasn't loaded, or gear valued at its disenchant value while one of its materials isn't loaded, keeps its item value, and Reals keep theirs while the value of a Real is unknown. The session detail says when it was re-priced. The first re-pricing keeps the item values and the Reals' value from stop, which estimated versus sold, today's prices and price history go on comparing with; a session re-priced before they were kept (milestone 3) has none, so its values at stop are unknown and those leave it out.
_Avoid_: refresh (said of the current session's values)

**today's prices**:
A stopped session's looted items valued at today's item values, beside their item values at stop, worked out whenever it is read and never saved. Raw gold counts the same then and now; Reals count at their value at stop then and at today's value of a Real now; an item whose facts haven't loaded, or gear valued at its disenchant value while a material's facts haven't, or Reals while the value of a Real is unknown, keep their value from stop. A session whose values at stop are unknown has none of its own, and counts in its zone's GPH at today's prices but not in the zone's faller and riser. The biggest faller is the item whose fall in value lost the session most, the biggest riser the one whose rise gained it most. The session detail shows it once the session's total moved 1% or more, and the Zones section gives each start zone's GPH at today's prices. The current session has none: its values are today's.
_Avoid_: current value (said of the running session)

**haul**:
A session's raw gold and looted item value, Reals left out, split into its safe share and the part that needs the AH.

**safe share**:
Of a haul, what a merchant pays: raw gold and the items valued at their vendor value. The rest needs the AH: AH and stale values, fixed prices and disenchant values; ignored and unpriced items count in neither. With TradeSkillMaster's sales per day, the days to sell are the units of the slowest item that needs the AH over its sales per day, disenchant values left out.
_Avoid_: guaranteed gold

**personal record**:
The best a character, or every character, has done, worked out from the history and never stored: best GPH and net GPH, overall and per start zone, most kills in a session, biggest top drop, longest session, best value per kill in a session (over sessions with 20 kills of it or more) of the 10 mobs killed most that have one, and each gold goal reached after its adding, with the time it took and the active time farmed meanwhile (raid nights left out of that time). A re-priced session counts with its figures as re-priced. A session under 15 minutes of active time sets none; on a tie, the first session keeps it. Stopping a session that beats a record its character set before says so, by 1% or more, at most three lines: a GPH and net GPH beaten together share one, and a zone's record gives way to the overall one.
_Avoid_: best (said of a zone's best GPH alone)

### Goals

**gold goal**:
A sum of gold the player saves toward, such as 1,000 g for epic riding, for one character or for all characters. Its progress is that character's gold as last seen, or every character's together, those left out of net worth aside. Once its progress first reaches the sum it is reached, and stays reached until the player removes it, even after the gold is spent. The frame can show one, the pinned goal.
_Avoid_: savings goal, target (said of the sum alone)

**ETA**:
How long a gold goal still takes: what is left of it over the recent net GPH of its character, or of every character for a goal of all characters. That is the running session's net GPH once it has run 10 minutes of active time, else the net gold of the sessions stopped in the last 30 days over their active time, 10 minutes at least together. It names the sessions and time it rests on. Raid nights are left out of both, as they are of the farming rate. There is none when that rate is zero or below, or when there is less than that to go by.

**goal plan**:
What a gold goal not yet reached still takes, worked out from the history and never stored: the hours each of its scope's three start zones of the highest net GPH over the last 30 days would take to make what is left (zones farmed 30 minutes or more, raid nights left out), and the weeks it takes at what the scope netted a week over the last 28 days, less what its raid nights cost a week. Each farm names the sessions and time it rests on. A week's share is over the 28 days, or the days since the scope's first session when that is sooner; in the first week after it, there is no week to go by yet, and the plan says so.
_Avoid_: ETA (the recent net GPH's estimate)

### Windows

**main window**:
Kezan's own window, opened from its minimap button, the addon compartment, the icon in the GPH frame's corner or `/kz`. A sidebar picks its sections, top to bottom: Session (the current session, live), Bag plan (what to do with what is in the bags), History (the history and each session detail), Zones (the history by start zone, and each zone page), Dungeons (the dungeon runs by dungeon), Mobs (the history by mob, and each mob's drop table), Nodes (node yields), Items (the item search and each item page), Raids (the raid nights by raid week), Sales (the AH postings and what they sold for), Ledger (income and spending by money category), Net worth (each character's net worth), Goals (the gold goals and their plans), Records (the personal records) and Item rules (the item rules).
_Avoid_: menu

**zone page**:
One start zone of the Zones section opened, over the same sessions as its row: its figures, its sessions, its best mobs and nodes, and its income by source.

**item page**:
Everything Kezan knows of one item ID, across every character: its value now, item rule, dry streak, who holds it, what drops it, what it sold for, its price history and the sessions that looted it. Versions of an item, as "of the Owl" and "of the Bear", share a page, each with its own value there.

**design**:
One of the four looks of Kezan's windows, chosen by the player: Strongbox, Vault, Account book and Goblin workshop. It decides colours, drawings and layout, never what is shown.
_Avoid_: theme, skin (the game's word for other things)

**GPH frame**:
Kezan's small movable window with the current session's figures and its Start, Pause, Resume and Stop buttons, shown or hidden with `/kz show` and `/kz hide`. Its rows are active time, raw gold and looted item value (behind a setting), Reals (behind a setting, while the session has any), total and GPH, then, each behind a setting, the recent rate (Last 10 min), GPH w/o top drop, costs and net GPH, XP per hour, the first watched item's dry streak (Watched), and the copies of a dungeon entered this hour; and, with no setting and in every layout, the session set aside, while there is one. A new save starts without raw gold, looted item value, the recent rate and GPH w/o top drop. Hovering a row says its amount in full and what it is. With no session the rows are left out, and it is no more than its title and Start; it grows downwards when a session starts. Under its title a line says how its number is priced (with no session, only when something is wrong with it), and at its foot the pinned gold goal shows. Its layout is Full, every row and the buttons; Live, the state and active time with small buttons over net GPH, the session chart, the farm list and the loot, with every row in the tooltip of its headline; or Compact, two lines (the state and active time with small buttons, and the total and GPH, or net GPH while costs are shown) with every row in its tooltip. Right-clicking it opens a menu that marks the current session as a raid night, sets it aside, or goes back to the one set aside. Kezan's icon in its top right corner opens or closes the main window on a left-click and opens the settings on a right-click.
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
The per-unit worth Kezan gives an item. Its item rule comes first; a realised rule takes its percent of the value the item would have without it. Without one: its vendor value if it is of poor quality or soulbound, otherwise its AH value net of the AH cut, falling back to its vendor value when the AH value is missing or, net of the cut, below it, as a merchant then pays more. A percent rule takes its percent of the AH value even then. A slow seller may take its vendor value instead. Tradable uncommon and rare armor and weapons may take their disenchant value or their vendor value instead, as the player chooses. Consumables used take their buying price unless the player chooses their item value.

**item rule**:
The player's overrule of how one item, by item ID, is valued: at its vendor value, at a fixed price the player gives, at a percent of its value (a realised rule), or ignored (worth zero but still listed). It changes item values from the moment it is set; stopped sessions keep theirs.
_Avoid_: override, filter

**realised rule**:
An item rule that values an item at a percent, from 1 to 100, of the value it would have without a rule, such as 83%: the share of Kezan's estimate it really sells for. The Sales section offers it once at least 3 units sold with an estimate have sold, on average, below their estimate without item rules, at what such a unit sold for over that estimate, unless the item has that rule already; `/kz value` sets any percent. Its item reads "Rule 83%".
_Avoid_: discount

**price history**:
An item's own values per unit at stop, from the latest 10 stopped sessions of any character that looted it, oldest first, doubtful prices left out until accepted. Item tooltips show its first and last value and the change between them, once 2 sessions hold the item. Worked out when read, never saved.
_Avoid_: price trend (said of a price addon's data)

**AH cut**:
The share of a sale the auction house keeps: none, 5% at a faction auction house or 15% at Blackwater, as the player chooses. A new save starts with 5%; one made before that has none until the player chooses. AH values are taken net of it, except at the buying price; vendor values and fixed prices are not.
_Avoid_: AH fee, deposit

**stale price**:
An AH value last seen more than 3 days ago, or of unknown age. A price source that can't tell ages at all, such as TradeSkillMaster or Goldwright, gives no stale prices; nor does AuctionMaster's market price, though the lowest price it gives when it has no market price can be stale. The bag plan counts a price from such a source as of unknown age, and says so; the full-bags line may still name a stack to auction or disenchant at one. A stale price is used, or, if the player chooses, gives way to the vendor value when the item has one.

**doubtful price**:
An AH value that what Kezan knows of the item speaks against, as one absurd listing gives: over 10 times the highest of its AH values in the player's earlier sessions, or, with none to go by, over 10,000 times its vendor value. The item keeps the value. A session a quarter or more of whose total is made of such items is itself doubtful: it says "Check price" on them, sets no personal record and counts in no rate made of several sessions, such as a zone's GPH, a goal's farms, or what a mob, a gathering node or a dungeon run is worth, until the player accepts the price, or gives the item a rule and re-prices the session (ADR 0012). A mob, node or dungeon with no other session keeps its rate and says so. Net worth counts the item at its vendor value meanwhile, and the crate rate and a listing's estimate take nothing from it. The bag plan answers such an item with Look and counts nothing for its auction. A stale price is another matter: it was true once.
_Avoid_: wrong price, fake price, outlier

**accepted price**:
A price the player said is true for an item, by its menu, for every character: its AH value, before a percent rule takes its share. Kezan doubts no value of the item up to 10 times it.
_Avoid_: confirmed price

**price detail**:
Why an item has its item value: how it was priced (AH, stale, vendor, fixed, ignored, unpriced or disenchant), the price source and age of its AH value, the item rule applied, whether it is a slow seller, was worth more to a merchant than on the AH or was taken at the buying price, whether that value is a doubtful price, whether the price source has no price for it though it can be sold on the AH, and its sale rate and sales per day. Kept with each item of a session and frozen at stop.

**sale rate**:
The share of an item's auctions that sell, from TradeSkillMaster's region data, read whatever the price source while TradeSkillMaster is loaded. Unknown when TradeSkillMaster is not loaded or has no data for the item; never shown for soulbound or bound items.
_Avoid_: sell-through (said of the player's own postings)

**sales per day**:
How many units of an item sell a day across the region, from TradeSkillMaster's region data, known and unknown as the sale rate is.

**buying price**:
What a consumable used costs to replace: its AH value with no AH cut taken off, since the buyer pays the whole price. The slow-seller rule doesn't apply, as how fast an item sells doesn't change what buying it costs; item rules come first, except a percent rule, which says what the item sells for and so doesn't apply here, and greys, soulbound items, stale prices and items with no AH value are valued as for the item value. Consumables used take it by default; the player can choose their item value instead.
_Avoid_: replacement cost, market price

**slow seller**:
A tradable item whose known sale rate is below the threshold the player sets (5% by default), under the opt-in setting "Value slow sellers at vendor value": it takes its vendor value instead of its AH value, when it has a vendor value. An item of unknown sale rate is never one, and an item rule comes first.

**disenchant value**:
The expected worth of disenchanting a tradable uncommon or rare piece of armor or a weapon: for each material the classic disenchant table gives at its item level, quality and class, its chance times its average quantity times its own item value. The player chooses whether such gear takes its AH value, its disenchant value, the higher of the two or its vendor value. A disenchant value of zero, when no material has a value, is never used.
_Avoid_: DE value

**unpriced item**:
An item with neither an AH value nor a vendor value. It counts at zero and is listed as unpriced, never dropped.

### Bags

**bag plan**:
What to do with each stack in the bags, one answer a stack with its reason: Auction, Disenchant, Vendor, Look (check it yourself), No price, Keep, or Loading while the game hasn't told. In doubt the answer is Look or No price, never Vendor. Soulbound gear is Look unless it is grey. Kezan advises and never acts on it (ADR 0009).
_Avoid_: item rule (it changes a value)

**keep list**:
The items the player always keeps, by item ID, shared by the player's characters. Apart from the item rules, as it changes no value.

**chance needed**:
How often an auction of an item has to sell for posting it to beat the best other way, given the deposit an unsold one loses at the duration judged. Beside it stands the chance to sell: the player's own finished auctions of the item, blended with its sale rate.

**finished auction**:
An auction of the player's that sold or expired, counted as one whatever its units. One of a commodity can sell in part: it is still one finished auction, of which the share of its units that sold counts as sold. One the player cancelled is not finished, whatever sold of it before.

### Selling

**posting**:
One post of an item at the auction house by the player, kept from the moment the auction house confirms it: its character, item, units, price per unit, deposit and when. A posting is tied to the sessions of its character that looted the item, oldest first, each giving at most what it looted and has not yet posted; the rest is unattributed (ADR 0007). Each session's share keeps its own count of units sold, expired and cancelled, worked out from the posting's: the units sold are the oldest sessions', then those expired, then those cancelled.
_Avoid_: listing (said of what is still up), auction (said of the auction house's own)

**listing**:
A posting with units neither sold nor back whose auction can still be up: until the end the owned auctions gave, else until its duration has run from when it was posted (2, 8 or 24 hours; 24 when the duration is unknown), and for an hour after a look that showed it still up past that end. Units of an auction the player cancelled are no listing. Counted in net worth.

**awaiting mail**:
Units of a posting whose auction is over, sold, expired or cancelled, and whose mail is not taken yet: once its time is up, from the moment the player cancels it, and, of a commodity's auction that came back, the units that didn't. Shown in the Sales section apart from the listings. Net worth counts them at their item value until Kezan sees their mail. Units whose mail Kezan sees is not there are lost track of instead.

**lost track of**:
Units of a posting whose auction is over and whose mail was taken where Kezan didn't see it: the whole mailbox, looked at 2 hours or more after the auction's end, shows none for them, or the end is more than 31 days ago. What became of them is unknown, so they are neither awaiting mail nor sold nor back. A mail that turns up after all still settles them. They stay tied to their session until the posting is folded away, 90 days after it was made, and are then free to be posted again (ADR 0007).

**sale**:
Units sold, counted once, when the player takes the money from the mailbox and it arrives, or its mail leaves the inbox, whichever Kezan sees first. A sale is matched to a posting by character, item name and price, to the copper. It can settle part of one, or, when one buyer took units of several, parts of each. Expired and cancelled auctions come back to a posting as units unsold. Where a mail fits several postings, it goes to the one all the evidence speaks for most, the mails and when each was first seen, the cancels and the owned auctions together, and moves when later evidence says otherwise (ADR 0007).
_Avoid_: income (the ledger's)

**realised value**:
What a sale brought: its sale price less the AH cut, the deposit given back left out. Per unit, it is what the Sales section compares with the item value at posting.
_Avoid_: profit, proceeds

**lost deposit**:
The part of a posting's deposit paid for units that expired or were cancelled, which the auction house keeps. Unknown when Kezan didn't see the deposit paid.

**sell-through**:
Of an item's units that left the auction house, the share that sold: units sold over units sold plus units expired. Cancelled units and units still listed are left out.

**estimated versus sold**:
A session's loot as its item values estimated it, beside what the units posted from it actually sold for: units posted, sold, expired, cancelled, still listed, awaiting mail and lost track of, the realised value of those sold and their estimate, worked out whenever it is read. The estimate is at the item values from stop, kept when the session is re-priced; for the running session, at its values now.

**outcome**:
What became of units of a session's loot other than by auction: vendored, traded, mailed to one of the player's own characters, sent away to anyone else, destroyed, used or disenchanted. It shares one tally with the postings, so no unit counts twice, and changes none of the session's figures (ADR 0007). Kept 90 days, then folded into the session's totals.

**still held**:
Units of a session's loot in the character's bags or its own bank as last seen, given to the newest sessions first.

**unaccounted**:
Units of a session's loot neither held nor known to have left: worn, crafted with, handed in, still in the mail, posted at auction and lost track of, in the account bank, which belongs to no one character, or gone before Kezan followed loot.
