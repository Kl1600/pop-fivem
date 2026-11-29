Config = {}

------------------------------------------------------------------------
-- Common POP settings, do not remove (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'       -- 'fr', 'en', 'es', 'de', 'ar'
Config.Debug = false       -- console logs (journal console)
Config.Framework = 'auto'  -- 'auto' | 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'  -- 'auto' | 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto'  -- 'auto' | 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'  -- pop_notify if running (pop_notify s'il est lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_enterprisegarage
------------------------------------------------------------------------
-- Command that opens the nearest garage (commande qui ouvre le garage le plus proche).
-- The server still checks job and distance (le serveur vérifie job et distance).
Config.Command = 'entreprisegarage'

-- Key to open the menu inside the zone, 38 = E (touche d'ouverture dans la zone).
Config.OpenKey = 38

-- Marker color and draw distance (couleur du marker et distance d'affichage).
Config.MarkerColor   = { 60, 140, 255 }
Config.DrawDistance  = 15.0

-- Server checks (contrôles serveur).
Config.UseDistance   = 40.0 -- player near the interaction point or the spawn (joueur au point ou à la sortie)
Config.StoreDistance = 8.0  -- player next to the vehicle to store (joueur à côté du véhicule)

-- Vehicle key item with a "plate" metadata, nil to disable (objet clé avec métadonnée plate, nil pour désactiver).
-- Given when a vehicle leaves, taken back when it is stored. Needs an inventory with metadata.
Config.KeyItem = 'carkeys'

-- ─────────────────────────────────────────────────────────────────────────────
-- COMPANY GARAGES (garages entreprise)
-- Each garage belongs to one job. Vehicles are a persistent FLEET (table
-- enterprise_garage_vehicles). Out of the garage, pop_vehiclepersistence saves them
-- if it runs; stored, they leave the world until the next time they go out.
-- (Chaque garage est réservé à un job. La flotte est persistante.)
--
--   job      = allowed job name (job autorisé)
--   label    = name shown in the menu, must be unique (nom affiché, unique)
--   coords   = interaction point (point d'interaction)
--   spawn    = vector4 where vehicles leave (sortie des véhicules)
--   blip     = { sprite, color, scale } or nil for no blip
--   vehicles = fleet: { model = spawn name, label = name } (flotte)
-- ─────────────────────────────────────────────────────────────────────────────
Config.Garages = {
    {
        job    = 'police',
        label  = 'Garage LSPD',
        coords = vector3(454.6, -1017.4, 28.4),
        spawn  = vector4(438.6, -1018.6, 28.4, 90.0),
        blip   = { sprite = 357, color = 38, scale = 0.8 },
        vehicles = {
            { model = 'police',  label = 'Cruiser' },
            { model = 'police2', label = 'Buffalo' },
            { model = 'police3', label = 'Interceptor' },
            { model = 'policeb', label = 'Moto' },
        },
    },
    {
        job    = 'ambulance',
        label  = 'Garage EMS',
        coords = vector3(294.9, -574.6, 43.2),
        spawn  = vector4(294.6, -603.9, 43.1, 0.0),
        blip   = { sprite = 357, color = 1, scale = 0.8 },
        vehicles = {
            { model = 'ambulance', label = 'Ambulance' },
            { model = 'ambulance', label = 'Ambulance 2' },
        },
    },
}
