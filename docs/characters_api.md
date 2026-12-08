# Characters CPU API v1 — OWC-T043

## Availability and acquisition

Namespace: `mod.find("PORYGONAL_OVERWORLD_CHARACTERS").exports.characters`.
The facade contains `apiVersion = 1`, `resolveCharacter(actor, context) -> result`
and optional `resolveFly(context) -> result` (dot calls, no `self`).
Contract version, manifest API, mod version and PAK version are independent.

## Independent mounted capability (ENV-T089 v1.0)

Optional dot call: `characters.resolveMounted(context, request) -> result`.
Check this function explicitly; `resolveFly` alone does not imply support.
Characters remains API v1. `resolveCharacter` and native `resolveFly` keep their
existing behavior. No synthetic native actor or Fly counter is required.

`context` follows the existing palette contract: native `state.player.sprite`,
finite `time`, raw `mapColors` where required and optional `sourceMap`.
`request.facing` supplies orientation using the existing yaw convention.
Supply either finite `request.time` in seconds or explicit `request.pose`
(`"idle"` / `"walk"`). Explicit pose wins; otherwise both elements alternate
idle/walk synchronously every 0.05 seconds. The consumer owns that time and pauses.

The result uses the existing complete two-element CPU schema. Both
`nativeOrigin` and `anchorOffset` are zero: the consumer supplies its own world
anchor. Each local matrix is `R(yaw) * T(partOffset)`, with no additional scale.
Bird offset is (0,0,0); Red is (0,8,-5), rotated by that same yaw exactly once.
OWC owns these relative artistic transforms; OWE owns trajectory, world placement,
terrain elevation and altitude. OWE's renderer applies `T(worldPosition)` once,
without a second terrain sample, map placement, anchor offset or rotation.

Resources remain `assets/bird_idle.lua`, `assets/bird_walk.lua`,
`assets/red_mount_idle.lua`, `assets/red_mount_walk.lua` from
`assets/porygonal_characters.pak` and `assets/grayscale_palette.png`. Existing
CPU geometry/texture caches and borrowed-resource lifetimes are reused. Failure
of either part returns the existing failure status without partial `resolved`
elements. Retirement returns `error/core_retired`.

Palette behavior matches ENV-T087 v1.1: rider follows the ordinary player's
OBJ/custom-ramp policy; Bird retains its historical policy, including its
ADVANCED sprite-OBP resolution. Raw `mapColors` are not used as a shared ramp.
No dependency on `flyFade`, `flyAnim`, `flyDest`, `flyArrive` or `playerHidden`.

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

For a visible ordinary Player or NPC the observed tuple is
`sprite, posePx, posedY, facing, phase, flip`; `actor.py` is the physical north/
south coordinate. Coordinates and time must be finite; facing must be a string,
phase numeric and flip boolean. Native one-frame, three-frame directional,
and six-frame sheets are accepted; a walker needs six frames and phase must
be 0 or 1. The exact observed `sprite.def.id` selects the existing versioned
registry, including native NPC appearance switches to another registered
vanilla sprite. The original object definition is not used as an artistic
fallback. No approximate filename matching is used.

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

OWC composes `RotationY * authored scale * breathing scale`. Ordinary models'
authored scale is 1 and their pivots are preserved; no bounding-box normalization. The
consumer must not reapply yaw, scale, breathing, mirror or calibration.
The current ordinary registry has no extra per-model scale/translation
calibrations. Static definitions fix facing to down and disable mirror.
The Cooltrainer seated `spe1` yaw belongs to an authored tileset figure,
and Seel/Bird mount offsets belong to player composites; neither applies to
ordinary NPCs. No PotatoVoxel compensation or billboard anchor is imported.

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

The true registered idle/walk meshes are decoded from the existing V4 package, using
`getSpritePose`, `Registry.lookup`, `loadAsset` and `textureDataFor`.
Native STAND frames are down 0/up 1/side 2; WALK down 3/up 4/side 5.
Mirror is `(facing==right) XOR (walker AND phase==1 AND flip)`. Native phase and
flip control gait; no new walk clock or animation engine exists. Registry
output controls final facing and mirror, including static idle-only models.
A native non-walker requests idle, even when its body is moving; no walk is
invented. A walk request whose registered asset is absent returns
`resource_unavailable` / `asset`, never another character or an idle substitute.

Player and NPC phases both sample the middle of a native 16-tick cycle.
Player also preserves the landing frame and wall-bump gait. NPC phase is zero
as soon as `moving` clears; its resting flip is `stepFlip`, and moving flip
comes from `animClock`. OWC consumes this observed tuple without deriving a
second gait clock. NPC `pose()` already subtracts `visualElevation * 16` from
physical Y; the same signed lift formula therefore includes elevation once.

Palette resolution uses native PaletteFX, the existing version resolvers and
`TileRenderer.recolorSample`, without a renderer dependency:

| Native mode | Source |
| --- | --- |
| `redpp` (ADVANCED) | Existing version resolver → `PaletteFX.spriteObp`; native `sprite.gen1ObjColors` overrides `actor.objPaletteOverride`, if supplied, before the sprite palette. |
| `ogred`, Red/Blue (OG RED/OG BLUE) | `PaletteFX.ogObjWorld()` hardware OBJ colors. |
| `ogred`, Yellow (OG YELLOW) | Raw native map CGB palette → `effectiveColors`. |
| `gbc` (SGB), `gbc_inv`, `og`, `og_inv`, `classic` | Raw native map palette → `effectiveColors`. |
| Native `customRamp` present | Raw native map palette → `effectiveColors`, honoring its native picker/display policy. |

This policy is shared by Player and NPC. In ADVANCED, each observed NPC sprite
supplies its own `paletteSource`/`source` and `seed` to native `spriteObp`,
including per-instance random palette assignments. The native
`NPC:setObjPaletteOverride` propagates individual colors to its sprite and
cached appearances; sprite override takes precedence over actor override.
Map modes still require the raw palette of the actor's source map. Consumers
collecting neighbor-map actors should supply that map's `mapColors` and
`sourceMap`; there is no new context field or map lookup in OWC.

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
suspended during actual native movement: Player `moving` or `stepLanded`, NPC
`moving` except `marching` (a native walk-in-place action). NPC has no
`stepLanded`; it resumes breathing on its native landing frame, when moving
clears and its phase returns to idle. Native moving covers departure and
intermediate translation. Compared with historical position-delta observation, this
also suppresses breathing before the first translated sample. Wall-bump gait
without displacement does not suppress idle. This deliberate native signal
policy needs no history and gives the same transform for the same observed
native fields and time, even when called repeatedly.

## Statuses and diagnostics

Only `resolved` has `nativeOrigin`, `anchorOffset`, and `elements`. Every other
status returns `{status=...,reason=...}` with no graphical elements.

| Status | Meaning / current reasons |
| --- | --- |
| `resolved` | Complete CPU representation: one ordinary element, or two Fly elements; no reason field. |
| `hidden` | Native `visible==false`, destroyed actor, playerHidden/Fly masking (`native_visibility`), or nil pose sprite (`native_pose_hidden`). Checked before artistic loading. Camera culling is excluded. |
| `missing_model` | No registry assignment for observed identity (`unassigned_identity`). |
| `missing_pose` | Known identity lacks a supported native sheet/phase (`native_pose`) or lookup result (`registry_pose`). |
| `resource_unavailable` | Missing/invalid native palette (`native_palette`), asset/source texture/PAK (`asset`), or recolor texture (`texture`). |
| `unsupported` | Recognized path outside this version: `non_cardinal`, `special_appearance`, `true_color`, `artistic_path`. |
| `error` | Invalid request (`invalid_input`), missing pose function (`invalid_actor`), invalid observed tuple (`invalid_pose`), caught resolution exception (`resolution_failed`), or retired instance (`core_retired`). |

Gameplay visibility takes precedence over model availability. A hidden actor
cannot become a missing model. Special player states never fall back silently
to ordinary Red. The consumer decides diagnostics and per-actor fallback;
one failure does not require changing its entire world pipeline.

## Optional native Fly presentation (ENV-T087 v1.0)

Capability-check `type(characters.resolveFly) == "function"`; API v1 and
`resolveCharacter` remain compatible. Older consumers may ignore this method.
A provider without it remains usable for ordinary characters. Consumers without
this capability get no independent Fly presentation; native player masking
still applies, with no special 2D fallback.

Call `resolveFly(context)` at most once per rendered frame before visible/shadow
passes. Context has the same `state`, finite `time`, `mapColors` and optional
`sourceMap` as ordinary resolution; use the current native map's palette/source.
`time` is accepted for contract consistency but never advances Fly. No actor
or artistic model ID is passed. The resolver only observes native state, never
changes entities, movement, visibility, transitions, input locks or counters.

A complete `resolved` result has two elements, mount then Red rider, with the
existing borrowed CPU geometry, opaque keys, ImageData texture and row-major
`localTransform`. Both select idle/walk together from native elapsed frames:
`floor(frames/3) % 2`, preserving the 0.05 s cadence at 60 Hz. Departure elapsed
frames are phase-local `t` plus 0/24/60/100; arrival restarts at `t`. Paused
counters (including arrival `t=0` throughout the incoming fade) freeze both
trajectory and poses, regardless of context time or repeated resolution.

| Native phase | Artistic phase | Native frames / seconds | Historical seconds |
| --- | --- | --- | --- |
| `flyFade` | Ordinary player; Fly hidden | 28 / 0.466667 | Native lead-in |
| `flyAnim.flap` | Mounted pause, yaw +90 degrees | 24 / 0.400000 | 0.50 |
| `flyAnim.path1` | Linear (0,0) to (+64,+28) | 36 / 0.600000 | 0.55 |
| `flyAnim.hold` | Visible hold at (+64,+28), yaw +90 | 40 / 0.666667 | 0.30 |
| `flyAnim.path2` | Linear (+64,+28) to (-64,+45), yaw -90 | 33 / 0.550000 | 1.05 |
| `playerHidden` / outgoing transition | Hidden | 24 / 0.400000 | Native transition |
| Incoming transition, `flyArrive.t=0` | Frozen approach start (+64,+28), yaw -90 | 24 / 0.400000 | Native transition |
| `flyArrive` approach | Quadratic deceleration to anchor, `(1-p)^2` remaining | 36*0.80/0.98 = 29.387755 / 0.489796 | 0.80 |
| `flyArrive` settle | Mounted at anchor, yaw -90 | 36*0.18/0.98 = 6.612245 / 0.110204 | 0.18 |
| `flyArrive=nil` | Ordinary player immediately | No extra delay | Native lifecycle |

Departure totals 133 frames = 2.216667 s instead of 2.40 s. Arrival totals
36 frames = 0.60 s instead of 0.98 s, excluding the frozen incoming fade.
Arrival reaches the exact anchor at integer `t=30` and holds through `t=35`;
at `t=36` the engine removes arrival. Phase limits are exclusive, as in native
update; unknown/exhausted departure phases are hidden. The historical yaw
reversal at the second pass is intentional. Departure phases map directly to
native windows; arrival preserves the tuning's landing/settle duration ratio.
Historical departure duration settings remain historical adapter settings and
do not override native phase lengths here.

Resources come through `Registry.lookupFly(pose)` and the existing PGCHAR04 CPU
reader: `bird_idle`, `bird_walk`, `red_mount_idle`, `red_mount_walk`, all logical
`assets/*.lua` paths inside the unchanged PAK, with `assets/grayscale_palette.png`.
Fly base-color selection (ENV-T087 v1.1) is separate for each part. The Red
rider follows ordinary `resolveCharacter`: custom ramp through `effectiveColors`
first; otherwise ADVANCED uses the sprite's `gen1ObjColors`, then the player's
`objPaletteOverride`, then the native sprite OBP/seed; OG RED/BLUE uses
`ogObjWorld`; remaining modes use `effectiveColors(context.mapColors)`.

The Bird mount retains Potato Voxel's historical `colorsForMap` policy:
ADVANCED supplies no map ramp and resolves the native player sprite's own
OBP/seed through the version palette resolver; other modes use
`effectiveColors(context.mapColors)`. Registry Fly parts both use the same
four-shade source texture and `paletteMode="gen1"`; there is no separate Bird
species palette or Ecosystem identity. Bird does not inherit rider-only OBJ
overrides or the boot-ROM OG object palette. As in the historical adapter, the
ADVANCED mount path does not apply the global custom ramp; the rider honors it
like the ordinary player. In other modes the mount honors `effectiveColors`,
including the custom ramp. Both poses of each part share this same selection.

v1.0 incorrectly passed raw map colors directly to the version resolver for
both parts. That bypassed native OBJ selection and display-mode transformation;
it was not a cache-key defect. Recoloring still uses the existing CPU path and
source-image/full-RGB-ramp cache; equal ramps share ImageData and opaque texture
keys, while different ramps remain distinct. The 2x2 source provides the same
four shade slots to ordinary Red and mounted Red without a remapping override.
No new rider variant, mirrored geometry or breathing scale is introduced.

`nativeOrigin={x=player.px,z=player.py,lift=0}` and
`anchorOffset={x=8,y=0,z=8}` identify the common ground anchor. Each local matrix
is `T(trajectory) * R(yaw) * T(partOffset)`. Bird offset is (0,0,0), rider
(0,8,-5); the rider offset rotates with the assembly. Artist settings remain
in `character_tuning.lua` (`mounts.bird`, `fly.animation`) and their semantic
mapping in `character_registry.lua` (`fly_mount`, `fly_animation`, `lookupFly`).

OWC owns models, palettes, poses and local choreography. OWE samples Ground
Height at (player.px+8, player.py+8), never beneath the airborne displacement,
then composes `T(native anchor + ground height + map placement) * localTransform`.
Each term is applied once. OWE prepares both elements in its existing Characters
GPU cache and reuses the exact draw records for solar shadows and visible
rendering, including Characters Outline family 2. Camera behavior is unchanged.

Statuses actually returned by Fly:

| Status | Reasons |
| --- | --- |
| `resolved` | Complete two-element assembly only; no reason. |
| `hidden` | `native_visibility`: no active phase, flyFade, playerHidden, unknown or exhausted phase. No elements. |
| `missing_pose` | `registry_pose`: missing/incomplete composite definition. |
| `resource_unavailable` | `native_palette`, `asset`, `texture`: invalid palette or unavailable part resource. No partial resolved assembly. |
| `error` | `invalid_input`, `invalid_actor`, `resolution_failed`, `core_retired`, following existing conventions. |

There is no departure/arrival history, map-change inference or independent
clock. Same-map Fly, map changes, interruption, OFF/ON and snapshot reconstruction
resolve only current native state. Provider retirement guards before resource
access and shares existing CPU owner cleanup; consumer release/replacement
uses existing GPU cleanup. OWE deduplicates Fly diagnostics and never restores
a hidden terrestrial player because optional resolution failed.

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

Supported: ordinary Player and registered vanilla NPC bodies through the same
resolver, cardinal idle/walk according to their native sheet and available
assets, gait mirror, breathing, native visibility and signed lift. The former
Player-only and Red-only gates are removed. Signatures, result fields, spatial
conventions, statuses and API version are unchanged; reason strings now describe
the generalized scope. Consumers supply actual actors to the same function.

Registry/PAK enumeration establishes:

| Version group | Registered identities (including Red) | Distinct model bases | Static identities | Non-static identities with walk asset | Non-static identities without walk asset |
| --- | ---: | ---: | ---: | ---: | ---: |
| Red/Blue | 72 | 66 | 12 | 38 | 22 |
| Yellow | 82 | 76 | 12 | 44 | 26 |

All registered bases have idle meshes. Across both groups the ordinary path
uses 120 distinct real PAK meshes. These totals include registry aliases;
they are coverage of definitions/resources, not a claim that every identity
is instantiated on a vanilla map or that every NPC has a six-frame sheet.

Families covered are the registered human NPCs (trainers, rivals, staff,
elders, guards, scientists and other townspeople), ordinary creatures
(Monster, Bird, Fairy, Seel and Yellow additions), and static objects/figures.
Yellow adds Pikachu, Officer Jenny, Sandshrew, Oddish, Bulbasaur, Jigglypuff,
Clefairy, Chansey, Jessie and James, and replaces Nurse with `nurse_Y`.
Scientist, Guard, Gameboy Kid, Old Amber and sleeping Gambler aliases share
their existing resources. Ordinary Seel does not acquire a Surf rider, and
ordinary Bird does not acquire a Fly rider.

The 12 static identities use nine bases: `poke_ball`, `fossil`, `boulder`,
`paper`, `pokedex`, `clipboard`, `snorlax`, `old_amber`, `gambler_asleep`.
All fix down-facing orientation and disable mirror; Snorlax and sleeping
Gambler retain breathing, the other static bases disable it.

Absent walk assets in Red/Blue are `balding_guy`, `bike_shop_clerk`, `captain`,
`clerk`, `daisy`, `fishing_guru`, `gameboy_kid`, `gramps`, `granny`, `guard`,
`gym_guide`, `hiker`, `link_receptionist`, `little_boy`, `mom`, `nurse`,
`safari_zone_worker`, `silph_president`, `silph_worker_m`, `warden`.
Yellow has the same list except Nurse has a real `nurse_Y_walk`; it adds
`bulbasaur_Y`, `chansey_Y`, `jigglypuff_Y`, `oddish_Y`, `sandshrew_Y` without
walk. Idle-only native sheets remain supported; a forced walk request is an
explicit asset failure. No missing assets are created or remapped.

Remaining exclusions: diagonals, special/overridden player states, bike,
Surf, fishing, spinning, hole-sink, ordinary actor composites (independent native Fly is supported above), authored tileset `spe1` figures,
true-color sheets, multipart cell sheets, explicit `frameOverride`, and mod-owned
NPC definitions (`actor.def.owner` present, including Ecosystem/TCG paths).
Unknown observed IDs return `missing_model`; mod-owned actors and recognized
special paths return `unsupported`. Hidden actors always take precedence.
No GPU resource, terrain sampling, camera, gameplay or adapter is supplied.
The optional Fly method supplies only the CPU composite described above.

Run from this repository:

```text
python tests/run_native_character_core.py
```

The targeted headless test enumerates both real registries and uses all 120
available ordinary PAK chunks, Python zlib
decompression and Pillow-decoded source PNG pixels. Production Lua performs
its own protected-stream/index/mesh decoding; its decompress boundary is fed
the matching real decoded bytes. Real Player.pose/walkPhase, NPC.pose/walkPhase,
NPC.update step transitions and individual palette setters, SpriteRenderer
constants, PaletteFX, checked-in native palette packs, recolorSample, Loader,
sandbox, event and ResourceOwner code are exercised. ImageData, Game shell,
asset service, ROM-free dataset, input actor bodies/sprite metadata and manager
failure are simulated. Registry coverage also tests synthetic walk requests
for every non-static definition, diagnosing absent resources rather than
claiming these bodies all walk in vanilla. All seven mode IDs are checked for
Player and NPC in Red, Blue and Yellow; Yellow map colors
are supplied native-shaped fixtures, not a ROM-imported map validation.
This is not a live F5, GPU, in-game or cross-renderer visual validation.
Those checks, including final consumer calibration, remain human integration work.
