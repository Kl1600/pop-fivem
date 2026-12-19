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
Config.AccentColor = '#ffffff'

-- Avec pop_inventory, l'argent liquide est cet objet (Bridge.GetMoney/AddMoney/RemoveMoney 'cash').
Config.CashItem = 'cash'

-- Touches (numéros de contrôle GTA : https://docs.fivem.net/docs/game-references/controls/).
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- prompt natif (sans ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- annuler une barre de progression
}

-- Anti-spam des callbacks : appels max par seconde, par joueur et par callback (0 = illimité).
Config.CallbackRateLimit = 10

-- ===== POP Skillcheck =====
-- Difficultés prêtes à l'emploi : taille de la zone (degrés), vitesse de l'aiguille (tours / seconde), manches.
Config.Difficulty = {
    easy   = { zone = 70, speed = 0.55, rounds = 2 },
    medium = { zone = 48, speed = 0.75, rounds = 3 },
    hard   = { zone = 30, speed = 1.0,  rounds = 4 },
}
-- Touche affichée (la NUI écoute aussi Espace et clic gauche).
Config.KeyLabel = 'E'
-- Commande de test (/skillcheck easy|medium|hard), active seulement si Config.Debug = true.
Config.TestCommand = 'skillcheck'
