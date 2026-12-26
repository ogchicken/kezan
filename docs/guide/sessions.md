# Sessions

How a session counts your gold, and what it keeps of your farm, your raid nights and your dungeon runs.

## Starting and stopping

Type `/kz start` where you farm, or press Start on the frame. Coin and items you loot from then on count; loot while the session is paused doesn't.

If you forget, Kezan says so in chat at the third corpse or node you loot: once a pause, with how long the session has been paused and how to go on, or once a login when you have no session. "Remind me when loot isn't counted" in the settings turns that off.

Vendor purchases, repairs and flights paid while it runs, and the consumables and ammunition you use up, are its costs. An item you sold to a vendor and buy back is no cost.

Bought a mount or a recipe on the way? Click it under Vendor purchases in the session's Spending tab to leave it out of the costs; net gold, net GPH, records and goals follow. Click it again to count it. It works while the session runs and after it stopped, for its 8 largest purchases. Units of it you used up in the session still count 0 among the consumables.

`/kz stop` ends it, prints its figures one per line and opens its detail. `/kz discard` ends it without keeping it in the history, after asking. A session you stop within a minute with nothing in it isn't kept either.

A session survives a reload, still running, and a logout, coming back paused. If you turn on AFK auto-pause in the settings, a running session pauses within a few seconds of your going AFK; you resume it yourself.

## Your usual here

Once you have 3 earlier sessions of 10 minutes or more in a start zone, a session's detail and `/kz stop` say how its net GPH stands against their median, such as "+12% on your usual 54g here (9 sessions)".

The sessions of all your characters count; raid nights, and sessions with a [price to check](loot-and-values.md#prices-to-check), don't. The line in the detail turns green or red from 5 earlier sessions on; with fewer it is a rough guide.

Sessions from before you had a price addon count your loot at vendor value, so the first one after looks far better than your usual, and like a record. [Re-price](#re-pricing) the older ones to compare like with like.

## Correcting the zone

A session counts for the zone it started in, so one you began in the city on the way counts for the city. `/kz zone Winterspring` puts it right, for the stopped session you have open in the main window, else the current one, else the last one stopped.

The history, the zones, your usual here and your records follow. A raid night goes by its raid, so its zone stays.

## Other gold

Money from quests, and from trades less what you gave, shows as "quests 3g 20s · trades 15g (not in GPH)" in a session's detail, its copied text and `/kz stop`. You didn't farm it, so it is in no total.

## Notes

`/kz note Felwood herbs` gives the session a short note (60 characters at most); `/kz note` alone shows it and `/kz note clear` clears it. A note you are typing stays with its session, even if that one stops or is set aside meanwhile.

You can also type one in the note box of any session's detail. The history shows each note under its start zone, and its filter box searches notes, start zones and characters.

## Kills and value per mob

Each corpse you loot counts once as a kill of its mob, however often you open or skin it. Herbs, veins and chests count as nodes.

A session shows its kills, kills per hour, value per kill and nodes, and lists each mob. Value per kill reads like "34s per kill · 6s costs · 28s net", the session's costs shared over its kills. A session that isn't a raid night also shows your deaths.

Hover a mob to see what one kill of it has been worth over your sessions, and the three items it gives that are worth most per kill.

Kezan reads loot windows, not the combat log, so a mob whose corpse holds nothing, or that someone else loots, is no kill. Inside instances the game can hide which mob a corpse was: its loot still counts, and the detail says how many windows that was.

## Where the loot came from

A session splits its loot into mob loot, skinning, Pick Pocket, herbalism, mining, chests and other nodes, and fishing. What Kezan can't place, such as won rolls and what opened items held, is Other.

The Sources tab of a session's detail lists each source with its value, its share of the loot, its coin and its items' value; hover a row for its items. The copied session gets a line such as "Sources: mobs 41g · herbalism 23g · skinning 12g".

## Dry streaks

Type `/kz watch` and shift-click an item, such as a pattern you farm for, or type its name or item ID, and Kezan counts the kills since it last dropped, while a session runs.

It counts kills of the mobs whose drop tables hold the item; if there are none, of the last mob or boss the session killed; and if there is none either, it starts at the first drop. It says which. Loot from no known source within three minutes of a boss kill is that boss's, so for a dungeon boss's drop it counts boss kills.

When the item drops, the chat says "[Pattern: Runecloth Bag] dropped after 61 kills (your rate 1 in 38)."

Your rate comes from every character's sessions, and is called rough until the item has dropped 5 times; add `1/400` after the item to use a rate of your own.

The item's tooltip says "Kezan: dry for 61 kills · your rate 1 in 38 · about 1 streak in 5 lasts this long", and the frame's Watched row shows the first watched item.

`/kz watch` alone lists the watched items with their longest streak, and `/kz unwatch` and the item stops watching one. All your characters share the list.

## Drops across session time

The Over time tab of a session's detail has a row per quarter hour of active time, with its kills, GPH and Drops/100 kills: the corpses that gave any item, per 100 kills.

A mob's drop table adds "Over session time": the same rate in the first 15 minutes of your sessions, 15–30, 30–60 and past 60 minutes, and a verdict: "fewer drops late in sessions", "more drops late in sessions", "no sign of a change" or "too few kills to tell".

It counts corpses, not value, so a price move can't fake a decline.

## Raid nights

A session you start inside a raid, or with `/kz start raid`, is a raid night. `/kz raid`, the Raid night box in a session's detail or the frame's right-click menu marks any session as one, and `/kz raid off` unmarks it.

A raid night records every boss pull (a kill, a wipe, or unknown when its end wasn't seen) and your deaths, and puts each consumable used, repair and other cost under the pull it happened in, or between pulls.

Its detail shows the cost per boss, a Bosses and a Pulls tab, and what the night cost in hours of your own farming, at the net GPH of your other sessions over the 30 days before.

With "Start a raid night when I enter a raid" on, Kezan starts one when you walk into a raid, pauses it when you leave, and resumes it when you go back in within 12 hours, in the same raid and raid week. A repair on the way out counts as the night's cost.

## Dungeon runs

While a session runs, Kezan keeps each run of a five-player dungeon: its time, loot, costs, net gold, deaths and bosses. The Runs tab of the session's detail lists them.

Above the tabs each dungeon shows its medians over the last 10 complete runs, once there are 3: net gold, time, and the time with resets, from one entry to the next, with the net GPH that gives.

Going back in continues the same run, as after a death. A new one starts when you go in after the dungeon was reset, or after an hour outside.

When a boss that died already dies again, Kezan knows it missed a reset and splits the run. If two runs still count as one, `/kz run new` or a click on the run in the tab splits them; a click also joins a run to the one before, unless they were at different difficulties. The session's totals stay the same.

A run marked `*` is partial, as Kezan can't have seen all of it: you started, paused or resumed the session inside, or logged out there. The medians leave it out.

Repairs you pay between runs are shared out over the runs.

## Setting a session aside

`/kz aside` puts the current session aside, so that you can start another, for a raid or a friend's dungeon. `/kz back` returns to it as it was, running or paused; the session you were in stops and is kept in the history.

Both are also in the frame's right-click menu and in the Session section, which ask first when going back would stop a session.

A session set aside counts nothing meanwhile, and stays through reloads and logouts. Each character can have one.

The frame shows its active time and net gold, such as "Set aside: Felwood" and "42m · 18g". Mobs, nodes, dungeon runs, item pages, sales and goals count it; the history, the zones and your records wait until it stops.

### Letting Kezan set it aside

Two settings, both off unless you turn them on, set your session aside for you:

- **Start a raid night when I enter a raid**: entering a raid sets your session aside and starts the raid night. Leaving only pauses the night, as you may go back in, so your session doesn't return by itself: `/kz back` returns to it when you are done raiding.
- **Give each dungeon a session of its own**: entering a five-player dungeon sets your session aside and starts one for the dungeon. When you leave alive, yours goes on. The dungeon's waits an hour for your next run there, then stops and is kept. If you stopped yours meanwhile, there is none to go back to: the dungeon's session goes on outside, and Kezan says so once. With no session running or paused, it does nothing. The time with resets counts the time between two runs by the clock, up to 10 minutes; after a longer break the run has none.

### When one is already set aside

If you already have a session set aside and enter a raid or a dungeon while in another you started, Kezan leaves both alone and says so: no raid night starts, and the dungeon counts in the session you are in while that one runs.

While it is paused, by you, by a login, or as a raid night is when you leave the raid, nothing counts in the dungeon. Kezan says that too, with or without the dungeon setting, unless you turned off the reminder that loot isn't counted, and what to type: `/kz resume` counts the dungeon in the paused session, and `/kz stop`, then `/kz start`, gives it one of its own.

The one exception is a raid night you left for a break and set aside. It comes back when you enter the same raid within the 12 hours; once it is too old for that, it stops and makes room for the next.

Entering a raid also says, with that reminder on, that nothing counts there when the session you are in stays paused, as a raid night you paused yourself does.

## Reals

Tarnished Undermine Reals, which dungeon bosses drop, count in a session's total and GPH: those you gain while it runs, less those you spend, times the value of a Real.

That value is your crate rate: what the Damaged Undermine Supply Crates you open in sessions gave, divided by the 5 Reals each costs. A crate with a [price to check](loot-and-values.md#prices-to-check) in it is left out. `/kz real 1g28s` sets a value of your own, and `/kz real auto` goes back to the crate rate. Until there is either, Reals are counted but worth 0. `/kz real` says on how many crates your rate rests, and `/kz real reset` forgets those you opened so far, for when they no longer give what they did.

A crate bought and opened in the same session counts its contents as loot and the Reals it cost as spent.

The session detail shows "Reals 13 (about 17g) · 9 an hour", and under it the Reals of each boss: those you gained within two minutes of its kill.

## Re-pricing

A stopped session keeps the item values it had at stop. Re-price, in its detail, values its items, consumables used and Reals again at today's values and settings, after asking. Raw gold, spending and quantities never change, and the detail says when it was re-priced.

An item the game hasn't loaded yet keeps its value, and Kezan says how many did.

To see today's worth without re-pricing, read the detail (see [What your loot is worth now](loot-and-values.md#what-your-loot-is-worth-now)).
