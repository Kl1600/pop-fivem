# pop_bikerental

## English

Bike rental paid in cash. Display bikes stand at each rental point; aim at one and choose **Rent (150$)**. The bike appears on the spawn point with you riding it.

### Install in 3 steps
1. Drop the `pop_bikerental` folder into your resources.
2. Add `ensure pop_bikerental` to your server.cfg (after your framework and inventory).
3. Restart the server. No database and no item to declare.

### Configuration (`config.lua`)
| Setting | Role |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de` or `ar` (Arabic, right to left) |
| `Config.Framework`, `Config.Inventory`, `Config.Target`, `Config.Notify` | `auto` by default (ESX, QBCore, Qbox or standalone; ox_target, qb-target or E key) |
| `Config.Price` | rental price, taken from the `cash` money account (the `cash` item with pop_inventory) |
| `Config.Locations` | rental points: spawn point and display vehicles (`model`, `coords`, `label` = locale key) |
| `Config.SpawnClearRadius` | the spawn point must be free in this radius |
| `Config.MaxRentDistance` | max distance checked by the server |
| `Config.ModelTimeout` | max model loading time (a missing model is skipped) |
| `Config.KeysModel` | model that gives keys through `vehicle_keys` (optional) |

### Security
The server finds the rental point near the player by itself and computes the price. Nothing sent by the client is used as is.

### Events
| Name | Direction | Role |
|---|---|---|
| `pop_bikerental:server:buyVehicle` (model) | client to server | rental request |
| `pop_bikerental:client:spawnVehicle` (model, x, y, z, h) | server to client | spawn of the paid vehicle |

### Optional resources
pop_notify, ox_target (or qb-target), pop_inventory, vehicle_keys. None is required.

## Français

Location de vélos payée en espèces. Des vélos d'exposition attendent à chaque point de location : vise-en un et choisis **Louer (150$)**. Le vélo apparaît au point de sortie avec toi dessus.

### Installation en 3 étapes
1. Mets le dossier `pop_bikerental` dans tes ressources.
2. Ajoute `ensure pop_bikerental` dans ton server.cfg (après le framework et l'inventaire).
3. Redémarre le serveur. Pas de base de données ni d'objet à déclarer.

### Configuration (`config.lua`)
| Réglage | Rôle |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de` ou `ar` (arabe, de droite à gauche) |
| `Config.Framework`, `Config.Inventory`, `Config.Target`, `Config.Notify` | `auto` par défaut (ESX, QBCore, Qbox ou sans framework ; ox_target, qb-target ou touche E) |
| `Config.Price` | prix, pris sur le compte `cash` (objet `cash` avec pop_inventory) |
| `Config.Locations` | points de location : point de sortie et véhicules exposés (`model`, `coords`, `label` = clé de langue) |
| `Config.SpawnClearRadius` | le point de sortie doit être libre dans ce rayon |
| `Config.MaxRentDistance` | distance max vérifiée par le serveur |
| `Config.ModelTimeout` | délai max de chargement (un modèle absent est ignoré) |
| `Config.KeysModel` | modèle qui donne des clés via `vehicle_keys` (facultatif) |

### Sécurité
Le serveur retrouve lui-même le point de location proche du joueur et calcule le prix. Rien de ce qu'envoie le client n'est utilisé tel quel.

### Évènements
| Nom | Sens | Rôle |
|---|---|---|
| `pop_bikerental:server:buyVehicle` (model) | client vers serveur | demande de location |
| `pop_bikerental:client:spawnVehicle` (model, x, y, z, h) | serveur vers client | apparition du véhicule payé |

### Ressources facultatives
pop_notify, ox_target (ou qb-target), pop_inventory, vehicle_keys. Aucune n'est obligatoire.
