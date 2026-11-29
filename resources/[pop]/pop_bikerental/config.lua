Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'      -- 'fr' | 'en' | 'es' | 'de' | 'ar' (language / langue)
Config.Debug = false
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- pop_notify if running (pop_notify s'il est lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_bikerental
------------------------------------------------------------------------

-- Rental price, paid in cash (money account 'cash': cash item with pop_inventory) (prix en espèces)
Config.Price = 150

-- Rental points, shared by client and server (the server validates model and spawn point).
-- label = locale key (the price is inserted: %s$). A missing model (e.g. the custom 'ventoso')
-- is simply skipped. (Points de location ; un modèle absent est ignoré.)
Config.Locations = {
    -- Location 1: LSX Bikerental (downtown, centre-ville)
    {
        spawnCoords = vector4(-512.2866, -251.1761, 34.7723, 202.7517),
        displayVehicles = {
            {
                model = 'inductor',
                coords = vector4(-511.1458, -248.1631, 35.3218, 83.3264),
                label = 'rent_inductor'
            }
        }
    },
    -- Location 2: Bikerental (Sandy Shores)
    {
        -- 4 m in front of the display vehicles, same heading (4 m devant les véhicules exposés)
        spawnCoords = vector4(1885.1800, 3693.4200, 32.6095, 218.7509),
        displayVehicles = {
            {
                model = 'inductor',
                coords = vector4(1882.6793, 3696.5371, 32.6095, 218.7509),
                label = 'rent_bike'
            }
        }
    }
}

-- Radius (m) that must be free around the spawn point, display vehicles excluded (rayon libre)
Config.SpawnClearRadius = 3.0

-- Max distance (m) between the player and the spawn point to accept a rental, checked by the server
Config.MaxRentDistance = 20.0

-- Max model loading time in ms (délai de chargement)
Config.ModelTimeout = 5000

-- Display vehicles are lowered by this many metres (abaissement)
Config.DisplayZOffset = 0.2

-- Model that gives keys (vehicle_keys, only if it runs) (modèle qui donne des clés)
Config.KeysModel = 'ventoso'

-- Notification duration in ms (durée des notifications)
Config.NotifyDuration = 5000
