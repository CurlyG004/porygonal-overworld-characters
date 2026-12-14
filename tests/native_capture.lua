-- Selected by run_native_character_core.py --capture. No game/GPU is launched.
return function(setup, check, actor, context)
    local Capture = dofile('../porygonal-ecosystem/ecosystem/capture_presentation.lua')
    local FX = require('src.render.PaletteFX')
    local registry = dofile('ecosystem_registry.lua')
    for _, version in ipairs({'red','blue','yellow'}) do
        local api, owner, reads, mod = setup(version, false)
        FX.mode='gbc'
        -- Exercise active outline routing and its per-resource fallback.
        mod.info=function(_,path)
            -- PAK fixture covers the original archive; exercise batch Lua props.
            if not path:match('%.lua$') then return nil end
            local f=io.open(path,'rb'); if f then f:close(); return true end
        end
        local base=api.resolveCharacter(actor,context)
        check(base.status=='resolved','ordinary Red before capture: '..base.status..'/'..tostring(base.reason))
        local definitions={}
        local world={}
        function world:current() return {mapId='TEST',x=actor.px/16,y=actor.py/16,facing=actor.facing} end
        function world:setPlayerFacing(facing) actor.facing=facing; return true end
        function world:acquirePlayerAppearanceOverride(id)
            local token={}
            function token:isActive() return not self.released end
            function token:setAppearance(nextId)
                self.spriteId=nextId
                self.sprite={def=assert(definitions[nextId]),cellFrames={},seed='player'}
                return true
            end
            function token:release() self.released=true; return true end
            token:setAppearance(id); actor.appearanceOverride=token
            return token
        end
        function world:createPresentation(_,spec)
            local ball={spec=spec}
            function ball:setPosition(x,y) self.x,self.y=x,y; return true end
            function ball:setVisualElevation(y) self.elevation=y; return true end
            function ball:destroy() self.destroyed=true; return true end
            return ball
        end
        local presentation=Capture.new({world=world,assets={path=function(_,p) return p end},
            content={sprites={register=function(_,id,def) definitions[id]=def end}}},nil,
            {sprite='BALL',colors=context.mapColors})
        for _,direction in ipairs({'down','up','left','right','NE','SE','SW','NW'}) do
            local vector=({down={0,1},up={0,-1},left={-1,0},right={1,0},
                NE={1,-1},SE={1,1},SW={-1,1},NW={-1,-1}})[direction]
            local facing=Capture.facingFor({x=0,y=0},{x=vector[1],y=vector[2]})
            check(presentation:begin('TEST',{}, {x=actor.px/16+vector[1],y=actor.py/16+vector[2]}),'enter aim')
            local held=presentation.heldBall
            for _, phase in ipairs({'aim','throw'}) do
                if phase=='throw' then
                    check(presentation:beginThrow() and held.destroyed and not presentation.heldBall,'held removed before throw')
                end
                local token=actor.appearanceOverride
                local replacement=registry.lookupPlayerAppearance(token.spriteId,facing=='right',facing,true)
                local selected='variants/outline_uv_batch/'..replacement.asset.mesh
                local f=io.open(selected,'rb'); if f then f:close() else selected=replacement.asset.mesh end
                local mesh=dofile(selected)
                local value=api.resolveCharacter(actor,context)
                check(value.status=='resolved' and #value.elements==1,'one Red for '..phase..' '..facing)
                local element=value.elements[1]
                check(reads[selected] and #element.geometry.vertices==#mesh.vertices,'actual capture mesh and batch routing')
                local unchanged = replacement.mirror == false
                for i,v in ipairs(mesh.vertices) do
                    for j=1,3 do unchanged=unchanged and element.geometry.vertices[i][j]==v[j] end
                end
                for i,index in ipairs(mesh.indices) do unchanged=unchanged and element.geometry.indices[i]==index end
                check(unchanged, 'actual authored right-handed geometry and winding, never reflected')
                local m=element.localTransform
                local det=m[1]*(m[6]*m[11]-m[7]*m[10])-m[2]*(m[5]*m[11]-m[7]*m[9])
                    +m[3]*(m[5]*m[10]-m[6]*m[9])
                check(math.abs(det-1)<1e-9, 'Capture rotation preserves anatomical handedness')
                local angle=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2,
                    NE=3*math.pi/4,SE=math.pi/4,SW=-math.pi/4,NW=-3*math.pi/4})[direction]
                local expected={math.cos(angle),math.sin(angle)}
                check(math.abs(m[1]-expected[1])<1e-9 and math.abs(m[3]-expected[2])<1e-9,
                    'HOLD and THROW use the same facing rotation')
                context.camera={yaw=2.3,pitch=0.4,zoom=0.6}
                local rotated=api.resolveCharacter(actor,context)
                local stable=rotated.elements[1].geometry.key==element.geometry.key
                for i=1,16 do stable=stable and rotated.elements[1].localTransform[i]==m[i] end
                check(stable, 'camera changes neither Capture pose nor world transform')
                context.camera=nil
                check(element.localTransform[6]==1 and value.nativeOrigin.lift==0,'authored pose without breathing or extra lift')
                local again=api.resolveCharacter(actor,context)
                check(again.elements[1].geometry.key==element.geometry.key and again.elements[1].texture.key==element.texture.key,'stable CPU keys')
                actor.visible=false
                check(api.resolveCharacter(actor,context).status=='hidden','native visibility wins')
                actor.visible=nil
            end
            check(presentation:enterPending(),'release throw pose')
            check(presentation.visualFacing==nil,'pending clears visual orientation')
            check(api.resolveCharacter(actor,context).status=='resolved','normal pose restored in pending')
            presentation:cleanup()
            check(presentation:begin('TEST',{}, {x=actor.px/16,y=actor.py/16+1}),'reenter aim')
            local ball=presentation.heldBall
            presentation:cleanup()
            check(ball.destroyed and not actor:hasAppearanceOverride(),'cancel clears held and appearance')
            check(api.resolveCharacter(actor,context).status=='resolved','normal pose restored after cancel')
        end
        actor.appearanceOverride=nil
        actor.surfSprite={def={id='SPRITE_SEEL',frames=6,walker=true},seed='surf'}
        actor.surfing=true
        for _,pose in ipairs({'aim','throw'}) do
            check(presentation:begin('TEST',{}, {x=actor.px/16+1,y=actor.py/16-1}),'Surf Capture begin')
            if pose=='throw' then check(presentation:beginThrow(),'Surf throw pose') end
            local surf=api.resolveCharacter(actor,context)
            local mesh=dofile('assets/_01_red_mount_'..pose..'.lua')
            check(surf.status=='resolved' and #surf.elements==2,'Surf mount persists during '..pose)
            check(surf.elements[2].geometry.vertices[1][1]==mesh.vertices[1][1]
                and #surf.elements[2].geometry.vertices==#mesh.vertices,'Surf uses unreflected mounted Capture rider')
            presentation:cleanup()
            check(api.resolveCharacter(actor,context).status=='resolved','Surf normal presentation restored')
        end
        actor.surfing=nil
        for _,field in ipairs({'surfing','onBike','fishing'}) do
            actor.surfSprite={def={id='SPRITE_SEEL',frames=6,walker=true},seed='surf'}
            actor.bikeSprite={def={id='SPRITE_RED',image='player_bike.png',frames=6,walker=true},seed='bike'}
            actor[field]=true
            local adjacent=api.resolveCharacter(actor,context)
            check(adjacent.status=='resolved' and #adjacent.elements==(field=='surfing' and 2 or 1),'preserved '..field)
            actor[field]=nil
        end
        for _,direction in ipairs({'NE','NW','SE','SW'}) do
            local diagonal={spriteId='PORYGONAL_DIAGONAL_'..direction..'_walk1',
                sprite={def={frames=1},cellFrames={},seed='player'},isActive=function() return true end}
            actor.appearanceOverride=diagonal
            check(api.resolveCharacter(actor,context).status=='resolved','preserved diagonal appearance '..direction)
        end
        actor.appearanceOverride=nil
        context.state.flyAnim={phase='flap',t=0}
        check(api.resolveCharacter(actor,context).status=='hidden' and api.resolveFly(context).status=='resolved','preserved Fly player masking and composite')
        context.state.flyAnim=nil
        dofile('tests/native_capture_objects.lua')(api,mod,check,context,version)
        check(not reads['renderers/renderer_manager.lua'],'historical integrations remain off')
        owner:releaseAll(); owner:releaseAll()
        check(api.resolveCharacter(actor,context).reason=='core_retired','retired capture facade')
        check(api.resolveCapturePresentation({},context).reason=='core_retired','retired object facade before observation')
    end
end
