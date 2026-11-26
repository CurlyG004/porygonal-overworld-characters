"""Headless CPU contract replay: real PAK/PNG, native Lua, simulated ImageData.

Run from OWC: python tests/run_native_character_core.py
Requires Python Pillow and LuaJIT. No ROM, save, GPU, game or private data.
"""
import pathlib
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
    # Only the two authorized on-foot meshes are decoded. Production still
    # reads/validates its own PAK index, stream, checksum and vertex records.
    pak = (ROOT / 'assets/porygonal_characters.pak').read_bytes()
    assert pak[:8] == b'PGCHAR04'
    version, count = struct.unpack_from('<II', pak, 8)
    assert version == 4
    entries = {entry[0]: entry[1:] for entry in
               struct.iter_unpack('<IIIII', pak[16:16 + count * 20])}
    chunks = []
    for pose in ('idle', 'walk'):
        name = asset_hash(f'assets/red_{pose}.lua')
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
    return ('return {chunks={' + ','.join(chunks) + '},width=' + str(width)
            + ',height=' + str(height) + ',pixels={' + pixels + '}}')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='.native-core-', dir=ROOT / 'tests') as temp:
        fixture = pathlib.Path(temp) / 'fixture.lua'
        fixture.write_text(fixtures(), encoding='ascii')
        subprocess.run([shutil.which('luajit') or 'luajit',
                        'tests/native_character_core.lua', str(fixture)],
                       cwd=ROOT, check=True)
