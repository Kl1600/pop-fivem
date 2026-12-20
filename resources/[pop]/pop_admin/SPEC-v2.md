# pop_admin : SPEC v2 (cahier des charges des ajouts)

Contrat commun aux devs Serveur, Client et NUI, qui travaillent en parallèle sans se parler.
Les noms (events, callbacks NUI, messages, clés, tables, colonnes) sont **exacts** : ne pas les changer.
Base : pop_admin actuel (menu « Petit » au clavier + « Grand » à la souris, rôles en base, ESX).

---

## 0. Principes (à relire avant de coder)

- **Même pattern que l'existant** : NUI `post(nom)` → `RegisterNUICallback(nom)` → `TriggerServerEvent('pop_admin:<domaine>:<action>')`
  → le serveur vérifie la permission → `TriggerClientEvent('pop_admin:<domaine>:<réponse>')` → `AdminSend(<message>)` → NUI.
  Pas de système de callbacks dans cette v2 (pop_admin n'a pas `shared/callback.lua` ; il viendra avec la migration au gabarit POP).
- **Nommage des events** : on garde la convention déjà en place dans pop_admin (`pop_admin:roles:save`), le sens est donné par les tableaux du §3.
- **Serveur seul juge** : chaque event serveur commence par `if not Need(src, '<perm>') then return end` (fonction existante de `server/main.lua`,
  à rendre globale, voir §3.0). Aucune donnée de position, de nom ou de durée venant du client n'est crue sans contrôle.
- **Deux affichages pour chaque nouvel écran** :
  - **Petit** : écran(s) dans `MENUS` (`html/app.js`), navigation clavier comme le reste.
  - **Grand** : panneau dédié à la souris, même gabarit que la gestion des rôles (`#roles`) : carte 63vw × 72vh, colonne à gauche, contenu à droite.
    Dans le menu principal en Grand, l'entrée est un `btn(...)` qui ouvre le panneau (exactement comme `Gestion des rôles`).
  - Les petits écrans « techniques » (Avertir, Expulser, Logs Discord) restent seulement dans `MENUS` : en Grand, le moteur affiche déjà `MENUS` dans la grande carte, ils existent donc dans les deux.
- **Textes** : en français dans le code pour l'instant (tutoiement, jamais de tiret long « — »). Chaque texte affiché correspond à une clé du §9 :
  le texte écrit dans le code doit être **mot pour mot** la valeur `fr` de la clé, pour que la migration i18n soit un simple remplacement.
- **Identifiant des personnes pour la v2** : la **license Rockstar** (`GetPlayerIdentifierByType(src, 'license')`), indépendante du framework
  et du personnage. Les sanctions, reports et téléportations ne dépendent donc pas d'ESX.
- **~0,00 ms au repos** : aucun nouveau thread permanent, ni client ni serveur (détails §12).

---

## 1. Description et fonctionnalités

### 1.1 Tableau de bord (perm `dashboard`)
Vue d'ensemble, en premier dans le menu principal :
- Joueurs en ligne / places (`GetNumPlayerIndices()` / convar `sv_maxclients`).
- Staff en service / staff connecté (staff = joueur en ligne ayant `menu`).
- Reports ouverts (dont « pris en charge »).
- Sanctions du jour (avertissements + expulsions + bans depuis minuit, heure serveur).
- Ressources : démarrées / total (`GetNumResources()` + `GetResourceState`).
- Heure et météo du jeu (état de `server/main.lua`) + heure réelle du serveur.
- Interrupteur **En service** (mon état), bouton Actualiser. Actualisation automatique toutes les `Config.DashboardRefresh` s **seulement tant que l'écran est affiché**.

**En service** : chaque staff est « en service » ou « hors service » (mémoire serveur, défaut `Config.DutyDefault` à la connexion).
Seul le staff en service reçoit les alertes de reports. L'interrupteur existe aussi dans `Personnel` (Petit et Grand via MENUS).

### 1.2 Reports (perms `reports.view`, `reports.manage`)
- Joueur : commande `/report <texte>` (nom : `Config.Reports.Command`).
  - Pas de report ouvert → crée un report (anti-spam `Config.Reports.Cooldown`).
  - Report déjà ouvert → ajoute le message au même report (5 s minimum entre deux messages, `Config.Reports.MaxMessages` au plus).
  - Le joueur est notifié : envoi, prise en charge, réponse du staff, clôture.
- Staff :
  - Alerte (notification + son) à chaque nouveau report et nouveau message, pour le staff **en service** ayant `reports.view`.
  - Liste des reports ouverts (libre / pris en charge par X), détail avec la conversation.
  - **Prendre en charge** (ou reprendre celui d'un autre, avec confirmation), **Répondre** (le joueur reçoit le texte), **Aller au joueur**,
    **Amener le joueur** (réutilisent `playerAction` goto / bring, donc la perm `players.teleport`), **Clôturer**.
  - **Historique** : 50 derniers reports clôturés, consultables en lecture seule.
- Les reports sont en base : un restart ne perd rien. Un joueur qui se reconnecte retrouve son report ouvert (match par license).
- Reports clôturés supprimés après `Config.Reports.KeepDays` jours (au démarrage).

### 1.3 Historique des sanctions (perms `players.warn`, `players.kick`, `players.ban`, `sanctions.view`, `sanctions.unban`)
- Nouvelle sanction **Avertissement** (`warn`) : le joueur voit un grand message GTA « AVERTISSEMENT » + le motif (8 s) et une notification.
- Chaque avertissement, expulsion et ban est enregistré en base : type, joueur (license, nom FiveM, nom du personnage), auteur, motif, durée, date.
- Les bans passent de `bans.json` à la base (`pop_admin_sanctions`), avec import automatique de l'ancien fichier.
- Consultation :
  - recherche par nom (FiveM ou personnage) ou par license ; sans recherche : les 30 derniers joueurs sanctionnés ;
  - fiche d'un joueur : compteurs (avertissements, expulsions, bans), ban actif, liste complète ;
  - depuis la fiche d'un joueur connecté (sous-menu `Joueurs > joueur > Sanctions`).
- **Levée de ban** depuis la fiche (si ban actif) : enregistrée (qui, quand), le joueur peut se reconnecter tout de suite.
- **Expulser** demande désormais un motif (écran dédié, comme Bannir).
- **Hiérarchie** : on ne sanctionne pas un joueur de niveau ≥ au sien (`Roles.Level`), sauf accès total. On ne lève pas un ban donné par un niveau supérieur au sien.

### 1.4 Téléportations sauvegardées (perms `teleports.use`, `teleports.manage`)
- Liste **partagée** par tout le staff, en base.
- Enregistrer sa position avec un nom (`teleports.manage`) : la position est lue **par le serveur** (ped du staff), jamais envoyée par le client.
- Se téléporter (`teleports.use`) : en véhicule, le véhicule suit.
- Supprimer (`teleports.manage`, avec confirmation).
- Import unique des anciennes « Positions sauvegardées » locales (localStorage `tab_admin_personas`) : bouton visible seulement s'il en reste ; après import, le localStorage est vidé.
  L'entrée `Personnages > Positions sauvegardées` est retirée du menu (les écrans `positions` / `position` sont supprimés de `MENUS`).

### 1.5 Logs Discord (perm `logs.discord` pour l'écran d'état)
- Six catégories : `sanctions`, `money`, `items`, `roles`, `reports`, `connections`.
- Webhooks lus dans des **convars serveur** (jamais dans le dépôt, jamais dans `config.lua`, jamais envoyés au client) :
  ```cfg
  set pop_admin_webhook_sanctions   "https://discord.com/api/webhooks/..."
  set pop_admin_webhook_money       "..."
  set pop_admin_webhook_items       "..."
  set pop_admin_webhook_roles       "..."
  set pop_admin_webhook_reports     "..."
  set pop_admin_webhook_connections "..."
  set pop_admin_webhook             "..."   # facultatif : secours pour toute catégorie sans webhook propre
  ```
  Toujours `set` (jamais `setr` ni `sets`, qui rendent la valeur visible des clients ou publique).
  Convar vide (et pas de secours) = catégorie désactivée. Les convars sont relues à chaque envoi : un `set` en console suffit, sans restart.
- Envoi en **embed** (titre, couleur par catégorie, champs, horodatage, pied « pop_admin »), regroupés jusqu'à 10 embeds par message, file d'attente par webhook.
- Événements journalisés :

| Catégorie | Quand | Champs |
|---|---|---|
| `sanctions` | warn, kick, ban, levée de ban (menu ou export `AddSanction`) | Staff, Joueur, Motif, Durée (ban), Référence `#id` |
| `money` | `playerAction` money (cash et comptes), `jobSociety` | Staff, Joueur ou Société, Compte, Montant (+/-) |
| `items` | `playerAction` giveitem, `giveSelf` | Staff, Joueur (ou « lui-même »), Item, Quantité |
| `roles` | `roles:save` (création / modif), `roles:delete`, `roles:assign`, `playerAction` setgroup | Staff, Rôle / Groupe, Joueur, Niveau |
| `reports` | création, clôture (avec la conversation, tronquée) | Joueur, Staff, Message(s), Référence `#id` |
| `connections` | arrivée (`playerJoining`), départ (`playerDropped`, catégorie de déconnexion existante + staff si kick/ban) | Joueur, ID, license, Discord (`<@id>` si identifiant discord), Raison |

- Écran d'état (`Outils > Logs Discord`) : chaque catégorie « Configuré » / « Non configuré » et **Envoyer un test**. L'URL n'est jamais affichée.
- **Jamais d'IP** dans les logs Discord.

### 1.6 Hors périmètre v2 (ne pas faire)
Ban hors ligne par license saisie à la main, ban par tokens matériels, « retour à ma position » après un report, rappel automatique des reports non pris,
traduction effective (fichiers `locales/`), passage au `bridge/` POP. Ces points sont préparés (§9, §11) mais pas codés.

---

## 2. Arborescence

```
resources/[pop]/pop_admin/
  fxmanifest.lua          MODIFIÉ  (nouveaux fichiers, ordre ci-dessous, version '2.0.0')
  config.lua              MODIFIÉ  (§8)
  README.md               MODIFIÉ  (section « v2 » : écrans, perms, convars Discord, commande /report)
  SPEC-v2.md              ce fichier
  bans.json               CONSERVÉ (lu une fois pour l'import, puis réécrit à "{}")
  install/pop_admin.sql   NOUVEAU  (les 3 tables du §7, pour installation manuelle)
  server/
    roles.lua             MODIFIÉ  (migration des nouvelles perms §7.4, logs Discord « roles »)
    fw.lua                NOUVEAU  (seul point d'accès framework des nouveaux fichiers, §11)
    discord.lua           NOUVEAU  (table globale Discord)
    staff.lua             NOUVEAU  (table globale Staff : en service, alertes, anti-spam)
    sanctions.lua         NOUVEAU  (table globale Sanctions : bans en mémoire, playerConnecting, historique, import bans.json)
    main.lua              MODIFIÉ  (bans retirés → sanctions.lua ; warn ; motif kick ; hiérarchie ; logs Discord money/items/connections)
    reports.lua           NOUVEAU  (table globale Reports, commande /report)
    teleports.lua         NOUVEAU
    dashboard.lua         NOUVEAU
  client/
    main.lua              MODIFIÉ  (Admin.panelOpen, Admin.duty, callback panelOpen, message config étendu)
    dashboard.lua         NOUVEAU  (tableau de bord, en service, logs Discord)
    reports.lua           NOUVEAU  (staff + côté joueur, suggestion de chat)
    sanctions.lua         NOUVEAU  (historique + affichage de l'avertissement)
    teleports.lua         NOUVEAU
    (timeweather, players, characters, bridge, target : inchangés, sauf players.lua : rafraîchir la liste après 'warn')
  html/
    index.html            MODIFIÉ  (conteneur #panel, scripts et css)
    app.js                MODIFIÉ  (MENUS v2, état S, messages, openPanel)
    panels.js             NOUVEAU  (coquille commune des panneaux Grand : window.PanelUI)
    p-dash.js             NOUVEAU  (page Grand « dash »)
    p-reports.js          NOUVEAU  (page Grand « reports »)
    p-sanctions.js        NOUVEAU  (page Grand « sanctions »)
    p-teleports.js        NOUVEAU  (page Grand « teleports »)
    panels.css            NOUVEAU  (réutilise les classes r-* de roles.css ; ajoute cartes, bulles, onglets, badges)
    style.css, glass.css, big.css, roles.css, roles.js : inchangés
```

### 2.1 fxmanifest.lua (ordre obligatoire)
```lua
files {
    'html/glass.css', 'html/index.html', 'html/style.css', 'html/app.js',
    'html/roles.css', 'html/big.css', 'html/roles.js',
    'html/panels.css', 'html/panels.js', 'html/p-dash.js', 'html/p-reports.js', 'html/p-sanctions.js', 'html/p-teleports.js',
}
shared_script 'config.lua'
client_scripts {
    'client/main.lua', 'client/timeweather.lua', 'client/players.lua', 'client/characters.lua',
    'client/bridge.lua', 'client/target.lua',
    'client/dashboard.lua', 'client/reports.lua', 'client/sanctions.lua', 'client/teleports.lua',
}
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/roles.lua', 'server/fw.lua', 'server/discord.lua', 'server/staff.lua', 'server/sanctions.lua',
    'server/main.lua', 'server/reports.lua', 'server/teleports.lua', 'server/dashboard.lua',
}
dependency 'oxmysql'
version '2.0.0'
```
`index.html` : ajouter `<link rel="stylesheet" href="panels.css">` après `roles.css`, et les scripts dans cet ordre après `roles.js` :
`panels.js`, `p-dash.js`, `p-reports.js`, `p-sanctions.js`, `p-teleports.js`.

---

## 3. Events

### 3.0 Fonctions serveur partagées (contrat entre fichiers serveur)

| Fichier | Global | Signature | Rôle |
|---|---|---|---|
| main.lua | `Need` | `Need(src, perm) → bool` | **devient globale** (aujourd'hui `local`) ; notifie « Permission manquante » si staff |
| main.lua | `GetTimeWeatherState` | `() → { hour, minute, frozen, weather, blackout }` | lecture de l'état temps/météo (copie) |
| fw.lua | `FW.Name` | `(src) → string\|nil` | nom du personnage (ESX `getName`) |
| fw.lua | `FW.License` | `(src) → string\|nil` | `GetPlayerIdentifierByType(src,'license')`, repli boucle `GetPlayerIdentifiers` |
| fw.lua | `FW.PlayerName` | `(src) → string` | `GetPlayerName(src)` ou `'ID '..src` |
| discord.lua | `Discord.Log` | `(category, title, fields, description?)` | met en file un embed ; `fields = { { name, value, inline? }, ... }` |
| discord.lua | `Discord.Status` | `() → { { key, configured }, ... }` | 6 catégories, ordre du §1.5 |
| discord.lua | `Discord.Who` | `(src) → string` | `"Nom (ID 3)\nlicense:..."` ; `src == 0` → `"Console"` |
| staff.lua | `Staff.IsStaff` | `(src) → bool` | `Roles.Has(src, 'menu')` |
| staff.lua | `Staff.OnDuty` | `(src) → bool` | |
| staff.lua | `Staff.SetDuty` | `(src, state)` | envoie `pop_admin:duty:state` |
| staff.lua | `Staff.Alert` | `(perm, msg, kind, sound?)` | notifie tout staff en ligne **en service** ayant `perm` |
| staff.lua | `Staff.Each` | `(perm, fn(src))` | parcourt le staff en ligne ayant `perm` (en service ou non) |
| staff.lua | `Staff.Throttle` | `(src, key, ms) → bool` | false si appelé trop vite (anti-spam des events) |
| staff.lua | `Staff.Counts` | `() → online, onDuty` | |
| sanctions.lua | `Sanctions.Add` | `(targetSrc, type, reason, minutes, authorSrc) → id\|nil` | insère, met à jour le cache des bans, log Discord, incrémente le compteur du jour |
| sanctions.lua | `Sanctions.TodayCount` | `() → number` | compteur en mémoire (recalculé au démarrage, remis à 0 au changement de date) |
| reports.lua | `Reports.Counts` | `() → open, claimed` | `open` inclut les pris en charge |

### 3.1 Tableau de bord et « en service »

| Event | Sens | Paramètres | Contrôles serveur |
|---|---|---|---|
| `pop_admin:dash:request` | C → S | aucun | `Need(src,'dashboard')`, `Staff.Throttle(src,'dash',1000)` |
| `pop_admin:dash:data` | S → C | `data` (format §5.3) | |
| `pop_admin:duty:set` | C → S | `state` (bool) | `Need(src,'menu')` ; `state == true` strict |
| `pop_admin:duty:state` | S → C | `state` (bool) | envoyé aussi à chaque `pop_admin:requestAccess` d'un staff |

### 3.2 Reports

| Event / commande | Sens | Paramètres | Contrôles serveur |
|---|---|---|---|
| `/report <texte>` | joueur → S | `RegisterCommand(Config.Reports.Command, fn(src, args), false)` **côté serveur** | `src > 0` ; texte = `table.concat(args,' ')` nettoyé (`[%c<>]` retirés, trim) ; longueur `MinLength..MaxLength` (coupé à MaxLength) ; cooldown création ; 5 s entre messages ; `MaxMessages` |
| `pop_admin:reports:request` | C → S | `scope` : `'open'` \| `'history'` | `Need(src,'reports.view')` |
| `pop_admin:reports:list` | S → C | `scope`, `list` (résumés §5.3), `openCount` | |
| `pop_admin:reports:get` | C → S | `id` (number) | `Need(src,'reports.view')` ; id existant (ouvert en mémoire, ou clôturé en base) |
| `pop_admin:reports:detail` | S → C | `report` (détail §5.3) | |
| `pop_admin:reports:claim` | C → S | `id` | `Need(src,'reports.manage')` ; report non clôturé |
| `pop_admin:reports:reply` | C → S | `id`, `text` | `Need(src,'reports.manage')` ; non clôturé ; texte nettoyé 1..MaxLength ; `Throttle 1000` ; si libre → pris en charge automatiquement par l'auteur de la réponse ; `MaxMessages` |
| `pop_admin:reports:close` | C → S | `id` | `Need(src,'reports.manage')` ; non clôturé |
| `pop_admin:reports:update` | S → C (staff ayant `reports.view`, en service ou non) | `report` (résumé), `openCount` | envoyé à chaque création, message, prise en charge, clôture, et quand l'auteur se connecte / se déconnecte |
| `pop_admin:reports:alert` | S → C (staff en service ayant `reports.view`) | `kind` : `'new'` \| `'message'`, `report` (résumé) | le client notifie + son |
| `pop_admin:reports:player` | S → C (auteur du report) | `kind` : `'sent'` \| `'added'` \| `'claimed'` \| `'reply'` \| `'closed'`, `id`, `text?` (réponse), `staff?` (nom du staff) | |

Aller / Amener depuis un report : la NUI appelle l'existant `post('playerAction', { action: 'goto' | 'bring', target: report.src })`. Aucun event nouveau.

### 3.3 Sanctions

| Event | Sens | Paramètres | Contrôles serveur |
|---|---|---|---|
| `pop_admin:playerAction` (existant) `action = 'warn'` | C → S | `{ action, target, reason }` | `Need(src,'players.warn')` ; cible en ligne ; hiérarchie ; motif nettoyé ≤ 120 (vide → `reason_default_warn`) |
| `pop_admin:playerAction` `action = 'kick'` | C → S | `{ action, target, reason }` | **ajout** : hiérarchie, motif nettoyé ≤ 120, `Sanctions.Add` avant `DropPlayer` |
| `pop_admin:playerAction` `action = 'ban'` | C → S | `{ action, target, reason, minutes }` | **ajout** : hiérarchie, motif ≤ 120, `minutes` ∈ `Config.BanDurations` sinon refus, `Sanctions.Add` avant `DropPlayer` |
| `pop_admin:warned` | S → C (joueur averti) | `reason` | |
| `pop_admin:sanctions:search` | C → S | `query` (string) | `Need(src,'sanctions.view')` ; `Throttle 1000` ; nettoyée, 0 ou 2..32 caractères ; `%`, `_`, `\` échappés (LIKE … ESCAPE '\\') |
| `pop_admin:sanctions:found` | S → C | `query`, `list` (§5.3) | |
| `pop_admin:sanctions:player` | C → S | `target` : number (ID serveur en ligne) **ou** string (license, motif `^license2?:%x+$`, ≤ 64) | `Need(src,'sanctions.view')` |
| `pop_admin:sanctions:history` | S → C | `data` (fiche §5.3) | |
| `pop_admin:sanctions:unban` | C → S | `id` (number) | `Need(src,'sanctions.unban')` ; sanction `type='ban'`, `revoked=0`, non expirée ; `author_level <= Roles.Level(src)` ; met à jour la base + le cache ; renvoie la fiche à jour |

Flux kick/ban/warn côté serveur (ordre exact) : permission → cible en ligne → hiérarchie → nettoyage motif / durée → `Sanctions.Add` → `staffLog` (existant)
→ action (`DropPlayer` / `TriggerClientEvent('pop_admin:warned')`) → notification du staff. `markKickBan` (logs de déconnexion) reste appelé pour kick/ban.

### 3.4 Téléportations

| Event | Sens | Paramètres | Contrôles serveur |
|---|---|---|---|
| `pop_admin:tp:request` | C → S | aucun | `Need(src,'teleports.use')` |
| `pop_admin:tp:list` | S → C | `list` (§5.3), `canManage` (bool) | |
| `pop_admin:tp:save` | C → S | `label` | `Need(src,'teleports.manage')` ; label nettoyé 1..40 ; `count < Config.Teleports.Max` ; coordonnées **lues serveur** (`GetEntityCoords(GetPlayerPed(src))`, `GetEntityHeading`) ; ped valide et coordonnées ≠ 0 |
| `pop_admin:tp:import` | C → S | `list` : `[{ label, x, y, z, h }]` | `Need(src,'teleports.manage')` ; ≤ 50 entrées ; nombres finis, `|x|,|y| ≤ 10000`, `-200 ≤ z ≤ 3000` ; label nettoyé (vide → ignoré) ; respecte `Max` ; `Throttle 10000` |
| `pop_admin:tp:delete` | C → S | `id` | `Need(src,'teleports.manage')` |
| `pop_admin:tp:go` | C → S | `id` | `Need(src,'teleports.use')` ; id existant |
| `pop_admin:tp:apply` | S → C | `{ x, y, z, h, label }` | le client n'applique que des coordonnées reçues par cet event |

Après save / import / delete : le serveur renvoie `pop_admin:tp:list` au demandeur.

### 3.5 Logs Discord

| Event | Sens | Paramètres | Contrôles serveur |
|---|---|---|---|
| `pop_admin:discord:request` | C → S | aucun | `Need(src,'logs.discord')` |
| `pop_admin:discord:status` | S → C | `list` : `[{ key, configured }]` | jamais l'URL |
| `pop_admin:discord:test` | C → S | `category` | `Need(src,'logs.discord')` ; catégorie connue ; `Throttle 10000` |

### 3.6 Events existants modifiés
- `pop_admin:requestAccess` : en plus, si staff, `TriggerClientEvent('pop_admin:duty:state', src, Staff.OnDuty(src))`.
- `playerConnecting` : déplacé dans `server/sanctions.lua` (§10.3).
- `playerDropped` (logs de déconnexion) : ajoute `Discord.Log('connections', …)` ; `Staff` et `Reports` nettoient leur état par `src`.
- Nouveau handler `playerJoining` (sanctions.lua ou staff.lua) : `Discord.Log('connections', …)`, duty par défaut si staff (calculé à la première demande d'accès), rattachement du report ouvert de la license (`Reports` met `src` à jour et envoie `reports:update`).

---

## 4. Callbacks

Aucun callback `shared/callback.lua` dans la v2 (pop_admin n'a pas encore le gabarit POP). Tout passe par les paires d'events request / réponse du §3.
À la migration au gabarit, les paires suivantes deviendront des `Callback.Register` : `dash:request`, `reports:request`, `reports:get`,
`sanctions:search`, `sanctions:player`, `tp:request`, `discord:request` (mêmes noms sans le préfixe `pop_admin:`, mêmes retours).

---

## 5. Messages NUI

### 5.1 Lua → JS (`SendNUIMessage` via `AdminSend(action, data)`)

| `action` | Données | Envoyé quand |
|---|---|---|
| `config` (existant, étendu) | `+ dashRefresh` (s), `banDurations` (array minutes), `reportMaxLength` | ouverture du menu |
| `dash` | `{ data }` | `pop_admin:dash:data` |
| `duty` | `{ state }` | `pop_admin:duty:state` |
| `reports` | `{ scope, list, openCount }` | `pop_admin:reports:list` |
| `report` | `{ data }` (détail) | `pop_admin:reports:detail` |
| `reportUpdate` | `{ data, openCount }` (résumé) | `pop_admin:reports:update` (même menu fermé : la NUI garde le compteur) |
| `sanctionsFound` | `{ query, list }` | `pop_admin:sanctions:found` |
| `sanctionsHistory` | `{ data }` | `pop_admin:sanctions:history` |
| `teleports` | `{ list, canManage }` | `pop_admin:tp:list` |
| `discord` | `{ list }` | `pop_admin:discord:status` |
| `close` (existant) | | ferme aussi `#panel` (`PanelUI.hide()`) |

`app.js` : chaque message met à jour l'état `S`, appelle `render()`, puis `window.PanelUI.data(action, m)` si le panneau existe.

### 5.2 JS → Lua (`RegisterNUICallback`, tous répondent `cb({})`)

| Callback | Corps JSON | Lua fait |
|---|---|---|
| `panelOpen` | `{ "open": true, "page": "dash" }` | `Admin.panelOpen = open` ; `AdminRefreshFocus()` |
| `dashRequest` | `{}` | `TriggerServerEvent('pop_admin:dash:request')` |
| `dutySet` | `{ "state": true }` | `pop_admin:duty:set` |
| `reportsRequest` | `{ "scope": "open" }` | `pop_admin:reports:request` |
| `reportGet` | `{ "id": 12 }` | `pop_admin:reports:get` |
| `reportClaim` | `{ "id": 12 }` | `pop_admin:reports:claim` |
| `reportReply` | `{ "id": 12, "text": "J'arrive" }` | `pop_admin:reports:reply` |
| `reportClose` | `{ "id": 12 }` | `pop_admin:reports:close` |
| `sanctionsSearch` | `{ "query": "dano" }` | `pop_admin:sanctions:search` |
| `sanctionsPlayer` | `{ "target": 7 }` ou `{ "target": "license:abc..." }` | `pop_admin:sanctions:player` |
| `sanctionUnban` | `{ "id": 41 }` | `pop_admin:sanctions:unban` |
| `tpRequest` | `{}` | `pop_admin:tp:request` |
| `tpSave` | `{ "label": "Hôpital" }` | `pop_admin:tp:save` |
| `tpGo` | `{ "id": 3 }` | `pop_admin:tp:go` |
| `tpDelete` | `{ "id": 3 }` | `pop_admin:tp:delete` |
| `tpImport` | `{ "list": [{ "label": "...", "x": 0.0, "y": 0.0, "z": 0.0, "h": 0.0 }] }` | `pop_admin:tp:import` |
| `discordRequest` | `{}` | `pop_admin:discord:request` |
| `discordTest` | `{ "category": "sanctions" }` | `pop_admin:discord:test` |
| `playerAction` (existant) | `{ "action": "warn", "target": 7, "reason": "..." }` | inchangé ; `players.lua` rafraîchit la liste après `warn` comme après `kick` |

Le JS n'envoie jamais de coordonnées sauf `tpImport` (contrôlé côté serveur).

### 5.3 Formats de données (identiques serveur → client → NUI)

Dates : **secondes Unix** (`os.time()`), formatées par la NUI (`jj/mm hh:mm`).

```jsonc
// dash
{ "players": 12, "maxPlayers": 64, "staffOnline": 5, "staffOnDuty": 3,
  "reportsOpen": 2, "reportsClaimed": 1, "sanctionsToday": 4,
  "resources": { "started": 142, "total": 160 },
  "time": { "hour": 14, "minute": 30, "frozen": false, "weather": "EXTRASUNNY", "blackout": false },
  "serverTime": "18:04", "duty": true }

// résumé de report
{ "id": 12, "status": "open|claimed|closed", "src": 7 /* null si hors ligne */,
  "name": "Dano" /* nom FiveM */, "char": "John Doe" /* null si inconnu */,
  "preview": "Je suis bloqué sous la map", /* 1er message, 80 car. */
  "count": 3, "claimedBy": "KL" /* null */, "claimedByMe": false,
  "createdAt": 1766250000, "updatedAt": 1766250300, "closedAt": null, "closedBy": null }

// détail de report = résumé + messages
{ ..., "messages": [ { "from": "player|staff", "name": "Dano", "text": "...", "at": 1766250000 } ] }

// résultat de recherche de sanctions (max 30, plus récent d'abord)
[ { "license": "license:abc", "name": "Dano", "char": "John Doe",
    "warns": 2, "kicks": 1, "bans": 0, "banned": false, "lastAt": 1766250000 } ]

// fiche sanctions d'un joueur
{ "license": "license:abc", "name": "Dano", "char": "John Doe", "online": 7 /* null */,
  "banned": 41 /* id du ban actif ou null */,
  "counts": { "warn": 2, "kick": 1, "ban": 1 },
  "list": [ { "id": 41, "type": "warn|kick|ban", "reason": "...",
              "minutes": 1440 /* ban seulement ; 0 = permanent ; null sinon */,
              "expiresAt": 1766336400 /* null */, "author": "KL", "createdAt": 1766250000,
              "revoked": false, "revokedBy": null, "revokedAt": null,
              "active": true /* ban en cours */, "canUnban": true } ] }   // max 100, plus récent d'abord

// téléportation
{ "id": 3, "label": "Hôpital", "x": 298.1, "y": -584.2, "z": 43.3, "h": 90.0, "by": "KL", "at": 1766250000 }

// discord
[ { "key": "sanctions", "configured": true }, ... ]   // ordre : sanctions, money, items, roles, reports, connections
```

### 5.4 Écrans

#### État `S` ajouté dans app.js
`dash: null, duty: true, reports: [], reportsHistory: [], reportOpenCount: 0, report: null, sanctionsFound: [], sanctionsQuery: '', sanctionsHist: null, teleports: [], tpCanManage: false, discord: []`.
`S.cfg` gagne `dashRefresh`, `banDurations`, `reportMaxLength`. `DURATIONS` est construit depuis `S.cfg.banDurations` (libellés : `dur_perm`, `dur_hours`, `dur_days`…).
Fonction `openPanel(page, args)` : `window.PanelUI.open(page, args)`. Fonction `panelOn()` comme `rolesOn()` ; le `keydown` du mode Grand l'ignore aussi quand un panneau est ouvert.

#### Menu principal (`MENUS.root`), ordre final
1. `Tableau de bord` (`dashboard`) · icône `dash` · droite : `"{staffOnDuty} en service"` si connu
2. `Personnel` (existant) : **+ toggle `En service`** en tête (`post('dutySet',{state:!S.duty})`)
3. `Joueurs` (existant)
4. `Reports` (`reports.view`) · icône `reports` · droite : `S.reportOpenCount` si > 0
5. `Sanctions` (`sanctions.view`) · icône `sanctions`
6. `Téléportations` (`teleports.use`) · icône `teleports`
7. `Véhicules`, `Items`, `Jobs`, `Monde`, `Personnages`, `Gestion des rôles`, `Outils` (existants)

En Grand, les entrées 1, 4, 5, 6 sont des `btn(label, () => openPanel(page), { icon, right: '›', desc })` ; en Petit des `sub(...)` avec `onEnter` qui fait la requête.
Nouvelles icônes `ICONS` (SVG trait 24×24, même style) : `dash`, `reports`, `sanctions`, `teleports`.

#### Petit (`MENUS`), écrans à ajouter

| id | Contenu |
|---|---|
| `dash` | lignes non désactivées sans action (`btn(label, null, { right })`) : Joueurs `12 / 64`, Staff en service `3 / 5`, Reports ouverts `2 (1 pris)` → **sub** vers `reports`, Sanctions du jour `4`, Ressources `142 / 160`, Heure du jeu `14:30 · EXTRASUNNY`, Heure serveur `18:04` ; sep ; toggle `En service` ; btn `Actualiser`. `onEnter` : `dashRequest`. Auto-refresh tant que `current().id === 'dash'`. |
| `reports` | btn `Actualiser` ; sub `Historique` → `reportsHistory` (`onEnter` : `reportsRequest {scope:'history'}`) ; sep `Ouverts (n)` ; un `sub` par report → `report {id}` : label `#12 Dano`, droite `Libre` ou `Pris : KL`, desc = preview. Vide : ligne désactivée `Aucun report ouvert`. |
| `report` | `onEnter` : `reportGet`. Titre `Report #12`, sous-titre `Dano · ID 7` ou `hors ligne`. sep `Conversation` ; une ligne par message (sélectionnable, sans action) : label `Dano : texte`, desc = texte complet + heure. sep `Actions` (si non clôturé et `reports.manage`) : `Prendre en charge` (ou `Reprendre` avec `confirm` si pris par un autre ; absent si pris par moi) ; `field('Répondre', 'rp_reply_<id>', { onSubmit })` ; `Aller au joueur` / `Amener le joueur` (si `src` et `players.teleport`) ; `Clôturer` (`confirm`, `danger`). Clôturé : lecture seule + ligne `Clôturé par X le …`. |
| `reportsHistory` | sep `Clôturés (n)` ; un `sub` par report → `report {id}`, droite = date de clôture. |
| `sanctions` | `field('Rechercher', 'sc_q', { onSubmit: v => post('sanctionsSearch',{query:v}) })` ; sep `Joueurs sanctionnés (n)` ou `Résultats pour « q »` ; un `sub` par joueur → `sanctionsPlayer {target: license, name}`, droite `2 avert. · 1 ban`, `danger` visuel si `banned`. `onEnter` : `sanctionsSearch {query:''}`. |
| `sanctionsPlayer` | `onEnter` : `sanctionsPlayer {target}`. Lignes : compteurs ; si `banned` et `sanctions.unban` : btn `Lever le bannissement` (`confirm`, `danger`) ; si `online` et perms : sub `Avertir` → `warn`, sub `Expulser` → `kick`, sub `Bannir` → `ban` ; sep `Historique (n)` ; un `sub` par sanction → `sanction {id}` : label `Avertissement` / `Expulsion` / `Ban · 1 j` / `Ban · permanent`, droite = date, desc = motif · par auteur, mention `levé` / `expiré` / `en cours`. |
| `sanction` | lignes info : Type, Motif, Auteur, Date, Durée, Fin, Statut (levé par X le …) ; btn `Lever ce bannissement` si `active && canUnban`. |
| `warn` | `field('Motif','warn_reason')` ; btn `Envoyer l'avertissement` (`confirm`) → `playerAction {action:'warn', target, reason}`. |
| `kick` | `field('Motif','kick_reason')` ; btn `Confirmer l'expulsion` (`confirm`, `danger`). Remplace le `btn('Expulser', …)` actuel de `player`. |
| `player` (existant) | `Expulser` devient `sub` → `kick` ; ajouter `sub('Avertir','warn')` (`players.warn`) ; ajouter `Sanctions` (`sanctions.view`) : Petit → `sub` vers `sanctionsPlayer {target: id}`, Grand → `btn` `openPanel('sanctions', { target: id })`. |
| `teleports` | si `tpCanManage` : `field('Enregistrer ma position','tp_label',{ onSubmit })` ; si localStorage `tab_admin_personas` non vide et `tpCanManage` : btn `Importer mes positions locales (n)` (envoie, puis vide le localStorage) ; sep `n position(s)` ; un `sub` par position → `teleport {id}`, droite = auteur. `onEnter` : `tpRequest`. |
| `teleport` | btn `Se téléporter` ; btn `Supprimer` (`confirm`, `danger`, si `tpCanManage`) ; desc : `Par KL · 20/12 14:30`. |
| `tools` (existant) | + `sub('Logs Discord','discord')` (`logs.discord`, `onEnter` : `discordRequest`). |
| `discord` | une ligne par catégorie : label = nom de la catégorie, droite `Configuré` / `Non configuré`, action (si configuré) : `discordTest` avec `confirm`. Desc : `Webhooks dans server.cfg : set pop_admin_webhook_<catégorie> "url"`. |
| `chars` (existant) | retirer `sub('Positions sauvegardées', 'positions')` et les écrans `positions` / `position`. |

#### Grand : panneau `#panel` (html/panels.js)
`index.html`, après `#roles` :
```html
<div id="panel" class="hidden">
  <div class="r-card">
    <header class="r-head">
      <div><h1 id="p-title"></h1><p id="p-sub"></p></div>
      <button type="button" class="r-x" id="p-close" aria-label="Fermer">✕</button>
    </header>
    <div class="r-body" id="p-body">
      <aside class="r-side" id="p-side"></aside>
      <section class="r-main" id="p-main"></section>
    </div>
  </div>
</div>
```
`window.PanelUI` :
- `register(page, { title, sub, side: bool, render(ctx), onData(action, msg, ctx) })` : appelé par chaque `p-*.js`.
- `open(page, args)` : affiche, `post('panelOpen', { open: true, page })`, cache `#p-side` si `side === false`, lance `render`.
- `hide()` (sans post) / `close()` (avec `post('panelOpen', { open: false })`), `isOpen()`, `page()`, `data(action, msg)` (route vers la page active).
- Échap ferme le panneau (même code que roles.js) ; `ctx` = `{ $, el, post, S: window.AdminState, args, rerender }`.
- `app.js` expose `window.AdminState = S`.

| Page | Côté gauche (`#p-side`) | Contenu (`#p-main`) |
|---|---|---|
| `dash` | aucun (`side: false`) | grille de 6 cartes (valeur grosse, libellé petit) : Joueurs, Staff en service, Reports ouverts, Sanctions du jour, Ressources, Heure et météo ; clic sur Reports / Sanctions → `PanelUI.open('reports')` / `('sanctions')`. Barre du haut : interrupteur `En service`, bouton `Actualiser`. Auto-refresh (`setInterval`) seulement tant que la page `dash` est ouverte, arrêté à la fermeture. |
| `reports` | onglets `Ouverts (n)` / `Historique`, puis la liste (même style que `.r-role` : `#12 Dano`, badge `Libre` / `KL`) | en-tête (joueur, ID ou hors ligne, statut, date), bulles de conversation (joueur à gauche, staff à droite, accent `#5695C8`), zone `Répondre` (textarea + `Envoyer`, limite `reportMaxLength`), boutons `Prendre en charge` / `Reprendre`, `Aller au joueur`, `Amener`, `Clôturer` (2 clics comme `Supprimer le rôle`). Un `reportUpdate` du report affiché relance `reportGet`. |
| `sanctions` | champ de recherche (Entrée → `sanctionsSearch`), liste des joueurs (badges compteurs, point rouge si banni) | fiche : nom, license (copiable), compteurs ; bouton `Lever le bannissement` si ban actif ; boutons `Avertir` / `Expulser` / `Bannir` si en ligne (petit formulaire motif + durée dans la page, confirmation en 2 clics) ; tableau de l'historique (Type, Motif, Durée, Auteur, Date, Statut). Ouverture avec `args.target` → `sanctionsPlayer` direct. |
| `teleports` | champ `Nom` + bouton `Enregistrer ma position` (si `canManage`), bouton `Importer mes positions locales (n)` si besoin, recherche | liste en cartes (nom, auteur, date, coordonnées arrondies) avec `Se téléporter` et `Supprimer` (2 clics). `Se téléporter` ferme le menu (`post('close')`) après envoi. |

Style : réutiliser `r-card`, `r-head`, `r-side`, `r-main`, `r-btn` (`acc`, `danger`), `r-in`, `r-role`, `r-empty`. `panels.css` n'ajoute que :
`.p-cards` / `.p-card` (grille), `.p-tabs`, `.p-badge`, `.p-msgs` / `.p-msg` (`.me` à droite), `.p-table`. Couleurs existantes uniquement (`#5695C8`, `#e74c3c`, `#3ddc84`, blancs translucides), pas de rose.
Prévoir le RTL : pas de `left`/`right` en dur pour les bulles, utiliser `margin-inline-start/end` et `text-align: start`.

---

## 6. Exports (serveur)

Existants inchangés : `IsAdmin(src)`, `HasPermission(src, perm)`, `GetLevel(src)` ; client `IsMenuOpen()`.

| Export | Signature | Retour | Notes |
|---|---|---|---|
| `AddSanction` | `(targetSrc, type, reason, minutes?, authorSrc?)` | `id` \| `nil` | `type` ∈ `warn`, `kick`, `ban`. Exécute l'action (avertissement affiché, `DropPlayer`) **et** l'enregistre. `authorSrc` absent ou 0 → auteur « Console », niveau 1000. Pas de contrôle de hiérarchie (appel serveur de confiance). `minutes` libre ≥ 0 (0 = permanent). Pour un anticheat, par exemple. |
| `DiscordLog` | `(category, title, fields?, description?)` | `bool` (mis en file) | Catégorie du §1.5 uniquement ; même file et mêmes limites que les logs internes. |

---

## 7. SQL

Créé au démarrage dans `MySQL.ready` (`CREATE TABLE IF NOT EXISTS`), copie dans `install/pop_admin.sql`.

```sql
CREATE TABLE IF NOT EXISTS pop_admin_sanctions (
    id             INT AUTO_INCREMENT PRIMARY KEY,
    type           VARCHAR(8)   NOT NULL,              -- 'warn' | 'kick' | 'ban'
    target_license VARCHAR(64)  NOT NULL,
    target_name    VARCHAR(80)  NULL,                  -- nom FiveM
    target_char    VARCHAR(80)  NULL,                  -- nom du personnage (framework)
    target_idents  TEXT         NULL,                  -- JSON : tous les identifiants (bans), en minuscules
    reason         VARCHAR(120) NOT NULL,
    minutes        INT          NULL,                  -- ban : 0 = permanent ; NULL pour warn/kick
    expires_at     INT          NULL,                  -- ban : unix ; NULL = permanent ou non applicable
    author_license VARCHAR(64)  NULL,                  -- NULL = console / export
    author_name    VARCHAR(80)  NOT NULL,
    author_level   INT          NOT NULL DEFAULT 0,
    created_at     INT          NOT NULL,              -- unix
    revoked        TINYINT(1)   NOT NULL DEFAULT 0,
    revoked_by     VARCHAR(80)  NULL,
    revoked_at     INT          NULL,
    INDEX idx_target (target_license),
    INDEX idx_created (created_at),
    INDEX idx_active_bans (type, revoked)
);

CREATE TABLE IF NOT EXISTS pop_admin_reports (
    id               INT AUTO_INCREMENT PRIMARY KEY,
    reporter_license VARCHAR(64)  NOT NULL,
    reporter_name    VARCHAR(80)  NULL,
    reporter_char    VARCHAR(80)  NULL,
    status           VARCHAR(8)   NOT NULL DEFAULT 'open',   -- 'open' | 'claimed' | 'closed'
    claimed_license  VARCHAR(64)  NULL,
    claimed_name     VARCHAR(80)  NULL,
    messages         MEDIUMTEXT   NOT NULL,                  -- JSON [{ from, name, text, at }]
    created_at       INT          NOT NULL,
    updated_at       INT          NOT NULL,
    closed_at        INT          NULL,
    closed_name      VARCHAR(80)  NULL,
    INDEX idx_status (status),
    INDEX idx_reporter (reporter_license)
);

CREATE TABLE IF NOT EXISTS pop_admin_teleports (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    label       VARCHAR(40)  NOT NULL,
    x           FLOAT        NOT NULL,
    y           FLOAT        NOT NULL,
    z           FLOAT        NOT NULL,
    h           FLOAT        NOT NULL DEFAULT 0,
    created_by  VARCHAR(80)  NULL,
    created_lic VARCHAR(64)  NULL,
    created_at  INT          NOT NULL
);
```

### 7.1 Requêtes clés
- Bans actifs au démarrage : `SELECT id, target_idents, reason, expires_at FROM pop_admin_sanctions WHERE type = 'ban' AND revoked = 0 AND (expires_at IS NULL OR expires_at > ?)`.
- Sanctions du jour au démarrage : `SELECT COUNT(*) FROM pop_admin_sanctions WHERE created_at >= ?` (minuit local en unix, calculé en Lua avec `os.time({ year, month, day, hour = 0 })`).
- Recherche (`query` vide) : `SELECT target_license, MAX(target_name) …, SUM(type='warn') warns, SUM(type='kick') kicks, SUM(type='ban') bans, MAX(created_at) lastAt FROM pop_admin_sanctions GROUP BY target_license ORDER BY lastAt DESC LIMIT 30` ; avec `query` : `WHERE target_name LIKE ? ESCAPE '\\' OR target_char LIKE ? ESCAPE '\\' OR target_license = ?`. `banned` vient du cache mémoire.
- Fiche : `… WHERE target_license = ? ORDER BY id DESC LIMIT 100`.
- Reports au démarrage : `SELECT * FROM pop_admin_reports WHERE status <> 'closed'` (en mémoire) ; purge `DELETE FROM pop_admin_reports WHERE status = 'closed' AND closed_at < ?`.
- Historique reports : `SELECT … WHERE status = 'closed' ORDER BY closed_at DESC LIMIT 50` (sans `messages` pour la liste ; `messages` pour `reports:get`).
- Chaque modification d'un report ouvert fait un `UPDATE` de la ligne (messages en JSON), jamais de lecture.

### 7.2 Cache des bans (sanctions.lua)
`banIndex[identifiant_minuscule] = { id, reason, expiresAt }`, rempli au démarrage et à chaque ban, vidé à la levée.
`playerConnecting` ne fait **aucune requête SQL** : il lit `banIndex` (attend `ready` avec `Wait(100)` si la base n'est pas encore chargée, `deferrals.update('Vérification de ton compte…')`).
Un ban expiré trouvé dans le cache est retiré du cache (la ligne reste en base : statut « expiré » dans l'historique).

### 7.3 Import de bans.json (une fois)
Au démarrage, après création des tables : si `bans.json` contient des entrées, les regrouper par `(name, date, by)` (une entrée par identifiant aujourd'hui),
insérer une ligne `ban` par groupe (`target_license` = l'identifiant `license:` du groupe, sinon le premier ; `target_idents` = tous ;
`minutes` = 0 si `expires == 0` sinon arrondi ; `author_name` = `by` ; `author_level` = 1000 ; `reason`, `created_at` = `date`),
puis `SaveResourceFile(…, 'bans.json', '{}')` et `print('[pop_admin] %d ban(s) importé(s) depuis bans.json')`. Les bans expirés ne sont pas importés.

### 7.4 Migration des permissions (roles.lua)
Problème : les rôles déjà en base (même Fondateur / Directeur créés avec `'*'`) ont une liste de perms figée ; les nouvelles clés ne leur seraient pas données.
Règle : KVP serveur `pop_admin_perms_known` (JSON des clés connues).
- KVP absente et table `pop_admin_roles` déjà remplie avant ce démarrage → clés connues = liste v1 (les 24 clés actuelles, en constante `V1_PERMS`).
- KVP absente et table remplie à ce démarrage (`DefaultRoles`) → clés connues = toutes.
- Pour chaque clé de `Config.Permissions` absente des clés connues : l'ajouter à chaque rôle dont `rkey` correspond à une entrée de `Config.DefaultRoles` qui la contient (ou `perms = '*'`). Les rôles créés en jeu (sans `rkey`) ne reçoivent rien.
- Enregistrer la KVP avec toutes les clés actuelles, puis `reload()`.

---

## 8. config.lua

Ajouts à la fin de la section « RÔLES ET PERMISSIONS », et nouvelle section. Rien d'autre ne change.

```lua
-- Permissions disponibles (clé, libellé affiché) : AJOUTER à la liste existante, dans cet ordre, après 'players.ban'
--  { 'players.warn',      'Avertir un joueur' },
-- puis à la fin de la liste :
--  { 'dashboard',         'Tableau de bord' },
--  { 'reports.view',      'Voir les reports et recevoir les alertes' },
--  { 'reports.manage',    'Prendre en charge, répondre et clôturer les reports' },
--  { 'sanctions.view',    'Voir l’historique des sanctions' },
--  { 'sanctions.unban',   'Lever un bannissement' },
--  { 'teleports.use',     'Utiliser les téléportations du staff' },
--  { 'teleports.manage',  'Enregistrer et supprimer des téléportations' },
--  { 'logs.discord',      'État et test des logs Discord' },

-- Config.DefaultRoles : ajouter aux listes existantes (founder et director restent '*')
--  admin      : players.warn, dashboard, reports.view, reports.manage, sanctions.view, sanctions.unban, teleports.use, teleports.manage, logs.discord
--  supervisor : players.warn, dashboard, reports.view, reports.manage, sanctions.view, sanctions.unban, teleports.use, teleports.manage
--  moderator  : players.warn, dashboard, reports.view, reports.manage, sanctions.view, teleports.use
--  support    : dashboard, reports.view, reports.manage, teleports.use
--  helper     : reports.view, reports.manage, teleports.use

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
```

---

## 9. Clés de traduction

Pas de fichiers `locales/` dans cette v2 (textes en français dans le code). Les clés ci-dessous sont **réservées** :
le texte du code = valeur `fr` exacte. À la migration : `locales/fr.lua`, `en.lua`, `es.lua`, `de.lua`, `ar.lua` (`_rtl = true`), mêmes clés,
mêmes `%s` dans le même ordre, `en` en secours ; `es`, `de`, `ar` traduits à ce moment-là à partir de la colonne `en`.
Les noms de permissions (`perm_*`) remplaceront les libellés de `Config.Permissions`.

### 9.1 Lua (notifications, écran de ban, Discord)

| Clé | fr | en |
|---|---|---|
| `no_permission` | Permission manquante | Missing permission |
| `target_above_level` | Ce joueur est au-dessus de ton niveau | This player is above your level |
| `player_not_found` | Joueur introuvable | Player not found |
| `reason_default_warn` | Avertissement du staff | Staff warning |
| `reason_default_kick` | Expulsé par le staff | Kicked by staff |
| `reason_default_ban` | Banni par le staff | Banned by staff |
| `invalid_duration` | Durée invalide | Invalid duration |
| `kick_screen` | Tu as été expulsé : %s | You have been kicked: %s |
| `ban_screen` | Tu es banni de ce serveur.\nMotif : %s\nFin : %s\nRéférence : #%s | You are banned from this server.\nReason: %s\nEnds: %s\nReference: #%s |
| `ban_never` | jamais (permanent) | never (permanent) |
| `ban_checking` | Vérification de ton compte… | Checking your account… |
| `warned_title` | AVERTISSEMENT | WARNING |
| `warned_player` | Tu as reçu un avertissement : %s | You received a warning: %s |
| `warn_done` | %s a reçu un avertissement | %s has been warned |
| `kick_done` | %s expulsé | %s kicked |
| `ban_done` | %s banni (%s) | %s banned (%s) |
| `unban_done` | Bannissement #%s levé | Ban #%s lifted |
| `unban_not_active` | Ce bannissement n'est plus actif | This ban is no longer active |
| `unban_above_level` | Ce bannissement vient d'un rang supérieur | This ban was given by a higher rank |
| `dur_perm` | Permanent | Permanent |
| `dur_minutes` | %s min | %s min |
| `dur_hours` | %s h | %s h |
| `dur_days` | %s j | %s d |
| `report_usage` | Utilisation : /%s <ton message> | Usage: /%s <your message> |
| `report_too_short` | Message trop court (%s caractères minimum) | Message too short (%s characters minimum) |
| `report_cooldown` | Patiente %s s avant un nouveau report | Wait %s s before a new report |
| `report_slow` | Doucement, attends quelques secondes | Slow down, wait a few seconds |
| `report_full` | Ton report #%s a atteint la limite de messages | Your report #%s reached the message limit |
| `report_sent` | Report #%s envoyé au staff | Report #%s sent to staff |
| `report_added` | Message ajouté à ton report #%s | Message added to your report #%s |
| `report_claimed_player` | %s prend ton report en charge | %s is handling your report |
| `report_reply_player` | Staff (%s) : %s | Staff (%s): %s |
| `report_closed_player` | Ton report #%s est clôturé. Merci ! | Your report #%s is closed. Thanks! |
| `report_new_staff` | Nouveau report #%s de %s : %s | New report #%s from %s: %s |
| `report_msg_staff` | Report #%s : nouveau message de %s | Report #%s: new message from %s |
| `report_claim_done` | Report #%s pris en charge | Report #%s claimed |
| `report_close_done` | Report #%s clôturé | Report #%s closed |
| `report_not_found` | Report introuvable ou déjà clôturé | Report not found or already closed |
| `report_suggestion` | Contacter le staff | Contact the staff |
| `report_suggestion_arg` | texte | text |
| `report_suggestion_help` | Explique ton problème | Describe your problem |
| `duty_on` | En service : tu reçois les reports | On duty: you receive reports |
| `duty_off` | Hors service | Off duty |
| `tp_saved` | Position « %s » enregistrée | Location "%s" saved |
| `tp_deleted` | Position supprimée | Location deleted |
| `tp_done` | Téléporté : %s | Teleported: %s |
| `tp_full` | Limite de %s positions atteinte | Limit of %s locations reached |
| `tp_name_required` | Donne un nom à la position | Give the location a name |
| `tp_imported` | %s position(s) importée(s) | %s location(s) imported |
| `discord_test_sent` | Message de test envoyé (%s) | Test message sent (%s) |
| `discord_not_configured` | Aucun webhook pour %s | No webhook for %s |
| `discord_cat_sanctions` | Sanctions | Sanctions |
| `discord_cat_money` | Argent | Money |
| `discord_cat_items` | Items | Items |
| `discord_cat_roles` | Rôles | Roles |
| `discord_cat_reports` | Reports | Reports |
| `discord_cat_connections` | Connexions | Connections |
| `dlog_warn` | Avertissement | Warning |
| `dlog_kick` | Expulsion | Kick |
| `dlog_ban` | Bannissement | Ban |
| `dlog_unban` | Bannissement levé | Ban lifted |
| `dlog_money` | Argent modifié | Money changed |
| `dlog_society` | Argent de société | Society money |
| `dlog_item` | Item donné | Item given |
| `dlog_role_save` | Rôle enregistré | Role saved |
| `dlog_role_delete` | Rôle supprimé | Role deleted |
| `dlog_role_assign` | Rôle attribué | Role assigned |
| `dlog_group` | Groupe modifié | Group changed |
| `dlog_report_new` | Nouveau report | New report |
| `dlog_report_closed` | Report clôturé | Report closed |
| `dlog_join` | Connexion | Joined |
| `dlog_leave` | Déconnexion | Left |
| `dlog_test` | Test des logs | Log test |
| `dlog_f_staff` | Staff | Staff |
| `dlog_f_player` | Joueur | Player |
| `dlog_f_reason` | Motif | Reason |
| `dlog_f_duration` | Durée | Duration |
| `dlog_f_ref` | Référence | Reference |
| `dlog_f_account` | Compte | Account |
| `dlog_f_amount` | Montant | Amount |
| `dlog_f_item` | Item | Item |
| `dlog_f_qty` | Quantité | Quantity |
| `dlog_f_role` | Rôle | Role |
| `dlog_f_level` | Niveau | Level |
| `dlog_f_messages` | Messages | Messages |
| `dlog_f_ids` | Identifiants | Identifiers |
| `dlog_self` | lui-même | themselves |
| `console` | Console | Console |
| `perm_players_warn` | Avertir un joueur | Warn a player |
| `perm_dashboard` | Tableau de bord | Dashboard |
| `perm_reports_view` | Voir les reports et recevoir les alertes | View reports and get alerts |
| `perm_reports_manage` | Prendre en charge, répondre et clôturer les reports | Claim, answer and close reports |
| `perm_sanctions_view` | Voir l'historique des sanctions | View sanction history |
| `perm_sanctions_unban` | Lever un bannissement | Lift a ban |
| `perm_teleports_use` | Utiliser les téléportations du staff | Use staff teleports |
| `perm_teleports_manage` | Enregistrer et supprimer des téléportations | Save and delete teleports |
| `perm_logs_discord` | État et test des logs Discord | Discord logs status and test |

### 9.2 NUI (menus Petit et panneaux Grand)

| Clé | fr | en |
|---|---|---|
| `ui_dashboard` | Tableau de bord | Dashboard |
| `ui_dashboard_desc` | Joueurs, staff, reports et état du serveur. | Players, staff, reports and server status. |
| `ui_players_online` | Joueurs en ligne | Players online |
| `ui_staff_on_duty` | Staff en service | Staff on duty |
| `ui_reports_open` | Reports ouverts | Open reports |
| `ui_reports_claimed` | %s pris en charge | %s claimed |
| `ui_sanctions_today` | Sanctions du jour | Sanctions today |
| `ui_resources` | Ressources | Resources |
| `ui_resources_started` | %s démarrées sur %s | %s started of %s |
| `ui_game_time` | Heure du jeu | Game time |
| `ui_server_time` | Heure serveur | Server time |
| `ui_on_duty` | En service | On duty |
| `ui_on_duty_desc` | En service, tu reçois les alertes de reports. | On duty, you receive report alerts. |
| `ui_refresh` | Actualiser | Refresh |
| `ui_reports` | Reports | Reports |
| `ui_reports_desc` | Demandes d'aide des joueurs. | Player help requests. |
| `ui_reports_tab_open` | Ouverts (%s) | Open (%s) |
| `ui_reports_history` | Historique | History |
| `ui_reports_none` | Aucun report ouvert | No open report |
| `ui_report_title` | Report #%s | Report #%s |
| `ui_report_free` | Libre | Unclaimed |
| `ui_report_taken` | Pris : %s | Taken: %s |
| `ui_report_offline` | hors ligne | offline |
| `ui_report_conversation` | Conversation | Conversation |
| `ui_report_actions` | Actions | Actions |
| `ui_report_claim` | Prendre en charge | Claim |
| `ui_report_takeover` | Reprendre | Take over |
| `ui_report_reply` | Répondre | Reply |
| `ui_report_send` | Envoyer | Send |
| `ui_report_goto` | Aller au joueur | Go to player |
| `ui_report_bring` | Amener le joueur | Bring player |
| `ui_report_close` | Clôturer | Close report |
| `ui_report_closed_by` | Clôturé par %s le %s | Closed by %s on %s |
| `ui_reports_closed_list` | Clôturés (%s) | Closed (%s) |
| `ui_sanctions` | Sanctions | Sanctions |
| `ui_sanctions_desc` | Historique des avertissements, expulsions et bans. | History of warnings, kicks and bans. |
| `ui_search` | Rechercher | Search |
| `ui_search_hint` | Nom ou license | Name or license |
| `ui_sanctioned_players` | Joueurs sanctionnés (%s) | Sanctioned players (%s) |
| `ui_results_for` | Résultats pour « %s » | Results for "%s" |
| `ui_no_result` | Aucun résultat | No result |
| `ui_counts` | %s avert. · %s expuls. · %s ban | %s warn · %s kick · %s ban |
| `ui_type_warn` | Avertissement | Warning |
| `ui_type_kick` | Expulsion | Kick |
| `ui_type_ban` | Ban | Ban |
| `ui_status_active` | en cours | active |
| `ui_status_expired` | expiré | expired |
| `ui_status_revoked` | levé par %s le %s | lifted by %s on %s |
| `ui_unban` | Lever le bannissement | Lift ban |
| `ui_warn` | Avertir | Warn |
| `ui_warn_send` | Envoyer l'avertissement | Send warning |
| `ui_kick` | Expulser | Kick |
| `ui_kick_confirm` | Confirmer l'expulsion | Confirm kick |
| `ui_reason` | Motif | Reason |
| `ui_duration` | Durée | Duration |
| `ui_author` | Auteur | Author |
| `ui_date` | Date | Date |
| `ui_end` | Fin | Ends |
| `ui_status` | Statut | Status |
| `ui_history_n` | Historique (%s) | History (%s) |
| `ui_teleports` | Téléportations | Teleports |
| `ui_teleports_desc` | Positions partagées par le staff. | Locations shared by the staff. |
| `ui_tp_save` | Enregistrer ma position | Save my location |
| `ui_tp_name` | Nom de la position | Location name |
| `ui_tp_import` | Importer mes positions locales (%s) | Import my local locations (%s) |
| `ui_tp_count` | %s position(s) | %s location(s) |
| `ui_tp_go` | Se téléporter | Teleport |
| `ui_tp_by` | Par %s · %s | By %s · %s |
| `ui_delete` | Supprimer | Delete |
| `ui_confirm_click` | Cliquer encore pour confirmer | Click again to confirm |
| `ui_discord` | Logs Discord | Discord logs |
| `ui_discord_desc` | Webhooks dans server.cfg : set pop_admin_webhook_<catégorie> "url" | Webhooks in server.cfg: set pop_admin_webhook_<category> "url" |
| `ui_discord_on` | Configuré | Configured |
| `ui_discord_off` | Non configuré | Not configured |
| `ui_discord_test` | Envoyer un test | Send a test |
| `ui_loading` | Chargement… | Loading… |
| `ui_close` | Fermer | Close |

---

## 10. Règles de sécurité (serveur)

### 10.1 Générales
1. Chaque nouvel event serveur commence par `Need(src, perm)` (perm du §3). Les tables de données ne sont **jamais** envoyées à un client sans cette vérification.
2. Types vérifiés : `tonumber` pour les ids, `type(x) == 'string'` pour les textes, `== true` pour les booléens. Tout texte est nettoyé (`[%c<>]` retirés, trim, longueur max) avant base, Discord ou envoi à un autre joueur.
3. Toutes les requêtes SQL sont paramétrées (`?`). Les `LIKE` échappent `%`, `_`, `\`.
4. Anti-spam : `Staff.Throttle` sur les events du §3 qui l'indiquent ; `/report` : cooldown de création + 5 s entre messages.
5. Hiérarchie : warn / kick / ban refusés si `Roles.Level(target) >= Roles.Level(src)` et `src ~= 0` et pas `Roles.IsFull(src)` ; même règle que `roles:assign`. Unban refusé si `author_level > Roles.Level(src)`.
6. Durée de ban ∈ `Config.BanDurations` (menu) ; l'export `AddSanction` accepte toute durée ≥ 0 (appel serveur).
7. Téléportation sauvegardée : la position enregistrée est lue côté serveur ; `tp:go` renvoie des coordonnées venant de la base uniquement ; `tp:import` borne les coordonnées.
8. Reports : un joueur ne peut écrire que dans **son** report (lié à sa license) ; les events staff vérifient le statut (pas d'action sur un report clôturé).
9. Les fiches de sanctions ne contiennent jamais les identifiants bruts (`target_idents`) ni d'IP : seulement la license.

### 10.2 Discord
1. Webhooks lus avec `GetConvar` côté serveur uniquement ; valeur acceptée seulement si elle commence par `https://discord.com/api/webhooks/` ou `https://discordapp.com/api/webhooks/`. Jamais imprimée en console (même en erreur : afficher la catégorie et le code HTTP).
2. Chaque message envoie `allowed_mentions = { parse = {} }` : un texte de joueur (report, nom) ne peut pas faire `@everyone`. Les `@` de texte libre sont laissés tels quels mais sans effet.
3. Limites Discord respectées avant envoi : titre ≤ 256, description ≤ 4096, nom de champ ≤ 256, valeur ≤ 1024 (tronquer avec « … »), ≤ 25 champs, ≤ 10 embeds par message, total ≤ 6000 caractères (sinon couper en deux messages).
4. File par webhook, max 100 embeds en attente (les plus anciens sont jetés) ; envoi par `PerformHttpRequest(url .. '?wait=false', cb, 'POST', json, { ['Content-Type'] = 'application/json' })` au plus un message toutes les 2 s par webhook ; sur code 429, attendre `retry_after` (corps JSON) puis réessayer une fois.
5. Jamais d'IP, de token ni de `target_idents` dans un embed ; identifiants affichés : license et `<@discordId>` si présent.

### 10.3 Connexion (bans)
1. `playerConnecting` : `deferrals.defer()`, `Wait(0)`, attendre `ready` (bans chargés), puis tester chaque identifiant (`GetPlayerIdentifiers`, minuscules) dans `banIndex`.
2. Ban trouvé et actif → `deferrals.done(ban_screen)` avec motif, date de fin (`os.date('%d/%m/%Y %H:%M', expiresAt)` ou `ban_never`) et référence `#id`.
3. Un ban couvre tous les identifiants connus au moment du ban (comme aujourd'hui) ; à une connexion bloquée, on n'ajoute pas les nouveaux identifiants (hors périmètre).

---

## 11. Ce qui devra passer par le bridge (QBCore / Qbox / standalone)

Aujourd'hui ESX. Les **nouveaux fichiers** n'utilisent le framework que via `server/fw.lua` (`FW.Name`) ; tout le reste est natif FiveM.
À la migration au gabarit POP, `FW.*` est remplacé par `Bridge.*` sans toucher au reste.

| Endroit | Aujourd'hui (ESX) | Bridge à la migration | Remarque QBCore / Qbox |
|---|---|---|---|
| `FW.Name` (nouveaux fichiers) | `xPlayer.getName()` | `Bridge.GetName(src)` | charinfo prénom + nom |
| Identité sanctions / reports / tp | license native | inchangé | indépendant du framework (bon choix multi-perso) |
| Compte joueurs, staff, ressources, heure | natifs (`GetNumPlayerIndices`, `GetPlayers`, `GetNumResources`) | inchangé | |
| `Roles.Of` (groupe → rôle) | `xPlayer.getGroup()` + `Config.GroupRoles` | fonction de groupe à ajouter au bridge (ou ACE) | QBCore : `QBCore.Functions.HasPermission` ; Qbox : ACE `group.*` |
| `Roles` identifiant des membres | `xPlayer.identifier` | `Bridge.GetIdentifier` | citizenid = par personnage : envisager la license (décision à prendre) |
| `requestPlayers` (liste joueurs) | `ESX.GetExtendedPlayers`, job, groupe | `Bridge.GetPlayers`, `Bridge.GetJob`, `Bridge.GetName` | |
| `playerAction` goto / bring | `xPlayer.getCoords` / `setCoords` | natifs `GetEntityCoords` + event client de téléportation | |
| freeze / kill | `esx:freezePlayer`, `esx:killPlayer` | events client propres à pop_admin | |
| money | `addAccountMoney` / `removeAccountMoney` / pop_inventory | `Bridge.AddMoney` / `RemoveMoney` (`cash`, `bank`, `black`) | |
| giveitem / giveSelf | pop_inventory ou `addInventoryItem` | `Bridge.AddItem` | |
| setjob, jobs, sociétés | `ESX.DoesJobExist`, tables `jobs`, `job_grades`, `addon_account*` | reste « ESX direct » regroupé (le bridge ne couvre pas la gestion des jobs) | QBCore : jobs dans `qb-core/shared/jobs.lua` : écran Jobs à masquer hors ESX |
| setgroup | `xPlayer.setGroup` + `UPDATE users` | « ESX direct » | QBCore : `QBCore.Functions.AddPermission` ; Qbox : ACE |
| notifications client | `pop_notify` sinon `ESX.ShowNotification` | `Bridge.Notify` | |
| `esx:playerLoaded`, `esx:setGroup` | handlers ESX | `Bridge.OnPlayerLoaded` ; setGroup sans équivalent | |
| revive | `esx_ambulancejob:revive` | event propre + compat `hospital:client:Revive` (QB) | |
| characters (skin) | `skinchanger`, `esx_skin` | hors bridge : fonction désactivée si absent | |
| diag sauvegarde ESX | ESX | à garder seulement si `Bridge.Framework == 'esx'` | |

---

## 12. Performance (~0,00 ms au repos)

- **Serveur** : aucun thread nouveau. La file Discord programme son envoi avec `SetTimeout(2000, flush)` seulement quand elle n'est pas vide (et s'arrête quand elle l'est).
  `playerConnecting` : lecture mémoire. Tableau de bord : calcul à la demande (boucle `GetNumResources` ≈ quelques centaines d'appels, uniquement sur demande d'un staff, `Throttle 1000`).
  Sanctions du jour : compteur en mémoire. Reports ouverts : en mémoire.
- **Client** : aucun thread nouveau permanent. Seul thread temporaire : l'affichage de l'avertissement (scaleform `MIDSIZED_MESSAGE`, `Wait(0)` pendant 8 s puis fin).
  Son d'alerte : `PlaySoundFrontend` ponctuel.
- **NUI** : `setInterval` du tableau de bord créé à l'affichage, détruit à la sortie de l'écran (Petit) ou de la page (Grand) et à la fermeture du menu. Aucun autre timer.
- `AdminRefreshFocus` / boucle de navigation : condition étendue `not Admin.rolesOpen and not Admin.panelOpen` (le panneau est à la souris).

---

## 13. Détails client à respecter

- `client/main.lua` : `Admin.panelOpen = false`, `Admin.duty = Config.DutyDefault` ; `AdminClose()` remet `panelOpen = false` ; message `config` étendu (§5.1).
- `client/reports.lua` :
  - au démarrage : `TriggerEvent('chat:addSuggestion', '/' .. Config.Reports.Command, 'Contacter le staff', { { name = 'texte', help = 'Explique ton problème' } })` ;
  - `pop_admin:reports:alert` → `AdminNotify(report_new_staff | report_msg_staff, 'info')` + `PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)` ;
  - `pop_admin:reports:player` → `AdminNotify` (durée longue pour `reply`) ; ces events sont reçus par **tous** les joueurs (pas de test `Admin.isAdmin`).
- `client/sanctions.lua` : `pop_admin:warned` → scaleform 8 s (`warned_title` en titre, motif en sous-titre) + `AdminNotify(warned_player)`. Reçu par tous les joueurs.
- `client/teleports.lua` : `pop_admin:tp:apply` → `AdminClose()`, puis `SetEntityCoords` du véhicule si le joueur est conducteur, sinon du ped ; `SetEntityHeading` ; `AdminNotify(tp_done)`.
  Import : la NUI lit `tab_admin_personas`, envoie `tpImport`, puis vide la clé localStorage.
- `client/dashboard.lua` : relais `dash`, `duty`, `discord` (events → `AdminSend`), callbacks `dashRequest`, `dutySet`, `discordRequest`, `discordTest`.

---

## 14. Recette (à vérifier en jeu par le client, sur ESX)

1. Démarrage propre : 3 tables créées, `bans.json` importé puis vidé, nouvelles perms présentes sur Fondateur / Directeur / Admin… (migration §7.4), `luacheck` 0/0, `luac5.4 -p`, `node --check`.
2. Tableau de bord dans les deux affichages, valeurs justes, actualisation seulement écran ouvert (resmon client à 0,00 ms menu fermé).
3. `/report` (court, long, spam, 2e message), alerte au staff en service seulement, prise en charge, réponse reçue par le joueur, aller / amener, clôture, historique, report conservé après restart.
4. Avertir / expulser (motif) / bannir (durée) ; refus sur un staff de niveau supérieur ; fiche joueur ; recherche par nom et par license ; ban bloque la reconnexion ; levée de ban permet la reconnexion.
5. Téléportations : enregistrer, liste partagée entre deux staffs, téléporter (à pied et en véhicule), supprimer, import des positions locales.
6. Discord : chaque catégorie avec un webhook de test, catégorie vide = rien envoyé, `@everyone` dans un report sans effet, écran d'état sans URL.
7. Chaque nouvel écran testé en Petit **et** en Grand ; Échap ferme proprement le panneau ; aucun tiret long dans les textes.
