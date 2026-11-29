Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale    = 'fr'      -- fr, en, es, de, ar (missing key -> 'en')
Config.Debug     = false     -- console logs of sensitive actions (logs des actions sensibles)
Config.Framework = 'auto'    -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'    -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'    -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'    -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem  = 'cash'    -- cash item when pop_inventory runs (objet argent liquide)
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- native prompt (without ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- cancel a gesture (annuler un geste)
}
Config.CallbackRateLimit = 10 -- calls per second, per player and per callback (0 = unlimited)

------------------------------------------------------------------------
-- pop_impound
------------------------------------------------------------------------
-- Where owned vehicles come from: 'auto' (pop_vehiclepersistence, else framework table) | 'persistence' | 'esx' | 'qbcore' | 'none'
Config.VehicleSource = 'auto'

-- Jobs allowed to tow / impound (Bridge.HasJob format: { job = minimum grade }).
Config.Jobs = { police = 0, mechanic = 0 }
Config.RequireDuty = true          -- must be on duty (en service)

-- Impound reasons (motifs). Text = locale key 'reason_<id>'.
Config.Reasons = { 'parking', 'abandoned', 'wreck', 'obstruction', 'police' }

Config.Impound = {
    Duration     = 10000,   -- ms, on-the-spot impound (sur place, carnet)
    DropDuration = 5000,    -- ms, drop from tow truck at the lot (dépôt)
    Distance     = 4.0,     -- m, player <-> vehicle
}

Config.Tow = {
    -- Tow truck models and where the towed vehicle sits (offset from 'bodyshell').
    Models = {
        flatbed = vec3(0.0, -2.35, 1.15),
    },
    LoadDuration = 6000,    -- ms
    MaxDistance  = 12.0,    -- m, tow truck <-> vehicle to load
    Beacons      = true,    -- beacons / hazard lights while loading (gyrophares, feux de détresse)
}

-- Prices (prix), always computed by the server. 0 = free.
Config.Prices = {
    Impound   = 500,    -- base price (prix de base)
    PerDay    = 100,    -- per full day in the impound (par jour)
    MaxDays   = 7,      -- days counted at most (plafond)
    Lost      = 250,
    Destroyed = 1000,   -- vehicle is returned repaired (rendu réparé)
}

-- A vehicle counts as "lost" only if nobody saw it for this many minutes.
Config.LostDelay = 30

-- Bonus for the tow worker (prime), paid when the owner gets the vehicle back and never more than the owner paid.
-- Only for an owned vehicle that is not theirs, officer must be online at release (0 = none).
Config.Reward = { amount = 150, account = 'bank' }

Config.UseDistance    = 3.5     -- m, player <-> counter agent (agent du guichet)
Config.GiveKeys       = true    -- give a key on release if the player has none (pop_inventory / qb-vehiclekeys)
Config.Currency       = '$'
Config.TicketDuration = 9000    -- ms, notice / receipt on screen (avis, reçu)
Config.SoundVolume    = 0.25    -- 0.0 - 1.0, 0 = no sound (sons)

-- Impound lots (fourrières). Coordinates: Davis impound lot, Los Santos (à vérifier en jeu).
Config.Lots = {
    {
        id     = 'davis',
        label  = nil,                                  -- nil = locale 'blip_name'
        blip   = { sprite = 68, color = 47, scale = 0.8 },
        ped    = { model = 'mp_m_waremech_01', coords = vec4(409.09, -1622.85, 29.29, 228.0) }, -- agent behind the counter (required)
        drop   = { coords = vec3(393.5, -1617.5, 29.29), radius = 8.0 },                        -- tow drop zone (dépôt)
        spawns = {                                     -- release spots (places de sortie), first free one is used
            vec4(407.20, -1645.58, 29.31, 228.28),
            vec4(403.60, -1641.90, 29.29, 228.00),
            vec4(399.90, -1638.30, 29.29, 228.00),
        },
    },
}
