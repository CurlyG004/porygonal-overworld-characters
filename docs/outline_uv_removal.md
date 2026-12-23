# Historical outline UV conversion

OWC-T048 v1.0, Outline Migration. The original assets remain unchanged. T049
temporarily activates this batch for artistic review through an internal runtime
switch; see [activation and rollback](outline_batch_activation.md). Definitive
substitution remains pending OWE coordination and artistic approval.

## Signature and scope

The artist-provided Maya signature is U=0, V=1. The actual historical PAK V4
and standalone Lua signature is **U=0, V=0**, consistent with an export-time V
inversion. The runtime forwards the stored UVs; it does not convert this
signature during loading. Both formats represent zero exactly, so the converter
uses exact equality, with no epsilon and no black-quadrant approximation.

A face is removed only when all three corners match (0,0). Position, shade,
normal direction and black color alone never cause removal. Inspection of Red,
Fly models, static objects and Pokemon confirmed separate signature components;
no mixed signature/artistic component or known artistic use of exact (0,0) was
found in this batch. This is not a universal rule for future Maya exports. Use
`--preserve` when a resource has known artistic use of the signature.

The current loose scope is the existing literal asset paths in the three
registries, excluding Lua line comments and absent resources. This tool does
not execute arbitrary registry code, resolve future computed loose paths or
scan asset folders. The PAK is processed completely in index order; its numeric
resource IDs are authoritative. Display names are resolved using the runtime
path hash, current registry basenames and existing idle/walk/spe1 conventions;
unresolved IDs are reported as hashes. No T047/T048 files are needed to run it.

## Use

Python 3.10+ and its standard library are sufficient. From the OWC repository:

```text
python -B tools/remove_outline_uv.py .
python -B tools/remove_outline_uv.py . --destination variants/outline_uv_next
python -B tools/remove_outline_uv.py . --destination variants/outline_uv_review --preserve assets/_01_red_aim.lua
python -B tests/outline_uv_conversion.py
```

Omitting `--destination` analyzes without writing files. Both modes emit JSON
on stdout, including per-resource model, pose, source, before/removed/retained
counts, status and reason. Capture stdout outside production if a report is
needed. PowerShell users should specify UTF-8 when saving the JSON. Destination
must be new; overwriting an existing folder is refused. Links/reparse points
on input and output paths are refused. `--preserve` accepts an exact reported
resource path or unresolved hash and can be repeated; it keeps the whole mesh.
An all-signature mesh is refused rather than emitting an invalid empty mesh.
Input must use the current literal six-attribute Lua table format; expressions,
extra fields and invalid indices are rejected.

Only unused vertices are dropped, in original vertex order. Surviving triangle
order and winding are unchanged. Lua numeric literals are preserved verbatim;
PAK attributes remain signed 32-bit integers at scale 1,000,000. PAK V4 IDs,
index order and structure are preserved. Changed chunks receive new counts,
metadata check, zlib data and stream protection; offsets are rebuilt. Untouched
chunks retain their protected bytes. Every output is decoded and compared in
memory before destination creation. Source assets are never written.

## Prepared batch

`variants/outline_uv_batch/assets/` contains the separate V4 PAK plus all 37
referenced loose resources, including unchanged copies for untreated cases.
T049 temporarily routes mesh reads to this folder; the registries retain their
logical original paths. Names are preserved inside the variant tree.

| Storage | Resources | Resources changed | Triangles removed |
| --- | ---: | ---: | ---: |
| PAK V4 | 126 | 112 | 52,155 |
| Loose Lua | 37 | 30 | 11,124 |
| Total | 163 | 142 | 63,279 |

147,053 original triangles become 83,774, counting actual resources rather than
deduplicated geometry. The T047 total of 145,889 used geometric deduplication.
Aliases and palette variants remain independently addressable in this batch.

## Status interpretation and Maya review

CLEAN (102 resources) requires removal of the historical signature AND no
remaining exact-position connected component with negative signed volume, nor
coincident reverse-wound triangles. This is a conservative batch diagnostic
supported by the historical authoring convention, not a visual certification.
Open surfaces and winding can make those geometric flags ambiguous; they never
trigger additional deletion. MANUAL (61 resources) means either no signature
was treated, or those residual flags need artistic interpretation. PARTIAL and
NO_OUTLINE are both zero: the converter does not claim a proven residual shell
or proven absence merely from its UVs/volume. No universal geometric cleaner is
implemented. CLEAN variants still require human approval before activation.

The exact manual list follows. For untreated resources, inspect their remaining
outline UVs in Maya. For converted resources, first decide whether the flagged
surface is real artwork; do not delete it just because it is flagged.

### Untreated: 21 resources

| Model | Poses |
| --- | --- |
| Middle Aged Woman | idle |
| Fisher | idle, walk |
| Giovanni | idle |
| Granny | idle |
| Girl | idle, walk |
| Poke Ball | idle |
| Scientist | idle, walk |
| Pokedex | idle |
| Mom | idle |
| Oak | idle, walk |
| Ball Great / Master / Poke / Ultra | single, each |
| Rattata (#019) | idle, lay |
| Nidoranm (#032) | lay |

### Converted but requiring review: 40 resources

| Model | Poses |
| --- | --- |
| Agatha | idle, walk |
| Bird | idle, walk |
| Bird (Fly mount) | fly_down, fly_up |
| Brunette Girl | idle, walk |
| Bruno | walk |
| Captain | idle |
| Charizard (#006) | idle, fly_down, fly_up |
| Daisy | idle |
| Fearow (#022) | flya, flyb |
| Gameboy Kid | idle |
| Gentleman | idle, walk |
| Guard | idle |
| Hiker | idle |
| James Y | idle, walk |
| Lance | idle |
| Little Girl | idle, walk |
| Monster | idle |
| Nidoranf (#029) | idle, walk |
| Nidoranm (#032) | idle, walk |
| Officer Jenny Y | idle, walk |
| Pikachu Y | idle, walk |
| Rattata (#019) | walk |
| Red | walk, aim |
| Sandshrew Y | idle |
| Waiter | idle |

Unreferenced old Bird flya/flyb, `_0e_hiker_walk.lua` and both `_22_swimmer_*`
Lua files are excluded. The latter are distinct from the current PAK Swimmer
resources, which are included.

## Validation performed

Seven targeted CPU tests cover exact signature selection, other black artwork,
near-zero and (0,1) UV preservation, explicit artistic preservation, compaction,
mirror winding, invalid input and PAK metadata/precision/offset reconstruction.
The batch also passed the unchanged current runtime's local PAK decoder, Lua
loader and mirror functions in LuaJIT: 126 PAK + 37 Lua resources. Python zlib
provided the decompression seam for this headless check, following the existing
test approach; no game, GPU or renderer was launched.

All retained six-attribute corner tuples and their mirrored equivalents were
compared exactly before/after conversion. Analysis and conversion reports agree;
an existing destination is refused. Original-file SHA-256 checks pass. No
characters v1, shading, shadow, gameplay, OWE or exporter change was made during
T048. T049 adds only the temporary routing documented separately.
