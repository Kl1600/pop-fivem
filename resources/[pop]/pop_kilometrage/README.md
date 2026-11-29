# pop_kilometrage

## English

Vehicle odometer, saved per plate. Works on any server (ESX, QBCore, Qbox, standalone). No interface: the mileage is shown by pop_speedometer and pop_mechanic when they are installed.

### Installation (3 steps)
1. Put `pop_kilometrage` in your `resources` folder.
2. Make sure `oxmysql` starts before it, then add `ensure pop_kilometrage` to your server.cfg.
3. Start the server. The `vehicle_mileage` table is created automatically (or run `install/sql.sql` yourself).

### How it works
- The driver measures the distance driven (every `Config.CheckInterval` ms, wheels on the ground and out of water) and shares it in the vehicle statebag `vehicleMileage`.
- Above `Config.ServerUpdateThreshold` km, the value is sent to the server. The server checks that the player really drives this vehicle, reads the database before accepting a first value, and only accepts an increase of at most `Config.MaxStepKm` km.
- Values are written in one grouped query every `Config.FlushInterval` ms (and when the resource stops).
- At most one mileage request per second and per player; the client asks again every 3 s if the answer is lost.

### Configuration (`config.lua`)
| Setting | Default | Role |
|---|---|---|
| `Config.Locale` | `'fr'` | language: fr, en, es, de, ar |
| `Config.CheckInterval` | `1000` | distance check interval (ms) |
| `Config.ServerUpdateThreshold` | `0.1` | km driven before sending an update |
| `Config.FlushInterval` | `60000` | grouped database write (ms) |
| `Config.MaxStepKm` | `10.0` | maximum accepted jump between two updates (anti-cheat) |

### Events and exports
| Name | Direction | Role |
|---|---|---|
| `pop_kilometrage:server:requestMileage` (plate) | client to server | asks for the mileage of a plate |
| `pop_kilometrage:client:receiveMileage` (plate, km) | server to client | answer |
| `pop_kilometrage:server:updateMileage` (plate, km) | client to server | new value |
| client export `GetMileage()` | | km of the current vehicle (or false) |
| server export `GetMileage(plate, cb)` | | km of a plate |

### Dependencies
`oxmysql` only.

## Français

Compteur kilométrique des véhicules, sauvegardé par plaque. Marche sur n'importe quel serveur (ESX, QBCore, Qbox, standalone). Pas d'interface : le kilométrage est affiché par pop_speedometer et pop_mechanic s'ils sont installés.

### Installation (3 étapes)
1. Place `pop_kilometrage` dans ton dossier `resources`.
2. Vérifie que `oxmysql` démarre avant, puis ajoute `ensure pop_kilometrage` dans ton server.cfg.
3. Démarre le serveur. La table `vehicle_mileage` est créée toute seule (ou lance `install/sql.sql` toi-même).

### Fonctionnement
- Le conducteur calcule la distance parcourue (toutes les `Config.CheckInterval` ms, roues au sol et hors de l'eau) et la partage dans le statebag `vehicleMileage` du véhicule.
- Au-delà de `Config.ServerUpdateThreshold` km, la valeur est envoyée au serveur. Le serveur vérifie que le joueur conduit bien ce véhicule, lit la base avant d'accepter une première valeur, et n'accepte qu'une hausse d'au plus `Config.MaxStepKm` km.
- Les valeurs sont écrites en base en une requête groupée toutes les `Config.FlushInterval` ms (et à l'arrêt de la ressource).
- Une demande de kilométrage par seconde et par joueur au maximum ; le client redemande toutes les 3 s si la réponse se perd.

### Configuration (`config.lua`)
| Réglage | Défaut | Rôle |
|---|---|---|
| `Config.Locale` | `'fr'` | langue : fr, en, es, de, ar |
| `Config.CheckInterval` | `1000` | intervalle de vérification de la distance (ms) |
| `Config.ServerUpdateThreshold` | `0.1` | km parcourus avant d'envoyer une mise à jour |
| `Config.FlushInterval` | `60000` | écriture groupée en base (ms) |
| `Config.MaxStepKm` | `10.0` | saut maximal accepté entre deux mises à jour (anti-triche) |

### Évènements et exports
| Nom | Sens | Rôle |
|---|---|---|
| `pop_kilometrage:server:requestMileage` (plate) | client vers serveur | demande le kilométrage d'une plaque |
| `pop_kilometrage:client:receiveMileage` (plate, km) | serveur vers client | réponse |
| `pop_kilometrage:server:updateMileage` (plate, km) | client vers serveur | nouvelle valeur |
| export client `GetMileage()` | | km du véhicule courant (ou false) |
| export serveur `GetMileage(plate, cb)` | | km d'une plaque |

### Dépendances
`oxmysql` uniquement.
