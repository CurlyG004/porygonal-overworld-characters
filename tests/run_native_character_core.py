"""Headless CPU contract replay: real PAK/PNG, native Lua, simulated ImageData.

Run from OWC: python tests/run_native_character_core.py
Requires Python Pillow and LuaJIT. No ROM, save, GPU, game or private data.
"""
import pathlib
import argparse
import shutil
import struct
import subprocess
import tempfile
import zlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[1]


def lua_bytes(value):
    return '"' + ''.join(f'\\{b:03d}' for b in value) + '"'


def asset_hash(path):
    value = 5381
    for byte in path.lower().encode():
        value = (value * 33 + byte) & 0xFFFFFFFF
    return value


def fixtures():
    # Enumerate the real versioned registry; no second character allowlist.
    listing = subprocess.check_output([shutil.which('luajit') or 'luajit', '-e', '''
local version = dofile("game_version_profile.lua")
local tuning = dofile("character_tuning.lua")
for _, group in ipairs({"redBlue", "yellow"}) do
    version.configure(group)
    local registry = assert(loadfile("character_registry.lua"))(tuning, version)
    for id, def in pairs(registry.characters) do
        for _, frame in ipairs({0, 3}) do
            local r = registry.lookup(id, frame, false, "down", {isPlayer=false})
            print(r.asset.mesh)
        end
    end
    -- Include the existing special Player paths and independent Fly parts.
    for _, frame in ipairs({0, 3}) do
        for _, spec in ipairs({
            {"SPRITE_SEEL", {isPlayer=true}},
            {"SPRITE_RED", {isPlayer=true, spriteImage="player_bike.png"}},
            {"SPRITE_RED", {isPlayer=true, fishing=true}}
        }) do
            local r = assert(registry.lookup(spec[1], frame, false, "down", spec[2]))
            for _, part in ipairs(r.parts or {r}) do print(part.asset.mesh) end
        end
        local fly = assert(registry.lookupFly(frame == 0 and "idle" or "walk"))
        assert(fly.parts[1].asset.mesh == "assets/_09_bird_fly_" .. (frame == 0 and "up" or "down") .. ".lua")
        assert(fly.parts[2].asset.mesh == "assets/_01_red_mount_" .. (frame == 0 and "up" or "down") .. ".lua")
        for _, part in ipairs(fly.parts) do
            if part.asset.meshSource == nil then print(part.asset.mesh) end
        end
    end
end
'''], cwd=ROOT, text=True)
    # Production still
    # reads/validates its own PAK index, stream, checksum and vertex records.
    pak = (ROOT / 'assets/porygonal_characters.pak').read_bytes()
    assert pak[:8] == b'PGCHAR04'
    version, count = struct.unpack_from('<II', pak, 8)
    assert version == 4
    entries = {entry[0]: entry[1:] for entry in
               struct.iter_unpack('<IIIII', pak[16:16 + count * 20])}
    chunks = []
    available, absent = [], []
    for path in sorted(set(listing.splitlines())):
        name = asset_hash(path)
        if name not in entries:
            absent.append(path)
            continue
        available.append(f'[{lua_bytes(path.encode())}]=true')
        offset, size, raw_size, _ = entries[name]
        state = (0x51A7C3D9 ^ name ^ ((raw_size << 7) & 0xFFFFFFFF)
                 ^ (raw_size >> 3)) or 0x6D2B79F5
        compressed = bytearray()
        for byte in pak[offset:offset + size]:
            state ^= (state << 13) & 0xFFFFFFFF
            state ^= state >> 17
            state ^= (state << 5) & 0xFFFFFFFF
            compressed.append(byte ^ (state & 255))
        raw = zlib.decompress(compressed)
        assert len(raw) == raw_size
        chunks.append(f'[{lua_bytes(compressed)}]={lua_bytes(raw)}')
    with Image.open(ROOT / 'assets/grayscale_palette.png') as image:
        image = image.convert('RGBA')
        width, height = image.size
        pixels = ','.join('{' + ','.join(str(c / 255) for c in pixel) + '}'
                          for pixel in (image.get_flattened_data() if hasattr(image, 'get_flattened_data')
                                        else image.getdata()))
    print(f'Registry PAK coverage: {len(available)} meshes; absent: {", ".join(absent)}', flush=True)
    return ('return {available={' + ','.join(available) + '},chunks={' + ','.join(chunks) + '},width=' + str(width)
            + ',height=' + str(height) + ',pixels={' + pixels + '}}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--representations', action='store_true', help='Run only independent representations and adjacent native interfaces')
    parser.add_argument('--mount-poses', action='store_true', help='Run only FLY A/B pairing and SURF references')
    parser.add_argument('--capture', action='store_true', help='Run only native capture representations and adjacent player interfaces')
    parser.add_argument('--swimmers', action='store_true', help='Run only native Swimmer Lua poses, palettes and fallback references')
    parser.add_argument('--locomotion', action='store_true', help='Run only WALK/BICYCLE/SURF spatial presentation and local gait contracts')
    parser.add_argument('--temp-root', type=pathlib.Path, default=ROOT / 'tests')
    args = parser.parse_args()
    args.temp_root.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.native-core-', dir=args.temp_root) as temp:
        fixture = pathlib.Path(temp) / 'fixture.lua'
        fixture.write_text(fixtures(), encoding='ascii')
        subprocess.run([shutil.which('luajit') or 'luajit',
                        'tests/native_character_core.lua', str(fixture),
                       'locomotion' if args.locomotion else 'swimmers' if args.swimmers else 'capture' if args.capture else 'mount-poses' if args.mount_poses else 'representations' if args.representations else 'full'],
                       cwd=ROOT, check=True)
