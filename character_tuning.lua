----------------------------------------------------------------
-- Porygonal - persistent attributes tuning
--
-- THIS FILE IS MEANT TO BE EDITED BY HAND.
--
-- Mount geometry belongs to the MOUNT, not to the action that uses it.
-- This means Seel keeps its own offsets whether it is used for Surf,
-- and Bird keeps its own offsets whether it is used for Fly.
--
-- Future mounts can simply be added under `mounts`.
--
-- Coordinates are world-space units.
----------------------------------------------------------------

return {

    -- Artistic four-shade ramps, RGB 0..255, lightest to darkest.
    -- Initial balloon colors for human tuning, not a native species palette.
    palettes = {
        pikachu_balloons = {
            {255,240,154}, -- Highlight / Reflet: #FFF09A
            {150,201,224}, -- Base: #96C9E0
            {86,142,170},  -- Shadow / Ombre: #568EAA
            {38,50,56}    -- Outline / Contour: #263238
        }
    },

    ------------------------------------------------------------
    -- Per-mount visual tuning
    ------------------------------------------------------------

    mounts = {

        --------------------------------------------------------
        -- SEEL
        --
        -- mount_offset:
        --   Position of Seel relative to the Surf/world anchor.
        --
        -- rider_offset:
        --   Position of the player relative to Seel.
        --   This is added on top of mount_offset.
        --------------------------------------------------------

        seel = {

            mount_offset = {
                x = 0,
                y = 0,
                z = 0
            },

            rider_offset = {
                x = 0,
                y = 5.3,
                z = 0
            }
        },


        --------------------------------------------------------
        -- BIRD
        --
        -- mount_offset:
        --   Position of Bird relative to the Fly animation anchor.
        --
        -- rider_offset:
        --   Position of the player relative to Bird.
        --   This is added on top of mount_offset.
        --------------------------------------------------------

        bird = {

            mount_offset = {
                x = 0,
                y = 0,
                z = 0
            },

            rider_offset = {
                x = 0,
                y = 8, -- Historical Bird reference confirmed in repository HEAD.
                z = -5
            }
        },

        -- Pidgeot preserves the user's previous FLY tuning exactly.
        pidgeot = {mount_offset={x=0,y=0,z=0},rider_offset={x=0,y=3,z=-5}},
        -- Initial references only; adjust each assise independently by hand.
        pidgey = {mount_offset={x=0,y=0,z=0},rider_offset={x=0,y=0,z=-5}},
        spearow = {mount_offset={x=0,y=0,z=0},rider_offset={x=0,y=0,z=-5}},
        fearow = {mount_offset={x=0,y=0,z=0},rider_offset={x=0,y=0,z=-3}},
        charizard = {mount_offset={x=0,y=0,z=0},rider_offset={x=0,y=0,z=-3}},
        -- Pikachu/Red exports share the authored reference: no added seat offset.
        -- Visual FLY pitch only: optional finite 0..1, absent/invalid defaults to 1.
        pikachu = {mount_offset={x=0,y=0,z=0},rider_offset={x=0,y=0,z=0},flight_pitch_scale=0.0}
    },


    ------------------------------------------------------------
    -- Action-specific tuning
    --
    -- Fly trajectory belongs to the Fly action, not to Bird itself.
    ------------------------------------------------------------

    -- Capture Ball CENTER in Red's local mesh units (native pixels).
    -- Reference faces +Z; right is -X; backward is -Z. Rotates with Red.
    -- Measured center of the outer right-hand component in _01_red_aim.lua:
    -- bounds (-5.167878,7.993753,-3.541014)..(-1.805420,11.207068,-1.026457).
    -- OWC compensates the Ball mesh's own center separately.
    -- BALL_RAISE: artistic offset from the outer right-hand center (13 points).
    -- Outward -X by 3.474864 (half the Ball diameter); forward +Z by 0.5.
    -- Local native pixels, reference +Z, anatomical right -X; Ball CENTER.
    summon_ball_anchor = {x = -5.345421, y = 12, z = -4},
    capture = {
        ball_anchor = {x = -6, y = 11, z = -2,},
        mounted_ball_anchor = {x = -6, y = 11, z = -2}
    },

    fly = {

        animation = {

            -- Time mounted at the player position before departure.
            takeoff =
                0.50,

            -- First pass: player position -> +X / +Y.
            departure_duration =
                0.55,

            departure_distance =
                64,

            departure_height =
                28,

            -- Time spent at the end of the first pass.
            -- The composite remains visible and keeps animating.
            offscreen =
                0.30,

            -- Second pass: +X -> -X.
            return_duration =
                1.05,

            return_distance =
                64,

            return_height =
                45,

            -- Destination: +X / +Y -> exact player position.
            landing_duration =
                0.80,

            landing_distance =
                64,

            landing_height =
                28,

            -- Short mounted pause before normal player rendering resumes.
            settle =
                0.18
        }
    },

    ----------------------------------------------------------------
    -- Idle
    ----------------------------------------------------------------

    idle_animation = {

        enabled =
            true,

        -- Breathing cycles per second-ish. Lower = calmer.
        speed =
            0.70,

        -- Vertical expansion. 0.012 = +1.2% at the top of the cycle.
        scale_y =
            0.03,

        -- Small inverse X/Z compression to avoid looking like uniform zoom.
        scale_xz =
            0.02
    },

}

