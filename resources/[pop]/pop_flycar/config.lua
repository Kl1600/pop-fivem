Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'      -- 'fr' | 'en' | 'es' | 'de' | 'ar'
Config.Debug = false
Config.Framework = 'auto'
Config.Inventory = 'auto'
Config.Target    = 'auto' -- the fly option is added to every vehicle with ox_target / qb-target
Config.Notify    = 'auto'
Config.AccentColor = '#F57893'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- Unbbound (AllSide): permission "pop_flycar.use" in the admin menu, notifications, ADMIN logs.
Config.Unbbound = true

------------------------------------------------------------------------
-- pop_flycar : véhicule volant (staff)
------------------------------------------------------------------------

-- Who may fly: ACE pop.admin, framework admin group, Unbbound permission "pop_flycar.use",
-- or one of these groups (ESX / QBCore group name).
Config.StaffGroups = { 'admin', 'superadmin', 'mod', 'moderator', 'god' }

-- Also as a command / key (in the driver seat). nil = no command. The key is changeable by
-- each player in Settings > Key Bindings > FiveM.
Config.Command = 'vol'
Config.DefaultKey = '' -- e.g. 'F10'; empty = no default key

-- Flight (m/s, degrees per second).
Config.Flight = {
    speed      = 35.0,  -- cruise speed (W / S)
    boost      = 80.0,  -- with Shift
    climb      = 12.0,  -- Space up / Ctrl down
    turn       = 90.0,  -- A / D
    smoothing  = 2.5,   -- how fast the speed follows the keys (higher = snappier)
    tilt       = 8.0,   -- nose down / up when moving forward / backward (look only)
}

-- Vehicle classes that can never fly (trains = 21).
Config.BlockedClasses = { [21] = true }
