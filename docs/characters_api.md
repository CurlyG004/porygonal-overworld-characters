# Characters CPU API v1 — OWC-T042

## Availability and acquisition

Namespace: `mod.find("PORYGONAL_OVERWORLD_CHARACTERS").exports.characters`.
The facade contains exactly `apiVersion = 1` and
`resolveCharacter(actor, context) -> result` (dot call, no `self`).
Contract version, manifest API, mod version and PAK version are independent.

Acquire from the native `mods.loaded` event after all entries have run. A
consumer can declare `PORYGONAL_OVERWORLD_CHARACTERS` in its manifest's
`optional_dependencies`. The provider declares no consumer dependency.

```lua
local mod = ...
local characters
local geometryCache, textureCache = {}, {}

mod.events:once("mods.loaded", function()
    local handle = mod.find("PORYGONAL_OVERWORLD_CHARACTERS")
    local api = handle and handle.exports and handle.exports.characters
    if api and api.apiVersion == 1
        and type(api.resolveCharacter) == "function" then
        characters = api
    end
end)

-- Called once per frame, before the consumer's graphical passes.
local function resolveFrame(state, rawMapColors)
    if not characters then return nil end
    local frameTime = love.timer.getTime() -- ONE sample shared by the frame
    return characters.resolveCharacter(state.player, {
        state = state,
        time = frameTime,
        mapColors = rawMapColors,
        sourceMap = state.map
    })
end

-- Store the result and reuse it in every pass. Cache GPU objects under the
-- current API identity and then geometry.key / texture.key. Create and retire
-- GPU objects through the consumer's own native lifecycle.
```

Reacquire in each reconstructed consumer instance after F5; discard prior CPU
references and rebuild consumer GPU caches. Keys have meaning only within the
identity of the acquired facade. There is no extra global generation counter.

## Input

| Field | Type and requirement | Default / interpretation |
| --- | --- | --- |
| `actor` | Native actor table with `actor:pose()` | Required. Pass the actual body, not a snapshot or world handle. |
| `context` | Table | Required. |
| `context.state` | Native Gen1 overworld state table | Required. Player identity uses `actor == state.player`. |
| `context.time` | Finite number, seconds | Required. Sample `love.timer.getTime()` once per frame. No internal clock read or fallback to zero. |
| `context.mapColors` | Raw native map palette, dense array of four `{r,g,b}` triples; finite RGB in 0..255 | No default. Needed by map/display-color modes, including a custom ramp. Optional for ADVANCED and Red/Blue OG hardware OBJ mode. Never pre-apply `effectiveColors`. |
| `context.sourceMap` | Native map table | Optional; provenance is `state.map` when omitted. This version receives the map's raw colors explicitly and does not look up map palettes or compute map offsets. |

Native actor fields are read, never changed by OWC. The native `pose()` itself
retains engine semantics (e.g. its existing dialogue animation reset). OWC
observes it exactly once when it reaches pose resolution; invalid input,
retired facades and already hidden actors do not invoke it. It never asks a
consumer to repeat pose data or provide artistic identifiers.

For a visible ordinary player the observed tuple is
`sprite, posePx, posedY, facing, phase, flip`; `actor.py` is the physical north/
south coordinate. Coordinates and time must be finite; facing must be a string,
phase numeric and flip boolean. Ordinary Red needs the native six-frame walker
`SPRITE_RED` and phase 0 or 1. No approximate filename matching is used.

Missing/invalid required input yields `error`; a missing or unusable required
palette yields `resource_unavailable`. Internal failures are caught and return
fixed diagnostics, without private registry/PAK objects or exception text.

## Result and CPU resources

`resolved` always has exactly one element in this version. This complete field
example represents a moving, down-facing player at `(32,48)` whose observed
posed Y is 38. The named arrays and ImageData are borrowed resources returned
by OWC, not literal replacement geometry or a grayscale fallback:

```lua
local actual = characters.resolveCharacter(state.player, context)
assert(actual.status == "resolved")
local borrowedVertices = actual.elements[1].geometry.vertices
local borrowedIndices = actual.elements[1].geometry.indices
local borrowedImageData = actual.elements[1].texture.imageData
local geometryKey = actual.elements[1].geometry.key
local textureKey = actual.elements[1].texture.key

local exampleResponse = {
    status = "resolved",
    nativeOrigin = {x = 32, z = 48, lift = 10},
    anchorOffset = {x = 8, y = 0, z = 8},
    elements = {{
        geometry = {
            key = geometryKey,
            vertices = borrowedVertices,
            indices = borrowedIndices
        },
        texture = {key = textureKey, imageData = borrowedImageData},
        localTransform = {
            1, 0, 0, 0,
            0, 1, 0, 0,
            0, 0, 1, 0,
            0, 0, 0, 1
        }
    }}
}
```

- `geometry.vertices`: shared dense array of `{x,y,z,u,v,shade}` vertices.
  Authoring proportions, pivots, UV and VertexShade are preserved.
- `geometry.indices`: shared triangle list, indices starting at 1. No required
  normals. Mirror geometry negates X and reverses triangle winding already.
- `texture.imageData`: shared, recolored CPU ImageData. No GPU object.
- `geometry.key`, `texture.key`: opaque strings; do not parse them. Within one
  facade, equal keys imply equal immutable content. Different contents cannot
  collide. Normal and mirrored geometry are distinct. Texture keys identify
  actual source/recolor resources, never an asset-local `raw`/palette string.
  Distinct resources can have equal pixels and different keys. Palette changes
  preserve geometry keys and arrays; returning to a cached palette reuses its
  ImageData. RGB cache serialization preserves full numeric precision.
- `localTransform`: temporary numeric array of 16 entries, row-major storage,
  column vectors, translation slots 4/8/12 and last row `0,0,0,1`.

Do not mutate or release borrowed arrays/ImageData. OWC owns source textures,
geometry, mirror variants and recolor caches. The consumer owns GPU Meshes,
Images, shaders and scene resources. Large CPU arrays are not copied or rebuilt
per frame; small result tables/matrices may be temporary. No content/key
stability is promised across retirement, F5 or contract versions.

## Space and placement

X east, Y elevation, Z south; reference facing +Z. One gameplay cell is 16
units, initial numerical scale 1:1. Yaw is down 0, right +pi/2, up pi, left
-pi/2, with `x'=cos(theta)*x+sin(theta)*z` and
`z'=-sin(theta)*x+cos(theta)*z`.

OWC composes `RotationY * authored scale * breathing scale`. Red's authored
scale is 1 and its pivot is preserved; no bounding-box normalization. The
consumer must not reapply yaw, scale, breathing, mirror or calibration.

```lua
local origin, anchor = result.nativeOrigin, result.anchorOffset
local worldX = origin.x + anchor.x
local worldZ = origin.z + anchor.z
-- Add any consumer map-to-world offsets to worldX/worldZ ONCE here.
local groundY = terrainHeight:sample(worldX, worldZ)
local worldY = groundY + origin.lift + anchor.y
local worldTransform = multiply(
    translation(worldX, worldY, worldZ),
    result.elements[1].localTransform
)
```

`nativeOrigin = {x=posePx, z=actor.py, lift=actor.py-posedY}`. Preserve the sign
of lift. `anchorOffset={x=8,y=0,z=8}` is in world axes, outside rotation/scale.
No billboard +12 Z, second +8/+8, second `visualElevation`, automatic foot
height correction or ground sampling is performed by OWC.

## Native appearance policy

The true Red idle/walk meshes are decoded from the existing V4 package, using
`getSpritePose`, `Registry.lookup`, `loadAsset` and `textureDataFor`.
Native STAND frames are down 0/up 1/side 2; WALK down 3/up 4/side 5.
Mirror is `(facing==right) XOR (walker AND phase==1 AND flip)`. Native phase and
flip control gait; no new walk clock or animation engine exists.

Palette resolution uses native PaletteFX, the existing version resolvers and
`TileRenderer.recolorSample`, without a renderer dependency:

| Native mode | Source |
| --- | --- |
| `redpp` (ADVANCED) | Existing version resolver → `PaletteFX.spriteObp`; native `sprite.gen1ObjColors` overrides `actor.objPaletteOverride`, if supplied, before the sprite palette. |
| `ogred`, Red/Blue (OG RED/OG BLUE) | `PaletteFX.ogObjWorld()` hardware OBJ colors. |
| `ogred`, Yellow (OG YELLOW) | Raw native map CGB palette → `effectiveColors`. |
| `gbc` (SGB), `gbc_inv`, `og`, `og_inv`, `classic` | Raw native map palette → `effectiveColors`. |
| Native `customRamp` present | Raw native map palette → `effectiveColors`, honoring its native picker/display policy. |

The authored four-shade OWC texture is recolored directly, preserving the
historical model texture interpretation; no second sprite-sheet OBP shade
lift is applied. Native effectiveColors handles display inversion/mono/ramp
and its active shade map; native OBJ functions retain their dark/fade rules.
Every resulting palette must be four valid RGB triples. No invented production
RGB colors or raw gray fallback is allowed. Missing/invalid resources return
an explicit status. Existing negative asset caches last until reconstruction;
recolor allocation failures can be retried without replacing geometry.

Idle uses `character_tuning.lua`: speed 0.70, vertical amount 0.03, XZ amount
0.02. The historical entity key selection and phase-offset algorithm are
retained: key is `actor.id`, then `actor.def.name`, then `tostring(actor)`;
trailing numeric component gives `unit=(number*0.61803398875)%1`, otherwise
hash from 17, `(hash*131+byte)%104729`, gives `unit=hash/104729`.
`entityOffset=1+unit`; `b=(sin((time+entityOffset)*speed*2*pi)+1)/2`,
`sy=1+b*scale_y`, `sx=sz=1-b*scale_xz`.

Global and per-replacement artistic idle disables are honored. Breathing is
suspended while `moving` or `stepLanded` is true. Native moving covers departure
and intermediate translation; `stepLanded` covers the arrival frame after
moving clears. Compared with historical position-delta observation, this
also suppresses breathing before the first translated sample. Wall-bump gait
without displacement does not suppress idle. This deliberate native signal
policy needs no history and gives the same transform for the same observed
native fields and time, even when called repeatedly.

## Statuses and diagnostics

Only `resolved` has `nativeOrigin`, `anchorOffset`, and `elements`. Every other
status returns `{status=...,reason=...}` with no graphical elements.

| Status | Meaning / current reasons |
| --- | --- |
| `resolved` | Complete CPU representation, exactly one element; no reason field. |
| `hidden` | Native `visible==false`, destroyed actor, playerHidden/Fly masking (`native_visibility`), or nil pose sprite (`native_pose_hidden`). Checked before artistic loading. Camera culling is excluded. |
| `missing_model` | No registry assignment for observed identity (`unassigned_identity`). |
| `missing_pose` | Known Red identity lacks supported walker/phase (`on_foot_pose`) or lookup result (`registry_pose`). |
| `resource_unavailable` | Missing/invalid native palette (`native_palette`), asset/source texture/PAK (`asset`), or recolor texture (`texture`). |
| `unsupported` | Recognized path outside this version: `non_cardinal`, `special_appearance`, `actor_scope`, `player_identity`, `true_color`, `artistic_path`. |
| `error` | Invalid request (`invalid_input`), missing pose function (`invalid_actor`), invalid observed tuple (`invalid_pose`), caught resolution exception (`resolution_failed`), or retired instance (`core_retired`). |

Gameplay visibility takes precedence over model availability. A hidden actor
cannot become a missing model. Special player states never fall back silently
to ordinary Red. The consumer decides diagnostics and per-actor fallback;
one failure does not require changing its entire world pipeline.

## Lifecycle and historical integrations

The API is published after core creation, before loading RendererManager.
Native option `historical_integrations` defaults to false and is evaluated
at initialization. OFF loads no manager/adapter/UI wrappers. Set it in the
native mod settings, then reconstruct/F5 to apply. The runtime does not install
an adapter for a consumer or infer its identity from a renderer name.

When explicitly enabled, the historical block is protected, including manager
loading, initialization and UI installation. Failures cannot roll back the
provider's exports. Core-ready logging, historical-initialization logging and
renderer-owned pipeline activation are distinct. Existing historical wrappers
may be partially installed if their initialization fails; there is no generic
rollback or compatibility migration. Leave the option OFF for native consumers.
Historical adapter sources remain available; no graphical compatibility claim
is made for this change. Existing internal runtime call signatures are retained;
source ImageData is now shared per texture path and retired by its owner.

At `mods.loaded`, one core teardown token joins the existing loader
`ResourceOwner`. Native retirement releases all core-owned ImageData once,
including partially prepared recolors, clears CPU/package/key caches, and
forgets the token. Repeated retirement is safe. No consumer retirement ordering
is assumed; consumers must not read CPU data during teardown or release it.

After retirement, old arrays/ImageData and results are outside the contract.
Calling the old facade always returns `{status="error",reason="core_retired"}`
before observing the actor or touching released data. Consumer renderer OFF
does not retire the OWC owner. F5 creates a new core/facade and fresh resources;
each owner reconstructs its own caches.

## Verified scope and limits

Supported: ordinary on-foot Red player, idle/walk, four cardinal directions,
native gait mirror, procedural breathing, native visibility and signed ledge
lift. Other assigned NPC identities, diagonals, overridden appearances, bike,
Surf, fishing, spinning, hole-sink and composite paths are unsupported (or
hidden when native visibility masks them). No GPU resource, terrain sampling,
camera, gameplay, renderer adapter or composite is supplied.

Run from this repository:

```text
python tests/run_native_character_core.py
```

The targeted headless test uses the real Red idle/walk PAK chunks, Python zlib
decompression and Pillow-decoded source PNG pixels. Production Lua performs
its own protected-stream/index/mesh decoding; its decompress boundary is fed
the matching real decoded bytes. Real Player.pose/walkPhase, SpriteRenderer
constants, PaletteFX, checked-in native palette packs, recolorSample, Loader,
sandbox, event and ResourceOwner code are exercised. ImageData, Game shell,
asset service, ROM-free dataset, input actor and manager failure are simulated.
All seven mode IDs are checked for Red, Blue and Yellow; Yellow map colors
are supplied native-shaped fixtures, not a ROM-imported map validation.
This is not a live F5, GPU, in-game or cross-renderer visual validation.
Those checks, including final consumer calibration, remain human integration work.
