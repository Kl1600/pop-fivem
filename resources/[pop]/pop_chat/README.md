# pop_chat

**English** | [Français](#français)

Roleplay `/me` command and a private staff chat. The `/me` action shows above the player's head and in the chat of nearby players. Works on ESX, QBCore, Qbox and standalone, in 5 languages (fr, en, es, de, ar).

## Installation
1. Drop `pop_chat` in your `resources` folder.
2. Add `ensure pop_chat` to your `server.cfg` (after your framework and the `chat` resource).
3. Set `Config.Locale` in `config.lua` (`fr`, `en`, `es`, `de` or `ar`) and restart the server.

No database, no items, no required dependency. The framework is detected automatically by the bridge.

## Configuration (`config.lua`)
| Setting | Default | Role |
|---|---|---|
| `Config.Locale` | `'fr'` | language (`en` is the fallback) |
| `Config.Distance` | `20.0` | range in meters of a `/me` |
| `Config.Cooldown` | `2000` | minimum ms between two `/me` of one player |
| `Config.MaxLength` | `200` | max message length |
| `Config.DisplayTime` | `6000` | ms the text stays above the head |
| `Config.StaffCommands` | `{ 'staff', 'sc' }` | staff chat commands |
| `Config.StaffColor`, `Config.StaffLogColor` | blue, grey | staff chat colors |

## How it works
- `/me <action>`: the server allows one message every `Config.Cooldown` ms, escapes `<` and `>`, and cuts at `Config.MaxLength`. The shown name is the character name (bridge), otherwise the account name. Players within `Config.Distance` m see the 3D text and the chat line.
- `/staff <message>` (or `/sc`): visible only to staff (same rule as pop_admin if it runs, otherwise admin groups or ACE). Also printed in the server console.
- The chat hides itself when a menu takes the mouse (or when `LocalPlayer.state.popMenuOpen` is true).
- `html/chat_theme.css` styles the FiveM chat like the server (dark glass, TT Firs Neue). Arabic lines are written right to left.

## Commands, exports and events
| Name | Side | Role |
|---|---|---|
| `/me <action>` | client | roleplay action |
| `/staff <message>`, `/sc <message>` | server | staff chat |
| `exports.pop_chat:StaffLog(src, text)` | server | announce an admin action to staff |
| `pop_chat:me` (message) | server event | sends a `/me` |
| `pop_chat:showMe` (serverId, name, message) | client event | shows a `/me` above a player |

---

## Français

Commande roleplay `/me` et chat staff privé. L'action `/me` s'affiche au-dessus de la tête du joueur et dans le chat des joueurs proches. Marche sur ESX, QBCore, Qbox et sans framework, en 5 langues (fr, en, es, de, ar).

## Installation
1. Mets `pop_chat` dans ton dossier `resources`.
2. Ajoute `ensure pop_chat` dans ton `server.cfg` (après ton framework et la ressource `chat`).
3. Choisis `Config.Locale` dans `config.lua` (`fr`, `en`, `es`, `de` ou `ar`) puis redémarre le serveur.

Pas de base de données, pas d'objets, aucune dépendance obligatoire. Le framework est détecté tout seul par le bridge.

## Configuration (`config.lua`)
| Réglage | Défaut | Rôle |
|---|---|---|
| `Config.Locale` | `'fr'` | langue (`en` sert de secours) |
| `Config.Distance` | `20.0` | portée d'un `/me` en mètres |
| `Config.Cooldown` | `2000` | délai minimum en ms entre deux `/me` d'un joueur |
| `Config.MaxLength` | `200` | longueur max d'un message |
| `Config.DisplayTime` | `6000` | durée d'affichage au-dessus de la tête (ms) |
| `Config.StaffCommands` | `{ 'staff', 'sc' }` | commandes du chat staff |
| `Config.StaffColor`, `Config.StaffLogColor` | bleu, gris | couleurs du chat staff |

## Fonctionnement
- `/me <action>` : le serveur accepte un message toutes les `Config.Cooldown` ms, neutralise `<` et `>` et coupe à `Config.MaxLength`. Le nom affiché est celui du personnage (bridge), sinon celui du compte. Les joueurs à moins de `Config.Distance` m voient le texte 3D et la ligne dans le chat.
- `/staff <message>` (ou `/sc`) : visible seulement par le staff (même règle que pop_admin s'il tourne, sinon groupes admin ou ACE). Aussi écrit dans la console du serveur.
- Le chat se cache quand un menu prend la souris (ou quand `LocalPlayer.state.popMenuOpen` vaut true).
- `html/chat_theme.css` habille le chat FiveM au style du serveur (verre sombre, TT Firs Neue). Les lignes en arabe s'écrivent de droite à gauche.

## Commandes, exports et évènements
| Nom | Côté | Rôle |
|---|---|---|
| `/me <action>` | client | action roleplay |
| `/staff <message>`, `/sc <message>` | serveur | chat staff |
| `exports.pop_chat:StaffLog(src, texte)` | serveur | annonce une action admin au staff |
| `pop_chat:me` (message) | évènement serveur | envoi d'un `/me` |
| `pop_chat:showMe` (serverId, nom, message) | évènement client | affiche un `/me` au-dessus d'un joueur |
