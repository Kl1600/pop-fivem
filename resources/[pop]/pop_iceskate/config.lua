Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'      -- 'fr' | 'en' | 'es' | 'de' | 'ar' (language / langue)
Config.Debug = true  -- TEMPORAIRE (tests)     -- true: logs + draws the rink zones (affiche les zones)
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- Unbbound (AllSide). Used automatically when the 'unbbound' resource runs:
-- interaction points, notifications, key hints, panel variables, logs, cuffed state.
-- false = always use the POP bridge (toujours le bridge POP).
------------------------------------------------------------------------
Config.Unbbound = true

------------------------------------------------------------------------
-- pop_iceskate
------------------------------------------------------------------------

-- Money account used to pay ('cash' | 'bank'). With Unbbound, price and deposit can be
-- changed live from the panel (category "pop_iceskate"); these values are the defaults.
Config.Account = 'cash'
Config.Price   = 25   -- rental fee, kept (prix de location)
Config.Deposit = 50   -- deposit, refunded when the skates are returned at the counter (caution)

-- Leaving further than this from the rink centre with rented skates = deposit lost (m).
Config.AutoReturnDistance = 80.0

-- Max distance between the player and the counter, checked by the server (m).
Config.CounterDistance = 4.0

-- Rinks. zone = oriented box where skating is active (centre, length, width, heading, height).
-- EXAMPLE coordinates (Legion Square): replace them with your own rink mapping.
-- (Coordonnées d'EXEMPLE : remplace-les par ta patinoire.)
Config.Rinks = {
    {
        zone = {
            center  = vector3(195.0, -934.0, 30.69),
            length  = 32.0,
            width   = 22.0,
            heading = 325.0,
            height  = 6.0,
        },
        counter = {
            coords   = vector4(181.2, -951.6, 30.09, 325.0),
            pedModel = 'a_f_y_hipster_02',        -- nil = no ped (pas de PNJ)
            scenario = 'WORLD_HUMAN_CLIPBOARD',
        },
        blip = { sprite = 197, color = 3, scale = 0.7 }, -- nil = no blip
    },
}

-- Skating feel (sensations de glisse). Speeds in m/s, times in ms.
Config.Skate = {
    MaxSpeed      = 9.0,   -- about 32 km/h
    PushForce     = 1.5,   -- speed added by each stride (élan par poussée)
    PushInterval  = 420,   -- time between two strides while forward is held
    Friction      = 0.22,  -- natural slowdown per second (glisse)
    BrakeFriction = 2.4,   -- slowdown while braking (freinage en chasse-neige)
    Grip          = 3.2,   -- how fast the blades bite in a turn (higher = less drift)
    TurnRate      = 130.0, -- degrees/s with the side keys
    CameraSteer   = true,  -- while pushing, the skater turns toward the camera
    CameraTurnRate = 150.0,
    JumpForce     = 4.2,
    JumpCooldown  = 1200,
    CrashSpeed    = 5.0,   -- hitting something above this speed = fall (chute)
    RagdollTime   = 2500,
}

-- Animations (vanilla GTA). A missing dictionary is skipped without error.
-- lockXY keeps the animation from moving the ped by itself: the glide physics move it.
Config.Anims = {
    glide  = { dict = 'move_strafe@stealth', clip = 'idle' },
    push   = { dict = 'move_m@jog@',         clip = 'run' },
    brake  = { dict = 'move_strafe@stealth', clip = 'idle' },
    lacing = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a', flag = 1 },
}

-- Visible skates (streamed model, see stream/). Offsets are relative to each foot bone;
-- adjust them in game with /patins (temporary command), then copy the values here.
Config.SkateProp = {
    model = 'pop_iceskate_skate',
    ShowDistance = 60.0,
    -- true: the fit under each foot is measured automatically the first time (recommended).
    -- false: the offset / rotation values below are used as they are.
    autoCalibrate = true,
    lift = 0.03,          -- height of the boot sole above the ground; the blade sinks into the ice (m)
    forwardShift = 0.06,  -- from the ankle bone to the middle of the foot (m)
    -- Shoes are swapped for bare feet while skating so they never show through the boots.
    -- [ped model] = { drawable, texture } for component 6 (feet). nil = keep the shoes.
    bareFeet = {
        mp_m_freemode_01 = { 34, 0 },
        mp_f_freemode_01 = { 35, 0 },
    },
    left  = { bone = 14201, offset = vector3(0.0, 0.0, 0.0), rotation = vector3(0.0, 0.0, 0.0) },
    right = { bone = 52301, offset = vector3(0.0, 0.0, 0.0), rotation = vector3(0.0, 0.0, 0.0) },
}

Config.LacingTime = 3500 -- time to put on / take off the skates (lacer / délacer)

-- Notification duration in ms
Config.NotifyDuration = 5000
