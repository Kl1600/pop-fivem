# pop_hud

[English](#english) | [Français](#français)

## English

Player HUD: round minimap, health, hunger, thirst, voice mode and radio, clock, and the admin reports banner. Works on ESX, QBCore, Qbox and standalone. Languages: fr, en, es, de, ar (right to left).

### Installation (3 steps)
1. Drop the `pop_hud` folder into your `resources` folder.
2. Add `ensure pop_hud` to your `server.cfg` (after your framework).
3. Set the language and options in `config.lua`, then restart the server.

No database and no items: nothing to import.

### How it works
- The HUD and minimap stay hidden until the character is loaded, during the character creator (`LocalPlayer.state.charcreatorOpen`), in the pause menu and on the big map.
- Values are read every `Config.StatusRefresh` ms; the interface is only told when a value changes (~0.00 ms at rest).
- Hunger and thirst come automatically from:
  - ESX: `esx_status`;
  - QBCore / Qbox: player metadata `hunger` / `thirst` (`hud:client:UpdateNeeds`);
  - standalone or any other script: the events and exports below.
- The default pma-voice interface is hidden (optional).

### Configuration
| Setting | Role |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de` or `ar` (fallback: `en`) |
| `Config.Framework` | `auto`, `esx`, `qbcore`, `qbox`, `standalone` |
| `Config.StatusRefresh` | ms between two status reads |
| `Config.RadarRefresh` / `Config.RadarZoom` | minimap refresh and fixed zoom |
| `Config.Minimap` | round minimap position (texture `stream/circlemap.ytd`) |

### Events and exports (client)
| Name | Type | Role |
|---|---|---|
| `hud:toggleui` (show) | event | `false` hides the HUD (e.g. a full screen menu) |
| `hud:setFood` / `hud:setWater` (0-100) | event | hunger / thirst |
| `setFood(v)` / `setWater(v)` | export | same |
| `updateAdminOverlay(show, activeReports)` | export | admin reports banner |

### Files
| File | Role |
|---|---|
| `config.lua` | settings |
| `locales/*.lua` | texts (5 languages, same keys) |
| `bridge/`, `shared/` | common POP files (do not edit) |
| `client/status.lua` | health, hunger, thirst, voice, clock, admin banner |
| `client/framework.lua` | framework hooks (esx_status, QB metadata, logout) |
| `client/minimap.lua` | round minimap, visibility |
| `html/` | interface |

## Français

HUD du joueur : mini-carte ronde, vie, faim, soif, mode de voix et radio, heure, et bandeau des signalements admin. Marche sur ESX, QBCore, Qbox et en standalone. Langues : fr, en, es, de, ar (de droite à gauche).

### Installation (3 étapes)
1. Mets le dossier `pop_hud` dans ton dossier `resources`.
2. Ajoute `ensure pop_hud` dans ton `server.cfg` (après ton framework).
3. Choisis la langue et les options dans `config.lua`, puis redémarre le serveur.

Pas de base de données ni d'objets : rien à importer.

### Fonctionnement
- Le HUD et la mini-carte restent cachés tant que le personnage n'est pas chargé, pendant le créateur de personnage (`LocalPlayer.state.charcreatorOpen`), en menu pause et sur la grande carte.
- Les valeurs sont lues toutes les `Config.StatusRefresh` ms ; l'interface n'est prévenue que si une valeur change (~0,00 ms au repos).
- La faim et la soif arrivent automatiquement depuis :
  - ESX : `esx_status` ;
  - QBCore / Qbox : métadonnées `hunger` / `thirst` du joueur (`hud:client:UpdateNeeds`) ;
  - en standalone ou depuis un autre script : les évènements et exports ci-dessous.
- L'interface par défaut de pma-voice est masquée (facultatif).

### Configuration
| Réglage | Rôle |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de` ou `ar` (secours : `en`) |
| `Config.Framework` | `auto`, `esx`, `qbcore`, `qbox`, `standalone` |
| `Config.StatusRefresh` | ms entre deux lectures |
| `Config.RadarRefresh` / `Config.RadarZoom` | rafraîchissement et zoom fixe de la mini-carte |
| `Config.Minimap` | position de la mini-carte ronde (texture `stream/circlemap.ytd`) |

### Évènements et exports (client)
| Nom | Type | Rôle |
|---|---|---|
| `hud:toggleui` (show) | évènement | `false` cache le HUD (ex. menu plein écran) |
| `hud:setFood` / `hud:setWater` (0-100) | évènement | faim / soif |
| `setFood(v)` / `setWater(v)` | export | idem |
| `updateAdminOverlay(show, activeReports)` | export | bandeau des signalements admin |

### Fichiers
| Fichier | Rôle |
|---|---|
| `config.lua` | réglages |
| `locales/*.lua` | textes (5 langues, mêmes clés) |
| `bridge/`, `shared/` | fichiers communs POP (ne pas modifier) |
| `client/status.lua` | vie, faim, soif, voix, heure, bandeau admin |
| `client/framework.lua` | passerelles framework (esx_status, métadonnées QB, déconnexion) |
| `client/minimap.lua` | mini-carte ronde, affichage |
| `html/` | interface |
