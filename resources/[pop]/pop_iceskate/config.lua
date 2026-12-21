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
Config.AccentColor = '#F57893' -- AllSide pink (used by the script's own UI without Unbbound)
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

-- Money account used to pay ('cash' | 'bank'). With Unbbound, prices and deposit can be
-- changed live from the panel (category "pop_iceskate"); these values are the defaults.
Config.Account = 'cash'
Config.Deposit = 50   -- deposit, refunded when the skates are returned in time (caution)

-- Rental durations offered at the counter (one choice each). price = fee, kept.
-- Time up before the skates are returned = skates taken back, deposit lost.
-- (Durées de location : temps écoulé = patins repris, caution perdue.)
Config.Durations = {
    { minutes = 15, price = 15 },
    { minutes = 30, price = 25 },
    { minutes = 60, price = 40 },
}
Config.TimeWarnings = { 5, 1 } -- reminders, in minutes left (rappels avant la fin)

-- Leaving further than this from the rink centre with rented skates = deposit lost (m).
Config.AutoReturnDistance = 80.0

-- Max distance between the player and the counter, checked by the server (m).
Config.CounterDistance = 5.0
-- The E prompt is this far in front of the clerk, on the customer's side (m).
Config.CounterReach = 1.6
-- The E prompt shows within this distance of that point (m).
Config.InteractDistance = 3.0

-- Christmas market around the rink: the props of the Olentrix Christmas map (resource
-- olentrix_mpc_market, installed by the "Install Christmas map" workflow with places = market)
-- placed by this script around `anchor` = centre of the ice. Spawned only within
-- spawnDistance, locally, frozen; nothing runs far away. (Marché de Noël autour de la patinoire.)
Config.Market = {
    enabled       = false,  -- off: the full Olentrix Mirror Park map is used (places = mirror)
    resource      = 'olentrix_mpc_market',
    anchor        = vector4(-329.02, -931.02, 31.08, 13.4), -- centre of the ice, heading of the layout
    radius        = 45.0,   -- props kept around the rink (m)
    spawnDistance = 220.0,
    skip          = {},     -- model names not to place, e.g. { 'xv_tree_main' }
    -- Custom paved ground under the market (tools/pop_iceskate/build_ground.py -> stream/),
    -- centred at (x, y) from the anchor. No collision: it sits 3 cm above the game ground and
    -- hides the parking marks. Placed only if the model is streamed.
    ground        = { model = 'pop_iceskate_ground', x = 0.0, y = 10.0, lift = 0.03 },
    -- The parking under the market: no parked cars, and these props hidden (meters, barriers...).
    clearRadius   = 50.0,
    hide          = {
        'prop_parknmeter_01', 'prop_parknmeter_02', 'prop_parkingpay', 'prop_park_ticket_01',
        'prop_barrier_work05', 'prop_bollard_02a', 'prop_bollard_02b', 'prop_bollard_02c',
        'prop_sign_road_03m', 'prop_traffic_lightset_01',
    },
}

-- Position relative to the market anchor (x to the right of the layout, y forward).
local function marketPoint(x, y, z, h)
    local a = Config.Market.anchor
    local r = math.rad(a.w)
    return vector4(a.x + x * math.cos(r) - y * math.sin(r), a.y + x * math.sin(r) + y * math.cos(r),
        a.z + z, (a.w + h) % 360.0)
end
Config.MarketPoint = marketPoint

-- Rinks. zone = oriented box where skating is active (centre, length, width, heading, height).
-- Mirror Park rink of the Olentrix Christmas map (ice 30 x 20 m at z 66.29, read from the
-- map files). Without that map there is no ice here: replace with your own rink.
-- (Patinoire du marché de Noël Olentrix à Mirror Park.)
-- With Config.Market.enabled, use Config.MarketPoint(...) instead to follow the market anchor.
Config.Rinks = {
    {
        zone = {
            center  = vector3(1357.5, -776.1, 67.3),
            length  = 29.0,
            width   = 19.0,
            heading = 0.0,
            height  = 6.0,
        },
        counter = {
            -- Olentrix "Skate Hire" cabin, west of the rink
            coords   = vector4(1331.36, -767.89, 67.37, 6.3), -- clerk behind the counter, facing out
            pedModel = 'a_f_y_hipster_02',        -- nil = no ped (pas de PNJ)
            scenario = 'WORLD_HUMAN_CLIPBOARD',
        },
        -- GTA has no ice skate icon: 92 = radar_air_hockey (the closest). coords = blip position.
        blip = { coords = vector3(1331.36, -767.89, 67.37), sprite = 92, color = 3, scale = 0.8 }, -- nil = no blip
    },
}

-- Skating feel (sensations de glisse). Speeds in m/s, times in ms.
Config.Skate = {
    MaxSpeed      = 9.0,   -- about 32 km/h
    PushForce     = 2.0,   -- speed added by each stride (élan par poussée)
    PushInterval  = 650,   -- time between two strides while forward is held
    StrideTime    = 650,   -- length of the stride animation (ms)
    StrideSway    = 0.6,   -- sideways push of each stride, left then right (m/s)
    Friction      = 0.22,  -- natural slowdown per second (glisse)
    BrakeFriction = 2.4,   -- slowdown while braking; once stopped, S walks back normally
    Grip          = 3.2,   -- how fast the blades bite in a turn (higher = less drift)
    TurnRate      = 130.0, -- degrees/s with the side keys
    CameraSteer   = true,  -- while pushing, the skater turns toward the camera
    CameraTurnRate = 150.0,
    RideHeight    = 1.06,  -- ped height above the ice while skating (standing = about 1.0): blade height
    JumpForce     = 3.2,   -- vertical speed at take-off (m/s); hop height = JumpForce * JumpTime / 4
    JumpTime      = 650,   -- duration of the hop (ms)
    JumpCooldown  = 1200,
    CrashSpeed    = 5.0,   -- hitting something above this speed = fall (chute)
    RagdollTime   = 2500,
}

-- Animations (vanilla GTA). A missing dictionary is skipped without error.
-- The animations never move the ped by themselves: the glide physics move it.
-- Strides alternate left / right foot (taken from the "Skates" script by ZenMaster).
-- glide / brake = nil: the ped stands on its blades and slides (no animation).
Config.Anims = {
    strideLeft  = { dict = 'move_ballistic', clip = 'wstop_l_0' },
    strideRight = { dict = 'move_ballistic', clip = 'wstop_r_0' },
    glide  = nil,
    brake  = nil,
    lacing = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a', flag = 1 },
}

-- Visible skates (streamed model, see stream/). Offsets are relative to each foot bone;
-- adjust them in game with /patins (temporary command), then copy the values here.
-- Model: ice skate from the "Skates" script by ZenMaster (2024). It replaces the cutscene
-- prop s_prop_hdphones_1 and is made for the IK foot bones: offset 0 / 0.01 / 0, no rotation.
Config.SkateProp = {
    model = 's_prop_hdphones_1',
    ShowDistance = 60.0,
    -- true: the fit under each foot is measured automatically the first time (recommended).
    -- false: the offset / rotation values below are used as they are.
    autoCalibrate = false,
    lift = 0.03,          -- height of the boot sole above the ground; the blade sinks into the ice (m)
    forwardShift = 0.06,  -- from the ankle bone to the middle of the foot (m)
    -- Shoes are swapped for bare feet while skating so they never show through the boots.
    -- [ped model] = { drawable, texture } for component 6 (feet). nil = keep the shoes.
    bareFeet = {
        mp_m_freemode_01 = { 34, 0 },
        mp_f_freemode_01 = { 35, 0 },
    },
    left  = { bone = 65245, offset = vector3(0.0, 0.01, 0.0), rotation = vector3(0.0, 0.0, 0.0) }, -- IK_L_Foot
    right = { bone = 35502, offset = vector3(0.0, 0.01, 0.0), rotation = vector3(0.0, 0.0, 0.0) }, -- IK_R_Foot
}

-- On the ice WITHOUT skates: walking is fine, running makes you slip and fall.
Config.IceSlip = {
    enabled     = true,
    delay       = 400,   -- running this long (ms) on the ice = fall
    ragdollTime = 2500,  -- time on the ground (ms)
    cooldown    = 4000,  -- no new fall right after getting up (ms)
}

-- "LOCATION PATINS" sign: height above the counter point (m). 3.7 = just above the roof of
-- the Olentrix skate cabin. (Hauteur du panneau au-dessus du comptoir.)
Config.SignHeight = 3.7

Config.LacingTime = 3500 -- time to put on / take off the skates (lacer / délacer)

-- Notification duration in ms
Config.NotifyDuration = 5000
