# pop_territories

**EN** — Territory war: every drug sale (pop_dealing) gives zone shares to the seller's crew. The crew above the threshold controls the zone and sells for more. Works on ESX, QBCore, Qbox and standalone. 5 languages: fr, en, es, de, ar.
**FR** — Guerre de territoires : chaque vente de drogue (pop_dealing) donne des parts de zone au crew du vendeur. Le crew qui dépasse le seuil contrôle la zone et vend plus cher. Fonctionne sur ESX, QBCore, Qbox et standalone. 5 langues : fr, en, es, de, ar.

## Installation (3 steps / 3 étapes)
1. Drop `pop_territories` in your resources; `oxmysql` must start before it (table created automatically / table créée automatiquement).
2. Add `ensure pop_territories` to your server.cfg, before `pop_dealing` (avant pop_dealing).
3. Pick your language in `config.lua`: `Config.Locale = 'en'` (choisis ta langue).

Only `oxmysql` is required. Recommended (conseillé): **pop_crew** (without it nobody has a crew and zones stay neutral / sans lui les zones restent neutres) and **pop_dealing** (the sales that give shares). Optional: pop_notify.

## Usage / Utilisation
- Territories are internal circles (`Config.Zones`: center + radius), drawn on the map in the color of the controlling crew.
- Each sale inside a deal zone gives `Config.SharePerSale` % to the seller's crew (one gain per player every `Config.ShareCooldown` s).
- At `Config.ControlThreshold` % the crew controls the zone: `Config.ControlMultiplier` on its sales.
- If a rival reaches `Config.WarThreshold` % in a controlled zone: war (notifications to both crews, event `pop_territories:warStarted`).
- Pause map: "Controlled by … / Contested …" for the territory you are in. `/territory` shows it in a notification.
- Guide on the left while you carry a `pochonweed`: sell, share, control.

## Configuration
| Setting | Default | |
|---|---|---|
| `Config.Locale` | `'fr'` | fr, en, es, de, ar |
| `Config.SharePerSale` / `ShareCooldown` | 2.0 / 60 | share per sale, seconds between gains |
| `Config.ControlThreshold` / `WarThreshold` | 80 / 60 | % to control / to start a war |
| `Config.ControlMultiplier` | 2.5 | sale multiplier for the controlling crew |
| `Config.Zones` | 6 zones | id, label, center, radius, multiplier, dealZone |
| `Config.Command` | `'territory'` | info command |

## Exports (server)
| Export | |
|---|---|
| `getZoneAt(x, y)` | zone id, zone data |
| `recordDrugSale(src, baseAmount)` | final amount with multiplier (called by pop_dealing) |
| `isAtWar(zoneId)` / `getShares(zoneId)` / `getController(zoneId)` | war state, shares, controlling crew |
| `endWar(zoneId, winnerCrewId)` | ends a war |

## Events
| Event | Side | Args |
|---|---|---|
| `pop_territories:warStarted` | server | zoneId, attacker, defender |
| `pop_territories:warEnded` | server | zoneId, winnerCrewId |
| `pop_territories:zoneChanged` | client (local) | zoneId or nil |

## Files / Fichiers
`config.lua` settings · `locales/` 5 languages · `bridge/` + `shared/callback.lua`, `shared/locale.lua` POP kit (do not edit) · `shared/zones.lua` zone lookup · `client/main.lua` zones, map · `client/checklist.lua` guide · `server/` shares, war, sales, command · `html/checklist.html` guide · `install/` SQL.
