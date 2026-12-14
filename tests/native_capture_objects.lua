-- Real Ecosystem receipt and native PresentationObject methods; borrowed CPU data only.
return function(api,mod,check,context,version)
    local Object=require('src.world.PresentationObject')
    local Sprite=require('src.render.SpriteRenderer')
    local Ball=dofile('../porygonal-ecosystem/ecosystem/ball_identity.lua')
    local palettes=dofile('../porygonal-ecosystem/palettes/ball_palettes.lua')
    local Runtime=dofile('../porygonal-ecosystem/ecosystem/capture_runtime.lua')
    local Presentation=dofile('../porygonal-ecosystem/ecosystem/capture_presentation.lua')
    local registry=dofile('ecosystem_registry.lua')
    local state=context.state
    local serial=0
    state.presentations={TEST={}}
    local world={current=function() return {mapId='TEST',x=2,y=3,facing=state.player.facing} end,
        playerPhysicalPosition=function() return {x=2,y=3} end,overworld=function() return state end}
    local mode=Runtime.attach({world=world,events={on=function() end},hooks={wrap=function() end},
        content={sprites={register=function() end}},assets={path=function(_,p) return p end}},
        {BallIdentity=Ball,BallPalettes=palettes,CapturePresentation=Presentation,
        CaptureMode={new=function(config) return {config=config,isActive=function() return true end} end}})
    mode.mapId='TEST'
    mod.find=function(id)
        check(id=='porygonal_ecosystem','exact Ecosystem service')
        return {exports={captureBallVisualData=function(...) return mode:captureBallVisualData(...) end}}
    end
    local function object(layers)
        serial=serial+1
        local sprite=setmetatable({def={id='SPRITE_POKE_BALL',frames=1},seed='ball',
            frameCount=3,frameWidth=16,frameHeight=16,anchorX=8,anchorY=16,frames={}}, {__index=Sprite})
        local value=Object.new({},'TEST',{x=2,y=3},'porygonal_ecosystem_presentation_'..serial,
            serial,{sprite=sprite,layers=layers})
        state.presentations.TEST={value}
        return value
    end
    local function resolved(value)
        local result=api.resolveCapturePresentation(value,context)
        check(result.status=='resolved' and #result.elements==1,'one native prop: '..result.status..'/'..tostring(result.reason))
        return result,result.elements[1]
    end
    local keys={}
    for _,ballType in ipairs(Ball.order) do
        local identity=Ball.resolve(ballType,palettes)
        local value=object()
        local handle={id=value.id,presentation=value,ow=state}
        mode.state='AIMING'
        mode.config.presentation.heldBall=handle
        mode.config.presentation.ballIdentity=identity
        for _,facing in ipairs({'down','up','left','right'}) do
            state.player.facing=facing
            value:setVisualElevation(0.5)
            local held,element=resolved(value)
            check(held.nativeOrigin.lift==8 and held.anchorOffset.z==12,'held uses native elevation and frame anchor')
            local h=dofile('character_tuning.lua').capture.ball_anchor
            local hand=({down={h.x,h.z},right={h.z,-h.x},up={-h.x,-h.z},left={-h.z,h.x}})[facing]
            local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
            for _,vertex in ipairs(element.geometry.vertices) do
                for i=1,3 do lo[i]=math.min(lo[i],vertex[i]);hi[i]=math.max(hi[i],vertex[i]) end
            end
            local center={(lo[1]+hi[1])/2,(lo[2]+hi[2])/2,(lo[3]+hi[3])/2}
            local x,z=value.px,value.py
            check(math.abs(held.nativeOrigin.lift+element.localTransform[8]+center[2]-h.y)<1e-9
                and math.abs(x+held.anchorOffset.x+element.localTransform[4]+center[1]-state.player.px-8-hand[1])<1e-9
                and math.abs(z+held.anchorOffset.z+element.localTransform[12]+center[3]-state.player.py-8-hand[2])<1e-9,
                'actual held Ball center follows the measured right-hand anchor')
            check(math.abs(center[1]-0.1106535)<1e-6 and math.abs(center[2])<1e-6
                and math.abs(center[3]+0.0000005)<1e-6,'Ball origin is distinct from its geometric bounds center')
            context.camera={yaw=1.2,pitch=0.3,zoom=0.8}
            local _,again=resolved(value)
            check(again.localTransform[4]==element.localTransform[4] and again.localTransform[12]==element.localTransform[12]
                and value.px==x and value.py==z,'camera leaves hand attachment and native Ball position unchanged')
            context.camera=nil
        end
        mode.config.presentation.heldBall=nil
        value:setVisualElevation(0)
        mode.state='THROWING'; mode.projectile=handle; mode.launchedBall=identity
        local initial,part=resolved(value)
        keys[ballType]=part.texture.key
        check(initial.nativeOrigin.x==32 and initial.nativeOrigin.z==48
            and initial.anchorOffset.x==8 and initial.anchorOffset.z==12,'projectile historical native frame center')
        check(part.localTransform[8]==8,'native frame vertical center')
        value:setPosition(3,3); value:setVisualElevation(0.75)
        local moved,rolled=resolved(value)
        check(moved.nativeOrigin.x==48 and moved.nativeOrigin.lift==12,'Ecosystem position and elevation once')
        check(math.abs(rolled.localTransform[1]-math.cos(-16/3.097192))<1e-10,'historical projectile roll')
        context.time=context.time+100
        local _,paused=resolved(value)
        for i=1,16 do check(paused.localTransform[i]==rolled.localTransform[i],'no independent animation clock') end
        check(paused.geometry.key==part.geometry.key and paused.texture.key==part.texture.key,'resource reuse while moving')
        local shake=object()
        mode.state='WIGGLING'; mode.wiggles={ball={id=shake.id,presentation=shake,ow=state}}
        check(api.resolveCapturePresentation(value,context).reason=='capture_removed','retired projectile omitted')
        for _,frame in ipairs({0,1,2}) do
            shake:setFrame(frame)
            local ground,element=resolved(shake)
            check(ground.anchorOffset.z==8 and ground.nativeOrigin.lift==0,'ground centered separately')
            local minY=math.huge
            for _,vertex in ipairs(element.geometry.vertices) do
                minY=math.min(minY,element.localTransform[5]*vertex[1]+element.localTransform[6]*vertex[2]+element.localTransform[8])
            end
            check(math.abs(minY)<1e-9,'historical tilted support stays on terrain')
            check(element.texture.key==part.texture.key,'type palette preserved across phases')
        end
        mode.state='SUCCESS'; local _,success=resolved(shake)
        check(success.localTransform[4]==1,'success retains final right pose')
        mode.cleanupPending=true
        check(api.resolveCapturePresentation(shake,context).status=='unsupported','cleanup rejects stale receipt')
        mode.cleanupPending=nil
        shake.visible=false
        check(api.resolveCapturePresentation(shake,context).status=='hidden','native prop visibility')
        shake.visible=true; shake.destroyed=true
        check(api.resolveCapturePresentation(shake,context).status=='hidden','destroyed prop hidden')
    end
    for i=1,#Ball.order do for j=i+1,#Ball.order do
        check(keys[Ball.order[i]]~=keys[Ball.order[j]],'four distinct Ball palette resources')
    end end
    -- Real native props + real ThrowController + real public visual snapshot.
    local Throw=dofile('../porygonal-ecosystem/ecosystem/throw_controller.lua')
    local function worldCenter(result)
        local e=result.elements[1]
        local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
        for _,v in ipairs(e.geometry.vertices) do
            for i=1,3 do lo[i]=math.min(lo[i],v[i]);hi[i]=math.max(hi[i],v[i]) end
        end
        local p={(lo[1]+hi[1])/2,(lo[2]+hi[2])/2,(lo[3]+hi[3])/2}
        local m,o,a=e.localTransform,result.nativeOrigin,result.anchorOffset
        return {o.x+a.x+m[1]*p[1]+m[2]*p[2]+m[3]*p[3]+m[4],
            o.lift+a.y+m[5]*p[1]+m[6]*p[2]+m[7]*p[3]+m[8],
            o.z+a.z+m[9]*p[1]+m[10]*p[2]+m[11]*p[3]+m[12]}
    end
    for _,kind in ipairs(Ball.order) do
        for _,direction in ipairs({'down','up','left','right','NE','SE','SW','NW'}) do
            local vector=({down={0,1},up={0,-1},left={-1,0},right={1,0},
                NE={1,-1},SE={1,1},SW={-1,1},NW={-1,-1}})[direction]
            local facing=Presentation.facingFor({x=0,y=0},{x=vector[1],y=vector[2]})
            local identity=Ball.resolve(kind,palettes)
            state.player.facing=facing
            mode.config.presentation.facing=facing
            mode.config.presentation.visualFacing=direction
            mode.config.presentation.ballIdentity=identity
            local held=object()
            local offsets=Presentation.defaults[facing]
            held:setPosition((state.player.px+offsets.xPx)/16,(state.player.py+offsets.yPx)/16)
            held:setVisualElevation(offsets.elevationPx/16)
            mode.state='AIMING'; mode.config.presentation.heldBall={id=held.id,presentation=held,ow=state}
            local last=worldCenter(resolved(held))
            local hand=dofile('character_tuning.lua').capture.ball_anchor
            local angle=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2,
                NE=3*math.pi/4,SE=math.pi/4,SW=-math.pi/4,NW=-3*math.pi/4})[direction]
            local c,s=math.cos(angle),math.sin(angle)
            check(math.abs(last[1]-state.player.px-8-c*hand.x-s*hand.z)<1e-9
                and math.abs(last[2]-hand.y)<1e-9
                and math.abs(last[3]-state.player.py-8+s*hand.x-c*hand.z)<1e-9,
                'Ball anchor uses exactly the body facing rotation: '..direction)
            local projectile=object()
            local start={x=state.player.px/16,y=state.player.py/16}
            local throw=assert(Throw.new(start,{x=start.x+2,y=start.y-1},projectile,
                {duration=1,startElevation=0.35,arcHeight=1.5}))
            mode.config.presentation.heldBall=nil
            mode.state='THROWING';mode.projectile={id=projectile.id,presentation=projectile,ow=state}
            mode.launchedBall=identity;mode.throw=throw
            local receipt=assert(mode:captureBallVisualData('TEST',projectile.id,projectile))
            check(receipt.launch.progress==0 and receipt.launch.startElevation==0.35
                and receipt.launch.facing==facing and receipt.visualFacing==direction,
                'public launch snapshot separates native and visual facing')
            receipt.launch.startPosition.x=-999;receipt.launch.progress=1;receipt.launch.startElevation=0
            check(throw.startPosition.x==start.x and throw.startElevation==0.35
                and mode:captureBallVisualData('TEST',projectile.id,projectile).launch.progress==0,
                'nested launch snapshot cannot mutate simulation or another view')
            local first=worldCenter(resolved(projectile))
            for i=1,3 do check(math.abs(first[i]-last[i])<1e-9,'HOLD/release center continuous: '..kind..'/'..direction) end
            local initialShift
            for _,dt in ipairs({0,0.5,0.5}) do
                throw:update(dt)
                local result,element=resolved(projectile)
                local observed=worldCenter(result)
                local logical=throw:positionAt(throw.elapsed/throw.duration)
                check(projectile.px==logical.x*16 and projectile.py==logical.y*16
                    and projectile.visualElevation==throw:elevationAt(throw.elapsed/throw.duration),
                    'visual raccord never changes logical position/elevation')
                mode.throw=nil -- Old provider receipt: exact legacy visual reference.
                local legacy=worldCenter(resolved(projectile))
                mode.throw=throw
                initialShift=initialShift or {observed[1]-legacy[1],observed[2]-legacy[2],observed[3]-legacy[3]}
                for i=1,3 do check(math.abs(observed[i]-legacy[i]-(1-throw.elapsed)*initialShift[i])<1e-9,
                    'release offset fades with native progress and is zero at impact') end
                context.camera={yaw=2,pitch=0.7,zoom=0.5}
                local _,again=resolved(projectile)
                for i=1,16 do check(again.localTransform[i]==element.localTransform[i],'camera cannot advance release raccord') end
                context.camera=nil
            end
            -- A zero-distance throw still has a release sample before completion.
            mode.throw=assert(Throw.new(start,start,projectile,{speed=1,startElevation=0.35}))
            local release=worldCenter(resolved(projectile))
            for i=1,3 do check(math.abs(release[i]-last[i])<1e-9,'zero-distance release retains the hand anchor') end
            mode.throw:update(0)
            check(mode:captureBallVisualData('TEST',projectile.id,projectile).launch.progress==1,
                'zero-distance completed throw has no residual release offset')
            mode.throw=nil
        end
    end
    mode.config.presentation.visualFacing=nil
    for _,mounted in ipairs({'SURF','FLY'}) do
        local tuning=dofile('character_tuning.lua')
        local oldMounts=context.mounts
        context.mounts={fly='CHARIZARD'}
        local seat=tuning.mounts[mounted=='SURF' and 'seel' or 'charizard']
        local hand=tuning.capture.mounted_ball_anchor
        mode.mounted=mounted
        state.player.facing='up'
        mode.config.presentation.facing='up';mode.config.presentation.visualFacing='NE'
        local identity=Ball.resolve('POKE_BALL',palettes)
        mode.config.presentation.ballIdentity=identity
        local held=object()
        held:setPosition(state.player.px/16,state.player.py/16)
        held:setVisualElevation(0.5)
        mode.state='AIMING';mode.config.presentation.heldBall={id=held.id,presentation=held,ow=state}
        local heldResult=resolved(held)
        local attachment=heldResult.riderAttachment
        check(attachment and attachment.anchor.x==hand.x and attachment.anchor.y==hand.y
            and attachment.anchor.z==hand.z,'mounted attachment is rider-local, without duplicated seat offsets')
        local last=worldCenter(heldResult)
        local angle=3*math.pi/4;local c,s=math.cos(angle),math.sin(angle)
        local hx=hand.x+seat.mount_offset.x+seat.rider_offset.x
        local hy=hand.y+seat.mount_offset.y+seat.rider_offset.y
        local hz=hand.z+seat.mount_offset.z+seat.rider_offset.z
        check(math.abs(last[1]-state.player.px-8-c*hx-s*hz)<1e-9
            and math.abs(last[2]-hy)<1e-9 and math.abs(last[3]-state.player.py-8+s*hx-c*hz)<1e-9,
            'mounted Ball includes actual seat offsets and common composite rotation: '..mounted)
        local projectile=object()
        local start={x=state.player.px/16,y=state.player.py/16}
        mode.throw=assert(Throw.new(start,{x=start.x+1,y=start.y-1},projectile,{duration=1,startElevation=0.35}))
        mode.projectile={id=projectile.id,presentation=projectile,ow=state};mode.launchedBall=identity;mode.state='THROWING'
        local projectileResult=resolved(projectile)
        check(not projectileResult.riderAttachment and projectileResult.projectileAttachment
            and projectileResult.projectileAttachment.localTransform[4]==0
            and projectileResult.projectileAttachment.localTransform[8]==8,
            'projectile exposes raw frame/roll transform for detached world composition')
        local first=worldCenter(projectileResult)
        for i=1,3 do check(math.abs(first[i]-last[i])<1e-9,'mounted HOLD/THROW continuity: '..mounted) end
        mode.throw:update(1)
        local _,finish=resolved(projectile)
        check(finish.localTransform[4]==0 and finish.localTransform[8]==8 and finish.localTransform[12]==0,
            'mounted release correction is zero at the end of the throw')
        mode.throw=nil;mode.mounted=nil;context.mounts=oldMounts
    end
    mode.config.presentation.visualFacing=nil
    do
        local ball=object()
        ball:setPosition(state.player.px/16,state.player.py/16)
        ball:setVisualElevation(0.5)
        local oldFind=mod.find
        local facing='down'
        local identity=Ball.resolve('POKE_BALL',palettes)
        mod.find=function() return {exports={summonVisualData=function(mapId,id,observed)
            if observed==ball then return {mapId=mapId,presentationId=id,role='held',
                ballType='POKE_BALL',colors=palettes[identity.palette],facing=facing} end
        end}} end
        local anchor=dofile('character_tuning.lua').summon_ball_anchor
        for _,direction in ipairs({'down','up','left','right'}) do
            facing=direction
            local result=resolved(ball)
            check(not result.riderAttachment,'SUMMON keeps its dedicated artistic anchor')
            local center=worldCenter(result)
            local smoke=api.resolveSummonAnchor(direction)
            check(math.abs(center[1]-state.player.px-8-smoke.x)<1e-9
                and math.abs(center[2]-smoke.y)<1e-9
                and math.abs(center[3]-state.player.py-8-smoke.z)<1e-9,
                'SUMMON Ball disappearance center equals the smoke anchor for '..direction)
            check(smoke.y==anchor.y,'SUMMON height remains the user setting')
        end
        mod.find=oldFind
    end
    local layers={}
    for i,id in ipairs({'ECO_AIM_BACK','ECO_AIM_FRONT'}) do
        layers[i]={spriteId=id,phase=i==1 and 'beforeActors' or 'afterActors',index=i,
            sprite={def={id=id,paletteSource='ROM:SpriteSheetPointerTable[0]'},seed='aim'}}
    end
    local aim=object(layers)
    aim:setPosition(3.5,4.25); aim:setVisualElevation(0.5)
    local cursor,part=resolved(aim)
    check(cursor.nativeOrigin.x==56 and cursor.nativeOrigin.z==68 and cursor.nativeOrigin.lift==8
        and cursor.anchorOffset.z==8 and part.localTransform[8]==registry.lookupCaptureAim().offsetY,'aim uses exact historical anchor and calibration')
    local source=context.sourceMap
    context.sourceMap={id='OTHER'}
    check(api.resolveCapturePresentation(aim,context).status=='unsupported','wrong source map rejected')
    context.sourceMap=source
    layers[2].spriteId='FOREIGN'
    check(api.resolveCapturePresentation(aim,context).status=='unsupported','foreign aim appearance rejected')
    layers[2].spriteId='ECO_AIM_FRONT'
    state.presentations.TEST={}
    check(api.resolveCapturePresentation(aim,context).reason=='capture_removed','aim removal has no residual elements')
    check(api.resolveCapturePresentation(nil,context).reason=='invalid_input','invalid object rejected')
    state.presentations=nil
end
