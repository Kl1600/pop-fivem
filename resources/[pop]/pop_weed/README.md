# pop_weed

**EN** — Cannabis growing: plant a pot with a seed, water it, the plant grows in 6 stages, then harvest. Works on ESX, QBCore, Qbox and standalone. 5 languages: fr, en, es, de, ar.
**FR** — Culture de cannabis : on plante un pot avec une graine, on arrose, la plante pousse en 6 stades, puis on récolte. Fonctionne sur ESX, QBCore, Qbox et standalone. 5 langues : fr, en, es, de, ar.

## Installation (3 steps / 3 étapes)
1. Drop `pop_weed` in your resources and add `ensure pop_weed` to your server.cfg (after your inventory).
2. Declare the items `pot`, `grainecana`, `bouteille`, `weed` in your inventory with the files in `install/` (objets à déclarer, voir install/).
3. Pick your language in `config.lua`: `Config.Locale = 'en'` (choisis ta langue).

No required dependency (aucune dépendance obligatoire). Optional (facultatif): ox_target or qb-target (otherwise the E key / sinon touche E), object_gizmo (precise placement / placement précis), pop_inventory (drag the bottle onto the plant / glisser la bouteille sur la plante), pop_v3dui (3D prompt), pop_notify.

## Usage / Utilisation
- **Plant / Planter**: use the **pot** item (a seed is required) or `/plantweed`, then place the plant. With object_gizmo: gizmo. Without it: the plant follows your aim, mouse wheel to rotate, **E** to confirm, **X** to cancel. The server checks distance, pot, seed and `Config.MaxPlantsPerPlayer`.
- **Grow / Croissance**: 30 min (`Config.TotalDuration`), 6 stages. Time only counts while the plant has water (`Config.WaterDuration`); each stage uses half of the water left.
- **Water / Arroser**: use the **bottle** near a plant (3 m), or drag it onto the plant (pop_inventory).
- **Harvest / Récolter**: 3D panel above the plant (green growth bar, blue water bar), then **E Harvest** (or target option) when ready: 5 s with a sickle in hand, then `Config.HarvestAmount` weed.
- Plants are saved in `data/plants.json`. Owner = player's Cfx license.

## Configuration
| Setting | Default | |
|---|---|---|
| `Config.Locale` | `'fr'` | fr, en, es, de, ar |
| `Config.Framework` / `Inventory` / `Target` / `Notify` | `'auto'` | auto-detected (détection automatique) |
| `Config.TotalDuration` | 1800 | seconds to grow |
| `Config.HarvestAmount` | 5 | weed per harvest |
| `Config.WaterDuration` | 3600 | seconds before the water is empty |
| `Config.MaxPlantsPerPlayer` | 6 | 0 = no limit |
| `Config.Items` | pot, grainecana, bouteille, weed | item names |
| `Config.PlantCommand` | `'plantweed'` | placement command |

## Events
| Event | Side | |
|---|---|---|
| `pop_weed:usePot` | client | start placing a plant (triggered by the pot item) |
| `pop_weed:useWaterBottle` | client | water the closest plant (triggered by the bottle item) |

## Files / Fichiers
`config.lua` settings · `locales/` 5 languages · `bridge/` + `shared/` POP kit (do not edit) · `client/plants.lua` plants, target, harvest · `client/placement.lua` placement · `client/hud.lua` 3D panel, E key, props by distance · `server/` storage, growth, actions · `html/` POP kit (progress bar) · `install/` items.
