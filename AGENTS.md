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
- milestones and acceptance criteria: section 5;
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

### In-game checks of milestones 1 to 6

Milestones 1 to 4 were built with their in-game checks deferred to the owner's verification passes: #28 (milestones 1 and 2), #40 (milestone 3) and #55 (milestone 4). The owner reported #28 and #40 done on 10 December 2026 and #55 done on 11 December 2026, and all three are closed. Milestone 5 (spec #72) was built the same way: its in-game checks are listed in verification pass #79. On 17 December 2026 the owner reported that the testing so far looks good and closed the pass; anything found later comes back as follow-up pull requests. Milestone 6 (spec #82) was built the same way, with its checks listed in verification pass #83. On 23 December 2026 the owner reported that, after some checks in game, Open All at the mailbox among them, everything seems to work fine, and closed the pass; it names no other check and answers none of its questions. Apart from those, a pull request that changes the in-game layer or the UI states what was checked in game. Never record an in-game result as confirmed unless the owner reports it.

## Price addons

Auctionator and TradeSkillMaster are optional dependencies. Call only their public APIs (`Auctionator.API.v1.*`, `TSM_API.*`), check that the addon is loaded first, and never copy their code into this repository: both are All Rights Reserved.
Read `docs/adr/0001-price-addons-are-optional-and-called-through-public-apis.md` before touching pricing.

## Research files

`research/` holds the notes behind the name and the platform facts in the plan. They are dated; prefer a newer in-game check over a research note.

## Coding standards

Read `CODING_STANDARDS.md` before reviewing a change.

## Pull requests

Read `docs/agents/pull-requests.md` before opening, readying or merging a pull request.
