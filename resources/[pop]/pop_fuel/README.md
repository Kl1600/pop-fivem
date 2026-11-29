# pop_fuel

**English** | [Français](#français)

Vehicles use fuel, run dry and are refilled at gas stations (cash or card).

## Install in 3 steps
1. Drop `pop_fuel` in your resources folder.
2. Add `ensure pop_fuel` to your `server.cfg` (after your framework and inventory).
3. Restart the server. No SQL and no items needed.

Works with ESX, QBCore, Qbox and standalone (auto-detected). Targeting: ox_target, qb-target, or the E key if neither is installed. Languages: fr, en, es, de, ar (`Config.Locale`).

## How it works
- **Usage**: every second, based on engine RPM and vehicle class. Bicycles, trains and electric vehicles (`Config.Electric`) use no fuel. At 0 the engine stops.
- **Level**: GTA's own fuel level (`GetVehicleFuelLevel`), shared between players through the vehicle statebag `state.fuel`.
- **Refuel**: target a pump with a vehicle within 5 m and the **engine off**, choose cash or card, then the tank fills (cancel with X, nothing is paid before the end). The server computes the price, checks the station and the distance, then charges.
- Stations shown on the map (`Config.ShowBlips`).

## Configuration (`config.lua`)
| Setting | Role |
|---|---|
| `Config.Locale` | language (`fr`, `en`, `es`, `de`, `ar`) |
| `Config.PricePerLiter` | price per liter (a full tank is 100 L) |
| `Config.RefuelMsPerLiter` | refuel time per liter (3 to 15 s) |
| `Config.RpmUsage`, `Config.ClassUsage` | fuel usage |
| `Config.Electric` | electric models |
| `Config.PumpModels`, `Config.MaxVehicleDistance` | pumps and max distance |
| `Config.Stations`, `Config.StationRadius`, `Config.ShowBlips`, `Config.Blip` | stations and blips |

## Exports (client)
| Name | Role |
|---|---|
| `exports.pop_fuel:GetFuel(vehicle)` | level (0 to 100) |
| `exports.pop_fuel:SetFuel(vehicle, level)` | sets the level (local and shared) |

## Callback (server)
`pop_fuel:pay (netId, method)`: method is `cash` or `bank`. The price is always computed by the server.

---

## Français

Les véhicules consomment de l'essence, tombent en panne sèche et se remplissent aux stations-service (espèces ou carte).

## Installation en 3 étapes
1. Dépose `pop_fuel` dans ton dossier de ressources.
2. Ajoute `ensure pop_fuel` dans ton `server.cfg` (après ton framework et ton inventaire).
3. Redémarre le serveur. Pas de SQL, pas d'objet à déclarer.

Marche avec ESX, QBCore, Qbox et sans framework (détection automatique). Ciblage : ox_target, qb-target, ou la touche E s'il n'y a ni l'un ni l'autre. Langues : fr, en, es, de, ar (`Config.Locale`).

## Fonctionnement
- **Consommation** : chaque seconde, selon le régime moteur et la classe du véhicule. Les vélos, les trains et les véhicules électriques (`Config.Electric`) ne consomment pas. À 0, le moteur s'arrête.
- **Niveau** : celui de GTA (`GetVehicleFuelLevel`), partagé entre joueurs par le statebag `state.fuel`.
- **Faire le plein** : vise une pompe avec un véhicule à moins de 5 m, **moteur coupé**, choisis espèces ou carte, puis le réservoir se remplit (annulable avec X, rien n'est payé avant la fin). Le serveur calcule le prix, vérifie la station et la distance, puis encaisse.
- Stations affichées sur la carte (`Config.ShowBlips`).

## Configuration (`config.lua`)
| Réglage | Rôle |
|---|---|
| `Config.Locale` | langue (`fr`, `en`, `es`, `de`, `ar`) |
| `Config.PricePerLiter` | prix du litre (un plein = 100 L) |
| `Config.RefuelMsPerLiter` | durée du plein par litre (3 à 15 s) |
| `Config.RpmUsage`, `Config.ClassUsage` | consommation |
| `Config.Electric` | modèles électriques |
| `Config.PumpModels`, `Config.MaxVehicleDistance` | pompes et distance max |
| `Config.Stations`, `Config.StationRadius`, `Config.ShowBlips`, `Config.Blip` | stations et icônes |

## Exports (client)
| Nom | Rôle |
|---|---|
| `exports.pop_fuel:GetFuel(vehicle)` | niveau (0 à 100) |
| `exports.pop_fuel:SetFuel(vehicle, level)` | change le niveau (local et partagé) |

## Callback (serveur)
`pop_fuel:pay (netId, method)` : `method` vaut `cash` ou `bank`. Le prix est toujours calculé par le serveur.
