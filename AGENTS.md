## Agent skills

### Issue tracker

Track issues and specs in GitHub Issues for `ogchicken/kezan`.
Read `docs/agents/issue-tracker.md` before issue operations.

### Triage labels

Use the five canonical triage labels.
Read `docs/agents/triage-labels.md` before triaging issues.

### Domain docs

Use a single-context layout: root `GLOSSARY.md` and `docs/adr/`.
Read `docs/agents/domain.md` before domain exploration or design.

## Project plan

`docs/PROJECT_PLAN.md` is the specification this repository is built from.
Read the section a task touches before writing a spec, a ticket or code:

- the Forever client, TOC, API and its restrictions: section 3;
- price sources (Auctionator, TradeSkillMaster, vendor): section 4;
- milestones and acceptance criteria, and the first release: section 5;
- open questions that need an in-game check: section 6.

## Target client

Kezan targets World of Warcraft: Forever (patch 1.60.1, `## Interface: 16001`), which runs the modern Mainline API. Use `C_Container`, `C_Item`, `C_AddOns` and the `Settings` API; the old globals such as `GetItemInfo` and `GetContainerItemInfo` do not exist there. Registering an event the client does not have raises an error, and `COMBAT_LOG_EVENT_UNFILTERED` never fires for addons.

The session core (`Core/`) is plain Lua 5.1 that runs outside the game under busted and is linted by luacheck (ADR 0003). Run `busted` and `luacheck .` before pushing; `docs/DEVELOPMENT.md` says how to install them. The in-game layer and the UI run only in the client: a change to either states in its pull request what was checked in game and on which build.

### Where a file goes

`docs/DEVELOPMENT.md` says what each folder holds, and the comment that opens each Lua file says what the file does; a new file opens with one too. A new in-game file goes in the first folder that fits:

1. `Integrations/` if it reads another addon. luacheck allows other addons' globals only here.
2. `UI/Sections/` if it adds a main-window section. Name it after the section.
3. `UI/` if it adds anything the player sees or types: a session detail block or tab, a drop table block or column, a `/kz` command, a frame, a tooltip line or an alert.
4. `Game/` otherwise: it reads the game and tells the tracker.

`Core/` holds the session core. In-game files call it, and it reaches the game only through the ports the in-game layer hands it (ADR 0003). A new file also needs a line in `Kezan.toc`, where its position sets its load order, and `spec/registries_spec.lua` fails until that line is there. Refer to an in-game file by its path from the root, such as `Game/Sales.lua`: three files are called `Sales.lua`, and three `Outcomes.lua`.

### In-game checks

A pull request that changes the in-game layer or the UI states what was checked in game, on which build, and what wasn't. Never record an in-game result as confirmed unless the owner reports it.

Milestones 1 to 6 were checked in verification passes that the owner closed in December 2026, some of them without an answer to each question; `docs/PROJECT_PLAN.md`, section 6, lists the questions still open. The checks that 0.8.0 needs are listed in its pull request.

## Price addons

Auctionator and TradeSkillMaster are optional dependencies. Call only their public APIs (`Auctionator.API.v1.*`, `TSM_API.*`), check that the addon is loaded first, and never copy their code into this repository: both are All Rights Reserved.
Read `docs/adr/0001-price-addons-are-optional-and-called-through-public-apis.md` before touching pricing.

## Research files

`research/` holds the notes behind the name and the platform facts in the plan. They are dated; prefer a newer in-game check over a research note.

## Coding standards

Read `CODING_STANDARDS.md` before reviewing a change.

## Releases

0.8.0 is the first public release. `CHANGELOG.md` is for players: 3 to 8 plain lines a version (the first release may have more), with no milestone, ticket or branch; the whole file becomes the release's page. What came before is in `docs/HISTORY.md`.
The version stands in `Kezan.toc` and in the changelog's newest entry, and `.github/check-version.sh` fails when they or the tag differ.
Read `docs/RELEASING.md` before changing the version, the packaging or a workflow. Only the owner tags a release.

## Pull requests

Read `docs/agents/pull-requests.md` before opening, readying or merging a pull request.
