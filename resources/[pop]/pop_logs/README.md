# pop_logs

Discord logs for the whole server: one export, one webhook per category, a queue that respects Discord rate limits.
Logs Discord de tout le serveur : un export, un webhook par catégorie, une file qui respecte la limite de Discord.

No dependency, no database. Works with ESX, QBCore, Qbox and standalone.
Aucune dépendance, aucune base de données. Compatible ESX, QBCore, Qbox et standalone.

---

## English

### Install in 3 steps
1. Drop `pop_logs` in your resources and add `ensure pop_logs` to `server.cfg`, **before** the other `[pop]` scripts if possible.
2. In `server.cfg`, set at least the default webhook:
   ```cfg
   set pop_logs_webhook_default "https://discord.com/api/webhooks/..."
   ```
   Optional, one channel per category (takes priority over `default`):
   ```cfg
   set pop_logs_webhook_bank  "https://discord.com/api/webhooks/..."
   set pop_logs_webhook_death "https://discord.com/api/webhooks/..."
   ```
3. Restart the server. The console prints `[pop_logs] N webhook(s) loaded: ...` (category names only, never the URL).

> **Use `set` only. Never `setr` or `sets`:** `setr` sends the webhook URL to every player and `sets` publishes it in the server info. Anyone with the URL can post in your channel. The script cannot detect this mistake.

Webhooks are never written in `config.lua` or in the repository. Only Discord webhook URLs are accepted.
After changing a convar, run `pop_logs_reload` in the **server console** (ignored in game): it re-reads all webhooks and re-enables rejected ones.

### Configuration (`config.lua`)
| Key | Role |
|---|---|
| `Config.Locale` | language of the automatic logs: fr, en, es, de, ar |
| `Config.Username` / `Config.ServerName` | name shown by Discord / embed footer |
| `Config.Categories` | colour per category, `default` is used for any other |
| `Config.Auto` | automatic logs: `connect`, `disconnect`, `death`, `chat` |
| `Config.Identifiers` | identifiers shown in player logs (`license`, `discord`, `fivem`, `steam`, `ip`...) |
| `Config.ShowJob` | show the job in player logs |
| `Config.Queue` | `Interval` (ms between messages), `MaxSize` (logs kept per webhook), `Retries` |

### Categories
| Category | Sent by |
|---|---|
| `connect`, `disconnect`, `death`, `chat` | pop_logs (automatic) |
| `bank` | pop_bank |
| `license` | pop_license |
| `police`, `admin`, `inventory` | pop_police, pop_admin, pop_inventory |
| `default` | everything else, and fallback when a category has no webhook |

Any other category name is accepted (`^[a-z0-9_]+$`, 32 characters max) and uses the `default` colour.

### Exports (server)
| Export | Returns | Role |
|---|---|---|
| `Send(category, title, fields, color)` | bool | queue a log. `fields`: list `{ { name, value, inline }, ... }` or map `{ [name] = value }`. `color`: `0xRRGGBB` or `'#RRGGBB'`, optional |
| `SendPlayer(category, title, src, fields, color)` | bool | same, with the player block first (name, ID, identifiers, job) |

`false` means the log was not queued (invalid arguments or no webhook for this category). The call never blocks and never throws.

```lua
local function log(title, src, fields)
    if GetResourceState('pop_logs') ~= 'started' then return end
    pcall(function() exports.pop_logs:SendPlayer('bank', title, src, fields) end)
end
log(L('log_transfer'), src, { { name = L('log_amount'), value = '500 $', inline = true } })
```
Titles and field names are translated by the calling script.

### Events
| Name | Side | Role |
|---|---|---|
| `pop_logs:server:sent` (`category`, `count`) | server, local | after each successful send (`AddEventHandler` only) |
| `pop_logs:server:death` | client → server | used internally by the death log |

### Notes
- `@everyone`, `@here` and roles never ping, even if a player writes them in chat.
- The chat log uses the `chatMessage` event of the Cfx `chat` resource.
- Logs are kept in memory until sent: a restart loses the current queue (a few seconds at most).
- 0.00 ms at rest, client and server.

---

## Français

### Installation en 3 étapes
1. Mets `pop_logs` dans tes ressources et ajoute `ensure pop_logs` dans `server.cfg`, **avant** les autres scripts `[pop]` si possible.
2. Dans `server.cfg`, mets au moins le webhook par défaut :
   ```cfg
   set pop_logs_webhook_default "https://discord.com/api/webhooks/..."
   ```
   Facultatif, un salon par catégorie (prioritaire sur `default`) :
   ```cfg
   set pop_logs_webhook_bank  "https://discord.com/api/webhooks/..."
   set pop_logs_webhook_death "https://discord.com/api/webhooks/..."
   ```
3. Redémarre le serveur. La console affiche `[pop_logs] N webhook(s) loaded: ...` (noms de catégories seulement, jamais l'URL).

> **Uniquement `set`. Jamais `setr` ni `sets` :** `setr` envoie l'URL du webhook à tous les joueurs et `sets` la publie dans les infos du serveur. N'importe qui avec l'URL peut écrire dans ton salon. Le script ne peut pas détecter cette erreur.

Les webhooks ne sont jamais écrits dans `config.lua` ni dans le dépôt. Seules les URL de webhook Discord sont acceptées.
Après un changement de convar, tape `pop_logs_reload` dans la **console serveur** (ignorée en jeu) : relit tous les webhooks et réactive ceux qui avaient été refusés.

### Configuration (`config.lua`)
| Clé | Rôle |
|---|---|
| `Config.Locale` | langue des logs automatiques : fr, en, es, de, ar |
| `Config.Username` / `Config.ServerName` | nom affiché par Discord / pied de l'embed |
| `Config.Categories` | couleur par catégorie, `default` pour toutes les autres |
| `Config.Auto` | logs automatiques : `connect`, `disconnect`, `death`, `chat` |
| `Config.Identifiers` | identifiants affichés dans les logs joueur (`license`, `discord`, `fivem`, `steam`, `ip`...) |
| `Config.ShowJob` | affiche le métier dans les logs joueur |
| `Config.Queue` | `Interval` (ms entre deux messages), `MaxSize` (logs gardés par webhook), `Retries` |

### Catégories
| Catégorie | Émetteur |
|---|---|
| `connect`, `disconnect`, `death`, `chat` | pop_logs (automatique) |
| `bank` | pop_bank |
| `license` | pop_license |
| `police`, `admin`, `inventory` | pop_police, pop_admin, pop_inventory |
| `default` | tout le reste, et repli quand une catégorie n'a pas de webhook |

Tout autre nom de catégorie est accepté (`^[a-z0-9_]+$`, 32 caractères max) avec la couleur de `default`.

### Exports (serveur)
| Export | Retour | Rôle |
|---|---|---|
| `Send(category, title, fields, color)` | bool | met un log en file. `fields` : liste `{ { name, value, inline }, ... }` ou table `{ [nom] = valeur }`. `color` : `0xRRGGBB` ou `'#RRGGBB'`, facultatif |
| `SendPlayer(category, title, src, fields, color)` | bool | pareil, avec le bloc joueur en tête (nom, ID, identifiants, métier) |

`false` : le log n'a pas été mis en file (arguments invalides ou pas de webhook pour cette catégorie). L'appel ne bloque jamais et ne lève jamais d'erreur.

Exemple : voir la partie anglaise. Les titres et noms de champs sont traduits par le script appelant.

### Évènements
| Nom | Côté | Rôle |
|---|---|---|
| `pop_logs:server:sent` (`category`, `count`) | serveur, local | après chaque envoi réussi (`AddEventHandler` seulement) |
| `pop_logs:server:death` | client → serveur | utilisé en interne par le log de mort |

### À savoir
- `@everyone`, `@here` et les rôles ne notifient jamais, même écrits par un joueur dans le chat.
- Le log du chat utilise l'event `chatMessage` de la ressource `chat` de Cfx.
- Les logs restent en mémoire jusqu'à l'envoi : un redémarrage perd la file en cours (quelques secondes au plus).
- 0,00 ms au repos, client et serveur.

## Fichiers
| Fichier | Rôle |
|---|---|
| `config.lua` | réglages (aucune URL) |
| `locales/*.lua` | textes des logs automatiques (fr, en, es, de, ar) |
| `client/death.lua` | détection de la mort du joueur local |
| `server/queue.lua` | webhooks, file, envoi HTTP, limite de débit |
| `server/api.lua` | exports `Send` / `SendPlayer`, embeds |
| `server/auto.lua` | connexion, déconnexion, mort, chat, `pop_logs_reload` |
| `bridge/`, `shared/` | fichiers communs POP (ne pas modifier ici : `templates/pop_base`) |

## Relancer
`restart pop_logs`
