# Kezan

**Gold per hour, and what to do with the loot, for World of Warcraft: Forever.** While you farm, Kezan shows what you loot, what it is worth and what the session costs you. Then it says what to do with your loot, and follows what it actually sold for.

**It advises and never acts.** Kezan sells, moves, uses and deletes nothing, never scans, posts, cancels or buys at the auction house, and opens no mail. It sends a line to chat only when you type `/kz report`.

<!-- PICTURES: taken in the game by the owner, in docs/images/ (docs/RELEASING.md says which). Once they are there, take out this line and the comment marks.
![The Live frame during a farm](docs/images/1-live-frame.png)
![The four designs](docs/images/3-four-designs.png)
![The bag plan](docs/images/4-bag-plan.png)
-->

## What it does

- **Gold per hour, live**: what you earn, what it costs you and what is left, in a small frame. Its Live layout adds a chart and your usual in that zone.
- **What to do with your loot**: a bag plan sorts your bags into auction, disenchant, vendor and keep, and a panel warns you before you vendor something worth more elsewhere.
- **Estimated versus sold**: your auctions are tied back to the sessions that looted the items.
- **What your farms give**: figures for each mob, node, zone and dungeon, with drop chances, and dry streaks for the items you watch.
- **Raid nights**: each boss pull and what the night cost you.
- **The long view**: session history, a gold ledger, every character's net worth, gold goals and personal records.
- **Four designs** for its windows, from a brass strongbox to a goblin workshop, changed with a click.

## Install

This version is for patch 1.60.1 of World of Warcraft: Forever.

Search for **Kezan** on [CurseForge](https://www.curseforge.com/wow/search?search=kezan) or [Wago Addons](https://addons.wago.io), or in the addon manager you use with them.

If you don't find it there, or would rather do it by hand:

1. Open the [releases on GitHub](https://github.com/ogchicken/kezan/releases) and download the zip named `Kezan-` and its version, not the source code.
2. Unpack it into `World of Warcraft\_forever_\Interface\AddOns`, so that `AddOns\Kezan\Kezan.toc` is there.
3. Restart the game.

To run the newest state of this repository instead, see [Development](docs/DEVELOPMENT.md#install-for-development).

## Quick start

1. Where you farm, press **Start** on Kezan's frame or type `/kz start`.
2. Farm. The frame counts what you loot. It has three layouts, which the settings switch: Full, the one it starts in; Compact, two lines; and Live, with a chart, your usual here and your mobs and loot.
3. `/kz stop` ends the session and shows what it earned.
4. `/kz open` opens the main window: the bag plan, your history and everything else.

`/kz help` lists the commands, and the settings are under Options > AddOns > Kezan. The [player guide](docs/guide/README.md) covers all of it.

## Prices

Kezan takes auction house values from another addon, so install one of these and scan the auction house as it asks: **Auctionator**, **TradeSkillMaster**, **Goldwright**, **AHledger**, **auxForever** or **AuctionMaster**. Without any, Kezan counts items at what a merchant pays.

With **Syndicator**, net worth counts your other characters' bags, bank and mail too.

## Languages

Kezan's text is English. Counting uses the game's own strings: tested outside the game with German, French, Spanish, Portuguese and Chinese ones; Russian and Korean are untested.

## Help and bugs

The [troubleshooting page](docs/guide/troubleshooting.md) answers the usual questions: no prices, a GPH that looks wrong, loot that isn't counted, a frame that has gone.

Found a bug, or missing something? [Open an issue](https://github.com/ogchicken/kezan/issues/new/choose). For a bug, type `/kz info` in the game, copy the text it opens into the issue, and add the Lua error if there was one.

What each version changed is in the [changelog](CHANGELOG.md).

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) says how, and [Development](docs/DEVELOPMENT.md) how to run Kezan from this repository, test it and find your way around it.

## Licence

[MIT](LICENSE). Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever, AuctionMaster and Syndicator are separate addons under their own terms; Kezan calls their public APIs at runtime and contains none of their code.

Kezan is named after the goblin homeland, seat of the trade cartels.
