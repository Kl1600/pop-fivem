Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove) (réglages communs POP)
------------------------------------------------------------------------
Config.Locale = 'fr'       -- 'fr' | 'en' | 'es' | 'de' | 'ar' (en = fallback)
Config.Debug = false       -- extra console logs (logs de debug)
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- pop_notify if started (pop_notify s'il est lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_chat
------------------------------------------------------------------------

Config.Distance = 20.0      -- range (m) in which players see the /me (distance du /me)
Config.Cooldown = 2000      -- min ms between two /me of the same player (délai entre deux /me)
Config.MaxLength = 200      -- max message length (longueur max)
Config.DisplayTime = 6000   -- ms shown above the head (durée d'affichage)

-- Staff chat: /staff message (or /sc), visible to staff only, same rule as the admin menu (chat staff).
Config.StaffCommands = { 'staff', 'sc' }
Config.StaffColor = { 93, 144, 236 }   -- server blue (bleu du serveur)
Config.StaffLogColor = { 160, 160, 170 } -- admin actions announced to staff (actions admin)
