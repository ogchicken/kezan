# Releasing

What the owner does to put a version of Kezan in players' hands. A pushed tag does the rest: `.github/workflows/release.yml` checks it, runs luacheck and busted, builds the zip with the [BigWigs packager](https://github.com/BigWigsMods/packager), uploads it to each store that is set up and makes the GitHub release.

The workflow had never run when this was written, on 26 December 2026: the first beta is its first test.

## Every release

1. **The version** is in two files, and the tag repeats it: `## Version:` in `Kezan.toc`, and the newest `## x.y.z` entry of `CHANGELOG.md`. CI fails while they differ. A third number (0.8.1) is for fixes, the second (0.9.0) for anything new.
2. **The changelog** is for players: 3 to 8 plain lines of what they will notice (the first release may have more), with no ticket, branch or milestone. The whole file is the text of the release on GitHub, CurseForge and Wago.
3. **Merge the pull request** once its checks pass and [the checks in the game](#checks-in-the-game) are done.
4. **Tag `main` and push that one tag**, by name. Never `git push --tags` or `--mirror`: this machine holds refs of its own that aren't for GitHub.

   ```powershell
   git switch main; git pull
   git tag -a v0.8.0-beta1 -m "Kezan 0.8.0 beta 1"
   git push origin v0.8.0-beta1
   gh run watch
   ```

5. **Look at what came out**: `gh release view v0.8.0-beta1`, and the file on each store's page.

A tag is `v` and the TOC's version, with `-beta1`, `-beta2` and so on after it for a beta. Any other stops the workflow within seconds. The packager turns a beta tag into a GitHub pre-release and a beta file on the stores, which players get only if they ask for betas. The addon in the zip says 0.8.0 either way, so ask a beta's reporter which one they have.

If the workflow stops before anything is out, put right what it names, then take the tag back (`git tag -d <tag>`, `git push origin :refs/tags/<tag>`) and tag again. Once a zip is out, its number is used up: fix it in the next beta or version.

## The first release, in order

1. **Beta without stores.** Merge, then tag `v0.8.0-beta1`. With no store set up it makes a GitHub pre-release only.
2. **Play the beta's zip**, not the checkout. Close the game and copy `Kezan.lua` out of `_forever_\WTF\Account\<account>\SavedVariables` first. Then take the junction away ([DEVELOPMENT.md](DEVELOPMENT.md#install-for-development) has the one safe command) and unpack the zip into `_forever_\Interface\AddOns`. Do [the checks in the game](#checks-in-the-game).
3. **Take the [screenshots](#screenshots).** Commit them in `docs/images/` and take the comment marks off the pictures in `README.md`.
4. **Make the [store projects](#the-stores)**, put their IDs into the TOC and their tokens into the repository's secrets.
5. **Beta with stores.** Tag `v0.8.0-beta2`: it tries both uploads as beta files.
6. **Release.** Tag `v0.8.0`.
7. **GitHub's front page.** Set the description and the homepage (the CurseForge page), and turn the empty wiki off:

   ```powershell
   gh repo edit ogchicken/kezan --description "Gold per hour, what to do with your loot and what it sold for, for World of Warcraft: Forever." --homepage "<the CurseForge page>" --enable-wiki=false
   ```

## The stores

The texts and the icon are in [store/](store/README.md). A project needs two things here, and the packager skips a store that lacks either:

| | CurseForge | Wago Addons |
|---|---|---|
| Make the project | https://authors.curseforge.com | https://addons.wago.io, developer dashboard |
| Its ID | the project page, "About Project" | under the addon's name on the dashboard, 8 letters and digits |
| Line in `Kezan.toc` | `## X-Curse-Project-ID: <number>` | `## X-Wago-ID: <ID>` |
| Token from | https://authors.curseforge.com/#/settings/api-tokens | https://addons.wago.io/account/apikeys (shown once) |
| Repository secret | `CF_API_TOKEN` | `WAGO_API_TOKEN` |

The TOC has both lines as comments: take off the leading `# ` and fill in the ID. Set each secret with `gh secret set CF_API_TOKEN` and `gh secret set WAGO_API_TOKEN`, which ask for the value; never write a token into a file.

- **CurseForge reviews a new project** before others see it. What it wants changed comes as a notification; answer that, and don't delete the project and start again. Whether it takes an upload while the first review runs isn't known here.
- **CurseForge goes first, and its failure stops everything after it**, Wago and the GitHub release too. Put it right and run the failed job again (`gh run rerun <run> --failed`). To release without CurseForge meanwhile, delete its secret and run the job again.
- **If only Wago fails**, the rest is out already, and running the job again uploads a second file to CurseForge: upload the zip to Wago by hand instead.
- Wago's rules for a project's page weren't found; read what its form asks.
- On CurseForge, name Auctionator, TradeSkillMaster and the other price addons as optional dependencies, in the project's relations.

## Screenshots

Taken in the game with real data: the mock client's pictures have stand-in icons and fonts and would show players something they won't get. Eight, in this order, for the stores' galleries; the README shows 1, 3 and 4. CurseForge shows the first ones first.

| File in `docs/images/` | Design | On screen |
|---|---|---|
| `1-live-frame.png` | Strongbox | The Live frame over a farm, at least 20 minutes in, in a zone with 3 earlier sessions: the chart with the dashed line of your usual, a drop's dot, mobs and loot. Some of the world around it. |
| `2-session.png` | Strongbox | The Session section of the same farm, its items tab open. |
| `3-four-designs.png` | All four | The same stopped session's detail in each design, four shots put together two by two. |
| `4-bag-plan.png` | Vault | The Bag plan with full bags: rows for Auction, Vendor, Keep and, on an enchanter, Disenchant. |
| `5-merchant.png` | Strongbox | A merchant's window with the panel beside it, naming two items or more. |
| `6-drop-table.png` | Vault | A mob you killed often: its drop table with chances, and a watched item's dry streak. |
| `7-ledger.png` | Account book | The Ledger over the last 30 days. |
| `8-sold.png` | Goblin workshop | A stopped session's detail with the gauge against your usual and the "Sold 34 of 120" line. |

- An English client, other addons' windows closed, the chat hidden, PNG, cut to the window with a little of the world around it.
- No character, guild or player name: hide the names in the world, and take none of Net worth, which lists your characters.
- No retouching but cutting, and putting the four together.
- If a picture shows prices from TradeSkillMaster, add "Pricing data from [TradeSkillMaster](https://tradeskillmaster.com)" to the foot of the store pages: its terms ask for the credit.

## Checks in the game

The release's pull request lists what its changes need. On top of that, before the first release and after a game patch:

1. **A stranger's start.** With the game closed, rename `Kezan.lua` in `SavedVariables`, and put it back at the end. Log in with `/console scriptErrors 1`: no error, and the frame covers nothing you need, the quest tracker least of all.
2. **A short farm.** Start; loot coin and items from a mob and a node; pause, resume and `/reload`; log out and in, which leaves the session paused; stop. The figures follow, and the session is in the History.
3. **No price addon, then Auctionator.** Items count at their vendor value without one, and at Auctionator's prices with it.
4. **A merchant, the auction house, the mailbox.** The panel beside the merchant; a posting shows in Sales; the money of a sale counts once.
5. **All four designs**, each with the Session, Bag plan and History sections open.
6. **The AddOns list** shows Kezan with its icon under Auctions, and not as out of date.
7. **`/kz info`** opens its text, and Ctrl+C copies it.

Say in the pull request what was checked and on which build. What wasn't is said too.

## A game patch

The interface number is the patch: 1.60.1 is 16001, and 1.60.2 will be 16002. `/dump (select(4, GetBuildInfo()))` prints it. A client whose number isn't in the TOC lists Kezan as out of date, and doesn't load it unless the player allows that.

Patch 1.60.2 has been on the test realm since 15 December 2026, with no date for the live game on [its page](https://warcraft.wiki.gg/wiki/Patch_1.60.2/API_changes) on 26 December.

1. **Before**: read the patch's API changes on that wiki for what Kezan calls (`.luacheckrc` lists every global) and the events it registers, and play Kezan on the test realm if you can.
2. **On the day**: `## Interface: 16001, 16002` in `Kezan.toc`. Not before: the stores don't know the new version until then, and the packager would file the zip under the nearest one they do. AGENTS.md, CODING_STANDARDS.md and the project plan name the number too.
3. Do [the checks in the game](#checks-in-the-game), 1 to 4 at the least.
4. Release it as a fix version, such as 0.8.1, with a line in the changelog: "Ready for patch 1.60.2".
5. Watch the issues and the stores' comments for a few days.

## Renewing the pinned actions

The workflows name each action by commit, with its version in a comment. To renew one, read its release notes, then take the commit of the new tag and change both, in `ci.yml` and `release.yml`:

```powershell
gh api repos/BigWigsMods/packager/commits/v2.7.0 --jq .sha
```

The packager gets the stores' tokens, so read what changed in its `release.sh`. When the game has a new patch that the packager doesn't file rightly, renewing it is the first thing to try.
