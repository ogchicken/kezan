# Pull requests

Merge pull requests with a merge commit (`gh pr merge <number> --merge`),
never a squash merge, so each branch's commits stay in `main`'s history.

Open a pull request as a draft (`gh pr create --draft`) while more work is
still coming, such as tickets that will merge into its branch. Once the work
is complete, run `gh pr ready <number>`.

CI (`.github/workflows/ci.yml`) runs luacheck and busted on every pull
request. Merge only after `gh pr checks <number> --watch` reports every
check passing. A pull request that changes the in-game layer, the UI or the
TOC also states what was checked in game, on which build, and that no Lua
error appeared with `/console scriptErrors 1`.

Milestones 1 to 3 deferred their in-game checks to the owner's
verification passes, #28 and #40, and listed them under "In game: pending";
both passes are closed (AGENTS.md). Milestone 4 defers its in-game checks
again, on the owner's decision of 10 December 2026, to the owner's
verification pass #55: a pull request into `milestone-4` lists its checks
under "In game: pending (milestone 4 pass, #55)". Once #55 closes, pull
requests again state what was checked in game.

If `main` gained commits after the pull request's last check, merge `main`
into the branch and push before merging.

A pull request changes the README only when setup, the docs map or the
status paragraph changes.
