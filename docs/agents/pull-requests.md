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
error appeared with `/console scriptErrors 1`. CI's "Test zip" job builds
the zip a release of the pull request would be: its run's artifact unpacks
into `Interface\AddOns` for those checks.

Milestones 1 to 4 deferred their in-game checks to the owner's
verification passes, #28, #40 and #55, and listed them under "In game:
pending". Milestone 5 did the same with #79. All four passes are closed
(AGENTS.md). Milestone 6's checks are pending in #VERIFY: its pull request
says that nothing was checked in game, and points there. Any other pull
request states what was checked in game.

If `main` gained commits after the pull request's last check, merge `main`
into the branch and push before merging.

A pull request changes the README only when setup, the docs map or the
status paragraph changes.
