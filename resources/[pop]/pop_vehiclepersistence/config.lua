Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'        -- 'fr' | 'en' | 'es' | 'de' | 'ar'
Config.Debug = false        -- console logs (journaux console)
Config.Framework = 'auto'   -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'   -- 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto'   -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'   -- pop_notify if running (pop_notify s'il est lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_vehiclepersistence
------------------------------------------------------------------------

-- true: a vehicle is saved only if the player holds the matching 'carkeys' item of
-- pop_inventory. Used only when pop_inventory is running; otherwise it behaves like false.
-- false: every vehicle a player drives is saved, keys or not.
-- (true : seul un joueur avec la clé 'carkeys' de pop_inventory fait sauvegarder le véhicule,
--  seulement si pop_inventory est lancé ; false : tout véhicule conduit est sauvegardé.)
Config.UseTabInventory = true

-- Maximum lifetime of a vehicle WITHOUT player interaction, in DAYS.
-- An unused vehicle is then deleted (database + world). Interaction = enter, drive
-- or save the vehicle; simply joining the server does NOT count. 0 = never expire.
-- (Durée max sans utilisation, en jours ; la connexion ne compte pas ; 0 = illimité.)
Config.MaxPersistenceDays = 30

-- Identifier stored as vehicle owner (owner_id):
--   'license'   = Rockstar license (universal, recommended, framework independent)
--   'framework' = ESX identifier / QB-Qbox citizenid
-- Set it BEFORE going live: changing it on an existing database detaches the
-- vehicles already saved (their owner_id will no longer match).
-- (À fixer avant la mise en service.)
Config.OwnerKey = 'license'

-- Advanced hooks (leave nil for automatic behaviour) (crochets avancés) :
--   Config.CustomIdentifier = function(src) return ... end   -- server side
--   Config.CustomNotify     = function(msg, ntype) ... end    -- client side
Config.CustomIdentifier = nil
Config.CustomNotify     = nil

-- Key check (opt-in). nil = default behaviour:
--   UseTabInventory = true and pop_inventory running -> keys from pop_inventory ('carkeys')
--   otherwise                                         -> every driven vehicle is saved
-- Define this function to plug your own key system (qb-vehiclekeys, custom, ...).
-- Receives (src, plate), must return true/false, and fully replaces the pop_inventory check.
-- (Branche ton propre système de clés.) Example :
--   Config.HasVehicleKey = function(src, plate)
--       return exports['my_keys']:HasKey(src, plate)
--   end
Config.HasVehicleKey = nil

-- Radius (m) around players in which saved vehicles appear (rayon d'apparition).
Config.CullRadius = 250.0

-- Max distance (m) between a player and the vehicle whose data he sends.
-- (Distance max entre le joueur et le véhicule dont il envoie les données.)
Config.MaxClientDistance = 75.0
