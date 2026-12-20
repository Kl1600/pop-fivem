Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'            -- fr, en, es, de, ar (missing key falls back to en)
Config.Debug = false
Config.Framework = 'auto'       -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'
Config.Target    = 'auto'       -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'
Config.AccentColor = '#5695C8'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_license
------------------------------------------------------------------------
Config.Currency = '$'
Config.SpeedUnit = 'kmh'        -- 'kmh' | 'mph' (route limits below use this unit)
Config.UseDistance = 3.0
Config.RetryDelay = 10          -- minutes before retrying a failed or revoked license (délai)

-- Driving school (auto-école). Coordinates to check in game (à vérifier en jeu).
Config.School = {
    Label = 'Auto-école',
    Blip  = { coords = vector3(239.5, -1381.0, 33.7), sprite = 408, color = 3, scale = 0.7 },
    Ped   = vector4(239.5, -1381.0, 32.7, 140.0),
    PedModel = 'a_m_y_business_02',
    Spawn = vector4(249.4, -1407.2, 30.4, 317.0), -- exam vehicle (véhicule d'examen)
}

-- Theory (code). Question texts are in locales: '<id>' and '<id>_a<n>'.
Config.Theory = {
    Price = 200,
    Count = 10,          -- questions per exam
    Pass = 8,            -- minimum score
    TimeLimit = 300,     -- seconds
    esx = 'dmv', qb = nil,
    Questions = {
        { id = 'q01', answers = 3, correct = 2 },
        { id = 'q02', answers = 3, correct = 1 },
        { id = 'q03', answers = 3, correct = 3 },
        { id = 'q04', answers = 3, correct = 1 },
        { id = 'q05', answers = 3, correct = 2 },
        { id = 'q06', answers = 3, correct = 3 },
        { id = 'q07', answers = 3, correct = 1 },
        { id = 'q08', answers = 3, correct = 2 },
        { id = 'q09', answers = 3, correct = 3 },
        { id = 'q10', answers = 3, correct = 1 },
        { id = 'q11', answers = 3, correct = 2 },
        { id = 'q12', answers = 3, correct = 3 },
        { id = 'q13', answers = 3, correct = 1 },
        { id = 'q14', answers = 3, correct = 2 },
        { id = 'q15', answers = 3, correct = 3 },
    },
}

-- QBCore / Qbox give `driver = true` to every new character by default.
-- false = do not import QB licenses (players must pass the exam). true = import them.
Config.ImportQB = false

-- Licenses (permis). model / type: exam vehicle ('automobile' | 'bike'). esx / qb: framework keys.
Config.Licenses = {
    car   = { price = 500,  model = 'blista', type = 'automobile', route = 'city',    esx = 'drive',       qb = 'driver' },
    bike  = { price = 400,  model = 'faggio', type = 'bike',       route = 'city',    esx = 'drive_bike',  qb = nil },
    truck = { price = 1200, model = 'mule',   type = 'automobile', route = 'highway', esx = 'drive_truck', qb = nil },
}

-- Practical exam (pratique).
Config.Practical = {
    MaxFaults = 5,
    SpeedTolerance = 10,    -- above the limit before it counts (tolérance)
    SpeedGrace = 2,         -- seconds over the limit before a fault
    FaultCooldown = 5,      -- seconds between two faults of the same kind
    DamageStep = 25.0,      -- body health lost in one hit = 1 fault (scale 0 to 1000)
    LeaveTimeout = 20,      -- seconds out of the vehicle before failing
    TimeLimit = 600,        -- seconds for the whole route
    Radius = 6.0,           -- checkpoint radius (m)
    Plate = 'POPEXAM',      -- 8 characters max
    MaxConcurrent = 4,      -- exams at the same time on the server
}

-- Routes: limit = speed limit (Config.SpeedUnit) on the way to this checkpoint.
-- The last checkpoint must be back at the school. Coordinates to check in game.
Config.Routes = {
    city = {
        { coords = vector3(255.1, -1400.7, 30.5),  limit = 50 },
        { coords = vector3(271.9, -1370.6, 31.9),  limit = 50 },
        { coords = vector3(234.9, -1345.4, 30.5),  limit = 50 },
        { coords = vector3(217.8, -1410.5, 29.3),  limit = 50 },
        { coords = vector3(178.6, -1401.8, 28.7),  limit = 50 },
        { coords = vector3(113.2, -1365.3, 28.7),  limit = 50 },
        { coords = vector3(-73.5, -1364.3, 28.8),  limit = 80 },
        { coords = vector3(-355.1, -1420.3, 28.9), limit = 80 },
        { coords = vector3(-439.1, -1417.1, 28.7), limit = 50 },
        { coords = vector3(-453.8, -1444.7, 28.7), limit = 50 },
        { coords = vector3(-463.2, -1592.2, 38.5), limit = 80 },
        { coords = vector3(235.3, -1398.3, 29.9),  limit = 50 },
    },
    highway = {
        -- same start and finish as city ; motorway section to capture in game (à relever en jeu)
    },
}

-- Police : check and revoke.
Config.Police = {
    Command = 'permis',                       -- false = no command (pop_police / POP Tab only)
    Jobs = { 'police', 'sheriff' },
    RevokeJobs = { police = 2, sheriff = 2 }, -- min grade to revoke
    Distance = 3.0,
}
Config.ShowCommand = 'mespermis'              -- false = no command
Config.AbandonCommand = 'abandonexam'
