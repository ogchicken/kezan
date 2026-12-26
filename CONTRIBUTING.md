# Contributing

**A bug or an idea** goes in an [issue](https://github.com/ogchicken/kezan/issues/new/choose). The bug form asks for what `/kz info` shows in the game.

**A change to the code**: open an issue first if it is more than a small fix, so that we agree on what it should do. Kezan advises and never acts for the player ([ADR 0009](docs/adr/0009-kezan-advises-and-never-acts.md)), and calls other addons only through their public APIs ([ADR 0001](docs/adr/0001-price-addons-are-optional-and-called-through-public-apis.md)); a change that needs either to give way won't be merged.

1. [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md): run Kezan from a checkout, install busted and luacheck, and find your way around the files.
2. [CODING_STANDARDS.md](CODING_STANDARDS.md): what a review looks for. [GLOSSARY.md](GLOSSARY.md) has the words the code and the texts use.
3. Run `luacheck .` and `busted` before you open the pull request. CI runs both, and builds a zip to try in the game.
4. Say in the pull request what you checked in the game and on which build, or that you didn't. Change the player guide's page in `docs/guide/` with whatever the player sees or types.

Kezan is under the [MIT licence](LICENSE), and so is what you contribute.
