# Kezan

An open-source gold-making addon for World of Warcraft: Forever. While you farm it shows your gold per hour: what you loot, what that is worth, and what the session costs you. It says what to do with what is in your bags, and follows what became of your loot, up to what it sold for at the auction house. It also tells your dungeon runs apart, prices your raid nights, keeps a ledger and the net worth of every character, tracks your gold goals, and shows what each mob, node and zone has given you.

Item values follow your own item rules first, then a price addon when one is installed (Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever or AuctionMaster), then the vendor value. With Syndicator installed, net worth counts your other characters' bags, bank and mail too.

Kezan stays passive: it advises and never acts. It sells, moves, uses and deletes nothing, never scans, posts, cancels or buys at the auction house, and opens no mail. It reads what you do, what your price addon already knows and, while you have the mailbox open, the list of your mails: their subject, gold, items and days left. It sends a line to chat only when you type `/kz report`.

Kezan is named after the goblin homeland, seat of the trade cartels.

## Status

Version 0.6.0. [CHANGELOG.md](CHANGELOG.md) lists what each milestone brought, and [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md) the plan behind them.

- **Milestones 1 to 5** are done: the session tracker and its frame, the main window and history, price sources and the ledger, raid nights, sales and net worth, and insights from your own play. The owner reported the in-game checks of milestones 1 to 4 done (verification passes #28, #40 and #55). Milestone 5's pass, #79, was closed on 17 December 2026, on the owner's report that the testing so far looked good.
- **Milestone 6**, what to do with your loot (spec #82), is built, and **nothing in it has been checked in game yet**. Its checks are pending, listed in verification pass #83.

Anything found in game later is fixed in follow-up pull requests. The research behind the name and the target platform is in [research/](research/).

## For players

Kezan tells you how much gold a farming session earns per hour: the coin you loot plus what the items you loot are worth, and what is left after what the session costs you. Then it says what to do with that loot, and tells you what it actually sold for.

### Sessions

**A session.** Type `/kz start` where you farm, or press Start on the frame. Coin and items you loot from then on count; loot while the session is paused doesn't. Vendor purchases, repairs and flights paid while it runs, and the consumables and ammunition you use up, are its costs. `/kz stop` ends it, prints its figures one per line and opens its detail. `/kz discard` ends it without keeping it in the history, after asking. A session survives a reload, still running, and a logout, coming back paused. If you turn on AFK auto-pause in the settings, a running session pauses within a few seconds of your going AFK; you resume it yourself.

**Your usual here.** Once you have 3 earlier sessions of 10 minutes or more in a start zone, a session's detail and `/kz stop` say how its net GPH stands against their median, such as "+12% on your usual 54g here (9 sessions)". The sessions of all your characters count, raid nights don't. The line in the detail turns green or red from 5 earlier sessions on; with fewer it is a rough guide.

**Other gold.** Money from quests, and from trades less what you gave, shows as "quests 3g 20s · trades 15g (not in GPH)" in a session's detail, its copied text and `/kz stop`. You didn't farm it, so it is in no total.

**Notes.** `/kz note Felwood herbs` gives the session a short note (60 characters at most), and `/kz note` alone clears it. A note you are typing stays with its session, even if that one stops or is set aside meanwhile. You can also type one in the note box of any session's detail. The history shows each note under its start zone, and its filter box searches notes, start zones and characters.

**Kills and value per mob.** Each corpse you loot counts once as a kill of its mob, however often you open or skin it. Herbs, veins and chests count as nodes. A session shows its kills, kills per hour, value per kill and nodes, and lists each mob. Value per kill reads like "34s per kill · 6s costs · 28s net", the session's costs shared over its kills. A session that isn't a raid night also shows your deaths. Hover a mob to see what one kill of it has been worth over your sessions, and the three items it gives that are worth most per kill.

Kezan reads loot windows, not the combat log, so a mob whose corpse holds nothing, or that someone else loots, is no kill. Inside instances the game can hide which mob a corpse was: its loot still counts, and the detail says how many windows that was.

**Where the loot came from.** A session splits its loot into mob loot, skinning, Pick Pocket, herbalism, mining, chests and other nodes, and fishing. What Kezan can't place, such as won rolls and what opened items held, is Other. The Sources tab of a session's detail lists each source with its value, its share of the loot, its coin and its items' value; hover a row for its items. The copied session gets a line such as "Sources: mobs 41g · herbalism 23g · skinning 12g". A session stopped before version 0.5.0 has no Sources tab.

**Dry streaks.** Type `/kz watch` and shift-click an item, such as a pattern you farm for, and Kezan counts the kills since it last dropped, while a session runs. It counts kills of the mobs whose drop tables hold the item; if there are none, of the last mob or boss the session killed; and if there is none either, it starts at the first drop. It says which. Loot from no known source within three minutes of a boss kill is that boss's, so for a dungeon boss's drop it counts boss kills.

When the item drops, the chat says "[Pattern: Runecloth Bag] dropped after 61 kills (your rate 1 in 38)." Your rate comes from every character's sessions; add `1/400` after the item to use a rate of your own. The item's tooltip says "Kezan: dry for 61 kills · your rate 1 in 38 · about 1 streak in 5 lasts this long", and the frame's Watched row shows the first watched item. `/kz watch` alone lists the watched items with their longest streak, and `/kz unwatch` and the item stops watching one. All your characters share the list.

**Drops across session time.** The Over time tab of a session's detail has a row per quarter hour of active time, with its kills, GPH and Drops/100 kills: the corpses that gave any item, per 100 kills. A mob's drop table adds "Over session time": the same rate in the first 15 minutes of your sessions, 15–30, 30–60 and past 60 minutes, and a verdict: "fewer drops late in sessions", "more drops late in sessions", "no sign of a change" or "too few kills to tell". It counts corpses, not value, so a price move can't fake a decline. A session stopped before version 0.5.0 has no Over time tab.

**Raid nights.** A session you start inside a raid, or with `/kz start raid`, is a raid night. `/kz raid`, the Raid night box in a session's detail or the frame's right-click menu marks any session as one, and `/kz raid off` unmarks it. A raid night records every boss pull (a kill, a wipe, or unknown when its end wasn't seen) and your deaths, and puts each consumable used, repair and other cost under the pull it happened in, or between pulls. Its detail shows the cost per boss, a Bosses and a Pulls tab, and what the night cost in hours of your own farming, at the net GPH of your other sessions over the 30 days before.

With "Start a raid night when I enter a raid" on, Kezan starts one when you walk into a raid, pauses it when you leave, and resumes it when you go back in within 12 hours, in the same raid and raid week. A repair on the way out counts as the night's cost.

**Dungeon runs.** While a session runs, Kezan keeps each run of a five-player dungeon: its time, loot, costs, net gold, deaths and bosses. The Runs tab of the session's detail lists them. Above the tabs each dungeon shows its medians over the last 10 complete runs, once there are 3: net gold, time, and the time with resets, from one entry to the next, with the net GPH that gives.

Going back in continues the same run, as after a death. A new one starts when you go in after the dungeon was reset, or after an hour outside. When a boss that died already dies again, Kezan knows it missed a reset and splits the run. If two runs still count as one, `/kz run new` or a click on the run in the tab splits them; a click also joins a run to the one before, unless they were at different difficulties. The session's totals stay the same. A run marked `*` is partial, as Kezan can't have seen all of it: you started, paused or resumed the session inside, or logged out there. The medians leave it out. Repairs you pay between runs are shared out over the runs.

**Setting a session aside.** `/kz aside` puts the current session aside, so that you can start another, for a raid or a friend's dungeon. `/kz back` returns to it as it was, running or paused; the session you were in stops and is kept in the history. Both are also in the frame's right-click menu and in the Session section, which ask first when going back would stop a session. A session set aside counts nothing meanwhile, and stays through reloads and logouts. Each character can have one. The frame shows its active time and net gold, such as "Set aside: Felwood" and "42m · 18g". Mobs, nodes, dungeon runs, item pages, sales and goals count it; the history, the zones and your records wait until it stops.

Two settings, both off unless you turn them on, set your session aside for you:

- **Start a raid night when I enter a raid**: entering a raid sets your session aside and starts the raid night. Leaving only pauses the night, as you may go back in, so your session doesn't return by itself: `/kz back` returns to it when you are done raiding.
- **Give each dungeon a session of its own**: entering a five-player dungeon sets your session aside and starts one for the dungeon. When you leave alive, yours goes on. The dungeon's waits an hour for your next run there, then stops and is kept. If you stopped yours meanwhile, there is none to go back to: the dungeon's session goes on outside, and Kezan says so once. With no session running or paused, it does nothing. The time with resets counts the time between two runs by the clock, up to 10 minutes; after a longer break the run has none.

If you already have a session set aside and enter a raid or a dungeon while in another you started, Kezan leaves both alone and says so: no raid night starts, and the dungeon counts in the session you are in while that one runs. While it is paused, by you, by a login, or as a raid night is when you leave the raid, nothing counts in the dungeon. Kezan says that too, with or without the dungeon setting, and what to type: `/kz resume` counts the dungeon in the paused session, and `/kz stop`, then `/kz start`, gives it one of its own. The one exception is a raid night you left for a break and set aside. It comes back when you enter the same raid within the 12 hours; once it is too old for that, it stops and makes room for the next. Entering a raid also says that nothing counts there when the session you are in stays paused, as a raid night you paused yourself does.

**Reals.** Tarnished Undermine Reals, which dungeon bosses drop, count in a session's total and GPH: those you gain while it runs, less those you spend, times the value of a Real. That value is your crate rate: what the Damaged Undermine Supply Crates you open in sessions gave, divided by the 5 Reals each costs. `/kz real 1g28s` sets a value of your own, and `/kz real auto` goes back to the crate rate. Until there is either, Reals are counted but worth 0. A crate bought and opened in the same session counts its contents as loot and the Reals it cost as spent. The session detail shows "Reals 13 (about 17g) · 9 an hour", and under it the Reals of each boss: those you gained within two minutes of its kill.

**Re-pricing.** A stopped session keeps the item values it had at stop. Re-price, in its detail, values its items, consumables used and Reals again at today's values and settings, after asking. Raw gold, spending and quantities never change, and the detail says when it was re-priced. An item the game hasn't loaded yet keeps its value, and Kezan says how many did. To see today's worth without re-pricing, read the detail (see [What your loot is worth now](#what-your-loot-is-worth-now)).

### The frame

The small movable window with the running session's figures and its Start, Pause, Resume and Stop buttons; Stop asks first. Kezan's icon in its top right corner opens Kezan as the minimap button does: left-click opens or closes the main window, right-click the settings. Its rows are active time, raw gold, looted item value, **Reals** (while the session has gained or spent any: how many, and about what they are worth, such as "13 (about 17g)"), total and GPH, then:

- **Last 10 min**: GPH over the last 10 minutes of active time, so you see how the farm goes now;
- **GPH w/o top drop**: GPH without the session's most valuable item, so one lucky drop doesn't flatter it;
- **Costs**: spending plus consumables used, so that Total less Costs is net gold, and **Net GPH**;
- **XP per hour**: the experience you gain per hour of active time and the time to your next level at that rate, below the level cap;
- **Watched**: the first item you watch, while you watch one: its dry streak beside the average one, such as "Pattern: Rune…: dry 61 · avg 38"; the item's tooltip says how often a streak that long happens;
- **This hour**: in a dungeon and up to an hour after, how many copies of it this character entered in the last 60 minutes, such as "ZF this hour 4 of 5", whether or not a session runs. When the game refuses you an entry, it says "refused" and the time. Blizzard's limit is 5 an hour for each dungeon, but it hasn't said how it counts them, so Kezan never says how many are left.

The settings hide each of these, and the Reals row. A session you set aside has a row of its own while there is one, in both layouts and with no setting, so that you don't forget it. A line under the title says how the number is priced, such as "Auctionator · AH cut 5% · 3 stale", in orange when some items have a stale price or values are vendor values only. A pinned gold goal shows as a line at the frame's foot, such as "Epic riding 640g / 1000g · 6h 20m". The Compact layout shrinks the frame to two lines, the state and active time with small buttons, and the total and GPH (net GPH while costs are shown); hover it for every figure, with your free bag slots and about what your bags are worth. The settings can lock the frame in place.

**Valuable-drop alerts.** While a session runs, a drop worth at least 10 gold (quantity times item value) plays the raid warning sound and shows "Valuable drop" with the item and its value in the middle of the screen. `/kz alert 25g` sets another amount and turns the alert on, `/kz alert off` turns it off and `/kz alert` alone says how it is set. A drop whose item hasn't loaded yet waits up to 10 seconds for its value; if the value still isn't known by then, it doesn't alert.

### The main window

It opens from the minimap button, the addon compartment, the icon in the frame's corner or `/kz open`. Drag the grip in its bottom right corner to make it taller, for longer lists; `/kz reset` puts it back. Its sections, top to bottom:

- **Session**: the current session, live, with the same detail a stopped session has: its figures, its kills, its sold line and note, and its items, newest looted first or by value, with how each was priced. Its buttons pause, resume, set aside, stop, discard and copy it; with no session, Start. A line shows your free bag slots and about what your bags are worth. While a session is set aside, another line names it and has a Go back button.
- **Bag plan**: what is in your bags, by what to do with it (see [What to do with your loot](#what-to-do-with-your-loot)).
- **History**: every character's stopped sessions, or this character's alone, newest first, with total, GPH and net GPH; the filter box finds sessions by note, start zone or character. Hover a row for its start zone and time in full. Click one for its detail: when it was played, its figures from raw gold to net GPH, and tabs for its items by value (with how each was priced: the price source and age of its AH value, or the item rule), what became of them, its spending and consumables used, where its loot came from, its kills and drops by quarter hour, its dungeon runs, a raid night's bosses and pulls, and its mobs and nodes. Copy shows the session as plain text, selected, for Ctrl+C and a paste into Discord or a forum. Re-price and Delete ask first.
- **Zones**: the history by start zone, for this character or all characters: sessions, active time, total, GPH, best GPH, net GPH, Today (the GPH of those sessions at today's item values), and your deaths there outside raid nights. Click a heading to sort by it. Hover a row for when the zone was last played and the items that fell and rose most in value since. Click a row for the zone's page: its figures, its sessions, its best mobs and nodes, and its income by source. Each of those leads on, to a session, a drop table or an item's page, and Back retraces your way.
- **Dungeons**: your dungeon runs by dungeon, for this character or all characters: how many are complete, the median net gold and time of a run, the time with resets, the net GPH that gives, and your best run. Click a heading to sort by it. Click a dungeon for its runs and its bosses, each with about what a kill gave: what came in the two minutes after it.
- **Mobs**: the history and the current session by mob, for this character or all characters: kills, sessions, value per kill, net per kill (each session's costs shared over its kills) and the start zone where a kill was worth most. Click a heading to sort by it. Click a mob for its drop table: each item it gave, its units per kill, its chance per kill such as "1 in 38", how far to trust that chance (Rough when under 5 corpses gave it, Fair under 20, Solid from 20), its value per kill and, for an item you watch, the kills since it last dropped. A chance with "~" comes from sessions kept before Kezan counted corpses. An item you opened since, such as a clam, keeps its units and chance, and its value counts only the units you kept. Under the table, Over session time (see [Sessions](#sessions)). Back returns to the list.
- **Nodes**: the same by kind of gathering node, each named by the item it gives most of: how many you opened, in how many sessions, value per node, time per node and nodes per hour of active time. Click a node for its drop table.
- **Items**: one search box over every item Kezan knows: looted, used, held, sold, watched, kept or given a rule. Type any part of a name. An item has one row whatever its versions, such as "of the Owl" and "of the Bear", and its price then reads "from" the lowest; a search that fits only one version shows that one and its price. Click an item for its page: its value now, each version's by itself, and how it is priced, its item rule and dry streak, who holds it, what drops it with its units and chance per kill, what it sold for against Kezan's estimate, your values at stop, and the latest sessions that looted it.
- **Raids**: your stopped raid nights by raid week, newest first, each week and night with its pulls, kills, wipes, deaths, consumables used, repairs and cost. Click a night for its detail; Back returns here. The current raid night is in the Session section until it stops.
- **Sales**: your auction house postings and what became of them, for this character or all, in four views. Listings are still up, with when each ends ("in 2h" once you opened the Auctions tab, "about 2h" while Kezan works it out from when you posted). Awaiting mail are those that ended, their mail not yet taken; one whose mail was taken while Kezan wasn't loaded leaves the list once you open the mailbox. Activity lists sales, expiries and cancellations. Items has, per item, its units posted, sold and expired, its sell-through, what a unit sold for against Kezan's estimate, and the deposits lost on auctions that expired or were cancelled.
- **Ledger**: income, spending and net by money category, such as loot, vendor, auction house and repairs, for today, the last 7 days, the last 30 days or all time, for this character, this faction or all characters.
- **Net worth**: each character's gold and the value of its bags, its bank and, where Kezan has them, its mail and AH listings, with how the sum changed over 7 and 30 days; totals per faction and overall, and an Account bank line, when your account has one, that counts in the overall total only. The mail is what you last saw in that character's mailbox, less what you took since; an inbox shows at most 100 mails, and the figure says so when there are more. Hover a row or a total for what each change was made of, such as "Last 7 days +210g: gold +140g · goods +70g, of which price moves -30g": price moves are the part that came only from item values moving. A change from more than 31 days back, or from before version 0.5.0, shows without the split. Click a row for every item the character holds, most valuable first. Right-click a character you deleted or renamed to leave it out: it then counts in no total, nor in goals for all characters, until you bring it back from the Left out line or log in to it. Kezan sees a character's bank only while it is open; with Syndicator, other characters' bags, bank and mail come from Syndicator.
- **Goals**: your gold goals, each a sum of gold for this character or all characters, with a progress bar, what is left and an ETA at your recent net GPH. Add one here or with `/kz goal 1000 Epic riding`; Pin shows it on the frame, and Remove asks first. Kezan says once when a goal is reached. Under each goal not yet reached, Kezan plans it. "Farms: 6h in Felwood or 9h in Winterspring" is how long it takes in your best start zones of the last 30 days, three at most, each farmed 30 minutes or more. "Weeks: raids cost you 180g a week · about 3 weeks" goes by what your sessions netted a week over the last 28 days, less what your raid nights cost.
- **Records**: your personal bests, for this character or all characters: best GPH and net GPH overall and in each start zone, most kills in a session, biggest top drop, longest session, the best value per kill of the 10 mobs you killed most (in sessions with 20 kills of it or more), and each gold goal reached after you added it, with how long it took. A session under 15 minutes of active time sets no record. Click a record for its session's detail; Back returns here. When a session you stop beats a record of its character, Kezan says so: "New record: best net GPH in Felwood, 74g/h (was 61g/h)".
- **Item rules**: your item rules, each valuing one item at its vendor value, at a fixed price, at a percent of its value or not at all. Add a rule by shift-clicking an item into the item box, and remove one with Remove rule; a percent rule comes from the Sales section or `/kz value`. A rule changes values from now on; stopped sessions keep theirs until you re-price them.

Right-click an item for the same menu everywhere, in a session's detail, the Bag plan, Items and item pages, Sales, Net worth, Item rules, zone pages and the drop tables: open its page, always keep it, give it an item rule or remove its rule, and watch it for dry streaks or stop watching.

Zones, Mobs and Nodes count all time or, with "Since 17 Dec", only the sessions since the hotfix of 17 December 2026, which doubled ordinary herbs per node and made mobs drop mana potions twice as often. Sessions started on the day itself count as before it, as its hour isn't known. A mob's or a node's drop table says when its figures mix both sides.

Right-click the minimap button or the frame's icon, or press Settings in the main window, to open the settings. With a broker display such as a datatext panel, Kezan also shows its GPH there.

### What to do with your loot

Kezan advises, and never sells, posts, moves, uses or deletes anything. The panel, the line and the advice below each have a setting that turns them off.

**The bag plan.** The Bag plan section sorts your bags by the best way to part with each stack. An item's stacks with the same answer share a row, with what they are worth together and why:

- **Auction**: posting it brings clearly more than any other way;
- **Disenchant**: worth more as materials, for a character who can disenchant;
- **Vendor**: sell it to any merchant;
- **Look**: check it yourself, as Kezan isn't sure or you may need it, such as trade goods, consumables and recipes a merchant would pay more for than the auction house;
- **No price**: Kezan can't tell what it is worth;
- **Keep**: not for sale, such as quest items, your equipment sets, tools, ammunition, bags, the hearthstone, containers you haven't opened, and what you chose to keep.

When Kezan is in doubt it says Look or No price, never Vendor. That includes anything the game doesn't tell it of a stack and, for uncommon or better items, a price that is old or of unknown age, those of the materials it disenchants into included. Uncommon or better gear you can't auction, because it is bound or your character is Self-Found, is yours to wear or sell, so it is never Vendor unless your item rule says so. A Self-Found character can't sell the materials of such gear either, so it gets no Disenchant answer: Kezan says it can disenchant the piece for its own use. An auction counts after the auction house cut (5% until you choose one) and the deposits you are likely to lose, by how often your own auctions of the item sold and, with TradeSkillMaster loaded, its region sale rate. When it can't tell how often an item sells, it says how often it has to. Hover a row for what each way pays. Right-click one to always keep the item, on all your characters.

**At a merchant.** A small panel beside the merchant's window names what in your bags is worth clearly more at the auction house or disenchanted, 50s a stack or more unless you choose another amount, the most first. It also names Bind on Equip items of rare quality or better that have no auction price, and warns of what can't be undone: buying back a Bind on Equip item makes it soulbound, and a grey worth posting goes with Sell All Junk and can't be bought back. It stops no sale. Its close button hides it until the next visit.

**With full bags.** While you loot with no free slot, a line beside the loot window names the stack worth least that you could do without, when Kezan is sure of one. With a price source that tells no ages, such as TradeSkillMaster, it may still name a stack to auction or disenchant; its tooltip then says "price age unknown". It names nothing you could take another stack for that you should keep, such as one of two swords when the other is in an equipment set. Click the line for the Bag plan.

**On item tooltips.** A line under the value says the best way to part with the item, such as "Best: vendor" or "Best: auction, if it sells more than 9 times in 20 (you: 9 of 10)". Where one of your auctions sold in part, as a stack of a commodity can, it gives the share that sold: "you: 30% of 1". An auction you cancelled doesn't count here, whatever sold of it before. For an item nobody has yet, such as a link you clicked in chat or one in a loot window, it reads "With one of these, best: vendor". In Kezan's own window it is about what you have of the item in your bags now: "In your bags, best: vendor". There is none where Kezan can't tell what it has to, such as whether the item is in an equipment set: for what is in your bank or mail, what another character holds, and what a merchant or another player has for sale or trade, in the auction house as anywhere.

### Estimated versus sold

Post your loot at the auction house as you always do. Kezan sees each post the auction house confirms and ties it to the sessions of that character that looted the item, oldest first. A sale counts once, when you take its money from the mailbox, by hand, with Open All or with an open-all addon, one mail or many at a time; an expired or cancelled auction counts when you take the item back. Take your mail in any order: when a mail could be of several of your postings, Kezan picks the likeliest and corrects itself as more mail comes. A session's detail then reads like "Sold 34 of 120 for 412g (estimated 450g, -8%) · 20 expired · 66 still listed", and its items say how many sold. The estimate is at the session's item values from stop, even after a re-price. A post made while Kezan wasn't loaded is never seen, so its sale is listed but settles nothing.

**What became of it.** Once some of a session's loot was sold, listed or left your bags, the session's detail says so in one line, such as "Of 214 looted: 120 sold at auction, 40 vendored, 3 destroyed, 51 more". The What became of it tab has every part, with its units, its items and, where it has any, its money: sold at auction, vendored, destroyed, traded, sent away, mailed to your own characters, listed or ended with its mail not taken, disenchanted, used, still held or unaccounted. The parts add up to what you looted; hover one for its items.

Kezan checks what you do against your bags, so a sale the merchant refuses or a trade you cancel counts for nothing, and a unit you vendored never counts as sold at auction too. What it can't see, such as items worn, crafted with or handed in, is unaccounted. None of this changes the session's total or GPH.

**At login.** A few seconds after you log in, Kezan says in one line what needs you, and nothing when nothing does: a session that logging out paused, one that is set aside, how many auctions ended since you last checked each character's mail, whose mail with items or gold runs out within 5 days, and the gold goals reached meanwhile. It knows each mailbox as you last saw it, at most the 100 mails the game shows. Characters left out of net worth are left out here too. A setting turns off the part about the mail.

### What your loot is worth now

A stopped session's detail says what its loot is worth at today's item values, beside its values at stop, such as "At today's prices: 38g/h (-38%) · biggest faller: Arcane Crystal -53%", once the change is 1% or more. Hover the line for both totals and the biggest riser. Nothing is saved: Re-price keeps today's values if you want them. The Zones section's Today column does the same for each zone.

Every session's detail and copied text also say what part of its haul is safe and what part needs the auction house, such as "Haul 120g: 46g safe (coin and vendor) · 74g needs the AH · about 3 days to sell at region rates (slowest: Runecloth)". Safe is the raw gold and the items valued at their vendor value; AH values, fixed prices and disenchant values need the AH. The days show when TradeSkillMaster is loaded: the units of the slowest item over its region sales per day.

### Item values

An item's item rule comes first. Without one, a poor-quality or soulbound item takes its vendor value. Any other item takes its auction house value from the price source you choose, net of the auction house cut, or its vendor value when the source has no price for it or no price addon is installed. Tradable uncommon and rare armor and weapons can take their disenchant value or their vendor value instead, as you choose. Until you choose a cut, in the settings or with `/kz cut`, none is taken off; Kezan tells you so once, when you stop a session with items at their AH value.

With TradeSkillMaster loaded, whatever your price source, an item's price detail and tooltip say how fast it sells, such as "Sells 3.2/day · sale rate 12% (TSM region)". Turn on "Value slow sellers at vendor value" and a tradable item whose sale rate is below the threshold you pick (5% by default) takes its vendor value, marked "Slow seller".

An item rule can also value an item at a percent of the value it would have without the rule: what it really sells for. In the Sales section's Items view, right-click an item of which at least 3 units have sold with an estimate, on average below its value without the rule, and choose "Value at what it sells for (83%)", or type `/kz value <item> 83%`. Its Priced column then reads "Rule 83%".

Consumables used are valued at their buying price by default: what replacing them costs, their AH value with no AH cut taken off. You can value them at their selling price instead, as looted items are. Item rules apply either way, except a percent rule: it says what an item sells for, so it applies only at the selling price.

Item tooltips show Kezan's value, how it was found, what to do with the item, how fast the item sells, your own values at stop for it over the last 10 stopped sessions of any character that looted it, such as "Your values at stop (9 sessions): 18g to 14g (-22%)", and how many the current session has looted. A watched item's tooltip adds its dry streak.

### Commands

`/kz` or `/kz help` lists them; `/kezan` works too.

| Command | What it does |
|---|---|
| `/kz start` | Start a session; `/kz start raid` starts a raid night. |
| `/kz pause`, `resume` | Pause or resume the session; loot while paused doesn't count. |
| `/kz stop` | Stop the session, print what it earned and show its detail. |
| `/kz aside` | Set the session aside, so that another can start. |
| `/kz back` | Go back to the session set aside. The current one, if any, stops and is kept. |
| `/kz discard` | End the session without keeping it in the history, after asking. |
| `/kz note <text>` | Give the session a short note; `/kz note` alone clears it. |
| `/kz raid`, `raid on`, `raid off` | Mark the session as a raid night, or unmark it. |
| `/kz run new` | Count a new dungeon run, when Kezan missed a reset: from your last entry while you are inside, from the next one while you are outside. |
| `/kz last` | Show your latest session's detail again. |
| `/kz report [party\|raid\|guild\|say]` | Send one line about the current session, else the last one stopped, to chat: to your raid in a raid, else to your party, unless you say where. |
| `/kz watch <shift-clicked item> [1/400]` | Watch an item (an item link, not an item ID): count the kills since it last dropped, at your rate or one you type; `/kz watch` alone lists the watched items. |
| `/kz unwatch <shift-clicked item>` | Stop watching an item. |
| `/kz show`, `hide` | Show or hide the frame. |
| `/kz open` | Open or close the main window. |
| `/kz reset` | Put the frame and the main window back in their default places, and the main window back to its default height. |
| `/kz goal <gold> [name]` | Add a gold goal for this character, such as `/kz goal 1000 Epic riding` or `/kz goal 250g50s`; `/kz goal` alone lists your goals with their progress, ETA and plan. |
| `/kz value <item> vendor\|ignore\|<price>\|<percent>%\|remove` | Give an item an item rule, such as `/kz value <item> 83%` to value it at 83% of its value, or remove it (`auto` also removes it); `/kz value` alone lists the rules. |
| `/kz cut <percent>` | Set the auction house cut taken off AH values, such as `/kz cut 5`; `/kz cut 0` takes none off. `/kz cut` alone says how it is set; until you choose one, only the advice on what to do with an item counts a cut, of 5%. |
| `/kz alert <amount>\|on\|off` | Set the valuable-drop alert's threshold and turn it on, such as `/kz alert 7g50s`, or turn it on or off; `/kz alert` alone says how it is set. |
| `/kz real <value>\|auto` | Set the value of a Real, such as `/kz real 1g28s`, or go back to your crate rate with `auto`; `/kz real` alone says how it is valued. |
| `/kz tsm <price string>` | Set the TradeSkillMaster price string; `/kz tsm` alone prints it. |

### Settings

Options > AddOns > Kezan, in six sections:

- **Item values**: the price source (Automatic by default: the first price addon loaded), and TradeSkillMaster's price string when TSM is the source; the auction house cut taken off AH values; whether stale prices give way to the vendor value; what uncommon and rare gear is valued at (AH value, disenchant value, the higher of the two, or vendor value); with TSM loaded, whether slow sellers take their vendor value and below what sale rate; and whether consumables used are valued at their buying or their selling price.
- **GPH frame**: whether the frame is shown, its layout (Full or Compact), its Costs and Net GPH rows, its GPH w/o top drop, Last 10 min, XP per hour, Reals, Watched and This hour rows, and whether it is locked in place; and Reset positions, which puts the frame and the main window back in their default places, and the main window back to its default height.
- **Sessions**: whether the session pauses when you go AFK, whether a raid night starts when you enter a raid, and whether each five-player dungeon gets a session of its own (all off unless you turn them on); and whether Kezan follows what becomes of your loot (on).
- **Alerts**: whether valuable drops alert you, and from what value; and whether the line at login says what waits in the mail (on).
- **Bags**: whether Kezan warns at a merchant, and from what gain a stack; whether it names the stack worth least when your bags are full; and whether your free slots and bags' worth show (all on).
- **Display**: whether item tooltips show Kezan's lines (value, sales speed, your values at stop, this session's count) and what to do with the item, whether mob tooltips show value per kill and the items worth most per kill, and whether the minimap button is shown.

### Going back to an older version

A version older than 0.6.0 doesn't know everything that 0.6.0 saves. Before you go back to one:

- **On every character, stop your current session**, and bring back and stop the one you set aside, if any. A session that the older version stops loses its dungeon runs and its gold from quests and trades for good, and one set aside isn't shown until you update again.
- **If the Item values settings value uncommon and rare gear at its vendor value, choose another value.** The older version doesn't know that choice and takes the higher of the AH value and the disenchant value.
- **On every character, take the auction house mail**, if you can. The older version matches such mail to your auctions more roughly, and what it gets wrong can't be put right later: the wrong auction can count as sold, and another can wait for its mail.

While you play on the older version, two more things can end up in the wrong place once you update again:

- Posting an item at the auction house can count as the loot you had already vendored, traded or destroyed.
- Playing two characters with the same first name mixes up whose sessions and gold are whose.

After you update again, choose Vendor value for gear again if you had it. The sessions you recorded meanwhile keep the values they were stopped with; Re-price in the History section gives them today's.

## Start here

Set up the addon for development (below); `/kezan` in game prints the version. Milestone 6's in-game checks are pending, listed in verification pass #83. Plan section 6 records the open questions and how earlier ones were settled.

## Install for development

The repository root is the addon folder. Link it into the Forever AddOns folder under the name `Kezan` with a junction, adjusting the game path (a junction needs no elevated shell):

```powershell
New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Kezan" -Target "$HOME\Desktop\Code\kezan"
```

The junction is the project folder itself, not a copy, so a saved edit is in the game folder at once. The client reads files only when it loads them:

- Type `/reload` in game after editing a Lua file. If a TOC change, such as a new file or saved variable, does not show after `/reload`, restart the client.
- The client loads whichever branch is checked out. Type `/reload` after switching branches.
- `KezanDB` lives outside the repository, in `_forever_\WTF\Account\<account>\SavedVariables\Kezan.lua`. The client writes it on `/reload` and on logout, overwriting any edit made while the game runs.

To remove the link, run `cmd /c rmdir "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Kezan"`, which deletes only the junction. Never run `Remove-Item -Recurse` on it: Windows PowerShell 5.1 follows the junction and deletes the project's files.

## Tests and lint

The session core (`Core/`) is plain Lua 5.1 that runs outside the game ([ADR 0003](docs/adr/0003-session-logic-is-plain-lua-tested-with-busted.md)). busted runs its tests in `spec/`, and luacheck lints every file; a session-core file that reads a WoW global fails the lint. CI runs both on every pull request and on every push to `main`.

Run both from the repository root:

```powershell
luacheck .
busted
```

In Git Bash, type `luacheck.bat .` and `busted.bat`.

### Install on Windows

These steps install Lua 5.1, LuaRocks, busted and luacheck for the current user, with no administrator rights. They need Python 3 and winget. busted and luacheck pull in C modules, so LuaRocks needs a C compiler; the steps use MinGW-w64 GCC from WinLibs. Run them in PowerShell:

```powershell
# 1. A C compiler, and hererocks to build Lua 5.1.
winget install --id BrechtSanders.WinLibs.POSIX.UCRT -e --scope user
python -m pip install --user hererocks

# 2. Lua 5.1, built with that compiler, in a folder of its own.
$L = "$env:LOCALAPPDATA\lua51"
$env:PATH = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\BrechtSanders.WinLibs.POSIX.UCRT_Microsoft.Winget.Source_8wekyb3d8bbwe\mingw64\bin;$env:PATH"
python -m hererocks $L --lua 5.1 --target mingw

# 3. LuaRocks, as its standalone Windows executable.
Invoke-WebRequest https://luarocks.github.io/luarocks/releases/luarocks-3.11.1-windows-64.zip -OutFile "$env:TEMP\luarocks.zip"
Expand-Archive "$env:TEMP\luarocks.zip" "$env:TEMP\luarocks" -Force
Copy-Item "$env:TEMP\luarocks\luarocks-3.11.1-windows-64\luarocks.exe" "$L\bin"

# 4. busted and luacheck.
& "$L\bin\luarocks.exe" --lua-version 5.1 --lua-dir $L --tree $L install busted
& "$L\bin\luarocks.exe" --lua-version 5.1 --lua-dir $L --tree $L install luacheck

# 5. Put them on the user PATH, then open a new terminal.
[Environment]::SetEnvironmentVariable("Path", "$L\bin;" + [Environment]::GetEnvironmentVariable("Path", "User"), "User")
```

The compiler is needed only while installing rocks. hererocks can install LuaRocks itself, but its Windows installer step failed under Python 3.13, so step 3 fetches it directly. To undo, remove `$L\bin` from the user PATH, delete the `lua51` folder, and run `winget uninstall BrechtSanders.WinLibs.POSIX.UCRT` and `python -m pip uninstall hererocks`.

## Docs

- [Project plan](docs/PROJECT_PLAN.md): platform facts, scope, price sources, milestones and open questions.
- [Glossary](GLOSSARY.md): the gold-making and WoW terms used in the plan and the code.
- [Architectural decisions](docs/adr/): price addons are optional and called only through their public APIs (0001); the Forever client comes first (0002); session logic is plain Lua tested with busted (0003); a session counts loot when it arrives (0004); the minimap button is hand-rolled and LibDataBroker is never embedded (0005); money changes are put in a category by what was open (0006); sales are kept as postings and sales tied to the sessions that looted them, in one tally with what else became of the loot (0007); a character's key is an id found by its full name (0008); Kezan advises and never acts (0009); a dungeon run is told apart by its reset (0010); one session at a time, and one aside (0011).
- [Changelog](CHANGELOG.md): what each milestone brought.
- [Coding standards](CODING_STANDARDS.md): the checks a reviewer makes.
- [Agent instructions](AGENTS.md): repository instructions for coding agents. [CLAUDE.md](CLAUDE.md) imports them. The issue-tracker, triage-label, domain and pull-request conventions are in [docs/agents/](docs/agents/).

## Repository layout

```text
Kezan.toc                addon manifest (Interface 16001); loads Core/ first
Core/                    session core: plain Lua 5.1, no WoW globals
  Tracker.lua            the session tracker: sessions, history, item rules, settings
  LootLines.lua, ItemLinks.lua, Money.lua
                         loot lines, item links, typed prices and money per hour
  Characters.lua         which key a character has, and its name (ADR 0008)
  Items.lua, Valuation.lua, ItemRules.lua, Disenchant.lua, SaleRate.lua
                         a session's items and how each is valued, item rules, sale rates and slow sellers
  StoredSession.lua      stopped sessions: history rows and session detail
  SessionNote.lua        session notes, and the history filter
  Repricing.lua          re-pricing a stopped session
  Timeline.lua           the recent rate (Last 10 min)
  ValuableDrop.lua       the valuable-drop alert decision
  Sources.lua            income by source: where a session's loot came from
  Kills.lua              kills, nodes, value and net per mob, and the corpses that gave each item
  SessionTime.lua        drops across session time: quarter hours and the late-drop verdict
  Watch.lua              watched items, their dry streaks and luck
  DropTables.lua         drop tables per mob and node yields, across sessions
  Currency.lua           Reals: counting, the crate rate and their value
  Raid.lua               raid nights: pulls, deaths, cost per boss, raid weeks
  Runs.lua               a session's dungeon runs (ADR 0010)
  DungeonStats.lua       dungeon runs across sessions, by dungeon
  DungeonHour.lua        the copies of a dungeon a character entered this hour
  SetAside.lua           a session set aside, and the dungeon setting's rules (ADR 0011)
  ZoneStats.lua          the history by start zone
  ZonePage.lua           everything on one start zone, for its page
  Compare.lua            your usual here: a session against earlier ones in its start zone
  PatchMarkers.lua       the hotfixes that changed what farms give, and the sessions since one
  ItemIndex.lua          the search index over every item Kezan knows
  ItemPage.lua           everything on one item, for its page
  TodayValues.lua        a stopped session's loot at today's prices
  Haul.lua               the safe and AH shares of a haul, and days to sell
  PriceHistory.lua       an item's own values at stop across sessions
  SessionText.lua        a session as plain text, durations, and the frame's priced-by line
  Consumption.lua        consumables used
  OtherGold.lua          quest and trade gold, beside a session's figures
  Ledger.lua, MoneyContext.lua
                         the gold ledger, and the money category of a change
  NetWorth.lua           inventory snapshots, net worth and its change split
  Sightings.lua          when each auction house mail in an inbox was first seen (ADR 0007)
  Settling.lua           which posting an auction house mail was of (ADR 0007)
  Takes.lua              which takes of auction house mail are proven, and once (ADR 0007)
  Sales.lua              postings and sales tied to sessions (ADR 0007)
  Outcomes.lua           what else became of a session's loot, in one tally with the sales (ADR 0007)
  Departures.lua         which items really left the bags, and how
  Reminders.lua          when auctions end, and what waits in the mail
  BagPlan.lua            what to do with each stack in the bags, and the keep list (ADR 0009)
  Goals.lua              gold goals, their ETA and plan
  Records.lua            personal records
Kezan.lua                in-game layer: entry point; event, command and price-source registries
Game/                    in-game layer: reads the game and tells the tracker
  Changes.lua            tells the pages on screen what changed
  Lifecycle.lua          login, reload and logout
  Chat.lua               chat-event adapters
  Money.lua              changes of money, for the ledger and the session
  ItemFacts.lua          item facts from the game
  OpenedItems.lua        which item a loot window was opened from
  LootSources.lua        where each loot window's loot came from, and mob names
  DungeonRuns.lua        where the player is, dungeon resets and refused entries
  Spending.lua           a session's spending and consumables used
  Inventory.lua          bag and bank snapshots, and the net worth report
  Bags.lua               what is in the bags now, for the bag plan
  Sales.lua              postings, sales and returns at the AH and the mailbox
  Outcomes.lua           vendor sales, buybacks, trades and mail, for what became of the loot
  Reminders.lua          reading the open mailbox, and the line at login
  AfkPause.lua           AFK auto-pause, off by default
  Experience.lua         XP per hour
Integrations/            in-game layer: the only files that read another addon (ADR 0001)
  *Prices.lua            price-source adapters, one per price addon
                         (Auctionator, Tsm, Goldwright, Ahledger, AuxForever, AuctionMaster)
  SyndicatorInventory.lua
                         other characters' inventories from Syndicator
  DataBroker.lua         the LibDataBroker feed
UI/                      in-game layer: what the player sees and types
  Text.lua, Windows.lua  shared text helpers and window style
  Tooltip.lua            Kezan's value and advice on item tooltips
  Commands.lua           the /kz session commands, discard, note and last
  SetAside.lua           /kz aside and /kz back, their menu entries, messages and frame row
  AhCut.lua              /kz cut, and the word about the cut
  Report.lua             /kz report
  Alerts.lua             the valuable-drop alert and /kz alert
  MerchantWarning.lua    the panel beside an open merchant
  FullBags.lua           the line beside the loot window when the bags are full
  Frame.lua              the GPH frame, Full and Compact
  MinimapButton.lua      minimap button and addon compartment entry
  Settings.lua           the Settings panel
  MainWindow.lua         the main window and its sidebar
  Trail.lua              the way back through links between sections
  ListView.lua           the tables the main window's sections share
  SortableTable.lua      a table its headings sort, for the Zones, Dungeons, Mobs and Nodes sections and drop tables
  PageView.lua           a page of lines with a Back button, for the zone and item pages
  SessionDetail.lua      the session detail view the Session and History sections share
  DropTable.lua          the drop table drill-down the Mobs and Nodes sections share
  PatchFilter.lua        the All time or Since a hotfix choice, and a drop table's line on it
  UsualHere.lua          the detail's line on your usual here
  Raid.lua               raid nights, auto-start, /kz raid and the detail's raid tabs
  Runs.lua               the detail's Runs tab, /kz run new and the frame's This hour row
  Reals.lua              reading Reals, the detail's Reals block and /kz real
  OtherGold.lua          the detail's Other gold line
  Outcomes.lua           what became of a session's loot, in its detail
  IncomeSources.lua      the session detail's Sources tab
  TodayPrices.lua        the detail's lines on today's prices and the safe share
  Watch.lua              /kz watch, the drop line, the Dry column and the Watched row
  OverTime.lua           the detail's Over time tab and a drop table's Over session time
  ZonePage.lua           the page a Zones row opens
  ItemPage.lua           the page of one item
  Sections/              the main window's sections, one file each, named after its section
    Session.lua, History.lua, Zones.lua, Raids.lua, Ledger.lua
    BagPlan.lua          the Bag plan section
    Dungeons.lua         the Dungeons section and a dungeon's runs and bosses
    Items.lua            the Items section: the item search and the item page
    ItemRules.lua        the Item rules section and /kz value
    Mobs.lua             the Mobs section, kill figures and mob tooltips
    Nodes.lua            the Nodes section
    Sales.lua            the Sales section and the detail's sold line
    NetWorth.lua         the Net worth section
    Goals.lua            the Goals section, the frame's goal line and /kz goal
    Records.lua          the Records section and the records a stopped session beat
spec/                    busted tests of the session core, and their fakes (spec/support/)
Media/                   Kezan's icon: Kezan.tga (the K coin in its frame) and KezanCoin.tga
                         (the coin alone, for the minimap button), 128 px
  source/                the SVGs they are drawn from; not shipped
.luacheckrc              lint rules, including the session core's and Integrations/'s
.pkgmeta                 release packaging: what the addon zip holds
.editorconfig            indentation and line endings for editors
.github/workflows/       CI: luacheck, busted and a test zip per pull request; release: the zip, on a v* tag
CHANGELOG.md             what each milestone brought
AGENTS.md, CLAUDE.md     instructions for coding agents
CODING_STANDARDS.md      review checks
GLOSSARY.md              domain terms
LICENSE                  the MIT licence
docs/PROJECT_PLAN.md     the plan
docs/adr/                architectural decisions
docs/agents/             issue tracker, triage labels, domain docs, pull requests
research/                research notes behind the plan
```

## Licence

[MIT](LICENSE). Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever, AuctionMaster and Syndicator are separate addons under their own terms; Kezan calls their public APIs at runtime and contains none of their code.
