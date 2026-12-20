# SPEC pop_license : auto-école et permis

Contrat commun des devs **Serveur**, **Client** et **NUI**. Les noms de ce document (fichiers, events, callbacks, clés, colonnes) sont **exacts** : on ne les change pas sans mettre ce fichier à jour.

Références : `docs/standard-international.md`, `docs/gabarit-pop.md`, `docs/direction-artistique.md` (Immersion), `templates/pop_base/README.md` (API `Bridge.*`, `Callback.*`, `L`, kit `Pop.*`), `templates/pop_base/web/kit/glass.css` (style « liquid glass »).

Nouveau script, version `1.0.0`. Aucune source payante tierce.

---

## 1. Description

Auto-école simple, sur n'importe quel serveur (ESX Legacy et ancien, QBCore, Qbox, standalone), en 5 langues (fr, en, es, de, ar).

1. **Auto-école** (`Config.School`) : un moniteur PNJ à l'accueil, blip sur la carte. Options du menu d'interaction (`Bridge.Target`, sinon prompt « [E] ») :
   - « Passer le code (prix) » si le code n'est pas acquis ;
   - « Permis voiture / moto / poids lourd (prix) » pour chaque permis non acquis, si le code est acquis ;
   - « Mes permis » (affiche sa carte).
2. **Théorie** : QCM en NUI. Le serveur tire `Config.Theory.Count` questions au hasard dans la liste, dans un ordre aléatoire. Réussi si `score >= Config.Theory.Pass`. Les textes des questions sont dans les locales (5 langues). Le serveur seul connaît les bonnes réponses.
3. **Pratique** : le serveur fait apparaître le véhicule de l'examen au point de départ ; le joueur y est placé (fondu noir 300 ms, pas de téléportation visible) ; il suit un parcours de checkpoints. Fautes relevées **par le serveur** :
   - **vitesse** : au-dessus de la limite du tronçon + tolérance pendant plus de `Config.Practical.SpeedGrace` secondes ;
   - **dégâts** : la carrosserie perd au moins `Config.Practical.DamageStep` points d'un coup (choc).
   Les feux tricolores ne sont **pas** contrôlés. Échec : trop de fautes, véhicule quitté trop longtemps, véhicule détruit, temps dépassé, abandon, déconnexion. Fin : retour à l'auto-école, le véhicule est rendu.
4. **Permis** : voiture (`car`), moto (`bike`), poids lourd (`truck`), plus le code (`theory`). Enregistrés dans la table `pop_license_licenses` (source de vérité) **et** dans le framework : ESX `user_licenses` (types `dmv`, `drive`, `drive_bike`, `drive_truck`, comme esx_dmvschool), QBCore / Qbox `metadata.licences` (`driver` pour la voiture).
5. **Police** : commande `Config.Police.Command` : contrôle des permis du joueur le plus proche (3 m), carte affichée sur le côté. Un agent de grade suffisant peut **retirer** un permis depuis la carte. Exports pour pop_police et l'application Police de POP Tab.
6. **Mes permis** : commande `Config.ShowCommand` ou option de l'auto-école : sa propre carte, 8 s.

Hors champ : points de permis, permis bateau / avion, feux tricolores, examen de nuit, objet « carte de permis » (pop_idcard pourra s'en charger plus tard).

---

## 2. Arborescence

```
pop_license/
  fxmanifest.lua          name 'pop_license', author 'KL', lua54 'yes', dependency 'oxmysql', version '1.0.0' en dernier
  config.lua              réglages communs POP + réglages du script (section 8)
  locales/fr.lua en.lua es.lua de.lua ar.lua     mêmes clés ; ar : _rtl = true
  bridge/client.lua       copie exacte de templates/pop_base
  bridge/server.lua       copie exacte
  shared/locale.lua       copie exacte
  shared/callback.lua     copie exacte
  client/main.lua         blip, PNJ moniteur (créé à l'approche), options, commandes, cache « mes permis »
  client/theory.lua       QCM : ouverture NUI, envoi des réponses
  client/exam.lua         pratique : entrée dans le véhicule, checkpoints et blip, HUD, fin d'examen
  client/card.lua         carte de permis (soi, police), joueur le plus proche, retrait
  server/common.lua       table License = {} : notify, paiement, cooldowns, logs, types
  server/database.lua     CREATE TABLE, lecture / écriture des permis, cache
  server/framework.lua    synchronisation ESX user_licenses et QB/Qbox metadata.licences (framework direct)
  server/theory.lua       tirage, correction
  server/exam.lua         examens pratiques : véhicule, boucle de contrôle, fautes, fin
  server/police.lua       contrôle et retrait
  server/exports.lua      exports publics
  web/index.html          kit/pop.css, glass.css, style.css, kit/pop.js, script.js ; #theory, #exam, #card
  web/glass.css           copie de templates/pop_base/web/kit/glass.css + sélecteurs du script
  web/style.css
  web/script.js
  web/kit/pop.js          copie exacte
  web/kit/pop.css         copie exacte
  install/sql.sql         même CREATE TABLE que server/database.lua
  install/esx_licenses.sql  INSERT IGNORE des types dans la table ESX `licenses`
  README.md               en + fr : installation en 3 étapes, config, exports, events, intégration police
```
Pas d'objet d'inventaire : pas de `items_*`. Moins de 600 lignes par fichier.

Manifeste (ordre imposé) :
```lua
shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/main.lua', 'client/theory.lua', 'client/exam.lua', 'client/card.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'server/common.lua', 'server/database.lua',
                 'server/framework.lua', 'server/theory.lua', 'server/exam.lua', 'server/police.lua', 'server/exports.lua' }
ui_page 'web/index.html'
files { 'web/index.html', 'web/**' }
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
dependency 'oxmysql'
```
Aucune autre dépendance. OneSync obligatoire (déjà le cas sur la base) : le serveur crée et surveille le véhicule.

---

## 3. Events

Les actions client → serveur passent toutes par des **callbacks** (section 4). Aucun `RegisterNetEvent` serveur.

| Nom | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_license:client:checkpoint` | serveur → client (net) | `index` (int, prochain checkpoint, 1-based), `total` (int), `coords` (`{ x, y, z }`), `limit` (int, limite du tronçon dans `Config.SpeedUnit`) | Prochain checkpoint. Le client remplace le checkpoint natif et le blip, met à jour le HUD. La fin passe toujours par `examEnd`. |
| `pop_license:client:fault` | serveur → client (net) | `kind` (`'speed'`\|`'damage'`), `faults` (int), `max` (int) | Faute relevée : HUD (compteur qui clignote), son court, notification `fault_speed` / `fault_damage`. |
| `pop_license:client:warn` | serveur → client (net) | `key` (`'warn_return'`), `seconds` (int) | Le joueur n'est plus au volant : notification `L(key, seconds)`. |
| `pop_license:client:examEnd` | serveur → client (net) | `passed` (bool), `reason` (clé de locale), `licType` (string) | Fin de l'examen : le client retire checkpoint, blip et HUD, fait sortir le joueur du véhicule (`TaskLeaveVehicle`, flag 0), notifie (`exam_passed` avec `L('lic_' .. licType)`, sinon `L(reason)`). |
| `pop_license:client:refresh` | serveur → client (net) | `licenses` (table, format §4.3) | Permis du joueur changés (obtention, retrait par la police, export) : cache client remplacé. |
| `pop_license:server:granted` | serveur local (`TriggerEvent`) | `src`, `licType` | Pour les logs et d'autres scripts. `AddEventHandler` seulement. |
| `pop_license:server:revoked` | serveur local | `identifier`, `licType`, `bySrc` (number \| nil) | Idem. |
| `pop_license:server:examFinished` | serveur local | `src`, `licType`, `passed`, `faults` (int), `reason` | Idem (théorie : `licType = 'theory'`, `faults` = nombre d'erreurs). |

---

## 4. Callbacks (`shared/callback.lua`)

Règle commune : `Bridge.GetPlayer(src)` et `Bridge.GetIdentifier(src)` non nil, types des arguments, puis contrôles métier. Refus : `false, '<clé>'` (+ table d'arguments en 3e valeur si la clé a des `%s`). Le client notifie `L(err, table.unpack(args or {}))`.

### 4.1 Client → serveur
| Nom | Paramètres | Retour | Contrôles serveur |
|---|---|---|---|
| `pop_license:getMine` | aucun | `licenses` (§4.3) | Joueur chargé. |
| `pop_license:startTheory` | aucun | `true, { token, questions, timeLimit }` \| `false, err` | Près de l'accueil (`Bridge.IsNear(src, Config.School.Ped.xyz, Config.UseDistance)`), pas mort (`Bridge.IsDead`), code non acquis (`already_have`), aucun examen en cours (`exam_running`), pas de cooldown (`retry_wait`, arg `{ minutes }`), paiement `Config.Theory.Price` (§10.3). Tire `Count` questions au hasard dans `Config.Theory.Questions`, mélange l'ordre. Garde `License.Theory[src] = { token, ids, startedAt = os.time() }`. `token` : chaîne aléatoire de 16 caractères. `questions` : `{ { id = 'q04', answers = 3 }, ... }` (**sans** la bonne réponse). |
| `pop_license:submitTheory` | `token` (string), `answers` (table `{ [i] = n }`, i = rang de la question, n = 1..answers) | `true, { passed, score, total, pass }` \| `false, err` | `License.Theory[src]` existe et `token` égal (`session_expired`) ; temps écoulé `>= Count * 2` s et `<= TimeLimit + 10` s, sinon échec `fail_time` (renvoyé comme `true, { passed = false, ... }` + notification). Correction serveur. Supprime `License.Theory[src]` dans tous les cas. Réussi → `License.Grant(src, 'theory')`. Raté → cooldown. |
| `pop_license:startPractical` | `licType` (`'car'`\|`'bike'`\|`'truck'`) | `true, { netId, total, first, limit, timeLimit, maxFaults }` \| `false, err` | Type dans `Config.Licenses` ; près de l'accueil ; pas mort ; code acquis (`need_theory`) ; permis non acquis (`already_have`) ; aucun examen en cours (`exam_running`) ; pas de cooldown ; point de départ libre (aucun véhicule à moins de 4 m de `Config.School.Spawn`, parcours de `GetAllVehicles()`) sinon `spawn_busy` ; examens simultanés `< Config.Practical.MaxConcurrent` sinon `busy`. Paiement `Config.Licenses[licType].price`. Création du véhicule (§10.4). Échec de création → remboursement, `error`. `first` = coords `{ x, y, z }` du checkpoint 1, `limit` = sa limite. |
| `pop_license:abandon` | aucun | `true` | Examen pratique en cours → fin `fail_abandon` (pas de remboursement). Sinon `true` sans effet. |
| `pop_license:inspect` | `target` (int, ID serveur) | `true, card` \| `false, err` | Agent : `Bridge.HasJob(src, Config.Police.Jobs)` (`wrong_job`) ; en service (`Bridge.GetJob(src).onDuty`, contrôle ignoré en standalone) ; `target ~= src` ; joueur cible chargé ; `Bridge.IsNear(src, Bridge.GetCoords(target), Config.Police.Distance + 1.0)` (`too_far`). `card` : §4.4 avec `canRevoke = Bridge.HasJob(src, Config.Police.RevokeJobs)`. Log `log_inspect`. |
| `pop_license:revoke` | `target` (int), `licType` (string) | `true, card` \| `false, err` | Mêmes contrôles que `inspect` + `Bridge.HasJob(src, Config.Police.RevokeJobs)` (`no_permission`). `licType` dans `Config.Licenses` (jamais `'theory'`, sinon `error`). Permis valide (`not_found`). `License.Revoke(identifier, licType, src)`. Un permis retiré se repasse après `Config.RetryDelay`. |
| `pop_license:showOwn` | aucun | `true, card` | Sa propre carte (`canRevoke = false`, `target = nil`). |

### 4.2 Serveur → client
Aucun callback serveur → client. Le joueur le plus proche est calculé **localement** par `nearestPlayer()` dans `client/card.lua` (`GetActivePlayers()`, sans soi, distance <= `Config.Police.Distance`, le plus proche), puis le client appelle `pop_license:inspect(GetPlayerServerId(player))`. Le serveur revérifie la distance.

### 4.3 Liste des permis (`licenses`)
```lua
{ theory = { status = 'valid', issuedAt = 1795000000 },
  car    = { status = 'revoked', issuedAt = 1795000000, revokedAt = 1795100000 } }
```
Un type absent = jamais obtenu. `status` : `'valid'` \| `'revoked'`.

### 4.4 Carte (`card`)
```lua
{ name = 'John Doe', licenses = { ...§4.3... }, canRevoke = true, target = 12 }
```
`target` vaut nil pour sa propre carte. Aucun identifier envoyé.

### 4.5 Déroulés client
- **Accueil** : PNJ créé localement quand le joueur est à moins de 60 m (boucle 1000 ms, 2000 ms au-delà de 200 m), supprimé au-delà de 80 m ; `FreezeEntityPosition`, invincible, `SetBlockingOfNonTemporaryEvents`, scénario `WORLD_HUMAN_CLIPBOARD`. Options par `Bridge.Target.AddLocalEntity(ped, options)`, `canInteract` selon le cache `licenses` (affichage seulement) :
  - `opt_theory` (label avec prix) → `startTheory` → NUI `theory` + `SetNuiFocus(true, true)` ;
  - `opt_practical_<licType>` pour chaque type de `Config.Licenses` → `startPractical(licType)` ;
  - `opt_my_licenses` → `showOwn` → NUI `card`.
- **Théorie** : réponses envoyées par NUI `theorySubmit` → `submitTheory` → NUI `theoryResult`. Fermeture avant la fin (Échap) : la NUI envoie d'abord `theorySubmit` avec les réponses données (les autres comptent fausses). Après le résultat : bouton `close`.
- **Pratique** : réponse de `startPractical` → `DoScreenFadeOut(300)` → attente de `NetworkDoesNetworkIdExist(netId)` (5 s max) → `TaskWarpPedIntoVehicle(ped, veh, -1)` → `SetVehicleEngineOn(veh, true, true, false)`, `SetVehicleFuelLevel(veh, 100.0)` → `DoScreenFadeIn(300)` → notification `exam_started` → checkpoint natif `CreateCheckpoint` (type 47, rayon `Config.Practical.Radius`, couleur `#5695C8` alpha 160) + blip avec route GPS (`SetBlipRoute`). HUD NUI `exam`. Pendant l'examen seulement : boucle 250 ms qui envoie la vitesse au HUD (`GetEntitySpeed` × 3,6 ou × 2,236936 selon `Config.SpeedUnit`). Abandon : commande `Config.AbandonCommand` → `pop_license:abandon`.
- **Police** : commande `Config.Police.Command` (enregistrée seulement si différente de `false`, aide `cmd_police_help` via `TriggerEvent('chat:addSuggestion', ...)`) → `nearestPlayer()` → `nil` : notification `no_player_near` ; sinon `inspect` → NUI `card`. Si `canRevoke` : `SetNuiFocus(true, true)` pour les boutons `revoke` ; sinon pas de focus, carte masquée après 8 s.
- **Mes permis** : commande `Config.ShowCommand` → `showOwn` → NUI `card` sans focus, 8 s.

---

## 5. Messages NUI

### 5.1 Style : « liquid glass » POP
`web/glass.css` (copie du kit) : verre clair avec reflets (`--glass-bg`), bord blanc 22 %, liseré lumineux en haut, coins **22 px**, champs **14 px**, boutons en **pilule**, police **Outfit** (Google Fonts, même lien que `pop_barber/web/index.html`) avec secours `'Outfit', 'Segoe UI', Tahoma, sans-serif`, accent **#5695C8**. Pas de rose, pas d'ombre colorée, fondu 150 ms. Icônes SVG inline. RTL : positions miroir (`dir="rtl"` posé par le kit), à vérifier en ar.

- **Théorie** (`#theory`, focus) : panneau 520 px, à droite (48 px du bord), centré verticalement. En-tête `theory_title` + barre de progression fine (accent) + `theory_progress` + minuteur. Corps : texte de la question `Pop.t(id)`, réponses en pilules larges `Pop.t(id + '_a' + n)`, une seule choisie (bord accent). Boutons `previous` / `next`, puis `theory_submit` à la dernière. Résultat (`theoryResult`) : grand score, `theory_passed` ou `theory_failed`, bouton `close`. Aucune bonne réponse affichée.
- **HUD d'examen** (`#exam`, sans focus) : petite carte 260 px en haut à droite (haut gauche en RTL), 24 px du bord. Lignes : `label`, `exam_checkpoint`, `exam_faults` (accent si > 0), limite dans un rond façon panneau (chiffre `limit`, unité `unit_kmh` ou `unit_mph`), vitesse actuelle (blanc ; rouge doux `#e5484d` si > limite), `exam_time` avec minuteur. Disparaît à `examEnd`.
- **Carte** (`#card`) : format carte 360 × 220 px (verre), bord droit, centrée verticalement. Titre `card_title`, nom, une ligne par type `theory`, `car`, `bike`, `truck` : icône, `lic_<type>`, état `status_valid` (pastille accent), `status_revoked` (pastille blanc 40 %, barré) ou `status_none`, date `toLocaleDateString(Pop.t('date_locale'))`. Si `canRevoke` : bouton pilule `revoke` sur chaque ligne valide sauf `theory`, confirmation dans la carte (`revoke_confirm`), bouton `close`.

### 5.2 Lua → JS (`SendNUIMessage`)
```json
{ "action": "theory", "show": true, "token": "a1b2c3d4e5f6g7h8", "timeLimit": 300,
  "questions": [ { "id": "q04", "answers": 3 }, { "id": "q11", "answers": 3 } ] }
{ "action": "theoryResult", "passed": true, "score": 9, "total": 10, "pass": 8 }
{ "action": "theory", "show": false }
{ "action": "exam", "show": true, "label": "Permis voiture", "index": 1, "total": 12, "faults": 0, "maxFaults": 5,
  "limit": 50, "unit": "kmh", "timeLeft": 600 }
{ "action": "exam", "index": 2, "limit": 80 }
{ "action": "exam", "faults": 1, "flash": true }
{ "action": "exam", "speed": 57 }
{ "action": "exam", "show": false }
{ "action": "card", "show": true, "name": "John Doe", "canRevoke": false, "target": null, "duration": 8000,
  "licenses": { "theory": { "status": "valid", "issuedAt": 1795000000 }, "car": { "status": "valid", "issuedAt": 1795000000 } } }
{ "action": "card", "show": false }
{ "action": "sound", "name": "fault", "volume": 0.2 }
```
`exam` sans `show` : mise à jour partielle (seules les clés présentes changent). `label` = `L('lic_' .. licType)` calculé par le client. Le minuteur `timeLeft` est décompté par la NUI. `duration` absent ou 0 : la carte reste jusqu'à `close`. Sons générés par Web Audio (bip court), pas de fichier ; `volume <= 0` : rien.

### 5.3 JS → Lua (`RegisterNUICallback`, dans `client/theory.lua` et `client/card.lua`)
| Callback NUI | Corps JSON | Réponse | Effet Lua |
|---|---|---|---|
| `theorySubmit` | `{ "token": "...", "answers": { "1": 2, "2": 1 } }` | `{ "ok": true, "result": { "passed": true, "score": 9, "total": 10, "pass": 8 } }` \| `{ "ok": false, "error": "cle" }` | Clés converties en entiers par le Lua avant `submitTheory`. |
| `revoke` | `{ "target": 12, "licType": "car" }` | `{ "ok": true, "card": {...} }` \| `{ "ok": false, "error": "cle" }` | `pop_license:revoke`, notification `revoked_ok` ou erreur. |

`close` est enregistré par le bridge : **ne pas** le réenregistrer. `Bridge.OnUiClose` masque `#theory` et `#card`.

---

## 6. Exports publics (`server/exports.lua`)

| Export | Retour | Rôle |
|---|---|---|
| `HasLicense(srcOrIdentifier, licType)` | bool | Permis valide. `srcOrIdentifier` : source en ligne (number) ou identifier (string). |
| `GetLicenses(srcOrIdentifier)` | table §4.3 | Pour pop_police (vérification d'identité) et l'application Police de POP Tab. |
| `GrantLicense(src, licType)` | bool | Donne un permis (admin, script tiers). `licType` dans `theory`, `car`, `bike`, `truck`. |
| `RevokeLicense(srcOrIdentifier, licType, bySrc?)` | bool | Retire un permis (tribunal, MDT). |

Exports serveur : un client ne peut pas les appeler. Export client `HasLicense(licType)` : lit le cache local (affichage seulement, par exemple une concession qui grise un bouton ; le serveur de cette concession revérifie avec l'export serveur).

Intégrations (tâches à part, hors de ce script) : pop_police `act:identity` ajoute `licenses = exports.pop_license:GetLicenses(target)` si pop_license est lancé ; même chose dans le dossier citoyen de POP Tab.

---

## 7. Schéma SQL

```sql
CREATE TABLE IF NOT EXISTS `pop_license_licenses` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `identifier` VARCHAR(64)  NOT NULL,                 -- Bridge.GetIdentifier
    `type`       VARCHAR(16)  NOT NULL,                 -- 'theory' | 'car' | 'bike' | 'truck'
    `status`     VARCHAR(8)   NOT NULL DEFAULT 'valid', -- 'valid' | 'revoked'
    `issued_at`  INT UNSIGNED NOT NULL,                 -- os.time()
    `revoked_at` INT UNSIGNED NULL DEFAULT NULL,
    `revoked_by` VARCHAR(64)  NULL DEFAULT NULL,        -- nom de l'agent (pas d'identifier)
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_identifier_type` (`identifier`, `type`)
);
```
Obtention : `INSERT ... ON DUPLICATE KEY UPDATE status = 'valid', issued_at = VALUES(issued_at), revoked_at = NULL, revoked_by = NULL`. Retrait : `UPDATE ... SET status = 'revoked', revoked_at = ?, revoked_by = ? WHERE identifier = ? AND type = ? AND status = 'valid'`.

Cache serveur : `License.Cache[identifier]` rempli à `Bridge.OnPlayerLoaded`, vidé à `OnPlayerUnloaded` / `OnPlayerDropped`. Joueur hors ligne (export par identifier) : requête directe.

`install/esx_licenses.sql` (ESX seulement, facultatif, libellés pour esx_license) :
```sql
INSERT IGNORE INTO `licenses` (`type`, `label`) VALUES
  ('dmv', 'Code de la route'), ('drive', 'Permis de conduire'),
  ('drive_bike', 'Permis moto'), ('drive_truck', 'Permis poids lourd');
```

### Synchronisation framework (`server/framework.lua`, framework direct, chaque appel sous `pcall`)
Clés lues dans `Config.Licenses[type].esx` / `.qb` et `Config.Theory.esx` / `.qb`. Clé `nil` = rien à écrire dans ce framework.

| Framework | Donner | Retirer | Lire (import) |
|---|---|---|---|
| ESX | `esx_license` lancé : `TriggerEvent('esx_license:addLicense', src, key, cb)` ; sinon `INSERT INTO user_licenses (type, owner) SELECT ?, ? FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM user_licenses WHERE type = ? AND owner = ?)` | `DELETE FROM user_licenses WHERE type = ? AND owner = ?` | `SELECT type FROM user_licenses WHERE owner = ?` |
| QBCore | `Player.Functions.SetMetaData('licences', t)` avec `t[key] = true` (copie de `PlayerData.metadata.licences`) | idem avec `t[key] = false` | `PlayerData.metadata.licences` |
| Qbox | `exports.qbx_core:GetPlayer(src).Functions.SetMetaData('licences', t)` | idem | idem |
| standalone | rien | rien | rien |

**Import au chargement** (aucune perte pour un serveur qui avait esx_dmvschool ou des permis QB) : à `Bridge.OnPlayerLoaded`, pour chaque type dont la clé framework est présente chez le joueur (`true` pour QB) et absent de `pop_license_licenses` → insertion `valid` (`issued_at = os.time()`). Un permis `revoked` dans notre table et présent dans le framework → retiré du framework (notre table fait foi). Hors ligne : synchronisation au prochain chargement.

---

## 8. `config.lua`

```lua
Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'            -- fr, en, es, de, ar (missing key falls back to en)
Config.Debug = false
Config.Framework = 'auto'       -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'
Config.Target    = 'auto'       -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'
Config.AccentColor = '#5695C8'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_license
------------------------------------------------------------------------
Config.Currency = '$'
Config.SpeedUnit = 'kmh'        -- 'kmh' | 'mph' (route limits below use this unit)
Config.UseDistance = 3.0
Config.RetryDelay = 10          -- minutes before retrying a failed or revoked license (délai)

-- Driving school (auto-école). Coordinates to check in game (à vérifier en jeu).
Config.School = {
    Label = 'Auto-école',
    Blip  = { coords = vector3(239.5, -1381.0, 33.7), sprite = 408, color = 3, scale = 0.7 },
    Ped   = vector4(239.5, -1381.0, 32.7, 140.0),
    PedModel = 'a_m_y_business_02',
    Spawn = vector4(249.4, -1407.2, 30.4, 317.0), -- exam vehicle (véhicule d'examen)
}

-- Theory (code). Question texts are in locales: '<id>' and '<id>_a<n>'.
Config.Theory = {
    Price = 200,
    Count = 10,          -- questions per exam
    Pass = 8,            -- minimum score
    TimeLimit = 300,     -- seconds
    esx = 'dmv', qb = nil,
    Questions = {
        { id = 'q01', answers = 3, correct = 2 },
        { id = 'q02', answers = 3, correct = 1 },
        { id = 'q03', answers = 3, correct = 3 },
        { id = 'q04', answers = 3, correct = 1 },
        { id = 'q05', answers = 3, correct = 2 },
        { id = 'q06', answers = 3, correct = 3 },
        { id = 'q07', answers = 3, correct = 1 },
        { id = 'q08', answers = 3, correct = 2 },
        { id = 'q09', answers = 3, correct = 3 },
        { id = 'q10', answers = 3, correct = 1 },
        { id = 'q11', answers = 3, correct = 2 },
        { id = 'q12', answers = 3, correct = 3 },
        { id = 'q13', answers = 3, correct = 1 },
        { id = 'q14', answers = 3, correct = 2 },
        { id = 'q15', answers = 3, correct = 3 },
    },
}

-- Licenses (permis). model / type: exam vehicle ('automobile' | 'bike'). esx / qb: framework keys.
Config.Licenses = {
    car   = { price = 500,  model = 'blista', type = 'automobile', route = 'city',    esx = 'drive',       qb = 'driver' },
    bike  = { price = 400,  model = 'faggio', type = 'bike',       route = 'city',    esx = 'drive_bike',  qb = nil },
    truck = { price = 1200, model = 'mule',   type = 'automobile', route = 'highway', esx = 'drive_truck', qb = nil },
}

-- Practical exam (pratique).
Config.Practical = {
    MaxFaults = 5,
    SpeedTolerance = 10,    -- above the limit before it counts (tolérance)
    SpeedGrace = 2,         -- seconds over the limit before a fault
    FaultCooldown = 5,      -- seconds between two faults of the same kind
    DamageStep = 25.0,      -- body health lost in one hit = 1 fault (scale 0 to 1000)
    LeaveTimeout = 20,      -- seconds out of the vehicle before failing
    TimeLimit = 600,        -- seconds for the whole route
    Radius = 6.0,           -- checkpoint radius (m)
    Plate = 'POPEXAM',      -- 8 characters max
    MaxConcurrent = 4,      -- exams at the same time on the server
}

-- Routes: limit = speed limit (Config.SpeedUnit) on the way to this checkpoint.
-- The last checkpoint must be back at the school. Coordinates to check in game.
Config.Routes = {
    city = {
        { coords = vector3(255.1, -1400.7, 30.5),  limit = 50 },
        { coords = vector3(271.9, -1370.6, 31.9),  limit = 50 },
        { coords = vector3(234.9, -1345.4, 30.5),  limit = 50 },
        { coords = vector3(217.8, -1410.5, 29.3),  limit = 50 },
        { coords = vector3(178.6, -1401.8, 28.7),  limit = 50 },
        { coords = vector3(113.2, -1365.3, 28.7),  limit = 50 },
        { coords = vector3(-73.5, -1364.3, 28.8),  limit = 80 },
        { coords = vector3(-355.1, -1420.3, 28.9), limit = 80 },
        { coords = vector3(-439.1, -1417.1, 28.7), limit = 50 },
        { coords = vector3(-453.8, -1444.7, 28.7), limit = 50 },
        { coords = vector3(-463.2, -1592.2, 38.5), limit = 80 },
        { coords = vector3(235.3, -1398.3, 29.9),  limit = 50 },
    },
    highway = {
        -- same start and finish as city ; motorway section to capture in game (à relever en jeu)
    },
}

-- Police : check and revoke.
Config.Police = {
    Command = 'permis',                       -- false = no command (pop_police / POP Tab only)
    Jobs = { 'police', 'sheriff' },
    RevokeJobs = { police = 2, sheriff = 2 }, -- min grade to revoke
    Distance = 3.0,
}
Config.ShowCommand = 'mespermis'              -- false = no command
Config.AbandonCommand = 'abandonexam'
```
Points à remplir en jeu : coordonnées de l'auto-école (positions courantes d'esx_dmvschool reprises à titre provisoire) et parcours `highway`. Règle serveur : `Config.Routes[route]` s'il a au moins 2 points, sinon `Config.Routes.city`. Avec `Config.Debug = true` seulement, la commande `/pop_license_pos` (admin, `Bridge.IsAdmin`) affiche la position en `vector3(...)` dans la console F8 pour remplir les parcours.

---

## 9. Clés de traduction

Fichiers `locales/fr.lua`, `en.lua`, `es.lua`, `de.lua`, `ar.lua` : **mêmes clés**, `Locales.ar._rtl = true`. Clés communes du kit en tête (`cancel`, `confirm`, `close`, `interact`, `progress_cancelled`, `no_permission`, `wrong_job`, `too_far`, `not_enough_money`, `missing_item`, `inventory_full`, `cooldown`, `busy`, `error`). Tutoiement en fr, pas de tiret long, mêmes `%s` dans le même ordre. Les devs écrivent es, de, ar à partir de en.

### 9.1 Interface et messages
| Clé | fr | en |
|---|---|---|
| `date_locale` | `fr-FR` | `en-US` |
| `unit_kmh` | km/h | km/h |
| `unit_mph` | mph | mph |
| `opt_theory` | Passer le code (%s) | Take the theory test (%s) |
| `opt_practical_car` | Permis voiture (%s) | Car license test (%s) |
| `opt_practical_bike` | Permis moto (%s) | Motorcycle license test (%s) |
| `opt_practical_truck` | Permis poids lourd (%s) | Truck license test (%s) |
| `opt_my_licenses` | Mes permis | My licenses |
| `lic_theory` | Code de la route | Theory test |
| `lic_car` | Permis voiture | Car license |
| `lic_bike` | Permis moto | Motorcycle license |
| `lic_truck` | Permis poids lourd | Truck license |
| `status_valid` | Valide | Valid |
| `status_revoked` | Retiré | Revoked |
| `status_none` | Non obtenu | Not obtained |
| `card_title` | Permis de conduire | Driving license |
| `revoke` | Retirer | Revoke |
| `revoke_confirm` | Retirer : %s ? | Revoke: %s? |
| `revoked_ok` | Permis retiré. | License revoked. |
| `revoked_you` | Un agent t'a retiré : %s. | An officer revoked your %s. |
| `theory_title` | Code de la route | Theory test |
| `theory_progress` | Question %s / %s | Question %s / %s |
| `previous` | Précédente | Previous |
| `next` | Suivante | Next |
| `theory_submit` | Terminer | Finish |
| `theory_passed` | Réussi : %s / %s. Tu peux passer la pratique. | Passed: %s / %s. You can take the driving test. |
| `theory_failed` | Raté : %s / %s (il faut %s). | Failed: %s / %s (%s needed). |
| `exam_checkpoint` | Point %s / %s | Checkpoint %s / %s |
| `exam_faults` | Fautes %s / %s | Faults %s / %s |
| `exam_time` | Temps restant | Time left |
| `exam_started` | Suis les points. Respecte les limites et ne casse pas le véhicule. | Follow the checkpoints. Respect the limits and don't damage the vehicle. |
| `fault_speed` | Faute : excès de vitesse. | Fault: speeding. |
| `fault_damage` | Faute : choc avec le véhicule. | Fault: vehicle damaged. |
| `warn_return` | Remonte dans le véhicule (%s s). | Get back in the vehicle (%s s). |
| `exam_passed` | Bravo, tu as obtenu : %s. | Well done, you got your %s. |
| `fail_faults` | Examen raté : trop de fautes. | Test failed: too many faults. |
| `fail_left_vehicle` | Examen raté : tu as quitté le véhicule. | Test failed: you left the vehicle. |
| `fail_vehicle_destroyed` | Examen raté : véhicule détruit. | Test failed: vehicle destroyed. |
| `fail_time` | Examen raté : temps dépassé. | Test failed: out of time. |
| `fail_abandon` | Examen abandonné. | Test abandoned. |
| `already_have` | Tu as déjà ce permis. | You already have this license. |
| `need_theory` | Il te faut d'abord le code. | You need the theory test first. |
| `exam_running` | Un examen est déjà en cours. | A test is already running. |
| `retry_wait` | Tu pourras repasser l'examen dans %s min. | You can retake the test in %s min. |
| `spawn_busy` | La place de départ est occupée. | The starting spot is taken. |
| `paid` | Tu as payé %s. | You paid %s. |
| `no_player_near` | Personne à proximité. | Nobody nearby. |
| `not_found` | Aucun permis valide de ce type. | No valid license of this type. |
| `session_expired` | Examen expiré. | Test expired. |
| `cmd_police_help` | Contrôler les permis de la personne la plus proche | Check the licenses of the nearest person |
| `cmd_show_help` | Voir mes permis | Show my licenses |
| `cmd_abandon_help` | Abandonner l'examen en cours | Abandon the current test |
| `log_granted` | Permis obtenu | License obtained |
| `log_revoked` | Permis retiré | License revoked |
| `log_failed` | Examen raté | Test failed |
| `log_inspect` | Contrôle de permis | License check |
| `log_type` | Permis | License |
| `log_reason` | Motif | Reason |
| `log_officer` | Agent | Officer |

### 9.2 Questions (`qNN`, `qNN_a1`, `qNN_a2`, `qNN_a3`), circulation à droite
Bonnes réponses dans `Config.Theory.Questions` (`correct`). Traduire **sans changer l'ordre** des réponses. Format du tableau : texte de `qNN`, puis `_a1`, `_a2`, `_a3`, séparés par « / ».

| Clé | fr | Bonne |
|---|---|---|
| `q01` | Le feu passe à l'orange fixe. Que fais-tu ? / J'accélère pour passer. / Je m'arrête, sauf si c'est dangereux. / Je klaxonne. | 2 |
| `q02` | Un piéton s'engage sur un passage piéton. / Je le laisse passer. / Je passe avant lui. / Je fais un appel de phares. | 1 |
| `q03` | Une ambulance arrive derrière toi, sirène allumée. / Je freine fort sur place. / J'accélère devant elle. / Je me range sur le côté pour la laisser passer. | 3 |
| `q04` | À un panneau STOP, la voie est libre. / Je marque un arrêt complet. / Je ralentis sans m'arrêter. / Je passe sans ralentir. | 1 |
| `q05` | Qui doit porter la ceinture ? / Seulement le conducteur. / Tous les occupants. / Personne en ville. | 2 |
| `q06` | Le téléphone en main au volant est : / Autorisé à l'arrêt au feu. / Autorisé en ville. / Interdit. | 3 |
| `q07` | Tu as bu de l'alcool. / Je ne conduis pas. / Je conduis doucement. / Je conduis avec les feux allumés. | 1 |
| `q08` | Pour dépasser un véhicule : / Je passe par la droite. / Je vérifie, je mets le clignotant et je passe par la gauche. / Je klaxonne et je colle. | 2 |
| `q09` | La distance minimale avec le véhicule de devant : / Une demi-seconde. / Une seconde. / Au moins deux secondes. | 3 |
| `q10` | Sous la pluie : / Je ralentis et j'augmente les distances. / Je garde la même vitesse. / J'allume les feux de détresse. | 1 |
| `q11` | Une ligne continue au sol : / Je peux la franchir pour dépasser. / Je ne la franchis pas. / Je la franchis la nuit seulement. | 2 |
| `q12` | La nuit, en ville : / Je roule sans feux. / J'utilise les feux de route. / J'allume les feux de croisement. | 3 |
| `q13` | Un policier te fait signe de t'arrêter. / Je m'arrête sur le côté dès que possible. / Je continue. / Je m'arrête au milieu de la voie. | 1 |
| `q14` | Sur l'autoroute, tu roules : / Sur la voie de gauche. / Sur la voie libre la plus à droite. / Sur la bande d'arrêt d'urgence. | 2 |
| `q15` | Tu vois un accident avec un blessé. / Je passe sans m'arrêter. / Je déplace tout de suite le blessé. / Je protège la zone, j'appelle les secours et j'aide si je peux. | 3 |

---

## 10. Règles de sécurité (serveur seul juge)

### 10.1 Entrées
- `licType` : clé de `Config.Licenses` (ou `'theory'` pour les exports). `target` : entier, joueur chargé, différent de `src`.
- `token` : string de 16 caractères égale à celle du serveur. `answers` : table, au plus `Count` entrées, clés entières 1..Count, valeurs entières 1..`answers` de la question ; le reste est ignoré (compte faux).
- Commandes : aucun argument lu ; la cible vient du client mais la distance est revérifiée par le serveur.

### 10.2 Examens
- Un seul examen (théorie ou pratique) par joueur : `License.Busy[src]`.
- Le serveur seul tire les questions, connaît les bonnes réponses et corrige. Temps minimum `Count * 2` s (pas de réponse instantanée par script).
- Cooldown après échec ou retrait (`Config.RetryDelay` minutes), par identifier et par type, en mémoire (`License.Cooldowns`) ; perdu au redémarrage (accepté).
- Aucun permis n'est donné sur parole du client : `License.Grant` n'est appelée que par la correction serveur, la boucle d'examen serveur ou un export serveur.

### 10.3 Paiement
`License.Pay(src, price)` : standalone → gratuit (aucun argent fiable). Sinon `Bridge.GetMoney(src, 'cash') >= price` → `Bridge.RemoveMoney(src, 'cash', price)`, sinon compte `bank`, sinon `not_enough_money`. Notification `paid`. Remboursement (`Bridge.AddMoney` sur le même compte) seulement si le serveur échoue à créer l'examen.

### 10.4 Véhicule et boucle de contrôle (`server/exam.lua`)
- Création : `CreateVehicleServerSetter(joaat(model), type, x, y, z, h)` ; attente de `DoesEntityExist` (3 s max, sinon échec et remboursement) ; `SetVehicleNumberPlateText(veh, Config.Practical.Plate)` ; `Entity(veh).state:set('fuel', 100.0, true)` ; `SetEntityRoutingBucket(veh, GetPlayerRoutingBucket(src))`. `License.Exams[src] = { licType, veh, netId, route, index = 1, faults = 0, startedAt, overSince, lastFault = { speed = 0, damage = 0 }, lastBody, outSince }`.
- **Une seule** boucle serveur, créée au premier examen, arrêtée quand `License.Exams` est vide, `Wait(500)`. Pour chaque examen :
  - véhicule absent (`not DoesEntityExist`) ou `GetVehicleEngineHealth(veh) <= 0` → `fail_vehicle_destroyed` ;
  - `os.time() - startedAt > Config.Practical.TimeLimit` → `fail_time` ;
  - conducteur : `GetPedInVehicleSeat(veh, -1) == GetPlayerPed(src)` ; sinon `outSince` démarre (10 s de grâce au départ, le temps du fondu) → `pop_license:client:warn` toutes les 5 s → au-delà de `LeaveTimeout` → `fail_left_vehicle` ;
  - vitesse : `#GetEntityVelocity(veh)` × 3,6 (kmh) ou × 2,236936 (mph) ; au-dessus de `limit + SpeedTolerance` depuis plus de `SpeedGrace` s, et `FaultCooldown` écoulé → faute `speed` ;
  - dégâts : `GetVehicleBodyHealth(veh)` ; baisse `>= DamageStep` depuis la lecture précédente et `FaultCooldown` écoulé → faute `damage` ; `lastBody` mis à jour à chaque lecture ;
  - fautes `>= MaxFaults` → `fail_faults` ;
  - checkpoint : distance véhicule ↔ checkpoint courant `<= Radius + 2.0` → `index + 1` → `pop_license:client:checkpoint` ; au dernier : réussite.
- Fin (`License.EndExam(src, passed, reason)`) : `examEnd` au client, suppression du véhicule après 3 s (`DeleteEntity` si `DoesEntityExist`), `License.Exams[src] = nil`, cooldown si échec, `License.Grant` si réussite, event `examFinished`, log.
- Déconnexion ou unload pendant l'examen : véhicule supprimé tout de suite, échec, pas d'event client. Arrêt de la ressource : tous les véhicules d'examen supprimés.
- Coût : 0 ms sans examen ; quelques natives par examen toutes les 500 ms.

### 10.5 Police
- Métier et grade lus par le serveur (`Bridge.HasJob`), distance revérifiée au moment de `inspect` **et** de `revoke`. Le client ne fournit que l'ID de la cible.
- `revoke` : jamais `theory` ; l'agent est enregistré par son nom (`revoked_by`) ; le joueur reçoit `revoked_you` et `pop_license:client:refresh`.
- Aucune donnée personnelle autre que nom et permis n'est envoyée.

### 10.6 Logs (pop_logs facultatif)
Si `GetResourceState('pop_logs') == 'started'` : `exports.pop_logs:SendPlayer('license', L('log_granted'|'log_revoked'|'log_failed'|'log_inspect'), src, fields)` sous `pcall` ; champs `log_type`, `log_reason`, `log_officer`.

### 10.7 Performance
Client au repos : seulement la boucle du PNJ (1000 ms, 2000 ms au loin) et la boucle partagée du bridge. Pas de `Wait(0)` : checkpoint natif (`CreateCheckpoint`) et blip, aucun `DrawMarker`. Boucle de vitesse 250 ms **seulement** pendant l'examen.

---

## 11. Critères d'acceptation (à tester par le client)
- ESX : code réussi (8/10) → ligne `theory` valide et `user_licenses` contient `dmv`. Permis voiture réussi → `drive` ajouté.
- QBCore : permis voiture réussi → `metadata.licences.driver = true`.
- Serveur qui avait esx_dmvschool : un joueur avec `drive` dans `user_licenses` voit « Permis voiture : Valide » à sa première connexion.
- Pratique : rouler à 75 km/h dans un tronçon à 50 pendant 3 s → 1 faute ; percuter un mur → 1 faute ; descendre 20 s → échec ; 5 fautes → échec.
- Client modifié qui appelle `submitTheory` 1 s après `startTheory` → échec `fail_time`, aucun permis.
- Policier grade 2 : `/permis` près d'un joueur → carte ; « Retirer » le permis voiture → `status_revoked`, `drive` retiré de `user_licenses`. Civil : `/permis` → `wrong_job`.
- NUI en ar : QCM et carte en RTL lisibles.
- `resmon` : ~0,00 ms au repos, 0,01 ms max pendant un examen.
