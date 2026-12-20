# SPEC pop_logs : logs Discord de la base

Contrat commun des devs **Serveur** et **Client** (pas de NUI). Les noms de ce document (fichiers, exports, events, convars, clés) sont **exacts** : on ne les change pas sans mettre ce fichier à jour.

Références : `docs/standard-international.md`, `docs/gabarit-pop.md`, `templates/pop_base/README.md` (API `Bridge.*`, `L`). Modèle d'envoi existant : `pop_pause/server/main.lua` (convar `pop_pause_webhook`).

Nouveau script, version `1.0.0`. Aucune dépendance, aucune base de données, aucune source payante tierce.

---

## 1. Description

Un seul point d'envoi des logs Discord pour toute la base POP (et tout autre script du serveur).

1. **Export** `exports.pop_logs:Send(category, title, fields, color)` : un script envoie un log dans une catégorie (`bank`, `license`, `police`...). Export complémentaire `SendPlayer` qui ajoute le bloc « joueur » (nom, ID, identifiants) calculé par le serveur.
2. **Webhooks par catégorie**, lus dans des **convars serveur** (`set pop_logs_webhook_<catégorie> "https://..."`), avec un webhook par défaut. **Jamais** dans le dépôt, jamais dans `config.lua`, jamais affichés dans la console.
3. **File d'attente** par webhook : les logs sont regroupés (jusqu'à 10 embeds par message) et envoyés en respectant la limite de débit de Discord (en-têtes `X-RateLimit-*`, réponse 429). Rien n'est envoyé en direct depuis l'export : l'appelant n'attend jamais.
4. **Logs automatiques** (chacun activable dans la config) : connexion, déconnexion (avec raison), mort (avec tueur si joueur), messages du chat.

Hors champ : capture d'écran, logs de commandes admin (pop_admin appellera l'export), stockage SQL des logs, interface en jeu.

---

## 2. Arborescence

```
pop_logs/
  fxmanifest.lua          name 'pop_logs', author 'KL', lua54 'yes', version '1.0.0' en dernier, aucune dependency
  config.lua              réglages communs POP + réglages du script (section 8)
  locales/fr.lua en.lua es.lua de.lua ar.lua     mêmes clés ; ar : _rtl = true
  bridge/server.lua       copie exacte de templates/pop_base (noms, identifiants, joueurs chargés)
  shared/locale.lua       copie exacte
  client/death.lua        détection de la mort du joueur local (event natif, aucune boucle au repos)
  server/queue.lua        table Logs = {} : webhooks, file, envoi HTTP, limite de débit
  server/api.lua          exports Send / SendPlayer, construction des embeds, nettoyage
  server/auto.lua         connexion, déconnexion, mort, chat
  README.md               en + fr : installation en 3 étapes (convars), catégories, exemples d'appel
```
Pas de `bridge/client.lua` (le client n'utilise ni target, ni notification, ni NUI) et pas de `shared/callback.lua` (aucun callback) : écart au gabarit voulu, le script reste minimal. Pas de `ui_page`, pas de `web/`, pas de `install/`. Moins de 600 lignes par fichier.

Manifeste (ordre imposé) :
```lua
shared_scripts { 'config.lua', 'shared/locale.lua', 'locales/*.lua' }
client_scripts { 'client/death.lua' }
server_scripts { 'bridge/server.lua', 'server/queue.lua', 'server/api.lua', 'server/auto.lua' }
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
```
Démarrage : `ensure pop_logs` **avant** les autres scripts `[pop]` si possible (sinon les scripts testent `GetResourceState('pop_logs') == 'started'` à chaque envoi, ce qui suffit).

---

## 3. Events

| Nom | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_logs:server:death` | client → serveur (net) | `killer` (int ID serveur \| nil), `weapon` (int hash \| nil) | Le joueur local vient de mourir. Seul event réseau du script, validé (§10.3). |
| `pop_logs:server:sent` | serveur local (`TriggerEvent`) | `category` (string), `count` (int, embeds envoyés) | Après chaque envoi réussi. Pour le debug et d'autres scripts. `AddEventHandler` seulement. |

Events écoutés (d'autres ressources) :

| Event | Origine | Utilisation |
|---|---|---|
| `playerJoining` | serveur FiveM | log `connect` (le joueur est vraiment entré, après les deferrals) |
| `playerDropped` | serveur FiveM | log `disconnect` avec la raison |
| `chatMessage` | ressource `chat` de Cfx (`source, author, text`) | log `chat` (les commandes `/` ne passent pas par cet event) |
| `gameEventTriggered` | client FiveM (`CEventNetworkEntityDamage`) | détection de la mort (client) |

---

## 4. Callbacks

Aucun. Pas de `shared/callback.lua`.

---

## 5. Messages NUI

Aucun : pas d'interface.

---

## 6. Exports publics (serveur, `server/api.lua`)

### 6.1 `Send(category, title, fields, color)` → `bool`
| Paramètre | Type | Règle |
|---|---|---|
| `category` | string | `^[a-z0-9_]+$`, 1 à 32 caractères. Catégorie inconnue de `Config.Categories` : acceptée, couleur de `default`. Invalide → `false`. |
| `title` | string | Titre de l'embed, coupé à 256. Vide ou non-string → `false`. |
| `fields` | table \| nil | **Liste** `{ { name = 'Montant', value = '500 $', inline = true }, ... }` **ou** table **clé → valeur** `{ ['Montant'] = '500 $' }` (triée par clé pour un ordre stable, `inline = true`). 25 champs max (le reste ignoré). `name` coupé à 256, `value` à 1024 ; `value` non-string → `tostring` ; vide → `'-'`. |
| `color` | number \| string \| nil | `0xRRGGBB` ou `'#RRGGBB'`. Absent ou invalide → couleur de la catégorie. |

Retour : `true` si le log est mis en file (même si la catégorie n'a pas de webhook : il est alors **ignoré** et `false` est renvoyé, sans erreur). Ne bloque jamais, ne lève jamais d'erreur (corps sous `pcall`).

### 6.2 `SendPlayer(category, title, src, fields, color)` → `bool`
Comme `Send`, en ajoutant **en tête** des champs :
- `field_player` : `'<nom du personnage> (<nom Cfx>)'` (`Bridge.GetName(src)`, sinon `GetPlayerName(src)`) ;
- `field_id` : ID serveur ;
- `field_identifiers` : identifiants listés dans `Config.Identifiers` (une ligne chacun, `license:...`, `discord:<id>` affiché aussi comme mention `<@id>`) ;
- `field_job` : `label (gradeLabel)` de `Bridge.GetJob(src)` si `Config.ShowJob` et si le job n'est pas `unemployed`.
`src` invalide ou joueur parti → les champs joueur valent `field_unknown`, le log part quand même.

### 6.3 Exemple d'appel (README et autres scripts)
```lua
local function log(title, src, fields)
    if GetResourceState('pop_logs') ~= 'started' then return end
    pcall(function() exports.pop_logs:SendPlayer('bank', title, src, fields) end)
end
log(L('log_transfer'), src, { { name = L('log_amount'), value = '500 $', inline = true } })
```
Les titres et noms de champs sont traduits **par l'appelant** (ses propres locales). Les logs automatiques utilisent les locales de pop_logs.

### 6.4 Catégories utilisées dans la base
| Catégorie | Émetteur |
|---|---|
| `connect`, `disconnect`, `death`, `chat` | pop_logs (automatique) |
| `bank` | pop_bank v2 |
| `license` | pop_license |
| `police` | pop_police (amendes, prison), à brancher |
| `admin` | pop_admin, à brancher |
| `inventory` | pop_inventory (dons, coffres), à brancher |
| `default` | tout le reste, et repli quand une catégorie n'a pas de webhook propre |

---

## 7. Schéma SQL

Aucun. Les logs vivent en mémoire jusqu'à l'envoi ; un redémarrage perd la file en cours (accepté, au plus quelques secondes de logs).

---

## 8. `config.lua`

```lua
Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'            -- fr, en, es, de, ar (missing key falls back to en)
Config.Debug = false
Config.Framework = 'auto'       -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'       -- read by bridge/server.lua only
Config.CashItem = 'cash'
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_logs
-- Webhooks are NEVER written here. In server.cfg (use "set", never "setr" or "sets") :
--   set pop_logs_webhook_default "https://discord.com/api/webhooks/..."
--   set pop_logs_webhook_bank    "https://discord.com/api/webhooks/..."
------------------------------------------------------------------------
Config.Username = 'POP Logs'    -- name shown by Discord (nom affiché)
Config.ServerName = 'POP'       -- embed footer (pied de l'embed)

-- Category colours (couleurs). Any other category uses 'default'.
Config.Categories = {
    default    = 0x5695C8,
    connect    = 0x3BA55C,
    disconnect = 0x99AAB5,
    death      = 0x2B2D31,
    chat       = 0x5695C8,
    bank       = 0xE0B94F,
    license    = 0x5695C8,
    police     = 0x3B5BDB,
    admin      = 0xE5484D,
    inventory  = 0x8E7CC3,
}

-- Automatic logs (logs automatiques).
Config.Auto = { connect = true, disconnect = true, death = true, chat = true }

-- Identifiers shown in player logs. 'ip' is possible but off by default (privacy).
Config.Identifiers = { 'license', 'discord', 'fivem' }
Config.ShowJob = true

-- Queue (file d'attente).
Config.Queue = {
    Interval = 1000,     -- ms minimum between two messages on the same webhook
    MaxSize = 500,       -- logs kept per webhook ; beyond, the oldest are dropped
    Retries = 3,         -- network or 5xx errors before dropping a message
}
```

### Convars (server.cfg, jamais dans le dépôt)
| Convar | Rôle |
|---|---|
| `pop_logs_webhook_default` | Webhook de repli de toutes les catégories. |
| `pop_logs_webhook_<catégorie>` | Webhook d'une catégorie (`pop_logs_webhook_bank`, `pop_logs_webhook_death`...). Prioritaire sur `default`. |

Règles :
- **`set`** uniquement : `setr` envoie la valeur à tous les clients et `sets` la publie dans les infos du serveur. Le README l'écrit en gras, en en et en fr.
- URL acceptée seulement si elle commence par `https://discord.com/api/webhooks/`, `https://discordapp.com/api/webhooks/`, `https://ptb.discord.com/api/webhooks/` ou `https://canary.discord.com/api/webhooks/`. Sinon ignorée, avertissement console `[pop_logs] webhook for "<catégorie>" is not a Discord webhook URL, ignored` (sans l'URL).
- Lecture au démarrage pour toutes les catégories de `Config.Categories`, puis à la première utilisation pour une catégorie inconnue (résultat mis en cache, même vide). Commande console **serveur seulement** `pop_logs_reload` (`source == 0`, sinon ignorée) : relit toutes les convars, réactive les webhooks désactivés, garde les files.
- Au démarrage, une ligne console : `[pop_logs] N webhook(s) loaded: bank, death, default` (noms de catégories seulement). Aucun webhook : `[pop_logs] no webhook set, logs are disabled (see README)`.
- Les webhooks par défaut et par catégorie peuvent être la même URL : les files sont **par URL** (pas par catégorie), pour respecter la limite de Discord.

---

## 9. Clés de traduction

Fichiers `locales/fr.lua`, `en.lua`, `es.lua`, `de.lua`, `ar.lua` : **mêmes clés**, `Locales.ar._rtl = true` (sans effet visuel ici, gardé pour la règle commune). Pas de clés communes du kit (pas d'interface ni de notification) : seulement celles-ci. Pas de tiret long. Les devs écrivent es, de, ar à partir de en.

| Clé | fr | en |
|---|---|---|
| `title_connect` | Connexion | Player joined |
| `title_disconnect` | Déconnexion | Player left |
| `title_death` | Mort | Death |
| `title_kill` | Tué par un joueur | Killed by a player |
| `title_chat` | Message du chat | Chat message |
| `title_dropped` | Logs perdus | Logs dropped |
| `field_player` | Joueur | Player |
| `field_id` | ID | ID |
| `field_identifiers` | Identifiants | Identifiers |
| `field_job` | Métier | Job |
| `field_reason` | Raison | Reason |
| `field_killer` | Tueur | Killer |
| `field_weapon` | Arme | Weapon |
| `field_cause` | Cause | Cause |
| `field_message` | Message | Message |
| `field_position` | Position | Position |
| `field_unknown` | Inconnu | Unknown |
| `field_count` | Nombre | Count |
| `cause_suicide_or_world` | Seul (chute, noyade, accident) | Alone (fall, drowning, accident) |
| `dropped_text` | %s logs ont été ignorés (file pleine). | %s logs were dropped (queue full). |

Les messages console (démarrage, erreurs) restent en anglais, sans locale : ils s'adressent à l'administrateur, pas au joueur.

---

## 10. Règles de sécurité et d'envoi

### 10.1 Secrets
- Les URL de webhook ne quittent jamais le serveur : aucune lecture côté client, aucun `print` de l'URL (ni en debug), aucune URL dans les erreurs (on affiche la catégorie).
- Rien dans le dépôt : `config.lua` ne contient aucune URL ; le README montre `https://discord.com/api/webhooks/...` avec des points de suspension.

### 10.2 Contenu
- `allowed_mentions = { parse = {} }` dans chaque message : `@everyone`, `@here` et les rôles ne pinguent jamais, même si un joueur les écrit dans le chat. Les mentions `<@id>` des identifiants Discord s'affichent sans notifier.
- Caractères de contrôle retirés (`[%z\1-\8\11\12\14-\31]`), longueurs Discord respectées : titre 256, nom de champ 256, valeur 1024, pied 2048, 25 champs, et **6000 caractères au total par message** (somme des embeds) : le lot s'arrête avant de dépasser.
- Le message du chat est mis dans un bloc de code (`` ` `` retirés du texte) pour éviter le formatage abusif.

### 10.3 Event de mort (`pop_logs:server:death`)
- Accepté seulement si `Config.Auto.death`, joueur chargé (`Bridge.GetPlayer(src)`), au plus **1 par 10 s** par joueur (sinon ignoré sans réponse).
- `killer` : entier, joueur connecté, différent de `src`, sinon traité comme `nil`. `weapon` : entier (`math.type == 'integer'`), sinon `nil`.
- Vérification légère : `GetEntityHealth(GetPlayerPed(src)) <= 100` **ou** `Bridge.IsDead(src)` au moment de la réception, sinon recontrôle 1 s plus tard (`SetTimeout`), sinon ignoré. Les informations venant du client (tueur, arme) sont signalées comme telles dans le pied de l'embed (`Config.ServerName .. ' · death · client'`).
- Embed : `title_kill` si `killer`, sinon `title_death` avec `field_cause = cause_suicide_or_world`. Champs : bloc joueur de la victime, `field_killer` (nom + ID du tueur), `field_weapon` (`tostring(weapon & 0xFFFFFFFF)`, hash non signé), `field_position` (coordonnées serveur arrondies à 1 décimale).

### 10.4 Client (`client/death.lua`)
- `AddEventHandler('gameEventTriggered', function(name, args) ... end)` : seulement `name == 'CEventNetworkEntityDamage'`, seulement si `args[1] == PlayerPedId()` et si `IsPedDeadOrDying(args[1], true)` ou `IsEntityDead(args[1])` (ne pas se fier à l'index du drapeau « mort » de l'event, qui change selon les builds).
- Tueur : `args[2]` ; si c'est un véhicule, son conducteur (`GetPedInVehicleSeat(args[2], -1)`) ; si c'est un ped joueur (`IsPedAPlayer`) → `GetPlayerServerId(NetworkGetPlayerIndexFromPed(ped))`, sinon `nil`. Soi-même → `nil`. Arme : `args[7]` si c'est un nombre, sinon `nil`.
- Un seul envoi par mort : drapeau `reported = true`, remis à `false` quand le joueur est de nouveau en vie, vérifié par une boucle `Wait(1000)` **qui ne tourne que tant que le joueur est mort**.
- Aucune autre boucle côté client : 0,00 ms au repos.

### 10.5 File d'attente et limite de débit (`server/queue.lua`)
État par URL : `Logs.Hooks[url] = { queue = {}, nextAt = 0, sending = false, disabled = false, dropped = 0, categories = {...} }`.
- **Mise en file** : l'embed est ajouté en fin de file. File pleine (`Config.Queue.MaxSize`) → le plus ancien est retiré, `dropped + 1`. Quand `dropped > 0` et que la file se vide, un embed `title_dropped` / `dropped_text` est ajouté (une fois), puis `dropped = 0`.
- **Une seule boucle d'envoi**, démarrée à la première mise en file, `Wait(250)`, arrêtée dès que toutes les files sont vides : 0 ms au repos.
- À chaque tour, pour chaque URL ni `sending` ni `disabled` et avec `GetGameTimer() >= nextAt` : prendre jusqu'à **10 embeds** tant que le total reste sous 6000 caractères, envoyer **un** message `PerformHttpRequest(url, cb, 'POST', json.encode({ username = Config.Username, embeds = lot, allowed_mentions = { parse = {} } }), { ['Content-Type'] = 'application/json' })`, `sending = true`.
- **Réponse** (`cb(status, body, headers)`), en-têtes lus sans tenir compte de la casse :
  - `2xx` : lot retiré. Si `X-RateLimit-Remaining == '0'` → `nextAt = now + X-RateLimit-Reset-After × 1000` ; sinon `nextAt = now + Config.Queue.Interval`. Event `pop_logs:server:sent`.
  - `429` : lot **remis en tête**, `nextAt = now + retry_after × 1000` (`retry_after` du corps JSON en secondes, sinon en-tête `Retry-After`, sinon 5 s), + 250 ms de marge. Pas compté comme un essai.
  - `5xx` ou `0` (réseau) : lot remis en tête, essai + 1, `nextAt = now + 2000 × essai`. Au-delà de `Config.Queue.Retries` : lot abandonné, `[pop_logs] gave up on N logs for "<catégories>" (HTTP <status>)`.
  - `401`, `403`, `404` : webhook invalide ou supprimé → `disabled = true`, file vidée, une seule ligne console `[pop_logs] webhook for "<catégories>" rejected (HTTP <status>), disabled until pop_logs_reload`.
  - `400` : lot abandonné (contenu refusé), console `[pop_logs] Discord refused a message for "<catégories>": <200 premiers caractères du corps>`.
  - `sending = false` dans tous les cas.
- Arrêt de la ressource : rien n'est attendu (pas de requête bloquante dans `onResourceStop`).

### 10.6 Embed construit (`server/api.lua`)
```lua
{
  title = title,
  color = color,
  fields = fields,
  footer = { text = Config.ServerName .. ' · ' .. category },
  timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
}
```

### 10.7 Logs automatiques (`server/auto.lua`)
- `connect` (`playerJoining`) : `SendPlayer('connect', L('title_connect'), src)` (le job peut être vide à ce moment, c'est normal).
- `disconnect` (`playerDropped`, raison) : champs joueur lus **dans l'handler** (avant que le joueur disparaisse) + `field_reason` (raison coupée à 1024).
- `death` : §10.3.
- `chat` (`chatMessage`, `src > 0`) : `SendPlayer('chat', L('title_chat'), src, { { name = L('field_message'), value = '```' .. texte .. '```' } })`, texte coupé à 900.
- Chaque log automatique n'est fait que si `Config.Auto.<nom>` est vrai **et** si sa catégorie a un webhook (sinon aucun travail).

### 10.8 Performance
Serveur : aucun thread au repos (la boucle d'envoi ne tourne que s'il y a des logs en file). Client : aucun thread au repos (event natif). Coût d'un `Send` : construction d'une table et insertion en file, sans HTTP.

---

## 11. Critères d'acceptation (à tester par le client)
- `set pop_logs_webhook_default "https://discord.com/api/webhooks/..."` seul : connexion, déconnexion, mort et chat arrivent dans ce salon.
- Ajout de `set pop_logs_webhook_bank "..."` puis `pop_logs_reload` en console : les logs de pop_bank vont dans le nouveau salon, les autres restent dans `default`.
- 200 `Send` en une seconde (boucle de test) : tout arrive, par messages de 10 embeds, aucun 429 répété dans la console, aucun log perdu (file < 500).
- Webhook supprimé côté Discord : une seule ligne console « rejected (HTTP 404) », plus aucune requête vers lui jusqu'à `pop_logs_reload`.
- Un joueur écrit `@everyone` dans le chat : le log s'affiche, personne n'est notifié.
- `setr` à la place de `set` : documenté comme interdit dans le README (le script ne peut pas le détecter).
- `resmon` : pop_logs à 0,00 ms au repos, client et serveur.
