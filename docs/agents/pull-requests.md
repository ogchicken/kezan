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

A pull request whose checks the owner still has to do lists them, each with
what to do and what should be seen, and says that none is confirmed yet, as
the one for 0.8.0 (#88) did until the owner reported them.

If `main` gained commits after the pull request's last check, merge `main`
into the branch and push before merging.

## Which docs a pull request updates

- A change the player sees or types: its page in `docs/guide/`, in the same
  pull request. A new command or setting goes in `commands-and-settings.md`.
- Setup, tests or the folder layout: `docs/DEVELOPMENT.md`.
- What a player will notice: a line in `CHANGELOG.md`, under the version that
  brings it, in plain words with no ticket or milestone. `docs/HISTORY.md` is
  the history before 0.8.0 and gets no new entries.
- Packaging, workflows or the version: `docs/RELEASING.md`.
- The README is a short front page for players. It changes only when the
  install steps, the highlights, the supported addons or its links do, and
  `docs/store/` changes with it.
  Detail goes in the pages it links to.
