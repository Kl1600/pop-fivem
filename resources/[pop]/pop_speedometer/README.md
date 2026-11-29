# pop_speedometer

## English

Speedometer shown while driving with the engine on: speed, fuel and mileage.

### Installation (3 steps)
1. Copy `pop_speedometer` into your `resources` folder.
2. Add `ensure pop_speedometer` to your `server.cfg` (after `pop_kilometrage` if you use it).
3. Restart the server, or run `refresh` then `ensure pop_speedometer`.

No framework, no database and no items are needed.

### Configuration (`config.lua`)
| Setting | Role |
|---|---|
| `Config.Locale` | Language: `fr`, `en`, `es`, `de`, `ar` (English is the fallback). |
| `Config.UseMetric` | Follows the `sh_miles` convar: 0 = km/h, 1 = mph. |
| `Config.RefreshDriving` | Milliseconds between two updates while driving. |
| `Config.RefreshIdle` | Milliseconds between two checks while hidden. |
| `Config.MileageTicks` | Mileage is read every N updates (about once per second). |
| `Config.Debug` | Debug messages. |

### Optional resources
- `pop_kilometrage`: shows the vehicle mileage. Without it, the mileage line is hidden.

### Events
| Event | Side | Role |
|---|---|---|
| `hud:toggleui` (show) | client | `false` hides the speedometer (for example while a menu is open). |

### Exports
None.

### Performance
One client loop: 150 ms while driving, 750 ms otherwise. The UI only receives a message when a value changes.

## Français

Compteur affiché en voiture, moteur allumé : vitesse, carburant et kilométrage.

### Installation (3 étapes)
1. Copie `pop_speedometer` dans ton dossier `resources`.
2. Ajoute `ensure pop_speedometer` dans ton `server.cfg` (après `pop_kilometrage` si tu l'utilises).
3. Redémarre le serveur, ou tape `refresh` puis `ensure pop_speedometer`.

Aucun framework, aucune base de données et aucun objet nécessaires.

### Configuration (`config.lua`)
| Réglage | Rôle |
|---|---|
| `Config.Locale` | Langue : `fr`, `en`, `es`, `de`, `ar` (l'anglais sert de secours). |
| `Config.UseMetric` | Suit la convar `sh_miles` : 0 = km/h, 1 = mph. |
| `Config.RefreshDriving` | Millisecondes entre deux mises à jour en conduite. |
| `Config.RefreshIdle` | Millisecondes entre deux vérifications quand le compteur est caché. |
| `Config.MileageTicks` | Le kilométrage est relu toutes les N mises à jour (environ une fois par seconde). |
| `Config.Debug` | Messages de débogage. |

### Ressources facultatives
- `pop_kilometrage` : affiche le kilométrage du véhicule. Sans lui, la ligne du kilométrage est masquée.

### Évènements
| Évènement | Côté | Rôle |
|---|---|---|
| `hud:toggleui` (show) | client | `false` masque le compteur (par exemple pendant un menu). |

### Exports
Aucun.

### Performance
Une seule boucle côté client : 150 ms en conduite, 750 ms sinon. L'interface ne reçoit un message que si une valeur change.
