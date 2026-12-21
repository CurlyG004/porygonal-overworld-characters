PORYGONAL - SUPERVOXEL69 RENDERER ADAPTER
==========================================

Target Mod
----------

Name:
    SuperVoxel69

Target Mod ID:
    supervoxel69

Validated Mod Version:
    exports.actors api 2

Porygonal Adapter:
    renderers/supervoxel69/supervoxel69_adapter.lua

Adapter Version:
    1.0.0


PURPOSE
-------

SuperVoxel69 has a public actor model hook (exports.actors.models). This
adapter registers Porygonal's characters with it. SuperVoxel69 asks for a
model once per visible actor and draws it with its own depth, blob shadow,
x-ray and back-face culling, so the adapter patches nothing in SuperVoxel69.

Detection needs supervoxel69 with exports.actors.api >= 2.


SCOPE
-----

Red, Blue and Yellow: player and NPC characters, idle animation, bicycle,
Surf and Fishing states through the Registry, and Porygonal's Fly take-off
and landing through exports.actors.extra.

The adapter claims the player's Fly bird and fishing rod (fly = true,
rod = true), so SuperVoxel69 skips its own 2D bird and rod.

Not handled yet:

    - The seated Pokemon Center figure stays SuperVoxel69's own.
