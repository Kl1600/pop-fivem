Config = {}

-- Touche par défaut (chaque joueur peut la changer dans Paramètres > Raccourcis > FiveM).
Config.Key = 'F1'
Config.Command = 'pop_showcase'          -- commande tapée dans le chat : /pop_showcase
Config.KeyCommand = 'pop_showcase_f1'   -- liée à la touche ; nouveau nom pour que F1 remplace l'ancien F6 enregistré

-- Qui peut ouvrir la vitrine : les admins reconnus par pop_admin (groupes ESX owner, superadmin, admin),
-- ou l'ACE ci-dessous :  add_ace group.admin pop.showcase allow
-- Mettre AdminOnly à false pour l'ouvrir sans droit (serveur de test uniquement).
Config.AdminOnly = true
Config.Ace = 'pop.showcase'

-- Langue des démos au démarrage ('fr', 'en', 'es', 'de', 'ar').
Config.Locale = 'fr'

-- Masque la mini-carte pendant la vitrine (captures plus propres).
Config.HideRadar = true

-- Scripts POP dont on peut afficher la vraie NUI. Le fichier de langue est lu
-- dans <ressource>/locales/<langue>.lua (repli sur en).
Config.Resources = {
    'pop_inventory',
    'pop_ems',
    'pop_mechanic',
    'pop_impound',
    'pop_vehicleshop',
    'pop_charcreator',
}

Config.Debug = false
