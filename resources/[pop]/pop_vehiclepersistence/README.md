# pop_vehiclepersistence

**English** | [Français](#français)

Physical vehicle persistence: every driven vehicle (with its keys) is saved (position, condition, mods, damage, fuel) and reappears where it was left, **only around players** (`Config.CullRadius`, 250 m) to save resources.

## Install (3 steps)
1. Drop `pop_vehiclepersistence` into your resources and make sure `oxmysql` starts before it.
2. Add `ensure pop_vehiclepersistence` to your server.cfg. The `persistent_vehicles` table is created automatically (or import `install/sql.sql`).
3. Set `Config.Locale` (`fr`, `en`, `es`, `de`, `ar`) and `Config.OwnerKey` in `config.lua` before going live.

Works on ESX, QBCore, Qbox and standalone (auto detection). Only required dependency: **oxmysql**. Optional: pop_inventory (keys, `Config.UseTabInventory = true`), pop_notify (notifications).

## How it works
- When entering a vehicle, then every 10 s while driving (30 s / 60 s when stopped), the client sends the vehicle state. The server checks the vehicle exists (netId), that model and plate match, takes the position server side and clamps every value.
- With `Config.UseTabInventory = true` and pop_inventory running, only a player holding the key (`carkeys` with `meta.plate`) gets the vehicle saved. Without pop_inventory, every driven vehicle is saved. `Config.HasVehicleKey` plugs any other key system.
- Vehicles live in a spatial grid; the closest player spawns them, and they despawn when nobody is near.
- On join, only vehicles near the player appear; joining does not count as using a vehicle.
- A vehicle unused for `Config.MaxPersistenceDays` days is deleted (0 = never).

## Configuration
| Option | Default | Role |
|---|---|---|
| `Locale` | `'fr'` | language |
| `UseTabInventory` | `true` | save only with the `carkeys` key (when pop_inventory runs) |
| `MaxPersistenceDays` | `30` | expiry of an unused vehicle (0 = never) |
| `OwnerKey` | `'license'` | `'license'` or `'framework'`: **do not change on an existing database** |
| `CustomIdentifier` / `CustomNotify` / `HasVehicleKey` | `nil` | advanced hooks |
| `CullRadius` | `250.0` | spawn radius around players |
| `MaxClientDistance` | `75.0` | max distance player to sent vehicle |

## Commands
| Command | Who | Role |
|---|---|---|
| `/showvehicles` | admin (ACE `command`) | HUD and 3D markers of saved vehicles |
| `debug_persistence` | console / admin | state (database, spawned and tracked vehicles) |

## Events and exports
| Name | Direction | Role |
|---|---|---|
| `CurrentVehicle` (data or nil) | client to server | driven vehicle (nil = left) |
| `saveVehicleToDatabase` | client to server | immediate save |
| `requestSavedVehicle` | client to server | player's vehicles on join |
| `respawnPlayerInVehicle` | server to client | spawn a vehicle |
| `pop_vehiclepersistence:despawnVehicle` / `:despawnFailed` | server and client | despawn a vehicle |
| `pop_vehiclepersistence:vehicleSpawned` | client to server | vehicle spawned |
| `pop_vehiclepersistence:forceResync` | server to client | resend the driven vehicle (key received) |
| `pop_vehiclepersistence:notify` | server to client | notification |
| server export `Forget(plate, keepEntity, keepRow)` | | drop a plate (memory, database unless `keepRow`, world unless `keepEntity`) |
| server export `IsTracked(plate)` | | is the plate tracked? |
| server export `GetVehicle(plate)` | | `nil` or `{ plate, owner, data (copy), lastSeen, claimed }` |
| server export `Restore(plate, ownerId, data, claimer)` | | put a plate back under tracking and save it; returns `true`/`false` |
| server export `GetIdentifier(src)` | | player's owner_id |
| server export `PlayerHasKey(src, plate)` / `playerHasKeyCached(pid, plate)` | | key check |
| server export `OnKeyGranted(pid, plate)` | | call when a key is given |
| client export `Notify(msg, type)` | | notification |

---

## Français

Persistance physique des véhicules : tout véhicule conduit (avec ses clés) est sauvegardé (position, état, mods, dégâts, carburant) et réapparaît là où il a été laissé, **uniquement autour des joueurs** (`Config.CullRadius`, 250 m) pour économiser les ressources.

## Installation (3 étapes)
1. Dépose `pop_vehiclepersistence` dans tes ressources et vérifie que `oxmysql` démarre avant.
2. Ajoute `ensure pop_vehiclepersistence` dans ton server.cfg. La table `persistent_vehicles` est créée automatiquement (ou importe `install/sql.sql`).
3. Règle `Config.Locale` (`fr`, `en`, `es`, `de`, `ar`) et `Config.OwnerKey` dans `config.lua` avant la mise en service.

Compatible ESX, QBCore, Qbox et standalone (détection automatique). Seule dépendance obligatoire : **oxmysql**. Facultatif : pop_inventory (clés, `Config.UseTabInventory = true`), pop_notify (notifications).

## Fonctionnement
- À l'entrée dans un véhicule, puis toutes les 10 s en roulant (30 s / 60 s à l'arrêt), le client envoie l'état du véhicule. Le serveur vérifie que le véhicule existe (netId), que le modèle et la plaque correspondent, prend la position côté serveur et borne toutes les valeurs.
- Avec `Config.UseTabInventory = true` et pop_inventory lancé, seul un joueur qui a la clé (`carkeys` avec `meta.plate`) fait sauvegarder le véhicule. Sans pop_inventory, tout véhicule conduit est sauvegardé. `Config.HasVehicleKey` permet de brancher un autre système de clés.
- Les véhicules sont rangés dans une grille spatiale ; le joueur le plus proche les fait apparaître, et ils disparaissent quand plus personne n'est à proximité.
- À la connexion, seuls les véhicules proches du joueur apparaissent ; la connexion ne compte pas comme une utilisation.
- Un véhicule non utilisé depuis `Config.MaxPersistenceDays` jours est supprimé (0 = jamais).

## Configuration
| Option | Défaut | Rôle |
|---|---|---|
| `Locale` | `'fr'` | langue |
| `UseTabInventory` | `true` | sauvegarde seulement avec la clé `carkeys` (si pop_inventory est lancé) |
| `MaxPersistenceDays` | `30` | expiration d'un véhicule inutilisé (0 = jamais) |
| `OwnerKey` | `'license'` | `'license'` ou `'framework'` : **ne pas changer sur une base existante** |
| `CustomIdentifier` / `CustomNotify` / `HasVehicleKey` | `nil` | crochets avancés |
| `CullRadius` | `250.0` | rayon d'apparition autour des joueurs |
| `MaxClientDistance` | `75.0` | distance max entre le joueur et le véhicule envoyé |

## Commandes
| Commande | Qui | Rôle |
|---|---|---|
| `/showvehicles` | admin (ACE `command`) | HUD et repères 3D des véhicules sauvegardés |
| `debug_persistence` | console / admin | état (base, véhicules apparus, véhicules suivis) |

## Évènements et exports
Mêmes noms que dans la partie anglaise ci-dessus. Les exports `Forget`, `GetVehicle` et `Restore` servent à pop_enterprisegarage et pop_impound ; `OnKeyGranted` à pop_inventory ; `Notify` (client) à pop_enterprisegarage.

## Relancer
`restart pop_vehiclepersistence`, puis `restart pop_enterprisegarage` et `restart pop_impound`, qui utilisent ses exports.
