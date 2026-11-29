# pop_enterprisegarage

**English** | [Français](#français)

Company garage: one persistent vehicle fleet per job (police, EMS...), shared by all employees.
Works on ESX, QBCore, Qbox and standalone. 5 languages: fr, en, es, de, ar (right to left).

## Installation (3 steps)
1. Copy `pop_enterprisegarage` into your resources and make sure `oxmysql` is installed.
2. Add `ensure pop_enterprisegarage` to your `server.cfg` (after your framework and oxmysql).
3. Edit `config.lua` (garages, jobs, fleets, language). The table is created on first start (`install/sql.sql` if you prefer to import it yourself).

## How it works
- Each garage (`Config.Garages`) belongs to one job. A marker and a blip show the point; press **E** (`Config.OpenKey`) to open the menu.
- The fleet is stored in `enterprise_garage_vehicles` (filled on first start, unique plates).
- **Take out**: the vehicle appears at the spawn point, the player gets a key item (`Config.KeyItem`, default `carkeys`, needs an inventory with metadata). If `pop_vehiclepersistence` runs, it saves the vehicle.
- **Store**: the server checks the vehicle (network id, plate, fleet model, within `Config.StoreDistance` m, state "out", only once). The vehicle leaves the world and the persistence, the key is taken back.
- A destroyed or missing vehicle can be taken out again (the old copy is forgotten).

## Optional resources
| Resource | Use |
|---|---|
| `pop_vehiclepersistence` | saves vehicles that are out, forgotten on store |
| `pop_inventory`, `ox_inventory`, `qb-inventory`, ... | key item with the plate |
| `pop_notify` | notifications |

## Configuration
| Setting | Role |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de`, `ar` |
| `Config.Garages` | job, label, interaction point, spawn, blip, fleet |
| `Config.OpenKey`, `Config.Command` | key and command to open the menu |
| `Config.UseDistance`, `Config.StoreDistance` | server distance checks |
| `Config.KeyItem` | key item name, `nil` to disable keys |

## Commands, events and exports
| Name | Side | Role |
|---|---|---|
| `E` in the zone | client | opens the garage (job required) |
| `/entreprisegarage` (`Config.Command`) | client | opens the nearest garage (job and distance checked by the server) |
| `pop_enterprisegarage:requestList` (garage) | client to server | asks for the fleet |
| `pop_enterprisegarage:openMenu` | server to client | opens the menu |
| `pop_enterprisegarage:takeOut` (garage, plate) | client to server | takes a vehicle out |
| `pop_enterprisegarage:spawn` | server to client | spawns the vehicle |
| `pop_enterprisegarage:giveKeys` (plate) | client to server | key for the vehicle that just left |
| `pop_enterprisegarage:store` (garage, plate, props, netId) | client to server | stores a vehicle |
| `pop_enterprisegarage:confirmStore` | server to client | deletes the stored vehicle |
| `exports.pop_enterprisegarage:open(label)` | client | opens a garage by its label |

---

## Français

Garage d'entreprise : une flotte de véhicules persistante par job (police, EMS...), partagée entre les employés.
Marche sur ESX, QBCore, Qbox et sans framework. 5 langues : fr, en, es, de, ar (de droite à gauche).

## Installation (3 étapes)
1. Copie `pop_enterprisegarage` dans tes ressources et vérifie que `oxmysql` est installé.
2. Ajoute `ensure pop_enterprisegarage` dans ton `server.cfg` (après ton framework et oxmysql).
3. Règle `config.lua` (garages, jobs, flottes, langue). La table est créée au premier démarrage (`install/sql.sql` si tu préfères l'importer toi-même).

## Fonctionnement
- Chaque garage (`Config.Garages`) est réservé à un job. Un marker et un blip indiquent le point ; touche **E** (`Config.OpenKey`) pour ouvrir le menu.
- La flotte est stockée dans `enterprise_garage_vehicles` (remplie au premier démarrage, plaques uniques).
- **Sortir** : le véhicule apparaît au point de sortie, le joueur reçoit une clé (`Config.KeyItem`, `carkeys` par défaut, inventaire avec métadonnées requis). Si `pop_vehiclepersistence` tourne, il sauvegarde le véhicule.
- **Ranger** : le serveur vérifie le véhicule (netId, plaque, modèle de la flotte, à moins de `Config.StoreDistance` m, état « sorti », une seule fois). Le véhicule quitte le monde et la persistance, la clé est reprise.
- Un véhicule détruit ou disparu peut être ressorti (l'ancienne copie est oubliée).

## Ressources facultatives
| Ressource | Rôle |
|---|---|
| `pop_vehiclepersistence` | sauvegarde les véhicules sortis, les oublie au rangement |
| `pop_inventory`, `ox_inventory`, `qb-inventory`, ... | clé avec la plaque |
| `pop_notify` | notifications |

## Réglages
| Réglage | Rôle |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de`, `ar` |
| `Config.Garages` | job, nom, point d'interaction, sortie, blip, flotte |
| `Config.OpenKey`, `Config.Command` | touche et commande d'ouverture |
| `Config.UseDistance`, `Config.StoreDistance` | contrôles de distance du serveur |
| `Config.KeyItem` | nom de l'objet clé, `nil` pour désactiver les clés |

## Commandes, évènements et exports
Voir le tableau en anglais ci-dessus : les noms sont les mêmes.

## Relancer
`restart pop_enterprisegarage`
