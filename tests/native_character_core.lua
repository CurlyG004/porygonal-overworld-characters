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
    return assert(fixture.chunks[compressed],"real registry protected chunk")
end},timer={getTime=function() error("consumer must supply sampled time") end}}
package.loaded["src.render.Assets"]={register=function() end,installLoader=function() end}
package.loaded["src.render.TileRenderer"]={recolorSample=
    dofile("../gen1recomp-lab/src/render/AtlasBake.lua").recolorSample}
local GameVersion=require("src.core.GameVersion")
local FX=require("src.render.PaletteFX")
local SR=require("src.render.SpriteRenderer")
local ResourceOwner=require("src.mods.ResourceOwner")
local Player=require("src.world.Player")
local NPC=require("src.world.NPC")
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
if arg[2]=='locomotion' then
    dofile('tests/locomotion_presentation.lua')(api,actor,state,context,check)
    owner:releaseAll()
    print('PASS native locomotion presentation: '..checks..' checks; no game')
    return
end
if arg[2]=='swimmers' then
    owner:releaseAll()
    local Version=dofile('game_version_profile.lua')
    local nativeSprite=require('data.generated.sprites').SPRITE_SWIMMER
    check(nativeSprite.image=='assets/generated/sprites/swimmer.png','native PNG fallback reference preserved')
    for _,version in ipairs({'red','blue','yellow'}) do
        local api,owner,reads=setup(version,false)
        Version.configure(version=='yellow' and 'yellow' or 'redBlue')
        local registry=assert(loadfile('character_registry.lua'))(Tuning,Version)
        local swimmer=setmetatable({id='swimmer',mapId='ROUTE_21',px=32,py=64,
            visualElevation=0,stepFlip=false,moving=true,marching=false,
            sprite={def=nativeSprite,seed='swimmer'}}, {__index=NPC})
        local context={state={map={id='ROUTE_21'},entities={swimmer}},time=0,
            mapColors={{255,255,255},{180,140,100},{70,80,90},{0,0,0}}}
        local samples={}
        for _,mode in ipairs({'gbc','redpp'}) do
            FX.mode=mode
            local colors=FX.usesGbcPack() and FX.spriteObp(nativeSprite,'swimmer')
                or FX.effectiveColors(context.mapColors)
            for _,facing in ipairs({'down','up','left','right'}) do
                swimmer.facing=facing
                for _,phase in ipairs({0,1}) do
                    swimmer.animClock=phase==0 and 0 or 4
                    local pose=phase==0 and 'idle' or 'walk'
                    local replacement=registry.lookup('SPRITE_SWIMMER',
                        phase==0 and SR.STAND[facing] or SR.WALK[facing],facing=='right',facing)
                    check(replacement.asset.mesh=='assets/_22_swimmer_'..pose..'.lua'
                        and replacement.asset.meshSource=='character_lua','exact Swimmer Lua pose')
                    check(replacement.facing==facing and replacement.mirror==(facing=='right'),
                        'Swimmer keeps native cardinal orientation/mirror convention')
                    local value=api.resolveCharacter(swimmer,context)
                    check(value.status=='resolved','native Swimmer '..version..'/'..mode..'/'..facing..'/'..pose)
                    local e=value.elements[1]
                    check(#e.geometry.vertices==639 and #e.geometry.indices==1512,'authored Swimmer mesh, no generated pose')
                    check(value.nativeOrigin.lift==0 and swimmer.px==32 and swimmer.py==64,'native anchor unchanged')
                    local angle=({down=0,up=math.pi,left=-math.pi/2,right=math.pi/2})[facing]
                    check(near(e.localTransform[1],math.cos(angle))
                        and near(e.localTransform[3],math.sin(angle))
                        and near(e.localTransform[6],1),'Swimmer reference +Z and unit scale')
                    for i,pixel in ipairs(fixture.pixels) do if pixel[4]>0 then
                        local shade=pixel[1]>.83 and 1 or pixel[1]>.5 and 2 or pixel[1]>.17 and 3 or 4
                        local p=e.texture.imageData.pixels[i]
                        for component=1,3 do
                            assert(near(p[component],colors[shade][component]/255),'Swimmer native palette pixel')
                        end
                    end end
                    samples[pose]=samples[pose] or e.geometry.vertices
                    local again=api.resolveCharacter(swimmer,context)
                    check(again.elements[1].geometry.key==e.geometry.key,'Swimmer cache reused')
                end
            end
        end
        check(samples.idle~=samples.walk and reads['assets/_22_swimmer_idle.lua']==1
            and reads['assets/_22_swimmer_walk.lua']==1,'two distinct cached exports read once')
        check(not reads['assets/porygonal_characters.pak'],'Swimmer does not use historical protected mesh')
        owner:releaseAll()
        check(api.resolveCharacter(swimmer,context).reason=='core_retired','Swimmer provider retirement')
    end
    check(made==freed,'targeted Swimmer images retired')
    print('Swimmer pose/palette checks passed: '..checks)
    return
end
if arg[2]=="representations" or arg[2]=='mount-poses' or arg[2]=='capture' then
    owner:releaseAll()
    if arg[2]=='capture' then
        dofile('tests/native_capture.lua')(setup,check,actor,context)
    elseif arg[2]=='mount-poses' then
        dofile('tests/mount_poses.lua')(setup,check,context,fixture)
    else dofile("tests/independent_representation.lua")(setup,check,fixture,actor,context) end
    check(made==freed,"all targeted CPU images retired exactly once")
    print((arg[2]=='capture' and 'Native capture checks passed: ' or arg[2]=='mount-poses' and 'Mount pose checks passed: ' or 'Independent representation checks passed: ')..checks)
    return
end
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
-- Replay the actual DIA-T007 entry with simulated public world services.
-- Native Player.pose and the real OWC registry/PAK remain in use. These are
-- presentation-contract checks, not movement physics or gameplay feeling.
do
    local definitions, events = {}, {}
    local provider, observer, current
    local enabled, sector = true, 1 -- camera NE
    local movement = {stepState=function() return current end,release=function() end}
    local function appearance(id)
        local t={spriteId=id,sprite={def=definitions[id] or {id=id,frames=6,walker=true},
            cellFrames=definitions[id] and {},seed="player"}}
        function t:isActive() return not self.released end
        function t:allowsLocomotionPose() return not actor.inputLocked end
        function t:release() self.released=true end
        function t:setAppearance(nextId)
            self.spriteId=nextId
            self.sprite={def=assert(definitions[nextId]),cellFrames={},seed="player"}
            return true
        end
        return t
    end
    local diagonalMod={events={on=function(_,name,fn) events[name]=fn end},
        options={define=function() end,get=function() return enabled end},
        assets={path=function(_,path) return path end},
        content={sprites={register=function(_,id,def) definitions[id]=def end}},
        find=function() return {exports={camera={apiVersion=1,getHorizontalBasis=function()
            return {forward={x=math.sin(sector*math.pi/4),z=-math.cos(sector*math.pi/4)}}
        end}}} end,
        world={acquirePlayerMovementIntentProvider=function(_,fn,obs,opts)
            check(opts.observeAnimation,"Diagonal uses native phase notifications")
            provider,observer=fn,obs; return movement
        end,acquirePlayerAppearanceOverride=function(_,id,opts)
            check(opts.locomotion,"Diagonal uses native locomotion slot")
            local t=appearance(id); actor.locomotionAppearanceOverride=t; return t
        end}}
    assert(loadfile("../porygonal_diagonal/main.lua"))(diagonalMod)
    events["mods.loaded"]()
    local function command(d)
        return provider({directions=d,facing=actor.facing})
    end
    local stepId=0
    local function notify(dx,dy,phase,lifecycle)
        if lifecycle=="started" then stepId=stepId+1 end
        current={generation=1,stepId=stepId,mapId=state.map.id,dx=dx,dy=dy,
            animationPhase=phase,state=lifecycle=="animation" and "started" or lifecycle}
        local event={}; for k,v in pairs(current) do event[k]=v end
        event.state=lifecycle; observer(event)
    end
    actor.facing="up"; actor.moving=true; actor.animClock=0
    local intention=command({up=true})
    check(intention.dx==1 and intention.dy==-1,"one key requests world NE")
    check(resolve(api).elements[1].geometry.key==geometries.idlefalse.key,
        "refused or turning intention installs no diagonal")
    for direction,vector in pairs({NE={1,-1},NW={-1,-1},SE={1,1},SW={-1,1}}) do
        for _,walk in ipairs({"walk1","walk2"}) do
            command({up=true}) -- withdraw prior pose
            -- The real Diagonal entry alternates walk1/walk2 on accepted steps.
            notify(vector[1],vector[2],"walk","started")
            local token=actor.locomotionAppearanceOverride
            local actualWalk=token.spriteId:match("_(walk%d)$")
            check(actualWalk==walk,"explicit alternating step from Diagonal")
            for _,phase in ipairs({"walk","idle"}) do
                notify(vector[1],vector[2],phase,"animation")
                for _,clock in ipairs({0,4,16,20}) do
                    actor.animClock=clock
                    local value=resolve(api)
                    check(value.status=="resolved","exact token ID works without sprite.def.id")
                    local part=value.elements[1]
                    local mirror=(vector[1]==1) ~= (phase=="walk" and walk=="walk2")
                    local geometry=geometries[(phase=="walk" and "walk" or "idle")..tostring(mirror)]
                    check(part.geometry.vertices==geometry.vertices and part.geometry.key==geometry.key,
                        "diagonal reuses cardinal asset/mirror without second gait")
                    check(part.texture.imageData==e.texture.imageData,"diagonal shares native palette texture")
                    local angle=({NE=3*math.pi/4,NW=-3*math.pi/4,SE=math.pi/4,SW=-math.pi/4})[direction]
                    local m=part.localTransform
                    check(near(m[1],math.cos(angle)) and near(m[3],math.sin(angle))
                        and near(m[9],-math.sin(angle)) and near(m[11],math.cos(angle))
                        and m[6]==1,"diagonal replaces cardinal yaw in row-major matrix")
                    check(value.nativeOrigin.x==32 and value.nativeOrigin.z==48
                        and value.nativeOrigin.lift==0 and value.anchorOffset.z==8,"diagonal anchor/lift unchanged")
                end
            end
            notify(vector[1],vector[2],"walk","completed")
            actor.moving=false; actor.stepLanded=false
            check(actor.locomotionAppearanceOverride.spriteId=="PORYGONAL_DIAGONAL_"..direction.."_idle",
                "completion explicitly selects diagonal idle despite native landing walk")
            local rest=resolve(api).elements[1]
            check(rest.localTransform[6]>1,"diagonal idle breath preserved")
            command({}) -- no movement; rotating camera cannot change standing yaw
            sector=(sector+1)%8
            events["mods.loaded"]()
            local repeated=resolve(api).elements[1]
            for i=1,16 do check(rest.localTransform[i]==repeated.localTransform[i],"stable idle across passes/camera") end
            actor.moving=true
        end
    end
    -- Foreground Sword contract takes priority, including HOLD's ordinary Red.
    local idle=resolve(api).elements[1]
    local oldColor=context.mapColors[2][1]
    context.mapColors[2][1]=oldColor-1
    local recolored=resolve(api).elements[1]
    check(recolored.texture.key~=idle.texture.key and recolored.geometry.key==idle.geometry.key,
        "diagonal palette changes preserve geometry")
    context.mapColors[2][1]=oldColor
    check(resolve(api).elements[1].texture.imageData==idle.texture.imageData,"diagonal palette cache reused")
    actor.visible=false
    local observed=poseCalls
    local hidden=api.resolveCharacter(actor,context)
    check(hidden.status=="hidden" and not hidden.elements and poseCalls==observed,
        "diagonal native visibility precedes pose and resources")
    actor.visible=nil
    local retired,retiredOwner=setup("red",false)
    check(resolve(retired).status=="resolved","independent facade resolves diagonal")
    retiredOwner:releaseAll(); retiredOwner:releaseAll()
    observed=poseCalls
    check(retired.resolveCharacter(actor,context).reason=="core_retired" and poseCalls==observed,
        "diagonal retirement idempotent and refuses further observation")
    for _,id in ipairs({"PORYGONAL_SWORD_up_DRAW","PORYGONAL_SWORD_left_SWING_MIDDLE","SPRITE_RED"}) do
        actor.appearanceOverride=appearance(id); actor.appearanceOverride.visualFacing="left"
        local value=resolve(api)
        check(value.status=="unsupported" and value.reason=="special_appearance" and not value.elements,
            "Sword foreground keeps existing unsupported native path; diagonal cannot override it")
        actor.appearanceOverride=nil
        check(resolve(api).status=="resolved","eligible locomotion restored after foreground")
    end
    actor.inputLocked=true; actor.animClock=0
    check(resolve(api).elements[1].geometry.key==geometries.idlefalse.key,"native suspension hides locomotion")
    actor.inputLocked=nil
    local token=actor.locomotionAppearanceOverride
    local saved=token.sprite
    token.sprite={def={frames=6,walker=true}}
    check(resolve(api).status=="missing_pose","recognized invalid diagonal never falls back")
    token.sprite=saved
    actor.pose=function(self)
        poseCalls=poseCalls+1; return self.sprite,self.px,self.py,self.facing,0,false
    end
    check(resolve(api).status=="unsupported","active token must match the observed sprite exactly")
    actor.pose=function(self) poseCalls=poseCalls+1; return nativePose(self) end
    enabled=false
    events["mod.options_changed"]({mod="porygonal_diagonal",key="diagonalSprites"})
    check(resolve(api).elements[1].geometry.key==geometries.idlefalse.key,"disable removes diagonal idle")
    enabled=true; events["mod.options_changed"]({mod="porygonal_diagonal",key="diagonalSprites"})
    sector=1; events["mods.loaded"]()
    intention=command({up=true,right=true})
    check(intention.dx==1 and intention.dy==0 and intention.facing=="right","two keys request world cardinal E")
    actor.facing=intention.facing; actor.animClock=4
    check(resolve(api).elements[1].geometry.key==geometries.walktrue.key,"world cardinal uses native gait")
    command({up=true}); notify(1,-1,"walk","started"); notify(1,-1,"walk","cancelled")
    check(resolve(api).elements[1].geometry.key==geometries.walktrue.key,"cancelled step clears diagonal")
    notify(1,-1,"walk","started")
    events["map.entered"]()
    check(resolve(api).elements[1].geometry.key==geometries.walktrue.key,"map reacquisition discards old pose")
    actor.locomotionAppearanceOverride=nil
    actor.facing="down"; actor.animClock=0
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
for _,field in ipairs({"onBike","surfing","spinning","holeSink"}) do
    actor[field]=true; status("unsupported"); actor[field]=nil
end
-- Native special bodies: real registry/PAK/PNG and native Player:pose.
do
    local ordinary=resolve(api)
    local keys={}
    actor.surfSprite={def={id="SPRITE_SEEL",frames=6,walker=true},seed="surf"}
    -- Image recognition matches the adapters even without a registered bike ID.
    actor.bikeSprite={def={id="PLAYER_BIKE",image="player_bike.png",frames=6,walker=true},seed="bike"}
    for _,field in ipairs({"surfing","onBike","fishing"}) do
        actor[field]=true
        for _,facing in ipairs({"down","right","up","left"}) do
            actor.facing=facing
            for _,phase in ipairs({0,1}) do
                actor.moving=phase==1; actor.animClock=phase==1 and 4 or 0
                actor.bobTimer=15
                local value=resolve(api)
                check(value.status=="resolved",field.." resolves native appearance")
                check(#value.elements==(field=="surfing" and 2 or 1),field.." complete element count")
                check(value.nativeOrigin.x==actor.px and value.nativeOrigin.z==actor.py
                    and value.nativeOrigin.lift==(field=="surfing" and -1 or 0),"native origin/lift once")
                check(value.anchorOffset.x==8 and value.anchorOffset.z==8,"special world anchor")
                local theta=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2})[facing]
                for _,part in ipairs(value.elements) do
                    local m=part.localTransform
                    check(#m==16 and m[13]==0 and m[14]==0 and m[15]==0 and m[16]==1,
                        "special CPU affine transform")
                    check(#part.geometry.vertices>3 and #part.geometry.indices>3
                        and part.texture.imageData and part.texture.key,"special real CPU resources")
                    if field=="surfing" then
                        check(near(m[1],math.cos(theta)) and near(m[3],math.sin(theta)),"Surf cardinal yaw")
                        check(m[6]==1,"Surf has no breathing or Water displacement")
                    end
                end
                if field=="surfing" then
                    local a,b=value.elements[1],value.elements[2]
                    local offset=Tuning.mounts.seel.rider_offset
                    check(near(b.localTransform[8]-a.localTransform[8],offset.y),"authored rider offset once")
                    check(a.geometry.key~=b.geometry.key,"Surf mount and rider geometry distinct")
                end
                if facing=="down" then keys[field..phase]=value.elements[1].geometry.key end
                if phase==0 then keys[field..facing]=value.elements[1].geometry.key end
            end
        end
        check(keys[field.."right"]~=keys[field.."left"],field.." native mirror geometry")
        actor.facing="down"; actor.moving=false; actor.animClock=0
        local before=resolve(api)
        FX.customRamp={{13,14,15},{16,17,18},{19,20,21},{22,23,24}}
        local recolored=resolve(api)
        for i,part in ipairs(recolored.elements) do
            check(part.geometry.key==before.elements[i].geometry.key
                and part.texture.key~=before.elements[i].texture.key,"special recolor preserves geometry")
            pixelsEqual(part.texture.imageData,FX.effectiveColors(context.mapColors))
        end
        FX.customRamp=nil
        check(resolve(api).elements[1].texture.key==before.elements[1].texture.key,"special texture cache reuse")
        actor[field]=nil; actor.facing="down"; actor.moving=false; actor.animClock=0
        check(resolve(api).elements[1].geometry.key==ordinary.elements[1].geometry.key,
            "native special exit restores ordinary representation")
    end
    check(keys.surfing0~=keys.surfing1 and keys.onBike0~=keys.onBike1,"Surf/Bicycle native idle/walk")
    check(keys.fishing0==keys.fishing1,"Fishing retains its existing idle mesh")
    check(keys.onBike0~=ordinary.elements[1].geometry.key
        and keys.fishing0~=ordinary.elements[1].geometry.key,"special meshes are not ordinary Red")
    actor.surfing=true; actor.fishing=true
    check(resolve(api).elements[1].geometry.key==keys.fishing0,"native Fishing priority over Surf")
    actor.fishShakeDy=2; actor.bobTimer=0
    check(resolve(api).nativeOrigin.lift==-2,"native fishing shake retained")
    actor.fishShakeDy=nil; actor.surfing=nil; actor.fishing=nil
    actor.surfSprite=nil; actor.bikeSprite=nil
    local mounted=api.resolveMounted(context,{facing="right",pose="idle"})
    check(mounted.status=="resolved" and #mounted.elements==2,"independent mounted Fly preserved")
    state.flyAnim={phase="flap",t=0}
    local fly=api.resolveFly(context)
    check(fly.status=="resolved" and #fly.elements==2,"native Fly preserved")
    state.flyAnim=nil
end
actor.facing="NE"; status("unsupported"); actor.facing="down"
actor.sprite.def.id="UNKNOWN"; status("missing_model")
actor.sprite.def.id="SPRITE_BLUE"; status("resolved")
actor.sprite.def.id="SPRITE_RED"
state.player={}; status("resolved"); state.player=actor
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

-- Real NPC pose/walkPhase and palette setters; native-shaped bodies, no ROM.
local function npcFor(id, frames, source, index)
    local npc=setmetatable({id="TEST_obj_"..(index or 1),mapId="TEST",
        def={sprite=id,index=index or 1},px=64,py=80,facing="down",
        moving=false,animClock=0,stepFlip=false,visualElevation=0,
        sprite=setmetatable({def={id=id,frames=frames,walker=frames==6,
            paletteSource=source or "ROM:SpriteSheetPointerTable[2]"},
            seed="TEST_obj_"..(index or 1)}, {__index=SR})}, {__index=NPC})
    function npc:pose() poseCalls=poseCalls+1; return NPC.pose(self) end
    return npc
end
local function resolveNPC(api,npc,want)
    local count=poseCalls
    local value=api.resolveCharacter(npc,context)
    check(poseCalls==count+1,"one actual NPC pose observation")
    check(value.status==(want or "resolved"),"NPC status: "..tostring(value.reason))
    if value.status~="resolved" then check(value.elements==nil,"failure has no elements") end
    return value
end
local npc=npcFor("SPRITE_OAK",6)
local npcBase=resolveNPC(api,npc)
check(npcBase.elements[1].geometry.key~=e.geometry.key,"NPC uses distinct authored model")
check(npcBase.elements[1].texture.imageData==resolve(api).elements[1].texture.imageData,
    "same source/palette shares recolor across different models")
local npcGait={}
for _,facing in ipairs({"down","right","up","left"}) do
    npc.facing=facing
    for _,phase in ipairs({0,1}) do
        for _,flip in ipairs({false,true}) do
            npc.moving=true; npc.animClock=(flip and 16 or 0)+(phase==1 and 4 or 0)
            local part=resolveNPC(api,npc).elements[1]
            local mirror=(facing=="right") ~= (phase==1 and flip)
            local key=(phase==1 and "walk" or "idle")..tostring(mirror)
            if npcGait[key] then check(npcGait[key]==part.geometry.key,"NPC gait shares variants") end
            npcGait[key]=part.geometry.key
            local angle=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2})[facing]
            check(near(part.localTransform[1],math.cos(angle)) and near(part.localTransform[3],math.sin(angle))
                and near(part.localTransform[9],-math.sin(angle)) and part.localTransform[6]==1,
                "NPC cardinal yaw and actual movement suspend breathing")
        end
    end
end
check(npcGait.walkfalse~=npcGait.walktrue and npcGait.idlefalse~=npcGait.walkfalse,"native NPC feet alternate")
npc.marching=true
check(resolveNPC(api,npc).elements[1].localTransform[6]>1,"marching without translation may breathe")
npc.marching=nil; npc.moving=false; npc.facing="down"
-- Observe the actual native step lifecycle: departure, translation, landing.
local stepping=npcFor("SPRITE_OAK",6)
stepping.cellX,stepping.cellY,stepping.targetX,stepping.targetY=4,5,4,6
stepping.progress=0; stepping.moving=true
check(resolveNPC(api,stepping).elements[1].localTransform[6]==1,"NPC departure suspends breath")
for tick=1,32 do
    stepping:update(nil,nil)
    local stepResult=resolveNPC(api,stepping)
    check(stepResult.nativeOrigin.z==stepping.py and stepResult.nativeOrigin.lift==0,"native step position")
    if tick<32 then check(stepResult.elements[1].localTransform[6]==1,"NPC translation suspends breath") end
end
check(not stepping.moving and stepping.stepLanded==nil and stepping.py==96,"NPC landing has no player arrival flag")
check(resolveNPC(api,stepping).elements[1].localTransform[6]>1,"NPC landing resumes breath")
local rested=resolveNPC(api,npc)
check(rested.elements[1].localTransform[6]>1,"NPC breath at rest without stepLanded")
local other=npcFor("SPRITE_OAK",6,nil,2)
local otherRest=resolveNPC(api,other)
check(otherRest.elements[1].geometry.vertices==rested.elements[1].geometry.vertices
    and otherRest.elements[1].geometry.key==rested.elements[1].geometry.key,"NPC bodies share geometry")
check(not near(otherRest.elements[1].localTransform[6],rested.elements[1].localTransform[6]),"entity breathing desynchronized")
local repeatRest=resolveNPC(api,npc)
for i=1,16 do check(repeatRest.elements[1].localTransform[i]==rested.elements[1].localTransform[i],"NPC repeat deterministic") end
for _,elevation in ipairs({0.5,-0.25}) do
    npc.visualElevation=elevation
    local value=resolveNPC(api,npc)
    check(value.nativeOrigin.x==64 and value.nativeOrigin.z==80 and value.nativeOrigin.lift==elevation*16,
        "NPC signed elevation applied once")
    check(value.anchorOffset.x==8 and value.anchorOffset.z==8 and value.anchorOffset.y==0
        and value.elements[1].localTransform[8]==0,"NPC intrinsic pivot and ordinary anchor")
end
npc.visualElevation=0
-- Real palette setters keep the observed sprite override ahead of actor fallback.
FX.mode="redpp"
local paletteA={{255,250,240},{160,100,90},{60,50,40},{10,5,0}}
local paletteB={{250,255,240},{100,160,90},{50,60,40},{5,10,0}}
check(npc:setObjPaletteOverride(paletteA),"native individual palette setter")
check(other:setObjPaletteOverride(paletteB),"second native palette setter")
local pa,pb=resolveNPC(api,npc).elements[1],resolveNPC(api,other).elements[1]
pixelsEqual(pa.texture.imageData,paletteA); pixelsEqual(pb.texture.imageData,paletteB)
check(pa.geometry.key==pb.geometry.key and pa.texture.key~=pb.texture.key,"individual palettes share geometry")
npc.objPaletteOverride=paletteB
pixelsEqual(resolveNPC(api,npc).elements[1].texture.imageData,paletteA)
npc.sprite.gen1ObjColors=nil
check(resolveNPC(api,npc).elements[1].texture.imageData==pb.texture.imageData,"actor palette fallback shares texture")
npc:setObjPaletteOverride(nil); other:setObjPaletteOverride(nil)
for _,version in ipairs({"red","blue","yellow"}) do
    local npcAPI,npcOwner=setup(version,false)
    for _,mode in ipairs(FX.MODES) do
        FX.mode=mode
        local colors=FX.usesGbcPack() and FX.spriteObp(npc.sprite.def,npc.sprite.seed)
            or FX.usesSpriteObp() and FX.ogObjWorld() or FX.effectiveColors(context.mapColors)
        pixelsEqual(resolveNPC(npcAPI,npc).elements[1].texture.imageData,colors)
    end
    FX.mode="redpp"
    for index,assignment in pairs(FX.worldPack().spriteAssignment) do
        if assignment=="random" then
            npc.sprite.def.paletteSource="ROM:SpriteSheetPointerTable["..index.."]"
            for _,seed in ipairs({"TEST_obj_1","TEST_obj_2"}) do
                npc.sprite.seed=seed
                pixelsEqual(resolveNPC(npcAPI,npc).elements[1].texture.imageData,FX.spriteObp(npc.sprite.def,seed))
            end
            break
        end
    end
    npc.sprite.def.paletteSource="ROM:SpriteSheetPointerTable[2]"
    npc.sprite.seed=npc.id
    npcOwner:releaseAll()
end
GameVersion.set("red"); FX.mode="gbc"
local savedMapColors=context.mapColors
context.mapColors=nil; resolveNPC(api,npc,"resource_unavailable"); context.mapColors=savedMapColors
FX.mode="redpp"; npc.sprite.gen1ObjColors={{0,0,0}}
resolveNPC(api,npc,"resource_unavailable"); npc.sprite.gen1ObjColors=nil
FX.customRamp=paletteA
pixelsEqual(resolveNPC(api,npc).elements[1].texture.imageData,FX.effectiveColors(context.mapColors))
FX.customRamp=nil; FX.mode="gbc"
-- Native appearance switches use observed identity, never the original object ID.
npc.sprite={def={id="SPRITE_BLUE",frames=6,walker=true}}
check(resolveNPC(api,npc).elements[1].geometry.key~=npcBase.elements[1].geometry.key,"active native sprite identity")
npc.sprite.def.id="MOD_UNKNOWN"; resolveNPC(api,npc,"missing_model")
npc.sprite.def.id="SPRITE_OAK"; npc.def.owner="porygonal_ecosystem"
resolveNPC(api,npc,"resource_unavailable"); npc.def.owner=nil
npc.frameOverride=0; resolveNPC(api,npc,"unsupported"); npc.frameOverride=nil
npc.sprite.def.trueColor=true; resolveNPC(api,npc,"unsupported"); npc.sprite.def.trueColor=nil
npc.sprite.def.frames=7; resolveNPC(api,npc,"missing_pose"); npc.sprite.def.frames=6
for _,field in ipairs({"visible","destroyed"}) do
    npc[field]=field=="destroyed"
    local count=poseCalls
    local value=api.resolveCharacter(npc,context)
    check(value.status=="hidden" and not value.elements and poseCalls==count,"NPC visibility before pose")
    npc[field]=nil
end

-- Every registered ordinary family against real PAK assets (including aliases).
for _,group in ipairs({"redBlue","yellow"}) do
    local version=loadLocal("game_version_profile.lua"); version.configure(group)
    local registry=loadLocal("character_registry.lua",Tuning,version)
    local allAPI,allOwner=setup(group=="yellow" and "yellow" or "red",false)
    local identities,statics,walks,missing,unique=0,0,0,0,{}
    local seenGeometry={}
    for id,def in pairs(registry.characters) do
        identities=identities+1; unique[def.base]=true
        if def.type=="static" then statics=statics+1 end
        local body=npcFor(id,def.type=="static" and 1 or 6)
        for _,frame in ipairs({0,3}) do
            body.moving=frame==3; body.animClock=frame==3 and 20 or 0; body.facing="right"
            local replacement=registry.lookup(id,frame,true,"right",{isPlayer=false})
            local exists=fixture.available[replacement.asset.mesh]
            local value=resolveNPC(allAPI,body,exists and "resolved" or "resource_unavailable")
            if exists then
                local part=value.elements[1]
                local key=replacement.asset.mesh..tostring(replacement.mirror)
                if seenGeometry[key] then check(seenGeometry[key]==part.geometry.vertices,"registry aliases share geometry") end
                seenGeometry[key]=part.geometry.vertices
                if def.type=="static" then
                    check(part.localTransform[3]==0 and part.localTransform[9]==0,"static facing fixed down")
                    local left=part.geometry.vertices
                    body.facing="left"
                    check(resolveNPC(allAPI,body).elements[1].geometry.vertices==left,"static ignores mirror")
                    if def.idle_animation==false then check(part.localTransform[6]==1,"static breathing disabled") end
                end
            else
                check(value.reason=="asset","absent walk asset explicitly diagnosed")
            end
            if frame==3 and def.type~="static" then
                if exists then walks=walks+1 else missing=missing+1 end
            end
        end
        -- One-frame idle-only native sprites never request an invented walk.
        if def.type~="static" then
            body.sprite.def.frames=1; body.sprite.def.walker=false
            check(resolveNPC(allAPI,body).status=="resolved","native idle-only representation")
        end
    end
    local models=0; for _ in pairs(unique) do models=models+1 end
    print(string.format("Registry %s: %d identities / %d bases; %d static IDs; %d walk IDs; %d absent walk IDs",
        group,identities,models,statics,walks,missing))
    allOwner:releaseAll()
end
GameVersion.set("red")
-- OWC-T046: real native NPC poses, allowlisted real Lua meshes and PNG recolor.
-- The Ecosystem query below simulates the exact-body public service; gameplay
-- population ownership/leases remain Ecosystem's responsibility.
do
    local ecoAPI,ecoOwner,ecoReads,ecoMod=setup("red",false)
    local current, visual, queryCalls
    local service={exports={creatureVisualData=function(mapId,npcId,observed)
        queryCalls=(queryCalls or 0)+1
        if observed~=current or observed.mapId~=mapId or observed.id~=npcId
            or observed.destroyed or observed.def.owner~="porygonal_ecosystem" then return nil end
        return visual
    end}}
    ecoMod.find=function(id) check(id=="porygonal_ecosystem","exact Ecosystem service"); return service end
    local colors={{245,230,250},{180,90,160},{80,40,100},{15,10,20}}
    local birds={PIDGEY="sprites/pidgey",SPEAROW="sprites/pkmn_021_spearow"}
    local function body(species)
        local v=npcFor("SPRITE_OAK",6,nil,46)
        v.def.owner="porygonal_ecosystem"
        v.sprite.def.image=(birds[species] or "sprites/rattata")..".png"
        current=v
        visual={creatureId="creature46",species=species,state="ACTIVE",colors=colors,
            mapId=v.mapId,npcId=v.id,populationGeneration=1,bodyGeneration=1}
        return v
    end
    local function pose(v, want, reason)
        local value=resolveNPC(ecoAPI,v,want)
        if reason then check(value.reason==reason,"Ecosystem diagnostic: "..tostring(value.reason)) end
        return value
    end
    local count=0
    local registry=loadLocal("ecosystem_registry.lua")
    for _,species in ipairs({"RATTATA","NIDORAN_M","NIDORAN_F","PIDGEY","SPEAROW"}) do
        local v=body(species)
        local poses=birds[species] and {"idle","walk","flyA","flyB"} or {"idle","walk","lay"}
        for _,name in ipairs(poses) do
            visual.state=name=="lay" and "KO" or "ACTIVE"
            v.sprite.def.image=(birds[species] or "sprites/rattata")
                ..((name=="flyA" or name=="flyB") and "_fly.png" or ".png")
            v.moving=true; v.animClock=(name=="walk" or name=="flyB") and 4 or 0
            local value=pose(v)
            local part=value.elements[1]
            local replacement=registry.lookup(visual,v.animClock==4 and 1 or 0,false,"down",v.sprite.def)
            local real=loadLocal(replacement.asset.mesh)
            check(#part.geometry.vertices==#real.vertices and #part.geometry.indices==#real.indices,
                species.."/"..name.." real mesh sizes")
            for i,vertex in ipairs(real.vertices) do
                for j=1,6 do check(part.geometry.vertices[i][j]==vertex[j],"real Lua vertex/UV/shade") end
            end
            for i,index in ipairs(real.indices) do check(part.geometry.indices[i]==index,"real Lua winding") end
            check(ecoReads[replacement.asset.mesh]==1,"mesh loaded once through existing local loader")
            pixelsEqual(part.texture.imageData,colors)
            check(part.localTransform[6]==1,"movement/flight suppress breathing")
            count=count+1
        end
        if birds[species] then
            visual.state="KO"; pose(v,"missing_pose","ecosystem_pose")
        end
    end
    check(count==17,"five species and seventeen real Lua models")
    local v=body("RATTATA")
    local base=pose(v).elements[1]
    check(base.localTransform[6]>1,"Ecosystem idle breathing")
    visual.state="KO"
    check(pose(v).elements[1].localTransform[6]>1,"terrestrial KO lay breathing")
    visual.state="CAPTURE_OWNED"
    check(pose(v).elements[1].geometry.key==base.geometry.key,"visible capture retains body")
    visual.state="ACTIVE"
    for _,facing in ipairs({"down","right","up","left"}) do
        v.facing=facing; v.moving=true
        for _,clock in ipairs({0,4,16,20}) do
            v.animClock=clock
            local part=pose(v).elements[1]
            local mirrored=(facing=="right") ~= (clock==20)
            local name=(clock==4 or clock==20) and "walk" or "idle"
            local source=loadLocal("assets/pkmn_019_rattata_"..name..".lua")
            check(part.geometry.vertices[1][1]==source.vertices[1][1]*(mirrored and -1 or 1),
                "Ecosystem native gait mirror")
            if mirrored then check(part.geometry.indices[2]==source.indices[3],"Ecosystem mirror winding") end
            local angle=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2})[facing]
            check(near(part.localTransform[1],math.cos(angle))
                and near(part.localTransform[3],math.sin(angle)),"terrestrial cardinal orientation")
        end
    end
    v.facing="down"; v.moving=false; v.animClock=0
    local second=body("RATTATA")
    check(pose(second).elements[1].geometry.vertices==base.geometry.vertices,"individuals share geometry")
    check(pose(second).elements[1].texture.imageData==base.texture.imageData,"individuals share recolor")
    local alternate={{250,240,100},{180,150,50},{90,80,30},{20,15,0}}
    visual.colors=alternate
    local changed=pose(second).elements[1]
    pixelsEqual(changed.texture.imageData,alternate)
    check(changed.geometry.key==base.geometry.key and changed.texture.key~=base.texture.key,
        "individual chromatic palette does not duplicate geometry")
    visual.colors=colors
    check(pose(second).elements[1].texture.key==base.texture.key,"opaque recolor key reused")
    local oldColors=visual.colors
    for _,invalid in ipairs({{},{{1,2,3}},{{0/0,2,3},{4,5,6},{7,8,9},{10,11,12}},
        {{256,2,3},{4,5,6},{7,8,9},{10,11,12}}}) do
        visual.colors=invalid; pose(second,"resource_unavailable","ecosystem_palette")
    end
    visual.colors=oldColors
    visual.species="ZUBAT"; pose(second,"missing_model","ecosystem_species")
    visual.species="RATTATA"; visual.state="UNKNOWN"; pose(second,"missing_pose","ecosystem_state")
    visual.state="ACTIVE"
    pose(v,"unsupported","ecosystem_body") -- old body, same ID
    local foreign=npcFor("SPRITE_OAK",6); foreign.def.owner="another_mod"
    pose(foreign,"unsupported","special_appearance")
    second.frameOverride=0; pose(second,"unsupported","special_appearance"); second.frameOverride=nil
    local nativePose=second.pose
    second.pose=function(self)
        poseCalls=poseCalls+1
        return v.sprite,self.px,self.py,"down",0,false
    end
    pose(second,"unsupported","ecosystem_body"); second.pose=nativePose
    visual.mapId="OTHER"; pose(second,"unsupported","ecosystem_body"); visual.mapId="TEST"
    service.exports.creatureVisualData=function() error("unavailable simulation") end
    pose(second,"resource_unavailable","ecosystem_unavailable")
    service=nil; pose(second,"resource_unavailable","ecosystem_unavailable")
    ecoOwner:releaseAll(); ecoOwner:releaseAll()
    ecoAPI,ecoOwner,ecoReads,ecoMod=setup("red",false)
    service={exports={creatureVisualData=function(_,_,observed) return observed==current and visual or nil end}}
    ecoMod.find=function() return service end
    v=body("PIDGEY")
    local ground=v.sprite
    local flight={def={id="ECO_PID_FLY",frames=6,walker=true,image="sprites/pidgey_fly.png"}}
    v.sprite=flight; v.appearance="ECO_PID_FLY"
    local function heading(dx,dy)
        v.moving=true; v.directMovement={dx=dx,dy=dy}
        return pose(v).elements[1]
    end
    local function angle(part,want,label)
        local m=part.localTransform
        check(near(m[1],math.cos(want)) and near(m[3],math.sin(want))
            and near(m[9],-math.sin(want)) and near(m[11],math.cos(want)),label)
    end
    v.facing="left"
    local first=heading(1,1)
    angle(first,math.pi/4,"oblique flight replaces native cardinal yaw")
    for _,vector in ipairs({{0,1},{1,0},{0,-1},{-1,0},{-2,1},{1e-20,0}}) do
        angle(heading(unpack(vector)),math.atan2(vector[1],vector[2]),"finite nonzero segment yaw")
    end
    for _,clock in ipairs({0,4,16,20}) do
        v.animClock=clock; v.facing="right"
        local part=heading(1,-1)
        local def=registry.lookup(visual,clock%16==4 and 1 or 0,false,"right",flight.def)
        local real=loadLocal(def.asset.mesh)
        check(part.geometry.vertices[1][1]==-real.vertices[1][1],"flight special mirror independent of gait flip")
        angle(part,3*math.pi/4,"flyA/flyB preserves flight heading")
    end
    v.animClock=0; v.facing="down"
    heading(1,1); v.moving=false -- native segment can remain present after stop
    angle(pose(v).elements[1],math.pi/4,"stopped native segment preserves last yaw")
    -- Standalone phase observations while stopped must preserve memory too.
    local flightPose=v.pose
    for _,phase in ipairs({1,0,1}) do
        v.pose=function(self)
            poseCalls=poseCalls+1
            return self.sprite,self.px,self.py,self.facing,phase,false
        end
        angle(pose(v).elements[1],math.pi/4,"stopped flyA/flyB retains last yaw")
    end
    v.pose=flightPose
    context.time=context.time+100 -- culling gap: no resolution is not destruction
    angle(pose(v).elements[1],math.pi/4,"yaw retained across unobserved frames")
    for _,segment in ipairs({{dx=0,dy=0},{dx=0/0,dy=1},{dx=math.huge,dy=1}}) do
        v.moving=true; v.directMovement=segment
        angle(pose(v).elements[1],math.pi/4,"invalid or zero segment retains valid yaw")
    end
    v.moving=false
    local function invalidate(change,restore,label)
        heading(1,1); v.moving=false; change()
        angle(pose(v).elements[1],0,label); if restore then restore() end
    end
    invalidate(function() visual.creatureId="replacement" end,nil,"creature identity invalidates yaw")
    invalidate(function() visual.populationGeneration=2 end,nil,"population generation invalidates yaw")
    invalidate(function() visual.bodyGeneration=2 end,nil,"body generation invalidates yaw")
    invalidate(function() context.sourceMap={id="TEST"} end,
        function() context.sourceMap=nil end,"source map instance invalidates yaw")
    invalidate(function() state.map={id="VIEW2"}; context.sourceMap={id="TEST"} end,
        function() state.map={id="TEST"}; context.sourceMap=nil end,"view map invalidates yaw")
    invalidate(function() v.appearance="REPLACED" end,nil,"native appearance identity invalidates yaw")
    invalidate(function() v.sprite={def=flight.def} end,
        function() v.sprite=flight end,"native sprite instance invalidates yaw")
    heading(1,1); v.moving=false
    v.visible=false; local observations=poseCalls; local queries=queryCalls
    local hidden=ecoAPI.resolveCharacter(v,context)
    check(hidden.status=="hidden" and not hidden.elements and poseCalls==observations,
        "hidden before pose and artistic loading")
    check(queryCalls==queries,"hidden before Ecosystem query")
    v.visible=true; angle(pose(v).elements[1],0,"hidden invalidates yaw")
    heading(1,1); v.moving=false; v.destroyed=true
    check(ecoAPI.resolveCharacter(v,context).status=="hidden","destroyed body hidden")
    v.destroyed=nil; angle(pose(v).elements[1],0,"destruction invalidates yaw")
    heading(1,1); v.moving=false; current=nil
    pose(v,"unsupported","ecosystem_body"); current=v
    angle(pose(v).elements[1],0,"invalid current-body receipt clears yaw")
    heading(1,1); local old=v; v=body("PIDGEY"); v.sprite=flight
    angle(pose(v).elements[1],0,"new body with reused ID never inherits yaw")
    pose(old,"unsupported","ecosystem_body")
    v.sprite=ground; v.sprite.def.walker=false; v.sprite.def.frames=3
    v.visualElevation=2.5
    local perched=pose(v)
    check(perched.nativeOrigin.lift==40 and perched.anchorOffset.y==0,"native elevation applied once")
    check(perched.elements[1].localTransform[8]==-11
        and perched.elements[1].localTransform[6]>1,"perch translation -11 outside breathing scale")
    context.time=context.time+0.3
    check(pose(v).elements[1].localTransform[8]==-11,"perch offset independent of breathing/time")
    local renderer=loadLocal("../porygonal-overworld-environment/environment/character_renderer.lua")
    local world=renderer.worldTransform(perched,perched.elements[1].localTransform,
        {sample=function() return 7 end})
    check(world[8]==7+40-11 and world[13]==0 and world[14]==0 and world[15]==0 and world[16]==1,
        "real OWE matrix composition: GroundHeight + native lift -11, affine last row")
    v.sprite=flight; angle(pose(v).elements[1],0,"ground appearance invalidates flight memory")
    ecoOwner:releaseAll(); ecoOwner:releaseAll()
    local observations=poseCalls
    local retired=ecoAPI.resolveCharacter(v,context)
    check(retired.status=="error" and retired.reason=="core_retired" and observations==poseCalls,
        "Ecosystem retirement idempotent before observation")
    ecoAPI,ecoOwner,ecoReads,ecoMod=setup("red",false)
    ecoMod.find=function() return service end
    local originalRead=ecoMod.read
    ecoMod.read=function(self,path)
        if path=="assets/pkmn_019_rattata_idle.lua" then return nil end
        return originalRead(self,path)
    end
    v=body("RATTATA"); pose(v,"resource_unavailable","asset")
    ecoOwner:releaseAll()
end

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
actor.surfSprite={def={id="SPRITE_SEEL",frames=6,walker=true},seed="surf"}
actor.surfing=true
missingRegistry.lookup=function(...)
    local replacement=savedLookup(...)
    replacement.parts[2].asset={mesh="assets/env_t117_missing_rider.lua"}
    return replacement
end
local incomplete=resolve(tuningAPI)
check(incomplete.status=="resource_unavailable" and incomplete.elements==nil,"Surf missing rider is atomic fallback")
actor.surfing=nil; actor.surfSprite=nil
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
print("PASS native character core: "..checks.." checks; real registry V4/PNG; native Player/NPC pose/palettes; simulated services/F5")
