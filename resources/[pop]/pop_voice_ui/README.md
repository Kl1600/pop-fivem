# pop_voice_ui

## English

On-screen voice activity bar ("SPEAK INTO YOUR MIC"). No framework needed. Texts in 5 languages (fr, en, es, de, ar with right-to-left layout).

### Installation (3 steps)
1. Copy `pop_voice_ui` into your `resources` folder.
2. Add `ensure pop_voice_ui` to your `server.cfg` (after your voice chat, for example pma-voice).
3. Set the language in `config.lua` (`Config.Locale`) and restart the server.

### Configuration (`config.lua`)
| Setting | Role |
|---|---|
| `Config.Locale` | `'fr'`, `'en'`, `'es'`, `'de'` or `'ar'` (English is the fallback) |
| `Config.Debug` | debug prints in the console |
| `Config.Command` | name of the command that shows / hides the bar (`voice-ui`) |
| `Config.ActiveInterval` / `Config.IdleInterval` | update rate in ms (bar shown / hidden) |
| `Config.VolumeMin` / `Config.VolumeRange` | simulated flow while talking (0 to 1) |

### How it works
- `/voice-ui` shows or hides the bar.
- Bar shown: every 50 ms, if the player talks (`MumbleIsPlayerTalking`), a simulated flow between 60 % and 100 % is sent to the NUI; one single "silence" message when the player stops.
- Bar hidden: check every 500 ms, no animation in the NUI. About 0.00 ms at rest.

### Commands
| Command | Role |
|---|---|
| `/voice-ui` | shows / hides the bar (name set by `Config.Command`) |

### NUI messages
| `action` | Role |
|---|---|
| `locale` (`data` = language table) | texts and reading direction |
| `show` / `hide` | shows / hides the bar |
| `voiceLevel` (`volume` 0 to 1) | microphone level |

### Dependencies
None. A Mumble based voice chat (pma-voice, etc.) is needed for the microphone to be detected.

## Français

Barre d'activité vocale à l'écran (« PARLEZ DANS VOTRE MICRO »). Aucun framework requis. Textes en 5 langues (fr, en, es, de, ar avec mise en page de droite à gauche).

### Installation (3 étapes)
1. Copie `pop_voice_ui` dans ton dossier `resources`.
2. Ajoute `ensure pop_voice_ui` dans ton `server.cfg` (après ton chat vocal, par exemple pma-voice).
3. Choisis la langue dans `config.lua` (`Config.Locale`) et redémarre le serveur.

### Configuration (`config.lua`)
| Réglage | Rôle |
|---|---|
| `Config.Locale` | `'fr'`, `'en'`, `'es'`, `'de'` ou `'ar'` (l'anglais sert de secours) |
| `Config.Debug` | messages de debug dans la console |
| `Config.Command` | nom de la commande qui affiche / cache la barre (`voice-ui`) |
| `Config.ActiveInterval` / `Config.IdleInterval` | cadence en ms (barre affichée / cachée) |
| `Config.VolumeMin` / `Config.VolumeRange` | débit simulé quand le joueur parle (0 à 1) |

### Fonctionnement
- `/voice-ui` affiche ou cache la barre.
- Barre affichée : toutes les 50 ms, si le joueur parle (`MumbleIsPlayerTalking`), un débit simulé entre 60 % et 100 % est envoyé à la NUI ; un seul message « silence » quand il se tait.
- Barre cachée : vérification toutes les 500 ms, aucune animation côté NUI. Environ 0,00 ms au repos.

### Commandes
| Commande | Rôle |
|---|---|
| `/voice-ui` | affiche / cache la barre (nom réglable : `Config.Command`) |

### Messages NUI
| `action` | Rôle |
|---|---|
| `locale` (`data` = table de langue) | textes et sens d'écriture |
| `show` / `hide` | affiche / cache la barre |
| `voiceLevel` (`volume` 0 à 1) | niveau du micro |

### Dépendances
Aucune. Un chat vocal basé sur Mumble (pma-voice, etc.) est nécessaire pour détecter le micro.
