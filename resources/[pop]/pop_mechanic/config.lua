Config = {}

------------------------------------------------------------------------
-- Réglages communs POP (ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'          -- fr, en, es, de, ar (missing key -> en)
Config.Debug = false          -- console logs (sensitive actions: parts, repairs, invoices)
Config.Framework = 'auto'     -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'     -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'     -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem = 'cash'      -- pop_inventory: cash is this item
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- native prompt (no ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- cancel a progress bar
}
Config.CallbackRateLimit = 10 -- max calls per second, per player and per callback (0 = unlimited)

------------------------------------------------------------------------
-- pop_mechanic
------------------------------------------------------------------------
Config.Job = { mechanic = 0 }   -- job(s) and min grade (Bridge.HasJob format). Standalone: ACE 'pop.mechanic'
Config.Duty = true              -- must clock in at a garage before working
Config.RequireParts = true      -- repairs consume a part (false = no item needed)
Config.SoundVolume = 0.2        -- tool sounds, 0.0 (off) to 1.0, heard by the local player only

-- Max distances in metres, checked by the server.
Config.Distance = {
    vehicle = 6.0,  -- mechanic <-> vehicle (diagnostic, repair)
    invoice = 5.0,  -- mechanic <-> customer (send / pay invoice)
    point   = 3.0,  -- mechanic <-> duty / parts point
}

-- Health (0-1000). Below 'repair': needs repair. Below 'critical': out of order.
Config.Thresholds = { repair = 950, critical = 400 }

-- Outside a garage, engine and body can only be repaired up to this value.
Config.FieldRepairMax = 650

-- Diagnostic: duration (ms), fee added to the quote, cooldown (s).
Config.Diagnostic = { duration = 5000, fee = 50, cooldown = 5 }

-- item = part consumed, label = item name shown to players,
-- partPrice = price at the parts counter, price = billed to the customer, duration = ms.
Config.Repairs = {
    engine  = { item = 'mechanic_repairkit', label = 'Kit de réparation',    partPrice = 120, price = 300, duration = 10000 },
    body    = { item = 'mechanic_bodyparts', label = 'Pièces de carrosserie', partPrice = 100, price = 250, duration = 12000 },
    tyre    = { item = 'mechanic_tyre',      label = 'Pneu',                  partPrice = 40,  price = 80,  duration = 6000 },
    tank    = { item = 'mechanic_tank',      label = 'Réservoir',             partPrice = 60,  price = 150, duration = 8000 },
    battery = { item = 'mechanic_battery',   label = 'Batterie',              partPrice = 90,  price = 200, duration = 8000 },
}

-- Accounts tried in this order to pay parts.
Config.PayOrder = { 'cash', 'bank' }

Config.Billing = {
    accounts       = { 'cash', 'bank' },  -- payment choices offered to the customer
    mechanicShare  = 0.25,                -- share paid to the mechanic (bank), the rest goes to the society
    societyAccount = 'society_mechanic',  -- ESX esx_addonaccount; QBCore/Qbox use the job name
    timeout        = 60,                  -- seconds for the customer to answer
    quoteTTL       = 900,                 -- seconds a quote stays billable
    cooldown       = 10,                  -- seconds between two invoices from the same mechanic
}

-- Electric models: the tank becomes a battery (Config.Repairs.battery).
Config.ElectricModels = {
    'voltic', 'voltic2', 'raiden', 'neon', 'cyclone', 'tezeract', 'imorgon',
    'dilettante', 'dilettante2', 'surge', 'khamelion', 'iwagen', 'omnisegt', 'virtue',
}

-- center + radius = workshop (full repair). duty / parts = interaction points.
-- Vanilla coordinates, check in game (/coords) and adjust.
-- blip = nil: no blip (blip name = label).
Config.Garages = {
    {
        label = 'LS Customs Burton', center = vector3(-337.0, -136.5, 39.0), radius = 18.0,
        duty = vector3(-347.4, -133.5, 39.0), parts = vector3(-323.9, -139.6, 39.0),
        blip = { sprite = 446, color = 3, scale = 0.7 },
    },
    {
        label = 'Hayes Autos', center = vector3(486.0, -1314.0, 29.2), radius = 18.0,
        duty = vector3(471.6, -1310.7, 29.2), parts = vector3(483.4, -1326.5, 29.2),
        blip = { sprite = 446, color = 3, scale = 0.7 },
    },
}
