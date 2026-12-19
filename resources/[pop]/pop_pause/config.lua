Config = {}

-- Langue : en, fr, es, de, it, pt, nl, pl, tr, ar (une clé absente retombe sur 'en').
Config.Locale = 'fr'

-- Affiche les messages de diagnostic dans la console.
Config.Debug = false

-- 'auto' détecte ce qui est lancé. Sinon, forcer :
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto' -- 'framework' | 'ox_lib' | 'pop' | 'native'

-- Couleur d'accent du kit d'interface (web/kit). Les scripts existants gardent leurs couleurs d'origine.
Config.AccentColor = '#5695C8'

-- Avec pop_inventory, l'argent liquide est cet objet (Bridge.GetMoney/AddMoney/RemoveMoney 'cash').
Config.CashItem = 'cash'

-- Touches (numéros de contrôle GTA : https://docs.fivem.net/docs/game-references/controls/).
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- prompt natif (sans ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- annuler une barre de progression
}

-- Anti-spam des callbacks : appels max par seconde, par joueur et par callback (0 = illimité).
Config.CallbackRateLimit = 10

-- ===== POP Pause =====
-- Nom affiché en haut du menu.
Config.ServerName = 'POP Roleplay'
-- Liens ouverts dans le navigateur du joueur (laisser vide pour cacher la tuile / le bouton).
Config.StoreUrl = ''
Config.DiscordUrl = ''
-- Signalements de bug : longueur max, délai entre deux envois (secondes).
-- Webhook Discord : jamais dans le dépôt, convar serveur `set pop_pause_webhook "https://..."`.
Config.Report = { MaxLength = 600, Cooldown = 120 }
-- Réglages par défaut d'un nouveau joueur (gardés ensuite sur son PC, KVP).
Config.Defaults = { hud = true, minimap = true, cinema = false, blur = true }
