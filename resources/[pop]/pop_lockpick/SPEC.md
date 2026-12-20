# SPEC pop_lockpick : crochetage de véhicules, démarrage à chaud, portes

Contrat commun des devs **Serveur** et **Client** (pas de NUI propre : le mini-jeu est celui de `pop_skillcheck`,
la barre de progression et le prompt sont ceux du kit `web/kit`). Les noms de ce document sont **exacts**.

Références : `docs/direction-artistique.md` (GTA 6 : étapes courtes, conséquences), `docs/standard-international.md`,
`templates/pop_base/README.md` (`Bridge.*`, `Callback.*`, `L`). Nouveau script, version `1.0.0`. Aucune dépendance obligatoire.

---

## 1. Description

1. **Crochetage d'un véhicule verrouillé** : avec l'objet `Config.Item` (`lockpick`, déjà déclaré dans
   `pop_inventory/config/items_3.lua`), option de ciblage « Crocheter » (ALT + clic avec ox_target) sur tout véhicule
   verrouillé. Geste (barre de progression + animation + tournevis en main) puis `pop_skillcheck` (difficulté selon la
   classe du véhicule). Réussite : portes déverrouillées par le serveur. Échec : le crochet peut casser (le serveur
   retire l'objet), l'alarme peut se déclencher. Alerte police possible (chance en config).
2. **Démarrage à chaud** : au volant d'un véhicule sans clés, touche `Config.Hotwire.Key` (défaut H) → geste +
   skillcheck plus dur → moteur démarré. Les clés se lisent par `Config.HasKeys(vehicle)` (faux par défaut, ou export
   d'une ressource de clés configuré dans `Config.KeysExport`). Un véhicule crocheté ne démarre pas tout seul tant qu'il
   n'est pas démarré à chaud (`Config.Hotwire.BlockStolenEngine`).
3. **Portes pop_doorlock** : option « Crocheter la serrure » sur les portes verrouillées dont le groupe a
   `Lockpick = true` dans `pop_doorlock/config.lua`. pop_doorlock n'avait aucun moyen serveur de changer l'état d'une
   porte depuis une autre ressource : on lui ajoute 3 exports serveur minimaux (§9).

Hors champ : Slim Jim / vitre cassée, cloneur de clés, gestion des clés elle-même, témoins PNJ.

---

## 2. Arborescence

```
pop_lockpick/
  fxmanifest.lua        name 'pop_lockpick', ui_page 'web/index.html' (kit seul), version '1.0.0' en dernier
  config.lua            réglages communs POP + §8
  bridge/ shared/       copies exactes de templates/pop_base (jamais modifiées ici)
  locales/fr en es de ar.lua   mêmes clés ; ar : _rtl = true
  client/main.lua       Lockpick.Run (flux commun d'une tentative), animation, objet en main, statebags
  client/vehicle.lua    option de ciblage véhicule, démarrage à chaud (touche), blocage moteur
  client/doors.lua      option de ciblage des portes pop_doorlock
  server/main.lua       tentatives, jetons, contrôles, effets, alarme, police, exports pop_doorlock
  web/index.html        charge seulement web/kit (HUD progression + prompt du bridge)
  web/kit/              copie exacte
  install/              items_ox.lua, items_qb.lua, items_esx.sql, items_pop.lua (rappel : déjà dans pop_inventory)
  README.md             en + fr
```

Manifeste : `shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }`,
`client_scripts { 'bridge/client.lua', 'client/main.lua', 'client/vehicle.lua', 'client/doors.lua' }`,
`server_scripts { 'bridge/server.lua', 'server/main.lua' }`, `escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }`.

---

## 3. Events

| Nom | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_lockpick:vehicleUnlocked` | serveur local (`TriggerEvent`) | `src`, `netId`, `plate` | après un crochetage de véhicule réussi |
| `pop_lockpick:hotwired` | serveur local | `src`, `netId`, `plate` | après un démarrage à chaud réussi (ex. donner des clés) |
| `pop_lockpick:doorUnlocked` | serveur local | `src`, `doorId` | après un crochetage de porte réussi |
| `pop_lockpick:failed` | serveur local | `src`, `kind`, `broke`, `alarm` | après un échec |

Aucun event réseau propre : tout passe par les callbacks (anti-spam du gabarit).
Events écoutés : `pop_doorlock:changeDoorState`, `pop_doorlock:addDoors`, `pop_doorlock:removeDoors` (client, état des
portes), `gameEventTriggered` / `CEventNetworkPlayerEnteredVehicle` (client, entrée dans un véhicule, sans boucle).

## 4. Callbacks (client → serveur)

| Nom | Arguments | Retour |
|---|---|---|
| `pop_lockpick:start` | `kind` (`'vehicle'` \| `'hotwire'` \| `'door'`), `target` (netId ou doorId), `class` (int 0-22, véhicules) | `true, token, difficulty, progressMs` ou `false, localeKey, arg?` |
| `pop_lockpick:finish` | `token` (string), `result` (`true` \| `false` \| `'cancel'` \| `nil` = pas de skillcheck) | `{ ok, broke, alarm, reason?, arg? }` ou `nil` |
| `pop_lockpick:getDoors` | | `{ { id, model, coords, locked }, ... }` (seulement `lockpick = true`) |

`difficulty` = `'easy'` \| `'medium'` \| `'hard'` (clé de `Config.Difficulties`).

## 5. NUI

Aucune interface propre. `web/index.html` charge `kit/pop.css` + `kit/pop.js` pour le HUD de `Bridge.Progress`.
Mini-jeu : `exports.pop_skillcheck:Start({ zone, speed, rounds, title })` (bloquant, renvoie un booléen).
Sans pop_skillcheck lancé : `result = nil`, le serveur tire la réussite avec `Config.NoSkillcheckChance`.

## 6. Statebags (entité véhicule, posés par le serveur, répliqués)

| Clé | Valeur | Effet côté client |
|---|---|---|
| `popLockpickUnlock` | `os.time()` | le client propriétaire de l'entité met `SetVehicleDoorsLocked(veh, 1)` |
| `popLockpickAlarm` | `os.time()` | le propriétaire déclenche l'alarme (`SetVehicleAlarm`, `StartVehicleAlarm`) |
| `popLockpickStolen` | `true` | véhicule crocheté : moteur bloqué au volant tant que pas démarré à chaud |
| `popLockpickHotwired` | `true` | démarré à chaud : compte comme « a les clés » pour ce script |

Le serveur appelle aussi `SetVehicleDoorsLocked(veh, 1)` (RPC serveur) : double sécurité.

## 7. Sécurité (serveur seul juge)

- `start` : joueur vivant, pas de tentative en cours, `Config.Security.Cooldown` depuis la dernière, au plus
  `Config.Security.MaxPerMinute` tentatives par minute, objet présent, cible valide (entité réseau existante, type
  véhicule non bloqué, modèle non bloqué, distance ≤ `Config.Vehicle.Distance + Security.DistanceMargin` ; démarrage
  à chaud : le ped est au volant de ce véhicule ; porte : `lockpick = true`, verrouillée, à portée).
  Le serveur choisit la difficulté et crée un **jeton unique** `{ token, kind, target, started, minMs, maxMs }`.
- `finish` : jeton identique (sinon rien), consommé tout de suite (usage unique). Durée ≥ `minMs`
  (`progressMs + rounds * Security.MinMsPerRound - Security.Tolerance`) sinon échec forcé (log debug),
  durée ≤ `Security.MaxSeconds`, mêmes contrôles de distance / siège, objet toujours présent.
- Résultat : réussite seulement si tout est valide **et** `result == true` (ou tirage serveur sans skillcheck).
- Casse, alarme, police : tirages serveur (`math.random`), jamais lus du client.
- Nettoyage à la déconnexion et au déchargement du personnage.

## 8. Config (clés propres)

`Config.Item`, `Config.ItemLabel`, `Config.ProgressTime` (ms par type), `Config.Difficulties` (easy/medium/hard),
`Config.NoSkillcheckChance`, `Config.Vehicle { Enabled, Distance, OnlyLocked, Classes[0..22], BlockedTypes,
BlockedModels, BreakChance, AlarmChance { fail, success } }`, `Config.Hotwire { Enabled, Key, Item, Classes,
BreakChance, BlockStolenEngine, Hint }`, `Config.KeysExport { resource, name, arg }`, `Config.HasKeys(vehicle)`,
`Config.OnHotwired(vehicle)`, `Config.Doors { Enabled, Difficulty, Distance, BreakChance, RelockAfter }`,
`Config.Police { Enabled, Chance { vehicle, hotwire, door }, AlarmChance, Level, Custom }`,
`Config.Security { Cooldown, MaxPerMinute, MinMsPerRound, Tolerance, MaxSeconds, DistanceMargin }`, `Config.Anims`, `Config.Prop`.

## 9. Ajout à pop_doorlock (serveur seulement)

- Groupe de `Config.Doors` : champ `Lockpick = true` (copié sur chaque porte, renvoyé dans `DoorPayload.lockpick`,
  gardé dans `doors.json` pour les groupes du Doorbuilder).
- `exports.pop_doorlock:GetDoor(doorId)` → `{ id, model, coords, distance, lockpick, state }` ou `nil` (`state` : true = verrouillée).
- `exports.pop_doorlock:GetDoors()` → liste des mêmes tables.
- `exports.pop_doorlock:SetDoorState(doorId, locked)` → bool. Aucun contrôle de joueur : l'appelant (serveur) a déjà validé.
  Diffuse `pop_doorlock:changeDoorState` comme une ouverture normale.

## 10. Police

Si `pop_police` est lancé : `exports.pop_police:createCall(level, label, coords, requesterName)` (export serveur
existant, `server.lua`). Chance par type, `AlarmChance` si l'alarme sonne. `Config.Police.Custom(src, kind, coords)`
(facultatif) pour un autre dispatch : appelé à la place si défini.

## 11. Locales (clés propres)

`target_vehicle`, `target_door`, `progress_vehicle`, `progress_hotwire`, `progress_door`, `title_vehicle`,
`title_hotwire`, `title_door`, `key_hotwire`, `hotwire_hint`, `vehicle_unlocked`, `hotwire_success`, `door_unlocked`,
`attempt_failed`, `pick_broken`, `alarm_triggered`, `not_locked`, `not_lockpickable`, `not_driver`, `has_keys`,
`unavailable`, `police_vehicle`, `police_hotwire`, `police_door`, `police_requester`.

## 12. Performance

Repos : aucune boucle. Ciblage via `Bridge.Target.AddModel(GetAllVehicleModels())` (le bridge n'a pas d'option
« tous les véhicules » ; avec ox_target/qb-target le coût est nul, en prompt natif la boucle partagée du bridge tourne).
Blocage moteur : boucle 500 ms seulement au volant d'un véhicule `popLockpickStolen`. Statebag handlers : aucun coût au repos.
