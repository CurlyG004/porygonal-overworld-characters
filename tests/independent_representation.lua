-- Reuses the existing real-mesh/PNG headless replay and native lifecycle.
return function(setup, check, fixture, actor, context)
    local registry = dofile("ecosystem_registry.lua")
    local colors = {{245,230,250},{180,90,160},{80,40,100},{15,10,20}}
    local identity = {1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1}
    local FX=require('src.render.PaletteFX')
    context.data={pokemon=require('data.generated.pokemon'),palettes=require('data.generated.palettes')}
    for _, version in ipairs({"red", "yellow"}) do
        local api, owner, reads, mod = setup(version, false)
        check(type(api.resolveRepresentation)=="function" and api.apiVersion==1,"optional v1 capability")
        mod.find = function() error("independent resolution must not query another mod") end
        local function resolve(species, pose, palette)
            return api.resolveRepresentation({species=species,pose=pose,palette=palette or colors})
        end
        local function pixels(data)
            for i, pixel in ipairs(fixture.pixels) do
                local shade = pixel[1]>0.83 and 1 or pixel[1]>0.5 and 2 or pixel[1]>0.17 and 3 or 4
                local r,g,b,a = data:getPixel((i-1)%fixture.width,math.floor((i-1)/fixture.width))
                check(a==pixel[4] and (a==0 or (math.abs(r-colors[shade][1]/255)<1e-10
                    and math.abs(g-colors[shade][2]/255)<1e-10
                    and math.abs(b-colors[shade][3]/255)<1e-10)),"actual recolored pixels")
            end
        end
        local shared
        for _, species in ipairs({"PIDGEY","SPEAROW","PIDGEOT","RATTATA","NIDORAN_M","NIDORAN_F"}) do
            local bird = species=="PIDGEY" or species=="SPEAROW"
            for _, pose in ipairs(species=="PIDGEOT" and {"flyA","flyB"} or bird and {"idle","walk","flyA","flyB"} or {"idle","walk","lay"}) do
                local value = resolve(species,pose)
                check(value.status=="resolved" and #value.elements==1,species.."/"..pose)
                check(value.nativeOrigin.x==0 and value.nativeOrigin.z==0 and value.nativeOrigin.lift==0
                    and value.anchorOffset.x==0 and value.anchorOffset.y==0 and value.anchorOffset.z==0,"independent anchor")
                local e = value.elements[1]
                local path = registry.lookupRepresentation(species,pose).asset.mesh
                local mesh = dofile(path)
                check(#mesh.vertices==#e.geometry.vertices and #mesh.indices==#e.geometry.indices,"real mesh sizes")
                for i,v in ipairs(mesh.vertices) do
                    for j=1,6 do check(v[j]==e.geometry.vertices[i][j],"authored vertex/UV/shade") end
                end
                for i,v in ipairs(mesh.indices) do check(v==e.geometry.indices[i],"authored indices") end
                for i,v in ipairs(identity) do check(e.localTransform[i]==v,"no native elevation/yaw/breathing") end
                local again = resolve(species,pose).elements[1]
                check(e.geometry.vertices==again.geometry.vertices and e.geometry.key==again.geometry.key
                    and e.texture.imageData==again.texture.imageData and reads[path]==1,"shared cached resources")
                if shared then check(e.texture.imageData==shared,"palette shared across poses/species") end
                shared = e.texture.imageData
            end
        end
        pixels(shared)
        local base = resolve("PIDGEY","flyA").elements[1]
        local alternate = {{255,255,255},{150,150,150},{50,50,50},{0,0,0}}
        local changed = resolve("PIDGEY","flyA",alternate).elements[1]
        check(changed.geometry.key==base.geometry.key and changed.texture.key~=base.texture.key,"palette leaves geometry shared")
        check(resolve("PIDGEY","flyA").elements[1].texture.imageData==base.texture.imageData,"palette return reuses cache")
        local function failure(value,status,reason)
            check(value.status==status and value.reason==reason and value.elements==nil,"explicit complete failure: "..reason)
        end
        failure(api.resolveRepresentation(nil),"error","invalid_input")
        failure(resolve("UNKNOWN","idle"),"missing_model","registry_representation")
        failure(resolve("PIDGEY","lay"),"missing_pose","registry_representation")
        failure(resolve("PIDGEOT","idle"),"missing_pose","registry_representation")
        failure(resolve("PIDGEY","FLYA"),"missing_pose","registry_representation")
        for _, palette in ipairs({{},{{0/0,0,0},{1,2,3},{1,2,3},{1,2,3}},
            {{256,0,0},{1,2,3},{1,2,3},{1,2,3}}}) do
            failure(resolve("PIDGEY","idle",palette),"resource_unavailable","representation_palette")
        end
        failure(api.resolveRepresentation({species="PIDGEY",pose="idle"}),"resource_unavailable","representation_palette")
        failure(api.resolveRepresentation({species="PIDGEY",pose="idle",palette=colors,npc=actor}),"unsupported","representation_field")
        -- Adjacent existing public interfaces, using the real native Player.pose.
        check(api.resolveCharacter(actor,context).status=="resolved","ordinary native player preserved")
        actor.surfSprite={def={id="SPRITE_SEEL",frames=6,walker=true},seed="surf"}
        actor.bikeSprite={def={id="PLAYER_BIKE",image="player_bike.png",frames=6,walker=true},seed="bike"}
        for _, field in ipairs({"surfing","onBike","fishing"}) do
            actor[field]=true
            local value=api.resolveCharacter(actor,context)
            check(value.status=="resolved" and #value.elements==(field=="surfing" and 2 or 1),"native "..field)
            actor[field]=nil
        end
        check(api.resolveMounted(context,{facing="right",pose="idle"}).status=="resolved","mounted interface")
        local choices=api.listMounts('FLY')
        check(#choices==6 and choices[1].id=='DEFAULT' and choices[6].id=='CHARIZARD'
            and #api.listMounts('SURF')==1,'declarative FLY/SURF catalog')
        local riderTextures={}
        for _,entry in ipairs(choices) do for _,pose in ipairs({'idle','walk'}) do
            local mounted=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id})
            local flightPose=entry.id=='FEAROW' and (pose=='idle' and 'flyB' or 'flyA') or (pose=='idle' and 'flyA' or 'flyB')
            local path=entry.species and registry.lookupRepresentation(entry.species,flightPose).asset.mesh
                or 'assets/_09_bird_fly_'..(pose=='idle' and 'up' or 'down')..'.lua'
            local mesh=dofile(path)
            check(mounted.status=='resolved' and #mounted.elements==2
                and #mounted.elements[1].geometry.vertices==#mesh.vertices
                and mounted.elements[1].geometry.vertices[1][1]==mesh.vertices[1][1],entry.id..' mounted pose '..pose)
            if entry.id=='DEFAULT' then riderTextures[pose]=mounted.elements[2].texture.key end
            check(mounted.elements[2].texture.key==riderTextures[pose],'mount selection preserves independent rider palette')
            if entry.species then
                local palette=FX.effectiveColors(dofile('palettes/overworld_species.lua').resolve(entry.species))
                local representation=resolve(entry.species,flightPose,palette).elements[1]
                check(mounted.elements[1].geometry.key==representation.geometry.key
                    and mounted.elements[1].texture.key==representation.texture.key,'species mesh/palette shared with independent resolver')
            end
        end end
        check(resolve('CHARIZARD','idle').status=='resolved' and resolve('CHARIZARD','walk').status=='missing_pose','Charizard idle available, no invented walk')
        local default=api.resolveMounted(context,{facing='right',pose='idle'})
        local invalid=api.resolveMounted(context,{facing='right',pose='idle',mount='INVALID'})
        check(default.elements[1].geometry.key==invalid.elements[1].geometry.key,'invalid selection falls back to DEFAULT')
        local tuning=dofile('character_tuning.lua').mounts
        check(tuning.pidgeot.rider_offset.y==3 and tuning.pidgeot.rider_offset.z==-5
            and tuning.seel.rider_offset.y==5.3 and tuning.bird.rider_offset.y==8,'Pidgeot/Surf tuning preserved, historical Bird restored')
        context.mounts={fly='CHARIZARD',surf='DEFAULT'}
        context.state.flyAnim={phase="flap",t=0}
        check(api.resolveFly(context).status=="resolved","Fly interface")
        context.mounts=nil
        context.state.flyAnim=nil
        local NPC=require("src.world.NPC")
        local npc=setmetatable({id="TEST_obj_1",mapId="TEST",px=64,py=80,
            facing="down",moving=false,animClock=0,stepFlip=false,visualElevation=0,
            def={owner="porygonal_ecosystem"},
            sprite={def={id="SPRITE_OAK",frames=6,walker=true},seed="TEST_obj_1"}}, {__index=NPC})
        local visual={species="RATTATA",state="ACTIVE",colors=colors,
            creatureId="one",mapId="TEST",npcId=npc.id,populationGeneration=1,bodyGeneration=1}
        local current=npc
        mod.find=function() return {exports={creatureVisualData=function(_,_,observed)
            if observed==current then return visual end
        end}} end
        local native=api.resolveCharacter(npc,context)
        check(native.status=="resolved" and native.elements[1].geometry.key==resolve("RATTATA","idle").elements[1].geometry.key
            and native.elements[1].texture.imageData==shared,"native and independent share caches")
        current={}
        failure(api.resolveCharacter(npc,context),"unsupported","ecosystem_body")
        current=npc
        visual.mapId="OTHER"
        failure(api.resolveCharacter(npc,context),"unsupported","ecosystem_body")
        visual.mapId="TEST"; visual.bodyGeneration=nil
        failure(api.resolveCharacter(npc,context),"unsupported","ecosystem_body")
        visual.bodyGeneration=1; visual.populationGeneration=nil
        failure(api.resolveCharacter(npc,context),"unsupported","ecosystem_body")
        visual.populationGeneration=1; npc.def.owner="foreign"
        failure(api.resolveCharacter(npc,context),"unsupported","special_appearance")
        owner:releaseAll(); owner:releaseAll()
        failure(resolve("PIDGEY","flyA"),"error","core_retired")
    end
    local api, owner, _, mod = setup("red",false)
    local original = mod.read
    mod.read=function(self,path)
        if path==registry.lookupRepresentation("PIDGEY","flyA").asset.mesh then return nil end
        return original(self,path)
    end
    local missing=api.resolveRepresentation({species="PIDGEY",pose="flyA",palette=colors})
    check(missing.status=="resource_unavailable" and missing.reason=="asset" and not missing.elements,"missing real resource")
    owner:releaseAll()
    local api,owner,_,mod=setup('blue',false)
    local read=mod.read
    mod.read=function(self,path) if path=='assets/pkmn_006_charizard_fly_down.lua' then return nil end;return read(self,path) end
    local fallback=api.resolveMounted(context,{facing='right',pose='idle',mount='CHARIZARD'})
    local default=api.resolveMounted(context,{facing='right',pose='idle'})
    check(fallback.status=='resolved' and #fallback.elements==2 and fallback.elements[1].geometry.key==default.elements[1].geometry.key,
        'Blue resource failure resolves the complete DEFAULT composite atomically')
    check(api.resolveMounted(context,{facing='right',pose='walk',mount='PIDGEOT'}).status=='resolved',
        'Blue also resolves an available selected species pose')
    check(#api.listMounts('FLY')==5,'incomplete aerial resource pair is omitted from selectable catalog')
    owner:releaseAll()
end
