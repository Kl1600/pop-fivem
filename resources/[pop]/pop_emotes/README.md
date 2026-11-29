# pop_emotes

**English** | [Français](#français)

Discreet animation menu (RPEmotes assets): emotes, dances, props, walk styles, moods and shared emotes, with a live character preview. 5 languages (fr, en, es, de, ar with right-to-left layout), works on ESX, QBCore, Qbox and standalone.

## Installation
1. Drop the `pop_emotes` folder in your resources and add `ensure pop_emotes` to your `server.cfg`.
2. Set the language and keys in `config.lua` (`Config.Locale`, `Config.MenuKey`, `Config.CrouchKey`).
3. Restart the server (or `refresh` then `ensure pop_emotes`).

No database and no item: nothing to import.

## How it works
- **F5** (or `/animenu`) opens the menu on the right of the screen, with a preview of your character playing the hovered animation. You can walk with the menu open.
- Lists come from `shared/emotes.lua` and `shared/emotes_custom.lua` (RPEmotes format, 1 800+ emotes). Custom animations and props are in `stream/`. Emote names are not translated (data).
- **Shared emote** (`/nearby <name>`): the closest player (3 m) gets a request and accepts with **Y** (5 s). The server only relays the emote name, checks the request (15 s) and the distance (10 m). Only the partner can stop the other player's emote.
- **Copy / clone** a nearby player's emote (export `CopyEmoteFromPlayer`): same request and distance checks.
- **Crouch**: left Ctrl. Walk style and favorites are stored on the player's PC (KVP).
- When talking on the radio (pma-voice), the `radio2` emote plays automatically.

## Configuration
| Setting | Default | Role |
|---|---|---|
| `Config.Locale` | `'fr'` | language: fr, en, es, de, ar |
| `Config.MenuKey` | `'F5'` | menu key |
| `Config.CrouchKey` | `'lcontrol'` | crouch key |
| `Config.NearbyRadius` | `3.0` | radius to find the closest player |
| `Config.ShareMaxDistance` | `10.0` | max distance checked by the server |
| `Config.ShareRequestTTL` | `15` | request lifetime (seconds) |
| `Config.ShareAcceptTime` | `5000` | time to accept (ms) |

Texts are in `locales/`. Every language has the same keys.

## Dependencies
None required. Optional: pop_notify (notifications, otherwise the framework or native ones), pma-voice (radio animation).

## Commands and keys
| Command | Key | Role |
|---|---|---|
| `/animenu` | F5 | animation menu |
| `/e <name>` / `/e c` | | play an emote / stop it |
| `/walk <name>` | | walk style |
| `/nearby <name>` | | offer a shared emote to the closest player |
| `+crouch` / `/crouch` | left Ctrl | crouch |

Keys are FiveM key bindings: each player can change them in Settings > Key Bindings > FiveM.

## Exports and events
| Name | Type | Role |
|---|---|---|
| `GetCurrentEmoteName()` | client export | current emote name |
| `CopyEmoteFromPlayer(serverId)` | client export | copy a nearby player's emote |
| `IsPlayerCrouched()` | client export | is the player crouched |
| `pop_emotes:AskForSharedEmote`, `AcceptSharedEmote`, `PlaySharedEmote`, `StopEmote` | events | shared emote |
| `pop_emotes:CloneEmote`, `RequestCloneEmote`, `GiveEmoteCloned`, `PlayEmote` | events | clone a player's emote |
| `pop_emotes:CopyEmoteFromPlayer`, `RequestCopyEmote`, `GiveCopiedEmote`, `ReceiveCopiedEmote` | events | copy (export) |
| statebag `currentEmote` | statebag | current emote name, readable by other scripts |

---

## Français

Menu d'animations discret (base RPEmotes) : emotes, danses, objets, démarches, humeurs et emotes à deux, avec aperçu du personnage. 5 langues (fr, en, es, de, ar avec affichage de droite à gauche), compatible ESX, QBCore, Qbox et sans framework.

### Installation
1. Place le dossier `pop_emotes` dans tes ressources et ajoute `ensure pop_emotes` dans ton `server.cfg`.
2. Règle la langue et les touches dans `config.lua` (`Config.Locale`, `Config.MenuKey`, `Config.CrouchKey`).
3. Redémarre le serveur (ou `refresh` puis `ensure pop_emotes`).

Pas de base de données ni d'objet : rien à importer.

### Fonctionnement
- **F5** (ou `/animenu`) ouvre le menu à droite de l'écran, avec un aperçu du personnage qui joue l'animation survolée. On peut marcher menu ouvert.
- Les listes viennent de `shared/emotes.lua` et `shared/emotes_custom.lua` (format RPEmotes, plus de 1 800 emotes). Les animations et objets personnalisés sont dans `stream/`. Les noms des emotes ne sont pas traduits (données).
- **Emote à deux** (`/nearby <nom>`) : le joueur le plus proche (3 m) reçoit une demande et accepte avec **Y** (5 s). Le serveur ne transmet que le nom de l'emote, vérifie la demande (15 s) et la distance (10 m). Seul le partenaire peut arrêter l'emote de l'autre.
- **Copier / cloner** l'emote d'un joueur proche (export `CopyEmoteFromPlayer`) : même contrôle de demande et de distance.
- **S'accroupir** : Ctrl gauche. La démarche choisie et les favoris sont gardés sur le PC du joueur (KVP).
- En parlant à la radio (pma-voice), l'emote `radio2` se joue automatiquement.

### Configuration
| Réglage | Défaut | Rôle |
|---|---|---|
| `Config.Locale` | `'fr'` | langue : fr, en, es, de, ar |
| `Config.MenuKey` | `'F5'` | touche du menu |
| `Config.CrouchKey` | `'lcontrol'` | touche pour s'accroupir |
| `Config.NearbyRadius` | `3.0` | distance pour trouver le joueur le plus proche |
| `Config.ShareMaxDistance` | `10.0` | distance max vérifiée par le serveur |
| `Config.ShareRequestTTL` | `15` | durée de validité d'une demande (secondes) |
| `Config.ShareAcceptTime` | `5000` | temps pour accepter (ms) |

Les textes sont dans `locales/`. Toutes les langues ont les mêmes clés.

### Dépendances
Aucune obligatoire. Facultatives : pop_notify (notifications, sinon celles du framework ou du jeu), pma-voice (animation radio).

### Commandes et touches
| Commande | Touche | Rôle |
|---|---|---|
| `/animenu` | F5 | menu des animations |
| `/e <nom>` / `/e c` | | jouer une emote / l'arrêter |
| `/walk <nom>` | | démarche |
| `/nearby <nom>` | | proposer une emote à deux au joueur le plus proche |
| `+crouch` / `/crouch` | Ctrl gauche | s'accroupir |

Les touches sont des raccourcis FiveM : chaque joueur peut les changer dans Paramètres > Raccourcis > FiveM.

### Exports et évènements
| Nom | Type | Rôle |
|---|---|---|
| `GetCurrentEmoteName()` | export client | nom de l'emote en cours |
| `CopyEmoteFromPlayer(serverId)` | export client | copie l'emote d'un joueur proche |
| `IsPlayerCrouched()` | export client | joueur accroupi ? |
| `pop_emotes:AskForSharedEmote`, `AcceptSharedEmote`, `PlaySharedEmote`, `StopEmote` | évènements | emote à deux |
| `pop_emotes:CloneEmote`, `RequestCloneEmote`, `GiveEmoteCloned`, `PlayEmote` | évènements | cloner l'emote d'un joueur |
| `pop_emotes:CopyEmoteFromPlayer`, `RequestCopyEmote`, `GiveCopiedEmote`, `ReceiveCopiedEmote` | évènements | copie (export) |
| statebag `currentEmote` | statebag | nom de l'emote en cours, lisible par les autres scripts |
