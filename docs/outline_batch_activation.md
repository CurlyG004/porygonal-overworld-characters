# Temporary outline batch activation

OWC-T049 v1.0 — Outline Migration, following T047/T048.

The next human validation uses `variants/outline_uv_batch/assets/` by default.
No mesh has been changed or copied over its original. The batch contains a V4
PAK with 126 resource IDs and 37 loose Lua meshes; 142 resources were cleaned
in T048 and 21 were copied unchanged. Its manual-review list remains in
[outline_uv_removal.md](outline_uv_removal.md).

## Routing and rollback

`character_runtime.lua` contains one temporary internal switch:

```lua
local USE_OUTLINE_UV_BATCH = true
```

Set it to **false**, then reload the mod (F5) or restart the game to restore all
original mesh reads. No asset move, regeneration, registry edit or save change
is needed. Reload creates a fresh runtime and fresh caches; changing the file
does not mutate an already running runtime.

The runtime checks mod-local variant availability through `mod:info`, then uses
the existing `mod:read` and injected sandboxed module loader. The Lua allowlist
checks the logical original path before variant selection. No direct filesystem
access or new sandbox permission is introduced. Textures, palettes, registries,
public characters API v1 and renderer inputs keep their existing paths/contracts.

The batch PAK is selected when present; an absent batch PAK uses the original.
A resource ID absent from the batch falls back to the original PAK through the
same decoder. The batch state is restored afterward; there is no second
persistent package cache. A loose mesh absent from the batch uses its original
path. Existing registry permission checks still apply: adding an unregistered
Lua file does not register it automatically. At the T049 audit, 126 PAK IDs and
37 referenced loose paths were covered. Mounted Capture exports, now named
`_01_red_mount_aim.lua` and `_01_red_mount_throw.lua`, remain untouched and outside
that batch. They are registered separately; absent batch paths use original files.

This temporary routing should be removed during definitive asset integration.
It does not provide a permanent alternative-library manager or user option.

## OWE settings for human validation

In the native options menu, open **POST PROCESS**:

- Set **OUTLINE CHARACTERS** to **1 PIXEL**, **2 PIXELS** or **3 PIXELS**;
  **NONE** disables the character outline.
- Choose **OUTLINE STYLE**: **SMOOTH** or **PIXELATED**.
- **OUTLINE ENVIRONMENT** independently selects NONE / 1 PIXEL / 2 PIXELS / 3 PIXELS
  for terrain and environment contours.

The current preferences are `post_process_outline_characters_thickness`,
`post_process_outline_style` and `post_process_outline_environment_thickness`.
Each thickness defaults to 1; the default style is PIXELATED. Saved preferences
can override those defaults. No save or preference was read or changed here.
Use the OWE character rendering path for this comparison. With character outlines NONE,
cleaned characters have no baked shell to replace the missing post-process
outline. Untreated/partial artistic exceptions can still show their original
shell, so inspect the T048 manual list. OWE/shadows/shading were not changed.

## Targeted verification

```text
python -B tests/run_outline_batch_activation.py --diagnostics <output-directory>
```

Requires LuaJIT and Python 3.10+; Python's standard library suffices. During
T049, use the workspace `.porygonal-temp/OWC-T049/` as the output directory.
The check uses current source and assets, including the actual main module
loader and current runtime package/Lua/mirror functions. Python zlib supplies
the headless decompression seam. It checks active default configuration,
cleaned Red PAK, cleaned Charizard Lua, an approved test lookup of the excluded
Hiker Lua, allowlist rejection before routing, mirror winding/attributes,
rollback, missing PAK-entry fallback and batch-state restoration, absent-batch
fallback, and Lua syntax. It does not launch the game, GPU, a global suite or
the full T048 conversion validation. It does not certify native sandbox internals
or appearance in game; the existing sandbox loader boundary is preserved.

Artist validation in game remains open. Do not integrate the variants into
`assets/` or publish this batch as part of this ticket.
