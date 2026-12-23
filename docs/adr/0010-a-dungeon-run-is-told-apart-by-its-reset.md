# A dungeon run is told apart by its reset

A player who runs one dungeon again and again wants to know what a run brings. The game has no event for a run, and on Forever 1.60.1 nothing names the copy of a dungeon the player is in: `GetInstanceInfo` gives the dungeon's ID, the same for every copy, and the IDs in creature GUIDs are obfuscated. So Kezan works out where one run ends and the next begins from what it sees, and lets the player correct it.

The rules live in the session core (`Core/Runs.lua`) and are tested with busted; `Game/DungeonRuns.lua` only tells it where the player is and what the game's lines say.

## What a run is

A run is one copy of a five-player dungeon (instance type `party`), from the first entry to the last exit. Raids stay raid nights and never make a run. A new run starts on entering a dungeon, unless the player goes back into the copy they left. That is the same copy when the instance ID is the same, the difficulty too, nothing ended the run, and the player left within the hour.

A run ends:

- when the game says the dungeon was reset, a system line matched with a pattern built from the client's own `INSTANCE_RESET_SUCCESS`, so it works in every language. The lines that say a reset failed end nothing. A reset line that names the dungeon the player still seems to be in counts if they are seen outside within 10 seconds, as the line can beat the loading screen;
- after an hour outside, or when the session stops;
- when a boss already killed in it dies again: a reset was missed, so the run is split at its last entry. With no entry since the first kill there is nowhere to split, and the run is marked partial;
- when the player says so, with `/kz run new`.

This settles the cases that look alike:

| Seen | Counted as |
|---|---|
| A death, a run back through the zone outside | The same run |
| `/reload` inside | The same run |
| A logout inside, back within the hour | The same run, partial; split at the login if a boss dies again |
| A logout inside, back after more than an hour | The old run, partial, and a new one, partial |
| Two dungeons played in turn | Two runs, each gone on with until it is reset |
| Wings that share one instance ID, such as Scarlet Monastery's | One run until a reset |
| A reset by a group leader whose line the player doesn't get | The same run, until a boss dies again or the player splits it |

## What a run holds

A run repeats what its session counted while the player was inside: active time, coin, items, spending, consumables used, Reals, deaths and bosses. No figure of the session reads it, so a session is worth the same with and without its runs, and what the runs don't hold is shown as "between runs". Items are kept as links and quantities and valued from the session, so a session re-priced re-prices its runs, and an item opened later leaves the newest run that has it.

Loot counts in the run open when it arrives, as ADR 0004 has it for sessions, with one addition: loot that arrives within a minute of leaving is still that run's, since a corpse's last lines and a won roll can come after the loading screen. If the player is in another dungeon by then, it is that one's. Deaths, spending and consumables count only inside.

Damage taken in a run is repaired outside it. So the repairs paid between runs are shared out evenly over the session's runs, as costs are over kills, and a run's net is after its share. Other costs between runs, such as flights and purchases, stay there: they may have nothing to do with a dungeon.

One record is kept per entry, not per run. A record that goes on with the run before has a flag, and joining or splitting only changes that flag. So neither can lose or double anything, and a run can be split only at an entry. Two runs known to be of different difficulties can't be joined: they were never one copy, and their dungeon would count one of them in the other's medians. Where a difficulty wasn't told, Kezan believes the player. A session keeps 100 records; later entries count as between runs.

## Which runs count in a median

A run the session can't have seen whole is partial: the session started or was resumed inside, it was paused inside, the player logged out inside, or the copy had been entered before the session started. Partial runs are listed and left out of every median. A run the session stopped in is not partial, as many players stop once the last boss is dead.

A median takes the last 10 complete runs of one dungeon at one difficulty, and is shown from 3 on, with the number of runs beside it. A median, not an average, so that one lucky drop doesn't set it. The net gold per hour is over the full cycle, from one entry to the next run's, since the time inside alone leaves out the way out, the reset and the way back.

## Entries this hour

Blizzard says each dungeon can be reset and entered at most 5 times an hour. It has not said whether that counts per character or account, or when the hour starts. So the frame says only what Kezan saw, how many copies of this dungeon this character entered in the last 60 minutes, and never how many are left. It is counted whether or not a session runs, by the same rules, one record per entry too, and kept for two hours in `KezanDB.dungeonHour`. A run split or joined by hand, whether typed or clicked, in the current session or a stopped one, corrects the copies as well: the entry is found by the character, the dungeon and the time it was made, so an older run's correction finds none. When the game itself refuses an entry, the row says when.

## Considered options

- **Telling copies apart by the zone field of a creature's GUID.** Rejected: the field is obfuscated on 1.60.1. A server ID of the copy itself is announced for 1.60.2 and would replace most of these rules once it is seen to work.
- **A new run at every entry.** Rejected: every death with a run back would make two runs, and both would look too short.
- **One record per run.** Rejected: a run joined wrongly could then never be split again.
- **Learning of a leader's reset through addon messages.** Rejected: it works only when the leader runs Kezan too, and Kezan sends nothing to other players.
- **Showing how many entries are left, or when the next is free.** Rejected: it would be a guess, and a wrong one costs the player a trip.

## What it can get wrong

- A missed reset in a dungeon farmed without killing a boss joins two runs. `/kz run new` or a split puts it right.
- The reset line must name the dungeon as `GetInstanceInfo` does. Where the two differ, only the other signs end the run.
- A boss that fires no encounter event is not listed, and can't show a missed reset.
- Two wings of one instance ID are compared as one dungeon.
- What a boss gave is what arrived in the two minutes after its kill, so it can hold a later corpse's loot.
- Loot from the zone outside in the minute after leaving counts in the run.
