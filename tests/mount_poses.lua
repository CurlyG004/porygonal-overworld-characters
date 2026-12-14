-- Focused mode of the existing CPU replay: no game, GPU or broad test suite.
return function(setup,check,context,fixture)
    local visuals=dofile('ecosystem_registry.lua')
    local tuning=dofile('character_tuning.lua')
    local version=dofile('game_version_profile.lua')
    local FX=require('src.render.PaletteFX')
    local palettes=dofile('palettes/overworld_species.lua')
    context.data={pokemon=require('data.generated.pokemon'),palettes=require('data.generated.palettes')}
    local riders={UP=dofile('assets/_01_red_mount_up.lua'),DOWN=dofile('assets/_01_red_mount_down.lua')}
    local function wingHeight(mesh)
        local width=0;for _,v in ipairs(mesh.vertices) do width=math.max(width,math.abs(v[1])) end
        local total,count=0,0
        for _,v in ipairs(mesh.vertices) do if math.abs(v[1])>=width*.85 then total=total+v[2];count=count+1 end end
        return total/count
    end
    for _,game in ipairs({'red','blue','yellow'}) do
        local api,owner,_,mod=setup(game,false)
        mod.find=function() error('mounts must not query Ecosystem') end
        version.configure(game=='yellow' and 'yellow' or 'redBlue')
        local registry=assert(loadfile('character_registry.lua'))(tuning,version)
        local riderTextures={}
        for _,entry in ipairs(api.listMounts('FLY')) do
            for _,pose in ipairs({'idle','walk'}) do
                local phase=pose=='idle' and 'UP' or 'DOWN'
                local publicPose=pose=='idle' and 'flyA' or 'flyB'
                local mountPose=entry.id=='FEAROW' and (phase=='UP' and 'flyB' or 'flyA') or publicPose
                local definition=registry.lookupFly(pose,entry.id,visuals)
                check(definition.parts[2].asset.mesh=='assets/_01_red_mount_'..phase:lower()..'.lua',game..' '..entry.id..' rider '..phase)
                local path=entry.species and visuals.lookupRepresentation(entry.species,mountPose).asset.mesh
                    or registry.fly_mount.poses[publicPose]
                check(definition.parts[1].asset.mesh==path,'same UP/DOWN phase for mount and rider')
                local resolved=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id})
                local mount,rider=dofile(path),riders[phase]
                check(resolved.status=='resolved' and #resolved.elements==2
                    and #resolved.elements[1].geometry.vertices==#mount.vertices
                    and #resolved.elements[2].geometry.vertices==#rider.vertices
                    and resolved.elements[2].geometry.vertices[1][2]==rider.vertices[1][2],
                    'real CPU composite resolves authored UP/UP or DOWN/DOWN geometry')
                local height=wingHeight(mount)
                check(phase=='UP' and height<0 or phase=='DOWN' and height>0,
                    'wing-tip geometry matches the authored UP/DOWN references, including legacy A/B mounts')
                if entry.id=='DEFAULT' then riderTextures[pose]=resolved.elements[2].texture.key end
                check(riderTextures[pose]==resolved.elements[2].texture.key,'species selection preserves independent rider palette')
                for _,riderPose in ipairs({'aim','throw'}) do
                    local meshPath='assets/_01_red_mount_'..riderPose..'.lua'
                    local source=dofile(meshPath)
                    local selected=registry.lookupFly(pose,entry.id,visuals,riderPose)
                    check(registry.allowsMesh(meshPath) and selected.parts[2].asset.mesh==meshPath,
                        'mounted Capture resource registered independently of mount phase')
                    local capture=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id,riderPose=riderPose})
                    check(capture.status=='resolved' and #capture.elements==2,'mounted Capture composite resolves')
                    local mountPart,riderPart=capture.elements[1],capture.elements[2]
                    check(mountPart.geometry.key==resolved.elements[1].geometry.key
                        and mountPart.texture.key==resolved.elements[1].texture.key,
                        'rider selection preserves exact mount phase, geometry and palette')
                    local authored=#riderPart.geometry.vertices==#source.vertices
                    for i,v in ipairs(source.vertices) do
                        for k=1,3 do authored=authored and riderPart.geometry.vertices[i][k]==v[k] end
                    end
                    for i,index in ipairs(source.indices) do authored=authored and riderPart.geometry.indices[i]==index end
                    check(authored,'actual new rider geometry and winding remain unreflected')
                    for _,part in ipairs({1,2}) do for i=1,16 do
                        check(capture.elements[part].localTransform[i]==resolved.elements[part].localTransform[i],
                            'new rider preserves individual seating and common rotation')
                    end end
                    check(riderPart.texture.key==resolved.elements[2].texture.key,
                        'Capture rider retains independent version/player palette')
                    local normal=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id})
                    check(normal.elements[2].geometry.key==resolved.elements[2].geometry.key,
                        'optional rider selection leaves no state on normal flight')
                end
                if entry.species then
                    local colors=FX.effectiveColors(palettes.resolve(entry.species))
                    local wild=api.resolveRepresentation({species=entry.species,pose=mountPose,palette=colors})
                    check(entry.paletteSource=='overworld_species' and wild.status=='resolved'
                        and wild.elements[1].geometry.key==resolved.elements[1].geometry.key
                        and wild.elements[1].texture.key==resolved.elements[1].texture.key,
                        'all species mounts share overworld colors and geometry with independent representations')
                end
            end
        end
        check(api.resolveMounted(context,{facing='down',pose='idle',riderPose='invalid'}).reason=='mounted_rider_pose',
            'unknown rider pose is rejected explicitly')
        for _,riderPose in ipairs({'aim','throw'}) do
            local idle=api.resolveMounted(context,{facing='down',pose='idle',riderPose=riderPose})
            local walk=api.resolveMounted(context,{facing='down',pose='walk',riderPose=riderPose})
            check(idle.elements[2].geometry.key==walk.elements[2].geometry.key
                and idle.elements[1].geometry.key~=walk.elements[1].geometry.key,
                'same Capture pose is independent of UP/DOWN mount geometry')
        end
        if game=='red' then
            local oldMode=FX.mode;FX.mode='redpp'
            local native=context.data.pokemon.CHARIZARD
            check(native.id=='CHARIZARD' and native.dex==6 and native.index==180,'native species identity is not a Dex/internal-index confusion')
            local pack=FX.pack(context.data)
            check(pack.pokemon.CHARIZARD=='REDMON','diagnosis: battle monPal selects the REDMON group')
            -- Reference RGB belongs in verification only, never the mount registry.
            local source=palettes.resolve('CHARIZARD')
            local reference={{255,255,255},{238,123,24},{74,131,164},{0,0,0}}
            for i=1,4 do for c=1,3 do
                check(source[i][c]==reference[i][c],'Charizard source matches 006_normal.png reference')
            end end
            for _,mode in ipairs({'gbc','redpp','ogred','og','og_inv','classic','gbc_inv','custom'}) do
                FX.mode=mode=='custom' and 'gbc' or mode
                local oldRamp=FX.customRamp
                if mode=='custom' then FX.customRamp=FX.CLASSIC end
                local colors=FX.effectiveColors(source)
                local resolved=api.resolveMounted(context,{facing='right',pose='idle',mount='CHARIZARD'})
                check(resolved.status=='resolved','Charizard resolves under global '..mode)
                local image=resolved.elements[1].texture.imageData
                for i,pixel in ipairs(fixture.pixels) do
                    local shade=pixel[1]>.83 and 1 or pixel[1]>.5 and 2 or pixel[1]>.17 and 3 or 4
                    local r,g,b,a=image:getPixel((i-1)%fixture.width,math.floor((i-1)/fixture.width))
                    check(a==pixel[4] and (a==0 or (math.abs(r-colors[shade][1]/255)<1e-10
                        and math.abs(g-colors[shade][2]/255)<1e-10 and math.abs(b-colors[shade][3]/255)<1e-10)),
                        'actual Charizard RGBA pixels match the overworld ramp with global '..mode)
                end
                -- The replay fixture is the actual four-shade source; inspect the
                -- rendered ramp through a matching independent request/cache key.
                local same=api.resolveRepresentation({species='CHARIZARD',pose='flyA',palette=colors})
                check(same.status=='resolved' and same.elements[1].texture.key==resolved.elements[1].texture.key,
                    'Charizard texture cache/application uses the exact effective overworld ramp')
                FX.customRamp=oldRamp
            end
            print('Charizard overworld palette verified: #EE7B18 #4A83A4 #000000; global modes and actual RGBA checked')
            FX.mode=oldMode
        end
        for _,frame in ipairs({0,3}) do
            local surf=registry.lookup('SPRITE_SEEL',frame,false,'down',{isPlayer=true})
            check(surf.parts[2].asset.mesh=='assets/red_mount_'..(frame==0 and 'idle' or 'walk')..'.lua',
                'SURF keeps original packaged rider poses')
        end
        owner:releaseAll()
    end
end
