-- Visual asset references only. Creature state and colors belong to Ecosystem.
local Registry = {}
local captureAim = {asset = {mesh = "assets/aim.lua", meshSource = "ecosystem_lua",
    texture = "assets/grayscale_palette.png", paletteMode = "gen1"},
    -- Authored base aligned to terrain, then raised by 3 PotatoVoxel units.
    offsetY = 2.414498}

function Registry.lookupCaptureAim()
    return captureAim
end
local meshes = {
    TENTACOOL = {
        idle = "assets/pkmn_072_tentacool_idle.lua",
        walk = "assets/pkmn_072_tentacool_walk.lua"
    },
    RATTATA = {
        idle = "assets/pkmn_019_rattata_idle.lua",
        walk = "assets/pkmn_019_rattata_walk.lua",
        lay = "assets/pkmn_019_rattata_lay.lua"
    },
    NIDORAN_M = {
        idle = "assets/pkmn_032_nidoranm_idle.lua",
        walk = "assets/pkmn_032_nidoranm_walk.lua",
        lay = "assets/pkmn_032_nidoranm_lay.lua"
    },
    NIDORAN_F = {
        idle = "assets/pkmn_029_nidoranf_idle.lua",
        walk = "assets/pkmn_029_nidoranf_walk.lua",
        lay = "assets/pkmn_029_nidoranf_lay.lua"
    },
    PIDGEY = {
        idle = "assets/pkmn_016_pidgey_idle.lua",
        walk = "assets/pkmn_016_pidgey_walk.lua",
        flyA = "assets/pkmn_016_pidgey_flya.lua",
        flyB = "assets/pkmn_016_pidgey_flyb.lua"
    },
    FEAROW = {
        flyA = "assets/pkmn_022_fearow_flya.lua",
        flyB = "assets/pkmn_022_fearow_flyb.lua"
    },
    PIDGEOT = {
        flyA = "assets/pkmn_018_pidgeot_fly_up.lua",
        flyB = "assets/pkmn_018_pidgeot_fly_down.lua"
    },
    CHARIZARD = {
        idle = "assets/pkmn_006_charizard_idle.lua",
        flyA = "assets/pkmn_006_charizard_fly_up.lua",
        flyB = "assets/pkmn_006_charizard_fly_down.lua"
    },
    PIKACHU = {
        flyA = "assets/pkmn_025_pikachu_fly_up.lua",
        flyB = "assets/pkmn_025_pikachu_fly_down.lua"
    },
    SPEAROW = {
        idle = "assets/pkmn_021_spearow_idle.lua",
        walk = "assets/pkmn_021_spearow_walk.lua",
        flyA = "assets/pkmn_021_spearow_flya.lua",
        flyB = "assets/pkmn_021_spearow_flyb.lua"
    }
}
local birdImages = {
    PIDGEY = {ground = "sprites/pidgey.png", flying = "sprites/pidgey_fly.png"},
    SPEAROW = {ground = "sprites/pkmn_021_spearow.png", flying = "sprites/pkmn_021_spearow_fly.png"}
}
-- Provisional 3D foliage calibration, in PotatoVoxel units. Native perched
-- elevation is already present; both idle meshes have their feet near Y=0.
local birdPerchedOffsetY = -11

-- Independent artistic identity: no native state, image or perch calibration.
function Registry.lookupRepresentation(species, pose)
    local poses = meshes[species]
    if not poses then return nil, "missing_model" end
    local mesh = poses[pose]
    if not mesh then return nil, "missing_pose" end
    return {asset = {mesh = mesh, meshSource = "ecosystem_lua",
        texture = "assets/grayscale_palette.png", paletteMode = "gen1"}}
end

local function matchesImage(image, path)
    if type(image) ~= "string" then return false end
    image = image:gsub("\\", "/")
    return image == path or image:sub(-#path - 1) == "/" .. path
end
local playerMeshes = {
    ECO_SUMMON_BALL_RAISE = "assets/_01_red_ball_raise.lua",
    ECO_CAPTURE_RED_AIM = "assets/_01_red_aim.lua",
    ECO_CAPTURE_RED_THROW = "assets/_01_red_throw.lua"
}
local captureFacings = {}
for _, sprite in ipairs({"ECO_CAPTURE_RED_AIM","ECO_CAPTURE_RED_THROW"}) do
    for _, facing in ipairs({"NE","SE","SW","NW"}) do
        local id = sprite .. "_" .. facing
        playerMeshes[id], captureFacings[id] = playerMeshes[sprite], facing
    end
end
local captureBallMeshes = {
    POKE_BALL = "assets/ball_poke.lua",
    GREAT_BALL = "assets/ball_great.lua",
    ULTRA_BALL = "assets/ball_ultra.lua",
    MASTER_BALL = "assets/ball_master.lua"
}
-- Provisional SOUTH depth calibration: facing +Z, so backward is -Z.
local heldBallOffsetZ = {down = -3}
-- Provisional side spacing, extending the native EAST -X / WEST +X hand anchors.
local heldBallOffsetX = {right = -1, left = 1}
-- Native 3D Capture: common right-hand anchor relative to Red's ground anchor.
-- Reference faces +Z; anatomical right is -X. Preserve the SOUTH calibration.
local captureRightHand = {x = -6, z = 1}
-- ECO CaptureWiggles logical frames: neutral, one pixel left, one pixel right.
local shakeOffsetXByFrame = {[0] = 0, [1] = -1, [2] = 1}

function Registry.lookupCaptureBall(visual)
    if type(visual) ~= "table"
        or (visual.role ~= "projectile" and visual.role ~= "held"
            and visual.role ~= "shake") then return nil end
    local mesh = captureBallMeshes[visual.ballType]
    if not mesh then return nil end
    return {
        -- Initial artistic calibration: about one Ball height below the native
        -- frame center. PresentationObject position/elevation remain untouched.
        offsetY = visual.role == "held" and -6.2 or nil,
        offsetZByFacing = visual.role == "held" and heldBallOffsetZ or nil,
        offsetXByFacing = visual.role == "held" and heldBallOffsetX or nil,
        rightHandAnchor = visual.role == "held" and captureRightHand or nil,
        shakeOffsetXByFrame = visual.role == "shake" and shakeOffsetXByFrame or nil,
        asset = {mesh = mesh, meshSource = "ecosystem_lua",
        texture = "assets/grayscale_palette.png", paletteMode = "gen1"}}
end

function Registry.allowsMesh(path)
    if path == captureAim.asset.mesh then return true end
    for _, mesh in pairs(captureBallMeshes) do
        if path == mesh then return true end
    end
    for _, poses in pairs(meshes) do
        for _, mesh in pairs(poses) do
            if path == mesh then return true end
        end
    end
    for _, mesh in pairs(playerMeshes) do
        if path == mesh then return true end
    end
    return false
end

function Registry.lookupPlayerAppearance(spriteId, mirror, facing, isPlayer)
    local mesh = isPlayer == true and playerMeshes[spriteId]
    if not mesh then return nil end
    -- Both authored poses face +Z with the active hand on anatomical right (-X).
    -- Rotate the reference pose; native sprite mirroring must not swap hands.
    return {
        asset = {
            mesh = mesh,
            meshSource = "ecosystem_lua",
            texture = "assets/grayscale_palette.png",
            paletteMode = "gen1"
        },
        mirror = false,
        summonPose = spriteId == "ECO_SUMMON_BALL_RAISE",
        capturePose = spriteId ~= "ECO_SUMMON_BALL_RAISE" and
            (mesh == playerMeshes.ECO_CAPTURE_RED_AIM and "aim" or "throw") or nil,
        facing = captureFacings[spriteId] or facing,
        -- Preserve the authored capture poses without procedural breathing.
        idle_animation = false
    }
end

function Registry.lookup(visual, phase, mirror, facing, spriteDef, groundShadow)
    if type(visual) ~= "table" then return nil end
    local poses = meshes[visual.species]
    if not poses then return nil, "ecosystem_species" end
    local pose, castShadow, flightHeading, offsetY
    local bird = birdImages[visual.species]
    if visual.state == "KO" then
        pose = "lay"
    elseif visual.state == "ACTIVE" or visual.state == "CAPTURE_OWNED" then
        -- Capture ownership does not itself hide the native body. Impact and
        -- breakout can still show its current appearance; visibility is native.
        pose = phase == 1 and "walk" or "idle"
        if bird then
            -- Creature.state stays ACTIVE throughout Bird locomotion. Use the
            -- actual native appearance, including TAKEOFF/LANDING/RECOVERING.
            if type(spriteDef) ~= "table" then return nil, "ecosystem_pose" end
            if matchesImage(spriteDef.image, bird.flying) and spriteDef.walker == true then
                pose = phase == 1 and "flyB" or "flyA"
                mirror = facing == "right"
                castShadow = groundShadow
                flightHeading = true
            elseif matchesImage(spriteDef.image, bird.ground) then
                if spriteDef.walker ~= true then
                    pose = "idle" -- Native PERCHED has only standing frames.
                    castShadow = groundShadow
                    offsetY = birdPerchedOffsetY
                end
            else
                return nil, "ecosystem_pose"
            end
        end
    else
        return nil, "ecosystem_state"
    end
    if not poses[pose] then return nil, "ecosystem_pose" end
    return {
        asset = {
            mesh = poses[pose],
            meshSource = "ecosystem_lua",
            texture = "assets/grayscale_palette.png",
            paletteMode = "gen1"
        },
        mirror = mirror,
        facing = facing,
        idle_animation = visual.species ~= "TENTACOOL" and pose ~= "flyA" and pose ~= "flyB",
        cast_shadow = castShadow,
        flight_heading = flightHeading,
        offsetY = offsetY
    }
end

return Registry
