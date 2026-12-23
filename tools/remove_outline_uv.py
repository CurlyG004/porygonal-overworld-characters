"""Remove exact historical (0,0) outline triangles; Python standard library only.

Analyze: python tools/remove_outline_uv.py .
Convert: python tools/remove_outline_uv.py . --destination variants/outline_uv
The JSON report goes to stdout in either mode. Existing destinations are refused.
"""
import argparse
import collections
from dataclasses import dataclass
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import zlib

MASK = 0xFFFFFFFF
NUMBER = r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?"
TOKEN = re.compile(r"\s+|--[^\r\n]*|" + NUMBER + r"|[A-Za-z_][A-Za-z_0-9]*|[{},=]")


def safe_path(path):
    """Reject links/reparse points before traversing or reading a named path."""
    path = Path(path).absolute()
    for part in [*reversed(path.parents), path]:
        if part.is_symlink() or (part.exists() and getattr(part.stat(), 'st_file_attributes', 0) & 0x400):
            raise ValueError(f"Reparse point/link refused: {part}")
    return path


def asset_hash(path):
    value = 5381
    for byte in path.lower().replace('\\', '/').encode():
        value = (value * 33 + byte) & MASK
    return value


def protect(data, name_hash, raw_size):
    state = (0x51A7C3D9 ^ name_hash ^ ((raw_size << 7) & MASK) ^ (raw_size >> 3)) or 0x6D2B79F5
    result = bytearray()
    for byte in data:
        state ^= (state << 13) & MASK
        state ^= state >> 17
        state ^= (state << 5) & MASK
        result.append(byte ^ (state & 255))
    return bytes(result)


@dataclass
class Mesh:
    vertices: list
    indices: list  # one-based, same contract as Lua/runtime
    tokens: list | None = None
    header: str = ''
    scale: int = 1


def validate(mesh):
    if not mesh.vertices or not mesh.indices or len(mesh.indices) % 3:
        raise ValueError('Empty or nontriangular mesh')
    if any(len(v) != 6 or not all(math.isfinite(x) for x in v) for v in mesh.vertices):
        raise ValueError('Invalid vertex attributes')
    if any(i != int(i) or not 1 <= i <= len(mesh.vertices) for i in mesh.indices):
        raise ValueError('Invalid vertex index')


def read_lua(data):
    text = data.decode('utf-8-sig')
    tokens = []
    cursor = 0
    for match in TOKEN.finditer(text):
        if match.start() != cursor:
            raise ValueError('Unsupported Lua syntax; literal mesh tables required')
        cursor = match.end()
        token = match.group()
        if not token.isspace() and not token.startswith('--'):
            tokens.append(token)
    if cursor != len(text):
        raise ValueError('Unsupported trailing Lua syntax')
    it = iter(tokens)
    def expect(value):
        if next(it, None) != value:
            raise ValueError(f'Expected Lua token {value}')
    expect('return'); expect('{'); expect('vertices'); expect('='); expect('{')
    vertices, literals = [], []
    token = next(it)
    while token != '}':
        if token != '{':
            raise ValueError('Expected vertex row')
        row = []
        for j in range(6):
            value = next(it)
            if not re.fullmatch(NUMBER, value):
                raise ValueError('Expected numeric vertex literal')
            row.append(value)
            if j < 5:
                expect(',')
        token = next(it)
        if token == ',': token = next(it)
        if token != '}': raise ValueError('Expected vertex end')
        vertices.append(tuple(map(float, row))); literals.append(tuple(row))
        token = next(it)
        if token == ',': token = next(it)
    expect(','); expect('indices'); expect('='); expect('{')
    indices = []
    token = next(it)
    while token != '}':
        if not re.fullmatch(r'\d+', token): raise ValueError('Expected integer index')
        indices.append(int(token))
        token = next(it)
        if token == ',': token = next(it)
    token = next(it)
    if token == ',': token = next(it)
    if token != '}' or next(it, None) is not None: raise ValueError('Unexpected Lua fields')
    mesh = Mesh(vertices, indices, literals, text[:text.index('return')])
    validate(mesh)
    return mesh


def write_lua(mesh):
    header = re.sub(r'-- GPU vertices:.*',
                    f'-- GPU vertices: {len(mesh.vertices)} | Triangles: {len(mesh.indices)//3}', mesh.header)
    rows = ['        { ' + ', '.join(row) + ' },' for row in mesh.tokens]
    indices = ['        ' + ', '.join(map(str, mesh.indices[i:i+18])) + ','
               for i in range(0, len(mesh.indices), 18)]
    return (header + 'return {\n    vertices = {\n' + '\n'.join(rows)
            + '\n    },\n    indices = {\n' + '\n'.join(indices) + '\n    },\n}\n').encode()


def read_pak(data):
    if data[:8] != b'PGCHAR04' or len(data) < 16: raise ValueError('Not a V4 PAK')
    version, count = struct.unpack_from('<II', data, 8)
    if version != 4 or len(data) < 16 + 20*count: raise ValueError('Invalid PAK index')
    entries, seen, end = [], set(), 16 + 20*count
    for j in range(count):
        h, offset, size, raw_size, check = struct.unpack_from('<5I', data, 16+20*j)
        if h in seen or offset < end or offset+size > len(data): raise ValueError('Invalid PAK chunk')
        seen.add(h); end = offset+size
        packed = data[offset:end]
        raw = zlib.decompress(protect(packed, h, raw_size))
        if len(raw) != raw_size or len(raw) < 8: raise ValueError('PAK raw size mismatch')
        nv, ni = struct.unpack_from('<2I', raw)
        if len(raw) != 8 + nv*24 + ni*2 or check != (nv*65537+ni*257+h) & MASK:
            raise ValueError('PAK mesh metadata mismatch')
        mesh = Mesh([struct.unpack_from('<6i', raw, 8+i*24) for i in range(nv)],
                    list(struct.unpack_from(f'<{ni}H', raw, 8+nv*24)), scale=1000000)
        validate(mesh)
        entries.append((h, mesh, packed, raw_size, check))
    return entries


def mesh_binary(mesh):
    return (struct.pack('<2I', len(mesh.vertices), len(mesh.indices))
            + b''.join(struct.pack('<6i', *v) for v in mesh.vertices)
            + struct.pack(f'<{len(mesh.indices)}H', *mesh.indices))


def write_pak(entries):
    offset = 16 + 20*len(entries)
    index, chunks = [], []
    for h, mesh, packed, raw_size, check in entries:
        if packed is None:
            raw = mesh_binary(mesh); raw_size = len(raw)
            check = (len(mesh.vertices)*65537+len(mesh.indices)*257+h) & MASK
            packed = protect(zlib.compress(raw), h, raw_size)
        index.append(struct.pack('<5I', h, offset, len(packed), raw_size, check))
        chunks.append(packed); offset += len(packed)
    return b'PGCHAR04' + struct.pack('<2I', 4, len(entries)) + b''.join(index+chunks)


def triangles(mesh):
    return [mesh.indices[i:i+3] for i in range(0, len(mesh.indices), 3)]


def corners(mesh, mirror=False):
    for tri in triangles(mesh):
        if mirror: tri = [tri[0], tri[2], tri[1]]
        yield tuple(((-mesh.vertices[i-1][0], *mesh.vertices[i-1][1:])
                     if mirror else tuple(mesh.vertices[i-1])) for i in tri)


def clean(mesh, preserve=False):
    tri = triangles(mesh)
    removed = [i for i, face in enumerate(tri)
               if all(mesh.vertices[k-1][3] == 0 and mesh.vertices[k-1][4] == 0 for k in face)]
    if preserve: removed = []
    if not removed: return mesh, []
    remove_set = set(removed)
    kept = [face for i, face in enumerate(tri) if i not in remove_set]
    used = sorted({i for face in kept for i in face})
    mapping = {old: i+1 for i, old in enumerate(used)}
    result = Mesh([mesh.vertices[i-1] for i in used],
                  [mapping[i] for face in kept for i in face],
                  [mesh.tokens[i-1] for i in used] if mesh.tokens else None, mesh.header, mesh.scale)
    validate(result)  # all-signature meshes require human review, never emit an empty PAK mesh
    for mirror in (False, True):
        expected = [c for i, c in enumerate(corners(mesh, mirror)) if i not in remove_set]
        if expected != list(corners(result, mirror)): raise ValueError('Retained corner mismatch')
    return result, removed


def residual(mesh):
    """Conservative review flags, not a second removal algorithm.

    Exact position welding ignores UV seams. Negative signed component volume
    can also be artwork/open surfaces, so it only requests manual review.
    Coincident reversed triangles similarly require human interpretation.
    """
    faces = list(corners(mesh)); parent = list(range(len(faces)))
    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]; i = parent[i]
        return i
    edges = {}; oriented = set(); doubled = False
    def cycle(p): return min(p, p[1:]+p[:1], p[2:]+p[:2])
    for i, face in enumerate(faces):
        p = tuple(v[:3] for v in face)
        if cycle(tuple(reversed(p))) in oriented: doubled = True
        oriented.add(cycle(p))
        for x,y in zip(p,p[1:]+p[:1]):
            key = tuple(sorted((x,y)))
            if key in edges: parent[find(i)] = find(edges[key])
            else: edges[key] = i
    volumes = collections.defaultdict(float)
    for i, face in enumerate(faces):
        p,q,r = [tuple(x/mesh.scale for x in v[:3]) for v in face]
        volumes[find(i)] += (p[0]*(q[1]*r[2]-q[2]*r[1]) + p[1]*(q[2]*r[0]-q[0]*r[2])
                             + p[2]*(q[0]*r[1]-q[1]*r[0]))/6
    return sum(v < -1e-6 for v in volumes.values()), doubled


def resources(root):
    regs = '\n'.join(safe_path(root/p).read_text(encoding='utf-8') for p in
                     ('character_registry.lua','ecosystem_registry.lua','tcg_registry.lua'))
    regs = re.sub(r'--[^\r\n]*', '', regs)
    # Current loose allowlists use literal paths; comments may mention absent
    # historical resources, which are excluded. Never scan an asset tree.
    paths = sorted(set(re.findall(r'["\'](assets/[^"\'\r\n]+\.lua)["\']', regs)))
    if any('..' in Path(p).parts or '\\' in p for p in paths):
        raise ValueError('Unsafe registry resource path')
    paths = [p for p in paths if safe_path(root/p).is_file()]
    words = set(re.findall(r'["\']([A-Za-z_]+)["\']', regs))
    bases = words | {base+'_'+suffix for base in words for suffix in ('bike','mount','fishing')}
    names = {asset_hash(f'assets/{base}_{pose}.lua'): f'assets/{base}_{pose}.lua'
             for base in bases for pose in ('idle','walk','spe1')}
    return paths, names


def identity(name):
    stem = Path(name).stem
    model, pose = stem, 'single'
    for suffix in ('fly_down','fly_up','idle','walk','flya','flyb','spe1','lay','aim','throw','down','up'):
        if stem.endswith('_'+suffix):
            model, pose = stem[:-len(suffix)-1], suffix
            break
    species = re.fullmatch(r'pkmn_(\d+)_(.*)', model)
    if species: model = f'{species[2].title()} (#{species[1]})'
    elif model == '_09_bird': model = 'Bird (Fly mount)'
    elif model == '_01_red_mount': model = 'Red (Fly rider)'
    else: model = model.replace('_', ' ').strip().title()
    return model, pose


def run(root, destination=None, preserve=()):
    root = safe_path(root)
    destination = safe_path(destination) if destination else None
    if destination and (destination.exists() or destination == root or destination in root.parents):
        raise ValueError('Destination must be new and distinct from originals')
    paths, names = resources(root)
    pak_path = 'assets/porygonal_characters.pak'
    pak_bytes = safe_path(root/pak_path).read_bytes()
    entries = read_pak(pak_bytes)
    known = set(paths) | {names.get(h, f'hash_{h:08x}') for h,*_ in entries}
    if set(preserve)-known: raise ValueError('Unknown --preserve resource')
    outputs, rows, rebuilt = {}, [], []
    def convert(name, mesh, kind):
        result, removed = clean(mesh, name in preserve)
        negative, doubled = residual(result)
        # CLEAN is a batch triage judgment supported by the artist-provided
        # signature AND absence of residual inversion/coincident-face flags.
        # Zero removal never establishes NO_OUTLINE from UV absence alone.
        status = 'CLEAN' if removed and not negative and not doubled else 'MANUAL'
        reason = ('Signature removed; no residual component inversion/coincident reverse-face flag'
                  if status == 'CLEAN' else 'Residual negative-volume or coincident reverse-face surfaces need artistic review'
                  if removed else 'No exact signature removed; outline absence is not established')
        if name in preserve: reason = 'Explicitly preserved for artistic review'
        model, pose = identity(name)
        rows.append(dict(model=model,pose=pose,resource=name,kind=kind,
                         initial_triangles=len(mesh.indices)//3,removed_triangles=len(removed),
                         retained_triangles=len(result.indices)//3,status=status,reason=reason,
                         initial_vertices=len(mesh.vertices),retained_vertices=len(result.vertices),
                         residual_negative_components=negative,coincident_reverse_faces=doubled))
        return result, bool(removed)
    for h, mesh, packed, raw_size, check in entries:
        name = names.get(h, f'hash_{h:08x}')
        result, changed = convert(name, mesh, 'PAK')
        rebuilt.append((h,result,None if changed else packed,raw_size,check))
    outputs[pak_path] = write_pak(rebuilt)
    decoded = read_pak(outputs[pak_path])
    for before, after in zip(rebuilt, decoded):
        if before[0] != after[0] or before[1].vertices != after[1].vertices or before[1].indices != after[1].indices:
            raise ValueError('PAK round-trip mismatch')
    for path in paths:
        original = safe_path(root/path).read_bytes()
        result, changed = convert(path, read_lua(original), 'Lua')
        outputs[path] = write_lua(result) if changed else original
        loaded = read_lua(outputs[path])
        if loaded.vertices != result.vertices or loaded.indices != result.indices:
            raise ValueError('Lua round-trip mismatch')
    if destination:
        destination.mkdir(parents=True)
        for path, data in outputs.items():
            target = destination/path
            target.parent.mkdir(parents=True,exist_ok=True)
            with target.open('xb') as f: f.write(data)
    return dict(signature=[0,0],resource_count=len(rows),
                status_counts={s:sum(r['status']==s for r in rows) for s in ('CLEAN','PARTIAL','MANUAL','NO_OUTLINE')},
                removed_triangles=sum(r['removed_triangles'] for r in rows),
                source_pak_sha256=hashlib.sha256(pak_bytes).hexdigest(),
                output_sha256={p:hashlib.sha256(b).hexdigest() for p,b in outputs.items()},resources=rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source',type=Path,help='OWC repository root')
    parser.add_argument('--destination',type=Path,help='New output directory; omission is analysis only')
    parser.add_argument('--preserve',action='append',default=[],help='Exact resource path/hash to preserve; repeatable')
    args = parser.parse_args()
    try:
        print(json.dumps(run(args.source,args.destination,args.preserve),indent=2))
    except (ValueError,OSError,StopIteration,struct.error,zlib.error) as error:
        parser.exit(1,f'Outline conversion refused: {error}\n')


if __name__ == '__main__': main()
