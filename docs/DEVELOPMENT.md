# Development

How to run Kezan from this repository, test it, and find your way around it.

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

The addon list and the main window's coin show the version.

## Tests and lint

The session core (`Core/`) is plain Lua 5.1 that runs outside the game ([ADR 0003](adr/0003-session-logic-is-plain-lua-tested-with-busted.md)). busted runs its tests in `spec/`, and luacheck lints every file; a session-core file that reads a WoW global fails the lint. CI runs both on every pull request and on every push to `main`, with a check that `Kezan.toc` and `CHANGELOG.md` name the same version (`sh .github/check-version.sh` in Git Bash).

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

## The designs' drawings

A design ([UI/Design.lua](../UI/Design.lua)) is data: colours, layout and which drawings its windows, panels and buttons use. The drawings are made by [draw_design.py](../Media/source/draw_design.py), which writes each as an SVG in `Media/source/Design/` and, through Chrome or Edge, as a texture in `Media/Design/`:

```powershell
python -m pip install --user pillow numpy
python Media/source/draw_design.py
```

[UI/Art.lua](../UI/Art.lua) says how each is cut into corners and edges, so a drawing changed there may need its figures changed too. The client reads a new texture only after a restart, and a changed one after `/reload`.

Files that draw something ask for colours, texts and buttons by name (`ns.color`, `ns.text`, `ns.button`, `ns.panel`) and never ask which design is chosen, except for how its main window is laid out. So a change to a section is one change, to look at in all four.

## Repository layout

Every Lua file opens with a comment that says what it does. `Kezan.toc` lists the addon's files in load order, and [AGENTS.md](../AGENTS.md#where-a-file-goes) says where a new one goes.

| Path | What it holds |
|---|---|
| `Kezan.toc` | The addon manifest (Interface 16001); loads `Core/` first. |
| `Core/` | The session core: plain Lua 5.1, no WoW globals. `Tracker.lua` is its centre: sessions, history, item rules and settings. |
| `Kezan.lua` | The in-game layer's entry point: the event, command and price-source registries. |
| `Game/` | In-game layer: reads the game and tells the tracker. |
| `Integrations/` | In-game layer: the only files that read another addon ([ADR 0001](adr/0001-price-addons-are-optional-and-called-through-public-apis.md)). One `*Prices.lua` per price addon, Syndicator's inventories and the LibDataBroker feed. |
| `UI/` | In-game layer: what the player sees and types. |
| `UI/Sections/` | The main window's sections, one file each, named after its section. |
| `spec/` | busted tests of the session core, and their fakes in `spec/support/`. |
| `Media/` | Kezan's icon, 128 px: `Kezan.tga` (the K coin in its frame) and `KezanCoin.tga` (the coin alone, for the minimap button). `Design/` has the drawings of the four designs. `source/` has the SVGs all of them are drawn from, which don't ship. |
| `docs/` | The [player guide](guide/README.md), the [project plan](PROJECT_PLAN.md), [architectural decisions](adr/), [conventions for agents](agents/), [how to release](RELEASING.md), the [store pages' texts](store/README.md), the README's pictures (`images/`, once taken), the [development history](HISTORY.md) before the first release, and [going back below 0.6.0](older-versions.md) with data of that time. |
| `research/` | Dated research notes behind the plan. |
| `.luacheckrc` | Lint rules, including the session core's and those of `Integrations/`. |
| `.pkgmeta` | Release packaging: what the addon zip holds. |
| `CHANGELOG.md` | What each released version brings, for players. |
| `.github/` | `workflows/`: CI (the version check, luacheck, busted and a test zip per pull request) and the release, on a `v*` tag ([RELEASING.md](RELEASING.md)). `check-version.sh`: the TOC, the changelog and the tag agree. `ISSUE_TEMPLATE/`: the bug and idea forms. |
