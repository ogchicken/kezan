# Kezan

An open-source gold-making addon for World of Warcraft: Forever. It tracks a farming session: the raw gold you loot, the value of the items you loot, what the session costs you, and gold per hour before and after those costs. It also keeps a ledger of every character's gold, where it came from and where it went. Item values follow your own item rules first, then a price addon when one is installed (Auctionator, TradeSkillMaster, Goldwright, AHledger or auxForever), with the vendor value as the fallback.

Kezan is named after the goblin homeland, seat of the trade cartels.

## Status

Milestones 1 and 2 are on `main`: a session tracker with the GPH frame, and a main window with the session history, opened from a minimap button or the addon compartment. Their in-game checks are pending, in verification pass #28. Milestone 3 is complete on the `milestone-3` branch and awaits its own in-game verification pass, #40, before it merges into `main`: more price sources, item rules and price detail, the gold ledger with the Gold and Ledger sections, the Zones section, net GPH, item tooltips and disenchant value, and a LibDataBroker feed. [CHANGELOG.md](CHANGELOG.md) lists what each milestone brought, and [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md) what comes next. The research behind the name, the target platform and milestone 3 is in [research/](research/).

## For players

Kezan tells you how much gold a farming session earns per hour: the coin you loot plus what the items you loot are worth, and what is left after what the session costs you.

**A session.** Type `/kz start` where you farm, or press Start on the frame. Coin and items you loot from then on count; loot while the session is paused doesn't. Vendor purchases, repairs and flights paid while it runs, and the consumables and ammunition you use up, are its costs. `/kz stop` ends it, prints its figures and opens its detail. A session survives a reload or a logout and comes back paused. If you turn on AFK auto-pause in the settings, a running session pauses within a few seconds of your going AFK; you resume it yourself.

**The frame** is the small movable window with the running session's active time, raw gold, looted item value, total and GPH, and its Start, Pause, Resume and Stop buttons. It also shows GPH w/o top drop (GPH without the session's most valuable item), Costs (spending plus consumables used, so that Total less Costs is net gold) and Net GPH; the settings hide these rows. A line under its title says how its number is priced, such as "Auctionator · AH cut 5% · 3 stale", in orange when some items have a stale price or values are vendor values only (no price addon, or the price source set to None). The settings can lock the frame in place.

**The main window** opens from the minimap button, the addon compartment or `/kz open`. Its sections:

- **History**: every character's stopped sessions, or this character's alone, newest first, with total, GPH and net GPH; hover a row for its start zone and time in full. Click one for its detail: its figures, from raw gold to net GPH, and either every item by value, with how it was priced (the price source and age of its AH value, or the item rule), or what the session spent, by category and consumable used. Right-click an item to give it an item rule. Copy shows the session as plain text, selected, for Ctrl+C and a paste into Discord or a forum. Delete removes the session after asking.
- **Values**: your item rules, each valuing one item at its vendor value, at a fixed price, or not at all. Add a rule by shift-clicking an item into the item box, and remove one with Remove rule. A rule changes values from now on; stopped sessions keep theirs.
- **Zones**: the history by start zone, for this character or all characters: sessions, active time, total, GPH and best GPH. Click a heading to sort by it.
- **Gold**: each character's gold, with the total per faction and overall.
- **Ledger**: income, spending and net by money category, such as loot, vendor, auction house and repairs, for today, the last 7 days, the last 30 days or all time, for this character, this faction or all characters.

Right-click the minimap button, or press Settings in the main window, to open the settings. With a broker display such as a datatext panel, Kezan also shows its GPH there.

**Commands.** `/kz` alone lists them; `/kezan` works too.

| Command | What it does |
|---|---|
| `/kz start`, `pause`, `resume`, `stop` | Start, pause, resume or stop a session. |
| `/kz last` | Show your latest session's detail again. |
| `/kz show`, `hide` | Show or hide the frame. |
| `/kz open` | Open or close the main window. |
| `/kz reset` | Put the frame and the main window back in their default places. |
| `/kz value <item> vendor\|ignore\|<price>\|remove` | Give an item an item rule, or remove it (`auto` also removes it); `/kz value` alone lists the rules. |
| `/kz tsm <price string>` | Set the TradeSkillMaster price string; `/kz tsm` alone prints it. |

**Item values.** An item's item rule comes first. Without one, a poor-quality or soulbound item takes its vendor value. Any other item takes its auction house value from the price source you choose, net of the auction house cut, or its vendor value when the source has no price for it or no price addon is installed. Tradable uncommon and rare armor and weapons can take their disenchant value instead, as you choose.

**Settings** (Options > AddOns > Kezan), in three sections:

- **Item values**: the price source, and TradeSkillMaster's price string when TSM is the source; the auction house cut taken off AH values; whether stale prices give way to the vendor value; and what uncommon and rare gear is valued at (AH value, disenchant value or the higher).
- **GPH frame**: whether the frame is shown, its Costs and Net GPH rows, its GPH w/o top drop row and whether it is locked in place; Reset positions, which puts the frame and the main window back in their default places; and whether the session pauses when you go AFK (off unless you turn it on).
- **Display**: whether item tooltips show Kezan's value, and whether the minimap button is shown.

## Start here

Set up the addon for development (below); `/kezan` in game prints the version. The work waiting is in game: verification pass #28 runs the deferred checks of milestones 1 and 2, and pass #40 those of milestone 3, on the `milestone-3` branch. Plan section 6 lists the open questions that need the live client.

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
- [Architectural decisions](docs/adr/): price addons are optional and called only through their public APIs (0001); the Forever client comes first (0002); session logic is plain Lua tested with busted (0003); a session counts loot when it arrives (0004); the minimap button is hand-rolled and LibDataBroker is never embedded (0005); money changes are put in a category by what was open (0006).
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
  Items.lua, Valuation.lua, ItemRules.lua, Disenchant.lua
                         a session's items and how each is valued
  StoredSession.lua      stopped sessions: history rows and session detail
  ZoneStats.lua          the history by start zone
  SessionText.lua        a session as plain text, and the frame's priced-by line
  Consumption.lua        consumables used
  Ledger.lua, MoneyContext.lua
                         the gold ledger, and the money category of a change
Kezan.lua                in-game layer: entry point; event, command and price-source registries
Text.lua, Windows.lua    in-game layer: shared text helpers and window style
Lifecycle.lua            in-game layer: login, reload and logout
Chat.lua                 in-game layer: chat-event adapters
Money.lua                in-game layer: changes of money, for the ledger and the session
ItemFacts.lua            in-game layer: item facts from the game
Tooltip.lua              in-game layer: Kezan's value on item tooltips
OpenedItems.lua          in-game layer: which item a loot window was opened from
Spending.lua             in-game layer: a session's spending and consumables used
*Prices.lua              in-game layer: price-source adapters, one per price addon
Commands.lua             in-game layer: the /kz session commands
AfkPause.lua             in-game layer: AFK auto-pause, off by default
Frame.lua                in-game layer: the GPH frame
MinimapButton.lua        in-game layer: minimap button and addon compartment entry
Settings.lua             in-game layer: the Settings panel
MainWindow.lua           in-game layer: the main window and its sidebar
ListView.lua             in-game layer: the tables the main window's sections share
History.lua              in-game layer: the History section and session detail
Values.lua               in-game layer: the Values section and /kz value
Zones.lua                in-game layer: the Zones section
Gold.lua                 in-game layer: the Gold section
Ledger.lua               in-game layer: the Ledger section
DataBroker.lua           in-game layer: the LibDataBroker feed
spec/                    busted tests of the session core, and their fakes
.luacheckrc              lint rules, including the session core's
.pkgmeta                 release packaging: what the addon zip holds
.github/workflows/       CI: luacheck and busted; release: the zip, on a v* tag
CHANGELOG.md             what each milestone brought
AGENTS.md, CLAUDE.md     instructions for coding agents
CODING_STANDARDS.md      review checks
GLOSSARY.md              domain terms
docs/PROJECT_PLAN.md     the plan
docs/adr/                architectural decisions
docs/agents/             issue tracker, triage labels, domain docs, pull requests
research/                research notes behind the plan
```

## Licence

[MIT](LICENSE). Auctionator, TradeSkillMaster, Goldwright, AHledger and auxForever are separate addons under their own terms; Kezan calls their public APIs at runtime and contains none of their code.
