Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
-- Language: fr, en, es, de, ar (a missing key falls back to 'en'). (Langue du serveur.)
Config.Locale = 'fr'
-- Print debug messages in the console. (Messages de diagnostic.)
Config.Debug = false
-- 'auto' detects what is running. Otherwise force: (Détection automatique, sinon forcer :)
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | ...
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- pop_notify if running, else framework / ox_lib / native
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_emotes
------------------------------------------------------------------------

-- Default keys (RegisterKeyMapping: each player can change them in the GTA settings).
-- (Touches par défaut, modifiables par chaque joueur.)
Config.MenuKey   = 'F5'        -- animation menu (/animenu)
Config.CrouchKey = 'lcontrol'  -- crouch (+crouch)

-- Shared emote (/nearby) and copy: radius to find the closest player (client side).
-- (Distance pour trouver le joueur le plus proche.)
Config.NearbyRadius = 3.0
-- Server checks: max distance between both players and how long a request stays valid.
-- (Contrôles serveur : distance max et durée de validité d'une demande.)
Config.ShareMaxDistance = 10.0
Config.ShareRequestTTL  = 15     -- seconds (secondes)
-- Time to accept a shared emote (Y key). (Temps pour accepter, touche Y.)
Config.ShareAcceptTime  = 5000   -- ms

-- Compatibility with the emote lists (RPEmotes format): shared/emotes.lua reads
-- Config.Languages[Config.MenuLanguage][key] for effect texts (PtfxInfo).
-- The key is returned as is. Do not remove: the emote lists need it to load.
-- (Compatibilité avec les listes d'emotes : ne pas supprimer, sinon le chargement échoue.
--  Les textes du menu passent par locales/ et Config.Locale.)
Config.MenuLanguage = 'en'
Config.Languages = setmetatable({}, {
    __index = function()
        return setmetatable({}, {
            __index = function(_, term) return tostring(term or '') end
        })
    end
})
