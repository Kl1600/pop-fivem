# SPEC pop_impound : fourrière

Contrat commun des devs **Serveur**, **Client** et **NUI**. Les noms de ce document (fichiers, events, callbacks, clés, colonnes) sont **exacts** : on ne les change pas sans mettre ce fichier à jour.

Références : `docs/standard-international.md`, `docs/gabarit-pop.md`, `docs/direction-artistique.md` (Immersion), `templates/pop_base/README.md` (API `Bridge.*`, `Callback.*`, `L`, kit `Pop.*`).

---

## 1. Description

Fourrière simple et diégétique : **le geste avant l'interface**, aucune fenêtre, aucun focus NUI. Tous les choix sont des options du menu d'interaction (`Bridge.Target` : ox_target, qb-target, sinon prompt « [E] » avec molette).

1. **Mise en fourrière sur place** (job) : sur un véhicule vide, option « Mettre en fourrière » → sous-menu des motifs → l'agent sort son carnet et verbalise (10 s, annulable) → le véhicule est enlevé.
2. **Dépanneuse** (job) : sur le véhicule, « Charger sur la dépanneuse » → l'agent actionne la télécommande du plateau, gyrophares/feux de détresse allumés (6 s). Sur la dépanneuse : « Décharger » (3 s, n'importe où) ou, dans la zone de dépôt d'une fourrière, « Déposer en fourrière » → sous-menu des motifs → carnet (5 s).
3. **Avis de fourrière** : si le propriétaire est connecté, il reçoit un ticket papier (carte sur le côté) : plaque, véhicule, motif, lieu, frais.
4. **Récupération** (tout joueur) : au guichet, un PNJ agent derrière le comptoir. Option « Récupérer un véhicule » → le registre de la fourrière s'affiche en petite carte sur le côté (lecture seule) et les véhicules deviennent des options du PNJ → choix du véhicule → « Payer en espèces / par carte » → geste de paiement (2 s) → reçu papier. Le véhicule **attend déjà** sur une place de sortie (blip temporaire), sans téléportation ni fondu. Statuts :
   - `impounded` : mis en fourrière (prix de base, plus des frais par jour avec un plafond) ;
   - `lost` : perdu, absent du monde et pas vu depuis `Config.LostDelay` minutes ;
   - `destroyed` : épave, rendue réparée (demande `pop_vehiclepersistence`).

Prime au dépanneur (`Config.Reward`) : versée à la **sortie** du véhicule, quand le propriétaire a payé (jamais plus que ce qu'il a payé, agent connecté), seulement pour un véhicule qui a un propriétaire, et jamais pour son propre véhicule.

Le serveur décide de tout : job, service, distances, véhicule vide, propriété, prix, argent, durée minimale des gestes. Le client n'envoie jamais de montant, de propriétaire ou de propriétés de véhicule.

### Sources des véhicules (choisies à chaque appel, jamais mises en cache au démarrage)
| Source | Condition | Propriétaire | Statuts récupérables |
|---|---|---|---|
| `persistence` | `GetResourceState('pop_vehiclepersistence') == 'started'` | `exports.pop_vehiclepersistence:GetIdentifier(src)` (license par défaut) | impounded, lost, destroyed |
| `esx` | sinon, `Bridge.Framework == 'esx'` | `Bridge.GetIdentifier(src)` → `owned_vehicles.owner` | impounded, lost |
| `qbcore` | sinon, `qbcore` ou `qbox` | `Bridge.GetIdentifier(src)` → `player_vehicles.citizenid` | impounded, lost |
| `none` | standalone sans persistance | aucun | aucun. L'enlèvement supprime le véhicule ; pas de guichet (ni blip ni PNJ), `feature_disabled` |

`Config.VehicleSource = 'auto'` permet de forcer `'persistence' | 'esx' | 'qbcore' | 'none'`. Fonction serveur : `Impound.Source()` renvoie le nom de la source.

Les requêtes `owned_vehicles` / `player_vehicles` sont du SQL « framework direct », regroupé dans `server/sources.lua`, chaque appel dans un `pcall` (colonne ou table absente = source vide, pas d'erreur).

---

## 2. Arborescence

```
pop_impound/
  fxmanifest.lua          name 'pop_impound', author 'KL', lua54, dependency 'oxmysql', version '1.0.0' en dernier
  config.lua              réglages communs POP + réglages du script (section 8)
  locales/fr.lua en.lua es.lua de.lua ar.lua
  bridge/client.lua       copie exacte de templates/pop_base
  bridge/server.lua       copie exacte
  shared/locale.lua       copie exacte
  shared/callback.lua     copie exacte
  client/vehicle.lua      props (application), label du modèle, callback modelInfo, finalisation d'une sortie, blip temporaire
  client/gesture.lua      table Gesture : animation + objets en main + gyrophares + son, autour de Bridge.Progress
  client/menu.lua         table Menu : options sur une entité et sous-menus (échange d'options)
  client/tow.lua          attache / détache, état de remorquage, options de la dépanneuse, exports IsTowing / GetTowedVehicle
  client/job.lua          état du job, véhicule proche, options impound / tow, sous-menu motifs
  client/main.lua         lots (blip, PNJ du guichet, registre), avis et reçus (NUI), event notice
  server/common.lua       table Impound = {} : utilitaires, prix, verrous, clés, entités
  server/database.lua     CREATE TABLE, chargement des plaques en fourrière
  server/sources.lua      adaptateurs persistence / esx / qbcore / none
  server/impound.lua      begin / finish / untow, export ImpoundVehicle, avis au propriétaire, déconnexions
  server/release.lua      getVehicles / release, export IsImpounded
  web/index.html          kit/pop.css, style.css, kit/pop.js, script.js ; #registry et #tickets
  web/style.css
  web/script.js
  web/kit/pop.js          copie exacte
  web/kit/pop.css         copie exacte
  install/sql.sql         même CREATE TABLE que server/database.lua
  README.md               en + fr (modèle pop_bank) : installation en 3 étapes, config, exports, events
```
Moins de 600 lignes par fichier. Pas d'objet d'inventaire, donc pas de `items_*` dans `install/`.

Manifeste (ordre imposé) :
```lua
shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/vehicle.lua', 'client/gesture.lua', 'client/menu.lua',
                 'client/tow.lua', 'client/job.lua', 'client/main.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'server/common.lua', 'server/database.lua',
                 'server/sources.lua', 'server/impound.lua', 'server/release.lua' }
ui_page 'web/index.html'
files { 'web/index.html', 'web/**' }
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
```
Aucune autre `dependency` (ni pop_vehiclepersistence, ni pop_notify, ni pop_inventory, ni ox_lib, ni ox_target).

---

## 3. Events

Toutes les actions client → serveur passent par des **callbacks** (section 4), anti-spam compris. Il n'y a donc **aucun** `RegisterNetEvent` côté serveur.

| Nom | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_impound:client:forceDetach` | serveur → client (net) | `vehNetId` (number) | Le serveur a terminé ou annulé le remorquage (dépôt, `ImpoundVehicle` externe, entité disparue) : le client détache si besoin, retire les options de la dépanneuse et remet son état à zéro. |
| `pop_impound:client:notice` | serveur → client (net) | `data` : `{ plate, model, reason, coords = { x, y, z }, price, perDay }` | Avis de fourrière au propriétaire connecté. Le client calcule `label` (modèle) et `location` (rue + zone), puis NUI `ticket` (`kind = 'notice'`). Ignoré si `data` n'est pas une table. |
| `pop_impound:server:impounded` | serveur local (`TriggerEvent`) | `plate, ownerId\|nil, reasonId, officerSrc\|nil` | Pour les logs, pop_police, etc. Écoute : `AddEventHandler`. **Jamais** `RegisterNetEvent`. |
| `pop_impound:server:released` | serveur local (`TriggerEvent`) | `plate, src, status, price, method` | Idem. |

Notifications simples (erreurs, confirmations agent) : `Bridge.Notify(src, L('cle', ...), type)`. Avis et reçus : NUI du script (section 5), pas pop_notify (pas de dépendance).

---

## 4. Callbacks (`shared/callback.lua`)

Chaque handler serveur commence par : joueur chargé (`Bridge.GetPlayer(src)`), types des arguments, puis contrôles métier. En cas de refus, il renvoie `false, '<clé de locale>'` et le client notifie `L(err)`.

### Client → serveur
| Nom | Paramètres | Retour | Validations serveur |
|---|---|---|---|
| `pop_impound:begin` | `action` (`'impound'`\|`'tow'`\|`'drop'`), `vehNetId`, `towNetId?` (`tow` seulement) | `true` \| `false, err` | Voir §10. Enregistre `pending[src] = { action, veh, tow, at = GetGameTimer() }` (écrase l'ancien). |
| `pop_impound:finish` | `reasonId?` (obligatoire pour `impound` et `drop`) | `true` \| `false, err` | `pending[src]` existe, a moins de 60 s, et le temps écoulé est au moins 90 % de la durée de l'action. Refait **tous** les contrôles de `begin`. Vide `pending[src]` dans tous les cas. |
| `pop_impound:untow` | aucun | `true` \| `false, err` | `towing[src]` existe (`not_towing`) ; le joueur est à `Config.Tow.MaxDistance` ou moins de la dépanneuse. |
| `pop_impound:getVehicles` | `lotId` (string) | `{ vehicles = {...}, money = { cash, bank } }` \| `nil, err` | Lot existant, `Bridge.IsNear(src, lot.ped.coords.xyz, Config.UseDistance)`, source différente de `none` (`feature_disabled`). |
| `pop_impound:release` | `lotId, plate, method` (`'cash'`\|`'bank'`) | `true, { netId, plate, props, price, method, spot }` \| `false, err` | Voir §10, « Sortie ». `spot` = index du point de sortie dans `lot.spawns`. |

Élément de `vehicles` (envoyé par le serveur) : `{ plate = 'ABC123', model = 1234567 (hash non signé), status = 'impounded'|'lost'|'destroyed', reason = 'parking'|nil, days = 2|nil, price = 700 }`. Le prix est **affiché seulement** : `release` le recalcule.

### Serveur → client
| Nom | Paramètres | Retour |
|---|---|---|
| `pop_impound:modelInfo` | `model` (hash) | `valid` (bool : `IsModelInCdimage and IsModelAVehicle`, false pour `IsThisModelATrain`), `vtype` (`'automobile'`\|`'bike'`\|`'boat'`\|`'heli'`\|`'plane'`), déduit de `GetVehicleClassFromName` : 8/13 → bike, 14 → boat, 15 → heli, 16 → plane, sinon automobile. Le serveur vérifie que `vtype` fait partie de cette liste blanche. |

### Déroulés client
`Gesture.Run(name, label, duration, opts)` (§11) entoure chaque `Bridge.Progress`. Geste annulé → rien n'est envoyé (le `pending` expire tout seul).
- **Sur place** : option `action_impound` (véhicule) → `Menu.Sub` motifs → option `reason_<id>` → `begin('impound', netId)` → `Gesture.Run('ticket', L('progress_impound'), Config.Impound.Duration)` → `finish(reason)`.
- **Charger** : option `action_tow` (véhicule) → `begin('tow', vehNetId, towNetId)` → `Gesture.Run('remote', L('progress_tow'), Config.Tow.LoadDuration, { tow = towEntity })` → `finish()` → si `true`, attache (§10), options sur la dépanneuse, notification `tow_loaded`.
- **Décharger** : option `action_untow` (dépanneuse) → `Gesture.Run('remote', L('progress_untow'), 3000, { tow = towEntity })` → `untow` → si `true`, détache, pose le véhicule 8 m derrière (`GetOffsetFromEntityInWorldCoords(tow, 0.0, -8.0, 0.0)`, `SetVehicleOnGroundProperly`), notification `tow_unloaded`.
- **Déposer** : option `action_drop` (dépanneuse, dans une zone de dépôt) → `Menu.Sub` motifs → `begin('drop', towedNetId)` → `Gesture.Run('ticket', L('progress_drop'), Config.Impound.DropDuration)` → `finish(reason)`.
- **Guichet** : option `action_retrieve` (PNJ) → `getVehicles(lotId)` → liste vide : notification `no_vehicles` ; sinon le client ajoute `label`, envoie NUI `registry` et `Menu.Sub` avec une option par véhicule (`option_vehicle`) + `cancel`.
- **Choix** : option véhicule → NUI `registry` (`selected = plate`) → `Menu.Sub` : prix > 0 → `pay_cash` et `pay_bank` (label avec prix) ; prix 0 → `take_free` (méthode `'cash'`) ; puis `cancel`.
- **Sortie** : option de paiement → `Gesture.Run('pay_' .. method, L('progress_paying'), 2000)` (le PNJ joue `mp_common` / `givetake1_b`) → `release(lotId, plate, method)` → si `true` : registre masqué, `Menu.Close`, NUI `ticket` (`kind = 'receipt'`), attente de `NetworkDoesNetworkIdExist(netId)` (5 s maximum), `NetworkRequestControlOfEntity` (2 s maximum), `Vehicle.SetProps(veh, props)`, `SetVehicleNumberPlateText(veh, plate)`, blip temporaire. Si `false` : notification `L(err)`, registre masqué, `Menu.Close`.
- Le mode registre se ferme aussi à 30 s sans action ou si le joueur s'éloigne à plus de `Config.UseDistance + 3` m du PNJ (vérifié toutes les 500 ms, seulement pendant ce mode).

---

## 5. Messages NUI

**Aucun `SetNuiFocus`**, aucune fenêtre : la NUI affiche seulement (registre, tickets, sons). Les choix passent par `Bridge.Target`.

Style (identique à pop_notify) : cartes en verre sombre `rgba(10,10,12,.4)`, `backdrop-filter: blur(12px)`, bordure `1px solid rgba(255,255,255,.1)`, rayon `4px`, police `'TT Firs Neue', 'Segoe UI', Tahoma, sans-serif`, texte blanc, accent `#5d90ec` (`--pop-accent`, via `Config.AccentColor`), icônes SVG inline dans un rond blanc (pas de CDN), fondu 150 ms (`Pop.show`). **Pas de dégradé, pas de rose, pas d'ombre colorée.** Position : bord droit, centrées verticalement (gauche en RTL), largeur 300 px. Tous les textes via `data-locale` ou `Pop.t`. Montant : `currency + n.toLocaleString()`.

- **Registre** (`#registry`) : en-tête icône carnet + `registry_title`, nom du lot en petit. Une ligne par véhicule : label, plaque (chiffres à chasse fixe `font-variant-numeric: tabular-nums`), badge `status_<status>` (bordure accent pour `impounded`, blanc 40 % sinon), motif `reason_<id>` si présent, `days_ago` (`today` si 0), prix (`free` si 0). Ligne `selected` : bordure gauche 2 px accent. Pied : `money_cash` et `money_bank` avec les soldes. Au plus 6 lignes visibles, puis `registry_more` (`%d` restants).
- **Ticket** (`#tickets`, pile, le plus récent en haut, 3 au plus) : vrai papier clair (exception diégétique validée) : fond papier sobre, liseré accent en haut, icône reçu dans un rond sombre + titre, séparateurs pointillés en encre sombre, lignes « libellé : valeur », pied en petit. Dates et nombres dans la langue du serveur (clé de locale `date_locale`). Disparaît seul après `duration` ms.
  - `notice` : `notice_title` ; `ticket_plate`, `ticket_vehicle`, `ticket_reason`, `ticket_location`, `ticket_price` (+ `ticket_per_day` si `perDay > 0`) ; pied `notice_footer`.
  - `receipt` : `receipt_title` ; `ticket_plate`, `ticket_vehicle`, `ticket_paid` (`free` si 0), `ticket_method` (`method_cash` | `method_bank`), `ticket_spot` ; pied `receipt_footer` ; date `new Date(time * 1000).toLocaleString(langue)`.
- **Son** : généré par la NUI avec la Web Audio API (papier, bip), au `volume` reçu, ignoré si `volume <= 0`. Aucun fichier son.

### Lua → JS (`SendNUIMessage`)
```json
{ "action": "registry", "show": true, "lot": "Fourrière de Davis", "currency": "$", "selected": null,
  "money": { "cash": 1200, "bank": 5400 },
  "vehicles": [ { "plate": "ABC123", "label": "Sultan", "status": "impounded", "reason": "parking", "days": 2, "price": 700 },
                { "plate": "XYZ987", "label": "Blista", "status": "destroyed", "reason": null, "days": null, "price": 1000 } ] }
{ "action": "registry", "show": true, "selected": "ABC123" }
{ "action": "registry", "show": false }
{ "action": "ticket", "kind": "notice", "duration": 9000, "currency": "$", "sound": 0.25,
  "plate": "ABC123", "label": "Sultan", "reason": "parking", "location": "Vespucci Blvd, Little Seoul", "price": 500, "perDay": 100 }
{ "action": "ticket", "kind": "receipt", "duration": 9000, "currency": "$", "sound": 0.25,
  "plate": "ABC123", "label": "Sultan", "price": 700, "method": "bank", "spot": 2, "time": 1795000000 }
{ "action": "sound", "name": "beep", "volume": 0.25 }
```
- `registry` avec `vehicles` : remplace le contenu. Sans `vehicles` : met seulement à jour `selected`. `show: false` : masque.
- `ticket` : joue `paper` au volume `sound` (si > 0), affiche, retire après `duration`.
- `lot` : `lot.label or L('blip_name')`. `location` et `label` : calculés par le client Lua (jamais en locale).
- Messages du kit déjà gérés : `pop:prompt`, `pop:progress`, `pop:notify`, `pop:locale`.

### JS → Lua
Aucun `RegisterNUICallback` propre au script. Seul `pop:ready` (kit, géré par le bridge : langue, RTL, couleur).

---

## 6. Exports publics

### Serveur
| Export | Retour | Notes |
|---|---|---|
| `IsImpounded(plate)` | bool | Lecture en mémoire (`Impound.plates`), instantanée. |
| `ImpoundVehicle(vehNetId, reasonId, officerSrc?)` | `true` \| `false, err` | Pour d'autres ressources serveur (pop_police). Pas de contrôle de job ni de geste ; contrôle de l'entité, véhicule vide, motif valide. Même traitement que `finish` (`Impound.TakeVehicle`, avis au propriétaire compris). Pas de prime. À appeler dans un thread. |

### Client
| Export | Retour |
|---|---|
| `IsTowing()` | `bool, vehNetId\|nil` |
| `GetTowedVehicle()` | entité \| `nil` |

`pop_mechanic` ne réimplémente pas la dépanneuse : il lit ces exports (même `Config.Jobs`, avec le job mécano par défaut).

---

## 7. Schéma SQL

Créé au démarrage par `server/database.lua` (attendre `GetResourceState('oxmysql') == 'started'`), et copié à l'identique dans `install/sql.sql` :
```sql
CREATE TABLE IF NOT EXISTS `pop_impound` (
  `id`           INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `plate`        VARCHAR(16)  NOT NULL,              -- plaque normalisée (majuscules, sans espaces)
  `owner_id`     VARCHAR(250) NOT NULL,              -- format de la source (license, identifier ESX, citizenid)
  `origin`       VARCHAR(16)  NOT NULL,              -- 'persistence' | 'esx' | 'qbcore'
  `model`        BIGINT       NOT NULL,              -- hash non signé (modèle % 2^32)
  `props`        LONGTEXT     NULL,                  -- JSON des propriétés (format pop_vehiclepersistence / ESX / QB)
  `reason`       VARCHAR(32)  NOT NULL,              -- id de Config.Reasons
  `officer`      VARCHAR(100) NULL,                  -- Bridge.GetName de l'agent
  `officer_id`   VARCHAR(250) NULL,                  -- identifiant de l'agent (format de origin), prime versée à la sortie
  `impounded_at` BIGINT       NOT NULL,              -- os.time()
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_plate` (`plate`),
  KEY `idx_owner` (`owner_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```
- Au démarrage : `SELECT plate FROM pop_impound` → `Impound.plates[plate] = true`.
- Les véhicules **sans propriétaire** (PNJ, location, inconnus) n'ont pas de ligne : ils sont simplement supprimés.
- Les plaques présentes dans `enterprise_garage_vehicles` (pop_enterprisegarage, requête dans un `pcall`) n'ont **pas** de ligne non plus : `Forget` + suppression, puis le garage d'entreprise les ressort comme un véhicule « détruit ». Elles sont aussi exclues de la liste `lost`/`destroyed`.
- Côté framework, en plus de la ligne : `qbcore`, `UPDATE player_vehicles SET state = 2` à l'enlèvement et `state = 0` à la sortie ; `esx`, `UPDATE owned_vehicles SET stored = 0` aux deux (dans un `pcall`).

---

## 8. config.lua

```lua
Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale    = 'fr'      -- fr, en, es, de, ar (missing key -> 'en')
Config.Debug     = false
Config.Framework = 'auto'    -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'    -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'    -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'    -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem  = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_impound
------------------------------------------------------------------------
-- Where owned vehicles come from: 'auto' (pop_vehiclepersistence, else framework table) | 'persistence' | 'esx' | 'qbcore' | 'none'
Config.VehicleSource = 'auto'

-- Jobs allowed to tow / impound (Bridge.HasJob format: { job = minimum grade }).
Config.Jobs = { police = 0, mechanic = 0 }
Config.RequireDuty = true          -- must be on duty (en service)

-- Impound reasons (motifs). Text = locale key 'reason_<id>'.
Config.Reasons = { 'parking', 'abandoned', 'wreck', 'obstruction', 'police' }

Config.Impound = {
    Duration     = 10000,   -- ms, on-the-spot impound (sur place, carnet)
    DropDuration = 5000,    -- ms, drop from tow truck at the lot (dépôt)
    Distance     = 4.0,     -- m, player <-> vehicle
}

Config.Tow = {
    -- Tow truck models and where the towed vehicle sits (offset from 'bodyshell').
    Models = {
        flatbed = vec3(0.0, -2.35, 1.15),
    },
    LoadDuration = 6000,    -- ms
    MaxDistance  = 12.0,    -- m, tow truck <-> vehicle to load
    Beacons      = true,    -- beacons / hazard lights while loading (gyrophares, feux de détresse)
}

-- Prices (prix), always computed by the server. 0 = free.
Config.Prices = {
    Impound   = 500,    -- base price (prix de base)
    PerDay    = 100,    -- per full day in the impound (par jour)
    MaxDays   = 7,      -- days counted at most (plafond)
    Lost      = 250,
    Destroyed = 1000,   -- vehicle is returned repaired (rendu réparé)
}

-- A vehicle counts as "lost" only if nobody saw it for this many minutes.
Config.LostDelay = 30

-- Bonus for the tow worker, only for an owned vehicle that is not theirs (0 = none).
Config.Reward = { amount = 150, account = 'bank' }

Config.UseDistance    = 3.5     -- m, player <-> counter agent (agent du guichet)
Config.GiveKeys       = true    -- give a key on release if the player has none (pop_inventory / qb-vehiclekeys)
Config.Currency       = '$'
Config.TicketDuration = 9000    -- ms, notice / receipt on screen (avis, reçu)
Config.SoundVolume    = 0.25    -- 0.0 - 1.0, 0 = no sound (sons)

-- Impound lots (fourrières). Coordinates: Davis impound lot, Los Santos (à vérifier en jeu).
Config.Lots = {
    {
        id     = 'davis',
        label  = nil,                                  -- nil = locale 'blip_name'
        blip   = { sprite = 68, color = 47, scale = 0.8 },
        ped    = { model = 'mp_m_waremech_01', coords = vec4(409.09, -1622.85, 29.29, 228.0) }, -- agent behind the counter (required)
        drop   = { coords = vec3(393.5, -1617.5, 29.29), radius = 8.0 },                        -- tow drop zone (dépôt)
        spawns = {                                     -- release spots (places de sortie), first free one is used
            vec4(407.20, -1645.58, 29.31, 228.28),
            vec4(403.60, -1641.90, 29.29, 228.00),
            vec4(399.90, -1638.30, 29.29, 228.00),
        },
    },
}
```
Le dev client ajuste `ped`, `drop` et `spawns` en jeu (agent derrière un comptoir réel, places hors du champ du guichet si possible) ; les noms de clés ne changent pas.

---

## 9. Locales

Fichiers : `fr.lua` (complet ci-dessous), `en.lua` (référence et secours), `es.lua`, `de.lua`, `ar.lua` (`_rtl = true`). **Mêmes clés partout**, mêmes `%s`/`%d` dans le même ordre, tutoiement en fr. Clés communes du kit gardées en tête (`cancel`, `confirm`, `close`, `interact`, `progress_cancelled`, `no_permission`, `wrong_job`, `too_far`, `not_enough_money`, `missing_item`, `inventory_full`, `cooldown`, `busy`, `error`). Pour ajouter une langue, on copie `en.lua`. Vérification : `lua5.4 tools/check-locales.lua "resources/[pop]/pop_impound"` → OK.

```lua
    -- Textes propres au script :
    blip_name          = 'Fourrière',
    blip_vehicle       = 'Ton véhicule récupéré',
    -- Options du menu d'interaction
    action_impound     = 'Mettre en fourrière',
    action_tow         = 'Charger sur la dépanneuse',
    action_untow       = 'Décharger le véhicule',
    action_drop        = 'Déposer en fourrière',
    action_retrieve    = 'Récupérer un véhicule',
    option_vehicle     = '%s · %s · %s',            -- label, plaque, prix formaté
    pay_cash           = 'Payer en espèces · %s',
    pay_bank           = 'Payer par carte · %s',
    take_free          = 'Récupérer (gratuit)',
    reason_parking     = 'Stationnement gênant',
    reason_abandoned   = 'Véhicule abandonné',
    reason_wreck       = 'Épave',
    reason_obstruction = 'Voie bloquée',
    reason_police      = 'Saisie de police',
    -- Gestes
    progress_impound   = 'Rédaction de l’avis...',
    progress_drop      = 'Enregistrement du dépôt...',
    progress_tow       = 'Chargement...',
    progress_untow     = 'Déchargement...',
    progress_paying    = 'Paiement...',
    -- Registre
    registry_title     = 'Registre de la fourrière',
    registry_more      = '+ %d autres',
    status_impounded   = 'En fourrière',
    status_lost        = 'Perdu',
    status_destroyed   = 'Détruit',
    days_ago           = 'Depuis %d j',
    today              = "Aujourd'hui",
    free               = 'Gratuit',
    money_cash         = 'Espèces',
    money_bank         = 'Banque',
    -- Tickets papier
    notice_title       = 'Avis de fourrière',
    notice_footer      = 'À récupérer au guichet de la fourrière',
    receipt_title      = 'Reçu de fourrière',
    receipt_footer     = 'Ton véhicule t’attend sur le parking',
    ticket_plate       = 'Plaque',
    ticket_vehicle     = 'Véhicule',
    ticket_reason      = 'Motif',
    ticket_location    = 'Lieu',
    ticket_price       = 'Frais',
    ticket_per_day     = '+ %s par jour',
    ticket_paid        = 'Payé',
    ticket_method      = 'Paiement',
    method_cash        = 'Espèces',
    method_bank        = 'Carte',
    ticket_spot        = 'Place n° %d',
    -- Notifications
    impounded          = 'Véhicule %s mis en fourrière',
    removed            = 'Véhicule enlevé',
    reward             = 'Prime reçue : %s',
    key_description    = 'Clé du véhicule %s',
    tow_loaded         = 'Véhicule chargé',
    tow_unloaded       = 'Véhicule déchargé',
    no_vehicles        = "Aucun véhicule à récupérer",
    no_tow_truck       = 'Aucune dépanneuse à toi à proximité',
    already_towing     = 'Tu remorques déjà un véhicule',
    not_towing         = 'Tu ne remorques aucun véhicule',
    drop_too_far       = 'Approche la dépanneuse de la zone de dépôt',
    not_on_duty        = 'Tu dois être en service',
    vehicle_occupied   = 'Le véhicule est occupé',
    cannot_tow         = 'Ce véhicule ne peut pas être remorqué',
    already_impounded  = 'Ce véhicule est déjà en fourrière',
    vehicle_in_world   = 'Ton véhicule est encore en ville',
    not_owner          = "Ce véhicule n'est pas à toi",
    spawn_blocked      = 'La sortie est encombrée, réessaie dans un instant',
    invalid_model      = 'Modèle de véhicule introuvable',
    invalid_reason     = 'Motif invalide',
    feature_disabled   = 'La fourrière est indisponible sur ce serveur',
```
Montants dans `reward`, `option_vehicle`, `pay_*` : chaîne déjà formatée (`Impound.Money(n)` = `Config.Currency .. n` côté Lua, même chose côté JS).
Label du véhicule : jamais en locale, il vient du jeu (`GetLabelText(GetDisplayNameFromVehicleModel(model))`, ou le nom d'affichage si le résultat est `'NULL'`). Lieu : `GetStreetNameFromHashKey(GetStreetNameAtCoord(...))` + `GetLabelText(GetNameOfZone(...))`.

---

## 10. Règles serveur (sécurité)

### Commun
- `src` vient toujours de la source du callback. On n'utilise jamais un id de joueur envoyé par le client.
- Job : `Bridge.HasJob(src, Config.Jobs)` (sinon `wrong_job`), et si `Config.RequireDuty`, `Bridge.GetJob(src).onDuty` (sinon `not_on_duty`). Joueur mort (`Bridge.IsDead`) → `error`.
- Entités : `NetworkGetEntityFromNetworkId(tonumber(netId))`, puis `DoesEntityExist` et `GetEntityType == 2`. La plaque vient **du serveur** (`GetVehicleNumberPlateText`), normalisée (`upper`, sans espaces), jamais du client.
- Véhicule vide : `GetPedInVehicleSeat(veh, seat) == 0` pour les places -1 à 6 (sinon `vehicle_occupied`).
- Motif : présent dans `Config.Reasons` (sinon `invalid_reason`). `lotId` : présent dans `Config.Lots`. `method` : `'cash'` ou `'bank'`.
- Verrous : `Impound.busy[plate]` et `Impound.busyPlayer[src]` pendant tout traitement asynchrone (SQL, attente) → `busy`. Toujours libérés (y compris en cas d'erreur), et nettoyés à la déconnexion.
- Montants : seulement `Config.Prices` et `Config.Reward`, entiers, calculés sur le serveur.

### begin / finish
| Action | Contrôles |
|---|---|
| `impound` | Job, ped à `Config.Impound.Distance` ou moins du véhicule (`Bridge.IsNear`, sinon `too_far`), ped pas dans un véhicule, véhicule vide, véhicule ni attaché (`GetEntityAttachedTo == 0`) ni remorqué, modèle qui n'est pas une dépanneuse de `Config.Tow.Models`. |
| `tow` | Contrôles de `impound`, plus : `towing[src]` vide (`already_towing`), entité dépanneuse valide avec un modèle de `Config.Tow.Models` (hash comparé modulo 2^32), distance dépanneuse ↔ véhicule ≤ `Config.Tow.MaxDistance` (`no_tow_truck`), siège conducteur de la dépanneuse vide, véhicule cible ≠ dépanneuse, `GetVehicleType(veh)` dans `{ automobile, bike, quadbike, amphibious_automobile }` (sinon `cannot_tow`), plaque absente des remorquages en cours. |
| `drop` | `towing[src]` existe (`not_towing`), `GetEntityAttachedTo(veh) == towing[src].tow`, joueur à moins de `drop.radius + 5` m de `lot.drop.coords` et dépanneuse à `drop.radius` ou moins (`drop_too_far`). Le lot est celui dont la zone de dépôt est la plus proche. |

`finish('tow')` : on lit les infos du véhicule depuis la source (`Impound.GetInfo(plate)` : `{ ownerId, origin, model, props, lastSeen }` ou `nil`). Avec la persistance, on appelle `Forget(plate, true, true)` (on garde l'entité, voir §15). On enregistre `towing[src] = { tow, veh, plate, info }`, puis on renvoie `true`. Le client attache : il demande le contrôle (2 s), puis `AttachEntityToEntity(veh, tow, GetEntityBoneIndexByName(tow, 'bodyshell'), offset.x, offset.y, offset.z, 0.0, 0.0, 0.0, false, false, true, false, 20, true)`.

`untow` : avec la persistance et `info.ownerId`, on appelle `Restore(plate, ownerId, data, src)`, avec `data = info.props` dont `x, y, z, heading` sont remplacés par les coordonnées serveur de l'entité. On vide ensuite `towing[src]`.

Enlèvement (`finish('impound'|'drop')` et `ImpoundVehicle`), fonction unique `Impound.TakeVehicle(veh, reasonId, officerSrc)` :
1. Infos : `towing[src].info` pour un dépôt, sinon `Impound.GetInfo(plate)`. Coordonnées serveur de l'entité lues **avant** suppression (pour l'avis).
2. Plaque déjà dans `Impound.plates` → `DeleteEntity` seulement (copie en trop), renvoie `already_impounded`.
3. Plaque de garage d'entreprise, ou pas de propriétaire → `Forget(plate)` si la persistance tourne, `DeleteEntity`, notification `removed`, pas de ligne, pas de prime, pas d'avis.
4. Sinon : `INSERT INTO pop_impound (...)` (en cas d'échec : `error`, rien n'est supprimé), `Impound.plates[plate] = true`, `Forget(plate)` (persistance) ou mise à jour du framework, puis `DeleteEntity(veh)`.
5. Prime : **plus rien n'est versé à l'enlèvement**. On enregistre seulement `officer_id` (identifiant de l'agent au format de `origin`) dans la ligne si l'agent y a droit : véhicule avec propriétaire, propriétaire différent de l'agent, jamais via l'export. La prime est versée dans `release`, après le `DELETE` et la création du véhicule : `Bridge.AddMoney(officerSrc, Config.Reward.account, min(amount, prix payé))` si l'agent est en ligne. L'argent ne vient donc que d'un propriétaire qui a payé davantage : mettre en fourrière des voitures volées ou abandonnées ne rapporte rien.
6. Avis : propriétaire en ligne (on cherche dans `Bridge.GetPlayers()` le joueur dont l'identifiant correspond) → `TriggerClientEvent('pop_impound:client:notice', ownerSrc, { plate, model, reason = reasonId, coords = { x, y, z }, price = Config.Prices.Impound, perDay = Config.Prices.PerDay })`. L'agent reçoit `impounded` (et `reward`). Le serveur émet `pop_impound:server:impounded`.
7. Si c'était un dépôt : `towing[src] = nil` et `TriggerClientEvent('pop_impound:client:forceDetach', src, netId)`.

### getVehicles (liste)
- On calcule une seule fois `Impound.WorldPlates()` : un passage sur `GetAllVehicles()` → `[plate] = entity`.
- `impounded` : `SELECT ... FROM pop_impound WHERE owner_id IN (?, ?)`, avec l'identifiant de la persistance et l'identifiant du framework (deux formats différents, pas de collision). Prix = `Impound + PerDay * min(floor((now - impounded_at) / 86400), MaxDays)`.
- Avec la persistance : `SELECT plate FROM persistent_vehicles WHERE owner_id = ?`. Pour chaque plaque, on ignore celles qui sont en fourrière, en remorquage ou au garage d'entreprise. On lit ensuite `GetVehicle(plate)` (mémoire, plus récente). Entité présente et pas épave → ignorée. Entité épave (`Impound.IsWrecked` : santé ≤ 0, moteur ≤ -3900 ou carrosserie ≤ 0), ou pas d'entité et données d'épave (`engineHealth ≤ -3900`, `bodyHealth ≤ 0` ou `health ≤ 0`) → `destroyed`. Pas d'entité, `claimed == false` et `now - lastSeen ≥ LostDelay * 60` → `lost`. Sinon le véhicule est ignoré.
- Sans la persistance : ESX `owned_vehicles WHERE owner = ? AND stored = 0`, QB `player_vehicles WHERE citizenid = ? AND state = 0`, absents du monde → `lost`. Modèle : `vehicle.model` (ESX) ou `mods.model` puis `GetHashKey(vehicle)` (QB). Pas de `destroyed` (indétectable), pas de `LostDelay` (pas de date).
- `money` = `Bridge.GetMoney(src, 'cash')`, `Bridge.GetMoney(src, 'bank')`.

### release (sortie) : ordre imposé, contre la duplication
1. Lot valide, joueur à `Config.UseDistance` ou moins de `lot.ped.coords.xyz` (`too_far`), `method` valide, `plate` de type string d'au plus 16 caractères puis normalisée, verrous libres (`busy`).
2. On reconstruit l'entrée **pour cette plaque et ce joueur** avec la logique de la liste : sinon `not_owner`. Propriété vérifiée par `owner_id`.
3. Entité dans le monde (`WorldPlates`) : vivante → `vehicle_in_world`. Épave occupée → `vehicle_occupied`.
4. `Callback.Await('pop_impound:modelInfo', src, model)` → `valid` et `vtype` dans la liste blanche, sinon `invalid_model`.
5. Point de sortie : premier `lot.spawns` sans véhicule à 3 m ou moins, sinon `spawn_blocked`. `spot` = son index.
6. Prix recalculé. Si `price > 0` : `Bridge.RemoveMoney(src, method, price, 'pop_impound')`, sinon `not_enough_money`.
7. `impounded` : `DELETE FROM pop_impound WHERE id = ?`. Si `affectedRows ~= 1` → remboursement (`Bridge.AddMoney`), `error`. Sinon `Impound.plates[plate] = nil`.
   `lost`/`destroyed` (persistance) : `Forget(plate)` (fait disparaître toute copie chez le joueur qui la détient), `DeleteEntity` de l'épave éventuelle, `Wait(1000)`, puis nouveau passage `WorldPlates` : on supprime toute copie vide portant cette plaque. Si une copie est occupée : remboursement, `Restore` des anciennes données, `vehicle_in_world`.
8. `CreateVehicleServerSetter(model, vtype, x, y, z, w)`, puis attente de `DoesEntityExist` (3 s). En cas d'échec : remboursement, réinsertion de la ligne ou `Restore` des anciennes données, `error`. Ensuite `SetVehicleNumberPlateText(veh, plate)`, `SetEntityRoutingBucket(veh, GetPlayerRoutingBucket(src))`. Portes verrouillées : non (le véhicule attend son propriétaire sur la place).
9. `props` : les données stockées. Pour `destroyed` : `engineHealth`, `bodyHealth`, `tankHealth` et `health = 1000.0`, `tyres`, `doorsBroken` et `windowsBroken = {}`. On force `plate` et `model`, puis `x, y, z, heading` = point de sortie.
10. Source : persistance → `Restore(plate, ownerId, props, src)`. Framework → `state = 0` / `stored = 0`.
11. Clés si `Config.GiveKeys`, dans `Impound.GiveKeys(src, plate)`, tout sous `pcall` :
    - pop_inventory lancé : si aucun objet de `exports.pop_inventory:GetPlayerItems(src, 'carkeys')` n'a `meta.plate` (normalisée) égale à `plate`, alors `exports.pop_inventory:GiveItem(src, 'carkeys', 1, { plate = plate, description = L('key_description', plate) })` ;
    - sinon `qb-vehiclekeys` lancé : `TriggerClientEvent('vehiclekeys:client:SetOwner', src, plate)` ;
    - sinon rien.
12. `SetTimeout(10000)` : nouveau passage, et suppression de toute **autre** entité vide qui porte la plaque (filet contre la persistance).
13. `pop_impound:server:released`, puis retour de `true, { netId = NetworkGetNetworkIdFromEntity(veh), plate, props, price, method, spot }`.

### Déconnexion / arrêt
- `Bridge.OnPlayerDropped` et `Bridge.OnPlayerUnloaded` : on supprime `pending[src]` et `busyPlayer[src]`. Si `towing[src]` existe : `Restore` aux coordonnées actuelles de l'entité (ou aux anciennes données si l'entité n'existe plus), puis `towing[src] = nil`.
- `onResourceStop` (serveur) : la même chose pour tous les remorquages.

---

## 11. Client : détails

### Répartition
- **Client Lua** : targets, sous-menus, gestes (anim, objets, gyrophares), attache, PNJ, blips, calcul de `label` / `location`, envoi des messages NUI (`registry`, `ticket`, `sound`).
- **NUI** : affichage seul du registre, des tickets et lecture des sons. Aucune logique métier, aucun appel vers Lua hors `pop:ready`.

### `Menu` (`client/menu.lua`)
Sous-menu = échange des options d'une entité (fonctionne avec ox_target, qb-target et le prompt, sans modifier le bridge).
- `Menu.Set(key, entity, options)` : `Bridge.Target.Remove(ancien id de key)`, puis `Bridge.Target.AddLocalEntity(entity, options)`.
- `Menu.Sub(key, entity, options, timeoutMs)` : mémorise les options de base de `key` la première fois, puis `Menu.Set` ; retour automatique aux options de base après `timeoutMs` (15000 pour les motifs, 30000 au guichet).
- `Menu.Close(key)` : remet les options de base. `Menu.Clear(key)` : retire tout.
- Chaque sous-menu se termine par `cancel` (`fas fa-xmark`) → `Menu.Close`. Motifs : `fas fa-file-pen`. Véhicules du registre : `fas fa-car`. Paiement : `fas fa-money-bill` / `fas fa-credit-card`.
- Avec ox_target, le menu se referme après un clic : le joueur revise l'entité pour voir le sous-menu (comportement normal d'ox_target).

### `Gesture` (`client/gesture.lua`)
`Gesture.Run(name, label, duration, opts)` → bool. Charge les objets **au moment du geste** (`RequestModel`, 1 s maximum, sinon geste sans objet), les attache à la main (`AttachEntityToEntity`, objets locaux non réseau, sans collision), si `opts.tow` et `Config.Tow.Beacons` allume les feux (ci-dessous), joue `beep` si le geste est `remote`, appelle `Bridge.Progress(label, duration, { anim = g.anim })` (annulable avec `Config.Keys.Cancel`), puis supprime les objets, `SetModelAsNoLongerNeeded`, remet les feux et renvoie le résultat. Avant le geste : `TaskTurnPedToFaceEntity` vers le véhicule / la dépanneuse / le PNJ (800 ms).

| Geste | Animation | Objets (modèle, os, pos, rot) (à ajuster en jeu) |
|---|---|---|
| `ticket` | `amb@medic@standing@timeofdeath@base` / `base`, flag 49 | `prop_notepad_01`, 18905, `(0.10, 0.02, 0.05)`, `(10.0, 0.0, 0.0)` ; `prop_pencil_01`, 58866, `(0.11, -0.02, 0.001)`, `(-120.0, 0.0, 0.0)` |
| `remote` | `anim@mp_player_intmenu@key_fob@` / `fob_click`, flag 49 | `p_car_keys_01`, 57005, `(0.11, 0.03, -0.03)`, `(-90.0, 0.0, 0.0)` |
| `pay_cash` | `mp_common` / `givetake1_a`, flag 48 | `prop_anim_cash_note`, 57005, `(0.12, 0.03, -0.02)`, `(0.0, 0.0, 0.0)` |
| `pay_bank` | `mp_common` / `givetake1_a`, flag 48 | `prop_cs_credit_card`, 57005, `(0.12, 0.03, -0.02)`, `(0.0, 0.0, 0.0)` |

Feux de la dépanneuse : `NetworkRequestControlOfEntity` (1 s, sinon on passe), feux de détresse (`SetVehicleIndicatorLights(tow, 0/1, true)`), et gyrophares muets si le modèle en a (`SetVehicleHasMutedSirens(tow, true)`, `SetVehicleSiren(tow, true)`). État d'origine remis à la fin du geste (y compris annulation).

Sons : `SendNUIMessage({ action = 'sound', name = 'beep', volume = Config.SoundVolume })`, rien si `Config.SoundVolume <= 0`. Les tickets portent `sound = Config.SoundVolume`.

### Lots et guichet (`client/main.lua`)
- **Source active côté client** : `Impound.Enabled()` vaut `Config.VehicleSource ~= 'none' and (Config.VehicleSource ~= 'auto' or Bridge.Framework ~= 'standalone' or GetResourceState('pop_vehiclepersistence') == 'started')`. Si false : ni blip ni PNJ (l'enlèvement par job reste actif).
- Un blip par lot (nom `lot.label or L('blip_name')` via `AddTextEntry`).
- **PNJ** : créé localement à moins de 60 m, supprimé au-delà de 80 m (modèle chargé à ce moment puis `SetModelAsNoLongerNeeded`). Thread à `Wait(1500)` (`Wait(5000)` au-delà de 300 m). Figé, invincible, `SetBlockingOfNonTemporaryEvents`, scénario `WORLD_HUMAN_CLIPBOARD`. À sa création : `Menu.Set('office_<id>', ped, { { label = L('action_retrieve'), icon = 'fas fa-warehouse', distance = Config.UseDistance, onSelect = ... } })` ; à sa suppression : `Menu.Clear`. Au paiement, il joue `mp_common` / `givetake1_b` (flag 48). Supprimé à l'arrêt de la ressource.
- **Blip temporaire** du véhicule rendu (`client/vehicle.lua`) : `AddBlipForEntity`, nom `blip_vehicle`, retiré quand le joueur monte dedans ou après 120 s (thread à 1000 ms seulement pendant ce temps).
- **Avis** : `pop_impound:client:notice` → `label`, `location` → NUI `ticket` `notice` (`duration = Config.TicketDuration`).

### Job (`client/job.lua`)
`Bridge.OnPlayerLoaded` et `Bridge.OnJobUpdate` → `hasJob` (même format que `Config.Jobs`, avec le service si `Config.RequireDuty`). Le thread de proximité tourne **seulement si `hasJob`** : toutes les 1000 ms, à pied, il cherche le véhicule le plus proche à 5 m ou moins (`GetGamePool('CVehicle')`, en excluant le véhicule remorqué et les dépanneuses). S'il change (et qu'aucun sous-menu n'est ouvert sur lui) : `Menu.Set('vehicle', veh, options)`. Options :
- `action_impound` (`fas fa-truck-ramp-box`) : `canInteract` = véhicule sans conducteur ;
- `action_tow` (`fas fa-link`) : pas de remorquage en cours, et ma dernière dépanneuse (`GetVehiclePedIsIn(ped, true)` dont le modèle est dans `Config.Tow.Models`) à `MaxDistance` ou moins.

Tout est retiré quand `hasJob` repasse à false.

### Remorquage (`client/tow.lua`)
État `{ tow, veh, netId }`. Après l'attache : `Menu.Set('tow', tow, options)` :
- `action_untow` (`fas fa-link-slash`) ;
- `action_drop` (`fas fa-square-parking`) : `canInteract` = dépanneuse à `lot.drop.radius` ou moins du `lot.drop.coords` d'un lot.

Toutes les 2000 ms pendant un remorquage, si `tow` ou `veh` n'existe plus : remise à zéro. `pop_impound:client:forceDetach` : `DetachEntity` si l'entité existe, `Menu.Clear('tow')`, remise à zéro. À l'arrêt de la ressource : détache.

### Props (`client/vehicle.lua`)
`Vehicle.SetProps(veh, props)` lit le format de `pop_vehiclepersistence/client/props.lua`, avec les mêmes noms de clés que les props ESX et QB (`modEngine`, `color1`, etc.), plus `fuel`/`fuelLevel` (décor `fFuel` s'il est enregistré), `tyres`, `doorsBroken` et `windowsBroken`. Il n'appelle pas ESX directement.

## 12. Performance (~0,00 ms au repos)
- Aucun `Wait(0)` permanent. Les seules boucles par image sont celles du bridge (prompt à portée) et de `Bridge.Progress` pendant un geste.
- Animations, objets, modèle du PNJ et sons chargés **seulement au moment de l'action**, libérés ensuite.
- Joueur sans job : un seul thread pour le PNJ (1500 à 5000 ms) et les zones du bridge. Mode registre : un thread à 500 ms, seulement pendant ce mode. Blip temporaire : 1000 ms, 120 s au plus.
- Avec le job : un thread à 1000 ms. En remorquage : un de plus à 2000 ms.
- NUI : rien d'affiché, aucun timer au repos.
- Serveur : aucune boucle. `GetAllVehicles()` seulement sur appel (liste et sortie), une fois par appel. Pas de requête SQL dans une boucle, sauf la requête par propriétaire.

## 13. Cas limites
- Démarrage avant pop_vehiclepersistence / pop_inventory (`[pop]` dans l'ordre alphabétique) : les `GetResourceState` sont lus **à chaque appel**. Pour `Bridge.*Money('cash')` = objet `cash`, le bridge détecte l'inventaire au chargement : sur le serveur POP, `pop_inventory` doit démarrer avant (demander au Chef 1 d'ajouter `ensure pop_inventory` avant `ensure [pop]` dans `pop.cfg`), sinon c'est l'argent ESX qui est débité. À écrire dans le README.
- Deux joueurs paient la même plaque en même temps : `busy[plate]` et `DELETE ... affectedRows`.
- Option de paiement cliquée deux fois : `Bridge.Progress` refuse un second geste, puis `busyPlayer[src]` côté serveur.
- Solde insuffisant : les deux options de paiement restent visibles, le serveur répond `not_enough_money`.
- Persistance redémarrée pendant un remorquage : `Restore` échoue (pcall) et le véhicule reste dans le monde, sans suivi. Pas de perte d'argent.
- Véhicule coulé dans l'eau : il existe dans le monde, donc `vehicle_in_world`. Un agent le sort de l'eau ou le met en fourrière sur place. À vérifier en jeu.
- Véhicule avec sabot (pop_inventory) : peut être mis en fourrière. L'état `clamped[netId]` de pop_inventory reste en mémoire (problème connu, côté pop_inventory, hors périmètre).
- Propriétaire hors ligne à l'enlèvement : pas d'avis (il verra le véhicule au registre).
- Clé gardée par le propriétaire pendant la fourrière : normal. La clé n'est jamais retirée.
- Modèle d'addon supprimé du serveur : `invalid_model` avant tout paiement.
- Standalone : `Bridge.RemoveMoney` renvoie false, donc on met tous les `Config.Prices` à 0 (option `take_free`) avec `Config.VehicleSource = 'persistence'`.
- Véhicule de garage d'entreprise : jamais dans la liste, jamais de ligne (voir §7).
- Joueur qui change de personnage (`OnPlayerUnloaded`) : même nettoyage qu'une déconnexion.
- Pas de téléportation : le joueur n'est jamais déplacé. Le véhicule apparaît sur une place du parking pendant que le joueur est au guichet ; aucun fondu n'est nécessaire.

## 14. Hors périmètre
Fourniture de la dépanneuse (pop_enterprisegarage / pop_mechanic), compte société des frais, amendes (pop_police), commandes admin, logs Discord (l'event local `pop_impound:server:*` le permet), bateaux et aéronefs, avis différé pour un propriétaire hors ligne, intégration fine des garages de framework (esx_garage, qb-garages) au-delà de `stored`/`state`.

---

## 15. Changements demandés à pop_vehiclepersistence (Chef 4, rétrocompatibles)

Dans `server/storage.lua`. Rien d'autre ne change : les exports et events existants restent les mêmes. Mettre aussi à jour le README de pop_vehiclepersistence.

1. **`Forget(plate, keepEntity, keepRow)`** : 2e et 3e paramètres **facultatifs**. Si `keepRow == true`, la ligne `persistent_vehicles` reste en base (seule la mémoire est oubliée) : pop_impound l'utilise au chargement sur la dépanneuse, pour que le véhicule ne soit pas perdu si le serveur s'arrête pendant le remorquage. Si `keepEntity == true`, on n'envoie **pas** `pop_vehiclepersistence:despawnVehicle` au détenteur. Tout le reste est inchangé (`forgotten`, mémoire, `DELETE`). Sans ce paramètre, le comportement actuel est gardé (pop_enterprisegarage n'est pas touché). Utilité : la boucle spatiale (`spatialTick`) ne doit pas faire disparaître un véhicule pendant qu'il est sur la dépanneuse.

2. **Nouvel export `GetVehicle(plate)`** → `nil` ou :
   ```lua
   { plate = plate, owner = originalOwner[plate], data = <copie profonde de allVehicles[plate]>,
     lastSeen = lastSeen[plate] or 0, claimed = (spawnedPlates[plate] ~= nil and GetPlayerName(spawnedPlates[plate]) ~= nil) }
   ```
   Plaque normalisée avec `P.normalPlate`. Renvoie `nil` si la plaque n'est pas suivie ou est `isForgotten`. La copie protège l'état interne (un `json.decode(json.encode(v))` suffit).

3. **Nouvel export `Restore(plate, ownerId, data, claimer)`** → bool. Remet un véhicule sous suivi tout de suite, même s'il a été oublié :
   - refus (`false`) si `plate` est vide, si `ownerId` n'est pas une string ou si `data` n'est pas une table ;
   - `forgotten[plate] = nil` ;
   - `data.plate = plate`, et `data.netId = nil`. Les coordonnées et `heading` viennent de `data` (l'appelant est un script serveur, donc de confiance) ;
   - `originalOwner[plate] = ownerId`, `allVehicles[plate] = data`, `lastSeen[plate] = os.time()`, `lastSnapshots[plate] = snapshot(data)`, `gridUpdate(plate, data)` ;
   - si `claimer` est en ligne : `spawnedPlates[plate] = claimer`, `lastRespawn[plate] = GetGameTimer()`. Si `current[claimer]` existe : `current[claimer].vehicles[plate] = data` ;
   - `REPLACE INTO persistent_vehicles (plate, owner_id, vehicle_data, last_seen) VALUES (?, ?, ?, ?)`, puis renvoie `true`.

   Sans `Restore`, un véhicule sorti de la fourrière resterait ignoré 120 s (`forgotten`) après `Forget`, et il serait perdu si le joueur se déconnecte dans ce délai.

Toujours utiliser ces exports dans un `pcall` côté pop_impound, après avoir vérifié `GetResourceState('pop_vehiclepersistence') == 'started'`.

---

## 16. Vérifications avant push
`luacheck "resources/[pop]/pop_impound"` 0/0, `luac5.4 -p` sur chaque `.lua`, `node --check web/script.js`, `tools/check-locales.lua` OK. Captures du registre et des deux tickets (avis, reçu) en fr et en ar (RTL). Test en jeu sur ESX, avec ox_target **et** sans (prompt E) : enlèvement sur place (carnet visible, annulation avec X), chargement (télécommande, feux), déchargement, dépôt, avis reçu par le propriétaire, sortie `impounded` / `lost` / `destroyed`, double clic sur Payer, tentative de sortie d'un véhicule présent en ville, aucun focus NUI à aucun moment.
