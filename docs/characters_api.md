# Characters CPU API v1 — OWC-T044

## Temporary Pikachu Christmas hat

Yellow's `SPRITE_PIKACHU` (including the native companion) returns a second
CPU element through `resolveCharacter`. Seasonal association and palette selector
live together in `Registry.pikachu_christmas_hat` in `character_registry.lua`:
set it to `nil` to remove the decoration, then reload the mod. Its idle/walk paths
use the untouched authored meshes. `paletteSprite = "SPRITE_RED"` resolves Red's
existing `PaletteFX.spriteObp` colors independently of Pikachu's palette/OBJ
overrides. Each mesh receives its own palette resolution and recolored texture;
no global palette is edited. The hat shares the body's pose phase, mirror,
breathing, yaw and local transform with no added offset or recentering. OWE uses
the existing `elements` array; historical renderer adapters do not add this hat.
Placement and red/white colors require human validation in game.

Pikachu FLY also uses this association on all supported versions: `flyA` pairs
`pkmn_025_pikachu_christmasshat_fly_up.lua`, and `flyB` pairs
`pkmn_025_pikachu_christmasshat_fly_down.lua`. Both CPU FLY resolvers append the
hat after mount, rider and balloons. It uses `SPRITE_RED` independently and
shares the mount's local transform with no extra offset/recentering. OWE applies
the mount's effective yaw/pitch to this additional element; the rider remains
at index 2 for compensation and Ball attachments. Removing the seasonal
association removes both companion and FLY hats after reload.

## Availability and acquisition

Namespace: `mod.find("PORYGONAL_OVERWORLD_CHARACTERS").exports.characters`.
The facade contains `apiVersion = 1`, `resolveCharacter(actor, context) -> result`
and optional `resolveFly(context) -> result` (dot calls, no `self`).
Optional `resolveCapturePresentation(object, context) -> result` supplies native
capture props through the same CPU schema; see [Native capture](native_capture.md)
for the approved OWC-T050 extension and the required OWE collection ticket.
Contract version, manifest API, mod version and PAK version are independent.

## Optional player locomotion spatial reference (ENV-T144)

`resolveCharacter` may include `locomotionReferenceYaw`, a finite angle in
radians identifying the spatial yaw already baked into `elements[*].localTransform`.
It is supplied only for ordinary player WALK/BICYCLE/SURF representations and
recognized standalone Diagonal appearances. NPCs, fishing and foreground
AIM/THROW/BALL_RAISE overrides omit it. Existing consumers may ignore it.

OWC still resolves poses, palettes, local symmetries (including gait), scales,
artistic offsets and the complete mount/rider assembly. Reflected vertices and
their corrected winding are unchanged. A consumer that owns spatial placement
may compose `R(worldYaw) * R(-locomotionReferenceYaw) * localTransform` about the
existing common anchor. This replaces only spatial rotation: it must never
replace a local reflection with a rotation, alter artistic pivots, or rotate
mount and rider separately. OWE uses the same composition with the existing
FLY pitch inserted between world yaw and inverse reference yaw.

Consumers must retain the original result when this optional field is absent.
No input, native facing or camera policy is added to OWC. The standalone
Diagonal lookup and historical adapters remain compatible without OWE.

## Independent registered representations (ENV-T120 v1.0)

Optional dot call: `characters.resolveRepresentation(request) -> result`.
Check that this function exists. This extends API v1 without changing
`resolveCharacter`, `resolveMounted`, `resolveFly` or the renderer adapters.
The independent path resolves visual assets only; it does not observe or
replace a native actor. Native Ecosystem NPC resolution still requires the
exact live body, owner, map and generation data through `resolveCharacter`.

All three descriptor fields are required:

| Field | Contract |
| --- | --- |
| `species` | Exact case-sensitive species key in the existing Ecosystem visual registry. |
| `pose` | Exact case-sensitive registered pose key; no default or animation clock. |
| `palette` | Final individual colors: dense array of four dense `{r,g,b}` triples, finite RGB values in 0..255, lightest to darkest. |

No optional fields are currently supported. Unknown fields return `unsupported`;
this includes variants, animation phase, native identities and world coordinates.
Choose the pose explicitly on each call; repeated resolutions never advance
animation or simulation. No individual identity, map, habitat, state, native
sprite or `context.time` is required. Palette values are used directly, with no
map, display-mode or custom-ramp conversion. A visual variant expressed solely
by colors uses `palette`; other variant selectors are not supported.

Current registered coverage:

| Species | Poses |
| --- | --- |
| `PIDGEY`, `SPEAROW` | `idle`, `walk`, `flyA`, `flyB` |
| `FEAROW`, `PIDGEOT` | `flyA`, `flyB` (independent SKY use; no terrestrial pose registered) |
| `CHARIZARD` | `idle`, `flyA`, `flyB` (visual resources only; no wild Creature or walk pose) |
| `RATTATA`, `NIDORAN_M`, `NIDORAN_F` | `idle`, `walk`, `lay` |

FEAROW uses `assets/pkmn_022_fearow_flya.lua` and
`assets/pkmn_022_fearow_flyb.lua`, with the existing grayscale texture and supplied
individual palette. Unregistered terrestrial poses return `missing_pose`.
PIDGEOT keeps public poses flyA/flyB, mapped to `assets/pkmn_018_pidgeot_fly_up.lua`
and `assets/pkmn_018_pidgeot_fly_down.lua` without modifying the authored meshes. Wild
SKY and player FLY share artistic resources, never Creature or movement state.

Resolution uses the existing registry's species/pose asset table and allowlisted
Lua-mesh loader. Adding a compatible species or pose there requires no facade
change. Native player appearances, mounts, capture props, TCG bodies and arbitrary
asset paths are not identities supported by this capability. Existing composite
mounted representations remain available through `resolveMounted`.

ENV-T127 extends API v1 with optional `listMounts("FLY"|"SURF")`, returning copied
`{id,label,kind,species,representation,poses,paletteSource,tuning}` entries.
`Registry.mounts` owns selection metadata; species meshes stay in the visual
registry. Both flight poses must be registered and available before a species is
offered. FLY choices are DEFAULT (Bird), PIDGEY, SPEAROW, FEAROW, PIDGEOT, CHARIZARD, PIKACHU;
SURF remains DEFAULT (Seel). Optional `resolveMounted` request field `mount`
overrides `context.mounts.fly`; native `resolveFly` uses that context preference.
An absent/invalid selection uses DEFAULT. A selected-resource failure retries the
whole DEFAULT composite atomically; it never returns only the rider or mount.

Pokémon mounts use `palettes/overworld_species.lua`, the packaged overworld sprite
catalogue, followed by `PaletteFX.effectiveColors`. Their metadata reports
`paletteSource="overworld_species"`. Bird/Seel DEFAULT retain their historical
sources; rider colors remain independent. No Ecosystem service or native battle
palette data is needed to obtain a species ramp.

Catalogue provenance: unchanged copy of Ecosystem's generated
`palettes/creature_palettes.lua`, extracted by `tools/import_creature_palettes.py`
from the 151 normal/shiny overworld PNG pairs. Wild Creature colors use that
catalogue's `resolve(species,variant)` (including SKY population initialization).
OWC packages the same generated data locally; it never loads the Ecosystem mod.
For source updates, replace this generated module with the importer output rather
than editing individual RGB values. The first white ramp entry represents the
sprite's transparent slot; the three opaque colors follow in luminance order.
Meshes retain their existing four-shade texture/UV and alpha contract.
Mounts select the normal variant. Applicable global grayscale, inversion,
classic, custom-ramp and shade-map transforms remain native `effectiveColors`.
OWE provides the native MOUNTS options submenu and persists independent `fly_mount`
and `surf_mount` keys through its existing modOptions bucket. No native FLY/SURF
authorization, team ownership, physics, or Pokémon save record is changed.
Charizard's user assets register idle/flyA/flyB only: the corrected ENV-T127 scope
creates no wild Charizard, Flight Profile, social parameters or population entry.

```lua
local api = mod.find("PORYGONAL_OVERWORLD_CHARACTERS").exports.characters
local value = api.resolveRepresentation({
    species = "PIDGEY",
    pose = "flyA",
    palette = {{245,230,250}, {180,90,160}, {80,40,100}, {15,10,20}}
})
if value.status == "resolved" then
    -- Borrow value.elements[1] for the consumer's own renderer and placement.
end
```

Success is the existing complete CPU schema: `status = "resolved"`, zero
`nativeOrigin = {x=0,z=0,lift=0}`, zero `anchorOffset = {x=0,y=0,z=0}` and one
element with `geometry = {key,vertices,indices}`, `texture = {key,imageData}`
and `localTransform`. Authored coordinates, pivots, UVs and shading are retained;
the row-major local matrix is identity. There is no procedural breathing,
native perch offset, native elevation, mirror or yaw applied. The consumer owns
world position, orientation and altitude and applies them once. This schema is
compatible with the existing OWE CPU consumer; no renderer change is required.

Failures contain `status` and `reason`, without partial `elements`:

| Status / reason | Meaning |
| --- | --- |
| `error / invalid_input` | Missing descriptor, species or pose, or incorrect types. |
| `unsupported / representation_field` | Unrecognized descriptor field. |
| `missing_model / registry_representation` | Species not registered here. |
| `missing_pose / registry_representation` | Pose not registered for this species. |
| `resource_unavailable / representation_palette` | Missing or invalid palette. |
| `resource_unavailable / asset` or `/ texture` | Required resource could not load or recolor. |
| `error / core_retired` | Facade has retired. |
| `error / resolution_failed` | Protected internal resolution failed. |

The existing CPU asset, mirror, source-texture and recolor caches, opaque facade
keys and ResourceOwner retirement are reused. Identical poses/palettes share
compatible resources across independent calls and native bodies; palette changes
do not duplicate geometry. No descriptor or individual is retained. As with the
native API, cached palettes live until provider retirement; consumers must not
mutate or release borrowed arrays or ImageData, and own all GPU resources.
Reacquire after F5 and discard old borrowed references and consumer GPU caches.

Targeted headless verification reuses the existing runner and fixture machinery:

```text
python tests/run_native_character_core.py --representations --temp-root ../.porygonal-temp/ENV-T120/DELETE
```

This selects the independent representation replay and adjacent native interfaces
without the historical Diagonal replay. It checks real meshes/PNG palettes and
resource reuse/retirement in Red and Yellow with simulated ImageData and native
Player/NPC poses. It does not launch the game or validate rendering/gameplay.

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
idle/walk synchronously every 0.05 seconds when `riderPose` is omitted.
The consumer owns that time and pauses.

Optional mounted Capture selection (ENV-T133 v1.0):

```lua
local result = characters.resolveMounted(context, {
    facing = "right", mount = "CHARIZARD",
    pose = "idle",       -- mount UP; "walk" selects DOWN
    riderPose = "aim",   -- "aim" or "throw"; omit for normal synchronized flight
})
```

`riderPose` selects only the rider. It does not choose, pause or retime the mount.
The existing required `pose` or finite `time` still controls the mount; all seven
FLY choices (DEFAULT, PIDGEY, SPEAROW, FEAROW, PIDGEOT, CHARIZARD, PIKACHU) are supported.
Unknown rider values return `missing_pose/mounted_rider_pose`. No gameplay,
appearance token, Ball, target or orientation state is installed. `resolveFly`
and SURF are unchanged; existing requests without the field keep their behavior.

Resources are `assets/_01_red_mount_aim.lua` and
`assets/_01_red_mount_throw.lua` (878 vertices, 640 triangles each), loaded by
the existing `character_lua` allowlist/cache with `assets/grayscale_palette.png`
and the unchanged player/version palette policy. Both use the same mounted
reference: face +Z, anatomical right -X, +Y upward. Geometry and winding are
unreflected. The existing common `R(yaw)*T(partOffset)` applies to both parts,
including each mount's individual seat offsets; consumer world placement is
unchanged. No export or tuning value is rewritten.

Mounted hand reference for a future Ball consumer: the bounds center of the
right-hand component in rider-local mesh units is approximately
`(-3.470572, 8.851967, -0.300460)` for AIM and
`(-3.470572, 9.068692, 0.865495)` for THROW. These are geometry measurements,
not a final artistic Ball calibration. Whole-mesh bounds are AIM
`(-5.918580,-0.396154,-4.691325)..(6.766247,14.521769,6.459870)` and THROW
`(-4.934744,-0.396154,-3.525370)..(6.766247,14.738495,7.625824)`.
Their origins/pivots are the authored mounted reference, not the mesh bounds
center. A future Ball attachment must account for the rider seat translation,
common rotation, Ball mesh center and the distinct hand positions; the validated
terrestrial anchor must not be copied blindly. ENV-T134 activates a separate
`capture.mounted_ball_anchor` in `character_tuning.lua`, initially the AIM hand
reference above, for both HOLD and release. Identity-checked Ball receipts with
`mounted="SURF"/"FLY"` select it; per-mount offsets and common facing are applied
before the existing release correction. Native SURF Capture keeps its mount and
selects the same new rider meshes through `resolveCharacter`. OWE owns airborne
placement and the Water-adjusted SURF base. See Ecosystem's
`docs/mounted_capture.md` for the presentation-only mounted throw contract.

The result uses the existing CPU schema: mount, rider, and optional balloons
at index 3 for Pikachu (ENV-T153). Other mounts retain two elements. Both
`nativeOrigin` and `anchorOffset` are zero: the consumer supplies its own world
anchor. Each local matrix is `R(yaw) * T(partOffset)`, with no additional scale.
The selected mount and rider offsets come from `Tuning.mounts[entry.tuning]`,
rotated by that same yaw exactly once. Pidgeot preserves the user's (0,3,-5)
rider setting; DEFAULT Bird restores the repository's historical (0,8,-5).
OWC owns these relative artistic transforms; OWE owns trajectory, world placement,
terrain elevation and altitude. OWE's renderer applies `T(worldPosition)` once,
without a second terrain sample, map placement, anchor offset or rotation.

ENV-T156: `resolveMounted` adds `flightPitchScale`, a finite number in 0..1.
It comes from optional `Tuning.mounts[entry.tuning].flight_pitch_scale` in
`character_tuning.lua`. Missing/invalid values resolve centrally to 1.0; Pikachu
explicitly uses 0.0. Other mounts need no additional setting. The optional
metadata changes neither matrices nor poses, palettes, clocks or gameplay in
OWC. It does not change `resolveFly` or historical adapters. Older consumers
may ignore it; OWE defaults absent/invalid metadata to 1.0 for older providers.
OWE multiplies the effective request pitch (after Capture's override) once by
this scale, then calculates rider counter-pitch from that visual pitch. Pikachu's
body, rider and balloons therefore keep their authored yaw/offsets without
dynamic pitch; intermediate scales proportionally affect mount and rider.
There is no menu option, extra interpolation or controller physics change.

FLY logical `idle` / `walk` retain their cadence and now explicitly mean UP/DOWN
(ENV-T127 v1.2). Without `riderPose`, both parts use that shared artistic phase:

| Mount | UP (`idle`) | DOWN (`walk`) |
| --- | --- | --- |
| Rider, except Pikachu | `assets/_01_red_mount_up.lua` | `assets/_01_red_mount_down.lua` |
| Rider on PIKACHU | `assets/_01_red_mountpikachu_up.lua` | `assets/_01_red_mountpikachu_down.lua` |
| PIKACHU | `assets/pkmn_025_pikachu_fly_up.lua` | `assets/pkmn_025_pikachu_fly_down.lua` |
| PIKACHU balloons | `assets/pkmn_025_pikachu_balloons_up.lua` | `assets/pkmn_025_pikachu_balloons_down.lua` |
| DEFAULT Bird | `assets/_09_bird_fly_up.lua` | `assets/_09_bird_fly_down.lua` |
| CHARIZARD | `assets/pkmn_006_charizard_fly_up.lua` | `assets/pkmn_006_charizard_fly_down.lua` |
| PIDGEOT | `assets/pkmn_018_pidgeot_fly_up.lua` | `assets/pkmn_018_pidgeot_fly_down.lua` |
| PIDGEY, SPEAROW | existing flyA | existing flyB |
| FEAROW | existing flyB | existing flyA |

Legacy A/B assignments were established by comparing lateral wing-tip geometry
to the new authored UP/DOWN references, not by assuming A means UP. Fearow's
mount-only `flightPoses` metadata expresses its different authored order; its
independent/wild pose registry is unchanged. Pidgeot's public flyA/flyB aliases
continue to work for independent SKY resolution. No authored mesh is rewritten.
ENV-T151 adds native species 025 (`PIKACHU`) through the same FLY list and
overworld species palette. Optional `Registry.mounts.FLY[].riderPoses` maps
`flyA`/`flyB` to rider resources; absent entries use the generic rider.
Explicit Capture `aim`/`throw` takes priority and still uses
`assets/_01_red_mount_aim.lua` / `assets/_01_red_mount_throw.lua`, whose artistic
fit on Pikachu is provisionally accepted. Omitting that override immediately
restores the current Pikachu UP/DOWN rider pose. `Tuning.mounts.pikachu` in
`character_tuning.lua` starts both `mount_offset` and `rider_offset` at (0,0,0),
preserving the authored references with no additional artistic displacement.
OWE's spatial yaw/pitch, rider counter-pitch and final Ball attachment keep
the rider at index 2. With the local Outline route enabled, the
six Pikachu resources use the existing original-file fallback because no batch
variant exists; no switch, conversion or mesh is changed. No Ecosystem
population, SURF pose or historical adapter is modified.
SURF alone retains the existing packaged `red_mount_idle` / `red_mount_walk`
references. All use `assets/grayscale_palette.png`. Existing
CPU geometry/texture caches and borrowed-resource lifetimes are reused. Failure
of either part returns the existing failure status without partial `resolved`
elements. Retirement returns `error/core_retired`.

ENV-T153: Pikachu's body exports now exclude balloons. `balloonPoses` and
`balloonPalette` in `Registry.mounts.FLY` declare the optional balloon pair;
`lookupFly` exposes it as `definition.balloons`. CPU `resolveMounted` and
`resolveFly` append it after the unchanged mount/rider pair. Both use the mount
offset and full mount spatial transform. Only rider index 2 receives OWE's
counter-pitch; AIM/THROW keeps balloons present and uses the existing zero-pitch
Capture override. The held Ball still inherits the final rider matrix and the
released projectile remains detached.

The artistic ramp `Tuning.palettes.pikachu_balloons` in `character_tuning.lua`
uses four RGB 0..255 triples in lightest-to-darkest order: highlight (255,240,154),
base (150,201,224), shadow (86,142,170), outline (38,50,56). These are initial
artistic settings, not extracted native colors. The ramp passes through native
`PaletteFX.effectiveColors` and the existing shared PNG recolor/ImageData cache,
so native display/custom modes remain applicable. There is no Environment
palette/group/map reference. Geometry and GPU image caches retain their existing
keys and lifetimes; matching final colors may safely share a recolored texture.
Only Pikachu FLY gets a third visible/shadow draw. The mount list also checks
availability of both balloon exports.

Historical adapters are unchanged and still consume `definition.parts` (two
parts); they do not display the new separate balloons. Extending their palette
handling is outside ENV-T153 and needs separate authorization. No exporter,
mesh format, shader, manifest, backface or Outline conversion is changed.

Palette behavior matches ENV-T087 v1.1: rider follows the ordinary player's
OBJ/custom-ramp policy; DEFAULT Bird retains its historical policy, including its
ADVANCED sprite-OBP resolution. Selected Pokémon use the packaged overworld
species catalogue followed by native `effectiveColors` global transforms.
Raw `mapColors` are not used as a shared ramp.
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
| `context.mapColors` | Raw native map palette, dense array of four `{r,g,b}` triples; finite RGB in 0..255 | No default. Needed by vanilla map/display-color modes, including a custom ramp. Optional for ADVANCED, Red/Blue OG hardware OBJ mode and Ecosystem bodies. Never pre-apply `effectiveColors`. |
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
The explicit Player diagonal appearance exception is described below; its
identity comes from the selected token, never from `sprite.def.id`.

Missing/invalid required input yields `error`; a missing or unusable required
palette yields `resource_unavailable`. Internal failures are caught and return
fixed diagnostics, without private registry/PAK objects or exception text.

## Result and CPU resources

`resolveCharacter` returns one element for ordinary bodies, Bicycle and Fishing,
and two elements for Surf. This complete field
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
-pi/2; SE +pi/4, NE +3pi/4, NW -3pi/4, SW -pi/4, with
`x'=cos(theta)*x+sin(theta)*z` and
`z'=-sin(theta)*x+cos(theta)*z`.

OWC composes `Translation(0, artisticOffsetY, 0) * RotationY * authored scale * breathing scale`. Ordinary models'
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

### Native Surf, Bicycle and Fishing (ENV-T117)

`resolveCharacter` also resolves these native Player appearances through the same
`Registry.lookup` paths used by all four historical renderer adapters. No adapter
needs to be active. API v1, arguments and borrowed CPU resource ownership remain
unchanged; no new export or consumer-side appearance selection is required.

The single native `actor:pose()` observation supplies the selected sprite,
position, facing, phase and flip. Native `surfing`, `onBike` and `fishing` gates
admit only their corresponding existing typed representations. The registry
receives `isPlayer`, `fishing`, `spriteDef` and `spriteImage`; Fishing takes the
existing registry priority, and Bicycle uses the observed sprite identity/image.
Movement and `stepLanded` retain the existing idle-scale policy. Appearance
ownership, visibility and unsupported foreground overrides keep their priority.

- Surf returns mount then rider, using the existing Seel and Player mount
  idle/walk assets, per-part mirrors, `floating_offset` and `rider_offset`.
  Each local matrix is `R(yaw) * T(partOffset)`, with no breathing on the
  composite, matching the adapters. Both parts use the observed sprite's
  effective native palette, as in the existing Surf adapter paths.
- Bicycle returns the existing Player/bicycle idle or walk mesh, including its
  native mirror, palette and stationary breathing scale.
- Fishing returns the existing Player fishing idle mesh with its authored rod;
  it does not invent a separate rod or a new fishing animation. Native pose
  facing, lift (including fishing shake) and transition timing remain native.

Native origin, signed lift and world-axis anchor `(8,0,8)` are unchanged for all
three paths. No terrain, Sea height or Water/WPO displacement enters the CPU
result. OWE already applies its shared Water translation once to every Surf
element before the visible and shadow passes. Consumers must iterate the full
`elements` array and preserve each supplied local transform.

Surf resolves atomically: a missing mount/rider asset, texture or palette returns
a failure without partial elements. Geometry, mirrors, recolored ImageData,
opaque keys, cache identity and retirement use the existing mechanisms.
Unsupported special bodies still return failure for the consumer's normal
fallback. Ordinary NPC Seel remains a single body. `resolveFly` and
`resolveMounted` retain their existing independent Fly behavior.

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

### Diagonal Player locomotion and foreground priority

The existing `Registry.lookupDiagonalAppearance` recognizes exactly twelve
token IDs: `PORYGONAL_DIAGONAL_{NE,NW,SE,SW}_{idle,walk1,walk2}`. The resolver
queries native `Player:hasAppearanceOverride()` after its single pose
observation. It accepts a diagonal only when the returned selected token's
`sprite` is exactly the observed sprite. `token.spriteId` supplies identity;
cell-based fixed one-frame sheets need no `sprite.def.id`. An invalid known
sheet returns `missing_pose/native_pose`; it cannot fall back to ordinary Red.
Other selected appearance overrides retain their existing unsupported statuses.

Source priority is native visibility, native selected appearance (foreground
before eligible locomotion), exact diagonal token mapping, then ordinary
cardinal pose/registry resolution. No physical input, intention, camera basis,
position delta or movement-provider history is read by OWC. A provider's last
diagonal `stepState` can be stale during a cardinal and is deliberately unused.

Current DIA-T007 v1.1 emits these appearances only from committed diagonal
step notifications, choosing their world dx/dy and native animationPhase.
A one-button world diagonal therefore resolves diagonally; a two-button world
cardinal follows the native cardinal tuple. Refused/turning diagonal intentions
install no new diagonal pose. Rotation of the camera without movement changes
neither path. This relies on Diagonal's existing presentation contract rather
than implementing movement or interpreting inputs in OWC.

`idle` selects existing `red_idle`; `walk1` and `walk2` select `red_walk`.
East is mirrored, XOR `walk2` for the other foot. The explicit pose/mirror wins
over native phase/flip, with no second gait or clock. Diagonal yaw replaces
cardinal yaw in the same final `localTransform`; geometry, textures, palettes,
breathing, anchor, signed lift and lifecycle use the common ordinary path.
Rotation alone allocates no new CPU geometry. Consumers, including OWE and any
shadow consumer, apply the supplied transform once without extra artistic yaw.
No shadow pass or historical shadow migration is provided.

At completion Diagonal explicitly selects diagonal idle, even if native phase
still says walk. That token preserves the orientation at rest. Diagonal clears
it on new directional commands, cancellation, option changes and context
reacquisition. Engine token validity also handles map/body replacement, Action,
disable/unload and F5. OWC stores no orientation history, so a retired or hidden
token cannot leave a cached diagonal on a replacement body.

Enable Diagonal's **Sprites diagonaux** option (default OFF) to obtain all eight
orientations. With it OFF, or without Diagonal, the native cardinal pose remains
the only supported orientation source. There is no general public persistent
8dir actor-facing API here. Diagonal currently authors only ordinary on-foot
Red Player. Registered NPCs remain cardinal; no diagonal NPC support is claimed.
The core has no dependency on OWE or Diagonal and works without either.

Sword uses foreground appearance ownership, cardinal attack directions and
fixed visual facing for HOLD; foreground always wins over locomotion in native
Player policy. Its DRAW/SWING/SPIN overrides and even foreground `SPRITE_RED`
HOLD remain `unsupported/special_appearance` in this native API, as before.
OWC never substitutes the hidden diagonal for an unsupported attack. After
foreground release, only a still-eligible locomotion token may reappear;
Action may already have retired it, so a new accepted step may be needed.
No Sword pose, attack direction, or complete native Sword integration is added.
An OWE actor diagnostic fallback can therefore still appear during Sword.

**Public API v1 is unchanged:** no new argument, field, export or mandatory
dependency. Historical adapters and `historical_integrations` default OFF are
unchanged; their graphical compatibility is not validated here.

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

### Native Ecosystem representation (OWC-T046)

The same API v1 resolves NPCs whose exact `actor.def.owner` is
`porygonal_ecosystem`, without enabling historical integrations. Other mod-owned
NPCs retain their unsupported policy. No extra consumer argument or export is needed.

| Species | Registered poses |
| --- | --- |
| Rattata, Nidoran male, Nidoran female | idle, walk, lay |
| Pidgey, Spearow | idle, walk, flyA, flyB |

These are the existing five species and 17 Lua meshes, loaded by the existing
allowlisted mesh loader, with the shared `assets/grayscale_palette.png`.
Flight references use the tracked lowercase `flya.lua` / `flyb.lua` filenames.
No mesh, texture, PAK, calibration, gameplay state or locomotion is changed.

After a single native pose observation, `ecosystemReplacementFor` calls
`creatureVisualData(actor.mapId, actor.id, actor)` on the currently available
Ecosystem export. The observed body itself is mandatory on this path. Ecosystem
validates the current population, body lease, pending construction, ownership,
map and exact body identity. OWC also checks returned map/ID and generation
identity, exact observed sprite, source-map provenance and finite colors.
Name, ID or sprite alone never establishes a creature's identity. A failed
Ecosystem request never proceeds to the vanilla registry, even with a vanilla
sprite ID. The core remains usable for ordinary characters without Ecosystem.

The existing Ecosystem registry selects idle/walk from native phase for ACTIVE
and visible CAPTURE_OWNED bodies, and lay for compatible terrestrial KO bodies.
Bird flight requires the actual native flying sheet and walker appearance;
ACTIVE alone does not imply flight. Perched non-walker birds select idle.
Pidgey/Spearow KO have no registered lay and return an explicit missing pose.
Unrecognized bird appearances are refused rather than substituted.

Individual colors and chromatic variants come exclusively from
`creatureVisualData.colors`, as four dense finite RGB triples in 0..255. They
go directly to existing `textureDataFor`, independently of Player, vanilla OBJ,
map colors or display-ramp palette selection. Invalid palettes cannot resolve
as a gray texture. Identical source/palette combinations share ImageData and
opaque texture keys; changing only palette never duplicates geometry.

Terrestrial cardinal yaw and gait mirror use the common observed-pose rules.
Flight retains the registry's particular mirror rule (right-facing mirrored,
without alternating reflection from gait flip). Only definitions with
`flight_heading` use a finite nonzero native `directMovement.dx/dy` while
`actor.moving`: `yaw=math.atan2(dx,dy)`. This replaces cardinal yaw, with no
interpolation or extra rotation. When the segment stops or is invalid/zero,
the last valid flight yaw persists; without valid history, native facing wins.

Flight history uses weak exact-body keys and compares creature ID, population
and body generations, native NPC ID/map, source-map and viewed-map references
and IDs, sprite/definition and appearance identity. A changed identity/context,
non-flight appearance or failed/hidden resolution clears it. Runtime retirement
also clears it. Normal flyA/flyB phase changes preserve it. Missing resolutions
due to culling do not expire history by frame/time: a returning body revalidates
the current identity/context before reuse. OWC installs no lifecycle observer;
transient changes occurring entirely between observations are known only when
the native identity, generation, appearance or context exposes a change.

Common breathing retains tuning speed 0.70, Y 0.03, XZ 0.02 and the existing
native movement signal. Idle and compatible KO lay breathe, real motion
suspends breathing, and the registry disables it during flight. No new clock
or position-delta motion observation exists.

`nativeOrigin` and `anchorOffset` are unchanged. Native `NPC:pose()` already
includes `visualElevation*16` in the signed lift; OWC never adds it again.
The confirmed perched artistic offset remains exactly **-11**, solely in
`localTransform` translation slot 8 (row-major, column vectors). Composition is
`T(world) * T(0,-11,0) * RotationY * Breathing`; the offset is never scaled by
breathing. Perched world Y is `GroundHeightOWE + visualElevation*16 - 11`.
Ground height, GPU allocation, depth, camera and culling remain consumer work.

Native invisibility/destruction returns hidden without elements before pose,
Ecosystem query or artistic loading. CAPTURE_OWNED alone never hides a body.
That Ecosystem creature-body path adds no Ball, aim, PresentationObject, new shadow
or capture gameplay. Capture props use the separate optional capability documented
in [Native capture](native_capture.md).

Additional reasons reuse existing public statuses:

| Status | Ecosystem reason |
| --- | --- |
| `missing_model` | `ecosystem_species`: unregistered species. |
| `missing_pose` | `ecosystem_pose`: unavailable pose/appearance, including bird KO; `ecosystem_state`: unsupported creature state. Common `native_pose` validation still applies. |
| `unsupported` | `ecosystem_body`: invalid/stale/foreign exact body receipt, identity, observed sprite or source map. Other special/native artistic paths retain existing reasons. |
| `resource_unavailable` | `ecosystem_palette`: invalid individual colors; `ecosystem_unavailable`: absent/unavailable service/export. Existing `asset` / `texture` reasons cover loading/recolor failures. |

Geometry/mirror variants, winding, UV/VertexShade, shared recolors, opaque keys,
resource ownership and idempotent ResourceOwner retirement use the common CPU
path. Rotation alone allocates no new geometry. A retired facade still returns
`error/core_retired` before observing the actor. No mod teardown order is assumed.

### Common statuses

Only `resolved` has `nativeOrigin`, `anchorOffset`, and `elements`. Every other
status returns `{status=...,reason=...}` with no graphical elements.

| Status | Meaning / current reasons |
| --- | --- |
| `resolved` | Complete CPU representation: one ordinary element, or two/three Fly elements; no reason field. |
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

A complete `resolved` result has mount then Red rider, plus optional Pikachu balloons, with the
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

Resources come through `Registry.lookupFly(pose)`. Its historical logical
`idle` / `walk` phases select DEFAULT Bird's UP / DOWN exports through the
validated allowlisted Lua CPU loader.
The optional selected species is resolved through its existing visual registry.
The FLY rider uses `_01_red_mount_up` / `_01_red_mount_down` in the same phase,
except Pikachu's `riderPoses` override described above (ENV-T151).
The old packaged rider poses remain unchanged for SURF. Both use
`assets/grayscale_palette.png`. This mapping also
applies to `resolveMounted` and existing historical adapters using `lookupFly`;
their cadence, transforms and public pose arguments remain unchanged.
The focused command `python tests/run_native_character_core.py --mount-poses
--temp-root ../.porygonal-temp/ENV-T151` checks UP/UP and DOWN/DOWN for all seven FLY
mounts under Red/Blue/Yellow, the real rider geometry, SURF references and teardown.
It also checks Pikachu-specific riders, Capture priority/restoration and active
Outline original-file fallback, independent species aliases, rider palette independence, the native
Charizard identity and actual recolored RGBA under global modes. Palette diagnosis:
CHARIZARD is correctly Dex 006 / internal 180, but battle `monPal` selects REDMON.
Neither that ramp nor the named native CHARIZARD ramp matches the overworld
reference. Mounts now use the same generated sprite source as wild representations:
Charizard's normal opaque colors resolve to #EE7B18, #4A83A4 and #000000 before
global transforms. No Charizard exception or mount-local RGB table is used.
Ordinary native `SPRITE_BIRD` still resolves its terrestrial `bird_idle` /
`bird_walk` resources: no native flight state is inferred. Bird is not added
to the independent species contract of `resolveRepresentation`.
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
is `T(trajectory) * R(yaw) * T(partOffset)`. Mount and rider offsets are read
unchanged from tuning; the rider offset rotates with the assembly. Artist settings remain
in `character_tuning.lua` (`mounts[selection.tuning]`, `fly.animation`) and their semantic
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
| `resolved` | Complete mount/rider assembly, plus optional Pikachu balloons; no reason. |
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
assets, the twelve selected on-foot Red diagonal appearances described above,
gait mirror, breathing, native visibility and signed lift. The former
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

Remaining exclusions: diagonal NPCs, other special/overridden player states,
spinning, hole-sink, other ordinary actor composites (native Surf and independent native Fly are supported above), authored tileset `spe1` figures,
true-color sheets, multipart cell sheets, explicit `frameOverride`, and other mod-owned
NPC definitions (`actor.def.owner` present, except the exact Ecosystem path above).
Unknown observed IDs return `missing_model`; other mod-owned actors and recognized
special paths return `unsupported`. Hidden actors always take precedence.
No GPU resource, terrain sampling, camera, gameplay or adapter is supplied.
The optional Fly method supplies only the CPU composite described above.

Run from this repository:

```text
python tests/run_native_character_core.py
```

The targeted headless test enumerates both real registries and their ordinary,
Surf, Bicycle, Fishing and Fly PAK assets, using Python zlib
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

OWC-T046 extends this same runner with all 17 real Ecosystem Lua meshes and the
real PNG pixels, native NPC.pose/walkPhase, registry pose/mirror rules, palette
sharing, breathing, flight heading/stop/history invalidation, culling gaps,
visibility, capture-owned bodies, signed elevation and -11 perch calibration.
The actual OWE `worldTransform` function is read in isolation to verify matrix
composition with a simulated terrain sampler. Ecosystem service responses and
exact-body rejection, population/body reconstruction and input bodies are
simulated; the upstream population/lease implementation was inspected, not
executed by this replay. Existing native loader/sandbox and ResourceOwner checks
remain. No live OWE rendering, GPU, game, real F5 or visual acceptance is claimed.

The same targeted runner also loads the current sibling
`../porygonal_diagonal/main.lua` (DIA-T007 v1.1) with simulated public world,
camera and appearance services. Real native Player pose, OWC registry, PAK
and PNG processing are retained. It exercises all twelve diagonal IDs without
sprite definition IDs, explicit phases against differing native clocks,
matrix/mirror/resource sharing, one-button diagonal and two-button cardinal
intentions, no installed pose on refusal, idle persistence across camera
changes, foreground Sword-shaped overrides, native suspension, invalid sheets,
exact sprite matching, option disable, cancellation and map reacquisition.
Notifications and handle retirement in this replay are simulated; it does not
validate actual movement execution, real Sword gameplay, live F5, GPU shadows
or locomotion feeling. Without the sibling checkout this test is unavailable;
the production core does not require it.

## Swimmer Lua poses (ECO-T142 v1.1)

`SPRITE_SWIMMER` uses the existing `character_lua` loader/allowlist and native
idle/walk frame resolution for both Red/Blue and Yellow:

| Previous protected mesh key | Authored Lua export |
| --- | --- |
| `assets/swimmer_idle.lua` | `assets/_22_swimmer_idle.lua` |
| `assets/swimmer_walk.lua` | `assets/_22_swimmer_walk.lua` |

The registry's native cardinal rotation/mirror convention remains unchanged
(reference DOWN/+Z), with unit mesh scale and unmodified pivots. Idle bounds
are X [-5.737696, 5.737696], Y [-6.427315, 7.813152], Z [-5.677266, 4.832335];
walk bounds are X [-5.737696, 6.033783], Y [-7.686783, 8.446161],
Z [-8.353755, 6.413247], in the existing native-pixel mesh convention.
These are exported geometry bounds, not a visual calibration.

The common texture remains `assets/grayscale_palette.png`; native palette
selection still owns the colors. The engine's
`assets/generated/sprites/swimmer.png` and the protected PAK are retained.
There was no direct per-pose Swimmer PNG mesh reference in the current OWC
registry: the old `.lua` mesh keys selected protected geometry. Native PNG
fallbacks and historical renderer resources have not been deleted or rewritten.
OWE consumes these Lua poses through the existing character facade and retains
its generic maritime Swimmer water/wave alignment. No NPC data or dialogue changes.

Targeted CPU-only verification, using the existing native fixture runner:
`python tests/run_native_character_core.py --swimmers --temp-root ../.porygonal-temp/ECO-T142/DELETE-native-core`.
The generated fixture is automatically deleted. This checks native NPC pose,
four cardinal orientations, unit scale, palette pixel baking, the two real Lua
exports, cache/retirement and native PNG fallback references. It launches no game
or GPU and does not run the full historical representation suite.
