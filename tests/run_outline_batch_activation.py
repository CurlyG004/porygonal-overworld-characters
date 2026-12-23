"""Targeted CPU routing checks. Requires Python 3.10+ and LuaJIT; no game/GPU.

python -B tests/run_outline_batch_activation.py --diagnostics <output-directory>
Uses current assets and loader source; no T047/T048 fixtures are required.
"""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import remove_outline_uv as codec


def literal(data):
    return '"' + ''.join(f'\\{b:03d}' for b in data) + '"'


def run(output):
    output = codec.safe_path(output)
    output.mkdir(parents=True, exist_ok=True)
    original = codec.read_pak((ROOT / 'assets/porygonal_characters.pak').read_bytes())
    variant = codec.read_pak((ROOT / 'variants/outline_uv_batch/assets/porygonal_characters.pak').read_bytes())
    red = codec.asset_hash('assets/red_idle.lua')
    walk = codec.asset_hash('assets/red_walk.lua')
    incomplete = codec.write_pak([e for e in variant if e[0] != walk])
    chunks = {}
    for h, mesh, packed, size, check in original + variant:
        chunks[codec.protect(packed, h, size)] = codec.mesh_binary(mesh)
    expected = {h:len(mesh.indices) for h,mesh,*_ in original}
    cleaned = {h:len(mesh.indices) for h,mesh,*_ in variant}
    runtime = (ROOT / 'character_runtime.lua').read_text(encoding='utf-8')
    main = (ROOT / 'main.lua').read_text(encoding='utf-8')
    module_loader = main[main.index('local function loadLocalModule('):main.index('-- Configure Porygonal version identity')]
    routing = runtime[runtime.index('    local function meshAssetPath('):runtime.index('    -- Gen1Recomp modules')]
    package = runtime[runtime.index('    local PACKAGE_PATH ='):runtime.index('    -- Renderer-agnostic asset cache')]
    lua_loader = runtime[runtime.index('    local function denseArray('):runtime.index('    local function ecosystemReplacementFor(')]
    mirror = runtime[runtime.index('    local function buildMirroredMeshData('):runtime.index('    local function loadAsset(')]
    configuration = runtime[runtime.index('local USE_OUTLINE_UV_BATCH ='):runtime.index('\n',runtime.index('local USE_OUTLINE_UV_BATCH ='))]
    assert configuration.endswith('true'), 'Batch must be enabled by default for T049'
    code = '''local root=assert(arg[1]).."/"
local function read(path)
 local f=io.open(root..path,"rb"); if not f then return nil,"absent" end
 local b=f:read("*a"); f:close(); return b
end
local decompressed={'''+','.join('['+literal(k)+']='+literal(v) for k,v in chunks.items())+'''}
local incomplete='''+literal(incomplete)+'''
local love={data={decompress=function(kind,format,b)
 assert(kind=="string" and format=="zlib"); return assert(decompressed[b])
end}}
local variantPrefix="variants/outline_uv_batch/"
local function instance(enabled,missingEntry,missingBatch)
 local reads,infos={},{}
 local mod={path=root,log={error=function(_,message) error(message) end,info=function() end}}
 function mod:read(path)
  reads[path]=(reads[path] or 0)+1
  if missingEntry and path==variantPrefix.."assets/porygonal_characters.pak" then return incomplete end
  return read(path)
 end
 function mod:info(path)
  infos[path]=(infos[path] or 0)+1
  if missingBatch then return nil end
  return read(path) and {type="file"} or nil
 end
 '''+module_loader+'''
 local USE_OUTLINE_UV_BATCH=enabled
 '''+routing+package+lua_loader+mirror+'''
 return {pak=loadProtectedMesh,lua=loadLuaMesh,mirror=buildMirroredMeshData,reads=reads,infos=infos}
end
local approved={allowsMesh=function(path)
 return path=="assets/pkmn_006_charizard_fly_up.lua" or path=="assets/_0e_hiker_walk.lua"
end}
local active=instance(true)
local body=assert(active.pak("assets/red_idle.lua"))
assert(#body.indices=='''+str(cleaned[red])+''' and active.reads[variantPrefix.."assets/porygonal_characters.pak"]==1)
assert(not active.reads["assets/porygonal_characters.pak"])
local flying=assert(active.lua("assets/pkmn_006_charizard_fly_up.lua",approved))
assert(#flying.indices==2874 and active.reads[variantPrefix.."assets/pkmn_006_charizard_fly_up.lua"]==1)
local extra=assert(active.lua("assets/_0e_hiker_walk.lua",approved))
assert(#extra.indices>0 and active.reads["assets/_0e_hiker_walk.lua"]==1)
assert(not active.lua("assets/unapproved.lua",approved))
assert(not active.infos[variantPrefix.."assets/unapproved.lua"])
assert(not active.reads["assets/unapproved.lua"])
local mv,mi=active.mirror(flying.vertices,flying.indices)
for i,v in ipairs(flying.vertices) do
 assert(mv[i][1]==-v[1]); for j=2,6 do assert(mv[i][j]==v[j]) end
end
for i=1,#mi,3 do assert(mi[i]==flying.indices[i] and mi[i+1]==flying.indices[i+2] and mi[i+2]==flying.indices[i+1]) end
local reverted=instance(false)
assert(#assert(reverted.pak("assets/red_idle.lua")).indices=='''+str(expected[red])+''')
assert(#assert(reverted.lua("assets/pkmn_006_charizard_fly_up.lua",approved)).indices==4752)
assert(next(reverted.infos)==nil and not reverted.reads[variantPrefix.."assets/porygonal_characters.pak"])
local fallback=instance(true,true)
assert(#assert(fallback.pak("assets/red_walk.lua")).indices=='''+str(expected[walk])+''')
assert(#assert(fallback.pak("assets/red_idle.lua")).indices=='''+str(cleaned[red])+''')
assert(fallback.reads[variantPrefix.."assets/porygonal_characters.pak"]==1)
assert(fallback.reads["assets/porygonal_characters.pak"]==1)
local absent=instance(true,false,true)
assert(#assert(absent.pak("assets/red_idle.lua")).indices=='''+str(expected[red])+''')
assert(#assert(absent.lua("assets/pkmn_006_charizard_fly_up.lua",approved)).indices==4752)
assert(loadfile(root.."character_runtime.lua"))
print("PASS: default activation, PAK, Lua, out-of-batch Lua, allowlist, mirror, rollback, missing PAK entry/state restoration, missing batch, syntax")
'''
    script = output / 'activation_check.lua'
    script.write_text(code, encoding='ascii')
    result = subprocess.check_output([shutil.which('luajit') or 'luajit',str(script),str(ROOT)],text=True)
    (output / 'activation-result.txt').write_text(result)
    print(result.strip())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--diagnostics',type=Path,required=True)
    run(parser.parse_args().diagnostics)
