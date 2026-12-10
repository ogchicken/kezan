# Kezan

An open-source gold-making addon for World of Warcraft: Forever. The first module tracks a farming session: raw gold looted, the auction value of looted items, and gold per hour. Item values come from a price addon when one is installed (Auctionator, TradeSkillMaster, Goldwright, AHledger or auxForever), with the vendor price as the fallback. More gold-making tools follow once the tracker works.

Kezan is named after the goblin homeland, seat of the trade cartels.

## Status

Milestones 1 and 2 are on `main`: a session tracker with the GPH frame, item values from Auctionator or the vendor price, and a main window with the session history, opened from a minimap button or the addon compartment. Milestone 3 is being built on the `milestone-3` branch, with its in-game checks pending: more price sources, item value rules and price detail, the gold ledger and the Gold section, the Zones section, net gold per hour, item tooltips and disenchant value, and a LibDataBroker feed. [CHANGELOG.md](CHANGELOG.md) lists what each milestone brought, and [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md) what comes next. The research behind the name and the target platform is in [research/](research/).

## For players

Kezan tells you how much gold a farming session earns per hour: the coin you loot plus what the items you loot are worth.

**A session.** Type `/kz start` where you farm, or press Start on the frame. Coin and items you loot from then on count; loot while the session is paused doesn't. `/kz stop` ends it and opens its detail. A session survives a reload or a logout and comes back paused.

**The frame** is the small movable window with the running session's active time, raw gold, looted item value, total and gold per hour, and its Start, Pause, Resume and Stop buttons. It also shows gold per hour without the session's most valuable drop, what the session has spent (vendor purchases, repairs, flights and consumables used) and its net gold per hour; the settings hide these rows.

**The main window** opens from the minimap button, the addon compartment or `/kz open`. Its sections:

- **History**: every character's stopped sessions, newest first. Click one for its detail: every item by value and where the value came from, or what the session spent, by category and consumable, with Delete.
- **Values**: the item value rules you've given, such as "always the vendor value", a fixed price or "ignore".
- **Zones**: the history by start zone, with average and best gold per hour.
- **Gold**: each character's gold, and the total per faction.
- **Ledger**: income and spending by category, such as loot, vendor sales, AH sales and repairs, for today, 7 days, 30 days or all time.

Right-click the minimap button, or press Settings in the main window, to open the settings. With a broker display such as a datatext panel, Kezan also shows its gold per hour there.

**Commands.** `/kz` alone lists them; `/kezan` works too.

| Command | What it does |
|---|---|
| `/kz start`, `pause`, `resume`, `stop` | Start, pause, resume or stop a session. |
| `/kz last` | Show your latest session's detail again. |
| `/kz show`, `hide` | Show or hide the frame. |
| `/kz open` | Open or close the main window. |
| `/kz value <item> vendor\|ignore\|auto\|<price>` | Give an item a value rule; `auto` removes it, and `/kz value` alone lists the rules. |
| `/kz tsm <price string>` | Set the TradeSkillMaster price string; `/kz tsm` alone prints it. |

**Prices.** A tradable item takes its auction house value from the price source you choose: Auctionator, TradeSkillMaster, Goldwright, AHledger or auxForever, whichever is installed. With none, or when the source has no price, it takes its vendor value. Poor-quality and soulbound items always take their vendor value.

**Settings** (Options > AddOns > Kezan): the price source, and TradeSkillMaster's price string; the auction house cut taken off AH values; whether stale prices fall back to the vendor value; how uncommon and rare gear is valued (AH value, disenchant value or the higher); whether item tooltips show Kezan's value; and whether the frame, its spending rows and the minimap button are shown.

## Start here

1. Link this checkout into the game's AddOns folder (below) and confirm the addon loads in the Forever client: `/kezan` prints the version. This settles the Interface number (16001) on the live client.
2. In game, confirm that `CHAT_MSG_LOOT`, `CHAT_MSG_MONEY` and `GetMoney()` return readable values for addons on Forever (plan section 3). The whole tracker depends on them.
3. Work through milestone 1 in plan section 5.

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
- [Architectural decisions](docs/adr/): price addons are optional and called only through their public APIs; the Forever client comes first; session logic is plain Lua tested with busted; a session counts loot when it arrives; the minimap button is hand-rolled and LibDataBroker is never embedded; and the decisions milestone 3 adds.
- [Changelog](CHANGELOG.md): what each milestone brought.
- [Coding standards](CODING_STANDARDS.md): the checks a reviewer makes.
- [Agent instructions](AGENTS.md): repository instructions for coding agents. [CLAUDE.md](CLAUDE.md) imports them. The issue-tracker, triage-label, domain and pull-request conventions are in [docs/agents/](docs/agents/).

## Repository layout

```text
Kezan.toc                addon manifest (Interface 16001); loads Core/ first
Core/                    session core: plain Lua 5.1, no WoW globals
Kezan.lua                in-game layer: entry point; event, command and price-source registries
Text.lua, Windows.lua    in-game layer: shared text helpers and window style
Lifecycle.lua            in-game layer: login, reload and logout
Chat.lua                 in-game layer: chat-event adapters
ItemFacts.lua            in-game layer: item facts from the game
OpenedItems.lua          in-game layer: which item a loot window was opened from
Spending.lua             in-game layer: a session's spending and consumables used
*Prices.lua              in-game layer: price-source adapters, one per price addon
Commands.lua             in-game layer: the /kz session commands
Frame.lua                in-game layer: the GPH frame
MinimapButton.lua        in-game layer: minimap button and addon compartment entry
Settings.lua             in-game layer: the Settings panel
MainWindow.lua           in-game layer: the main window and its sections
History.lua              in-game layer: the History section and session detail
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
