# Kezan

An open-source gold-making addon for World of Warcraft: Forever. While you farm it shows your gold per hour: what you loot, what that is worth, and what the session costs you. Then it says what to do with your loot, and follows what it actually sold for.

Kezan is passive: **it advises and never acts.** It sells, moves, uses and deletes nothing, never scans, posts, cancels or buys at the auction house, and opens no mail. It sends a line to chat only when you type `/kz report`.

## What it does

- **Gold per hour**, live in a small frame: coin, item value, costs and net, with your last 10 minutes and your best drop set apart.
- **What to do with your loot**: a bag plan sorts your bags into auction, disenchant, vendor and keep, and a panel warns you before you vendor something worth more elsewhere.
- **Estimated versus sold**: your auctions are tied back to the sessions that looted the items.
- **What your farms give**: figures for each mob, node, zone and dungeon, with drop chances and dry streaks for the items you watch.
- **Raid nights**: each boss pull and what the night cost you.
- **Four designs** for its windows, from a brass strongbox to a goblin workshop, changed with a click.
- **The long view**: session history, a gold ledger, every character's net worth, gold goals and personal records.

The [player guide](docs/guide/README.md) covers all of it.

## Install

There is no packaged release yet. To install from source:

1. On GitHub, choose **Code > Download ZIP** and unpack it.
2. Rename the unpacked folder to `Kezan`, so that `Kezan.toc` is directly inside it.
3. Move it into `World of Warcraft\_forever_\Interface\AddOns`.
4. Restart the game.

Price addons are optional. Kezan takes auction values from Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever or AuctionMaster, and uses vendor values without one. With Syndicator, net worth counts your other characters' bags, bank and mail too.

## Quick start

| Command | What it does |
|---|---|
| `/kz start` | Start a session where you farm. |
| `/kz stop` | Stop it, print what it earned and show its detail. |
| `/kz open` | Open or close the main window. |
| `/kz cut 5` | Take the 5% auction house cut off item values. |
| `/kz help` | List every command. |

The settings are under Options > AddOns > Kezan. See [all commands and settings](docs/guide/commands-and-settings.md).

## Status

Version 0.7.0; milestones 1 to 6 are done. The [changelog](CHANGELOG.md) says what each one brought. Found a bug? [Open an issue](https://github.com/ogchicken/kezan/issues) with the Kezan version, the game build and the Lua error text.

## Development

- [Development](docs/DEVELOPMENT.md): run Kezan from this repository, its tests and lint, and the repository layout.
- [Project plan](docs/PROJECT_PLAN.md): platform facts, scope, milestones and open questions.
- [Glossary](GLOSSARY.md), [architectural decisions](docs/adr/) and [coding standards](CODING_STANDARDS.md).
- [Agent instructions](AGENTS.md), for coding agents.

## Licence

[MIT](LICENSE). Auctionator, TradeSkillMaster, Goldwright, AHledger, auxForever, AuctionMaster and Syndicator are separate addons under their own terms; Kezan calls their public APIs at runtime and contains none of their code.

Kezan is named after the goblin homeland, seat of the trade cartels.
