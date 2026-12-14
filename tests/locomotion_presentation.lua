-- Invoked by the existing native core runner with --locomotion. Real native
-- Player poses and OWC CPU resources; no renderer or game is initialized.
return function(api,actor,state,context,check)
  local Spatial=dofile('../porygonal-overworld-environment/environment/spatial_transform.lua')
  local function near(a,b) return math.abs(a-b)<1e-9 end
  actor.surfSprite={def={id='SPRITE_SEEL',frames=6,walker=true},seed='surf'}
  actor.bikeSprite={def={id='PLAYER_BIKE',image='player_bike.png',frames=6,walker=true},seed='bike'}
  local function point(m,v)
    return {m[1]*v[1]+m[2]*v[2]+m[3]*v[3]+m[4],m[5]*v[1]+m[6]*v[2]+m[7]*v[3]+m[8],
      m[9]*v[1]+m[10]*v[2]+m[11]*v[3]+m[12]}
  end
  for _,mode in ipairs({'WALK','BICYCLE','SURF'}) do
    actor.onBike=mode=='BICYCLE';actor.surfing=mode=='SURF'
    actor.moving=true;actor.animClock=4
    local feet={}
    for _,flip in ipairs({false,true}) do
      actor.animClock=flip and 20 or 4
      for _,facing in ipairs({'down','right','up','left'}) do
        actor.facing=facing
        local value=api.resolveCharacter(actor,context)
        check(value.status=='resolved',mode..' real CPU representation')
        local reference=({down=0,right=math.pi/2,up=math.pi,left=-math.pi/2})[facing]
        check(near(value.locomotionReferenceYaw,reference),'explicit backward compatible reference yaw')
        for _,yaw in ipairs({math.pi/4,.387}) do
          local placed=Spatial.orient(value,yaw,0,value.locomotionReferenceYaw)
          for k,part in ipairs(placed.elements) do
            local original=value.elements[k]
            check(part.geometry==original.geometry and part.texture==original.texture,'native local mirror, corrected indices, palette retained')
            local p=point(original.localTransform,original.geometry.vertices[1])
            local q=point(part.localTransform,part.geometry.vertices[1])
            local d=yaw-reference;local c,s=math.cos(d),math.sin(d)
            check(near(q[1],c*p[1]+s*p[3]) and near(q[2],p[2]) and near(q[3],-s*p[1]+c*p[3]),
              'spatial yaw follows resolved geometry and artistic offset')
          end
        end
        if facing=='down' then feet[flip and 2 or 1]=value.elements end
      end
    end
    for k,a in ipairs(feet[1]) do
      local b=feet[2][k]
      check(a.geometry.key~=b.geometry.key,mode..' retains alternating gait reflections')
      local v,w=a.geometry.vertices[1],b.geometry.vertices[1]
      check(near(v[1],-w[1]) and near(v[2],w[2]) and near(v[3],w[3]),'gait remains a local reflection, never replaced by yaw')
      check(a.geometry.indices[2]==b.geometry.indices[3] and a.geometry.indices[3]==b.geometry.indices[2],
        'reflected winding remains OWC owned')
    end
    actor.onBike=false;actor.surfing=false
  end
  for _,spec in ipairs({{'ECO_CAPTURE_RED_AIM','assets/_01_red_aim.lua'},
    {'ECO_CAPTURE_RED_THROW','assets/_01_red_throw.lua'},
    {'ECO_SUMMON_BALL_RAISE','assets/_01_red_ball_raise.lua'}}) do
    local token={spriteId=spec[1],sprite={def={id=spec[1],frames=1},cellFrames={}},
      isActive=function() return true end}
    actor.appearanceOverride=token
    local mesh=dofile(spec[2])
    for _,facing in ipairs({'down','right','up','left'}) do
      actor.facing=facing
      local value=api.resolveCharacter(actor,context)
      check(value.status=='resolved' and value.locomotionReferenceYaw==nil,'Capture / BALL_RAISE excluded from locomotion yaw')
      local v,w=value.elements[1].geometry.vertices[1],mesh.vertices[1]
      check(v[1]==w[1] and v[2]==w[2] and v[3]==w[3],'anatomical right hand stays unreflected')
      check(value.elements[1].geometry.indices[2]==mesh.indices[2],'special pose winding unchanged')
    end
    actor.appearanceOverride=nil
  end
end
