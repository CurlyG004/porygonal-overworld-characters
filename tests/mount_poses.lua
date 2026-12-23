-- Focused mode of the existing CPU replay: no game, GPU or broad test suite.
return function(setup,check,context,fixture)
    local visuals=dofile('ecosystem_registry.lua')
    local tuning=dofile('character_tuning.lua')
    local version=dofile('game_version_profile.lua')
    local FX=require('src.render.PaletteFX')
    local palettes=dofile('palettes/overworld_species.lua')
    do
        version.configure('redBlue')
        local registry=assert(loadfile('character_registry.lua'))(tuning,version)
        local saved=tuning.mounts.pikachu.flight_pitch_scale
        for _,sample in ipairs({{}, {value=0}, {value=.5}, {value=1}, {value=-.1}, {value=1.1},
            {value=false}, {value='0'}, {value=0/0}, {value=math.huge}, {value=-math.huge}}) do
            tuning.mounts.pikachu.flight_pitch_scale=sample.value
            local expected=type(sample.value)=='number' and sample.value==sample.value
                and sample.value>=0 and sample.value<=1 and sample.value or 1
            check(registry.lookupFly('idle','PIKACHU',visuals).flightPitchScale==expected,
                'optional per-mount pitch validates finite 0..1 and defaults to historical 1')
        end
        tuning.mounts.pikachu.flight_pitch_scale=saved
    end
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
        local pikachuListed=false
        for _,entry in ipairs(api.listMounts('FLY')) do
            if entry.id=='PIKACHU' then pikachuListed=true end
            for _,pose in ipairs({'idle','walk'}) do
                local phase=pose=='idle' and 'UP' or 'DOWN'
                local publicPose=pose=='idle' and 'flyA' or 'flyB'
                local mountPose=entry.id=='FEAROW' and (phase=='UP' and 'flyB' or 'flyA') or publicPose
                local definition=registry.lookupFly(pose,entry.id,visuals)
                local riderPath=entry.id=='PIKACHU' and 'assets/_01_red_mountpikachu_'..phase:lower()..'.lua'
                    or 'assets/_01_red_mount_'..phase:lower()..'.lua'
                check(definition.parts[2].asset.mesh==riderPath and registry.allowsMesh(riderPath),game..' '..entry.id..' rider '..phase)
                local path=entry.species and visuals.lookupRepresentation(entry.species,mountPose).asset.mesh
                    or registry.fly_mount.poses[publicPose]
                check(definition.parts[1].asset.mesh==path,'same UP/DOWN phase for mount and rider')
                local resolved=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id})
                check(resolved.flightPitchScale==(entry.id=='PIKACHU' and 0 or 1),
                    'mounted CPU metadata transmits zero for Pikachu and default one for other mounts')
                local mount,rider=dofile(path),entry.id=='PIKACHU' and dofile(riderPath) or riders[phase]
                check(resolved.status=='resolved' and #resolved.elements==(entry.id=='PIKACHU' and 4 or 2)
                    and #resolved.elements[1].geometry.vertices==#mount.vertices
                    and #resolved.elements[2].geometry.vertices==#rider.vertices
                    and resolved.elements[2].geometry.vertices[1][2]==rider.vertices[1][2],
                    'real CPU composite resolves authored UP/UP or DOWN/DOWN geometry')
                if entry.id=='PIKACHU' then
                    check(path=='assets/pkmn_025_pikachu_fly_'..phase:lower()..'.lua',
                        'Pikachu pairs exact authored mount and rider UP/DOWN resources')
                    local balloons=resolved.elements[3]
                    local balloonPath='assets/pkmn_025_pikachu_balloons_'..phase:lower()..'.lua'
                    local source=dofile(balloonPath)
                    check(definition.balloons.asset.mesh==balloonPath and registry.allowsMesh(balloonPath)
                        and #balloons.geometry.vertices==#source.vertices and #balloons.geometry.indices==#source.indices,
                        'optional balloons follow the exact authored UP/DOWN resource')
                    check(#definition.parts==2,'historical adapter parts retain their existing contract')
                    local hat=resolved.elements[4]
                    local hatPath='assets/pkmn_025_pikachu_christmasshat_fly_'..phase:lower()..'.lua'
                    local hatSource=dofile(hatPath)
                    check(definition.christmasHat.asset.mesh==hatPath and registry.allowsMesh(hatPath)
                        and definition.christmasHat.paletteSprite=='SPRITE_RED',
                        'seasonal FLY hat follows the exact mount UP/DOWN pose with Red palette')
                    check(#hat.geometry.vertices==#hatSource.vertices and #hat.geometry.indices==#hatSource.indices,
                        'independent authored FLY hat resolves')
                    for i,v in ipairs(hatSource.vertices) do for k=1,6 do
                        check(hat.geometry.vertices[i][k]==v[k],'hat positions/UV/shades remain authored')
                    end end
                    for i,index in ipairs(hatSource.indices) do
                        check(hat.geometry.indices[i]==index,'hat winding unchanged')
                    end
                    for i=1,16 do check(hat.localTransform[i]==resolved.elements[1].localTransform[i],
                        'hat inherits exact mount transform without additional offset') end
                    local red=FX.spriteObp(require('data.generated.sprites').SPRITE_RED,'SPRITE_RED')
                    for i,pixel in ipairs(fixture.pixels) do
                        local shade=pixel[1]>.83 and 1 or pixel[1]>.5 and 2 or pixel[1]>.17 and 3 or 4
                        local r,g,b,a=hat.texture.imageData:getPixel((i-1)%fixture.width,math.floor((i-1)/fixture.width))
                        check(a==pixel[4] and (a==0 or (math.abs(r-red[shade][1]/255)<1e-10
                            and math.abs(g-red[shade][2]/255)<1e-10 and math.abs(b-red[shade][3]/255)<1e-10)),
                            'FLY hat independently uses native Red RGB')
                    end
                    local previousOverride=context.state.player.objPaletteOverride
                    context.state.player.objPaletteOverride=FX.CLASSIC
                    local recolored=api.resolveMounted(context,{facing='right',pose=pose,mount='PIKACHU'})
                    check(recolored.elements[4].texture.key==hat.texture.key,'player palette override cannot recolor hat')
                    context.state.player.objPaletteOverride=previousOverride
                    for i=1,16 do check(balloons.localTransform[i]==resolved.elements[1].localTransform[i],
                        'balloons inherit mount transform, including mount offset') end
                    local repeated=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id})
                    check(repeated.elements[3].geometry.key==balloons.geometry.key
                        and repeated.elements[3].texture.key==balloons.texture.key
                        and repeated.elements[3].texture.imageData==balloons.texture.imageData,
                        'balloon geometry and recolored ImageData cached across frames')
                else
                    local height=wingHeight(mount)
                    check(phase=='UP' and height<0 or phase=='DOWN' and height>0,
                        'wing-tip geometry matches the authored UP/DOWN references, including legacy A/B mounts')
                end
                if entry.id=='DEFAULT' then riderTextures[pose]=resolved.elements[2].texture.key end
                check(riderTextures[pose]==resolved.elements[2].texture.key,'species selection preserves independent rider palette')
                for _,riderPose in ipairs({'aim','throw'}) do
                    local meshPath='assets/_01_red_mount_'..riderPose..'.lua'
                    local source=dofile(meshPath)
                    local selected=registry.lookupFly(pose,entry.id,visuals,riderPose)
                    check(registry.allowsMesh(meshPath) and selected.parts[2].asset.mesh==meshPath,
                        'mounted Capture resource registered independently of mount phase')
                    local capture=api.resolveMounted(context,{facing='right',pose=pose,mount=entry.id,riderPose=riderPose})
                    check(capture.status=='resolved' and #capture.elements==#resolved.elements,'mounted Capture composite resolves')
                    check(capture.flightPitchScale==resolved.flightPitchScale,'AIM/THROW preserves per-mount pitch metadata')
                    local mountPart,riderPart=capture.elements[1],capture.elements[2]
                    check(mountPart.geometry.key==resolved.elements[1].geometry.key
                        and mountPart.texture.key==resolved.elements[1].texture.key,
                        'rider selection preserves exact mount phase, geometry and palette')
                    if entry.id=='PIKACHU' then
                        check(capture.elements[3].geometry.key==resolved.elements[3].geometry.key
                            and capture.elements[3].texture.key==resolved.elements[3].texture.key,
                            'AIM/THROW preserves balloon phase, geometry and palette')
                    end
                    local authored=#riderPart.geometry.vertices==#source.vertices
                    for i,v in ipairs(source.vertices) do
                        for k=1,3 do authored=authored and riderPart.geometry.vertices[i][k]==v[k] end
                    end
                    for i,index in ipairs(source.indices) do authored=authored and riderPart.geometry.indices[i]==index end
                    check(authored,'actual new rider geometry and winding remain unreflected')
                    for part=1,#resolved.elements do for i=1,16 do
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
        check(pikachuListed,'Pikachu available through public FLY list in '..game)
        check(context.data.pokemon.PIKACHU.id=='PIKACHU' and context.data.pokemon.PIKACHU.dex==25,
            'Pikachu uses native species identity 025')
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
    -- Artistic palette uses the same native display-mode conversion as species.
    do
        local api,owner=setup('red',false)
        local oldMode,oldRamp=FX.mode,FX.customRamp
        local reference={{255,240,154},{150,201,224},{86,142,170},{38,50,56}}
        for i=1,4 do for c=1,3 do
            check(tuning.palettes.pikachu_balloons[i][c]==reference[i][c],'approved initial artistic ramp, RGB 0..255')
        end end
        for _,mode in ipairs({'redpp','gbc','ogred','og','og_inv','classic','gbc_inv','custom'}) do
            FX.mode=mode=='custom' and 'gbc' or mode
            FX.customRamp=mode=='custom' and FX.CLASSIC or nil
            local value=api.resolveMounted(context,{facing='down',pose='idle',mount='PIKACHU'})
            check(value.status=='resolved' and #value.elements==4,'four-part Pikachu under '..mode)
            if mode=='redpp' then
                check(value.elements[1].texture.key~=value.elements[2].texture.key
                    and value.elements[3].texture.key~=value.elements[1].texture.key
                    and value.elements[3].texture.key~=value.elements[2].texture.key,'three distinct resolved color textures')
            end
            local expected=FX.effectiveColors(tuning.palettes.pikachu_balloons)
            for i,pixel in ipairs(fixture.pixels) do
                local shade=pixel[1]>.83 and 1 or pixel[1]>.5 and 2 or pixel[1]>.17 and 3 or 4
                local r,g,b,a=value.elements[3].texture.imageData:getPixel((i-1)%fixture.width,math.floor((i-1)/fixture.width))
                check(a==pixel[4] and (a==0 or (math.abs(r-expected[shade][1]/255)<1e-10
                    and math.abs(g-expected[shade][2]/255)<1e-10 and math.abs(b-expected[shade][3]/255)<1e-10)),
                    'balloon RGBA follows effectiveColors exactly under '..mode)
            end
        end
        FX.mode,FX.customRamp=oldMode,oldRamp
        local previousMounts,previousAnim=context.mounts,context.state.flyAnim
        context.mounts={fly='PIKACHU'}
        for _,t in ipairs({0,3}) do
            context.state.flyAnim={phase='flap',t=t}
            local value=api.resolveFly(context)
            check(value.status=='resolved' and #value.elements==4,'native FLY CPU path includes balloons and hat')
            local path='assets/pkmn_025_pikachu_christmasshat_fly_'..(t==0 and 'up' or 'down')..'.lua'
            local hat=dofile(path)
            check(#value.elements[4].geometry.vertices==#hat.vertices,'native FLY alternates hat with mount')
            for i=1,16 do check(value.elements[4].localTransform[i]==value.elements[1].localTransform[i],
                'native FLY hat inherits complete trajectory and yaw') end
            for i=1,16 do check(value.elements[3].localTransform[i]==value.elements[1].localTransform[i],
                'native FLY balloons follow full trajectory and mount transform') end
        end
        context.mounts,context.state.flyAnim=previousMounts,previousAnim
        owner:releaseAll()
    end
    -- Respect the user's current Outline switch. With routing enabled, missing
    -- variants fall back to originals; disabled routing uses originals directly.
    local api,owner,reads,mod=setup('red',false)
    local outlineEnabled=mod:read('character_runtime.lua'):match('local USE_OUTLINE_UV_BATCH = true')~=nil
    local infos={}
    function mod:info(path)
        infos[path]=true
        local file=io.open(path,'rb')
        if file then file:close();return {type='file'} end
    end
    for _,pose in ipairs({'idle','walk'}) do
        local phase=pose=='idle' and 'up' or 'down'
        local resolved=api.resolveMounted(context,{facing='down',pose=pose,mount='PIKACHU'})
        check(resolved.status=='resolved','Pikachu resolves with current Outline routing')
        for index,path in ipairs({'assets/pkmn_025_pikachu_fly_'..phase..'.lua',
            'assets/_01_red_mountpikachu_'..phase..'.lua',
            'assets/pkmn_025_pikachu_balloons_'..phase..'.lua',
            'assets/pkmn_025_pikachu_christmasshat_fly_'..phase..'.lua'}) do
            local variant='variants/outline_uv_batch/'..path
            check((infos[variant] or not outlineEnabled) and reads[path]==1 and not reads[variant],
                'current Outline configuration loads original '..path)
            local source=dofile(path)
            local geometry=resolved.elements[index].geometry
            local same=#source.vertices==#geometry.vertices and #source.indices==#geometry.indices
            for i,v in ipairs(source.vertices) do for k=1,6 do
                same=same and v[k]==geometry.vertices[i][k]
            end end
            for i,value in ipairs(source.indices) do same=same and value==geometry.indices[i] end
            check(same,'authored positions/UV/shades/winding survive actual Outline fallback')
            local m=resolved.elements[index].localTransform
            check(m[4]==0 and m[8]==0 and m[12]==0,'Pikachu uses neutral authored seat offsets')
        end
    end
    owner:releaseAll()
    -- One seasonal switch controls companion and mount decoration together.
    version.configure('yellow')
    local registry=assert(loadfile('character_registry.lua'))(tuning,version)
    for _,frame in ipairs({0,3}) do
        local companion=registry.lookup('SPRITE_PIKACHU',frame,false,'down',{isPlayer=false})
        check(companion.christmasHat.asset.mesh=='assets/pkmn_025_pikachu_christmasshat_'..
            (frame==0 and 'idle' or 'walk')..'.lua','existing companion IDLE/WALK association preserved')
    end
    registry.pikachu_christmas_hat=nil
    for _,pose in ipairs({'idle','walk'}) do
        local definition=registry.lookupFly(pose,'PIKACHU',visuals)
        check(not definition.christmasHat and definition.balloons and #definition.parts==2,
            'seasonal removal preserves mount, rider and balloons')
        check(not registry.lookup('SPRITE_PIKACHU',pose=='idle' and 0 or 3,false,'down',
            {isPlayer=false}).christmasHat,'same seasonal removal applies to companion')
    end
end
