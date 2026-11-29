Config = {}

-- Display-only script, no framework needed (script d'affichage, sans framework).
Config.Locale = 'fr'   -- fr, en, es, de, ar
Config.Debug = false

-- Speed unit: km/h by default; set the convar sh_miles to 1 for mph (unité : convar sh_miles à 1 pour les mph).
Config.UseMetric = GetConvarInt('sh_miles', 0) == 0

Config.RefreshDriving = 150  -- ms between two updates while driving (en conduite)
Config.RefreshIdle    = 750  -- ms while the speedometer is hidden (compteur caché)
Config.MileageTicks   = 7    -- mileage (pop_kilometrage, optional) is read every N updates (~1 s)
