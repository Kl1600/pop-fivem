# pop_ems v2 : cahier des charges des améliorations (SPEC-v2)

Contrat commun des devs **Serveur**, **Client** et **NUI**. Tous les noms (events, callbacks, statebags, clés de config et de langue, messages NUI) sont à reprendre **à l'identique**.

- **On garde tout l'existant** (SPEC.md v1, section 14 comprise, et le code actuel). Ce fichier liste uniquement les **ajouts** et les **changements**. Si les deux textes ne disent pas la même chose, SPEC-v2 l'emporte.
- Références : `docs/standard-international.md`, `docs/gabarit-pop.md`, `templates/pop_base/README.md` (API Bridge, Callback, kit), `templates/pop_base/web/kit/glass.css`, `resources/[pop]/pop_death`.
- Version visée : `version '2.0.0'` dans le fxmanifest.

Règles transverses (rappel, obligatoires) :
- ~0,00 ms au repos. **Aucune boucle `Wait(0)` permanente.** Un thread n'existe que pendant un état actif (pousser, porter, assis, en housse, PNJ de pharmacie proche), avec `Wait(500)` ou plus.
- **Le serveur est seul juge** : job, service, distances, objets, argent, stock, durée des actions, création et suppression des props.
- Pas d'appel direct à ESX, QBCore, Qbox ou ox_* en dehors de `bridge/` et du bloc « framework direct » de `server/common.lua`. pma-voice, pop_death et pop_management sont appelés sous `pcall`, après `GetResourceState(x) == 'started'`.
- **5 langues seulement** : `fr`, `en`, `es`, `de`, `ar` (`_rtl = true`). Toutes les langues ont les mêmes clés. Aucun texte en dur (Lua, HTML, JS). Pas de tiret long dans les textes affichés.
- Aucune dépendance obligatoire. Pas de base de données : tout reste en mémoire, comme en v1.
- Interaction : `Bridge.Target.*` (ox_target, qb-target, sinon le prompt E du bridge). Les fichiers `bridge/`, `shared/` et `web/kit/` ne se modifient pas.
- Aucun code ni visuel repris ou inspiré d'un script payant tiers. Tout est écrit à partir de cette spec et des natives GTA.

---

## 1. Description et fonctionnalités ajoutées

1. **Brancard.** On le sort de l'arrière d'une ambulance de service. On y allonge un patient inconscient (attaché au brancard), on le pousse avec une animation, puis on le recharge dans l'ambulance avec le patient : le brancard est rangé et le patient passe dans le transport v1. « Sortir le patient » d'une ambulance le pose maintenant sur un brancard.
2. **Fauteuil roulant.** On le sort de l'ambulance et on y assoit un patient conscient (attaché, animation assise), puis on le pousse. Le patient peut se lever seul avec la touche équipement (G).
3. **Sac médical.** On le sort de l'ambulance (porté en main), on le pose au sol avec la touche G. On l'ouvre par le système de cible (ALT + clic avec ox_target) : un petit menu permet de prendre un bandage, un kit de soins ou un défibrillateur. Le stock est limité et c'est le serveur qui le compte.
4. **Radio EMS.** Si pma-voice est lancé, la prise de service rejoint un canal dédié et la fin de service le quitte. Chaque unité a un statut (disponible, en intervention, au repos), visible par tous les EMS en service dans un petit boîtier radio (touche F7).
5. **Pharmacie.** Un PNJ (ou une zone) dans chaque hôpital. Un EMS en service y achète du matériel, payé par la société ou par lui-même selon la config.
6. **Gestion (boss).** Si pop_management est lancé, une option du vestiaire renvoie vers lui. Sinon, rien.
7. **Housse mortuaire.** On met un patient à terre (pop_death) dans une housse : un prop est attaché au corps et le corps est masqué. On le transporte sur un brancard ou en ambulance jusqu'à la morgue, où il est déposé. La réapparition à l'hôpital est faite par pop_death (voir 5.8).
8. **UI et immersion.** Toute la NUI passe au style « liquid glass » POP (Outfit, `#5695C8`, verre sombre). Le panneau de soins affiche une silhouette cliquable par zone. Les barres de progression sont restylées. Un moniteur cardiaque avec ses bips accompagne la défibrillation, et de petits sons d'ambiance sont générés par WebAudio, sans fichier.

Hors périmètre : la réécriture du boss menu, une base de données, les soins de PNJ, les véhicules addon et les props streamés.

Coexistence avec pop_inventory : ses objets `brancard` et `fauteuil` restent indépendants. pop_ems n'utilise aucun objet d'inventaire pour ses équipements, qui sont des props du véhicule de service. Un serveur qui préfère ceux de pop_inventory met `Config.Stretcher.enabled = false` et/ou `Config.Wheelchair.enabled = false`.

---

## 2. Arborescence (ajouts en **gras**)

```
resources/[pop]/pop_ems/
  fxmanifest.lua            version '2.0.0', nouveaux fichiers listés ci-dessous
  config.lua                + clés v2 (section 8)
  README.md                 + sections v2 (en + fr)
  SPEC.md                   inchangé
  **SPEC-v2.md**
  bridge/ shared/           inchangés (copies exactes)
  locales/en|fr|es|de|ar.lua  + clés v2 (section 9)
  client/main.lua           + helpers v2 (Ems.FirstModel, Ems.OwnEquipment), option boss au vestiaire, accent
  client/injuries.lua       inchangé
  client/calls.lua          inchangé
  client/care.lua           le sous-menu target est remplacé par le panneau NUI `care` ; nouvelles actions
  client/transport.lua      unload sur brancard, zones d'admission et de morgue acceptant un brancard poussé
  **client/equipment.lua**  brancard + fauteuil : sortir, pousser, ranger, côté patient (seat / unseat / se lever), touche G
  **client/medbag.lua**     sac médical : sortir, porter, poser, ouvrir (NUI `bag`), ranger
  **client/bodybag.lua**    côté patient en housse (prop, invisibilité, nettoyage), blip et zones morgue
  **client/radio.lua**      pma-voice, statut d'unité, liste des unités, NUI `radio`, touche F7
  **client/pharmacy.lua**   PNJ ou zone, NUI `pharmacy`
  server/common.lua         + état v2, Ems.spawnObject, Ems.deleteObject, Ems.removeSocietyMoney (framework direct)
  server/duty.lua           + nettoyage v2 au départ / fin de service, statut à la prise de service
  server/calls.lua          + boucle étendue (seated, bagged), statut auto 'busy' à la prise d'appel
  server/care.lua           + actions stretcher / wheelchair / bodybag, `load` depuis un brancard, diag renvoyé au finish
  server/transport.lua      + unload sur brancard, admit depuis un brancard
  **server/equipment.lua**  equipTake, equipPush, equipStore, equipUnseat, leaveSeat, Ems.seat / Ems.unseat
  **server/medbag.lua**     bagOpen, bagTake, stock par secouriste
  **server/bodybag.lua**    housse (création du prop), morgue, appel pop_death
  **server/radio.lua**      statuts, liste des unités, addChannelCheck pma-voice
  **server/pharmacy.lua**   pharmacyBuy
  web/index.html            + panneaux care, bag, pharmacy, radio, monitor, hint
  web/style.css             passe « liquid glass » + police Outfit + barres de progression du kit restylées
  web/glass.css             inchangé (copie du kit glass + surcharges pop_ems)
  web/script.js             + handlers v2, sons WebAudio
  **web/fonts/Outfit-Variable.woff2**   police Outfit (SIL Open Font License), servie en local
  **web/fonts/OFL.txt**     licence de la police
  web/kit/                  inchangé
  install/                  inchangé (aucun nouvel objet)
```

Chaque fichier Lua doit rester sous 600 lignes.

### fxmanifest.lua (contenu exact)
```lua
fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'pop_ems'
author 'KL'
description 'POP EMS - ambulance job: duty, calls, care, transport, equipment, radio, pharmacy, morgue'
ui_page 'web/index.html'
files {
    'web/index.html', 'web/style.css', 'web/glass.css', 'web/script.js',
    'web/kit/*.css', 'web/kit/*.js', 'web/fonts/*.woff2',
}
shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts {
    'bridge/client.lua', 'client/main.lua', 'client/injuries.lua', 'client/calls.lua',
    'client/care.lua', 'client/transport.lua', 'client/equipment.lua', 'client/medbag.lua',
    'client/bodybag.lua', 'client/radio.lua', 'client/pharmacy.lua',
}
server_scripts {
    'bridge/server.lua', 'server/common.lua', 'server/duty.lua', 'server/calls.lua',
    'server/care.lua', 'server/transport.lua', 'server/equipment.lua', 'server/medbag.lua',
    'server/bodybag.lua', 'server/radio.lua', 'server/pharmacy.lua',
}
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
version '2.0.0'
```
Pas de `dependencies`, pas de `@oxmysql`.

---

## 3. Props, animations et sons

### 3.1 Modèles de props (GTA V de base, aucun stream)

Chaque prop est configuré par une **liste** de modèles. Le client prend le premier modèle pour lequel `IsModelInCdimage` est vrai (helper `Ems.FirstModel(list)` qui renvoie `index, hash`, ou `nil`), puis envoie l'**index** au serveur. Le serveur valide que l'index est dans la liste avant de créer l'objet. Si aucun modèle n'existe, l'option est masquée et `Config.Debug` l'affiche dans la console.

| Usage | Modèles (ordre de préférence) | Fiabilité |
|---|---|---|
| Brancard | `v_med_emptybed` | Modèle d'intérieur d'hôpital, très utilisé en FiveM. Taille et pivot à régler en jeu. |
| Fauteuil roulant | `prop_wheelchair_01` | Déjà utilisé par pop_inventory (`config/props.lua`). Probablement sans roues animées. |
| Sac médical | `xm_prop_x17_bag_med_01a`, puis `prop_med_bag_01b` | Le premier est un prop du DLC Doomsday présent dans le jeu de base actuel. Le second est déjà utilisé par pop_ems (`Config.Props.bag`). |
| Housse mortuaire | `xm_prop_body_bag`, puis `prop_ld_binbag_01` | Le premier est listé dans les assets du jeu. Le second (sac poubelle noir) sert de secours. |
| PNJ de pharmacie | `s_m_m_doctor_01` (ped) | Ped de base. |

Props v1 conservés : `prop_ld_health_pack`, `prop_defib_01`, `prop_med_bag_01b`. **`prop_defib_01` n'est pas confirmé** : si `IsModelInCdimage` est faux, le bridge ne crée simplement pas l'objet (comportement actuel). À vérifier en jeu.

### 3.2 Animations (constantes dans le code client, pas dans la config)

| Geste | dict | clip | flag |
|---|---|---|---|
| Pousser le brancard ou le fauteuil | `missfinale_c2ig_11` | `pushcar_offcliff_m` | 49 |
| Installer sur le brancard (progress `stretcher`) | `amb@medic@standing@tendtodead@base` | `base` | 1 |
| Installer dans le fauteuil (progress `wheelchair`) | `amb@medic@standing@kneel@base` | `base` | 1 |
| Mise en housse (progress `bodybag`) | `amb@medic@standing@kneel@base` | `base` | 1 |
| Patient assis dans le fauteuil | `missfinale_c2leadinoutfin_c_int` | `_leadin_loop2_lester` | 1 |
| Poser ou ramasser le sac | `pickup_object` | `pickup_low` | 0 (geste v1 `PICKUP`) |

Un patient mort (pop_death) ne joue aucune animation : sa pose au sol est gardée et c'est l'offset `patient.rot` qui l'allonge. Les dictionnaires sont chargés au moment du geste puis libérés (`RemoveAnimDict`).

### 3.3 Sons (NUI, WebAudio, aucun fichier)

Message `sound` (section 6.1). Sons générés : `monitor` (bip de moniteur, sinus 1000 Hz, 80 ms), `flat` (tonalité continue 1000 Hz tant que le moniteur affiche une ligne plate, coupée par `monitor stop`), `charge` (montée 600 à 2400 Hz sur 1,6 s), `shock` (impulsion de bruit filtré, 120 ms), `zip` (bruit filtré, 250 ms, à l'ouverture du sac ou de la housse), `squelch` (clic radio, 60 ms), `pager` (le double bip v1). Volume : `Config.Sounds.volume`. Rien n'est joué si `Config.Sounds.enabled == false`. Les sons natifs 3D de la v1 (`Config.Sounds.native`, entendus par le patient) sont gardés.

---

## 4. Events

Comme en v1, toutes les demandes client → serveur passent par des **callbacks**. Il n'y a **aucun `RegisterNetEvent` serveur**.

### 4.1 Serveur → client (nouveaux)

| Event | Destinataire | Paramètres | Effet client |
|---|---|---|---|
| `pop_ems:client:seat` | patient | `netId` (int), `kind` (`'stretcher'` \| `'wheelchair'`) | Attend l'entité (3 s max). Si le patient est attaché à une ambulance : `Ems.DetachSelf(false)`. Puis `AttachEntityToEntity(ped, obj, 0, cfg.patient.pos, cfg.patient.rot, false, false, false, false, 2, true)`, avec `cfg = Config.Stretcher` ou `Config.Wheelchair`. Si `kind == 'wheelchair'` et que le patient est vivant : animation assise en boucle et hint NUI `equip_leave`. Lance le thread de surveillance (6.3). Notification `seated_you_<kind>`. |
| `pop_ems:client:unseat` | patient | `place` (bool) | Détache, arrête l'animation assise, cache le hint. Si `place` : pose le ped à côté de l'objet (`GetOffsetFromEntityInWorldCoords(obj, 1.0, 0.0, 0.0)`) s'il existe encore. |
| `pop_ems:client:bodybag` | patient | `netId` (int) \| `false` | `netId` : attend le prop (3 s), en prend le contrôle (`Ems.RequestControl`), l'attache à son ped (bone 0, `Config.BodyBag.pos/rot`), puis `SetEntityVisible(ped, false, false)`, `SetEntityLocallyVisible(ped)` en local et son `zip`. `false` : détache, rend le ped visible, oublie le prop (c'est le serveur qui le supprime). |
| `pop_ems:client:morgue` | patient | `bed` (vector4) | Secours si l'export pop_death est absent (5.8). Même déroulé que `pop_ems:client:admitted` (fondu 300 ms, résurrection sur `bed`, santé max), sans notification de facture. Le ped est rendu visible avant le fondu retour. |
| `pop_ems:client:units` | chaque EMS en service | `list` (table) | Remplace la liste locale des unités et met à jour la NUI `radio` si elle est ouverte. |

Format d'un élément de `list` (`pop_ems:client:units`), du point de vue du destinataire, trié par nom :
```lua
{ name = 'Nom Prénom', status = 'available' | 'busy' | 'break', station = 'Pillbox Hill', mine = true | false }
```

Events v1 inchangés : `calls`, `dutyOff`, `treated`, `revived`, `attach`, `detach`, `admitted`.

### 4.2 Events serveur locaux (`AddEventHandler` seulement)

| Event | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_ems:morgue` | pop_ems → autres scripts | `patient`, `medic`, `morgueIndex` | Émis après un dépôt à la morgue (logs). |
| `pop_ems:statusChanged` | pop_ems → autres scripts | `src`, `status` | Émis à chaque changement de statut (MDT, dispatch). |

v1 inchangés : `pop_death:emsCalled`, `pop_ems:revived`, `pop_ems:admitted`.

### 4.3 Statebags (posés **par le serveur uniquement**, répliqués)

| Statebag | Porté par | Valeur |
|---|---|---|
| `Entity(obj).state.popEmsEquip` | prop brancard, fauteuil, sac ou housse | `{ kind = 'stretcher' \| 'wheelchair' \| 'bag' \| 'bodybag', owner = src, pusher = src \| nil, patient = src \| nil }` |
| `Player(p).state.popEmsSeat` | patient | `netId` de l'équipement, ou `nil` |
| `Player(p).state.popEmsBagged` | patient | `true`, ou `nil` |
| `Player(src).state.popEmsStatus` | EMS | `'available'` \| `'busy'` \| `'break'`, ou `nil` hors service |

Les `canInteract` côté client lisent ces statebags pour l'affichage seulement. Le serveur revérifie à partir de ses propres tables (5.1).

---

## 5. Callbacks et logique serveur

Retour uniforme v1 : `ok` (bool), `data`, puis éventuellement `extra`. Si `ok == false`, `data` est une clé de locale et `extra` son argument. Chaque callback commence par valider ses types (`math.type(x) == 'integer'`, chaîne dans une liste blanche) puis vérifie `Ems.isOnDuty(src)`, sauf mention contraire.

### 5.1 État ajouté (`server/common.lua`)
```lua
Ems.equipment = {}  -- [netId] = { kind, owner = src, pusher = src|nil, patient = src|nil }
Ems.equipOf   = {}  -- [src] = { roll = netId|nil, bag = netId|nil }   -- roll = brancard OU fauteuil
Ems.seated    = {}  -- [patient] = netId de l'équipement
Ems.bagged    = {}  -- [patient] = netId du prop de housse
Ems.bagStock  = {}  -- [identifier] = { stock = { bandage = n, kit = n, defib = n }, refilled = os.time() }
Ems.status    = {}  -- [src] = 'available' | 'busy' | 'break'
```
Helpers :
- `Ems.spawnObject(model, coords, heading)` : `CreateObjectNoOffset(joaat(model), x, y, z, true, true, false)` côté serveur, attente de l'existence (3 s, `Wait(50)`), `SetEntityHeading`, puis `FreezeEntityPosition(obj, true)`. Renvoie `obj, netId`, ou `nil`. Les props sont créés par le serveur pour rester compatibles avec `sv_entityLockdown`.
- `Ems.setEquipState(netId)` : recopie `Ems.equipment[netId]` dans `Entity(obj).state.popEmsEquip` (répliqué).
- `Ems.deleteEquipment(netId)` : si un patient est assis, `Ems.unseat(patient, true)`. Supprime l'entité, puis nettoie `Ems.equipment` et `Ems.equipOf[owner]`.
- `Ems.rearOf(veh, dist)` : position derrière le véhicule, calculée côté serveur avec le cap : `fwd = vector3(-math.sin(rad(h)), math.cos(rad(h)), 0)`, `pos = GetEntityCoords(veh) - fwd * dist`.
- `Ems.equipEntity(netId, kind?)` : entité existante et suivie dans `Ems.equipment` (kind vérifié s'il est donné), sinon `nil`.
- `Ems.seat(patient, netId)` et `Ems.unseat(patient, sendEvent, place)` : tables, statebags `popEmsSeat` et `popEmsEquip.patient`, events 4.1.
- `Ems.setStatus(src, status)` : table, statebag, `pop_ems:statusChanged`, puis `Ems.broadcastUnits()`.
- `Ems.removeSocietyMoney(amount)` (framework direct, chaque appel sous `pcall`). Renvoie `true` (débité), `false` (solde insuffisant) ou `nil` (aucun système de société).
  - ESX : `esx_addonaccount:getSharedAccount('society_' .. job)` : `account.money >= amount`, puis `account.removeMoney(amount)`.
  - QBCore : `qb-banking` `GetAccountBalance(job)` puis `RemoveMoney(job, amount, 'pop_ems')`. Sinon `qb-management` `GetAccount(job)` puis `RemoveMoney(job, amount)`.
  - Qbox : `Renewed-Banking` `getAccountMoney(job)` puis `removeAccountMoney(job, amount)`. Sinon qb-banking comme ci-dessus.

Boucle v1 (`Ems.ensureLoop`, `Wait(10000)`) : elle tourne aussi tant que `Ems.seated` ou `Ems.bagged` ne sont pas vides. Ajouts à `tick()` :
- `Ems.checkSeated()` : on libère le siège, sans event, si l'équipement n'existe plus, si le patient est parti, ou si `kind == 'stretcher'` et que le patient n'est plus à terre (il se détache seul).
- `Ems.checkBagged()` : si le patient est parti ou n'est plus à terre (réapparition pop_death, export revive), on supprime le prop, `popEmsBagged` passe à `nil` et `pop_ems:client:bodybag(false)` est envoyé au patient s'il est connecté.

### 5.2 Actions `begin` / `finish` (changements)

Signature v2 : `pop_ems:begin(targetId, action, entityNetId)`. Le 3e paramètre était `vehicleNetId`. Il vaut maintenant le véhicule pour `load` et l'équipement pour `stretcher` et `wheelchair`. Il est mémorisé dans `Ems.actions[src].entity` (l'ancien champ `vehicle` est renommé).

`ACTIONS` = `diagnose`, `bandage`, `kit`, `revive`, `load`, **`stretcher`**, **`wheelchair`**, **`bodybag`**. Durées : `Config.Durations[action]`.

Contrôles ajoutés à `check()`, au `begin` **et** au `finish` :

| action | Conditions (clé d'erreur) |
|---|---|
| `bandage`, `kit`, `revive` | patient non ensaché (`patient_bagged`), en plus des règles v1 |
| `load` | règles v1. Le patient peut être au sol **ou** sur un brancard (`Ems.seated[target]` de type `stretcher`). S'il est assis dans un fauteuil : refus (`patient_busy`). |
| `stretcher` | `Config.Stretcher.enabled`. Patient à terre (`patient_not_dead`). Ni transporté, ni assis (`patient_busy`). `Ems.equipEntity(entityNetId, 'stretcher')` existe et n'a pas de patient (`no_equipment` / `equip_in_use`). Équipement à moins de `Config.Distances.interact + 1.0` m du patient (`too_far`). Les corps ensachés sont acceptés. |
| `wheelchair` | `Config.Wheelchair.enabled`. Patient **conscient** (`patient_dead`). Ni transporté, ni assis, ni ensaché. Fauteuil libre et proche, mêmes règles que pour le brancard. |
| `bodybag` | `Config.BodyBag.enabled`. Patient à terre (`patient_not_dead`). Pas déjà ensaché (`patient_bagged`). Ni transporté, ni assis (`patient_busy`). |

Effets au `finish` :

| action | Effet | `result` renvoyé |
|---|---|---|
| `diagnose` | v1 | diag |
| `bandage`, `kit`, `revive` | v1 | **diag** (nouveau, après l'effet) |
| `load` | si le patient est sur un brancard : `Ems.unseat(target, false)`, puis suppression du brancard (`Ems.deleteEquipment`). Ensuite chargement v1. | `nil` |
| `stretcher`, `wheelchair` | `Ems.seat(target, entityNetId)` | diag |
| `bodybag` | voir 5.8 | `nil` |

Facturation : inchangée. Rien n'est facturé pour `stretcher`, `wheelchair`, `bodybag`, ni pour la morgue.

Table diag (v1) plus un champ : `bagged = bool`.

### 5.3 Équipements : brancard et fauteuil (`server/equipment.lua`)

| Callback | Paramètres | Retour si ok | Vérifications |
|---|---|---|---|
| `pop_ems:equipTake` | `kind` (`'stretcher'` \| `'wheelchair'` \| `'bag'`), `vehicleNetId` (int), `modelIndex` (int) | `true, netId` | `kind` activé dans la config. `modelIndex` dans les bornes de `Config.<Kind>.models`. `Ems.getServiceEntity(vehicleNetId)` et `Ems.isServiceVehicle(vehicleNetId)` (`no_vehicle`). Joueur à moins de `Config.Distances.vehicle` m du véhicule (`too_far`). Emplacement libre : `equipOf[src].roll` pour le brancard et le fauteuil, `.bag` pour le sac (`equip_already`). Création : brancard et fauteuil avec `Ems.rearOf(veh, Config.Equipment.rear)` et cap du véhicule + 180, sac à la position du joueur. `Ems.equipment[netId] = { kind, owner = src }`, puis `setEquipState`. Pour le sac, le stock est préparé (5.4). |
| `pop_ems:equipPush` | `netId` (int), `state` (bool) | `true, state` | Équipement suivi (`no_equipment`). `state == true` : joueur à moins de `Config.Distances.interact` m (`too_far`), `pusher == nil` (`equip_in_use`), et le joueur ne pousse ou ne porte rien d'autre (`busy`). Sac : seul le propriétaire peut le porter (`equip_not_yours`). Fauteuil ou brancard : tout EMS en service. `state == false` : seul `pusher == src` peut lâcher, sinon `true, false` sans effet. Met à jour `pusher`, puis `setEquipState`. |
| `pop_ems:equipStore` | `netId` (int), `vehicleNetId` (int) | `true` | Équipement suivi, `owner == src` (`equip_not_yours`), aucun patient (`patient_busy`). Véhicule de service à moins de `Config.Distances.vehicle` m **de l'équipement et du joueur** (`no_vehicle`). Puis `Ems.deleteEquipment(netId)`. |
| `pop_ems:equipUnseat` | `netId` (int) | `true` | Équipement suivi avec un patient (`no_patient`), joueur à moins de `Config.Distances.interact` m. Puis `Ems.unseat(patient, true, true)`. |
| `pop_ems:leaveSeat` | aucun (le patient est `src`) | `true` | **Pas de contrôle de service.** `Ems.seated[src]` existe (`error`). Le patient n'est pas à terre (`patient_dead`) : un patient inconscient ne se lève pas. Puis `Ems.unseat(src, true, true)`. |

`pop_ems:unloadPatient` (v1, changé) : si `Config.Stretcher.enabled` et que `equipOf[src].roll == nil`, le serveur crée un brancard derrière l'ambulance (premier modèle valide envoyé par le client en 2e paramètre : `pop_ems:unloadPatient(vehicleNetId, modelIndex)`). Il libère le transport **sans** `detach`, avec `Ems.releaseTransport(patient, false)`, puis appelle `Ems.seat(patient, netId)`. Le brancard appartient au secouriste. Sinon, comportement v1.

`pop_ems:admit` (v1, changé) : on cherche d'abord le patient transporté (v1). Sinon, on accepte un patient assis sur un équipement dont `pusher == src`, si l'équipement est à moins de `Config.Distances.admit` m du `dropoff`. Dans ce cas : `Ems.unseat(p, false)`, suppression de l'équipement, puis la suite v1 (admitted, facture). Un patient ensaché est refusé (`patient_bagged`).

### 5.4 Sac médical (`server/medbag.lua`)

Stock par secouriste (clé `Bridge.GetIdentifier(src)`, ou `'src:' .. src` en secours). Il est rempli à `Config.MedBag.stock` lors d'un `equipTake('bag')` si `os.time() - refilled >= Config.MedBag.refill` ou s'il n'existe pas encore. Le sac donne accès au stock de **son propriétaire**. Un secouriste a au plus un sac sorti.

| Callback | Paramètres | Retour si ok | Vérifications |
|---|---|---|---|
| `pop_ems:bagOpen` | `netId` (int) | `true, stock` (`{ bandage = n, kit = n, defib = n }`) | `Config.MedBag.enabled` et `Ems.ItemsRequired()` (`error`). `Ems.equipEntity(netId, 'bag')`. Joueur à moins de `Config.Distances.interact` m du sac. |
| `pop_ems:bagTake` | `netId` (int), `key` (`'bandage'` \| `'kit'` \| `'defib'`) | `true, stock` | Comme `bagOpen`. `Config.Items[key]` non `false` (`error`). `stock[key] > 0` (`bag_empty`). `Bridge.CanCarry(src, item, 1)` (`inventory_full`). Puis `Bridge.AddItem`, et seulement s'il réussit, `stock[key] - 1`. Anti-spam : 500 ms entre deux prises par joueur (`cooldown`). |

### 5.5 Radio et statut (`server/radio.lua`)

- Prise de service (`setDuty` true) : `Ems.setStatus(src, 'available')`. Fin de service ou départ : `Ems.status[src] = nil`, statebag à `nil`, puis `Ems.broadcastUnits()`.
- `acceptCall` réussi : `Ems.setStatus(src, 'busy')`. `admit` ou `morgue` réussi : `Ems.setStatus(src, 'available')`.
- `Ems.broadcastUnits()` : envoie `pop_ems:client:units` à chaque EMS en service, avec la liste personnalisée (`mine`). Le nom vient de `Bridge.GetName(src)`, sinon de `GetPlayerName(src)`. La station vient de `Config.Stations[Ems.duty[src]].label`.
- Au démarrage, si `Config.Radio.enabled` et pma-voice est lancé : `pcall(exports['pma-voice'].addChannelCheck, ...)` avec `Config.Radio.channel` et `function(source) return Ems.isOnDuty(source) end`, pour que seuls les EMS en service entendent ce canal.

| Callback | Paramètres | Retour si ok | Vérifications |
|---|---|---|---|
| `pop_ems:setStatus` | `status` (string) | `true, status` | En service. `status` vaut `available`, `busy` ou `break` (`error`). 1 s entre deux changements (`cooldown`). |
| `pop_ems:getUnits` | aucun | `true, list` | En service. |

### 5.6 Pharmacie (`server/pharmacy.lua`)

| Callback | Paramètres | Retour si ok | Vérifications |
|---|---|---|---|
| `pop_ems:pharmacyBuy` | `stationIndex` (int), `key` (`'bandage'` \| `'kit'` \| `'defib'`), `amount` (int 1..`Config.Pharmacy.maxAmount`) | `true, total` | `Config.Pharmacy.enabled`, `Ems.ItemsRequired()` (`error`). En service. La station existe et a `pharmacy` (`error`). Joueur à moins de `Config.Distances.zone + 1.5` m de `station.pharmacy` (`too_far`). `Config.Pharmacy.prices[key]` est un nombre >= 0 et `Config.Items[key]` n'est pas `false` (`error`). `Bridge.CanCarry(src, item, amount)` (`inventory_full`). |

Paiement (`total = prix * amount`, entier). Le montant n'est jamais lu du client.
- `Bridge.Framework == 'standalone'` : gratuit, car il n'y a pas d'argent en standalone (même règle que la facture v1).
- `payWith == 'society'` : `Ems.removeSocietyMoney(total)`. `false` donne `pharmacy_no_funds`. `nil` (pas de système de société) bascule sur le paiement par le joueur.
- `payWith == 'player'` (ou bascule) : `Bridge.RemoveMoney(src, 'bank', total)`, sinon `'cash'`. En cas d'échec : `not_enough_money`.
- Ensuite `Bridge.AddItem(src, item, amount)`. Si l'ajout échoue, on rembourse (`Ems.addSocietyMoney(total)` ou `Bridge.AddMoney(src, compte, total)`) et on renvoie `inventory_full`.
- Anti-spam : 1 s entre deux achats (`cooldown`).

### 5.7 Gestion (boss)

Rien côté serveur. Voir 6.7.

### 5.8 Housse mortuaire et morgue (`server/bodybag.lua`)

`finish('bodybag')` :
1. `Ems.spawnObject(Config.BodyBag.models[modelIndex], coords du patient, 0.0)`. Le client envoie `modelIndex` comme 3e paramètre de `begin` (`entityNetId`), validé dans les bornes. Pour cette action, ce paramètre est l'index du modèle et non un netId.
2. On défige l'objet (`FreezeEntityPosition(obj, false)`), puis `Ems.equipment[netId] = { kind = 'bodybag', owner = src, patient = target }`, `setEquipState`, `Ems.bagged[target] = netId` et `Player(target).state:set('popEmsBagged', true, true)`.
3. On envoie `pop_ems:client:bodybag(target, netId)`, on ferme l'appel du patient (`Ems.closeCallOf`, `broadcastCalls`), puis `Ems.ensureLoop()`.

Le prop de housse n'est **pas** un équipement poussable : `equipPush` et `equipStore` le refusent (`error`). Il suit le patient, qui se met sur un brancard ou dans une ambulance comme tout patient à terre.

| Callback | Paramètres | Retour si ok | Vérifications |
|---|---|---|---|
| `pop_ems:morgue` | `morgueIndex` (int) | `true` | En service. `Config.Morgues[morgueIndex]` existe (`error`). Joueur à moins de `Config.Distances.zone + 1.0` m de `coords` (`too_far`). On cherche un patient **ensaché** et à terre, soit transporté par ce secouriste dans une ambulance à moins de `Config.Distances.admit` m, soit assis sur un équipement poussé par `src` à moins de `Config.Distances.admit` m (`no_body`). |

Effet de `morgue` :
1. On libère le transport ou le siège (sans event, le patient se détache seul) et on supprime le brancard éventuel.
2. On supprime le prop de housse, `Ems.bagged[p] = nil`, `popEmsBagged` passe à `nil`.
3. **Réapparition par pop_death** : si pop_death est lancé, `local ok, done = pcall(function() return exports.pop_death:forceRespawn(p) end)`. Si `ok and done == true`, c'est terminé. Sinon (export absent ou pop_death arrêté) : `TriggerClientEvent('pop_ems:client:morgue', p, Config.Stations[nearest].bed)`, où `nearest` est la station la plus proche de la morgue.
4. `Bridge.Notify(p, L('morgue_you'), 'info')`, `Bridge.Notify(src, L('morgue_done'), 'success')`, `TriggerEvent('pop_ems:morgue', p, src, morgueIndex)`, puis `Ems.setStatus(src, 'available')`.

**Annexe : export à ajouter dans pop_death** (hors pop_ems, pour l'équipe pop_death ; pop_ems fonctionne sans grâce au secours). C'est le seul moyen pour que la réapparition reste gérée par pop_death :
```lua
-- server/main.lua de pop_death
exports('forceRespawn', function(src)
    local identifier = Bridge.GetIdentifier(src)
    if not identifier or not deaths[identifier] then return false end
    deaths[identifier] = nil
    local hospital = nearestHospital(Bridge.GetCoords(src))
    TriggerClientEvent('pop_death:client:forceRespawn', src, hospital.coords, hospital.label)
    return true
end)
-- client/main.lua de pop_death
RegisterNetEvent('pop_death:client:forceRespawn', function(coords, label)
    if state.dead and not state.respawning then respawnAt(coords, label) end
end)
```
Côté pop_ems, le client du patient doit **rendre le ped visible** dès que la vie revient (thread 6.5). C'est nécessaire quel que soit le chemin de réapparition.

### 5.9 Nettoyage (ajouts à `Ems.endDuty` et `onLeave`)
- EMS qui part ou finit son service : `Ems.deleteEquipment` sur `equipOf[src].roll` et `.bag` (les patients assis sont détachés et posés au sol). On remet `pusher = nil` partout où il poussait. On efface `Ems.status[src]`, puis `broadcastUnits`.
- Patient qui part : `Ems.seated[src]` est libéré (l'équipement reste en place). Le prop `Ems.bagged[src]` est supprimé.
- `onResourceStop` : on supprime tous les objets de `Ems.equipment` et on remet les statebags v2 à `nil`.
- `Ems.bagStock` est conservé pendant que le serveur tourne (refill par identifiant) et n'est jamais nettoyé au départ.

---

## 6. Logique client

### 6.1 Messages NUI (Lua → JS, `SendNUIMessage`)

Les messages v1 `pager` et `diagnosis` restent tels quels. Le client v2 n'envoie plus `diagnosis`, remplacé par `care`, mais le JS garde son handler.

```json
{ "action": "care", "data": {
    "show": true,
    "diag": { "dead": false, "bagged": false, "health": 72, "pulse": 88, "bleeding": true, "limp": false,
              "zones": { "head": 100, "torso": 72, "larm": 100, "rarm": 100, "lleg": 50, "rleg": 50 },
              "estimated": true },
    "actions": [ { "id": "diagnose", "enabled": true }, { "id": "bandage", "enabled": true },
                 { "id": "kit", "enabled": true }, { "id": "revive", "enabled": false },
                 { "id": "load", "enabled": false }, { "id": "stretcher", "enabled": false },
                 { "id": "wheelchair", "enabled": true }, { "id": "bodybag", "enabled": false } ] } }
{ "action": "care", "data": { "show": false } }
```
`diag` est construit par le `buildDiagnosis` v1 (pulse, zones, estimated), avec `bagged` en plus. `actions` est toujours dans cet ordre. Une action dont la fonctionnalité est désactivée dans la config n'est pas envoyée.

```json
{ "action": "bag", "data": { "show": true, "stock": { "bandage": 8, "kit": 3, "defib": 1 },
                             "max": { "bandage": 10, "kit": 3, "defib": 1 } } }
{ "action": "bag", "data": { "show": false } }
```
Une clé dont `Config.Items[key] == false` n'est pas envoyée.

```json
{ "action": "pharmacy", "data": { "show": true, "payWith": "society", "maxAmount": 10,
    "items": [ { "key": "bandage", "price": 15 }, { "key": "kit", "price": 60 }, { "key": "defib", "price": 400 } ] } }
{ "action": "pharmacy", "data": { "show": false } }
```
`payWith` vaut `'society'`, `'player'` ou `'free'` (standalone).

```json
{ "action": "radio", "data": { "show": true, "channel": 5, "status": "available",
    "units": [ { "name": "Nom Prénom", "status": "busy", "station": "Pillbox Hill", "mine": false } ] } }
{ "action": "radio", "data": { "show": false } }
```
`channel` vaut `null` si pma-voice est absent ou si `Config.Radio.enabled == false`. Si le panneau est ouvert, un nouveau `radio` avec `show = true` met seulement à jour son contenu.

```json
{ "action": "monitor", "data": { "mode": "flat" } }
{ "action": "monitor", "data": { "mode": "charge" } }
{ "action": "monitor", "data": { "mode": "shock" } }
{ "action": "monitor", "data": { "mode": "pulse", "bpm": 72 } }
{ "action": "monitor", "data": { "mode": "stop" } }
```
Petite carte « moniteur » (verre, tracé ECG v1 réutilisé), visible sans focus pendant la réanimation. `flat` : ligne plate et tonalité `flat`. `charge` : son `charge` et barre de charge. `shock` : flash blanc de 120 ms sur la carte et son `shock`. `pulse` : battements au rythme `bpm`, un son `monitor` par battement, puis masquage automatique après 4 s. `stop` : masquage immédiat et silence.

```json
{ "action": "sound", "data": { "name": "zip", "volume": 0.3 } }
```
`name` vaut `monitor`, `charge`, `shock`, `zip`, `squelch` ou `pager`. Lua n'envoie rien si `Config.Sounds.enabled == false`.

```json
{ "action": "hint", "data": { "show": true, "key": "G", "label": "equip_drop" } }
{ "action": "hint", "data": { "show": false } }
```
Petite puce en bas au centre, `[G] Poser` (`label` est une clé de locale traduite par le JS). Valeurs de `label` : `equip_drop` (porter le sac), `equip_release` (pousser), `equip_leave` (patient assis dans le fauteuil).

### 6.2 Callbacks NUI (JS → Lua, `RegisterNUICallback`)

| Nom | Corps JSON | Réponse | Rôle côté Lua |
|---|---|---|---|
| `careAction` | `{ "id": "bandage" }` | `'ok'` | id dans la liste blanche, sinon ignoré. `SetNuiFocus(false, false)`, cache `care`, puis lance `runAction(id, patientEntity)` dans un thread. |
| `bagTake` | `{ "key": "kit" }` | `{ "ok": true, "stock": {...} }` ou `{ "ok": false }` | `pop_ems:bagTake(bagNetId, key)`. Erreur : `Ems.NotifyError`. Succès : notification `bag_took` (%s = `L('item_' .. key)`) et son `zip`. |
| `pharmacyBuy` | `{ "key": "bandage", "amount": 2 }` | `{ "ok": bool }` | `pop_ems:pharmacyBuy(stationIndex, key, amount)`, avec `amount` converti en entier côté Lua. Succès : `pharmacy_bought` (%d, %s, %s). |
| `setStatus` | `{ "status": "break" }` | `{ "ok": bool, "status": "break" }` | `pop_ems:setStatus`. Succès : son `squelch` et `status_set` (%s = `L('status_' .. status)`). |
| `close` | `{}` | `'ok'` | Fourni par le bridge. pop_ems s'y abonne (`Bridge.OnUiClose`) et cache `care`, `bag`, `pharmacy` et `radio`. |

Un seul panneau avec focus à la fois. En ouvrir un ferme les autres.

### 6.3 Équipements (`client/equipment.lua`)

- **Targets** (ajoutés à la prise de service, retirés à la fin) :
  - Sur les modèles de `Config.Vehicles`, options `target_take_stretcher` et `target_take_wheelchair`. `canInteract` : le véhicule a `popEmsService`, la fonctionnalité est activée, et je n'ai pas d'équipement `roll` sorti (`Ems.OwnEquipment('roll') == nil`).
  - Sur les modèles de brancard et de fauteuil (`Bridge.Target.AddModel`), avec un `canInteract` qui exige le statebag `popEmsEquip` (le joueur est en service) :
    - `target_push` : `pusher == nil`.
    - `target_release` : `pusher == moi`.
    - `target_unseat` : `patient ~= nil`.
    - `target_load_stretcher` : brancard, `patient ~= nil`, ambulance de service à moins de `Config.Distances.vehicle` m. Appelle `runAction('load', pedDuPatient)` (care.lua, exposé en `Ems.RunAction`).
    - `target_store` : `owner == moi`, `patient == nil`, ambulance proche.
- **Sortir** : `Ems.FirstModel(cfg.models)`, puis `pop_ems:equipTake(kind, vehNetId, index)`. Ouvre les portes arrière 1,5 s (`Ems.SetRearDoors`), attend l'entité, en prend le contrôle, `PlaceObjectOnGroundProperly`, puis `FreezeEntityPosition(obj, true)`.
- **Pousser** (`equipPush(netId, true)` ok) : prise de contrôle (`Ems.RequestControl`, 1 s), dégel, puis `AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, 0), cfg.push.pos, cfg.push.rot, false, false, false, false, 2, true)`, animation de poussée (flag 49) et hint `equip_release`. Ensuite un seul thread, `Wait(500)`, tant que je pousse. Il lâche automatiquement si l'objet n'existe plus, si le ped est mort ou ragdoll, s'il est dans un véhicule, ou si l'animation n'est plus jouée (il la relance une fois, sinon il lâche).
- **Lâcher** (target, touche G, ou auto) : `DetachEntity`, `PlaceObjectOnGroundProperly`, `FreezeEntityPosition(obj, true)`, arrêt de l'animation, hint caché, puis `equipPush(netId, false)`.
- **Touche équipement** : `RegisterCommand('pop_ems_equip')` et `RegisterKeyMapping('pop_ems_equip', L('keymap_equip'), 'keyboard', Config.EquipKey)`. Ordre : si je pousse, je lâche. Sinon, si je porte le sac, je le pose (medbag.lua). Sinon, si je suis assis dans un fauteuil et vivant, `pop_ems:leaveSeat`. Sinon, rien.
- **Côté patient** : `pop_ems:client:seat` et `unseat` (4.1). Thread `Wait(1000)` tant que je suis assis : je me détache si l'objet n'existe plus, ou si je suis sur un brancard et revenu à la vie (`not Ems.IsLocalDead()`). Je relance l'animation assise si elle s'est arrêtée (fauteuil, vivant).
- **Sortir le patient d'une ambulance** (transport.lua) : envoie `modelIndex` du brancard en 2e paramètre de `pop_ems:unloadPatient`. Si ok, notification `patient_unloaded`.

### 6.4 Sac médical (`client/medbag.lua`)

- Target ambulance `target_take_bag` : `Config.MedBag.enabled`, objets exigés (`pop_ems:itemsRequired`, v1), pas de sac sorti. Après `equipTake('bag', ...)` ok, on fait `equipPush(netId, true)`, puis on attache le sac à la main (`Config.MedBag.hand` : bone, pos, rot) et on affiche le hint `equip_drop`.
- **Poser** (touche G) : geste `pickup_low`. À mi-geste : détache, place l'objet à `GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.6, 0.0)`, `PlaceObjectOnGroundProperly`, `FreezeEntityPosition(obj, true)`. Puis `equipPush(netId, false)` et hint caché.
- **Targets sur le sac** (modèles de `Config.MedBag.models`, avec `popEmsEquip.kind == 'bag'`) : `target_bag_open` (tout EMS en service), `target_bag_carry` (propriétaire, sac posé), `target_store` (propriétaire, ambulance proche).
- **Ouvrir** : `pop_ems:bagOpen`, puis NUI `bag` avec focus et son `zip`. Le Lua mémorise `bagNetId` pour `bagTake`. Le panneau se ferme si je m'éloigne à plus de `Config.Distances.interact + 1.0` m (thread `Wait(500)` seulement pendant que le panneau est ouvert).

### 6.5 Housse et morgue (`client/bodybag.lua`)

- Côté patient : `pop_ems:client:bodybag` (4.1). Pendant que je suis ensaché, un thread `Wait(1000)` tourne : si je suis revenu à la vie (`not Ems.IsLocalDead()` et `not IsEntityDead(ped)`), je détache le prop s'il est encore attaché, je fais `SetEntityVisible(ped, true, false)` et je termine. `onResourceStop` rend aussi le ped visible.
- Ciblage d'un corps ensaché : le ped invisible peut ne pas être ciblable. Un `Bridge.Target.AddModel(Config.BodyBag.models, ...)` (en service) propose donc `target_care` sur le prop. Le patient est retrouvé par `popEmsEquip.patient` (server id), puis `GetPlayerPed(GetPlayerFromServerId(id))`, et on ouvre le panneau `care` sur ce ped.
- Morgues : en service, `Bridge.Target.AddBoxZone('pop_ems_morgue_<i>', m.coords, vec3(2.0, 2.0, 2.0), 0.0, { target_morgue })`, avec un blip par morgue (`Config.Blips.morgue`, nom `m.label`, visible seulement en service). `onSelect` appelle `pop_ems:morgue(i)`.

### 6.6 Radio et statut (`client/radio.lua`)

- Prise de service : `pop_ems:getUnits`, puis la liste est stockée. Si `Config.Radio.enabled` et pma-voice est lancé, sous `pcall` : `exports['pma-voice']:setVoiceProperty('radioEnabled', true)`, puis `exports['pma-voice']:setRadioChannel(Config.Radio.channel)`, son `squelch` et notification `radio_joined` (%d).
- Fin de service : si `LocalPlayer.state.radioChannel == Config.Radio.channel` (statebag de pma-voice), `setRadioChannel(0)`. On ne touche pas à `radioEnabled`, qui peut appartenir à un autre script radio.
- Touche : `RegisterCommand('pop_ems_status')` et `RegisterKeyMapping('pop_ems_status', L('keymap_status'), 'keyboard', Config.Radio.statusKey)`. En service, la touche ouvre ou ferme la NUI `radio` avec focus.
- `pop_ems:client:units` : met à jour la liste. Si le panneau est ouvert, on renvoie `radio`.

### 6.7 Pharmacie et gestion (`client/pharmacy.lua`)

- Pour chaque station qui a `pharmacy` (vector4) :
  - Si `Config.Pharmacy.ped` existe : ped **local** (`CreatePed(..., false, false)`), créé seulement en service et à moins de 50 m, supprimé au-delà de 60 m ou à la fin du service (thread `Wait(2000)` actif seulement en service). `FreezeEntityPosition`, `SetEntityInvincible`, `SetBlockingOfNonTemporaryEvents`. Target `Bridge.Target.AddLocalEntity(ped, { target_pharmacy })`.
  - Sinon : `Bridge.Target.AddBoxZone('pop_ems_pharmacy_<i>', pharmacy.xyz, vec3(1.5, 1.5, 2.0), pharmacy.w, { target_pharmacy })`, seulement en service.
  - `onSelect` : NUI `pharmacy` avec focus. `payWith` vaut `'free'` si `Bridge.Framework == 'standalone'`. L'option est masquée si les objets ne sont pas exigés (`itemsRequired == false`).
- **Gestion** (client/main.lua, zone vestiaire) : option `target_boss`, visible si le job local est EMS et que `GetResourceState('pop_management') == 'started'`. `onSelect` : `local ok = pcall(function() exports.pop_management:openBossMenu(Config.Job.name) end)`. Si `not ok`, `Bridge.Notify(L('boss_menu_hint'), 'info')`. Aucun menu n'est recodé dans pop_ems. Sans pop_management, l'option n'existe pas.

### 6.8 Soins : panneau NUI (`client/care.lua`, change la section 14 de la v1)

- Sur un joueur en service, `Bridge.Target.AddModel(Config.PlayerModels, ...)` n'ajoute plus qu'**une** option : `target_care` (sans sous-menu).
- `onSelect(entity)` :
  1. Si j'ai un diag de moins de 60 s pour ce patient (cache client par server id), j'ouvre le panneau directement.
  2. Sinon, `runAction('diagnose', entity)` (v1 : begin, progression, finish), puis j'ouvre le panneau avec le résultat.
- Ouverture : NUI `care` avec focus. `actions[].enabled` reprend les `CAN` v1 (affichage seulement), plus :
  - `stretcher` : patient à terre, pas assis, et un brancard dont je suis `pusher` ou `owner` à moins de `Config.Distances.interact + 1.0` m du patient (son netId est passé en `entityNetId`).
  - `wheelchair` : patient conscient et fauteuil dans les mêmes conditions.
  - `bodybag` : patient à terre, pas ensaché, pas assis, pas transporté.
  - `load` : comme en v1, ou patient sur un brancard.
  - `bandage`, `kit`, `revive` : désactivés si le patient est ensaché.
- Après un `finish` réussi de `bandage`, `kit`, `revive`, `stretcher` ou `wheelchair`, si le patient est toujours à moins de `Config.Distances.interact + 1.0` m, le panneau se rouvre avec le diag renvoyé par le serveur. Le cache de 60 s est mis à jour.
- Défibrillation (`revive`) : au début de la progression, `monitor flat`. À `durée - 2000` ms, `monitor charge` (en plus du son natif v1). Au succès, `monitor shock`, puis 300 ms plus tard `monitor pulse` avec un `bpm` aléatoire entre 64 et 80. En cas d'annulation ou d'échec, `monitor stop`.
- `bodybag` : `entityNetId` = index de `Ems.FirstModel(Config.BodyBag.models)`.

---

## 7. Interface NUI (style « liquid glass » POP)

- **Matière** : `web/glass.css` (copie de `templates/pop_base/web/kit/glass.css` + surcharges pop_ems), avec les variables `--glass-*`. Les nouveaux panneaux utilisent `.ems-panel` (déjà en verre via glass.css), et `pop-glass-field` / `pop-glass-chip` pour les boutons, les compteurs et les puces de statut. Accent `#5695C8` (`--glass-accent`), dégradé d'accent `--glass-accent-bg` pour les boutons principaux et le remplissage des barres. Rouge doux `#e5484d` pour les valeurs graves. Pas de rose.
- **Police** : `@font-face { font-family: 'Outfit'; src: url('fonts/Outfit-Variable.woff2') format('woff2'); font-weight: 100 900; }`. On retire l'`@import` TT Firs Neue de `style.css`. `--ems-font: 'Outfit', 'Segoe UI', Tahoma, 'Noto Sans Arabic', system-ui, sans-serif` (l'arabe retombe sur Tahoma ou Noto).
- **Placement** (jamais de grande fenêtre centrale) :
  - `care` : à droite, centré verticalement, 320 px de large (`rem` comme en v1). En haut, la silhouette SVG v1 en plus grand (zones `z-*` **cliquables**, curseur pointeur, survol éclairci). En dessous, les constantes v1 (conscience, pouls avec ECG, saignement, plus `diag_bagged` si ensaché). En bas, la liste des gestes (`menu_<id>` + `menu_hint_<id>`), désactivés en grisé. Un bouton `close`.
  - Clic sur une zone : la zone passe en contour accent. Une ligne `care_zone` (%s = `part_<zone>`, %d = valeur) apparaît sous la silhouette, et les gestes utiles pour cette zone sont mis en avant (bordure accent) : membres et torse avec saignement → `bandage` ; torse si inconscient → `revive` ; toute zone < 50 → `kit`. C'est **purement visuel** : la zone n'est pas envoyée à Lua. Sans sélection, la ligne `care_zone_pick` s'affiche.
  - `bag` : petite carte à droite, 260 px. Trois lignes (`item_<key>`, compteur `bag_left` %d sur une jauge fine qui remplit `stock/max`, bouton `bag_take`). Ligne grisée si le stock est à 0.
  - `pharmacy` : carte à droite, 300 px. Une ligne par objet (`item_<key>`, prix `price` %s, sélecteur 1..`maxAmount` en puce − n +, bouton `pharmacy_buy`). En pied, `pharmacy_pay_society`, `pharmacy_pay_player` ou `pharmacy_pay_free`.
  - `radio` : boîtier radio en bas à droite, au-dessus du bipeur (même pile `.ems-stack`). En-tête `radio_title` + `radio_channel` (%d), ou `radio_no_channel`. Trois puces de statut (`status_available`, `status_busy`, `status_break`), avec la puce active en accent et un point de couleur (disponible = accent, en intervention = `#e5484d`, au repos = blanc à 50 %). Liste `radio_units` (8 lignes max, défilement au-delà) : point de statut, nom, station en petit, `units_none` si vide.
  - `monitor` : petite carte au-dessus de la barre de progression du kit, 220 px, avec le tracé ECG v1.
  - `hint` : puce verre en bas au centre, `pop-key` + texte.
- **Barres de progression** (dans `web/style.css`, en surchargeant les classes du kit **sans modifier `kit/`**) : `.pop-progress` en verre (`--glass-bg`, `--glass-border`, rayon `--glass-radius-sm`). `.pop-progress-track` de 6 px, rayon 999 px, fond `rgba(255,255,255,.1)`. `.pop-progress-fill` avec `--glass-accent-bg` et une lueur `0 0 12px rgba(86,149,200,.55)`. Un reflet `::after` traverse la barre en 1,2 s (animation CSS en boucle, seulement tant que la barre est visible). Le sens RTL est déjà géré par le kit.
- **Animations** : panneaux qui glissent de 12 px + fondu en 200 ms à l'ouverture. Zones graves qui pulsent doucement (opacité 1 → .7, 1,4 s). Bouton pressé à `scale(.97)`. `prefers-reduced-motion` coupe le reflet et la pulsation.
- **RTL** : avec `dir="rtl"`, les panneaux de droite passent à gauche (`inset-inline-end`), la silhouette n'est pas inversée et les chiffres restent dans des `<bdi>`.
- **Textes** : uniquement via `data-locale` et `Pop.t`. Le `%%` Lua devient `%` (fonction `tr` v1).

---

## 8. `config.lua` : changements et ajouts (commentaires en anglais)

Changements de clés existantes :
```lua
Config.AccentColor = '#5695C8'

-- Action durations (ms)
Config.Durations = { diagnose = 3000, bandage = 4000, kit = 8000, revive = 10000, load = 3000,
                     stretcher = 3000, wheelchair = 3000, bodybag = 8000 }

-- Hospitals: + pharmacy (vec4, nil = none). Coordinates to check in game.
-- Pillbox Hill : pharmacy = vec4(309.9, -596.6, 43.3, 340.0)
-- Sandy Shores : pharmacy = vec4(1838.9, 3685.4, 34.3, 210.0)
-- Paleto Bay   : pharmacy = vec4(-251.2, 6319.6, 32.4, 315.0)
```

Clés ajoutées (à coller à la fin de `config.lua`) :
```lua
------------------------------------------------------------------------
-- v2: equipment, radio, pharmacy, morgue
------------------------------------------------------------------------

-- Key to put down / let go of equipment, or to get up from a wheelchair
Config.EquipKey = 'G'

-- Equipment taken from the back of a service vehicle (distance behind the vehicle, m)
Config.Equipment = { rear = 4.0 }

-- Models: the first one found in the game files is used (base GTA V props).
-- push = offset from the medic, patient = offset of the patient on the prop. Tune in game.
Config.Stretcher = {
    enabled = true,
    models  = { 'v_med_emptybed' },
    push    = { pos = vec3(0.0, 1.55, -0.45), rot = vec3(0.0, 0.0, 180.0) },
    patient = { pos = vec3(0.0, 0.0, 1.35),  rot = vec3(0.0, 0.0, 180.0) },
}

Config.Wheelchair = {
    enabled = true,
    models  = { 'prop_wheelchair_01' },
    push    = { pos = vec3(0.0, 0.85, -0.45), rot = vec3(0.0, 0.0, 180.0) },
    patient = { pos = vec3(0.0, 0.05, 0.42), rot = vec3(0.0, 0.0, 180.0) },
}

-- Medical bag: stock per medic (keys of Config.Items), refilled after `refill` seconds
Config.MedBag = {
    enabled = true,
    models  = { 'xm_prop_x17_bag_med_01a', 'prop_med_bag_01b' },
    hand    = { bone = 57005, pos = vec3(0.38, 0.0, -0.03), rot = vec3(0.0, 270.0, 90.0) },
    stock   = { bandage = 10, kit = 3, defib = 1 },
    refill  = 1800,
}

-- Body bag on a downed patient, then morgue
Config.BodyBag = {
    enabled = true,
    models  = { 'xm_prop_body_bag', 'prop_ld_binbag_01' },
    pos     = vec3(0.0, 0.0, -0.1),
    rot     = vec3(0.0, 0.0, 0.0),
}

-- Morgues (label can be renamed). Coordinates to check in game.
Config.Morgues = {
    { label = 'Morgue', coords = vec3(275.4, -1361.4, 24.5) },
}

-- EMS radio (pma-voice if started) and unit status panel key
Config.Radio = { enabled = true, channel = 5, statusKey = 'F7' }

-- Pharmacy: 'society' (company money, falls back to the medic) or 'player'. Free in standalone.
Config.Pharmacy = {
    enabled   = true,
    payWith   = 'society',
    ped       = 's_m_m_doctor_01',  -- false = zone only
    maxAmount = 10,
    prices    = { bandage = 15, kit = 60, defib = 400 },
}
```
Et dans `Config.Blips` : `morgue = { sprite = 61, color = 40, scale = 0.7 }`.

Tout le reste de `config.lua` v1 est inchangé. Pas d'autre option.

---

## 9. Clés de traduction ajoutées

Ces clés vont dans `en`, `fr`, `es`, `de` et `ar`, avec les mêmes `%s` et `%d` dans le même ordre. Le tableau donne le fr et l'en de référence. Vérification : `lua5.4 tools/check-locales.lua "resources/[pop]/pop_ems"` doit afficher OK.

| Clé | fr | en |
|---|---|---|
| `target_take_stretcher` | Sortir le brancard | Take out the stretcher |
| `target_take_wheelchair` | Sortir le fauteuil roulant | Take out the wheelchair |
| `target_take_bag` | Sortir le sac médical | Take out the medical bag |
| `target_push` | Pousser | Push |
| `target_release` | Lâcher | Let go |
| `target_unseat` | Faire descendre le patient | Help the patient off |
| `target_store` | Ranger dans l'ambulance | Put back in the ambulance |
| `target_load_stretcher` | Charger dans l'ambulance | Load into the ambulance |
| `target_bag_open` | Ouvrir le sac | Open the bag |
| `target_bag_carry` | Prendre le sac | Pick up the bag |
| `target_morgue` | Déposer à la morgue | Drop off at the morgue |
| `target_pharmacy` | Pharmacie | Pharmacy |
| `target_boss` | Gestion de l'entreprise | Company management |
| `keymap_equip` | EMS : poser ou lâcher l'équipement | EMS: put down or let go of equipment |
| `keymap_status` | EMS : radio et statut | EMS: radio and status |
| `equip_drop` | Poser | Put down |
| `equip_release` | Lâcher | Let go |
| `equip_leave` | Se lever | Get up |
| `equip_already` | Tu as déjà sorti cet équipement. | You already took this equipment out. |
| `equip_taken` | Équipement sorti. | Equipment taken out. |
| `equip_stored` | Équipement rangé. | Equipment put away. |
| `equip_in_use` | Quelqu'un l'utilise déjà. | Someone is already using it. |
| `equip_not_yours` | Ce n'est pas ton équipement. | This is not your equipment. |
| `no_equipment` | Aucun équipement à proximité. | No equipment nearby. |
| `seated_you_stretcher` | Tu es installé sur le brancard. | You are on the stretcher. |
| `seated_you_wheelchair` | Tu es installé dans le fauteuil. | You are in the wheelchair. |
| `menu_title` | Soins | Care |
| `menu_stretcher` | Sur le brancard | Onto the stretcher |
| `menu_wheelchair` | Dans le fauteuil | Into the wheelchair |
| `menu_bodybag` | Housse mortuaire | Body bag |
| `menu_hint_diagnose` | Réexaminer | Check again |
| `menu_hint_bandage` | Rapide, arrête le saignement | Quick, stops bleeding |
| `menu_hint_kit` | Lent, soin complet | Slow, full care |
| `menu_hint_revive` | Défibrillateur | Defibrillator |
| `menu_hint_load` | Pour le transport | For transport |
| `menu_hint_stretcher` | Patient inconscient | Unconscious patient |
| `menu_hint_wheelchair` | Patient conscient | Conscious patient |
| `menu_hint_bodybag` | Transfert à la morgue | Transfer to the morgue |
| `progress_stretcher` | Installation sur le brancard | Moving onto the stretcher |
| `progress_wheelchair` | Installation dans le fauteuil | Moving into the wheelchair |
| `progress_bodybag` | Mise en housse | Placing in a body bag |
| `done_stretcher` | Patient sur le brancard. | Patient on the stretcher. |
| `done_wheelchair` | Patient dans le fauteuil. | Patient in the wheelchair. |
| `done_bodybag` | Corps mis en housse. | Body placed in a bag. |
| `patient_bagged` | Le corps est dans une housse. | The body is in a bag. |
| `diag_bagged` | Corps en housse | Body bagged |
| `care_zone` | %s : %d %% | %s: %d %% |
| `care_zone_pick` | Touche une zone du corps | Tap a body zone |
| `care_actions` | Gestes | Actions |
| `no_body` | Aucun corps à déposer. | No body to drop off. |
| `morgue_done` | Corps déposé à la morgue. | Body dropped off at the morgue. |
| `morgue_you` | Ton corps a été transféré à la morgue. | Your body was taken to the morgue. |
| `bag_title` | Sac médical | Medical bag |
| `bag_left` | Reste %d | %d left |
| `bag_take` | Prendre | Take |
| `bag_empty` | Il n'en reste plus dans le sac. | None left in the bag. |
| `bag_took` | Tu as pris : %s | You took: %s |
| `item_bandage` | Bandage | Bandage |
| `item_kit` | Kit de soins | Medical kit |
| `item_defib` | Défibrillateur | Defibrillator |
| `pharmacy_title` | Pharmacie | Pharmacy |
| `price` | %s $ | $%s |
| `pharmacy_buy` | Acheter | Buy |
| `pharmacy_bought` | Achat : %d x %s pour %s $ | Bought: %d x %s for $%s |
| `pharmacy_no_funds` | La société n'a pas assez d'argent. | The company does not have enough money. |
| `pharmacy_pay_society` | Payé par la société | Paid by the company |
| `pharmacy_pay_player` | Payé par toi | Paid by you |
| `pharmacy_pay_free` | Gratuit | Free |
| `radio_title` | Radio EMS | EMS radio |
| `radio_channel` | Canal %d | Channel %d |
| `radio_no_channel` | Pas de canal radio | No radio channel |
| `radio_joined` | Radio : canal %d. | Radio: channel %d. |
| `radio_units` | Unités en service | Units on duty |
| `units_none` | Aucune autre unité. | No other unit. |
| `status_available` | Disponible | Available |
| `status_busy` | En intervention | On a call |
| `status_break` | Au repos | On break |
| `status_set` | Statut : %s | Status: %s |
| `boss_menu_hint` | La gestion se fait sur l'ordinateur de l'entreprise. | Management is done on the company computer. |
| `monitor_title` | Moniteur | Monitor |

Les clés v1 sont inchangées. `menu_title` et `menu_hint_*`, prévues par la SPEC v1, sont absentes des fichiers actuels et doivent être (re)créées.

---

## 10. Exports ajoutés

| Côté | Export | Paramètres | Retour |
|---|---|---|---|
| serveur | `getStatus` | `src` | `'available'` \| `'busy'` \| `'break'` \| `nil` (hors service) |
| serveur | `isBagged` | `src` | bool |
| client | `getStatus` | aucun | idem, pour le joueur local |

Les exports v1 sont inchangés. `revive` (v1) sur un corps ensaché : le patient revient à la vie et la boucle 5.1 supprime la housse.

---

## 11. Schéma SQL

Aucun. Stock des sacs, statuts et équipements sont en mémoire et repartent à zéro au redémarrage. Il n'y a pas de nouvel objet d'inventaire : `install/` est inchangé.

---

## 12. Sécurité : vérifications serveur obligatoires (ajouts)

1. **Types et listes blanches** : `kind` (`stretcher`, `wheelchair`, `bag`), `key` (`bandage`, `kit`, `defib`), `status` (3 valeurs), indices (`modelIndex`, `stationIndex`, `morgueIndex`) dans les bornes de leur table de config, `amount` entier de 1 à `maxAmount`, netIds entiers. Toute autre valeur donne `false, 'error'`.
2. **Service** : chaque callback v2 exige `Ems.isOnDuty(src)`, sauf `pop_ems:leaveSeat` (le patient lui-même, seulement s'il est assis et conscient).
3. **Props créés et supprimés par le serveur uniquement.** Un netId n'est accepté que s'il figure dans `Ems.equipment`, avec le `kind` attendu. Le client ne crée jamais d'objet réseau pour pop_ems : le prop en main du bridge reste local au geste, comme en v1.
4. **Distances** calculées avec les positions serveur (`Bridge.IsNear`, `GetEntityCoords` de l'objet) : équipement et véhicule pour `take` et `store`, joueur et équipement pour `push`, `unseat` et `bag*`, patient et équipement pour `stretcher` et `wheelchair`, zones de pharmacie et de morgue.
5. **Propriété** : seul le propriétaire range un équipement ou porte son sac. Un seul `pusher` par équipement, et un joueur ne pousse ou ne porte qu'une chose à la fois. Un seul équipement `roll` et un seul sac par secouriste.
6. **Patient** : il ne peut pas être à la fois assis, transporté et ensaché (`patient_busy`). Le fauteuil est réservé aux patients conscients, le brancard et la housse aux patients à terre. Un corps ensaché ne peut être ni soigné, ni réanimé, ni admis : il va seulement à la morgue.
7. **Durées** : `stretcher`, `wheelchair` et `bodybag` passent par `begin` / `finish`, avec les contrôles de temps, de cooldown et de `patient_busy` de la v1.
8. **Stock et objets** : on décrémente le stock seulement après un `Bridge.AddItem` réussi. Pas de prise si `Ems.ItemsRequired()` est faux. Le refill dépend de l'identifiant, pas de la source, donc une reconnexion ne le remet pas à zéro.
9. **Argent** : les prix viennent uniquement de `Config.Pharmacy.prices`. On débite avant de donner l'objet, et on rembourse si l'ajout échoue. La société n'est débitée qu'après vérification du solde. Cooldown d'1 s par achat.
10. **pma-voice** : le canal EMS est protégé côté serveur par `addChannelCheck` (EMS en service seulement). Le client ne fait que demander à le rejoindre.
11. **pop_death et pop_management** : appels sous `pcall`, seulement si la ressource tourne. pop_ems ne modifie jamais leurs fichiers. L'annexe 5.8 est une demande à l'équipe pop_death.
12. **Statebags v2** (`popEmsEquip`, `popEmsSeat`, `popEmsBagged`, `popEmsStatus`) : posés par le serveur, lus seulement pour l'affichage côté client.
13. **Nettoyage** : départ, fin de service et arrêt de la ressource ne laissent aucun prop fantôme, aucun patient attaché, aucun ped invisible.
14. **Logs** : `Ems.log(...)` uniquement (`Config.Debug`).

---

## 13. Vérification avant push

- `luacheck "resources/[pop]/pop_ems"` à 0/0, `luac5.4 -p` sur chaque `.lua`, `node --check web/script.js`.
- `lua5.4 tools/check-locales.lua "resources/[pop]/pop_ems"` doit afficher OK.
- resmon : hors service 0,00 ms. En service au repos 0,00 à 0,01 ms. En poussant un brancard, au plus 0,02 ms.
- Captures NUI en fr et en ar (RTL) : care, bag, pharmacy, radio, moniteur, barre de progression.
- Test en jeu sur ESX avec pop_death et ox_target, puis avec le prompt E (sans target) :
  1. Appel, puis brancard sorti, patient installé, poussé, chargé, ambulance, admission.
  2. Sortir le patient : il arrive sur le brancard.
  3. Fauteuil avec un patient conscient, puis le patient se lève avec G.
  4. Sac : porter, poser, ouvrir, prendre jusqu'à vide, puis refill refusé avant le délai.
  5. Radio : canal rejoint et quitté, statut vu par un 2e EMS, statut auto à la prise d'appel.
  6. Pharmacie : société, puis joueur, puis inventaire plein (remboursement).
  7. Housse, brancard, morgue, réapparition (avec et sans l'export pop_death).
  8. Déconnexion d'un EMS qui pousse un patient : brancard supprimé et patient posé au sol.
