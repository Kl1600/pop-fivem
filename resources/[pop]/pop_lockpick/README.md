# pop_lockpick

Lockpick locked vehicles, hotwire vehicles without keys, and pick pop_doorlock doors. Every result is decided by the server.
Works with ESX, QBCore, Qbox and standalone. Languages: fr, en, es, de, ar (right to left). ~0.00 ms idle.

## Install (3 steps)
1. Put `pop_lockpick` in your resources and add `ensure pop_lockpick` after your framework, inventory, target system,
   and after `pop_skillcheck` (mini-game), `pop_doorlock` and `pop_police` if you use them.
2. Declare the `lockpick` item with the files in `install/` (`items_ox.lua`, `items_qb.lua`, `items_esx.sql`).
   On POP servers it already exists in `pop_inventory/config/items_3.lua`.
3. Set `Config.Locale` in `config.lua` and restart.

## How it works
- **Vehicle**: with a lockpick, target a locked vehicle (ALT + click with ox_target) > **Lockpick**. Gesture, then
  the pop_skillcheck mini-game (difficulty by vehicle class). Success: doors unlocked for everyone. Failure: the pick may
  break, the alarm may go off.
- **Hotwire**: at the wheel of a vehicle without keys, engine off, press **H** (rebindable in Settings > Key Bindings > FiveM).
  Harder mini-game, then the engine starts. A lockpicked vehicle cannot start until it is hotwired.
- **Doors**: add `Lockpick = true` to a door group in `pop_doorlock/config.lua`. Locked doors of that group get **Pick the lock**.
- **Police**: if pop_police runs, a call may be created (chance per action, higher when the alarm goes off).
- Without pop_skillcheck: gesture only, the server draws the result (`Config.NoSkillcheckChance`).

## Configuration
| Setting | Role |
|---|---|
| `Config.Item`, `Config.ItemLabel` | item needed (`false` = none, e.g. standalone without inventory) |
| `Config.ProgressTime`, `Config.Difficulties` | gesture duration and mini-game levels |
| `Config.Vehicle` | target distance, difficulty by class (`false` = impossible), blocked types and models, break and alarm chances |
| `Config.Hotwire` | key, optional item, difficulty by class, engine block for lockpicked vehicles, hint |
| `Config.KeysExport`, `Config.HasKeys(vehicle)` | your keys resource (client export returning true if the player has the keys). Empty by default |
| `Config.OnHotwired(vehicle)` | client hook after a hotwire (e.g. give temporary keys) |
| `Config.Doors` | doors: difficulty, distance, break chance, automatic relock |
| `Config.Police` | chances, pop_police level, `Custom(src, kind, coords)` for another dispatch |
| `Config.Security` | cooldown, attempts per minute, minimum time per round, expiry |

## Server events (local, `AddEventHandler`)
| Event | Arguments |
|---|---|
| `pop_lockpick:vehicleUnlocked` | `src, netId, plate` |
| `pop_lockpick:hotwired` | `src, netId, plate` (give keys here with your keys resource) |
| `pop_lockpick:doorUnlocked` | `src, doorId` |
| `pop_lockpick:failed` | `src, kind, broke, alarm` |

## Security
The server gives a one-time token when the attempt starts, then checks on completion: same token, minimum duration
(gesture + human time per round), expiry, distance (or driver seat for hotwire), item still owned, target still valid.
Breaking, alarm and police are drawn by the server. Cooldown and attempts per minute per player.

pop_doorlock exports used: `GetDoor`, `GetDoors`, `SetDoorState` (server only, see pop_doorlock README).

---

## Français

Crocheter les véhicules verrouillés, démarrer à chaud les véhicules sans clés, crocheter les portes pop_doorlock.
Le serveur décide de chaque résultat. Marche sur ESX, QBCore, Qbox et sans framework. Langues : fr, en, es, de, ar.
~0,00 ms au repos.

## Installation (3 étapes)
1. Place `pop_lockpick` dans tes ressources et ajoute `ensure pop_lockpick` après ton framework, ton inventaire, ton
   système de ciblage, et après `pop_skillcheck` (mini-jeu), `pop_doorlock` et `pop_police` si tu les utilises.
2. Déclare l'objet `lockpick` avec les fichiers de `install/` (`items_ox.lua`, `items_qb.lua`, `items_esx.sql`).
   Sur les serveurs POP, il existe déjà dans `pop_inventory/config/items_3.lua`.
3. Règle `Config.Locale` dans `config.lua` et redémarre.

## Fonctionnement
- **Véhicule** : avec un crochet, vise un véhicule verrouillé (ALT + clic avec ox_target) > **Crocheter**. Geste, puis
  le mini-jeu pop_skillcheck (difficulté selon la classe). Réussite : portes ouvertes pour tous. Échec : le crochet peut
  casser, l'alarme peut sonner.
- **Démarrage à chaud** : au volant d'un véhicule sans clés, moteur coupé, appuie sur **H** (modifiable dans
  Paramètres > Raccourcis > FiveM). Mini-jeu plus dur, puis le moteur démarre. Un véhicule crocheté ne démarre pas tant
  qu'il n'est pas démarré à chaud.
- **Portes** : ajoute `Lockpick = true` à un groupe de portes dans `pop_doorlock/config.lua`. Ses portes verrouillées
  reçoivent **Crocheter la serrure**.
- **Police** : si pop_police tourne, un appel peut être créé (chance par action, plus forte si l'alarme sonne).
- Sans pop_skillcheck : geste seul, le serveur tire le résultat (`Config.NoSkillcheckChance`).

## Configuration
| Réglage | Rôle |
|---|---|
| `Config.Item`, `Config.ItemLabel` | objet requis (`false` = aucun, ex. standalone sans inventaire) |
| `Config.ProgressTime`, `Config.Difficulties` | durée du geste et niveaux du mini-jeu |
| `Config.Vehicle` | distance, difficulté par classe (`false` = impossible), types et modèles bloqués, chances de casse et d'alarme |
| `Config.Hotwire` | touche, objet facultatif, difficulté par classe, blocage moteur des véhicules crochetés, aide |
| `Config.KeysExport`, `Config.HasKeys(vehicle)` | ta ressource de clés (export client qui renvoie true si le joueur a les clés). Vide par défaut |
| `Config.OnHotwired(vehicle)` | appelé côté client après un démarrage à chaud (ex. donner des clés temporaires) |
| `Config.Doors` | portes : difficulté, distance, casse, reverrouillage automatique |
| `Config.Police` | chances, niveau pop_police, `Custom(src, kind, coords)` pour un autre dispatch |
| `Config.Security` | délai, tentatives par minute, temps minimum par manche, expiration |

## Évènements serveur (locaux, `AddEventHandler`)
| Évènement | Arguments |
|---|---|
| `pop_lockpick:vehicleUnlocked` | `src, netId, plate` |
| `pop_lockpick:hotwired` | `src, netId, plate` (donne les clés ici avec ta ressource de clés) |
| `pop_lockpick:doorUnlocked` | `src, doorId` |
| `pop_lockpick:failed` | `src, kind, broke, alarm` |

## Sécurité
Le serveur donne un jeton à usage unique au début, puis vérifie à la fin : même jeton, durée minimale (geste + temps
humain par manche), expiration, distance (ou place du conducteur pour le démarrage à chaud), objet toujours présent,
cible toujours valide. Casse, alarme et police sont tirées par le serveur. Délai et tentatives par minute par joueur.

Exports pop_doorlock utilisés : `GetDoor`, `GetDoors`, `SetDoorState` (serveur seulement, voir le README de pop_doorlock).
