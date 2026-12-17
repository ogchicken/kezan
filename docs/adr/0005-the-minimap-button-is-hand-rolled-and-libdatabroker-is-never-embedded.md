# The minimap button is hand-rolled, and LibDataBroker is never embedded

Kezan opens its main window from two places. One is an entry in the game's addon compartment, registered from Lua with `AddonCompartmentFrame:RegisterAddon`, and only when that frame and its method exist. The TOC fields `AddonCompartmentFunc*` are not used, because they would need global functions. `IconTexture` needs none: since 17 December 2026 it names Kezan's own icon, `Media/Kezan.tga`, for the game's addon list. The other is its own minimap button, `KezanMinimapButton`, created with `CreateFrame("Button", "KezanMinimapButton", Minimap)`.

Most addons use LibDBIcon-1.0 for this, but LibDBIcon depends on LibDataBroker-1.1, which is All Rights Reserved. Kezan is MIT and copies no All Rights Reserved code (see ADR 0001). Pulling the library in as a `.pkgmeta` external at release time would still ship it in Kezan's zip.

The compartment entry alone is not enough. Minimap button collectors such as EllesmereUI's dropdown gather named `Button` children of `Minimap`, and they leave the compartment out on purpose.

The button therefore follows the rules those collectors rely on:
- it keeps its global name;
- it is at least 20 px wide, at the usual 31 px;
- it never re-anchors itself except during its own drag, because a collector re-parents the button, clears its points and turns off its drag.

These rules were read from EllesmereUIMinimap as installed in the Forever client on 29 November 2026, in `EUI_Minimap_Buttons.lua` and `EUI_Minimap_Flyout.lua`. Kezan also defines no `GetMinimapShape` and treats a missing one as round.

## Consequences

A LibDataBroker feed, a Later item in the plan, works only when another addon has already loaded the library. Kezan looks it up with `LibStub("LibDataBroker-1.1", true)`, only when a `LibStub` global exists, does nothing when either is missing, and never ships it. Embedding LibDataBroker or LibDBIcon would mean superseding this decision.
