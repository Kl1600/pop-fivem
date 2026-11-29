Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs)
------------------------------------------------------------------------
Config.Locale = 'fr'
Config.Debug = false
Config.Framework = 'auto' -- 'auto' | 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- pop_notify s'il est lancé
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_kilometrage
------------------------------------------------------------------------

-- How often the driven distance is checked, in ms (intervalle de vérification)
Config.CheckInterval = 1000

-- Minimum distance (km) driven before sending an update to the server,
-- to avoid flooding the database (distance minimale avant envoi).
Config.ServerUpdateThreshold = 0.1

-- Grouped database write every X ms (écriture groupée)
Config.FlushInterval = 60000

-- Maximum accepted jump (km) between two updates, anti-cheat (saut maximal)
Config.MaxStepKm = 10.0
