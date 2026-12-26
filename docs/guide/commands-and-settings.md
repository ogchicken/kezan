# Commands and settings

## Commands

`/kz` alone opens the main window. `/kz help` lists the everyday commands and `/kz help all` the rest; `/kezan` works too. A command Kezan doesn't know gets one line, with the one you likely meant.

| Command | What it does |
|---|---|
| `/kz start` | Start a session; `/kz start raid` starts a raid night. |
| `/kz pause`, `resume` | Pause or resume the session; loot while paused doesn't count. |
| `/kz stop` | Stop the session, print what it earned and show its detail. |
| `/kz aside` | Set the session aside, so that another can start. |
| `/kz back` | Go back to the session set aside. The current one, if any, stops and is kept. |
| `/kz discard` | End the session without keeping it in the history, after asking. |
| `/kz note <text>` | Give the session a short note; `/kz note` alone shows it and `/kz note clear` clears it. |
| `/kz raid`, `raid on`, `raid off` | Mark the session as a raid night, or unmark it. |
| `/kz zone <name>` | Correct the zone a session counts for: the stopped session you have open in the main window, else the current one, else the last one stopped. `/kz zone` alone says which zone that is. |
| `/kz run new` | Count a new dungeon run, when Kezan missed a reset: from your last entry while you are inside, from the next one while you are outside. |
| `/kz last` | Show your latest session's detail again. |
| `/kz report [party\|raid\|guild\|say]` | Send one line about the current session, else the last one stopped, to chat: to your raid in a raid, else to your party, unless you say where. |
| `/kz watch <item> [1/400]` | Watch an item, shift-clicked or by its item ID or a name Kezan knows: count the kills since it last dropped, at your rate or one you type; `/kz watch` alone lists the watched items. |
| `/kz unwatch <item>` | Stop watching an item. |
| `/kz show`, `hide` | Show or hide the frame. |
| `/kz open` | Open or close the main window, as `/kz` alone does. |
| `/kz settings` | Open Kezan's settings; `/kz config` and `/kz options` do too. The game doesn't open them in combat. |
| `/kz design [name]` | Choose the look of Kezan's windows, such as `/kz design vault`; `/kz design` alone lists [the four designs](windows.md#the-four-designs). |
| `/kz reset` | Put the frame and the main window back in their default places and at their default size. |
| `/kz goal <gold> [name]` | Add a gold goal for this character, such as `/kz goal 1000 Epic riding` or `/kz goal 250g50s`; `/kz goal` alone lists your goals with their progress, ETA and plan. |
| `/kz value <item> vendor\|ignore\|<price>\|<percent>%\|remove` | Give an item an item rule, such as `/kz value <item> 83%` to value it at 83% of its value, or remove it (`auto` also removes it); `/kz value` alone lists the rules. |
| `/kz cut <percent>` | Set the auction house cut taken off AH values, such as `/kz cut 5`; `/kz cut 0` takes none off. `/kz cut` alone says how it is set. It starts at 5%. |
| `/kz alert <amount>\|on\|off` | Set the valuable-drop alert's threshold and turn it on, such as `/kz alert 7g50s`, or turn it on or off; `/kz alert` alone says how it is set. |
| `/kz real <value>\|auto\|reset` | Set the value of a Real, such as `/kz real 1g28s`, go back to your crate rate with `auto`, or forget the crates opened so far with `reset`; `/kz real` alone says how it is valued. |
| `/kz tsm <price string>` | Set the TradeSkillMaster price string; `/kz tsm` alone prints it. One TradeSkillMaster can't read is not kept, and Kezan says why. |
| `/kz info` | Open a box with what a bug report needs, to copy: the versions of Kezan, the game and your price addons, your language and how Kezan is set. It names no character or realm and no gold. |

## Settings

Options > AddOns > Kezan. The first two are the [design](windows.md#the-four-designs), the look of Kezan's windows, and the main window's size, from 70% to 150%; the rest are in six sections:

- **Item values**: the price source (Automatic by default: the first price addon loaded), and TradeSkillMaster's price string when TSM is the source; the auction house cut taken off AH values; whether [stale prices](loot-and-values.md#item-values) give way to the vendor value; what uncommon and rare gear is valued at (AH value, disenchant value, the higher of the two, or vendor value); with TSM loaded, whether slow sellers take their vendor value and below what sale rate; and whether consumables used are valued at their buying or their selling price.
- **GPH frame**: whether the frame is shown, its layout (Full, Compact or Live), its size (70% to 150%), its Raw gold and Looted item value, Costs and Net GPH rows, its GPH w/o top drop, Last 10 min, XP per hour, Reals, Watched and This hour rows, and whether it is locked in place; and Reset positions, which puts the frame and the main window back in their default places and at their default size.
- **Sessions**: whether the session pauses when you go AFK, whether a raid night starts when you enter a raid, and whether each five-player dungeon gets a session of its own (all off unless you turn them on); whether Kezan reminds you when your loot isn't counted (on); and whether it follows what becomes of your loot (on).
- **Alerts**: whether valuable drops alert you, and from what value; and whether the line at login says what waits in the mail (on).
- **Bags**: whether Kezan warns at a merchant, and from what gain a stack; whether it names the stack worth least when your bags are full; and whether your free slots and bags' worth show (all on).
- **Display**: whether item tooltips show Kezan's lines (value, sales speed, your values at stop, this session's count) and what to do with the item, whether mob tooltips show value per kill and the items worth most per kill, and whether the minimap button is shown.

## When something is wrong with the saved data

Kezan checks what it saved each time you log in, and never deletes what it can't use.

- **"... of your saved data could not be read"**: part of it is damaged, such as by an edit by hand or a fault in Kezan. Kezan put those records aside in the same file, where they count in no figure, and everything else works as before. It says so once.
- **"Your saved data was written by a newer version of Kezan than this one"**: you went back to an older version, which can't read the data as the newer one keeps it. Kezan stays off and changes nothing until you update it; `/kz` says the same. An older version that can read it runs: see [Going back to an older version](troubleshooting.md#going-back-to-an-older-version).
- **"Could not start"**, with a reason: Kezan stays off for this login. Your data is kept. Please report the text.
