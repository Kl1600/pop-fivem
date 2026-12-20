# pop_admin

Menu admin en liste façon GTA pour ESX Legacy : en haut à gauche de l'écran, piloté au clavier, sans curseur (on peut continuer à se déplacer).

## Touches
- **F6** : ouvrir / fermer (`Config.OpenKey`)
- **↑ ↓** : naviguer (maintenir pour défiler) · **← →** : changer une option
- **Entrée** : valider · **Retour arrière / Échap** : revenir en arrière
- Les champs texte (raison, montant, recherche…) s'ouvrent avec **Entrée** et se valident avec **Entrée**.
- Les actions dangereuses (tuer, kick, ban, suppressions) demandent un second appui sur **Entrée**.
- **F7** : noclip (`Config.NoclipKey`) · **F** (en mode spec) : options sur le joueur visé (`Config.SpecKey`)

## Personnel
Noclip, godmode, invisible, soin, réanimation, réparation, TP GPS, nettoyage,
spawn véhicule et **Mode Spec** (point central ; viser un joueur affiche ses options).

## Sous-menus
- **Joueurs** : aller/amener/spectate/geler/soigner/réanimer/tuer/kick/ban, argent, job, groupe, give item.
- **Zones map** : ouvre l'éditeur **MapZones**.
- **Items** : catalogue (fourni par `pop_inventory`), give à soi ou à un joueur.
- **Personnages** :
  - *Double personnage (staff)* : sauvegarde l'apparence (skin) actuelle du staff côté serveur
    (fichier `staff_characters.json`, clé = licence) et permet de la **réincarner** à tout moment ;
    incarner applique le skin et le persiste comme apparence active (`esx_skin:save`).
  - *Positions enregistrées* : positions + modèles de ped (stockage local navigateur).
- **Véhicules** : liste des véhicules persistants (`persistent_vehicles`), aller / supprimer.
- **Temps & Météo** : heure, gel, blackout, météo — synchronisés à tous les joueurs.
- **Jobs** : se donner un job, créer un job, ajouter un grade, créditer la société, supprimer.
- **Logs** : journal des déconnexions — pour chaque joueur qui quitte, la raison est
  catégorisée (**Quitté / Alt+F4**, **Timeout**, **Crash**, **Kick**, **Ban**) avec l'heure,
  l'identifiant, et l'admin responsable pour les kick/ban. Filtres par catégorie, recherche,
  bouton « Aller » au point de déconnexion, et « Vider ». Persistés dans `disconnect_logs.json`
  (taille max : `Config.LogsMax`).

## Accès
Autorisé si groupe ESX ∈ `Config.AdminGroups`, ou permission ACE de `Config.AcePermissions`,
ou identifiant listé dans `Config.AdminIdentifiers`.

## Dépendances
- `es_extended`, `oxmysql` (requis)
- `skinchanger`, `esx_skin` (double personnage : lecture/écriture de l'apparence)
- `pop_inventory` (catalogue d'items ; les admins doivent aussi passer son contrôle
  `pop_inventory.admin` / `Config.AdminIdentifiers` pour que la liste d'items se charge)
- `pop_vehiclepersistence` (table `persistent_vehicles`)
- `MapZones`, `notification` (optionnels)

## Installation
Placer dans `[management]/pop_admin` puis `ensure pop_admin` (après es_extended et pop_inventory).

## Affichage et rôles (19/12/2026)
- **Affichage du menu** (Outils) : *Liste* (en haut à gauche, au clavier, comme avant) ou *Grand* (panneau centré à la souris,
  colonne des sections à gauche). Choix gardé sur le PC de chaque admin ; défaut : `Config.MenuStyle`.
- **Gestion des rôles** (en mode Petit : dans la liste au clavier ; en mode Grand : panneau de la même taille que le menu) : hiérarchie par niveau, permissions par rôle (`Config.Permissions`), membres, création / suppression.
  On ne modifie et n'attribue que des rôles de niveau inférieur au sien, et on ne donne pas une permission qu'on n'a pas.
  Rôles par défaut : `Config.DefaultRoles` (créés au premier démarrage, tables `pop_admin_roles`, `pop_admin_members`).
  Les groupes ESX existants reçoivent un rôle via `Config.GroupRoles` tant qu'aucun rôle n'est attribué dans le menu.
- **Accès total** : console, ACE `pop_admin.full` ou `Config.AcePermissions`, et la convar `pop_admin_owners`
  (`set pop_admin_owners "license:xxx,license:yyy"` dans server.cfg). Aucun identifiant dans le dépôt.
- Autres scripts : `exports.pop_admin:HasPermission(src, 'players.ban')`, `exports.pop_admin:GetLevel(src)`.

## v2 (20/12/2026) : tableau de bord, reports, sanctions, téléportations, logs Discord
- **Tableau de bord** (en tête du menu) : joueurs, staff en service (interrupteur « En service »), reports ouverts, sanctions du jour, ressources, heure / météo.
- **Reports** : `/report <texte>` pour les joueurs ; le staff en service est alerté (son), prend en charge, répond, va au joueur ou l'amène, clôture. Historique en base (`pop_admin_reports`).
- **Sanctions** : avertir (message plein écran), expulser (avec motif), bannir (durées `Config.BanDurations`). Tout est enregistré (`pop_admin_sanctions`), recherche par nom ou license, levée de ban. `bans.json` est importé une fois puis vidé. Personne ne peut sanctionner un staff de niveau égal ou supérieur.
- **Téléportations** partagées par le staff (`pop_admin_teleports`), position lue par le serveur.
- **Logs Discord** : une convar par catégorie, jamais dans le dépôt :
  ```
  set pop_admin_webhook "https://discord.com/api/webhooks/..."            # secours
  set pop_admin_webhook_sanctions "..."   # aussi : _money, _items, _roles, _reports, _connections
  ```
- 9 nouvelles permissions, ajoutées automatiquement aux rôles existants qui avaient déjà tout.
- Chaque écran existe en affichage Petit (liste) et Grand (panneaux). Nécessite oxmysql et MySQL 5.7+ / MariaDB 10.2+.

## Langues / Languages
`Config.Locale` : `fr` (défaut), `en`, `es`, `de`, `ar` (droite à gauche). Textes dans `locales/*.lua` (mêmes clés partout, `en` en secours).
Les libellés des permissions viennent des clés `perm_*` ; ceux de `Config.Permissions` ne servent qu'en secours.
