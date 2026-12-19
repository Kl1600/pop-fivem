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
Config.AccentColor = '#5d90ec'

-- Avec pop_inventory, l'argent liquide est cet objet (Bridge.GetMoney/AddMoney/RemoveMoney 'cash').
Config.CashItem = 'cash'

-- Touches (numéros de contrôle GTA : https://docs.fivem.net/docs/game-references/controls/).
Config.Keys = {
    Interact = { control = 38, label = 'E' }, -- prompt natif (sans ox_target / qb-target)
    Cancel   = { control = 73, label = 'X' }, -- annuler une barre de progression
}

-- Anti-spam des callbacks : appels max par seconde, par joueur et par callback (0 = illimité).
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- POP Notepad (carnet, imprimante, document imprimé)
------------------------------------------------------------------------

-- Item names (noms des objets) : à adapter si ton inventaire les nomme autrement.
Config.Items = {
    notepad  = 'notepad',        -- carnet : écrire une page puis l'arracher
    printer  = 'printer',        -- imprimante : imprimer des copies (consomme du papier)
    paper    = 'paper',          -- rame de papier : 1 feuille par copie
    document = 'print_document', -- document : se lit, se donne, se jette
}

-- Text limits (longueurs maximales).
Config.MaxTitle = 60
Config.MaxText  = 1500
Config.MaxCopies = 5 -- imprimante : copies par impression
Config.MaxOfficialText = 6000 -- documents créés par d'autres scripts (contrat de travail…)

-- Seconds between two pages / prints for one player (anti-spam).
Config.Cooldown = 3

-- Writing animation (animation pendant l'écriture). false pour aucune.
Config.WriteScenario = 'CODE_HUMAN_MEDIC_TIME_OF_DEATH'
