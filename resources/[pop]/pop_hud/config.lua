Config = {}

------------------------------------------------------------------------
-- Common POP settings (réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'        -- 'fr' | 'en' | 'es' | 'de' | 'ar' (fallback: en)
Config.Debug = false
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- pop_notify if started (si lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_hud
------------------------------------------------------------------------

Config.StatusRefresh = 200   -- ms between two reads of health / hunger / thirst / voice (sent only on change)
Config.RadarRefresh  = 200   -- ms between two re-applications of the minimap settings
Config.RadarZoom     = 1100  -- fixed minimap zoom (zoom fixe de la mini-carte)

-- Round minimap position (position de la mini-carte ronde, texture stream/circlemap.ytd)
Config.Minimap = {
    { 'minimap',      'L', 'B', -0.0045, 0.002, 0.150, 0.18888 },
    { 'minimap_mask', 'L', 'B', 0.021, 0.032, 0.1112, 0.159 },
    { 'minimap_blur', 'L', 'B', -0.0005, 0.008, 0.199999, 0.272 },
}
