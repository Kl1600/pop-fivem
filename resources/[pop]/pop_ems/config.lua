Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove)
------------------------------------------------------------------------
Config.Locale = 'fr'          -- fr, en, es, de, ar (missing key falls back to 'en')
Config.Debug = false
Config.Framework = 'auto'     -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'     -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'     -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5695C8'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_ems
------------------------------------------------------------------------

-- Job (standalone: ACE 'pop.ems' instead)
Config.Job = { name = 'ambulance', minGrade = 0 }

-- Key to take the latest pending call (players can change it in FiveM key bindings)
Config.AcceptCallKey = 'Y'

-- Items used (false = no item required)
Config.Items = { bandage = 'bandage', kit = 'kitsoins', defib = 'defib' }

-- Action durations (ms)
Config.Durations = { diagnose = 3000, bandage = 4000, kit = 8000, revive = 10000, load = 3000,
                     stretcher = 3000, wheelchair = 3000, bodybag = 8000 }

-- Prices billed to the patient (0 = free)
Config.Prices = { bandage = 50, kit = 150, revive = 500, admit = 800 }

-- Health given back (GTA health: 100 = dead, 200 = full)
Config.ReviveHealth = 150
Config.BandageHealth = 20

-- Distances (m)
Config.Distances = { interact = 3.0, vehicle = 6.0, admit = 15.0, zone = 2.0 }

-- Seconds between two finished actions for the same medic (anti-spam)
Config.ActionCooldown = 3

-- Seconds during which the same patient is not billed again (any care, admission included)
Config.BillCooldown = 300

-- Calls: expire (s), arrival distance that closes the call (m)
Config.Calls = { expire = 600, arrive = 20.0 }

-- Light injuries (bleeding, limp)
Config.Injuries = {
    enabled = true,
    bleedDamage = 15,   -- damage in one hit that starts bleeding
    bleedLoss = 2,      -- health lost per tick while bleeding
    interval = 10,      -- seconds between ticks
    limpClipset = 'move_m@injured',
}

-- Player ped models that can be treated (add your addon peds)
Config.PlayerModels = { 'mp_m_freemode_01', 'mp_f_freemode_01' }

-- Service vehicles (label can be renamed)
Config.Vehicles = {
    { model = 'ambulance', label = 'Ambulance' },
}

-- Patient position in the back of the ambulance (offset from the vehicle)
Config.PatientOffset = vec3(0.0, -2.2, 0.6)

-- Sounds: pager beep played by the NUI (volume below); defibrillator charge and shock are
-- native GTA sounds (game volume). enabled = false mutes everything.
Config.Sounds = {
    enabled = true,
    volume = 0.3,
    native = {
        charge = { 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS' },
        shock  = { 'Hack_Failed', 'DLC_HEIST_BIOLAB_PREP_HACKING_SOUNDS' },
    },
}

-- Props held during care (bone = ped bone id, pos/rot = offset from the bone)
-- bag: medical bag set on the ground next to the medic during the kit, then picked up
Config.Props = {
    bandage = { model = 'prop_ld_health_pack', bone = 18905, pos = vec3(0.12, 0.02, 0.04), rot = vec3(-90.0, 0.0, 0.0) },
    defib   = { model = 'prop_defib_01', bone = 57005, pos = vec3(0.14, 0.02, -0.02), rot = vec3(-80.0, 0.0, 90.0) },
    bag     = { model = 'prop_med_bag_01b', offset = vec3(0.45, 0.35, 0.0) },
}

-- EMS outfit: [component id] = { drawable, texture }
Config.Outfits = {
    male   = { [3] = { 85, 0 }, [4] = { 96, 0 }, [6] = { 25, 0 }, [8] = { 15, 0 }, [11] = { 250, 0 } },
    female = { [3] = { 109, 0 }, [4] = { 99, 0 }, [6] = { 25, 0 }, [8] = { 14, 0 }, [11] = { 258, 0 } },
}

-- Blips: sprite, colour, scale
Config.Blips = {
    station = { sprite = 61, color = 2, scale = 0.8 },
    call    = { sprite = 153, color = 1, scale = 0.9 },
    morgue  = { sprite = 61, color = 40, scale = 0.7 },
}

-- Hospitals (same as pop_death). Coordinates to check in game.
-- pharmacy = vec4 (nil = none)
Config.Stations = {
    {
        label = 'Pillbox Hill',
        locker   = vec3(301.6, -599.3, 43.3),
        garage   = vec3(294.5, -600.8, 43.3),
        spawn    = vec4(290.8, -610.6, 43.4, 70.0),
        dropoff  = vec3(294.0, -574.5, 43.2),
        bed      = vec4(298.6, -584.5, 43.3, 70.0),
        pharmacy = vec4(309.9, -596.6, 43.3, 340.0),
    },
    {
        label = 'Sandy Shores',
        locker   = vec3(1834.2, 3688.4, 34.3),
        garage   = vec3(1828.3, 3693.2, 34.2),
        spawn    = vec4(1820.6, 3692.1, 34.2, 300.0),
        dropoff  = vec3(1836.5, 3669.6, 34.3),
        bed      = vec4(1839.4, 3672.9, 34.3, 210.0),
        pharmacy = vec4(1838.9, 3685.4, 34.3, 210.0),
    },
    {
        label = 'Paleto Bay',
        locker   = vec3(-254.2, 6324.6, 32.4),
        garage   = vec3(-259.5, 6334.9, 32.4),
        spawn    = vec4(-270.6, 6337.6, 32.4, 225.0),
        dropoff  = vec3(-243.5, 6326.2, 32.4),
        bed      = vec4(-247.8, 6331.2, 32.4, 225.0),
        pharmacy = vec4(-251.2, 6319.6, 32.4, 315.0),
    },
}

------------------------------------------------------------------------
-- v2: equipment, radio, pharmacy, morgue
------------------------------------------------------------------------

-- Key to put down / let go of equipment, or to get up from a wheelchair
Config.EquipKey = 'G'

-- Equipment taken from the back of a service vehicle (distance behind the vehicle, m)
Config.Equipment = { rear = 4.0 }

-- Models: the first one found in the game files is used (base GTA V props).
-- push = offset from the medic, patient = offset of the patient on the prop. Tune in game.
Config.Stretcher = {
    enabled = true,
    models  = { 'v_med_emptybed' },
    push    = { pos = vec3(0.0, 1.55, -0.45), rot = vec3(0.0, 0.0, 180.0) },
    patient = { pos = vec3(0.0, 0.0, 1.35),  rot = vec3(0.0, 0.0, 180.0) },
}

Config.Wheelchair = {
    enabled = true,
    models  = { 'prop_wheelchair_01' },
    push    = { pos = vec3(0.0, 0.85, -0.45), rot = vec3(0.0, 0.0, 180.0) },
    patient = { pos = vec3(0.0, 0.05, 0.42), rot = vec3(0.0, 0.0, 180.0) },
}

-- Medical bag: stock per medic (keys of Config.Items), refilled after `refill` seconds
Config.MedBag = {
    enabled = true,
    models  = { 'xm_prop_x17_bag_med_01a', 'prop_med_bag_01b' },
    hand    = { bone = 57005, pos = vec3(0.38, 0.0, -0.03), rot = vec3(0.0, 270.0, 90.0) },
    stock   = { bandage = 10, kit = 3, defib = 1 },
    refill  = 1800,
}

-- Body bag on a downed patient, then morgue
Config.BodyBag = {
    enabled = true,
    models  = { 'xm_prop_body_bag', 'prop_ld_binbag_01' },
    pos     = vec3(0.0, 0.0, -0.1),
    rot     = vec3(0.0, 0.0, 0.0),
}

-- Morgues (label can be renamed). Coordinates to check in game.
Config.Morgues = {
    { label = 'Morgue', coords = vec3(275.4, -1361.4, 24.5) },
}

-- EMS radio (pma-voice if started) and unit status panel key
Config.Radio = { enabled = true, channel = 5, statusKey = 'F7' }

-- Pharmacy: 'society' (company money, falls back to the medic) or 'player'. Free in standalone.
Config.Pharmacy = {
    enabled   = true,
    payWith   = 'society',
    ped       = 's_m_m_doctor_01',  -- false = zone only
    maxAmount = 10,
    prices    = { bandage = 15, kit = 60, defib = 400 },
}
