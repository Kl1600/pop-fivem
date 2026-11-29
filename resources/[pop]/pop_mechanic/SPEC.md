# pop_mechanic : cahier des charges (SPEC)

Contrat commun aux devs **Serveur**, **Client** et **NUI**. Les noms (events, callbacks, clés, champs JSON) sont **exacts** : ne pas les changer sans mettre à jour ce fichier.

Références : `docs/standard-international.md`, `docs/direction-artistique.md` (sections Visuel et **Immersion**), `docs/gabarit-pop.md`, `templates/pop_base/README.md` (API `Bridge.*`, `Callback.*`, `L()`, kit `Pop.*`).

> **Langues :** le standard POP du 25/11/2026 prime sur la consigne générique de l'agent : 5 langues (`fr`, `en`, `es`, `de`, `ar`), `Config.Locale = 'fr'`, anglais en secours.

---

## 1. Description

Métier de mécanicien, court et immersif : **le geste avant l'interface**. Aucune grande fenêtre : tout se fait par les options du menu d'interaction (`Bridge.Target` : ox_target / qb-target, sinon prompt « [E] »), sur le comptoir et sur le véhicule. Chaque action a son animation, son objet en main et sa durée (`Bridge.Progress`, annulable avec X).

1. **Prendre son service** : option sur le point service, geste du bloc-notes.
2. **Acheter ses pièces** : une option par pièce au comptoir, geste « prendre le carton ».
3. **Diagnostiquer** : option sur le véhicule. Portière conducteur ouverte, **tablette de diagnostic** en main. L'écran de la tablette montre une **silhouette du véhicule vue de dessus** avec les zones colorées (moteur, carrosserie, pneus, réservoir ou batterie) et le **devis**, calculé par le serveur.
4. **Réparer pièce par pièce** : après le diagnostic, l'option « Réparer » n'apparaît **qu'à l'endroit utile** (capot, roue, arrière). Capot ouvert, outils posés au sol, outil en main, petit son, puis outils ramassés. La pièce est consommée.
5. **Facturer** depuis la tablette. Le client reçoit un **ticket papier** à l'écran : Payer espèces / Payer carte / Refuser. Le ticket disparaît de lui-même.

Esprit GTA 6 : étapes courtes (diagnostiquer, se placer, réparer, facturer) ; vrai choix **atelier** (réparation complète) ou **sur place** (provisoire, plafonnée à `Config.FieldRepairMax` pour moteur et carrosserie) ; le bon outil pour la bonne panne (une pièce par système).

### Fonctionnalités (et rien de plus)

| # | Fonction | Détail |
|---|---|---|
| F1 | Prise de service | Option sur le point service de chaque garage. État interne, job vérifié par Bridge. |
| F2 | Comptoir de pièces | Une option par pièce. Paiement espèces puis carte (`Config.PayOrder`). |
| F3 | Diagnostic | Le serveur lit l'état réel (natives serveur OneSync) et fige un devis. Tablette avec silhouette. |
| F4 | Réparation | Moteur, carrosserie, pneu (roue par roue), réservoir ou batterie. Validation serveur en 2 temps. |
| F5 | Facture | Lignes cochées sur la tablette. Ticket chez le client : espèces, carte ou refus. Partage mécano / société. |
| F6 | Infos utiles | Kilométrage (pop_kilometrage), essence (affichage seul), client qui a les clés (pop_vehiclepersistence), si lancés. |

---

## 2. Dépendances et existant

| Ressource | Usage | Obligatoire |
|---|---|---|
| framework, inventaire, target | via `bridge/` (détection auto) | non |
| oxmysql | **aucun** : rien n'est stocké | non |
| OneSync | natives serveur de santé du véhicule | **oui** (standard actuel) |
| pop_kilometrage | `exports.pop_kilometrage:GetMileage(plate, cb)` | non (`GetResourceState`) |
| pop_vehiclepersistence | `exports.pop_vehiclepersistence:PlayerHasKey(src, plate)` | non |
| pop_notify | utilisé automatiquement par `Bridge.Notify` | non |

**Ne pas refaire ni appeler :** pop_bennys (esthétique, tuning), pop_fuel (on lit seulement le niveau), pop_enterprisegarage (dépanneuse : le README explique comment y ajouter un garage `mechanic`), pop_impound (fourrière), pop_inventory côté moteur à pistons / démontage de roue (`engine.lua`, `client/items/tyres.lua`, `vg_engine:*`) : autre système, les deux cohabitent.

**Persistance :** pop_vehiclepersistence sauvegarde déjà `engineHealth`, `bodyHealth`, `tankHealth` et `tyres`. Les réparations appliquées par les natives sont donc enregistrées sans appel.

---

## 3. Arborescence exacte

Chaque fichier fait **moins de 600 lignes**. Les fichiers *copie* viennent de `templates/pop_base` et ne se modifient jamais. Pas de `install/sql.sql` : aucune table.

```
resources/[pop]/pop_mechanic/
  fxmanifest.lua
  config.lua
  README.md                 en + fr (install en 3 étapes, config, exports, events)
  SPEC.md
  bridge/client.lua         copie
  bridge/server.lua         copie
  shared/locale.lua         copie
  shared/callback.lua       copie
  locales/fr.lua            référence complète
  locales/en.lua            secours, mêmes clés
  locales/es.lua
  locales/de.lua
  locales/ar.lua            _rtl = true
  client/main.lua           table Mech, état, blips, options service + comptoir
  client/gestures.lua       GESTURES, Mech.Gesture (anim + objets + portes), Mech.Sound
  client/vehicle.lua        boucle « véhicule proche » (en service), options du véhicule, points de réparation
  client/repair.lua         diagnostic, réparation, handler applyRepair
  client/nui.lua            tablette, ticket, RegisterNUICallback
  server/common.lua         table Mechanic : IsMechanic, CanWork, cooldowns, GetVehicle, ReadVehicle, GarageAt, DepositSociety
  server/duty.lua           getState, toggleDuty, exports, nettoyage (drop / unload / changement de job)
  server/parts.lua          buyPart
  server/diagnostic.lua     diagnose, devis
  server/repair.lua         startRepair, finishRepair, cancelRepair
  server/billing.lua        getNearbyPlayers, sendInvoice, answerInvoice, expirations
  web/index.html            #tablet (avec la silhouette SVG inline) et #ticket
  web/style.css
  web/script.js
  web/kit/pop.js            copie
  web/kit/pop.css           copie
  install/items_ox.lua
  install/items_qb.lua
  install/items_esx.sql
  install/items_pop.lua     à transmettre au propriétaire de pop_inventory
  install/jobs_esx.sql      job mechanic + grades + compte society_mechanic (ESX)
  install/images/           5 png 100x100 + .webp pour pop_inventory
```

### fxmanifest.lua

```lua
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_mechanic'
author 'KL'
description 'Mechanic job: diagnostic tablet, repairs, parts, invoices'
version '1.0.0'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/main.lua', 'client/gestures.lua', 'client/nui.lua', 'client/repair.lua', 'client/vehicle.lua' }
server_scripts { 'bridge/server.lua', 'server/common.lua', 'server/duty.lua', 'server/parts.lua', 'server/diagnostic.lua', 'server/repair.lua', 'server/billing.lua' }

ui_page 'web/index.html'
files { 'web/index.html', 'web/**' }

escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
```

Globales : `Mechanic` (serveur, créée dans `server/common.lua`) et `Mech` (client, créée dans `client/main.lua`). En tête des fichiers qui les utilisent : `-- luacheck: globals Mechanic` (ou `Mech`). Ne pas toucher `.luacheckrc`.

---

## 4. config.lua (contenu complet, valeurs par défaut)

```lua
Config = {}

------------------------------------------------------------------------
-- Réglages communs POP (ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'          -- fr, en, es, de, ar (missing key -> en)
Config.Debug = false
Config.Framework = 'auto'     -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'     -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'     -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_mechanic
------------------------------------------------------------------------
Config.Job = { mechanic = 0 }   -- job(s) and min grade (Bridge.HasJob format). Standalone: ACE 'pop.mechanic'
Config.Duty = true              -- must clock in at a garage before working
Config.RequireParts = true      -- repairs consume a part (false = no item needed)
Config.SoundVolume = 0.2        -- tool sounds, 0.0 (off) to 1.0, heard by the local player only

-- Max distances in metres, checked by the server.
Config.Distance = {
    vehicle = 4.0,  -- mechanic <-> vehicle (diagnostic, repair)
    invoice = 5.0,  -- mechanic <-> customer (send / pay invoice)
    point   = 3.0,  -- mechanic <-> duty / parts point
}

-- Health (0-1000). Below 'repair': needs repair. Below 'critical': out of order.
Config.Thresholds = { repair = 950, critical = 400 }

-- Outside a garage, engine and body can only be repaired up to this value.
Config.FieldRepairMax = 650

-- Diagnostic: duration (ms), fee added to the quote, cooldown (s).
Config.Diagnostic = { duration = 5000, fee = 50, cooldown = 5 }

-- item = part consumed, label = item name shown to players,
-- partPrice = price at the parts counter, price = billed to the customer, duration = ms.
Config.Repairs = {
    engine  = { item = 'mechanic_repairkit', label = 'Kit de réparation',    partPrice = 120, price = 300, duration = 10000 },
    body    = { item = 'mechanic_bodyparts', label = 'Pièces de carrosserie', partPrice = 100, price = 250, duration = 12000 },
    tyre    = { item = 'mechanic_tyre',      label = 'Pneu',                  partPrice = 40,  price = 80,  duration = 6000 },
    tank    = { item = 'mechanic_tank',      label = 'Réservoir',             partPrice = 60,  price = 150, duration = 8000 },
    battery = { item = 'mechanic_battery',   label = 'Batterie',              partPrice = 90,  price = 200, duration = 8000 },
}

-- Accounts tried in this order to pay parts.
Config.PayOrder = { 'cash', 'bank' }

Config.Billing = {
    accounts       = { 'cash', 'bank' },  -- payment choices offered to the customer
    mechanicShare  = 0.25,                -- share paid to the mechanic (bank), the rest goes to the society
    societyAccount = 'society_mechanic',  -- ESX esx_addonaccount; QBCore/Qbox use the job name
    timeout        = 60,                  -- seconds for the customer to answer
    quoteTTL       = 900,                 -- seconds a quote stays billable
    cooldown       = 10,                  -- seconds between two invoices from the same mechanic
}

-- Electric models: the tank becomes a battery (Config.Repairs.battery).
Config.ElectricModels = {
    'voltic', 'voltic2', 'raiden', 'neon', 'cyclone', 'tezeract', 'imorgon',
    'dilettante', 'dilettante2', 'surge', 'khamelion', 'iwagen', 'omnisegt', 'virtue',
}

-- center + radius = workshop (full repair). duty / parts = interaction points.
-- Vanilla coordinates, check in game (/coords) and adjust.
Config.Garages = {
    {
        label = 'LS Customs Burton', center = vector3(-337.0, -136.5, 39.0), radius = 18.0,
        duty = vector3(-347.4, -133.5, 39.0), parts = vector3(-323.9, -139.6, 39.0),
        blip = { sprite = 446, color = 3, scale = 0.7 },
    },
    {
        label = 'Hayes Autos', center = vector3(486.0, -1314.0, 29.2), radius = 18.0,
        duty = vector3(471.6, -1310.7, 29.2), parts = vector3(483.4, -1326.5, 29.2),
        blip = { sprite = 446, color = 3, scale = 0.7 },
    },
}
```

Règles : `blip = nil` = pas de blip (nom = `label`). Zones `duty`/`parts` : `Bridge.Target.AddBoxZone(id, coords, vec3(1.5, 1.5, 2.0), 0.0, options)`, ids `pop_mechanic_duty_<i>` et `pop_mechanic_parts_<i>`. `price ≤ 0` : réparation gratuite, ligne absente du devis. `partPrice ≤ 0` : pièce gratuite. Animations, objets et durées des gestes ne sont **pas** dans la config (constantes `GESTURES`, §14).

---

## 5. Objets (install/)

| Nom | Label (fr) | Poids | Sert à |
|---|---|---|---|
| `mechanic_repairkit` | Kit de réparation | 2 kg | moteur |
| `mechanic_bodyparts` | Pièces de carrosserie | 3 kg | carrosserie |
| `mechanic_tyre` | Pneu | 5 kg | 1 roue |
| `mechanic_tank` | Réservoir | 3 kg | réservoir (thermique) |
| `mechanic_battery` | Batterie | 4 kg | batterie (électrique) |

Tous empilables, aucun « utilisable » (pas de `RegisterUsableItem`). Préfixe `mechanic_` pour éviter les conflits avec `pneu`, `tyre`, `batterie`, `pieces_moteur` de pop_inventory.

- `install/items_ox.lua` : `['mechanic_repairkit'] = { label = 'Repair kit', weight = 2000, stack = true, close = true },` et idem `Body parts` 3000, `Tyre` 5000, `Fuel tank` 3000, `Battery` 4000.
- `install/items_qb.lua` : `mechanic_repairkit = { name = 'mechanic_repairkit', label = 'Repair kit', weight = 2000, type = 'item', image = 'mechanic_repairkit.png', unique = false, useable = false, shouldClose = true, description = '' },` et idem pour les 4 autres.
- `install/items_esx.sql` : `INSERT IGNORE INTO items (name, label, weight, rare, can_remove)` des 5 objets (poids 2, 3, 5, 3, 4).
- `install/items_pop.lua` : `mechanic_repairkit = { label = 'Kit de réparation', weight = 2.0, maxStack = 10, icon = 'img/mechanic_repairkit.webp', tags = { 'misc', 'mechanic' } },` ; pneu, réservoir, batterie en `maxStack = 4`. À transmettre au Chef 2 (propriétaire de pop_inventory).
- `install/jobs_esx.sql` : job `mechanic` (`Mechanic`), grades 0 `recrue`/Recrue/20, 1 `novice`/Mécano/40, 2 `experimente`/Chef d'atelier/60, 3 `boss`/Patron/80 (`skin_* = '{}'`), et `addon_account` `society_mechanic` partagé. QBCore et Qbox ont déjà le job.

---

## 6. SQL

**Aucune table**, pas d'oxmysql. Devis, factures et services sont en mémoire ; un redémarrage les annule (voulu).

---

## 7. Données serveur (en mémoire, `server/common.lua`)

```lua
Mechanic.duty      = {}  -- [src] = garageIndex | true
Mechanic.quotes    = {}  -- [quoteId] = { id, mechanic, netId, plate, lines = { [lineId] = { id, type, wheel?, amount } }, expires, billed }
Mechanic.invoices  = {}  -- [invoiceId] = { id, quoteId, mechanic, target, plate, lines = {...}, total, expires }
Mechanic.repairs   = {}  -- [src] = { netId, type, wheel, started (GetGameTimer), duration }
Mechanic.cooldowns = {}  -- [src] = { [action] = os.time() }
```

- `quoteId`/`invoiceId` : entiers incrémentés côté serveur. Jamais d'id client pour créer un objet.
- Un devis actif par mécano (un nouveau diagnostic remplace l'ancien). Une facture en attente par client et par mécano.
- `type` de ligne : `'diagnostic' | 'engine' | 'body' | 'tank' | 'battery' | 'tyre'` ; `wheel` (0-5) seulement pour `tyre`.

| Fonction | Rôle |
|---|---|
| `Mechanic.IsMechanic(src)` | `Bridge.HasJob(src, Config.Job) or IsPlayerAceAllowed(src, 'pop.mechanic')` |
| `Mechanic.CanWork(src)` | `IsMechanic` et (`not Config.Duty` ou en service) et `not Bridge.IsDead(src)` |
| `Mechanic.Cooldown(src, action, seconds)` | true si autorisé (et note l'heure), sinon false + temps restant |
| `Mechanic.GetVehicle(src, netId)` | entité si `netId` entier, entité existante, type 2, à `Distance.vehicle` au plus (positions serveur), sinon nil |
| `Mechanic.ReadVehicle(veh)` | `{ engine, body, tank, tyres = { idx... }, electric, plate }` : `GetVehicleEngineHealth`, `GetVehicleBodyHealth`, `GetVehiclePetrolTankHealth`, `IsVehicleTyreBurst(veh, i, false)` i = 0..5, plaque (trim), modèle dans `ElectricModels` (hash). Valeurs bornées 0..1000. |
| `Mechanic.GarageAt(src)` | index du garage dont `center/radius` contient le joueur, sinon nil |
| `Mechanic.DepositSociety(amount)` | dépôt société (§11), true si fait |
| `Mechanic.Status(value)` | `'ok'` si ≥ repair, `'critical'` si < critical, sinon `'worn'` |

---

## 8. Callbacks (`shared/callback.lua`)

`Callback.Register` côté serveur, `Callback.Await` côté client. Échec : toujours `false, '<clé de locale>'` (le client affiche `L(clé)` en `'error'`, la NUI `Pop.t(clé)`). `nil` = timeout : `L('error')`.

| Nom | Paramètres | Retour | Validations serveur (dans l'ordre) |
|---|---|---|---|
| `pop_mechanic:getState` | - | `{ isMechanic, onDuty }` | lecture |
| `pop_mechanic:toggleDuty` | `garage` (int) | `true, onDuty` \| `false, key` | garage existe ; `IsMechanic` sinon `wrong_job` ; `Bridge.IsNear(src, g.duty, Distance.point)` sinon `too_far` ; cooldown 2 s sinon `cooldown`. Bascule `duty[src]`, émet `pop_mechanic:client:setDuty`. |
| `pop_mechanic:buyPart` | `garage` (int), `repair` (clé de `Config.Repairs`) | `true` \| `false, key` | garage et réparation existent ; `CanWork` sinon `not_on_duty`/`wrong_job` ; `IsNear(g.parts)` sinon `too_far` ; cooldown 1 s ; `CanCarry(item, 1)` sinon `inventory_full` ; paiement (§10) sinon `not_enough_money` ; `AddItem` (échec : remboursement sur le même compte, `inventory_full`). |
| `pop_mechanic:diagnose` | `netId` (int) | `true, diag` \| `false, key` | `CanWork` ; cooldown `Diagnostic.cooldown` ; `GetVehicle` sinon `no_vehicle` ; pas dans un véhicule sinon `in_vehicle`. Construit le devis (§9). Kilométrage : `GetMileage` si lancé, 1 s max (promise + SetTimeout), sinon `nil`. |
| `pop_mechanic:getNearbyPlayers` | - | `{ { id, name, hasKey }, ... }` | `CanWork` sinon `{}` ; joueurs de `Bridge.GetPlayers()` à `Distance.invoice` au plus, sauf soi ; 8 max triés par distance ; `name = Bridge.GetName(id)` ; `hasKey` via `PlayerHasKey(id, quote.plate)` si lancé et devis actif, sinon false. |
| `pop_mechanic:sendInvoice` | `quoteId` (int), `lineIds` (int[]), `target` (int) | `true` \| `false, key` | `CanWork` ; cooldown `Billing.cooldown` ; devis existant, `quote.mechanic == src`, non expiré sinon `quote_expired`, `not billed` sinon `quote_billed` ; `lineIds` : 1 à 20 entiers présents dans `quote.lines`, sans doublon, sinon `invoice_empty` ; `target ~= src` sinon `invoice_self` ; `target` chargé (`Bridge.GetPlayer`) ; distance `≤ Distance.invoice` sinon `customer_far` ; aucune facture en attente pour `target` ni `src` sinon `invoice_pending`. **Total = somme des `amount` serveur** ; ≤ 0 : `invoice_empty`. Crée la facture, émet `pop_mechanic:client:invoice`, `SetTimeout(Billing.timeout)` pour l'expiration. |
| `pop_mechanic:answerInvoice` | `invoiceId` (int), `choice` (`'cash'`\|`'bank'`\|`'refuse'`) | `true` \| `false, key` | facture existante et `target == src` sinon `invoice_cancelled` ; non expirée sinon `invoice_expired`. `refuse` : clôture `'refused'`. Sinon : `choice` dans `Billing.accounts` ; mécano en ligne et `IsMechanic` sinon `invoice_cancelled` ; distance `≤ Distance.invoice * 2` sinon `customer_far` ; `Bridge.RemoveMoney(src, choice, total, 'pop_mechanic invoice')` sinon `not_enough_money` (facture ouverte). Partage (§11), `quote.billed = true`, clôture `'paid'`. |
| `pop_mechanic:startRepair` | `netId` (int), `type` (string), `wheel` (int\|nil) | `true, durationMs` \| `false, key` | `CanWork` ; `type` dans `engine`/`body`/`tyre`/`tank`/`battery` ; `tyre` exige `wheel` entier 0-5 ; `GetVehicle` sinon `no_vehicle` ; pas dans un véhicule sinon `in_vehicle` ; aucune réparation en cours sinon `busy` ; `battery` seulement si électrique, `tank` seulement sinon, sinon `error` ; système abîmé (§9) sinon `already_repaired` ; hors atelier, moteur/carrosserie déjà `≥ FieldRepairMax` : `workshop_needed` ; `RequireParts` et `not HasItem(item)` : `missing_item`. Enregistre `repairs[src]`. |
| `pop_mechanic:finishRepair` | `netId`, `type`, `wheel` | `true, value` \| `false, key` | `repairs[src]` correspond (netId, type, wheel) sinon `error` ; écoulé `≥ duration - 500` et `≤ duration + 30000` sinon `error` ; `CanWork` ; `GetVehicle` sinon `vehicle_gone` ; toujours abîmé sinon `already_repaired` ; `RemoveItem(item, 1)` si `RequireParts` sinon `missing_item`. Calcule `value` (§9), émet `applyRepair`. Vide `repairs[src]` dans tous les cas. |
| `pop_mechanic:cancelRepair` | - | `true` | vide `repairs[src]` |

Le rate limit `Config.CallbackRateLimit` (bridge) s'ajoute aux cooldowns.

---

## 9. Diagnostic, devis, valeurs (règles serveur)

**Abîmé :** moteur, carrosserie, réservoir, batterie : `valeur < Thresholds.repair` ; pneu `i` : `IsVehicleTyreBurst(veh, i, false)`.

**Lignes du devis** (ordre, `id` de 1 à n, montants entiers `math.floor`) : 1. `diagnostic` (`Diagnostic.fee` si > 0) ; 2. `engine`, `body`, puis `tank` ou `battery`, si abîmé et `price > 0` ; 3. `tyre` : une ligne par roue crevée, avec `wheel`.

**Valeur après réparation :** `engine`/`body` : `1000` à l'atelier (`GarageAt`), sinon `math.max(actuelle, FieldRepairMax)` ; `tank`/`battery` : `1000` ; `tyre` : réparé.

**`diag` renvoyé au client** (pas de pourcentage : la tablette affiche des états, pas des chiffres) :
```json
{
  "quoteId": 12, "plate": "AB123CD", "electric": false, "inWorkshop": true, "mileage": 15234.5,
  "systems": {
    "engine": { "status": "worn" },
    "body":   { "status": "critical" },
    "tank":   { "status": "ok" },
    "tyres":  { "burst": [0, 4] }
  },
  "lines": [
    { "id": 1, "type": "diagnostic", "amount": 50 },
    { "id": 2, "type": "engine", "amount": 300 },
    { "id": 3, "type": "body", "amount": 250 },
    { "id": 4, "type": "tyre", "wheel": 0, "amount": 80 }
  ]
}
```
Véhicule électrique : `systems.battery` remplace `systems.tank`. `mileage` = `null` sans pop_kilometrage.

---

## 10. Paiement des pièces

Pour chaque compte de `Config.PayOrder` : si `Bridge.GetMoney(src, compte) >= partPrice` et que `Bridge.RemoveMoney` réussit, c'est payé ; sinon compte suivant ; aucun : `not_enough_money`. Avec pop_inventory, `cash` = objet `cash` (bridge). Jamais d'argent lu côté client.

---

## 11. Partage de la facture et société

Dans `answerInvoice`, après le retrait :
- `share = math.floor(total * mechanicShare)` : `Bridge.AddMoney(mechanic, 'bank', share, 'pop_mechanic share')` si > 0.
- `rest = total - share` : `Mechanic.DepositSociety(rest)`. **Échec : `rest` va aussi au mécano.** L'argent ne disparaît jamais.

`Mechanic.DepositSociety` (`server/common.lua`), commentaire en tête `-- Hors bridge : comptes société non couverts par Bridge (à remonter au Chef 1)`. Chaque essai sous `pcall` et `GetResourceState(...) == 'started'`, dans l'ordre :
1. ESX + `esx_addonaccount` : `TriggerEvent('esx_addonaccount:getSharedAccount', Config.Billing.societyAccount, function(acc) if acc then acc.addMoney(amount) ok = true end end)`.
2. `Renewed-Banking` : `exports['Renewed-Banking']:addAccountMoney(job, amount)`.
3. `qb-banking` : `exports['qb-banking']:AddMoney(job, amount, 'pop_mechanic')`.
4. `qb-management` : `exports['qb-management']:AddMoney(job, amount)`.

`job` = première clé de `Config.Job`. Retourne `false` si rien n'a marché. Après paiement : `TriggerEvent('pop_mechanic:invoicePaid', mechanicSrc, customerSrc, total, plate)` (event serveur local, pour des logs).

---

## 12. Events réseau

Tous **serveur → client**. Le client n'envoie que des callbacks : aucun `RegisterNetEvent` serveur hors bridge/callbacks.

| Event | Destinataire | Paramètres | Rôle |
|---|---|---|---|
| `pop_mechanic:client:setDuty` | le joueur | `onDuty` (bool) | `Mech.onDuty`, lance/arrête la boucle véhicule, notifie `duty_on`/`duty_off` |
| `pop_mechanic:client:invoice` | le client | `invoice` | affiche le ticket |
| `pop_mechanic:client:invoiceClosed` | client **et** mécano | `invoiceId`, `reason` (`'paid'`\|`'refused'`\|`'expired'`\|`'cancelled'`), `total` | tampon puis disparition du ticket chez le client ; notifications (§19) |
| `pop_mechanic:client:applyRepair` | propriétaire réseau de l'entité **et** mécano s'il est différent | `netId`, `type`, `wheel` (int\|nil), `value` (0-1000) | applique les natives (§14) |

Payload `invoice` (`garage` = `label` du garage où se trouve le mécano, sinon `null`) :
```json
{ "id": 7, "mechanic": "John Doe", "garage": "LS Customs Burton", "plate": "AB123CD",
  "lines": [ { "id": 2, "type": "engine", "amount": 300 }, { "id": 4, "type": "tyre", "wheel": 0, "amount": 80 } ],
  "total": 380, "timeout": 60, "accounts": ["cash", "bank"] }
```

---

## 13. Exports

| Côté | Export | Retour |
|---|---|---|
| serveur | `exports.pop_mechanic:IsOnDuty(src)` | bool (`CanWork` sans le test de mort) |
| serveur | `exports.pop_mechanic:GetOnDutyCount()` | nombre de mécanos en service |
| client | `exports.pop_mechanic:IsOnDuty()` | bool (`Mech.onDuty`) |

---

## 14. Client : comportement attendu

### État et garages (`client/main.lua`)
- `Mech = { isMechanic = false, onDuty = false, vehicle = nil, quote = nil, invoice = nil, busy = false, tablet = false }`.
- `Bridge.OnPlayerLoaded` et `Bridge.OnJobUpdate` → `Callback.Await('pop_mechanic:getState')`. Sans `Config.Duty`, `Mech.onDuty = Mech.isMechanic`.
- Blips au démarrage. Zones créées une fois pour tous (`canInteract` masque ; coût nul, boucle du bridge).
- **Service** (`pop_mechanic_duty_<i>`) : options `target_duty_on` / `target_duty_off`, `icon = 'fas fa-clipboard-check'`, `canInteract` selon `Mech.isMechanic` et l'état. `onSelect` : geste `duty` (`progress_duty`), puis `toggleDuty(i)`.
- **Comptoir** (`pop_mechanic_parts_<i>`) : une option par pièce, ordre `engine`, `body`, `tyre`, `tank`, `battery`. Label `L('target_buy_part', r.label, L('price', r.partPrice))`, `icon = 'fas fa-box'`, `canInteract = Mech.onDuty and not Mech.busy`. `onSelect` : geste `counter` (`progress_buy`), puis `buyPart(i, key)`, notifie `part_bought`.
- Pas de sous-menu : le comptoir a 5 options et le véhicule n'affiche que les options utiles à l'endroit où l'on se tient.

### Gestes (`client/gestures.lua`)
`Mech.Gesture.Play(name, veh, wheel)` charge l'animation et les modèles **au moment de l'action** (`RequestAnimDict`/`RequestModel`, 2 s max, sinon geste sans objet), lance `TaskPlayAnim`, attache l'objet en main (`CreateObject` réseau, `AttachEntityToEntity` sur l'os), pose l'objet au sol s'il y en a un (`PlaceObjectOnGroundProperly`, `FreezeEntityPosition`), ouvre la porte demandée. `Mech.Gesture.Stop(pickup)` : arrête l'anim, supprime l'objet en main ; si `pickup` et objet au sol : anim `pickup_object` / `pickup_low` (800 ms) puis suppression ; referme la porte **seulement** si elle était fermée avant ; `RemoveAnimDict` et `SetModelAsNoLongerNeeded`. Un seul geste à la fois ; tout est nettoyé à `onResourceStop`.

Portes : `SetVehicleDoorOpen(veh, door, false, false)` si `GetIsDoorValid` ; contrôle réseau demandé 500 ms max, sinon ouverture locale (visuel).

`GESTURES` (constantes, offsets à ajuster en jeu) :

| Nom | Anim (dict / clip, flag) | Objet en main (os) | Au sol | Porte | Son |
|---|---|---|---|---|---|
| `duty` | `missfam4` / `base`, 49 | `p_amb_clipboard_01` (36029) | - | - | - |
| `counter` | `mp_common` / `givetake1_a`, 48 | `prop_cs_cardbox_01` (28422) | - | - | - |
| `tablet` | `amb@code_human_in_bus_passenger_idles@female@tablet@base` / `base`, 49 | `prop_cs_tablet` (60309) | - | 0 (conducteur) pendant le diagnostic | `beep` à la fin |
| `engine` | `mini@repair` / `fixing_a_player`, 1 | `prop_cs_wrench` (57005) | `prop_tool_box_04` | 4 (capot) | `ratchet` en boucle |
| `battery` | `mini@repair` / `fixing_a_player`, 1 | `prop_cs_wrench` (57005) | `prop_car_battery_01` | 4 (capot) | `ratchet` en boucle |
| `body` | `amb@world_human_welding@male@base` / `base`, 1 | `prop_weld_torch` (28422) | `prop_tool_box_04` | - | `weld` en boucle |
| `tyre` | `anim@amb@clubhouse@tutorial@bkr_tut_ig3@` / `machinic_loop_mechandplayer`, 1 | `prop_cs_wrench` (57005) | `prop_wheel_tyre` (contre la roue) | - | `ratchet` en boucle |
| `tank` | `mini@repair` / `fixing_a_ped`, 1 | `prop_cs_wrench` (57005) | `prop_tool_box_04` | - | `ratchet` en boucle |

Durées : `duty` 2000 ms, `counter` 1500 ms, `tablet` = `Config.Diagnostic.duration`, réparations = `durationMs` du serveur. Objet au sol à 0,5 m à droite du joueur, sauf le pneu (0,6 m vers l'extérieur de la roue).

Sons : `Mech.Sound(name, loop)` / `Mech.Sound(nil)` (stop) envoient `sound:play` / `sound:stop` à la NUI avec `Config.SoundVolume`. Rien si le volume vaut 0.

### Véhicule proche (`client/vehicle.lua`)
- Boucle **seulement** si `Mech.onDuty`, `Wait(500)`, à pied : véhicule le plus proche à 5 m au plus (`GetGamePool('CVehicle')`). Changement : `Bridge.Target.Remove(ancien)` puis `AddLocalEntity(veh, OPTIONS)`. Véhicule parti ou fin de service : retirer.
- À l'ajout, mettre en cache les index d'os (`GetEntityBoneIndexByName`) des points de réparation :
  - `engine`, `battery` : `engine`, sinon `bonnet`, sinon l'avant (offset `0, maxY, 0` du modèle) ;
  - `tyre` : `wheel_lf`, `wheel_rf`, `wheel_lm`, `wheel_rm`, `wheel_lr`, `wheel_rr` pour 0 à 5 (moto : 0 = `wheel_lf`, 4 = `wheel_lr`) ;
  - `tank` : `petroltank`, sinon l'arrière (`0, minY, 0`) ; `body` : aucun point (partout autour).
- `OPTIONS` (statiques, `distance = 2.5`, toutes avec `not Bridge.IsBusy() and not Mech.busy`) :

| Option | Label | Icône | Visible si |
|---|---|---|---|
| diagnostic | `target_diagnose` | `fas fa-tablet-screen-button` | toujours |
| tablette | `target_tablet` | `fas fa-file-invoice` | `Mech.quote` existe pour ce véhicule (`quote.netId`) |
| `engine`, `body`, `tank`, `battery` | `L('target_repair', L('sys_<type>'))` | `fas fa-wrench` | le devis de ce véhicule a la ligne, pas encore faite (`Mech.quote.done`), et le joueur est à 1,6 m au plus du point (sauf `body`) |
| `tyre` 0 à 5 (6 options) | `L('target_tyre', L(roue))` (roue : §15) | `fas fa-circle-dot` | idem, à 1,3 m au plus de la roue |

### Diagnostic et réparation (`client/repair.lua`)
**Diagnostic** (`target_diagnose`) :
1. `Mech.busy = true`. Geste `tablet` (porte conducteur ouverte), `Bridge.Progress(L('progress_diagnose'), Config.Diagnostic.duration, { canCancel = true, disableMovement = true, disableCombat = true })`.
2. Annulé : `Gesture.Stop(false)`, fin. Sinon `Callback.Await('pop_mechanic:diagnose', netId)` ; échec : notifier, `Gesture.Stop(false)`.
3. Succès : son `beep`, porte refermée, la tablette **reste en main** (anim en boucle). Ajouter `model` (`GetLabelText(GetDisplayNameFromVehicleModel(...))`), `fuel` (`Entity(veh).state.fuel` ou `GetVehicleFuelLevel`, arrondi), `wheels` (`GetVehicleNumberOfWheels`), `netId`, `done = {}`. `Mech.quote = diag`, ouverture de la tablette. `Mech.busy = false`.

**Tablette** (`target_tablet`) : geste `tablet` sans progression, puis ouverture avec `Mech.quote`.

**Réparation** (option de réparation) :
1. `Mech.busy = true`. `Callback.Await('pop_mechanic:startRepair', netId, type, wheel)` ; échec : notifier (`missing_item` formaté avec `Config.Repairs[type].label`), fin.
2. Geste `type` (porte, outils au sol, objet en main, son en boucle).
3. Garde `Wait(250)` pendant la progression : `Bridge.CancelProgress()` si le véhicule n'existe plus ou a bougé de plus de 2 m (`vehicle_gone`).
4. `Bridge.Progress(L('progress_' .. type), durationMs, { canCancel = true, disableMovement = true, disableCombat = true })`.
5. Abouti : `pop_mechanic:finishRepair` ; sinon `pop_mechanic:cancelRepair`.
6. `Mech.Sound(nil)`, `Gesture.Stop(true)` (outils ramassés), `Mech.busy = false`.
7. Succès : `Mech.quote.done['<type>']` ou `done['tyre_<wheel>'] = true` ; notifier `repair_done` (`L('sys_' .. type)` ou `L('line_tyre', roue)`), ou `repair_partial` si `value < 1000` sur `engine`/`body`.

**`pop_mechanic:client:applyRepair`** : `NetToVeh(netId)`, rien si absent. Sans contrôle réseau, chez le mécano seulement : `NetworkRequestControlOfEntity` 1 s max, sinon rien (le propriétaire applique). Puis :
- `engine` : `SetVehicleEngineHealth(veh, value + 0.0)` ; `SetVehicleUndriveable(veh, false)`.
- `body` : `SetVehicleBodyHealth(veh, value + 0.0)` ; si `value >= 1000` : `SetVehicleDeformationFixed(veh)`. **Jamais** `SetVehicleFixed`.
- `tank`, `battery` : `SetVehiclePetrolTankHealth(veh, value + 0.0)` ; `tyre` : `SetVehicleTyreFixed(veh, wheel)`.

### Tablette et ticket (`client/nui.lua`)
- **Ouvrir la tablette** : `Mech.tablet = true`, `SetNuiFocus(true, true)`, message `tablet:open`.
- **Fermer** (`Bridge.OnUiClose` ou après `sendInvoice` réussi) : `tablet:close`, `Gesture.Stop(false)`, `Mech.tablet = false`. `Mech.quote` est gardé pour réparer et facturer plus tard.
- **`pop_mechanic:client:invoice`** : fermer la tablette si ouverte. `Mech.invoice = invoice`, `SetNuiFocus(true, true)`, `ticket:open`, son `print`, notification `invoice_received`. Sécurité : `SetTimeout((timeout + 5) * 1000)` rend le focus si la même facture est encore là.
- **`invoiceClosed`** chez le client : `ticket:close` avec `reason` (tampon puis fondu), `SetNuiFocus(false, false)`, `Mech.invoice = nil`. Notifications (§19) chez les deux.
- `Bridge.OnUiClose` avec un ticket ouvert : `answerInvoice(id, 'refuse')`.

---

## 15. NUI

### Style (identique à pop_notify)
- Carte : fond `rgba(10, 10, 12, .4)`, `backdrop-filter: blur(12px)`, bordure `1px solid rgba(255, 255, 255, .1)`, `border-radius: 4px`, texte blanc, accent `#5d90ec` (`--pop-accent`). Icônes dans un rond blanc.
- Police : `'TT Firs Neue', 'Segoe UI', Tahoma, sans-serif` (non embarquée). Fondu 150 ms (`pop-fade`). **Pas de dégradé, pas de rose**, pas de fenêtre centrale.
- RTL (`[dir="rtl"]`) : tout est miroir (côté gauche). Tout texte via `data-i18n="clé"` ou `t()` (qui appelle `Pop.t`) ; montants `Pop.t('price', n)`.
- `index.html` charge `kit/pop.css`, `style.css`, `kit/pop.js`, `script.js`.

### Tablette de diagnostic (mécano, `#tablet`)
Carte de 380 px, à droite, centrée verticalement (la tablette tenue en main) : un écran, pas une fenêtre.
1. **En-tête** : `ui_diag_title`, modèle, `ui_plate` + plaque, badge `ui_workshop` ou `ui_field`. Ligne discrète : `ui_mileage` (`Pop.t('ui_mileage_value', km arrondi)`) si `mileage` non nul, `ui_fuel` si `fuel` fourni.
2. **Silhouette** : SVG inline vue de dessus (contour de voiture simple, traits blancs 10 %), zones cliquables `data-zone` :
   - `engine` (avant), `body` (caisse), `tank` (arrière) ou `battery` (plancher central) selon `electric` ;
   - roues `wheel-0` à `wheel-5` selon `wheels` : 4 → 0, 1, 4, 5 ; 6 → toutes ; 2 → 0 et 4 centrées (classe `is-bike`).
   - Couleur : `ok` accent, `worn` blanc à 60 %, `critical` `--pop-danger` ; pneu crevé = `critical`, sinon `ok`. Zone faite (`done`) : accent + coche.
   - Toucher une zone affiche dessous : `sys_<zone>` (ou `line_tyre` + roue) et `status_<s>` (ou `ui_done`). Par défaut : `ui_touch_zone`.
   - Légende : trois pastilles `status_ok`, `status_worn`, `status_critical`. **Aucun pourcentage.**
3. **Devis** `ui_quote` : une case cochée par ligne (libellé + montant, badge `ui_done` si faite), `ui_total` recalculé en JS (affichage seul), `ui_nothing_to_repair` si seule la ligne diagnostic ou aucune.
4. **Client** `ui_select_customer` : liste de `getPlayers`, badge `ui_key_holder` et présélection si `hasKey`, `ui_no_customer` si vide.
5. Bouton `ui_send_invoice` (désactivé sans ligne cochée ou sans client) et bouton `close`.

**Libellés de lignes** : `line_diagnostic`, `sys_engine`, `sys_body`, `sys_tank`, `sys_battery` ; pneu `Pop.t('line_tyre', Pop.t(roue))` avec `roue = 'wheel_front'`/`'wheel_rear'` si `wheels == 2` (index 0 / 4), sinon `'wheel_' + index`. Même règle côté Lua (`target_tyre`).

### Ticket (client, `#ticket`)
Un vrai ticket de caisse, en bas à droite (miroir en RTL), 280 px : papier blanc cassé `#f4f2ee`, texte `#111`, bord bas dentelé par `clip-path: polygon(...)` (pas de dégradé), légère ombre. Arrive en fondu 150 ms + glissement de 12 px vers le haut.
- Contenu : `ui_invoice_title`, `garage` si fourni, `Pop.t('ui_ticket_no', id)`, `ui_from` + mécano, `ui_plate` + plaque, lignes pointillées (libellé ... montant), `ui_total` en gras, `Pop.t('ui_expires', s)` (compte à rebours 1 s, affichage seul).
- Sous le papier, boutons cartes style pop_notify : `ui_pay_cash` (si `'cash'` dans `accounts`), `ui_pay_bank` (si `'bank'`), `ui_refuse`. `not_enough_money` : message sous les boutons, le ticket reste.
- `ticket:close` : tampon incliné en accent (`stamp_<reason>`) 1200 ms, puis fondu et vidage. Sans message 3 s après la fin du compte à rebours, le JS masque le ticket seul.

### Sons (Web Audio)
`ratchet`, `weld` (boucles), `beep`, `print` : générés par la Web Audio API, aucun fichier son. Contexte audio créé à la première lecture, `volume` reçu du Lua. Un seul son en boucle à la fois.

### Messages Lua → JS (`SendNUIMessage`)

| `action` | Données | Effet |
|---|---|---|
| `tablet:open` | `{ action, data = Mech.quote }` (diag §9 + `model`, `fuel`, `wheels`, `netId`, `done`) | affiche `#tablet`, puis le JS appelle `getPlayers` |
| `tablet:close` | `{ action }` | masque `#tablet` |
| `ticket:open` | `{ action, data = invoice }` (§12) | affiche `#ticket`, compte à rebours |
| `ticket:close` | `{ action, id, reason }` | tampon puis disparition si l'id correspond |
| `sound:play` | `{ action, name, volume, loop }` | joue le son `<name>` (Web Audio) |
| `sound:stop` | `{ action }` | arrête le son en boucle |

Messages du kit (`pop:prompt`, `pop:progress`, `pop:notify`, `pop:locale`) : gérés par `kit/pop.js`.

### Callbacks JS → Lua (`Pop.post` → `RegisterNUICallback`)

| Nom | Corps | Réponse | Lua |
|---|---|---|---|
| `pop:ready`, `close` | - | (bridge) | fournis par le bridge ; `close` → `Bridge.OnUiClose` |
| `getPlayers` | `{}` | `{ players = [ { id, name, hasKey } ] }` | `Callback.Await('pop_mechanic:getNearbyPlayers')` |
| `sendInvoice` | `{ quoteId, lines: [int], target: int }` | `{ ok: true }` \| `{ ok: false, error: 'clé' }` | `Callback.Await('pop_mechanic:sendInvoice', ...)` ; ok : son `print`, fermer la tablette, notifier `invoice_sent` (nom du client) |
| `answerInvoice` | `{ id, choice: 'cash'\|'bank'\|'refuse' }` | `{ ok: true }` \| `{ ok: false, error: 'clé' }` | `Callback.Await('pop_mechanic:answerInvoice', ...)` ; la fermeture vient de `invoiceClosed` |

La NUI n'envoie **jamais** de montant. Le Lua client ne relaie que des ids et des choix.

---

## 16. Cas limites

| Situation | Comportement |
|---|---|
| Client déconnecté / déchargé | Sa facture est clôturée `'cancelled'`, le mécano est notifié. |
| Mécano déconnecté / déchargé | Service, devis, réparation et factures supprimés ; le client reçoit `invoiceClosed` `'cancelled'`. |
| Changement de job | `IsMechanic` à chaque callback ; `duty[src]` sans le job : retrait du service et `setDuty(false)`. |
| Véhicule supprimé ou bougé pendant la réparation | Garde client : annulation (`vehicle_gone`), outils ramassés. Serveur : `finishRepair` refuse, **aucune pièce consommée**. |
| Véhicule supprimé après le devis | Facture toujours possible (devis figé). |
| Réparation annulée (X, mort) | `cancelRepair`, outils ramassés, aucune pièce consommée. |
| Deux mécanos sur le même véhicule | Le second reçoit `already_repaired` sans consommer de pièce. |
| Client sans assez d'argent | `not_enough_money`, le ticket reste jusqu'au timeout. |
| Facture non répondue | Expiration `Billing.timeout` : `invoiceClosed` `'expired'` aux deux (tampon `stamp_expired`). |
| Client déjà sollicité | `invoice_pending`. |
| Entité sans propriétaire réseau | `applyRepair` au mécano, qui prend le contrôle (1 s). |
| Modèle d'objet ou d'anim introuvable | Geste joué sans l'élément manquant ; l'action continue. |
| Prompt natif (sans target) | Mêmes options via le bridge : « [E] Texte », molette pour changer. |
| Redémarrage de la ressource | Tout à zéro, objets supprimés (`onResourceStop`) ; `getState` renvoie `onDuty = false`. |
| Standalone | Job par ACE `pop.mechanic`. Argent à 0 : mettre les prix à 0. Sans inventaire : `RequireParts = false`. Au démarrage, si standalone et `RequireParts` : console `[pop_mechanic] standalone: set Config.RequireParts = false or install an inventory`. |

---

## 17. Sécurité (à vérifier par l'auditeur)

1. **Aucun montant, prix, quantité, état de santé ou nom d'objet venant du client.** Le client n'envoie que : `garage`, une clé de `Config.Repairs`, `netId`, `type`, `wheel`, `quoteId`, `lineIds`, `target`, `invoiceId`, `choice`, typés et bornés (`math.type == 'integer'`, listes blanches).
2. Job et service vérifiés à **chaque** callback de travail (`CanWork`). Standalone : ACE `pop.mechanic` seulement.
3. Distances côté serveur (`Bridge.IsNear`, positions serveur) : points du garage, véhicule, client. Le point de réparation (capot, roue) est un confort client, **pas** une sécurité.
4. L'atelier est déterminé **par le serveur** (`GarageAt`).
5. Réparation en 2 temps avec durée minimale vérifiée ; pièce retirée **avant** `applyRepair`, rien envoyé si `RemoveItem` échoue.
6. État réel lu côté serveur : on ne facture et ne répare que ce qui est abîmé. Le `done` de la tablette n'est qu'un affichage.
7. Devis lié à son mécano, facturable une fois, expirant (`quoteTTL`). Facture payable seulement par sa cible.
8. `Bridge.RemoveMoney` vérifie le solde ; partage **après** retrait réussi ; dépôt société raté = tout au mécano.
9. Cooldowns : service 2 s, comptoir 1 s, diagnostic, facture, en plus du rate limit.
10. États par `src` nettoyés au drop et à l'unload.
11. `applyRepair` et `invoice` viennent seulement du serveur ; aucun event serveur maison.
12. Gestes et sons purement visuels : aucun effet serveur, aucun objet d'inventaire créé.

---

## 18. Performance (~0,00 ms au repos)

- Hors service et loin des garages : aucun thread du script (zones gérées par la boucle partagée du bridge).
- En service : une boucle à 500 ms, à pied seulement. Les `canInteract` des options véhicule utilisent les os en cache (un calcul de distance).
- Pendant une réparation : garde à 250 ms, arrêtée à la fin. `Wait(0)` seulement pendant `Bridge.Progress`.
- Animations, modèles et sons chargés **au moment de l'action**, libérés après (`RemoveAnimDict`, `SetModelAsNoLongerNeeded`).
- Serveur : aucune boucle ; expirations par `SetTimeout`, devis expirés purgés à l'accès et au drop.
- NUI : aucun `setInterval` hors ticket ouvert (1 s) ; aucun son préchargé.

---

## 19. Locales

`locales/fr.lua`, `en.lua`, `es.lua`, `de.lua`, `ar.lua` (`Locales.ar._rtl = true`), **mêmes clés** partout ; `lua5.4 tools/check-locales.lua "resources/[pop]/pop_mechanic"` doit afficher OK. Tutoiement, textes courts, mêmes `%s` dans le même ordre, jamais de `%` seul.

`locales/fr.lua` (référence) :

```lua
Locales['fr'] = {
    -- Kit commun (ne pas supprimer)
    cancel = 'Annuler', confirm = 'Confirmer', close = 'Fermer', interact = 'Interagir',
    progress_cancelled = 'Action annulée', no_permission = "Tu n'as pas la permission",
    wrong_job = "Tu n'as pas le métier requis", too_far = 'Tu es trop loin',
    not_enough_money = "Pas assez d'argent", missing_item = 'Il te faut : %s',
    inventory_full = 'Ton inventaire est plein', cooldown = 'Patiente encore %s s',
    busy = 'Tu es déjà occupé', error = 'Une erreur est survenue',

    -- Textes propres au script :
    price              = '%s $',
    duty_on            = 'Tu es en service',
    duty_off           = 'Tu as fini ton service',
    not_on_duty        = "Tu n'es pas en service",
    target_duty_on     = 'Prendre son service',
    target_duty_off    = 'Finir son service',
    target_buy_part    = 'Acheter : %s (%s)',
    target_diagnose    = 'Brancher la tablette de diagnostic',
    target_tablet      = 'Ouvrir la tablette',
    target_repair      = 'Réparer : %s',
    target_tyre        = 'Changer le pneu %s',
    part_bought        = 'Tu as acheté : %s',

    progress_duty      = 'Feuille de service...',
    progress_buy       = 'Tu récupères la pièce...',
    progress_diagnose  = 'Lecture des capteurs...',
    progress_engine    = 'Réparation du moteur...',
    progress_body      = 'Réparation de la carrosserie...',
    progress_tyre      = 'Changement du pneu...',
    progress_tank      = 'Réparation du réservoir...',
    progress_battery   = 'Changement de la batterie...',

    repair_done        = 'Réparation terminée : %s',
    repair_partial     = "Réparation provisoire : passe à l'atelier pour finir",
    workshop_needed    = "Pour aller plus loin, il faut l'atelier",
    already_repaired   = 'Cette pièce est déjà en bon état',
    vehicle_gone       = "Le véhicule n'est plus là",
    no_vehicle         = 'Aucun véhicule à proximité',
    in_vehicle         = 'Descends du véhicule',

    sys_engine = 'Moteur', sys_body = 'Carrosserie', sys_tank = 'Réservoir', sys_battery = 'Batterie',
    line_diagnostic = 'Diagnostic', line_tyre = 'Pneu %s',
    wheel_0 = 'avant gauche', wheel_1 = 'avant droit', wheel_2 = 'milieu gauche',
    wheel_3 = 'milieu droit', wheel_4 = 'arrière gauche', wheel_5 = 'arrière droit',
    wheel_front = 'avant', wheel_rear = 'arrière',
    status_ok = 'Bon état', status_worn = 'Usé', status_critical = 'Hors service',

    ui_diag_title      = 'Diagnostic',
    ui_plate           = 'Plaque',
    ui_mileage         = 'Kilométrage',
    ui_mileage_value   = '%s km',
    ui_fuel            = 'Essence',
    ui_workshop        = 'Atelier : réparation complète',
    ui_field           = 'Sur place : réparation provisoire',
    ui_touch_zone      = 'Touche une zone du véhicule',
    ui_done            = 'Fait',
    ui_quote           = 'Devis',
    ui_total           = 'Total',
    ui_nothing_to_repair = 'Rien à réparer',
    ui_select_customer = 'Client',
    ui_no_customer     = 'Aucun client à proximité',
    ui_key_holder      = 'Clés',
    ui_send_invoice    = 'Envoyer la facture',

    ui_invoice_title   = 'Facture',
    ui_ticket_no       = 'Ticket n° %s',
    ui_from            = 'Mécano',
    ui_pay_cash        = 'Payer en espèces',
    ui_pay_bank        = 'Payer par carte',
    ui_refuse          = 'Refuser',
    ui_expires         = 'Expire dans %s s',
    stamp_paid = 'Payé', stamp_refused = 'Refusé', stamp_expired = 'Expiré', stamp_cancelled = 'Annulé',

    invoice_sent       = 'Facture envoyée à %s',
    invoice_received   = 'Tu as reçu une facture',
    invoice_paid_customer = 'Tu as payé %s',
    invoice_paid_mechanic = 'Facture payée : %s',
    invoice_refused_customer = 'Facture refusée',
    invoice_refused_mechanic = 'Le client a refusé la facture',
    invoice_expired    = 'La facture a expiré',
    invoice_cancelled  = 'La facture a été annulée',
    invoice_self       = 'Tu ne peux pas te facturer toi-même',
    invoice_pending    = 'Une facture est déjà en attente',
    invoice_empty      = 'Choisis au moins une ligne',
    quote_expired      = 'Devis expiré, refais un diagnostic',
    quote_billed       = 'Ce devis a déjà été facturé',
    customer_far       = 'Le client est trop loin',
}
```

Notifications de `invoiceClosed` (`total` via `L('price', total)`) :

| `reason` | Client | Mécano |
|---|---|---|
| `paid` | `invoice_paid_customer` | `invoice_paid_mechanic` |
| `refused` | `invoice_refused_customer` | `invoice_refused_mechanic` |
| `expired` / `cancelled` | `invoice_expired` / `invoice_cancelled` | idem |

`missing_item` : `L('missing_item', Config.Repairs[type].label)`. `cooldown` : temps restant.

---

## 20. Hors périmètre

- Esthétique, peinture, tuning (pop_bennys) ; plein d'essence (pop_fuel) ; remorquage, fourrière (pop_impound) ; véhicules de service (pop_enterprisegarage).
- Clés, crochetage, vol ; kit de réparation civil, usure dans le temps, pièces de performance.
- Stock ou achats de pièces par la société, salaires, grades (framework / boss menu) ; dispatch (export `GetOnDutyCount` fourni) ; historique en base.
- Sons 3D synchronisés entre joueurs, caméra cinématique, système moteur à pistons / démontage de roue de pop_inventory.

---

## 21. Répartition et vérification

| Dev | Fichiers |
|---|---|
| Serveur | `server/*.lua`, `install/*` (sauf images), `config.lua`, `locales/*.lua` |
| Client | `client/*.lua` (dont `gestures.lua` : anims, objets, portes, appels de sons), `fxmanifest.lua` |
| NUI | `web/index.html` (tablette + silhouette SVG, ticket), `web/style.css`, `web/script.js`, `install/images/` |

Avant de pousser :
- `luacheck "resources/[pop]/pop_mechanic"` : 0 avertissement ; `luac5.4 -p` sur chaque `.lua` ; `node --check web/script.js` ; `tools/check-locales.lua` : OK.
- Captures de la tablette et du ticket en fr **et** en ar (RTL) montrées au client avant de publier.
- Test en jeu sur ESX 1.16.3 + pop_inventory, avec ox_target **et** en prompt natif : service, achat d'un pneu, diagnostic (tablette, silhouette), changement de roue (pneu au sol puis ramassé), moteur sur place (capot ouvert, plafond) puis à l'atelier, annulation avec X, facture payée par carte, refus, expiration, client qui se déconnecte. Profiler : ~0,00 ms hors service.
