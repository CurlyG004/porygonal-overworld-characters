-- Invoked by run_native_character_core.py; no game or GPU is initialized.
package.path = "../gen1recomp-lab/?.lua;../gen1recomp-lab/?/init.lua;" .. package.path
local fixture = dofile(assert(arg[1]))
local checks, made, freed, poseCalls = 0, 0, 0, 0
local failImages=false
local function check(value, label) assert(value, label); checks = checks + 1 end
local function near(a,b) return math.abs(a-b) < 1e-10 end
local function read(path)
    local f=assert(io.open(path,"rb")); local s=f:read("*a"); f:close(); return s
end
local function imageData(w,h)
    if failImages then error("simulated ImageData allocation failure") end
    local pixels
    if type(w)=="table" then
        check(w.bytes==read("assets/grayscale_palette.png"),"real source PNG read")
        w,h,pixels=fixture.width,fixture.height,fixture.pixels
    end
    made=made+1
    local data={pixels=pixels or {},w=w,h=h}
    function data:getDimensions() assert(not self.freed); return self.w,self.h end
    function data:getPixel(x,y) return unpack(self.pixels[y*self.w+x+1]) end
    function data:setPixel(x,y,...) self.pixels[y*self.w+x+1]={...} end
    function data:release() check(not self.freed,"no double release"); self.freed=true; freed=freed+1 end
    return data
end
love={image={newImageData=imageData},filesystem={newFileData=function(bytes)
    return {bytes=bytes,release=function() end}
end},data={decompress=function(kind,codec,compressed)
    check(kind=="string" and codec=="zlib","production decompression boundary")
    return assert(fixture.chunks[compressed],"real Red protected chunk")
end},timer={getTime=function() error("consumer must supply sampled time") end}}
package.loaded["src.render.Assets"]={register=function() end,installLoader=function() end}
package.loaded["src.render.TileRenderer"]={recolorSample=
    dofile("../gen1recomp-lab/src/render/AtlasBake.lua").recolorSample}
local GameVersion=require("src.core.GameVersion")
local FX=require("src.render.PaletteFX")
local SR=require("src.render.SpriteRenderer")
local ResourceOwner=require("src.mods.ResourceOwner")
local Player=require("src.world.Player")
package.loaded["src.core.Game"]={stack={top=function() return nil end}}
local Tuning=dofile("character_tuning.lua")
local function loadLocal(path,...) return assert(loadfile(path))(...) end
local Runtime=loadLocal("character_runtime.lua")
local function setup(version,historical,manager)
    GameVersion.set(version)
    local owner=ResourceOwner.new("PORYGONAL_OVERWORLD_CHARACTERS")
    local callbacks,reads={},{}
    local mod={id="PORYGONAL_OVERWORLD_CHARACTERS",path=".",exports={},
        log={info=function() end,warn=function() end,error=function() end},
        events={once=function(_,name,fn) callbacks[name]=fn end},
        options={define=function(_,schema) check(schema[1].default==false,"default OFF") end,
                 get=function() return historical end}}
    function mod:read(path)
        reads[path]=(reads[path] or 0)+1
        if path=="renderers/renderer_manager.lua" and manager then return manager end
        return read(path)
    end
    assert(loadfile("main.lua"))(mod)
    local api=mod.exports.characters
    check(api and api.apiVersion==1 and type(api.resolveCharacter)=="function","published facade")
    check(api.loadAsset==nil and api.Registry==nil,"limited public surface")
    callbacks["mods.loaded"]({loader={resourceOwner=function(_,id)
        check(id==mod.id,"native owner scope"); return owner
    end}})
    return api,owner,reads,mod
end

-- Real Player:pose/walkPhase, configured without loading a ROM or GPU sprites.
local actor=setmetatable({id="player",px=32,py=48,facing="down",animClock=0,moving=false,
    sprite={def={id="SPRITE_RED",frames=6,walker=true,
        paletteSource="ROM:SpriteSheetPointerTable[0]"},seed="player"}}, {__index=Player})
local nativePose=Player.pose
function actor:pose() poseCalls=poseCalls+1; return nativePose(self) end
local state={player=actor,map={id="TEST"}}
local context={state=state,time=2,mapColors={{255,239,255},{123,189,82},{49,82,156},{0,0,0}}}
local function resolve(api)
    local n=poseCalls
    local value=api.resolveCharacter(actor,context)
    check(poseCalls==n+1,"exactly one native pose observation")
    return value
end

local api,owner,reads=setup("red",false)
check(not reads["renderers/renderer_manager.lua"],"OFF loads no historical wrappers")
FX.mode="gbc"
local base=resolve(api)
check(base.status=="resolved" and #base.elements==1,"real Red idle")
check(reads["assets/porygonal_characters.pak"]==1,"real V4 decoded once")
local e=base.elements[1]
check(#e.geometry.vertices>3 and #e.geometry.indices>3,"authored mesh, not dummy triangle")
for _,v in ipairs(e.geometry.vertices) do check(#v==6,"CPU UV/shade format") end
for _,i in ipairs(e.geometry.indices) do check(i>=1 and i<=#e.geometry.vertices,"base one indices") end
local again=resolve(api).elements[1]
check(e.geometry.vertices==again.geometry.vertices and e.texture.imageData==again.texture.imageData,
    "large CPU resources shared")
for i=1,16 do check(e.localTransform[i]==again.localTransform[i],"same time deterministic") end
check(base.nativeOrigin.x==32 and base.nativeOrigin.z==48 and base.nativeOrigin.lift==0,
    "native origin before anchor")
check(base.anchorOffset.x==8 and base.anchorOffset.z==8 and base.anchorOffset.y==0,"world anchor")
check(e.localTransform[2]==0 and e.localTransform[4]==0 and e.localTransform[8]==0
    and e.localTransform[12]==0 and e.localTransform[16]==1,"row major affine")
local hash=17
for i=1,#actor.id do hash=(hash*131+actor.id:byte(i))%104729 end
local b=(math.sin((context.time+1+hash/104729)*Tuning.idle_animation.speed*2*math.pi)+1)/2
check(near(e.localTransform[6],1+b*0.03) and near(e.localTransform[1],1-b*0.02),"historical breath")
local geometries={}
for _,facing in ipairs({"down","right","up","left"}) do
    actor.facing=facing
    for _,phase in ipairs({0,1}) do
        actor.animClock=phase==1 and 4 or 0
        actor.moving=true
        for _,flip in ipairs({false,true}) do
            actor.animClock=(flip and 16 or 0)+(phase==1 and 4 or 0)
            local value=resolve(api)
            check(value.status=="resolved","cardinal idle/walk")
            local part=value.elements[1]
            local mirror=(facing=="right") ~= (phase==1 and flip)
            local key=(phase==1 and "walk" or "idle")..tostring(mirror)
            geometries[key]=part.geometry
            check(part.localTransform[6]==1,"no breathing while moving")
            local theta=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2})[facing]
            check(near(part.localTransform[1],math.cos(theta))
                and near(part.localTransform[3],math.sin(theta))
                and near(part.localTransform[9],-math.sin(theta)),"cardinal yaw")
        end
    end
end
for _,pose in ipairs({"idle","walk"}) do
    local a,c=geometries[pose.."false"],geometries[pose.."true"]
    check(a.key~=c.key,"mirror has distinct key")
    for i,v in ipairs(a.vertices) do
        local w=c.vertices[i]
        check(w[1]==-v[1] and w[2]==v[2] and w[3]==v[3]
            and w[4]==v[4] and w[5]==v[5] and w[6]==v[6],"reflection retains UV and shade")
    end
    for i=1,#a.indices,3 do
        check(a.indices[i]==c.indices[i] and a.indices[i+1]==c.indices[i+2]
            and a.indices[i+2]==c.indices[i+1],"mirror winding corrected")
    end
end
actor.moving=false; actor.stepLanded=true
check(resolve(api).elements[1].localTransform[6]==1,"arrival frame suspends breath")
actor.stepLanded=false; actor.animClock=0; actor.facing="down"
check(resolve(api).elements[1].localTransform[6]>1,"rest resumes breath")
actor.hopFrames=16; actor.hopTotal=32
check(resolve(api).nativeOrigin.lift==10,"real native ledge lift once")
actor.hopFrames=nil
local originalPose=actor.pose
actor.pose=function(self) poseCalls=poseCalls+1; return self.sprite,32,51,"down",0,false end
check(resolve(api).nativeOrigin.lift==-3,"signed lift retained")
actor.pose=originalPose

-- Actual native palette implementations and checked-in non-ROM palette packs.
local function pixelsEqual(data,colors)
    for i,pixel in ipairs(fixture.pixels) do
        local shade=pixel[1]>0.83 and 1 or pixel[1]>0.5 and 2 or pixel[1]>0.17 and 3 or 4
        local p=data.pixels[i]
        if pixel[4]>0 then
            check(near(p[1],colors[shade][1]/255) and near(p[2],colors[shade][2]/255)
                and near(p[3],colors[shade][3]/255) and p[4]==pixel[4],"native recolored PNG pixels")
        end
    end
end
local geometryKey=resolve(api).elements[1].geometry.key
for _,version in ipairs({"red","blue","yellow"}) do
    GameVersion.set(version)
    local paletteAPI,paletteOwner=setup(version,false)
    for _,mode in ipairs(FX.MODES) do
        FX.mode=mode
        local colors=FX.usesGbcPack() and FX.spriteObp(actor.sprite.def,"player")
            or FX.usesSpriteObp() and FX.ogObjWorld() or FX.effectiveColors(context.mapColors)
        local value=resolve(paletteAPI)
        check(value.status=="resolved",version.."/"..mode)
        pixelsEqual(value.elements[1].texture.imageData,colors)
    end
    paletteOwner:releaseAll()
end
GameVersion.set("red"); FX.mode="gbc"
context.mapColors[2][1]=context.mapColors[2][1]+1
local changed=resolve(api).elements[1]
check(changed.geometry.key==geometryKey and changed.geometry.vertices==e.geometry.vertices,
    "palette change preserves geometry")
check(changed.texture.key~=e.texture.key,"palette change separates texture keys")
context.mapColors[2][1]=context.mapColors[2][1]-1
check(resolve(api).elements[1].texture.key==e.texture.key,"returning palette reuses texture")
FX.mode="redpp"
actor.sprite.gen1ObjColors={{1,2,3},{4,5,6},{7,8,9},{10,11,12}}
pixelsEqual(resolve(api).elements[1].texture.imageData,actor.sprite.gen1ObjColors)
actor.sprite.gen1ObjColors=nil
FX.customRamp={{13,14,15},{16,17,18},{19,20,21},{22,23,24}}
pixelsEqual(resolve(api).elements[1].texture.imageData,FX.effectiveColors(context.mapColors))
FX.customRamp=nil; FX.mode="gbc"

local function status(want) check(resolve(api).status==want,want) end
context.mapColors=nil; status("resource_unavailable")
context.mapColors={{0,0,0}}; status("resource_unavailable")
context.mapColors={{255,255,255},{170,170,170},{85,85,85},{0,0,0}}
actor.visible=false
local n=poseCalls
local hidden=api.resolveCharacter(actor,context)
check(hidden.status=="hidden" and hidden.elements==nil and poseCalls==n,"hidden before pose/assets")
actor.visible=nil
for _,field in ipairs({"playerHidden","flyAnim","flyArrive"}) do
    state[field]=true; check(api.resolveCharacter(actor,context).status=="hidden","native state visibility")
    state[field]=nil
end
for _,field in ipairs({"onBike","surfing","fishing","spinning","holeSink"}) do
    actor[field]=true; status("unsupported"); actor[field]=nil
end
actor.facing="NE"; status("unsupported"); actor.facing="down"
actor.sprite.def.id="UNKNOWN"; status("missing_model")
actor.sprite.def.id="SPRITE_BLUE"; status("unsupported")
actor.sprite.def.id="SPRITE_RED"
state.player={}; status("unsupported"); state.player=actor
actor.sprite.def.frames=1; status("missing_pose"); actor.sprite.def.frames=6
actor.pose=function() poseCalls=poseCalls+1; error("private details") end
local err=resolve(api)
check(err.status=="error" and err.reason=="resolution_failed","errors contain no private details")
actor.pose=originalPose
check(api.resolveCharacter(nil,context).status=="error","invalid actor")
check(api.resolveCharacter(actor,{state=state,time=0/0}).status=="error","invalid time")
check(api.resolveCharacter(actor,{state=state,time=1,sourceMap=false}).status=="error","invalid map")
actor.pose=function() poseCalls=poseCalls+1; return nil end
status("hidden"); actor.pose=originalPose
context.mapColors[2][1]=169
failImages=true
local unavailable=resolve(api)
check(unavailable.status=="resource_unavailable" and unavailable.reason=="texture",
    "recolor allocation failure is a resource status")
failImages=false
check(resolve(api).status=="resolved","resource retry recovers")
owner:releaseAll(); owner:releaseAll()
n=poseCalls
local old=api.resolveCharacter(actor,context)
check(old.status=="error" and old.reason=="core_retired" and poseCalls==n,"retired facade refuses access")
check(e.texture.imageData.freed,"native owner releases CPU images")
local fresh,freshOwner=setup("red",false)
failImages=true
unavailable=resolve(fresh)
check(unavailable.status=="resource_unavailable" and unavailable.reason=="asset",
    "source ImageData allocation failure is a resource status")
failImages=false
freshOwner:releaseAll()
fresh,freshOwner=setup("red",false)
check(fresh~=api and resolve(fresh).status=="resolved","simulated reconstruction yields new facade")
freshOwner:releaseAll()
local failing,failingOwner=setup("red",true,"return {initialize=function() error('manager fault') end}")
check(resolve(failing).status=="resolved","manager failure leaves core callable")
failingOwner:releaseAll()
local absent,absentOwner=setup("red",true,"return {initialize=function() return false end}")
check(resolve(absent).status=="resolved","no adapter leaves core callable")
absentOwner:releaseAll()
local missingVersion=loadLocal("game_version_profile.lua"); missingVersion.configure("redBlue")
local missingRegistry=loadLocal("character_registry.lua",Tuning,missingVersion)
local tuningCallback
local tuningOwner=ResourceOwner.new("tuning")
local tuningRuntime=Runtime.create({read=function(_,path) return read(path) end,
    id="tuning",log={info=function() end,error=function() end},
    events={once=function(_,_,fn) tuningCallback=fn end}},loadLocal,"redBlue")
local tuningAPI=tuningRuntime.createCharactersAPI(missingRegistry)
tuningCallback({loader={resourceOwner=function() return tuningOwner end}})
local savedIdle=missingRegistry.idle_animation
missingRegistry.idle_animation={enabled=false}
check(resolve(tuningAPI).elements[1].localTransform[6]==1,"global artistic idle disable")
missingRegistry.idle_animation=savedIdle
local savedLookup=missingRegistry.lookup
missingRegistry.lookup=function(...)
    local replacement=savedLookup(...); replacement.idle_animation=false; return replacement
end
check(resolve(tuningAPI).elements[1].localTransform[6]==1,"per-replacement artistic idle disable")
missingRegistry.lookup=function() return nil end
check(resolve(tuningAPI).status=="missing_pose","missing registry pose")
missingRegistry.lookup=savedLookup
tuningOwner:releaseAll()
local missingRuntime=Runtime.create({read=function() return nil end,log={error=function() end},
    events={once=function() end}},loadLocal,"redBlue")
check(missingRuntime.createCharactersAPI(missingRegistry).resolveCharacter(actor,context).status=="resource_unavailable",
    "missing PAK has explicit resource status")
check(made==freed,"all created CPU images retired exactly once")

-- Real Loader + sandbox + inter-mod find/events, using only memory fixtures.
-- Two independent load cycles simulate reconstruction; no real F5/game claim.
local nativeLove=love
love=require("tests.love_stub")
love.image=nativeLove.image
love.data=nativeLove.data
love.filesystem.newFileData=nativeLove.filesystem.newFileData
love.timer=nativeLove.timer
local Sdk=require("tests.modkit.sdk")
local files={}
for _,path in ipairs({"manifest.json","main.lua","character_runtime.lua",
    "character_registry.lua","character_tuning.lua","game_version_profile.lua",
    "ecosystem_registry.lua","tcg_registry.lua","palettes/palette_resolver.lua",
    "palettes/red_blue_palette.lua","palettes/yellow_palette.lua",
    "assets/porygonal_characters.pak","assets/grayscale_palette.png"}) do
    files["mods/characters/"..path]=read(path)
end
files["mods/consumer/manifest.json"]=[[{
    "id":"character_contract_consumer","name":"CPU contract test consumer",
    "version":"1.0.0","api":2,"entry":"main.lua","profile":"content",
    "games":["gen1"],"optional_dependencies":["PORYGONAL_OVERWORLD_CHARACTERS"]
}]]
files["mods/consumer/main.lua"]=[[
    local mod=...
    mod.events:once("mods.loaded",function()
        local handle=mod.find("PORYGONAL_OVERWORLD_CHARACTERS")
        local api=handle and handle.exports.characters
        if api and api.apiVersion==1 and type(api.resolveCharacter)=="function" then
            mod.exports.characters=api
        end
    end)
]]
local firstAPI
for cycle=1,2 do
    local run=Sdk.loadMods({"mods/characters","mods/consumer"},
        {fs=Sdk.memfs(files),dev=true,generation=1})
    check(#run.errors==0,"native loader errors: "..table.concat(run.errors,"; "))
    local acquired=run.loader.exports.character_contract_consumer.characters
    check(acquired==run.loader.exports.PORYGONAL_OVERWORLD_CHARACTERS.characters,
        "native mod.find acquisition at mods.loaded")
    check(resolve(acquired).status=="resolved","sandboxed CPU API resolves real asset")
    check(next(run.loader:resourceOwner("PORYGONAL_OVERWORLD_CHARACTERS").resources)~=nil,
        "native loader registered teardown token")
    if cycle==1 then firstAPI=acquired else check(firstAPI~=acquired,"new API after reconstruction") end
    run.loader:releaseModResources()
    run.loader:releaseModResources()
    check(acquired.resolveCharacter(actor,context).reason=="core_retired","native loader retires facade")
    check(made==freed,"native loader releases every owned ImageData")
    run.release()
end
print("PASS native character core: "..checks.." checks; real Red V4/PNG; native pose/palettes; simulated services/F5")
