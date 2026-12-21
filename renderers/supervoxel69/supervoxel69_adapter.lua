local SuperVoxel69Adapter = {}

SuperVoxel69Adapter.info = {
    adapterVersion = "1.0.0",

    targetMod = {
        id = "supervoxel69",
        name = "SuperVoxel69",
        validatedVersion = "actors api 2",
    },
}


local function actorsApi(mod)

    local sv =
        mod.find(
            "supervoxel69"
        )

    local actors =
        sv
        and sv.exports
        and sv.exports.actors

    if type(actors) ~= "table"
        or (tonumber(actors.api) or 1) < 2
        or type(actors.models) ~= "function"
        or type(actors.newMesh) ~= "function"
        or type(actors.Mat4) ~= "table" then

        return nil
    end

    return actors
end


function SuperVoxel69Adapter.detect(
    mod
)

    return actorsApi(mod) ~= nil
end


function SuperVoxel69Adapter.initialize(
    mod,
    loadLocalModule,
    Registry,
    CharacterRuntime
)

    local actors =
        actorsApi(mod)

    if not actors then

        mod.log:error(
            "SuperVoxel69 actor model API unavailable"
        )

        return false
    end

    if not CharacterRuntime
        or type(CharacterRuntime.getSpritePose) ~= "function"
        or type(CharacterRuntime.loadAsset) ~= "function"
        or type(CharacterRuntime.textureDataFor) ~= "function" then

        mod.log:error(
            "Porygonal CharacterRuntime API unavailable for SuperVoxel69"
        )

        return false
    end


    local Mat4 =
        actors.Mat4

    local PaletteFX =
        require(
            "src.render.PaletteFX"
        )


    local gpuAssetCache =
        setmetatable(
            {},
            {
                __mode = "k"
            }
        )


    local function prepareGpuAsset(
        assetPackage
    )

        local cached =
            gpuAssetCache[
                assetPackage
            ]

        if cached then
            return cached
        end

        local mesh =
            actors.newMesh(
                assetPackage.vertices,
                assetPackage.indices
            )

        local mirroredMesh =
            actors.newMesh(
                assetPackage.mirroredVertices,
                assetPackage.mirroredIndices
            )

        if not mesh
            or not mirroredMesh then

            return nil
        end

        cached = {
            mesh = mesh,
            mirroredMesh = mirroredMesh,
            textures = {}
        }

        gpuAssetCache[
            assetPackage
        ] =
            cached

        return cached
    end


    local function textureFor(
        assetPackage,
        gpuAsset,
        sprite,
        colors
    )

        local imageData,
              textureKey =

            CharacterRuntime.textureDataFor(
                assetPackage,
                sprite,
                colors
            )

        if not imageData then
            return nil
        end

        textureKey =
            textureKey
            or "raw"

        local image =
            gpuAsset.textures[
                textureKey
            ]

        if image then
            return image
        end

        image =
            love.graphics.newImage(
                imageData
            )

        image:setFilter(
            "nearest",
            "nearest"
        )

        gpuAsset.textures[
            textureKey
        ] =
            image

        return image
    end


    local function loadAsset(
        definition,
        sprite,
        colors
    )

        local assetPackage =
            CharacterRuntime.loadAsset(
                definition
            )

        if not assetPackage then
            return nil
        end

        local gpuAsset =
            prepareGpuAsset(
                assetPackage
            )

        if not gpuAsset then
            return nil
        end

        local texture =
            textureFor(
                assetPackage,
                gpuAsset,
                sprite,
                colors
            )

        if not texture then
            return nil
        end

        return gpuAsset,
               texture
    end


    local function facingToYaw(
        facing
    )

        if facing == "left" then
            return math.rad(-90)
        end

        if facing == "up" then
            return math.rad(180)
        end

        if facing == "right" then
            return math.rad(90)
        end

        return 0
    end


    local motion =
        setmetatable(
            {},
            {
                __mode = "k"
            }
        )


    local function isMoving(
        pose
    )

        local key =
            pose.entity

        if type(key) ~= "table" then
            return false
        end

        local last =
            motion[key]

        if not last then

            last = {}

            motion[key] =
                last
        end

        local moving =
            last.x ~= nil
            and (
                (pose.x - last.x) ^ 2
                + (pose.z - last.z) ^ 2
            ) > 0.0001

        if last.time == pose.time then
            moving =
                last.moving
        end

        last.x, last.z, last.time, last.moving =
            pose.x, pose.z, pose.time, moving

        return moving
    end


    local function idlePhase(
        entity
    )

        local text =
            tostring(
                type(entity) == "table"
                and (
                    entity.id
                    or (entity.def and entity.def.name)
                )
                or entity
                or ""
            )

        local number =
            tonumber(
                string.match(
                    text,
                    "(%d+)%D*$"
                )
            )

        if number then
            return 1.0 + (number * 0.61803398875) % 1
        end

        local hash = 17

        for i = 1, #text do
            hash = (hash * 131 + string.byte(text, i)) % 104729
        end

        return 1.0 + hash / 104729
    end


    local function idleScale(
        model,
        pose,
        replacement
    )

        local cfg =
            Registry.idle_animation
            or {}

        if cfg.enabled == false
            or replacement.idle_animation == false
            or replacement.type == "composite"
            or isMoving(pose) then

            return model
        end

        local breath =
            (
                math.sin(
                    (pose.time + idlePhase(pose.entity))
                    * (cfg.speed or 1.15)
                    * math.pi
                    * 2
                )
                + 1
            )
            * 0.5

        local sxz =
            1 - breath * (cfg.scale_xz or 0.003)

        return Mat4.mul(
            model,
            Mat4.scale(
                sxz,
                1 + breath * (cfg.scale_y or 0.012),
                sxz
            )
        )
    end


    local function offsetModel(
        base,
        ...
    )

        local x, y, z = 0, 0, 0

        for i = 1, select("#", ...) do

            local o =
                select(i, ...)
                or {}

            x = x + (o.x or 0)
            y = y + (o.y or 0)
            z = z + (o.z or 0)
        end

        return Mat4.mul(
            base,
            Mat4.translate(
                x,
                y,
                z
            )
        )
    end


    local flyState = {
        mode = "normal",
        startedAt = 0,
        landingAt = 0,
        map = nil,
        px = 0,
        py = 0,
        ground = 0,
        sprite = nil,
        colors = nil
    }


    local HIDDEN = {
        hide = true
    }


    local function modelsFor(
        pose
    )

        if pose.gen ~= 1
            or not pose.sprite
            or not pose.def then

            return nil
        end

        if pose.isPlayer
            and flyState.mode ~= "normal" then

            return HIDDEN
        end

        local spriteId,
              frame,
              mirror =

            CharacterRuntime.getSpritePose(
                pose.sprite,
                pose.facing,
                pose.phase,
                pose.flip
            )

        local entity =
            pose.entity

        local replacement =
            Registry.lookup(
                spriteId,
                frame,
                mirror,
                pose.facing,
                {
                    isPlayer =
                        pose.isPlayer,

                    fishing =
                        pose.isPlayer
                        and type(entity) == "table"
                        and entity.fishing
                        and true
                        or false,

                    spriteDef =
                        pose.def,

                    spriteImage =
                        pose.def.image
                }
            )

        if not replacement then
            return nil
        end

        local colors =
            not PaletteFX.usesGbcPack()
            and pose.colors
            or nil

        local base =
            Mat4.mul(
                Mat4.translate(
                    pose.x,
                    pose.y,
                    pose.z
                ),
                Mat4.rotateY(
                    facingToYaw(
                        replacement.facing
                        or pose.facing
                    )
                )
            )

        base =
            idleScale(
                base,
                pose,
                replacement
            )

        if replacement.type == "composite"
            and replacement.parts then

            local floating =
                replacement.floating_offset

            local mountModel =
                offsetModel(
                    base,
                    floating
                )

            local riderModel =
                offsetModel(
                    base,
                    floating,
                    replacement.rider_offset
                )

            local draws = {}

            for _, part in ipairs(
                replacement.parts
            ) do

                local gpu,
                      texture =
                    loadAsset(
                        part.asset,
                        pose.sprite,
                        colors
                    )

                if not gpu then
                    return nil
                end

                draws[#draws + 1] = {
                    mesh =
                        part.mirror
                        and gpu.mirroredMesh
                        or gpu.mesh,

                    texture = texture,

                    model =
                        part.role == "rider"
                        and riderModel
                        or mountModel
                }
            end

            return draws
        end

        if not replacement.asset then
            return nil
        end

        local gpu,
              texture =
            loadAsset(
                replacement.asset,
                pose.sprite,
                colors
            )

        if not gpu then
            return nil
        end

        return {
            {
                mesh =
                    replacement.mirror
                    and gpu.mirroredMesh
                    or gpu.mesh,

                texture = texture,

                model = base
            },

            rod =
                pose.isPlayer
                and type(entity) == "table"
                and entity.fishing
                and true
                or false
        }
    end


    local function flyConfig()
        return Registry.fly_animation
            or {}
    end


    local function flyTransform(
        now
    )

        local cfg = flyConfig()

        local takeoff = cfg.takeoff or 0.50
        local departure = math.max(cfg.departure_duration or 0.55, 0.001)
        local distance = cfg.departure_distance or 64
        local height = cfg.departure_height or 28
        local offscreen = math.max(cfg.offscreen or 0, 0)
        local back = math.max(cfg.return_duration or 0.55, 0.001)
        local backDistance = cfg.return_distance or distance
        local backHeight = cfg.return_height or 45
        local landing = math.max(cfg.landing_duration or 0.80, 0.001)
        local landDistance = cfg.landing_distance or distance
        local landHeight = cfg.landing_height or height
        local settle = math.max(cfg.settle or 0.18, 0)

        if flyState.mode == "departure" then

            local t = now - flyState.startedAt

            if t < takeoff then
                return 0, 0, math.rad(90)
            end

            t = t - takeoff

            if t < departure then
                local k = t / departure
                return distance * k, height * k, math.rad(90)
            end

            t = t - departure

            if t < offscreen then
                return distance, height, math.rad(90)
            end

            t = t - offscreen

            if t < back then
                local k = t / back
                return backDistance - backDistance * 2 * k,
                       height + (backHeight - height) * k,
                       math.rad(-90)
            end

            return nil
        end

        if flyState.mode == "landing" then

            local t = now - flyState.landingAt

            if t < landing then
                local k = t / landing
                local ease = 1 - (1 - k) * (1 - k)
                return landDistance * (1 - ease),
                       landHeight * (1 - ease),
                       math.rad(-90)
            end

            if t < landing + settle then
                return 0, 0, math.rad(-90)
            end
        end

        return nil
    end


    local function flyStep(
        ctx
    )

        local player = ctx.player
        local now = ctx.time or 0

        if not player
            or not ctx.x then

            return
        end

        if flyState.mode == "normal"
            and ctx.flying then

            flyState.mode = "departure"
            flyState.startedAt = now
            flyState.map = ctx.map
            flyState.px, flyState.py, flyState.ground = player.px, player.py, ctx.ground or 0
            flyState.sprite = player.sprite or flyState.sprite
            flyState.colors = ctx.colors
        end

        if flyState.mode == "departure" then

            local dx = player.px - flyState.px
            local dz = player.py - flyState.py

            if ctx.map ~= flyState.map
                or (not ctx.flying and dx * dx + dz * dz > 256) then

                flyState.mode = "landing"
                flyState.landingAt = now
                flyState.px, flyState.py, flyState.ground = player.px, player.py, ctx.ground or 0
                flyState.sprite = player.sprite or flyState.sprite
                flyState.colors = ctx.colors or flyState.colors
            end
        end

        if flyState.mode == "landing" then

            local cfg = flyConfig()

            if now - flyState.landingAt
                >= (cfg.landing_duration or 0.80) + (cfg.settle or 0.18) then

                flyState.mode = "normal"
            end
        end
    end


    local FLY_POSE_STEP = 0.05


    local function flyDraws(
        ctx
    )

        flyStep(ctx)

        if flyState.mode == "normal" then
            return nil
        end

        local now = ctx.time or 0
        local since =
            flyState.mode == "landing"
            and flyState.landingAt
            or flyState.startedAt

        local step =
            math.floor(math.max(0, now - since) / FLY_POSE_STEP)

        local definition =
            Registry.lookupFly
            and Registry.lookupFly(step % 2 == 0 and "idle" or "walk")

        local ox, oy, yaw =
            flyTransform(now)

        if not ox
            and flyState.mode == "departure"
            and not ctx.flying
            and not (ctx.state and ctx.state.playerHidden) then

            flyState.mode = "normal"
            return nil
        end

        local out = {
            fly = true
        }

        if not ox
            or not definition
            or not definition.parts then

            return out
        end

        local colors =
            not PaletteFX.usesGbcPack()
            and flyState.colors
            or nil

        local base =
            Mat4.mul(
                Mat4.translate(
                    flyState.px + 8 + ox,
                    flyState.ground + oy,
                    flyState.py + 8
                ),
                Mat4.rotateY(yaw)
            )

        local mountModel =
            offsetModel(
                base,
                definition.flying_offset
            )

        local riderModel =
            offsetModel(
                base,
                definition.flying_offset,
                definition.rider_offset
            )

        for _, part in ipairs(
            definition.parts
        ) do

            local gpu,
                  texture =
                loadAsset(
                    part.asset,
                    flyState.sprite,
                    colors
                )

            if not gpu then
                return out
            end

            out[#out + 1] = {
                mesh = gpu.mesh,
                texture = texture,

                model =
                    part.role == "rider"
                    and riderModel
                    or mountModel
            }
        end

        return out
    end


    local failed = false

    local ok =
        actors.models(
            function(pose)

                local okDraw,
                      draws =
                    pcall(
                        modelsFor,
                        pose
                    )

                if okDraw then
                    return draws
                end

                if not failed then

                    failed = true

                    mod.log:error(
                        "Porygonal SuperVoxel69 model failed: %s",
                        tostring(draws)
                    )
                end

                return nil
            end
        )

    if not ok then
        return false
    end

    if type(actors.extra) == "function" then

        actors.extra(
            function(ctx)

                if ctx.gen ~= 1 then
                    return nil
                end

                local okDraw,
                      draws =
                    pcall(
                        flyDraws,
                        ctx
                    )

                if okDraw then
                    return draws
                end

                if not failed then

                    failed = true

                    mod.log:error(
                        "Porygonal SuperVoxel69 Fly failed: %s",
                        tostring(draws)
                    )
                end

                return nil
            end
        )
    end

    mod.log:info(
        "Porygonal SuperVoxel69 actor models initialized"
    )

    return true
end


return SuperVoxel69Adapter
