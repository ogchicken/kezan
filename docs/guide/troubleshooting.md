# Troubleshooting

## Items have no auction house price

Kezan never scans the auction house. It reads the prices another addon has, so it needs one of Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever or AuctionMaster, and that addon needs prices.

- **"Vendor values only: no price addon"** under the frame's title: none of them is installed and turned on.
- **Auctionator, just installed**: it knows no price until you scan at the auction house. Until then every item counts at its vendor value.
- **One item has no price**: your price addon hasn't seen it for sale. It counts at its vendor value, or you give it a price with `/kz value <item> 2g`.
- **"3 stale"** under the frame's title: those prices are more than 3 days old (see [Item values](loot-and-values.md#item-values)). Scan again.
- **Several price addons**: the first setting under Item values says which one Kezan uses.

## My gold per hour looks too low

- **Items at their vendor value**, for want of a price: see above. A session's items tab says how each was priced.
- **The time**: active time runs until you pause or stop, also while you stand in town. Pause when you take a break, or turn on the AFK pause in the settings.
- **Net or gross**: Net GPH takes off repairs, purchases at merchants, flights and the consumables you used; GPH doesn't. Some addons show only the second.
- **The auction house cut**: auction house values count after the cut. It starts at 5%, a faction auction house's; set it under Item values.

A stopped session keeps the prices it had. After a scan, Re-price in its detail values it again.

## My gold per hour looks too high

- **One price nobody pays**: a single item listed at 9,999 gold can be all your price addon knows. Kezan marks one that looks far off with "Check price" (see [Prices to check](loot-and-values.md#prices-to-check)), and a session that rests on it sets no record until you decide. If the price is true, right-click the item and accept it. If it isn't, marked or not, give the item an [item rule](windows.md#item-rules), such as `/kz value <item> vendor` or `/kz value <item> 50s`; the rule counts from then on, and Re-price puts a stopped session right.
- **A lucky drop**: the frame's GPH w/o top drop leaves the best one out.
- **A short session**: a few minutes say little about an hour.
- **Items that hardly sell**: the Sales section's Items view says what yours sold for against the estimate. With TradeSkillMaster, "Value slow sellers at vendor value" is in the settings.

## My loot isn't counted

- **Is a session running?** Only what you loot while one runs counts. The frame says Paused when it is paused, which logging in does to a session you left running: `/kz resume` goes on with it, or `/kz stop` and `/kz start` begin a new one.
- **Not everything is loot**: purchases, quest rewards, and what comes from the mail, a trade or the auction house don't count, so that nothing counts twice.
- **What was in a clam or a lockbox** doesn't count if you had the clam or lockbox before the session.
- **A mob isn't in the kills**: Kezan counts the corpses you loot. One that holds nothing, or that someone else loots, is no kill.

If the chat shows "You receive loot" for an item while a session runs and Kezan doesn't count it, that is a bug: please [report it](#reporting-a-bug).

## The frame has gone

`/kz show` brings it back. If it is off the screen, `/kz reset` puts it and the main window back in their default places. "GPH frame" in the settings has its checkbox and its layout.

## Kezan doesn't answer at all

If `/kz` does nothing, look for Kezan in the game's AddOns list, on the character screen. It has to be ticked. After a game patch the list can call it out of date: get the newest version, or tick "Load out of date AddOns" meanwhile.

## The game crashed

The game writes an addon's data to disk only when you log out, exit or `/reload`. After a crash, everything since the last of those is gone: the session goes back to where it was then. No addon can change that. On a long farm, a `/reload` now and then saves it; the session goes on running.

## Backing up, and starting over

Kezan keeps its data in one file for all the characters of an account:

`World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\Kezan.lua`

Close the game first, as it writes the file when it exits.

- **Back up**: copy `Kezan.lua` somewhere else.
- **Go back to a backup**: put the copy in its place.
- **Start over**: rename `Kezan.lua`, and `Kezan.lua.bak` beside it if there is one. The next login starts empty. Sessions, prices, goals, rules and settings are all in that file, for every character.

To remove a single session, use Delete in its detail. To remove many at once, use **Delete old...** on the History's list.

## Another language

Kezan's text is English, whatever your client's language. Counting uses the game's own strings: tested outside the game with German, French, Spanish, Portuguese and Chinese ones. Russian and Korean are untested: if coin or loot isn't counted there, please [report it](#reporting-a-bug), with the line the chat shows when you loot.

## Going back to an older version

Back up `Kezan.lua` first, as above. When the newer version keeps its data in a form the older one can't read, the older one stays off, says so and changes nothing. Otherwise it runs, but doesn't know what the newer one added to the file, and can lose it. If something is wrong after going back, close the game and put the backup in place with the newer version.

## Reporting a bug

1. Type `/kz info` and copy the text it opens.
2. If there was a Lua error, copy that too. The game hides them unless you type `/console scriptErrors 1`; the addon BugSack collects them.
3. [Open an issue](https://github.com/ogchicken/kezan/issues/new/choose) with both, what you did, what you expected and what happened.
