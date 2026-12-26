# The frame and the main window

## The four designs

Kezan's windows come in four looks. All four have the same figures and the same buttons, and differ in how these are laid out. A figure with no place of its own in one is in the tooltip of the figure it belongs to.

- **Strongbox**, the one Kezan starts in: brass and leather. The sections are a list down the side, a session's figures are cards, and the History is a card for each session.
- **Vault**: dark and slim. The sections are symbols alone, each with its name on hover, which leaves the widest tables; a session's figures are a column beside its lists, and money that is compared has a gold bar.
- **Account book**: a parchment page in a leather cover, with the figures ruled as in a ledger. The section you are in is the tab of the page.
- **Goblin workshop**: riveted brass. The sections are in four tabs along the top (Now, Farms, Gold and Plan), and a session's net GPH is on a pressure gauge whose upright mark is your usual there. Its window is a little taller, and its buttons are along the foot.

Choose one with the coin in the main window's corner, in the settings under Design, or with `/kz design` and its name, such as `/kz design vault`. It changes at once, for every window of Kezan's: the frame, the questions it asks and the panel at a merchant too. The choice counts for all your characters.

## The frame

The small movable window with the running session's figures and its Start, Pause, Resume and Stop buttons; Stop asks first. Kezan's icon in its top right corner opens Kezan as the minimap button does: left-click opens or closes the main window, right-click the settings.

It starts at the top right, left of the minimap and the quest tracker; drag it where you like, and it stays there.

With no session it is only its title and Start, and it grows downwards when you start one.

It starts with six rows: active time, total, GPH, costs, net GPH and XP per hour. Hover a row for its amount in full and what it is. A rate per hour reads "—" for the session's first minute of active time, as one coin would make it huge.

Beside active time, total and GPH, its rows are:

- **Raw gold** and **Looted item value**: the two parts of the total, off for new players, as hovering the total shows them too;
- **Reals**, while the session has gained or spent any: how many, and about what they are worth, such as "13 (about 17g)";
- **Last 10 min**: GPH over the last 10 minutes of active time, so you see how the farm goes now; off for new players;
- **GPH w/o top drop**: GPH without the session's most valuable single drop, so one lucky drop doesn't flatter it; off for new players;
- **Costs**: spending plus consumables used, so that Total less Costs is net gold, and **Net GPH**;
- **XP per hour**: the experience you gain per hour of active time and the time to your next level at that rate, below the level cap;
- **Watched**: the first item you watch, while you watch one: its dry streak beside the average one, such as "Pattern: Rune…: dry 61 · avg 38"; the item's tooltip says how often a streak that long happens;
- **This hour**: in a dungeon and up to an hour after, how many copies of it this character entered in the last 60 minutes, such as "ZF this hour 4 of 5", whether or not a session runs. When the game refuses you an entry, it says "refused" and the time. Blizzard's limit is 5 an hour for each dungeon, but it hasn't said how it counts them, so Kezan never says how many are left.

The settings show or hide each of these.

A session you set aside has a row of its own while there is one, in every layout and with no setting, so that you don't forget it.

A line under the title says how the number is priced, such as "Auctionator · AH cut 5% · 3 stale", in orange when some items have a [stale price](loot-and-values.md#item-values), one more than 3 days old, no price or a [price to check](loot-and-values.md#prices-to-check), or when values are vendor values only.

A pinned gold goal shows as a line at the frame's foot, such as "Epic riding 640g / 1000g · 6h 20m".

The Compact layout shrinks the frame to two lines, the state and active time with small buttons, and the total and GPH (net GPH while costs are shown); hover it for every figure, with your free bag slots and about what your bags are worth.

The Live layout shows the farm as it goes, under the same state, active time and small buttons:

- your **net GPH** in large type, the total, and how you stand against your usual here, once 3 earlier sessions started in this zone; hover the net GPH for every figure;
- a **chart** of net GPH across the session, from 3 minutes on. Each point is the 10 minutes of active time before it, so you see whether the spot is drying up; from 2 hours on a point looks back further, a twelfth of the session, so that a long one stays readable. The dashed line is your usual here, and a dot, in the colour of its quality, is an uncommon or better item: hover it. There are 8 at most, the best by quality and then by worth. A peak from one great drop is cut off at the top, so that the rest can be read, and a stretch at a loss lies on the 0 line;
- **Mobs & nodes**: what you killed and gathered this session, beside all time. Click one for its worth per kill, its rank by worth among those you killed 10 times or more, the dry streak of the items you watch from it, its best item this session and its drop table. A worth with a `?`, in orange, counts a price to check;
- **Loot**: what you looted, newest first, with the same tooltip and right-click menu as in a session's detail.

The settings switch between the layouts, can lock the frame in place, and make it smaller or larger, from 70% to 150%.

### Valuable-drop alerts

While a session runs, a drop worth at least 10 gold (quantity times item value) plays the raid warning sound and shows "Valuable drop" with the item and its value in the middle of the screen.

`/kz alert 25g` sets another amount and turns the alert on, `/kz alert off` turns it off and `/kz alert` alone says how it is set.

A drop whose item hasn't loaded yet waits up to 10 seconds for its value; if the value still isn't known by then, it doesn't alert.

## The main window

It opens from the minimap button, the addon compartment, the icon in the frame's corner or `/kz`. Drag it by any free part of it, and the grip in its bottom right corner to make it taller, for longer lists. The settings make it smaller or larger, from 70% to 150%; it is never larger than your screen. `/kz reset` puts all of that back. Its title says what you are looking at. Its sections are below, in the order the window lists them.

An item has its own icon, and a mob or a farm that of the item it earned you most by.

### Session

The current session, live, with the same detail a stopped session has.

It leads with your **net GPH** and how it stands against your usual here, once 3 earlier sessions started in this zone, over the **chart** the Live frame has (see [The frame](#the-frame)). The other figures follow: total, raw gold, looted item value, costs, GPH without the top drop, kills and value per kill, and the haul, split into what is safe and what needs the auction house. Amounts of 100 gold and more leave out their silver, and those of 1 gold and more their copper; hover any figure for it in full, with what it is made of. Under them are its sold line, its note, and tabs for its items, newest looted first or by value, with how each was priced, and for the rest a stopped session has (see [History](#history)).

Its buttons pause, resume, set aside, stop, discard and copy it; with no session, Start.

A line shows your free bag slots and about what your bags are worth. While a session is set aside, another line names it and has a Go back button.

### Bag plan

What is in your bags, by what to do with it (see [What to do with your loot](loot-and-values.md#what-to-do-with-your-loot)).

### History

Every character's stopped sessions, or this character's alone, newest first, with total, GPH and net GPH; the filter box finds sessions by note, start zone or character. The Strongbox design shows each as a card, with how its net GPH stands against your usual there. A session with a [price to check](loot-and-values.md#prices-to-check) says so on its card, or has a `?` after its net GPH.

Hover one for its start zone and time in full, and its total, GPH and net GPH to the copper. Click one for its detail: when it was played, its figures (as in the Session section, without the chart, which Kezan keeps only while a session runs), and tabs for its items by value (with how each was priced: the price source and age of its AH value, or the item rule), what became of them, its spending and consumables used, where its loot came from, its kills and drops by quarter hour, its dungeon runs, a raid night's bosses and pulls, and its mobs and nodes.

Copy shows the session as plain text, selected, for Ctrl+C and a paste into Discord or a forum. Re-price and Delete ask first.

**Delete old...**, on the list, deletes many at once: those the list shows, by the character and the filter you chose, that were started more than 30 days, 90 days, 6 months or a year ago. It says how many each is and asks first. Deleted sessions are gone from Records and from every table made of sessions, such as Zones and Mobs; your sales, the ledger and net worth stay as they are.

### Zones

The history by start zone, for this character or all characters: sessions, active time, total, GPH, best GPH, net GPH, Today (the GPH of those sessions at today's item values), and your deaths there outside raid nights.

Best GPH is that of one session of 15 minutes or more. GPH counts the shorter ones too, so it can be higher than the best. A zone you played less than that in all has a `*` beside its GPH and comes after the others by any rate, so a lucky two minutes doesn't lead the list. A session with a [price to check](loot-and-values.md#prices-to-check) is left out of the rates; hover the row to see that there is one.

Click a heading to sort by it. Hover a row for when the zone was last played and the items that fell and rose most in value since.

Click a row for the zone's page: its figures, its sessions, its best mobs and nodes, and its income by source. Each of those leads on, to a session, a drop table or an item's page, and Back retraces your way.

### Dungeons

Your dungeon runs by dungeon, for this character or all characters: how many are complete, the median net gold and time of a run, the time with resets, the net GPH that gives, and your best run. Click a heading to sort by it. Click a dungeon for its runs and its bosses, each with about what a kill gave: what came in the two minutes after it.

### Mobs

The history and the current session by mob, for this character or all characters: kills, sessions, value per kill, net per kill (each session's costs shared over its kills) and the start zone where a kill was worth most. Click a heading to sort by it.

Click a mob for its drop table: each item it gave, its units per kill, its chance per kill such as "1 in 38", how far to trust that chance (Rough when under 5 corpses gave it, Fair under 20, Solid from 20), its value per kill and, for an item you watch, the kills since it last dropped.

An item you opened since, such as a clam, keeps its units and chance, and its value counts only the units you kept.

Under the table, Over session time (see [Drops across session time](sessions.md#drops-across-session-time)). Back returns to the list.

### Nodes

The history and the current session by kind of gathering node, for this character or all characters, each named by the item it gives most of: how many you opened, in how many sessions, value per node, time per node and nodes per hour of active time. Click a node for its drop table.

### Items

One search box over every item Kezan knows: looted, used, held, sold, watched, kept or given a rule. Type any part of a name.

An item has one row whatever its versions, such as "of the Owl" and "of the Bear", and its price then reads "from" the lowest; a search that fits only one version shows that one and its price.

Click an item for its page: its value now, each version's by itself, and how it is priced, its item rule and dry streak, who holds it, what drops it with its units and chance per kill, what it sold for against Kezan's estimate, your values at stop, and the latest sessions that looted it.

### Raids

Your stopped raid nights by raid week, newest first, each week and night with its pulls, kills, wipes, deaths, consumables used, repairs and cost. Click a night for its detail; Back returns here. The current raid night is in the Session section until it stops.

### Sales

Your auction house postings and what became of them, for this character or all, in four views.

- **Listings** are still up, with when each ends ("in 2h" once you opened the Auctions tab, "about 2h" while Kezan works it out from when you posted).
- **Awaiting mail** are those that ended, their mail not yet taken; one whose mail was taken while Kezan wasn't loaded leaves the list once you open the mailbox.
- **Activity** lists sales, expiries and cancellations.
- **Items** has, per item, its units posted, sold and expired, its sell-through, what a unit sold for against Kezan's estimate, and the deposits lost on auctions that expired or were cancelled.

### Ledger

Income, spending and net by money category, such as loot, vendor, auction house and repairs, for today, the last 7 days, the last 30 days or all time, for this character, this faction or all characters. An item sold to a vendor and bought back the same day cancels out. Hover Vendor, Auction house, Mail or Other for what falls in it.

### Net worth

Each character's gold and the value of its bags, its bank and, where Kezan has them, its mail and AH listings, with how the sum changed over 7 and 30 days; totals per faction and overall, and an Account bank line, when your account has one, that counts in the overall total only.

The mail is what you last saw in that character's mailbox, less what you took since; an inbox shows at most 100 mails, and the figure says so when there are more. The gold of a mailbox not opened for more than 30 days no longer counts, as mail lasts that long; the character's page says so.

An auction that ended counts at its item's value until Kezan sees its mail, as part of the mail ("Ended" on the character's page), so that your net worth doesn't dip while a sale is on its way.

Hover a row or a total for what each change was made of, such as "Last 7 days +210g: gold +140g · goods +70g, of which price moves -30g": price moves are the part that came only from item values moving. A change from more than 31 days back shows without the split.

A change is what you gained or lost, not what Kezan came to see: a bank or a mailbox opened for the first time since adds nothing to it, and the tooltip says "bank not seen then". A change from before version 0.8.0 can't tell, and then says that it "may count a bank or mail first seen since".

Click a row for every item the character holds, most valuable first.

Right-click a character you deleted or renamed to leave it out: it then counts in no total, nor in goals for all characters, until you bring it back from the Left out line or log in to it.

Kezan sees a character's bank only while it is open; with Syndicator, other characters' bags, bank and mail come from Syndicator.

### Goals

Your gold goals, each a sum of gold for this character or all characters, with a progress bar, what is left and an ETA at your recent net GPH, with the sessions and time that rests on (10 minutes at least); those you reached are in a list of their own. Add one with the button here or with `/kz goal 1000 Epic riding`; Pin shows it on the frame, and Remove asks first. Kezan says once when a goal is reached.

Under each goal not yet reached, Kezan plans it.

- "Farms: 6h in Felwood (12 sessions, 14h) or 9h in Winterspring (2 sessions, 1h 10m)" is how long it takes in your best start zones of the last 30 days, three at most, each farmed 30 minutes or more.
- "Weeks: raids cost you 180g a week · about 3 weeks" goes by what your sessions netted a week over the last 28 days, less what your raid nights cost. It is known a week after your first session.

### Records

Your personal bests, for this character or all characters: best GPH and net GPH overall and in each start zone, most kills in a session, biggest top drop, longest session, the best value per kill of the 10 mobs you killed most (in sessions with 20 kills of it or more), and each gold goal reached after you added it, with how long it took.

A session under 15 minutes of active time sets no record, nor does one with a [price to check](loot-and-values.md#prices-to-check).

Click a record for its session's detail; Back returns here.

When a session you stop beats a record of its character, Kezan says so: "New record: best net GPH in Felwood, 74g/h (was 61g/h)".

### Item rules

Your item rules, each valuing one item at its vendor value, at a fixed price, at a percent of its value or not at all. Add a rule by shift-clicking an item into the item box, and remove one with Remove rule; a percent rule comes from the Sales section or `/kz value`. A rule changes values from now on; stopped sessions keep theirs until you re-price them.

## The item menu

Right-click an item for the same menu everywhere, in a session's detail, the Bag plan, Items and item pages, Sales, Net worth, Item rules, zone pages and the drop tables: open its page, always keep it, accept its price when Kezan asks you to check it, give it an item rule or remove its rule, and watch it for dry streaks or stop watching.

## Since a hotfix

Zones, Mobs and Nodes count all time or, with "Since 17 Dec", only the sessions since the hotfix of 17 December 2026, which doubled ordinary herbs per node and made mobs drop mana potions twice as often. Sessions started on the day itself count as before it, as its hour isn't known. A mob's or a node's drop table says when its figures mix both sides.

## Opening the settings

Right-click the minimap button or the frame's icon, or press Settings in the main window, to open the settings. They are a page of the game's own Options, so they look the same in every design. With a broker display such as a datatext panel, Kezan also shows its GPH there.
