# Native capture representation — OWC-T050 v1.0

OWC supplies capture CPU representations; OWE does not yet collect capture
PresentationObjects. This is not an in-game capture validation. Historical
integrations remain OFF. The optional public extension below was explicitly
approved during T050; existing characters v1 signatures/results stay unchanged.

## Native Red

`characters.resolveCharacter(player, context)` recognizes the exact active
appearance token selected by native `Player:hasAppearanceOverride()` when its
sprite is the observed pose sprite. `ECO_CAPTURE_RED_AIM` uses `assets/_01_red_aim.lua`;
`ECO_CAPTURE_RED_THROW` uses `assets/_01_red_throw.lua`. Both authored poses face +Z
with the active anatomical right hand on -X. Capture ignores native sprite
reflection and rotates the unreflected reference with the existing facing yaw.
Palette policy and disabled breathing are preserved. The selected override replaces ordinary Red in one result.
Capture's own `ECO_CAPTURE_RED_AIM_NE/SE/SW/NW` and corresponding THROW aliases
reuse the same native sprite sheet, frames and meshes. They carry visual intent
through the existing appearance override, independently of locomotion overrides.
Ecosystem quantizes the actual world vector from Player to target using
`floor((atan2(dx,-dy) in degrees % 360)/45+0.5)%8`. Clockwise sectors from North are
`up, NE, right, SE, down, SW, left, NW`; zero/invalid vectors retain the last
visual facing. Cardinal native facing remains unchanged. HOLD updates its alias
only when needed; THROW freezes it at confirmation. Release/cleanup clears the
visual state and the native appearance policy resumes.
Release, cancellation and pending immediately resume native appearance policy.
Native invisibility/Fly masking and unsupported spinning/hole-sink retain priority.
No capture timer or gameplay state is introduced.

## Optional PresentationObject capability

```lua
if type(characters.resolveCapturePresentation) == "function" then
    local value = characters.resolveCapturePresentation(object, context)
    -- value has the existing characters v1 CPU result schema.
end
```

Use a dot call with the **actual native object**, not an entity/NPC conversion,
handle, layer entry or reconstructed descriptor. Context is the existing
`{state,time,mapColors,sourceMap?}`: finite sampled time, raw map colors, and the
native source map (default `state.map`). The exact object must still belong to
`state.presentations[object.mapId]`; source-map ID must match. Hidden/destroyed
objects return `hidden/native_visibility`; removed objects return
`hidden/capture_removed`. These results contain no elements.

Ball identity is queried through existing Ecosystem
`captureBallVisualData(mapId, presentationId, observedPresentation)` and reuses its
exact-body, native-list, active-mode, current-map and cleanup checks. The receipt
contains `mapId,presentationId,ballType,role,colors`. During a projectile phase,
the optional `launch` snapshot adds `startPosition={x,y}` in cells,
`startElevation` in cells, cardinal `facing`, and native normalized `progress`.
Nested data are copies; no controller or gameplay handle is exported.
Optional `visualFacing` on held/projectile receipts uses the same eight values.
It drives both the held hand rotation and the release correction, while
`launch.facing` remains cardinal for older consumers. Missing/unknown visual
facing falls back to native facing (or `launch.facing` for projectiles).
Roles are `held` (AIMING),
`projectile` (THROWING/IMPACT) and `shake`
(WIGGLING/WIGGLES_COMPLETE/SUCCESS). Final four-color individual palettes are used
unchanged. Current local asset names are `assets/ball_poke.lua`,
`assets/ball_great.lua`, `assets/ball_ultra.lua`, `assets/ball_master.lua`; the old
`*_idle.lua` names were already deleted/renamed before this ticket.

Aim uses the historical recognition contract: Ecosystem service, native owner ID
prefix `porygonal_ecosystem_presentation_<digits>`, and exactly two ordered layers
`ECO_AIM_BACK/beforeActors` and `ECO_AIM_FRONT/afterActors`, with their native
Red palette source. Both layer palettes must agree; OBJ palette override is
rejected. There is no separate public aim query in the current Ecosystem checkout.
Its shared `assets/aim.lua` mesh becomes **one** element/object, with native
visibility, position and elevation. There is no native orientation, scale or
animation field on the current aim PresentationObject; historical local rotation
and scale remain identity, with Y calibration `2.414498`. No invented transform
or gameplay identity is added. No 2D layer splitting is reproduced in the 3D mesh.

Successful results borrow the existing CPU arrays/ImageData and opaque cache keys:

* `nativeOrigin={x=object.px,z=object.py,lift=object.visualElevation*16}`.
* `anchorOffset={x=8,y=0,z=12}` for held/projectile; Z is 8 for shake/aim.
* One `elements` entry, with `geometry`, `texture` and row-major `localTransform`.

Native held Ball resolution places its bounds center at
`character_tuning.lua: capture.ball_anchor`, in local native-pixel mesh units:
`(-3.486649, 9.600411, -2.283736)`. This is the bounds center of the outer right-hand
component in `assets/_01_red_aim.lua`, facing +Z with anatomical right on -X.
The previous `(-6, 9.8, 1)` calibration positioned the mesh origin, not its center.
All four Ball meshes have bounds center `(0.1106535, 0, -0.0000005)`; OWC measures
the loaded mesh once and compensates it independently of the rotated hand anchor.
The Y setting is absolute height above Red's ground anchor, not extra native lift.

Projectile base translation remains native frame geometry:
`(width/2-anchorX, anchorY-height/2, 0)`. With a valid `launch` snapshot, its release
offset uses the same tuned hand center and frozen facing. This offset is multiplied
by `1-progress`: at progress zero the rendered center matches HOLD exactly; at
progress one the original projectile transform is restored. Existing roll is
unchanged. An older provider without the snapshot keeps the legacy projectile
rendering. Only returned visual matrices change; native coordinates, elevation,
timing, collisions and destination remain untouched. Legacy adapter offset tables remain unchanged.
No second hand attachment or Ball is generated by Red resolution.

## Mounted held attachment (ENV-T138)

For mounted held Capture Balls, the optional `riderAttachment` result contains
`anchor={x,y,z}` in rider mesh space and `center={x,y,z}` as a numeric 1..3 array
of the loaded Ball mesh bounds center. The anchor is exactly
`capture.mounted_ball_anchor`: seat offsets are deliberately not included.
OWE composes `BallWorld = RiderWorld * T(anchor-center)` from the rider's final
submitted matrix, after seat/pose transforms, yaw, pitch, world placement and
Water. Neither art settings nor native objects are modified by this composition.
The legacy local matrix remains present for consumers without attachment support.

Mounted projectiles optionally expose `projectileAttachment` with `anchor`,
`center`, the existing copied `launch` snapshot and `localTransform` containing
the native frame/roll matrix before release correction. OWE binds the first
projectile observation to the last held sample using the selected native
appearance token, provider and map. It freezes the held world center and world
base, then applies the existing `1-progress` correction to the logical projectile
displacement. Subsequent rider motion/Water never moves that released frame.
If HOLD was never rendered, the first available composite is sampled once.
GPU recreation preserves this numeric release frame; provider replacement and
retirement clear it. No simulation clock, trajectory or Ecosystem contract changes.

## SUMMON anchor adjustment (ENV-T138)

Only `character_tuning.lua: summon_ball_anchor` changes the SUMMON artwork.
The loaded Poké Ball mesh has maximum pairwise vertex distance `6.949728`
native pixels at the existing unit presentation scale. Anatomical outward -X
therefore moves by `3.474864`; forward +Z moves by `0.5`; Y stays unchanged:
`(-1.870557,10.9071025,-4.646762)` becomes
`(-5.345421,10.9071025,-4.146762)`. Capture's terrestrial and mounted anchors
remain untouched. The held Ball center and `resolveSummonAnchor(facing)` use
this same setting, so existing smoke placement follows the new disappearance
point. BALL_RAISE duration, ECO_BALL_POOF and FX_COMPLETE continuation are unchanged.

OWC reuses its existing eight-entry yaw table: reference SOUTH/+Z is zero,
EAST is +pi/2, NORTH is pi, WEST is -pi/2; diagonals lie halfway between.
Both poses and the tuned hand anchor use these same rotations, without reflection.
The separate diagonal locomotion overrides and native orientation contract remain
unchanged. Neither pose nor held attachment reads the camera. OWE and Diagonal
are optional; without OWC the aliases render the original cardinal 2D frames.

Projectile rotation reuses historical visual rolling: distance from the first
observed position divided by authored radius `3.097192`, with axis/sign from the
historical adapter. It observes native positions, never recomputes trajectories.
Repeated views or time changes alone do not advance it. The first observed
position is the roll origin, so collection should start at projectile creation.
Weak object history resets on observed failure/hidden/removal, changed identity,
sprite, source/view-map references and provider retirement. Transient changes
entirely between observations are not inferred.

Ground capture uses native `frameIndex` 0/1/2 for X offset 0/-1/+1, the historical
tilt `-offset/3.097192`, and the mesh's rotated minimum Y for terrain support.
SUCCESS retains its existing last frame. Ecosystem owns removal and transitions;
OWC creates no objects and retains no draw list or simulation clock.

Other failures contain only `status,reason`: `error/invalid_input`,
`error/invalid_pose`, `unsupported/capture_object`,
`missing_pose/capture_frame`, `resource_unavailable/capture_palette`,
`resource_unavailable/asset`, `resource_unavailable/texture`,
`error/resolution_failed`, `error/core_retired`. An unrecognized or invalid
historical identity/palette receipt can return `unsupported/capture_object`.
The provider's standard protected boundary, CPU caches, allowlisted mesh loader,
shared source/recolor textures, idempotent retirement and outline batch routing
with fallback are reused. Consumers must discard old borrowed data after F5 and
own/release all GPU resources. No mesh was changed by T050.

## Autonomous OWE connection ticket

Current OWE `environment/actor_presentation.lua` collects entities/player/ghosts,
optional Fly and independent population actors. It does not collect native
capture PresentationObjects; `environment/render_pipeline.lua` explicitly omits
independent native field presentations. Ordinary native Red poses already pass
through `environment/character_presentation.lua:prepare` and need no extra Red.

Required OWE work, confined to collection/rendering:

1. Capability-check `resolveCapturePresentation`. Collect current and supported
   neighbor native presentation lists using existing source-map/terrain context.
   If using `PresentationEntries.collect`, filter presentations and deduplicate
   by exact owner object: Aim contributes two native layers but one 3D result.
   Do not submit a second Red, a second held Ball, or retained previous-phase props.
2. Resolve once per object/frame before visible/shadow passes. Feed complete
   successful results to OWE's existing Characters GPU preparation/cache. Do not
   call `resolveCharacter` on props. Reuse prepared draws between passes/eyes.
3. Compose the existing world matrix once: native X/Z + anchor, terrain height at
   that ground anchor, signed `lift`, source-map placement, then local matrix.
   Do not add SpriteRenderer anchors, visual elevation or artistic offsets again.
   Ground shake's support height and held offsets are already in localTransform.
4. Consume both native Aim layers when resolved; handle hidden without restoring
   a stale representation. Define the existing consumer's diagnostic/fallback
   behavior for other failures. Preserve historical shadow participation: Aim
   once, projectile/shake once, held Ball excluded; the existing Ecosystem Ball
   receipt distinguishes roles without changing the CPU schema.
5. Rebuild the draw list from live sources each frame; discard removed objects
   and old phase draws. Reuse OWE GPU retirement on OFF/F5/provider replacement,
   never release OWC CPU data. Preserve OWE culling and source-map placement.

OWC owns resource selection/local art; OWE owns collection, terrain/world
transforms, GPU, visible/shadow rendering; Ecosystem owns all capture gameplay
and presentation lifecycle. No wrapper or external runtime change is required.

## Verification

From OWC, with sibling Ecosystem and gen1recomp-lab checkouts, Python Pillow and
LuaJIT installed:

```text
python tests/run_native_character_core.py --capture --temp-root ../.porygonal-temp/OWC-T050
```

The targeted replay uses real native Player.pose/PresentationObject methods,
Ecosystem CapturePresentation and captureBallVisualData, existing real meshes,
PAK/PNG and simulated ImageData/services. It covers Red/Blue/Yellow, four Balls,
hand offsets, aim/throw/normal/cancel transitions, projectile rotation/elevation,
shake support/frames, aim positioning/removal, identity/map rejection, shared
resources, teardown, adjacent Surf/Bike/Fishing/diagonal/Fly and historical OFF.
Lua props select the active outline batch; the original PAK fixture exercises
fallback for ordinary bodies. No GPU/game is launched. Visual correctness and
gameplay remain human validation after the OWE connection.

The adjacent `--representations` replay currently fails at the Blue selected
mount resource fallback assertion in `tests/independent_representation.lua:155`.
It also fails with the exact runtime saved before T050; this pre-existing issue
was not changed in this capture ticket.
