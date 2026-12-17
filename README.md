# Kezan

An open-source gold-making addon for World of Warcraft: Forever. It tracks a farming session as it runs: the raw gold and items you loot, what they are worth, the mobs you kill, what the session costs you, and gold per hour before and after those costs. It prices your raid nights, ties your loot to what it actually sold for at the auction house, keeps a ledger of every character's gold, and shows each character's net worth and how far your gold goals are. It also reads insights from your own play: where each session's loot came from, each mob's drop table and each node's yield, what old loot is worth at today's prices, the Reals a session earns, how long a goal takes in your best farms, your personal records, the dry streak of an item you watch, whether drops fall off late in a session, and net gold per kill and per zone. Item values follow your own item rules first, then a price addon when one is installed (Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever or AuctionMaster), with the vendor value as the fallback. With Syndicator installed, net worth counts your other characters' bags, bank and mail too.

Kezan stays passive: it never scans, posts, cancels or buys at the auction house, and never opens your mail. It reads what you do and what your price addon already knows.

Kezan is named after the goblin homeland, seat of the trade cartels.

## Status

Milestones 1 to 4 are on `main`, and their in-game checks are done (verification passes #28, #40 and #55). Milestones 1 and 2 brought a session tracker with the GPH frame, and a main window with the session history, opened from a minimap button or the addon compartment. Milestone 3 brought more price sources, item rules and price detail, the gold ledger, the Zones section, net GPH, item tooltips and disenchant value, and a LibDataBroker feed. Milestone 4 brought the running session in the main window, kills and value per mob, raid-night cost, gold goals, estimated versus sold, AuctionMaster and TSM sale rates, net worth, and a compact frame with alerts.

Milestone 5, insights from your own play (spec #72), is on `main` too. It brings income by source, drop tables and node yields, today's prices and the safe share of a haul, your own price history, a realised item rule, the net-worth change split, Reals in a session's value, the goal planner and personal records, dry streaks for watched items, drops across session time, and net per kill with net GPH by zone. Its in-game checks are listed in verification pass #79; the owner reported on 17 December 2026 that the testing so far looks good, and anything found later is fixed in follow-up pull requests. [CHANGELOG.md](CHANGELOG.md) lists what each milestone brought, and [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md) what comes next. The research behind the name and the target platform is in [research/](research/).

## For players

Kezan tells you how much gold a farming session earns per hour: the coin you loot plus what the items you loot are worth, and what is left after what the session costs you. Then it tells you what that loot actually sold for.

### Sessions

**A session.** Type `/kz start` where you farm, or press Start on the frame. Coin and items you loot from then on count; loot while the session is paused doesn't. Vendor purchases, repairs and flights paid while it runs, and the consumables and ammunition you use up, are its costs. `/kz stop` ends it, prints its figures one per line and opens its detail. `/kz discard` ends it without keeping it in the history, after asking. A session survives a reload, still running, and a logout, coming back paused. If you turn on AFK auto-pause in the settings, a running session pauses within a few seconds of your going AFK; you resume it yourself.

**Notes.** `/kz note Felwood herbs` gives the session a short note (60 characters at most), and `/kz note` alone clears it. You can also type one in the note box of any session's detail. The history shows each note under its start zone, and its filter box searches notes, start zones and characters.

**Kills and value per mob.** Each corpse you loot counts once as a kill of its mob, however often you open it again or skin it; herbs, veins and chests count as nodes, never kills. A session shows its kills, kills per hour, value per kill and nodes, and lists each mob with its kills, loot value and value per kill. Kezan reads loot windows, not the combat log, so a mob whose corpse holds nothing, or that someone else loots, is no kill, and a Pick Pocket counts its loot but no kill. Inside instances the game can hide which mob a corpse was: its loot still counts, and the detail says how many windows that was. Value per kill reads like "34s per kill · 6s costs · 28s net": the session's costs shared over its kills, and what each kill left; a session that isn't a raid night also shows your deaths. Hover a mob to see what one kill of it has been worth over your sessions, and the three items it gives that are worth most per kill, such as "Runecloth 0.82/kill · Pattern: Runecloth Bag 1 in 413".

**Where the loot came from.** A session splits its loot by source: mob loot, skinning, Pick Pocket, herbalism, mining, chests and other nodes, and fishing. Kezan tells them apart by what opened the loot window: a corpse, a Skinning, Herb Gathering, Mining or Pick Pocket cast, any other object, or a fishing line. A fishing window is neither a kill nor a node. Loot from no source Kezan can tell, such as won rolls, what opened items held and windows whose source the game hid, is Other; a hidden window opened by a Skinning, Herb Gathering, Mining or Pick Pocket cast still goes to that source. The Sources tab of a session's detail lists each source with its value, its share of the loot (raw gold and looted item value), its coin and its items' value; hover a row for its items. The copied session gets a line such as "Sources: mobs 41g · herbalism 23g · skinning 12g". A session stopped before this version has no Sources tab.

**Dry streaks.** Type `/kz watch` and shift-click an item, such as a pattern you farm for, and Kezan counts the kills since it last dropped, while a session runs: kills of the mobs whose drop tables hold it, else of the last mob or boss the session killed, else from its first drop; it says which. A drop credited to nothing (no mob, node, Pick Pocket, gathering or fishing) within three minutes of a boss kill is that boss's, so a dungeon boss's drop counts boss kills. A boss whose item dropped both from its corpse and from a hidden window counts each kill once: the first corpse window with a new kill, or hidden window that can be a corpse's (one no cast or item opened), you open within three minutes of a boss kill decides it: a corpse window holding that one kill is the boss's corpse, while such a hidden window or a corpse window with several kills names none, and no later corpse is taken. When the item drops, the chat says "[Pattern: Runecloth Bag] dropped after 61 kills (your rate 1 in 38)." Your rate comes from your own kills and the corpses that gave the item, over every character's sessions; add `1/400` after the item to use a rate of your own. The item's tooltip says "Kezan: dry for 61 kills · your rate 1 in 38 · about 1 streak in 5 lasts this long", and the frame's Watched row shows the first watched item. `/kz watch` alone lists the watched items with their longest streak, and `/kz unwatch` and the item stops watching one. Watches are shared by all your characters.

**Drops across session time.** Every session's detail has an Over time tab: a row per quarter hour of active time, "0–15 min", with its active time, kills, GPH and Drops/100 kills, the corpses that gave any item per 100 kills. A mob's drop table adds "Over session time": the same rate in the first 15 minutes of your sessions, 15–30, 30–60 and past 60 minutes, with the kills behind each, and a verdict, the first band against the last band with at least 50 kills (else the last with any): "fewer drops late in sessions", "more drops late in sessions", "no sign of a change" or, under 50 kills in either, "too few kills to tell"; when few corpses in a band would differ, as for an item nearly every corpse gives, an exact test decides, so a handful of drops can't fake a change. It counts corpses, not value, so a price move can't fake a decline. A session stopped before this version has no Over time tab.

**Raid nights.** A session you start inside a raid, or with `/kz start raid`, is a raid night; `/kz raid`, the Raid night box in a session's detail or the frame's right-click menu marks any session as one, and `/kz raid off` unmarks it. A raid night records every boss pull (a kill, a wipe, or unknown when its end wasn't seen) and your deaths, and puts each consumable used, repair and other cost under the pull it happened in or between pulls. Its detail shows the cost per boss, a Bosses and a Pulls tab, and what the night cost in hours of your own farming: its costs over the net GPH of your sessions that aren't raid nights, over the 30 days before. Turn on "Start a raid night when I enter a raid" and Kezan starts one when you walk into a raid with no session, pauses it when you leave, and resumes it when you go back in within 12 hours, in the same raid and raid week; a repair on the way out counts as the night's cost.

**Reals.** Tarnished Undermine Reals, which dungeon bosses drop, count in a session's total and GPH: the Reals you gain while it runs, less those you spend, times the value of a Real. A Real is worth what the Damaged Undermine Supply Crates you open in sessions gave, per 5 Reals each crate costs: your crate rate. `/kz real 1g28s` sets a value of your own instead, and `/kz real auto` goes back to the crate rate. Until there is either, Reals are counted but their value is unknown and counts 0. A Real you gain within two minutes of a boss kill is that boss's. A crate bought with the session's Reals and opened in it counts its contents as loot, since the Reals it cost already came off the session's. The session detail shows "Reals 13 (about 17g) · 9 an hour", the Reals gained per hour, and under it each boss's Reals; `/kz stop` prints them before the total, and the frame has a Reals row.

**Re-pricing.** A stopped session keeps the item values it had at stop. Re-price, in its detail, values its items, consumables used and Reals again at today's item values, settings and value of a Real, after asking; raw gold, spending and quantities never change, and the detail says when it was re-priced. An item the game hasn't loaded yet keeps its value, and Kezan says how many did. To see what a stopped session's loot is worth today without re-pricing it, read its detail (see [What your loot is worth now](#what-your-loot-is-worth-now)).

### The frame

The small movable window with the running session's figures and its Start, Pause, Resume and Stop buttons; Stop asks first. Kezan's icon in its top right corner opens Kezan as the minimap button does: left-click opens or closes the main window, right-click the settings. Its rows are active time, raw gold, looted item value, **Reals** (while the session has gained or spent any: how many, and about what they are worth, such as "13 (about 17g)"), total and GPH, then:

- **Last 10 min**: GPH over the last 10 minutes of active time, so you see how the farm goes now;
- **GPH w/o top drop**: GPH without the session's most valuable item, so one lucky drop doesn't flatter it;
- **Costs**: spending plus consumables used, so that Total less Costs is net gold, and **Net GPH**;
- **XP per hour**: the experience you gain per hour of active time and the time to your next level at that rate, below the level cap;
- **Watched**: the first item you watch, while you watch one: its dry streak beside the average one, such as "Pattern: Rune…: dry 61 · avg 38"; the item's tooltip says how often a streak that long happens.

The settings hide each of these, and the Reals row. A line under the title says how the number is priced, such as "Auctionator · AH cut 5% · 3 stale", in orange when some items have a stale price or values are vendor values only. A pinned gold goal shows as a line at the frame's foot, such as "Epic riding 640g / 1000g · 6h 20m". The Compact layout shrinks the frame to two lines, the state and active time with small buttons, and the total and GPH (net GPH while costs are shown); hover it for every figure. The settings can lock the frame in place.

**Valuable-drop alerts.** While a session runs, a drop worth at least 10 gold (quantity times item value) plays the raid warning sound and shows "Valuable drop" with the item and its value in the middle of the screen. `/kz alert 25g` sets another amount and turns the alert on, `/kz alert off` turns it off and `/kz alert` alone says how it is set. A drop whose item hasn't loaded yet waits up to 10 seconds for its value; if the value still isn't known by then, it doesn't alert.

### The main window

It opens from the minimap button, the addon compartment, the icon in the frame's corner or `/kz open`. Drag the grip in its bottom right corner to make it taller, for longer lists; `/kz reset` puts it back. Its sections, top to bottom:

- **Session**: the current session, live, with the same detail a stopped session has: its figures, its kills, its sold line and note, and its items, newest looted first or by value, with how each was priced. Its buttons pause, resume, stop, discard and copy it; with no session, Start.
- **History**: every character's stopped sessions, or this character's alone, newest first, with total, GPH and net GPH; the filter box finds sessions by note, start zone or character. Hover a row for its start zone and time in full. Click one for its detail: its figures, from raw gold to net GPH, and tabs for its items by value (with how each was priced: the price source and age of its AH value, or the item rule), its spending by category and consumable used, where its loot came from, its kills and drops by quarter hour, its mobs and nodes, and a raid night's bosses and pulls. Right-click an item to give it an item rule. Copy shows the session as plain text, selected, for Ctrl+C and a paste into Discord or a forum. Re-price and Delete ask first.
- **Zones**: the history by start zone, for this character or all characters: sessions, active time, total, GPH, best GPH, net GPH (net gold over active time), Today, the GPH of those sessions at today's item values, and your deaths there outside raid nights. Click a heading to sort by it. Hover a row for when the zone was last played and the items that fell and rose most in value since.
- **Mobs**: the history and the current session by mob, for this character or all characters: kills, sessions, value per kill, net per kill (each session's costs shared over its kills) and the start zone where a kill was worth most. Click a heading to sort by it. Click a mob for its drop table over the same sessions: each item it gave, its units per kill, its chance per kill such as "1 in 38", a mark of how far to trust that chance (Rough when under 5 corpses gave it, Fair under 20, Solid from 20) and its value per kill. An item you opened since, such as a clam, keeps its units and chance, and its value counts only the units you kept. A chance with "~" comes from sessions kept before Kezan counted corpses. The Dry column shows the kills since each watched item last dropped; right-click a row to watch its item from that mob, or to stop watching it. Under the table, Over session time (see [Sessions](#sessions)). Back returns to the list.
- **Nodes**: the history and the current session by kind of gathering node, for this character or all characters, each named by the item it gives most of: how many you opened, in how many sessions, value per node, time per node and nodes per hour of active time. Click a heading to sort by it. Click a node for what it gives: each item's units per node, chance per node and mark, as in a mob's drop table.
- **Raids**: your stopped raid nights by raid week, newest first, each week and night with its pulls, kills, wipes, deaths, consumables used, repairs and cost. Click a night for its detail; Back returns here. The current raid night is in the Session section until it stops.
- **Sales**: your auction house postings and what became of them, for this character or all: Listings still up, postings Awaiting mail (ended, sold, expired or cancelled, their mail not yet taken), the Activity of sales, expiries and cancellations, and per Item its units posted, sold and expired, its sell-through, and what a unit sold for against Kezan's estimate. Right-click an item of which at least 3 units have sold with an estimate, on average below its value without item rules, to value it at what it sells for (see [Item values](#item-values)).
- **Ledger**: income, spending and net by money category, such as loot, vendor, auction house and repairs, for today, the last 7 days, the last 30 days or all time, for this character, this faction or all characters.
- **Net worth**: each character's gold and the value of its bags, its bank and, where Kezan has them, its mail and AH listings (the mail's gold, sales' money included, as of the last time you opened that character's mailbox, less what you took since; an inbox shows at most 50 mails, and the figure says so when there are more), with its net worth and how it changed over 7 and 30 days; totals per faction and overall, with an Account bank line, when your account has one, that counts in the overall total only. Hover a row for when each was last seen and what each change was made of, such as "Last 7 days +210g: gold +140g · goods +70g, of which price moves -30g": gold is the change in coin, goods the rest, and price moves the part of the goods that came only from item values moving, on the units held then. Hover a faction's total or the overall total for the same, added up. Kezan keeps each day's items for 31 days, so a change from an older snapshot, or from one kept before this version, shows without the split. Click a row for every item the character holds, most valuable first. Right-click a character you deleted or renamed to leave it out of net worth: its gold and items then count in no total, nor in goals for all characters, until you bring it back from the Left out line or log in to it. Kezan sees a character's bank only while it is open; with Syndicator, other characters' bags, bank and mail come from Syndicator.
- **Goals**: your gold goals, each a sum of gold for this character or all characters, with a progress bar, what is left and an ETA at your recent net GPH. Add one here or with `/kz goal 1000 Epic riding`; Pin shows it on the frame, and Remove asks first. Kezan says once when a goal is reached. Under each goal not yet reached, Kezan plans it: "Farms: 6h in Felwood or 9h in Winterspring", the time each of your three best start zones by net GPH over the last 30 days (each farmed 30 minutes or more, raid nights left out) takes to make what is left, and "Weeks: raids cost you 180g a week · about 3 weeks", at what your sessions netted a week over the last 28 days (or since your first session, if you started within them) less what your raid nights cost a week.
- **Records**: your personal bests, for this character or all characters: best GPH and net GPH overall and in each start zone, most kills in a session, biggest top drop, longest session, the best value per kill in a session (in sessions with 20 kills of it or more) of the 10 mobs you killed most that have one, and each gold goal reached after you added it, with how long it took and how long you farmed meanwhile (raid nights left out of that time). A session under 15 minutes of active time sets no record. Click a record for its session's detail; Back returns here. When a session you stop beats a record of its character, Kezan says so, at most three lines: "New record: best net GPH in Felwood, 74g/h (was 61g/h)".
- **Item rules**: your item rules, each valuing one item at its vendor value, at a fixed price, at a percent of its value or not at all. Add a rule by shift-clicking an item into the item box, and remove one with Remove rule; a percent rule comes from the Sales section or `/kz value`. A rule changes values from now on; stopped sessions keep theirs until you re-price them.

Right-click the minimap button or the frame's icon, or press Settings in the main window, to open the settings. With a broker display such as a datatext panel, Kezan also shows its GPH there.

### Estimated versus sold

Post your loot at the auction house as you always do. Kezan sees each post the auction house confirms and ties it to the sessions of that character that looted the item, oldest first. A sale counts once, when you take its money from the mailbox, by hand, with Open All or with an open-all addon; an expired or cancelled auction counts when you take the item back. A session's detail then reads like "Sold 34 of 120 for 412g (estimated 450g, -8%) · 20 expired · 66 still listed", and its items say how many sold. The estimate is at the session's item values from stop, even after a re-price. A post made while Kezan wasn't loaded is never seen, so its sale is listed but settles nothing.

### What your loot is worth now

A stopped session's detail says what its loot is worth at today's item values, beside its values at stop, such as "At today's prices: 38g/h (-38%) · biggest faller: Arcane Crystal -53%", once the change is 1% or more. Raw gold counts the same then and now; Reals count at their value at stop then and at today's value of a Real now (at their value at stop while it is unknown). Nothing is saved: Re-price keeps today's values if you want them. Hover the line for both totals and the biggest riser. The Zones section's Today column does the same for each zone.

Every session's detail, the current one too, and its copied text also say what part of its haul is safe and what part needs the auction house, such as "Haul 120g: 46g safe (coin and vendor) · 74g needs the AH · about 3 days to sell at region rates (slowest: Runecloth)", the AH part left out when none of it needs the AH. Safe is the raw gold and the items valued at their vendor value, which a merchant pays; the AH values, fixed prices and disenchant values need the AH. The days come from TradeSkillMaster's region sales per day, when TSM is loaded: the units of the slowest item over how many sell a day.

### Item values

An item's item rule comes first. Without one, a poor-quality or soulbound item takes its vendor value. Any other item takes its auction house value from the price source you choose, net of the auction house cut, or its vendor value when the source has no price for it or no price addon is installed. Tradable uncommon and rare armor and weapons can take their disenchant value instead, as you choose.

With TradeSkillMaster loaded, whatever your price source, an item's price detail and tooltip say how fast it sells, such as "Sells 3.2/day · sale rate 12% (TSM region)". Turn on "Value slow sellers at vendor value" and a tradable item whose sale rate is below the threshold you pick (5% by default) takes its vendor value, marked "Slow seller".

An item rule can also value an item at a percent of the value it would have without the rule: what it really sells for. In the Sales section's Items view, right-click an item of which at least 3 units have sold with an estimate, on average below its value without the rule, and choose "Value at what it sells for (83%)", or type `/kz value <item> 83%`. Its Priced column then reads "Rule 83%".

Consumables used are valued at their buying price by default: what replacing them costs, their AH value with no AH cut taken off. You can value them at their selling price instead, as looted items are. Item rules apply either way, except a percent rule: it says what an item sells for, so it applies only at the selling price.

Item tooltips show Kezan's value, how it was found, how fast the item sells, your own values at stop for it over the last 10 stopped sessions of any character that looted it, such as "Your values at stop (9 sessions): 18g to 14g (-22%)", and how many the current session has looted. A watched item's tooltip adds its dry streak.

### Commands

`/kz` or `/kz help` lists them; `/kezan` works too.

| Command | What it does |
|---|---|
| `/kz start` | Start a session; `/kz start raid` starts a raid night. |
| `/kz pause`, `resume` | Pause or resume the session; loot while paused doesn't count. |
| `/kz stop` | Stop the session, print what it earned and show its detail. |
| `/kz discard` | End the session without keeping it in the history, after asking. |
| `/kz note <text>` | Give the session a short note; `/kz note` alone clears it. |
| `/kz raid`, `raid on`, `raid off` | Mark the session as a raid night, or unmark it. |
| `/kz last` | Show your latest session's detail again. |
| `/kz watch <shift-clicked item> [1/400]` | Watch an item (an item link, not an item ID): count the kills since it last dropped, at your rate or one you type; `/kz watch` alone lists the watched items. |
| `/kz unwatch <shift-clicked item>` | Stop watching an item. |
| `/kz show`, `hide` | Show or hide the frame. |
| `/kz open` | Open or close the main window. |
| `/kz reset` | Put the frame and the main window back in their default places, and the main window back to its default height. |
| `/kz goal <gold> [name]` | Add a gold goal for this character, such as `/kz goal 1000 Epic riding` or `/kz goal 250g50s`; `/kz goal` alone lists your goals with their progress, ETA and plan. |
| `/kz value <item> vendor\|ignore\|<price>\|<percent>%\|remove` | Give an item an item rule, such as `/kz value <item> 83%` to value it at 83% of its value, or remove it (`auto` also removes it); `/kz value` alone lists the rules. |
| `/kz alert <amount>\|on\|off` | Set the valuable-drop alert's threshold and turn it on, such as `/kz alert 7g50s`, or turn it on or off; `/kz alert` alone says how it is set. |
| `/kz real <value>\|auto` | Set the value of a Real, such as `/kz real 1g28s`, or go back to your crate rate with `auto`; `/kz real` alone says how it is valued. |
| `/kz tsm <price string>` | Set the TradeSkillMaster price string; `/kz tsm` alone prints it. |

### Settings

Options > AddOns > Kezan, in five sections:

- **Item values**: the price source (Automatic by default: the first price addon loaded), and TradeSkillMaster's price string when TSM is the source; the auction house cut taken off AH values; whether stale prices give way to the vendor value; what uncommon and rare gear is valued at (AH value, disenchant value or the higher); with TSM loaded, whether slow sellers take their vendor value and below what sale rate; and whether consumables used are valued at their buying or their selling price.
- **GPH frame**: whether the frame is shown, its layout (Full or Compact), its Costs and Net GPH rows, its GPH w/o top drop, Last 10 min, XP per hour, Reals and Watched rows, and whether it is locked in place; and Reset positions, which puts the frame and the main window back in their default places, and the main window back to its default height.
- **Sessions**: whether the session pauses when you go AFK, and whether a raid night starts when you enter a raid (both off unless you turn them on).
- **Alerts**: whether valuable drops alert you, and from what value.
- **Display**: whether item tooltips show Kezan's lines (value, sales speed, your values at stop, this session's count), whether mob tooltips show value per kill and the items worth most per kill, and whether the minimap button is shown.

## Start here

Set up the addon for development (below); `/kezan` in game prints the version. The in-game checks of milestones 1 to 4 are done; milestone 5's are pending, listed in its verification pass, #79. Plan section 6 records the open questions and how they were settled.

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
- [Architectural decisions](docs/adr/): price addons are optional and called only through their public APIs (0001); the Forever client comes first (0002); session logic is plain Lua tested with busted (0003); a session counts loot when it arrives (0004); the minimap button is hand-rolled and LibDataBroker is never embedded (0005); money changes are put in a category by what was open (0006); sales are kept as postings and sales tied to the sessions that looted them (0007).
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
  ZoneStats.lua          the history by start zone
  TodayValues.lua        a stopped session's loot at today's prices
  Haul.lua               the safe and AH shares of a haul, and days to sell
  PriceHistory.lua       an item's own values at stop across sessions
  SessionText.lua        a session as plain text, durations, and the frame's priced-by line
  Consumption.lua        consumables used
  Ledger.lua, MoneyContext.lua
                         the gold ledger, and the money category of a change
  NetWorth.lua           inventory snapshots, net worth and its change split
  Sales.lua              postings and sales tied to sessions (ADR 0007)
  Goals.lua              gold goals, their ETA and plan
  Records.lua            personal records
Kezan.lua                in-game layer: entry point; event, command and price-source registries
Text.lua, Windows.lua    in-game layer: shared text helpers and window style
Lifecycle.lua            in-game layer: login, reload and logout
Chat.lua                 in-game layer: chat-event adapters
Money.lua                in-game layer: changes of money, for the ledger and the session
ItemFacts.lua            in-game layer: item facts from the game
Tooltip.lua              in-game layer: Kezan's value on item tooltips
*Prices.lua              in-game layer: price-source adapters, one per price addon
                         (Auctionator, Tsm, Goldwright, Ahledger, AuxForever, AuctionMaster)
OpenedItems.lua          in-game layer: which item a loot window was opened from
LootSources.lua          in-game layer: where each loot window's loot came from, and mob names
Spending.lua             in-game layer: a session's spending and consumables used
Inventory.lua            in-game layer: bag and bank snapshots, and the net worth report
SyndicatorInventory.lua  in-game layer: other characters' inventories from Syndicator
Sales.lua                in-game layer: postings, sales and returns at the AH and the mailbox
Commands.lua             in-game layer: the /kz session commands, discard, note and last
AfkPause.lua             in-game layer: AFK auto-pause, off by default
Experience.lua           in-game layer: XP per hour
Alerts.lua               in-game layer: the valuable-drop alert and /kz alert
Frame.lua                in-game layer: the GPH frame, Full and Compact
MinimapButton.lua        in-game layer: minimap button and addon compartment entry
Settings.lua             in-game layer: the Settings panel
MainWindow.lua           in-game layer: the main window and its sidebar
ListView.lua             in-game layer: the tables the main window's sections share
SortableTable.lua        in-game layer: a table its headings sort, for the Zones, Mobs and Nodes sections and drop tables
SessionDetail.lua        in-game layer: the session detail view the Session and History sections share
Raid.lua                 in-game layer: raid nights, auto-start, /kz raid and the detail's raid tabs
Reals.lua                in-game layer: reading Reals, the detail's Reals block and /kz real
Session.lua              in-game layer: the Session section
History.lua              in-game layer: the History section
Values.lua               in-game layer: the Item rules section and /kz value
Zones.lua                in-game layer: the Zones section
DropTable.lua            in-game layer: the drop table drill-down the Mobs and Nodes sections share
Mobs.lua                 in-game layer: the Mobs section, kill figures and mob tooltips
Nodes.lua                in-game layer: the Nodes section
IncomeSources.lua        in-game layer: the session detail's Sources tab
RaidsSection.lua         in-game layer: the Raids section
Gold.lua                 in-game layer: the Net worth section
Goals.lua                in-game layer: the Goals section, the frame's goal line and /kz goal
RecordsSection.lua       in-game layer: the Records section and the records a stopped session beat
Ledger.lua               in-game layer: the Ledger section
SalesSection.lua         in-game layer: the Sales section and the detail's sold line
TodayPrices.lua          in-game layer: the detail's lines on today's prices and the safe share
Watch.lua                in-game layer: /kz watch, the drop line, the Dry column and the Watched row
OverTime.lua             in-game layer: the detail's Over time tab and a drop table's Over session time
DataBroker.lua           in-game layer: the LibDataBroker feed
spec/                    busted tests of the session core, and their fakes (spec/support/)
Media/                   Kezan's icon: Kezan.tga (the K coin in its frame) and KezanCoin.tga
                         (the coin alone, for the minimap button), 128 px
  source/                the SVGs they are drawn from; not shipped
.luacheckrc              lint rules, including the session core's
.pkgmeta                 release packaging: what the addon zip holds
.github/workflows/       CI: luacheck and busted; release: the zip, on a v* tag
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
