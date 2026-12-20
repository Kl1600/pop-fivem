Config = {}

-- Language / langue : 'fr', 'en', 'es', 'de', 'ar' (texts in locales/, textes dans locales/).
Config.Locale = 'fr'

-- =====================================================================
--  COMMON POP SETTINGS (réglages communs POP, lus par bridge/, ne pas supprimer)
-- =====================================================================
Config.Debug     = false
Config.Framework = 'auto'   -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'   -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'   -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'   -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem  = 'cash'   -- cash item when pop_inventory runs (objet argent liquide avec pop_inventory)
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- =====================================================================
--  ACCÈS / PERMISSIONS
-- =====================================================================
-- Groupes ESX autorisés à ouvrir le menu.
Config.AdminGroups = {
    ['owner']      = true,
    ['superadmin'] = true,
    ['admin']      = true,
    ['mod']        = true,
}

-- En complément des groupes ESX, ces permissions ACE donnent aussi accès.
Config.AcePermissions = {
    'pop_admin.menu',
    'group.admin',
}

-- Identifiants (license:, steam:, discord:, fivem:) toujours autorisés, avec accès total.
-- Jamais dans le dépôt : les mettre dans server.cfg avec la convar
--   set pop_admin_owners "license:xxxx,license:yyyy"
Config.AdminIdentifiers = {}

-- =====================================================================
--  TOUCHES
-- =====================================================================
Config.OpenKey    = 'F6'   -- ouvre / ferme le menu
Config.SpecKey    = 'F'    -- (en mode spec) déclenche les options sur la cible visée
Config.NoclipKey  = 'F7'   -- active / désactive le noclip (admin uniquement)

-- =====================================================================
--  GÉNÉRAL
-- =====================================================================
Config.DefaultView   = 'quick'  -- (conservé pour compatibilité, non utilisé par le menu liste)
Config.NoclipSpeed    = 1.0
Config.SpecMaxDist    = 80.0     -- portée du raycast du mode spec (m)

-- Météos disponibles (gestion du temps style easytime).
Config.Weathers = {
    'EXTRASUNNY', 'CLEAR', 'CLOUDS', 'OVERCAST', 'SMOG', 'FOGGY',
    'RAIN', 'THUNDER', 'CLEARING', 'NEUTRAL', 'SNOW', 'BLIZZARD',
    'SNOWLIGHT', 'XMAS', 'HALLOWEEN',
}

-- État du temps au démarrage du serveur.
Config.DefaultTime = { hour = 12, minute = 0, frozen = false }
Config.DefaultWeather = 'EXTRASUNNY'

-- Modèles de ped proposés pour « incarner » un perso admin.
Config.PedModels = {
    { label = 'Joueur (Michael)', model = 'player_zero' },
    { label = 'Joueur (Franklin)', model = 'player_one' },
    { label = 'Joueur (Trevor)',   model = 'player_two' },
    { label = 'Agent FIB',         model = 's_m_m_fibsec_01' },
    { label = 'Policier',          model = 's_m_y_cop_01' },
    { label = 'Médecin',           model = 's_m_m_doctor_01' },
    { label = 'Costume noir',      model = 'a_m_y_business_01' },
    { label = 'Civil aléatoire',   model = 'a_m_y_skater_01' },
}

-- Véhicules rapides du menu rapide.
Config.QuickVehicles = {
    'adder', 'sultanrs', 'kuruma', 'baller', 'police', 'ambulance',
}

-- =====================================================================
--  LOGS DE DÉCONNEXION
-- =====================================================================
-- Nombre maximum d'entrées conservées (les plus anciennes sont purgées).
Config.LogsMax = 300

-- =====================================================================
--  RÔLES ET PERMISSIONS (menu « Gestion des rôles »)
-- =====================================================================
-- Affichage du menu par défaut : 'list' (liste façon GTA, en haut à droite) ou 'big' (grand panneau à la souris).
-- Chaque admin peut changer le sien dans Outils > Affichage du menu (gardé sur son PC).
Config.MenuStyle = 'list'

-- Accès total (rang le plus haut) : console, ACE ci-dessous, et identifiants de Config.AdminIdentifiers
-- ou de la convar serveur `pop_admin_owners` (liste séparée par des virgules, à mettre dans server.cfg).
Config.FullAccessAce = 'pop_admin.full'

-- Les groupes existants (ESX, permission qb-core, ou ACE group.<nom> avec Qbox / standalone) reçoivent ce rôle
-- tant qu'aucun rôle n'a été attribué dans le menu. qb-core 'god' compte comme 'superadmin'.
Config.GroupRoles = { owner = 'founder', superadmin = 'director', admin = 'admin', mod = 'moderator' }

-- Permissions disponibles (clé, libellé). Le libellé affiché vient de locales/ (clé perm_<permission>, points remplacés par _) ;
-- celui-ci ne sert qu'en secours si la clé manque.
Config.Permissions = {
    { 'menu',             'Accès au menu staff' },
    { 'self',             'Actions sur soi (godmode, invisible, soins)' },
    { 'noclip',           'Noclip' },
    { 'players.view',     'Accès à la liste des joueurs' },
    { 'players.info',     'Voir les informations d’un joueur' },
    { 'players.teleport', 'Se téléporter / amener un joueur' },
    { 'players.spectate', 'Observer un joueur' },
    { 'players.freeze',   'Geler un joueur' },
    { 'players.heal',     'Soigner / réanimer un joueur' },
    { 'players.kill',     'Tuer un joueur' },
    { 'players.kick',     'Expulser un joueur' },
    { 'players.ban',      'Bannir un joueur' },
    { 'players.warn',     'Avertir un joueur' },
    { 'players.money',   'Donner / retirer de l’argent' },
    { 'players.items',    'Donner des items' },
    { 'players.job',      'Changer le métier d’un joueur' },
    { 'vehicles',         'Véhicules (apparition, réparation, suppression)' },
    { 'world',            'Heure, météo et blackout' },
    { 'jobs.manage',      'Gestion des entreprises (jobs, grades, sociétés)' },
    { 'chars',            'Personnages staff' },
    { 'logs',             'Logs de déconnexion' },
    { 'tools',            'Éditeurs (zones, portes)' },
    { 'roles.view',       'Voir la gestion des rôles' },
    { 'roles.assign',     'Attribuer un rôle à un joueur' },
    { 'roles.manage',     'Créer / modifier / supprimer des rôles' },
    { 'dashboard',        'Tableau de bord' },
    { 'reports.view',     'Voir les reports et recevoir les alertes' },
    { 'reports.manage',   'Prendre en charge, répondre et clôturer les reports' },
    { 'sanctions.view',   'Voir l’historique des sanctions' },
    { 'sanctions.unban',  'Lever un bannissement' },
    { 'teleports.use',    'Utiliser les téléportations du staff' },
    { 'teleports.manage', 'Enregistrer et supprimer des téléportations' },
    { 'logs.discord',     'État et test des logs Discord' },
}

-- Rôles créés au premier démarrage (modifiables ensuite en jeu). perms = '*' : toutes.
Config.DefaultRoles = {
    { key = 'founder',    label = 'Fondateur',      level = 100, perms = '*' },
    { key = 'director',   label = 'Directeur',      level = 90,  perms = '*' },
    { key = 'admin',      label = 'Administrateur', level = 80,  perms = { 'menu', 'self', 'noclip', 'players.view', 'players.info', 'players.teleport', 'players.spectate', 'players.freeze', 'players.heal', 'players.kill', 'players.kick', 'players.ban', 'players.money', 'players.items', 'players.job', 'vehicles', 'world', 'jobs.manage', 'chars', 'logs', 'tools', 'roles.view', 'roles.assign',
        'players.warn', 'dashboard', 'reports.view', 'reports.manage', 'sanctions.view', 'sanctions.unban', 'teleports.use', 'teleports.manage', 'logs.discord' } },
    { key = 'supervisor', label = 'Superviseur',    level = 70,  perms = { 'menu', 'self', 'noclip', 'players.view', 'players.info', 'players.teleport', 'players.spectate', 'players.freeze', 'players.heal', 'players.kick', 'players.ban', 'vehicles', 'logs', 'roles.view',
        'players.warn', 'dashboard', 'reports.view', 'reports.manage', 'sanctions.view', 'sanctions.unban', 'teleports.use', 'teleports.manage' } },
    { key = 'moderator',  label = 'Modérateur',     level = 50,  perms = { 'menu', 'self', 'noclip', 'players.view', 'players.info', 'players.teleport', 'players.spectate', 'players.freeze', 'players.heal', 'players.kick', 'logs',
        'players.warn', 'dashboard', 'reports.view', 'reports.manage', 'sanctions.view', 'teleports.use' } },
    { key = 'support',    label = 'Support',        level = 30,  perms = { 'menu', 'noclip', 'players.view', 'players.teleport', 'players.heal',
        'dashboard', 'reports.view', 'reports.manage', 'teleports.use' } },
    { key = 'helper',     label = 'Helper',         level = 10,  perms = { 'menu', 'players.view', 'players.teleport',
        'reports.view', 'reports.manage', 'teleports.use' } },
}

-- =====================================================================
--  STAFF, REPORTS, SANCTIONS, TÉLÉPORTATIONS
-- =====================================================================
Config.DutyDefault      = true   -- staff « en service » à la connexion (reçoit les alertes de reports)
Config.DashboardRefresh = 10     -- secondes entre deux actualisations du tableau de bord affiché

Config.Reports = {
    Command     = 'report',  -- commande joueur : /report <texte>
    Cooldown    = 60,        -- secondes entre deux nouveaux reports d'un même joueur
    MinLength   = 5,         -- caractères minimum
    MaxLength   = 250,       -- caractères maximum par message
    MaxMessages = 30,        -- messages maximum par report
    KeepDays    = 30,        -- reports clôturés gardés N jours
}

-- Durées de ban proposées dans le menu (minutes, 0 = permanent). Le serveur refuse toute autre durée.
Config.BanDurations = { 0, 60, 1440, 10080, 43200 }

Config.Teleports = { Max = 100 }  -- positions partagées maximum

-- Logs Discord : AUCUN réglage ici. Webhooks dans server.cfg (voir README) :
--   set pop_admin_webhook_sanctions "https://discord.com/api/webhooks/..."  (et _money, _items, _roles, _reports, _connections)
--   set pop_admin_webhook "..."  (facultatif : secours pour toutes les catégories)
