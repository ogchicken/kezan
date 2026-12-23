# One session at a time, and one aside

A farmer who joins a raid or a dungeon halfway through a farm had two choices: stop the farm, or let the raid count in it. Raid auto-start refused to start while any session was current. So a character can now set its session aside, run another, and come back to the first.

The rules live in the session core (`Core/SetAside.lua`, `Core/Tracker.lua` and `Core/Raid.lua`) and are tested with busted.

## The decision

A character still has one current session, and everything it does goes there. Beside it there is one slot for a session set aside.

A session set aside is a paused one kept in another place. It gains no time, loot, costs, Reals or kills. What arrives meanwhile belongs to the session that runs, or to none (ADR 0004). `/kz back` brings it back in the state it was in: one that was running runs again. If another session is current by then, that one stops and goes into the history.

It has not stopped, so it is not in the history, the zones, the records or the raids table. Everything that already counts the current session counts it too, once: mobs, nodes, drop tables, dungeon runs, item pages, and the sessions that a sale and what else leaves the bags are tied to (ADR 0007). A goal's rate and farms count it as if it had stopped when it was set aside.

The slot is `KezanDB.setAside`, an optional table with one entry per character, removed when empty. A version before it doesn't see it: it neither shows nor harms the session, which is there again after an update. That holds for the slot alone. The current session is stopped by whichever version runs, and 0.5.0 keeps what it knows of one: the dungeon runs and the gold from quests and trades are lost for good. Kezan has no way to recover them, so the player guide (`docs/guide/older-versions.md`) says to stop both sessions, on every character, before going back.

## What was considered

| Option | Why not |
|---|---|
| Several sessions running at once | Every drop, kill and cost would need an owner, and Kezan can't know which farm a potion was for |
| A list of sessions set aside | A list is something to manage and to forget. One slot covers a farm interrupted by a raid or a dungeon |
| Swapping the two with one command | `/kz back` would then leave the raid night aside, and the player would have to remember to stop it |
| Splitting one session into parts | A stopped session's figures would have to be worked out from parts, everywhere |

## What sets one aside by itself

**A raid**, with raid auto-start on. Entering one sets the current session aside and starts a raid night. Leaving pauses the night, as before, and going back in within 12 hours resumes it, so the farm doesn't come back by itself: a corpse run and the end of the raid look alike. The line on leaving, and the one when the night stops, say that `/kz back` returns to it. A raid night set aside during a break swaps back in when the player enters that raid again in time.

**A five-player dungeon**, with a setting that is off until turned on. Entering one sets the current session aside and starts one for the dungeon. On leaving, the two swap: the first goes on, and the dungeon's waits in the slot. Going back in within the hour swaps them again, so ten runs of one farm are one session with ten runs. After the hour, or when the slot is needed, the dungeon's session stops and is kept. With no session current, a dungeon starts none: the player isn't counting.

- A ghost leaves nothing. The swap waits until the player is alive outside, so a death and the run back stay in the dungeon's session.
- The swap happens a second after the loading screen, once the last loot lines have arrived.
- Nothing swaps on the first loading screen of a login or reload.
- A session that already farms the dungeon, because it was there within the hour, isn't set aside for it.
- The dungeon's session goes on outside when there is none to swap it with, as when the player stopped the first while it waited. A line says so once, on leaving, and from then on it is a session like any other: nothing stops it by itself, and the next dungeon sets it aside. The same holds for one the player resumes outside, as after a login there, and for one they go straight on from into another dungeon with nothing behind it: it comes back on leaving that one.

## When the slot is taken

Kezan never stops a session the player set aside. `/kz aside` is refused, a raid night doesn't start, and a dungeon counts in the current session if that one runs. Each says so and what to do. Two sessions do give way, as Kezan put them there and their time is over: a dungeon's session that waits, and a raid night paused on leaving that can't be resumed any more.

Sessions swap by themselves, so another can be current by the time the player answers a question or picks from a menu. Whatever is asked about a session therefore carries its id (ADR 0007), and the core does nothing to any other: it says where that session is now instead. A note is the exception, as it can still be kept: it goes to the session it was typed for, set aside or stopped. So is money: when a quest or a trade turns out a moment later to be where it came from, it goes to the session that ran when it moved.

A session set aside must not be forgotten. The GPH frame has a row for it that no setting hides, the Session section a line with a button, the minimap button's tooltip a line, and the one line at login names it. Commands that find no session say where it is. No view shows its detail, so a row that names it, on an item's page or among a dungeon's runs, says that it is set aside and opens nothing, rather than the session current now.

A session that is paused counts nothing, in a dungeon as anywhere, and Kezan doesn't resume it: the player, a login or the end of a raid paused it. But whoever turned the dungeon setting on expects the dungeon to count. So entering one with a paused session current says that nothing counts and what to type, once for each copy. That happens when the slot is taken, when the paused session already farms the dungeon, and with the setting off. With the setting on and the slot free, the paused session is set aside like a running one, and the dungeon counts in its own. A raid says the same once, until the session is resumed: when auto-start is off, or when the paused session is a raid night that the player, a login or AFK paused.

Letting a raid night paused on leaving give way to a dungeon was considered: it would end a night the player may go back to within 12 hours.

## What it can get wrong

- Loot on its way when a session is set aside, such as a won roll, counts in the next session or in none.
- A mob looted in both sessions, as when its corpse is opened again, is a kill in each. The same happens when a session is stopped and another started.
- A potion bought in one session and drunk in the other is spending in the first and a consumable used in the second. The same is true of two sessions one after the other.
- Repairs paid while a paused raid night is set aside are not its costs.
- A session set aside counts no active time, so a run left before that has its full cycle worked out by the clock: the time outside, when it was 10 minutes or less. Longer, the player did something else meanwhile and the run has none. Farming outside for a few minutes between two runs still counts in the first one's cycle, while what it brought is in the other session.
