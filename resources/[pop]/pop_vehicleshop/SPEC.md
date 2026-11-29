# SPEC, pop_vehicleshop (v1.0.0)

Contrat unique des devs **Serveur**, **Client** et **NUI**. Les noms écrits ici (events, callbacks, messages, clés de config, clés de langue, fichiers) sont **exacts** : ne pas les renommer.
Références : `docs/standard-international.md`, `docs/gabarit-pop.md`, `templates/pop_base/README.md` (API Bridge / Callback / L).

---

## 1. Description et fonctionnalités

Concession automobile simple. Peu de fonctions, toutes finies.

1. **Concessions en config** (`Config.Shops`). Chacune : blip, point d'interaction, point d'exposition, caméra, point d'essai, points de livraison, catalogue.
2. **Interaction** : `Bridge.Target.AddBoxZone` (ox_target / qb-target, sinon prompt « [E] Voir les véhicules » géré par le bridge).
3. **Catalogue NUI** (panneau à gauche, à droite en arabe) : solde (espèces / carte), catégories, liste (nom + prix), fiche (prix, vitesse max, accélération, freinage, places lues par natives côté client), choix de couleur (liste prédéfinie), moyen de paiement (espèces / carte), boutons **Essayer** et **Acheter** (2e clic = confirmation).
4. **Aperçu** : véhicule **local non réseau** (`CreateVehicle(..., false, false)`) posé sur le point d'exposition, figé, caméra scriptée, rotation par glisser dans la NUI, supprimé à la fermeture.
5. **Essai** : `Config.TestDrive.Duration` (60 s), véhicule local non réseau, sans clé, plaque `L('plate_test')`, fin si temps écoulé / trop loin / sorti du véhicule / mort, retour automatique au point de départ. Autorisé par le serveur (callback) : distance, mort, modèle, cooldown.
6. **Achat** (serveur seul juge) : prix lu dans la config serveur, distance, mort, verrou anti double clic, paiement `Bridge.RemoveMoney`, plaque unique, apparition **serveur** (`CreateVehicleServerSetter`, OneSync) sur un point de livraison libre, client placé au volant, clé donnée, persistance prévenue, vente enregistrée.
7. **Enregistrement** : table propre `pop_vehicleshop_sales` + (option `Config.RegisterOwned = 'auto'`) insertion dans `owned_vehicles` (ESX) ou `player_vehicles` (QBCore/Qbox) si la table existe.
8. **Intégrations facultatives** (jamais obligatoires, toujours `GetResourceState(x) == 'started'` + `pcall`) : pop_inventory (clé `carkeys`), pop_vehiclepersistence (`OnKeyGranted`, `IsTracked`), pop_death (`isDead`), pop_notify (via bridge).

Hors périmètre (ne pas coder) : revente, financement, stock, PNJ vendeur, gestion par un métier, mods/tuning.

**Performance** : au repos ~0,00 ms (zones bridge + blip, aucun thread du script). Threads uniquement pendant le catalogue (`Wait(500)`) et l'essai (`Wait(500)`). Chargement de modèle : boucle `Wait(0)` bornée à 5 s.

**Standalone** : pas d'argent dans le bridge (`GetMoney` = 0) → l'achat répond `not_enough_money` ; catalogue et essai fonctionnent. Le README le dit.

---

## 2. Arborescence (chaque fichier < 600 lignes)

```
pop_vehicleshop/
  fxmanifest.lua        [Client]
  config.lua            [Client]
  SPEC.md
  README.md             [Serveur]  en + fr (install 3 étapes, config, events/exports, limites)
  bridge/client.lua     copie exacte templates/pop_base/bridge/client.lua  (ne jamais modifier)
  bridge/server.lua     copie exacte templates/pop_base/bridge/server.lua
  shared/callback.lua   copie exacte templates/pop_base/shared/callback.lua
  shared/locale.lua     copie exacte templates/pop_base/shared/locale.lua
  locales/fr.lua en.lua es.lua de.lua ar.lua   [Client]  mêmes clés partout
  client/main.lua       [Client]  état VS, helpers, blips, zones, ouverture/fermeture, livraison, export, nettoyage
  client/preview.lua    [Client]  table Preview : caméra, véhicule d'exposition, stats
  client/testdrive.lua  [Client]  table TestDrive : essai
  client/nui.lua        [Client]  RegisterNUICallback, Bridge.OnUiClose
  client/immersion.lua  [Client]  table Immersion : vendeur PNJ, signature du contrat (section 15)
  server/main.lua       [Serveur] table VS : helpers, création SQL, validation config, export, nettoyage
  server/plates.lua     [Serveur] table Plates : génération + unicité
  server/owned.lua      [Serveur] table Owned : SEUL fichier spécifique aux tables des frameworks
  server/keys.lua       [Serveur] table Keys : clé du véhicule + persistance
  server/purchase.lua   [Serveur] callbacks open / testDrive / purchase, event seated
  html/index.html html/style.css html/script.js   [NUI]
  html/i18n.js          [NUI]  copie TELLE QUELLE de /home/claude/i18n/i18n.js
  install/sql.sql       [Serveur]
```

`install/` ne contient **pas** d'items : le script n'a aucun objet propre. La clé est l'objet `carkeys` de pop_inventory (déjà déclaré par pop_inventory) ou le système de clés du serveur (`Config.GiveKeys`). Le README le dit.

### fxmanifest.lua (exact)

```lua
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_vehicleshop'
author 'KL'
description 'POP vehicle shop: catalogue, test drive, purchase'

dependency 'oxmysql'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/preview.lua',
    'client/testdrive.lua',
    'client/nui.lua',
    'client/immersion.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/main.lua',
    'server/plates.lua',
    'server/owned.lua',
    'server/keys.lua',
    'server/purchase.lua',
}

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/script.js', 'html/i18n.js' }

escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }

version '1.0.0'
```

Globales du script : client `VS`, `Preview`, `TestDrive` ; serveur `VS`, `Plates`, `Owned`, `Keys`. Les déclarer dans `.luacheckrc` si luacheck les signale.

---

## 3. Events

Le script passe surtout par des **callbacks** (section 4). Un seul event réseau, plus un event serveur local.

| Nom | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_vehicleshop:server:seated` | client → serveur (`RegisterNetEvent`) | `netId` (integer) | le client est au volant du véhicule acheté → le serveur appelle `Keys.Persist` |
| `pop_vehicleshop:server:purchased` | serveur → serveur (**local** : `TriggerEvent`, jamais `RegisterNetEvent`) | `src`, `{ plate, model, price, payment, shop, netId, identifier }` | crochet pour logs / autres scripts, émis après un achat réussi |

Aucun event `pop_vehicleshop:client:*` : les refus sont notifiés par `Bridge.Notify(src, ...)` (event interne du bridge), les résultats passent par les retours de callbacks.

Règles `seated` : `netId` doit être un integer égal à `pending[src].netId` (livraison en attente de CE joueur, posée par `purchase`), sinon ignoré. Ensuite `Keys.Persist(src, pending[src].plate)` puis `pending[src] = nil`. Filet : `SetTimeout(15000)` posé par `purchase` → si `pending[src]` est toujours cette livraison et que le joueur est connecté (`GetPlayerName(src)`), `Keys.Persist` est appelé et `pending[src]` vidé.

---

## 4. Callbacks (`shared/callback.lua`)

Serveur : `Callback.Register(name, function(source, ...))`. Client : `Callback.Await(name, ...)` dans un thread. Timeout 10 s → `nil` (le client traite `nil` comme un échec).
**Le serveur notifie lui-même chaque refus** (`Bridge.Notify(src, L(cle), 'error')`) ; le client n'affiche rien pour un retour `false`/`nil`.

| Nom | Paramètres (client → serveur) | Retour | Vérifications serveur (dans cet ordre) |
|---|---|---|---|
| `pop_vehicleshop:open` | `shopId` (string) | `true, { cash = n, bank = n }` \| `false` | shop existe (`error`) ; `Bridge.GetIdentifier(src)` non nil (`error`) ; `VS.IsNear(src, shop)` (`too_far`) ; `not VS.IsDead(src)` (`cannot_now`) ; `not busy[src]` (`busy`). Soldes : `Bridge.GetMoney(src, 'cash')`, `Bridge.GetMoney(src, 'bank')` |
| `pop_vehicleshop:testDrive` | `shopId`, `model` (strings) | `true, duration` (secondes = `Config.TestDrive.Duration`) \| `false` | shop + `VS.GetVehicle(shop, model)` (`error`) ; near (`too_far`) ; dead (`cannot_now`) ; busy (`busy`) ; cooldown : `reste = Config.TestDrive.Cooldown - (os.time() - (lastTest[src] or 0))`, si `reste > 0` → `L('cooldown', reste)` ; puis `lastTest[src] = os.time()` |
| `pop_vehicleshop:purchase` | `shopId`, `model`, `colorIndex` (integer, 1-based), `payment` (`'cash'` \| `'bank'`) | `true, { netId = n, plate = 'POP 1234', color = colorIndex }` \| `false` | voir 4.1 |

### 4.1 Déroulé de `purchase` (server/purchase.lua)

1. Types : `shopId`/`model` strings de 1 à 32 car. ; `math.type(colorIndex) == 'integer'` et `Config.Colors[colorIndex] ~= nil` ; `payment == 'cash' or payment == 'bank'`. Sinon `error`.
2. `shop = VS.GetShop(shopId)`, `veh = VS.GetVehicle(shop, model)` (modèle dans le catalogue de **cette** concession). Sinon `error`.
3. Verrou : si `busy[src]` → `busy` ; sinon `busy[src] = true`. **Toute sortie** (succès, refus, erreur Lua) libère le verrou : corps dans une fonction appelée par `pcall`, `busy[src] = nil` après ; erreur Lua → `error`.
4. `Bridge.GetIdentifier(src)` non nil (`error`) ; `VS.IsNear` (`too_far`) ; `not VS.IsDead` (`cannot_now`) ; OneSync actif (`error`).
5. Point de livraison : `spot, spotIndex = VS.FindFreeSpot(shop)` → `nil` = `no_spot` (rien n'est payé). Libre = non réservé et aucun véhicule de `GetAllVehicles()` à < 3,0 m. Le point trouvé est réservé 10 s (`reserved[shop.id][spotIndex] = GetGameTimer() + 10000`).
6. Plaque : `plate = Plates.Generate()` → `nil` = `error`.
7. Paiement : `price = veh.price` (config serveur, jamais du client) ; `Bridge.RemoveMoney(src, payment, price, 'pop_vehicleshop')` → false = `not_enough_money`.
8. Apparition : `entity, netId = VS.Spawn(veh, spot, plate, colorIndex)` (4.2) → échec = remboursement `Bridge.AddMoney(src, payment, price, 'pop_vehicleshop refund')` + `spawn_failed`.
9. Vente : `MySQL.insert.await('INSERT INTO pop_vehicleshop_sales (identifier, plate, model, price, payment, shop) VALUES (?, ?, ?, ?, ?, ?)', {...})` → échec (ex. plaque en double) = `DeleteEntity(entity)` + remboursement + `spawn_failed`.
10. `Owned.Register(src, identifier, veh.model, plate, colorIndex)` (échec = log debug, l'achat reste valide).
11. `Keys.Give(src, plate, veh.label or veh.model, netId)`.
12. `pending[src] = { netId = netId, plate = plate }` + filet 15 s (section 3). Libérer la plaque réservée en mémoire (`Plates.Release(plate)`).
13. `TriggerEvent('pop_vehicleshop:server:purchased', src, {...})`, retour `true, { netId, plate, color }`. Le message de succès est affiché par le **client** (il connaît le nom natif du véhicule, 4.3).

### 4.2 Apparition serveur (`VS.Spawn`)

- OneSync vérifié au démarrage : `VS.OneSync = GetConvar('onesync', 'off') ~= 'off'` ; sinon une ligne console.
- `hash = GetHashKey(veh.model)` ; `vtype = VS.GetCategory(veh.category).type or 'automobile'` (`'bike'` pour les motos).
- `entity = CreateVehicleServerSetter(hash, vtype, spot.x, spot.y, spot.z, spot.w)` ; attendre `DoesEntityExist(entity)` max 3 s (`Wait(50)`). Absent → échec (`nil`).
- `SetVehicleNumberPlateText(entity, plate)` ; `SetVehicleColours(entity, c.primary, c.secondary)` (c = `Config.Colors[colorIndex]`).
- Retour `entity, NetworkGetNetworkIdFromEntity(entity)`.

### 4.3 Côté client après `purchase` réussi (client/main.lua `VS.Deliver(data, label)`)

`VS.CloseShop(true)` ; `DoScreenFadeOut(250)` (attendre `IsScreenFadedOut`, max 1 s) ; attendre `NetworkDoesEntityExistWithNetworkId(netId)` max 5 s (`Wait(50)`) ; `veh = NetToVeh(netId)` ; `TaskWarpPedIntoVehicle(ped, veh, -1)` ; `NetworkRequestControlOfEntity(veh)` ; ré-appliquer `SetVehicleColours` (couleur `color`) et `SetVehicleNumberPlateText(veh, plate)` ; `DoScreenFadeIn(250)` ; `Bridge.Notify(L('purchase_success', label, plate), 'success')` ; `TriggerServerEvent('pop_vehicleshop:server:seated', netId)`.
Si le véhicule n'apparaît pas en 5 s : `DoScreenFadeIn(250)` + `Bridge.Notify(L('delivery_wait'), 'info')`, pas d'event (le filet serveur appelle `Keys.Persist`).

---

## 5. NUI

`html/index.html` charge `style.css`, puis `i18n.js` (copie telle quelle : fournit `T()`, `I18n.apply()`, `data-i18n` / `data-i18n-title`, pose `dir="rtl"` et `.is-rtl`, appelle `pop:ready` au chargement), puis `script.js`. Aucun texte en dur : tout via `data-i18n="cle"` ou `T('cle', ...)`. Le nom de la concession, les catégories et les véhicules viennent du message `open`.

### 5.1 Lua → JS (`SendNUIMessage`)

```jsonc
// Ouverture du catalogue, suivie de SetNuiFocus(true, true)
{ "action": "open",
  "locale": "fr",               // Config.Locale, pour Intl.NumberFormat
  "currency": "USD",            // Config.Currency
  "speedUnit": "kmh",           // Config.SpeedUnit : 'kmh' | 'mph'
  "shop": { "id": "pdm", "label": "Premium Deluxe Motorsport" },
  "balance": { "cash": 12500, "bank": 80000 },
  "categories": [ { "id": "compacts", "label": "Compactes" } ],      // ordre Config.Categories, seulement celles qui ont >= 1 véhicule valide
  "vehicles": [ { "model": "blista", "label": "Blista", "category": "compacts", "price": 15000 } ], // modèles valides (IsModelInCdimage + IsModelAVehicle), triés catégorie puis prix
  "colors": [ { "index": 1, "id": "black", "hex": "#0d1116" } ]
}

// Fermeture demandée par le Lua (mort, trop loin, essai lancé, achat réussi, arrêt ressource)
{ "action": "close" }

// HUD d'essai (sans focus), envoyé au début puis chaque seconde
{ "action": "testdrive", "show": true, "remaining": 45 }
{ "action": "testdrive", "show": false }

// Envoyé par le BRIDGE en mode prompt (ni ox_target ni qb-target) : la NUI DOIT l'afficher,
// car le bridge n'affiche plus l'aide native quand la ressource a une ui_page.
{ "action": "pop:prompt", "show": true, "key": "E", "label": "Voir les véhicules", "index": 1, "count": 1 }
{ "action": "pop:prompt", "show": false }
```

Libellé d'un véhicule, résolu **côté client** (`VS.VehicleLabel(entry)`) : `entry.label` de la config, sinon `GetLabelText(GetDisplayNameFromVehicleModel(hash))`, sinon (résultat `'NULL'`) le nom du modèle.

### 5.2 JS → Lua (`RegisterNUICallback`, POST `https://pop_vehicleshop/<nom>`)

| Nom | Corps envoyé | Réponse | Rôle côté client |
|---|---|---|---|
| `select` | `{ "model": "sultan" }` | `{ "ok": true, "stats": { "speed": 214, "speedPct": 66, "accelPct": 58, "brakePct": 47, "seats": 4 } }` \| `{ "ok": false }` | modèle présent dans le catalogue ouvert ; `Preview.Show(model, couleur courante)` ; répond après chargement du modèle |
| `color` | `{ "index": 2 }` | `{ "ok": true }` \| `{ "ok": false }` | index integer valide ; `Preview.SetColor(index)` |
| `rotate` | `{ "delta": 12.5 }` | `"ok"` | delta nombre borné à [-30, 30] ; `Preview.Rotate(delta)` |
| `test` | `{ "model": "sultan", "color": 2 }` | `{ "ok": true }` \| `{ "ok": false }` | `Callback.Await('pop_vehicleshop:testDrive', shop.id, model)` ; si ok : `VS.CloseShop(true)` puis `TestDrive.Start(shop, model, color, duration)` |
| `buy` | `{ "model": "sultan", "color": 2, "payment": "bank" }` | `{ "ok": true }` \| `{ "ok": false }` | `Callback.Await('pop_vehicleshop:purchase', shop.id, model, color, payment)` ; répond à la NUI, puis si ok `VS.Deliver(data, label)` (4.3) |
| `close` | `{}` | `"ok"` | **fourni par le bridge** (rend le focus) ; le client s'y branche avec `Bridge.OnUiClose(function() VS.CloseShop(false) end)` |
| `pop:ready` | `{}` | `{ "locale": {...}, "accent": "..." }` | **fourni par le bridge**, appelé par `i18n.js` |

Le client répond `{ ok = false }` à `select`/`color`/`test`/`buy` si le catalogue n'est pas ouvert ou si une valeur est invalide. `select` : un compteur de requête fait que seule la dernière sélection crée un véhicule (sélections rapides).

### 5.3 Stats (client/preview.lua)

- `ms = GetVehicleModelEstimatedMaxSpeed(hash)` ; `speed = round(ms * 3.6)` (kmh) ou `round(ms * 2.236936)` (mph).
- `speedPct = clamp(ms / 90.0 * 100)` ; `accelPct = clamp(GetVehicleModelAcceleration(hash) / 0.5 * 100)` ; `brakePct = clamp(GetVehicleModelMaxBraking(hash) / 1.5 * 100)` ; `clamp` = entier borné 0–100.
- `seats = GetVehicleModelNumberOfSeats(hash)`.

### 5.4 Interface (html/)

- **Panneau** `.panel` à gauche (`inset-inline-start: 40px`, centré verticalement, largeur 360 px, `max-height: 86vh`, liste défilante). Utiliser les propriétés logiques CSS (`inset-inline-*`, `margin-inline-*`, `padding-inline-*`, `text-align: start`) : en arabe (`dir="rtl"`) le panneau passe à droite sans règle en plus. Le centre de l'écran reste libre (véhicule visible).
- **Contenu**, dans l'ordre : en-tête (nom de la concession + bouton fermer, `data-i18n-title="close"`) ; soldes (`ui_cash` / `ui_card`) ; catégories (onglets) ; liste (`ui_vehicles`, nom + prix ; `ui_empty` si vide) ; fiche : nom, `ui_price`, barres `ui_speed` (+ valeur et `T('unit_' + speedUnit)`), `ui_acceleration`, `ui_braking`, `ui_seats` (nombre) ; `ui_color` (pastilles `hex`, `title` et libellé de la couleur choisie = `T('color_' + id)`) ; `ui_payment` (bascule `ui_cash` / `ui_card` → `'cash'` / `'bank'`, défaut `'bank'`) ; boutons `ui_test` et `ui_buy`. Pied : `ui_hint_rotate` · `ui_hint_close`.
- **Achat** : 1er clic → le bouton affiche `T('ui_confirm_buy', prixFormaté)` pendant 4 s ; 2e clic → POST `buy`, boutons désactivés jusqu'à la réponse. Si le solde du moyen choisi < prix : bouton Acheter désactivé + texte `not_enough_money` (indicatif, le serveur décide).
- **Chargement** : pendant `select`, fiche en état `ui_loading`, boutons désactivés. À l'ouverture : 1re catégorie, 1er véhicule, couleur 1, paiement `'bank'`.
- **Rotation** : glisser la souris hors du panneau → POST `rotate` avec `delta = dx * 0.4` (au plus un envoi toutes les 50 ms).
- **Échap** et bouton fermer : masquer puis POST `close`. Message `close` : masquer sans POST.
- **HUD d'essai** `.testdrive` en haut au centre : `T('ui_test_remaining', 'm:ss')` + `ui_test_hint`.
- **Prompt** `.prompt` (message `pop:prompt`) à droite au milieu de l'écran (côté opposé en RTL via propriétés logiques) : touche dans un carré + `label` + ` (index/count)` si `count > 1`.
- **Prix** : `new Intl.NumberFormat(LANG[locale] || locale, { style: 'currency', currency, maximumFractionDigits: 0 })` avec `LANG = { fr: 'fr-FR', en: 'en-US', es: 'es-ES', de: 'de-DE', ar: 'ar' }`.
- **DA POP** : fond `rgba(10,10,12,.4)` + `backdrop-filter: blur(12px)` (+ `-webkit-`), bordure `1px solid rgba(255,255,255,.1)`, `border-radius: 4px` (comme pop_notify) ; `@import url(https://fonts.cdnfonts.com/css/tt-firs-neue-trl);` police `'TT Firs Neue Trl', 'Segoe UI', Tahoma, sans-serif` ; texte `#fff` (secondaire `rgba(255,255,255,.6)`) ; accent `#5d90ec` (onglet actif, barres, bouton Acheter, couleur choisie) ; pas de rose, pas de dégradé ; une seule animation d'apparition (opacité + translation 12 px, 200 ms). Aucune bibliothèque, aucune police d'icônes.
- **Échelle** : `script.js` pose `--rsp = Math.min(innerWidth / 1920, innerHeight / 1080)` sur `:root` (au chargement et au `resize`) ; `.panel`, `.testdrive`, `.prompt` utilisent `transform: scale(var(--rsp, 1))` (origine côté début de ligne).
- `body` transparent, tout masqué par défaut.

---

## 6. Exports

| Export | Côté | Signature | Retour |
|---|---|---|---|
| `GetSales` | serveur | `exports.pop_vehicleshop:GetSales(identifier)` | `{ { id, identifier, plate, model, price, payment, shop, created_at }, ... }` (50 dernières, plus récentes d'abord), `{}` si rien |
| `IsBusy` | client | `exports.pop_vehicleshop:IsBusy()` | `true` pendant le catalogue ou un essai |

---

## 7. SQL et logique serveur spécifique

Créée au démarrage (`server/main.lua`, dans `MySQL.ready`) **et** fournie dans `install/sql.sql` (même requête) :

```sql
CREATE TABLE IF NOT EXISTS `pop_vehicleshop_sales` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(64)  NOT NULL,
  `plate`      VARCHAR(8)   NOT NULL,
  `model`      VARCHAR(32)  NOT NULL,
  `price`      INT UNSIGNED NOT NULL,
  `payment`    VARCHAR(8)   NOT NULL,
  `shop`       VARCHAR(32)  NOT NULL,
  `created_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `plate` (`plate`),
  KEY `identifier` (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

Puis `Owned.Init()`.

### 7.1 server/owned.lua (seul fichier spécifique aux frameworks : SQL + natives, aucun appel ESX/QBCore)

En-tête du fichier : commentaire qui documente les deux schémas ci-dessous.

- `Owned.Table` : `'owned_vehicles'` \| `'player_vehicles'` \| `nil`.
- `Owned.Init()` : si `Config.RegisterOwned ~= 'auto'` → `nil`. Table candidate selon `Bridge.Framework` : `esx` → `owned_vehicles` ; `qbcore`/`qbox` → `player_vehicles` ; `standalone` → `nil`. Colonnes lues une fois : `SELECT COLUMN_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?`. Table absente ou colonne obligatoire manquante → `nil` + une ligne console.
- `Owned.PlateExists(norm)` → bool : `SELECT 1 FROM <table> WHERE REPLACE(plate, ' ', '') = ? LIMIT 1` (false si `Owned.Table == nil`).
- `Owned.Register(src, identifier, model, plate, colorIndex)` → bool. `props = json.encode({ model = GetHashKey(model), plate = plate, color1 = c.primary, color2 = c.secondary })`.

| Table | Colonnes obligatoires | Colonnes ajoutées si elles existent |
|---|---|---|
| `owned_vehicles` (ESX Legacy et ancien) | `owner` = identifier, `plate`, `vehicle` = props | `type` = `'car'`, `stored` = `0` (véhicule sorti) |
| `player_vehicles` (QBCore / Qbox) | `citizenid` = identifier, `plate`, `vehicle` = nom du modèle, `mods` = props | `license` = `GetPlayerIdentifierByType(src, 'license')`, `hash` = `tostring(GetHashKey(model))`, `state` = `0` (sorti) |

L'INSERT est construit uniquement à partir de cette liste fixe de colonnes.

### 7.2 server/plates.lua

- `Config.PlateFormat` : `#` = chiffre, `@` = lettre A–Z, tout autre caractère gardé tel quel (en majuscules). Tronqué à 8 caractères au démarrage (une ligne console si trop long).
- `Plates.Normalize(p)` = majuscules, espaces retirés.
- `Plates.IsFree(plate)` : libre si absente (comparaison normalisée) de `pop_vehicleshop_sales` (`REPLACE(plate, ' ', '') = ?`), de `Owned.PlateExists`, des véhicules du monde (`GetVehicleNumberPlateText` sur `GetAllVehicles()`), de `exports.pop_vehiclepersistence:IsTracked(plate)` si lancé (pcall), et des plaques en cours d'achat (table mémoire).
- `Plates.Generate()` → plaque libre (max 50 essais, réservée en mémoire) ou `nil`. `Plates.Release(plate)` retire la réservation (appelé en fin d'achat, succès ou échec).

### 7.3 server/keys.lua

- `Keys.Give(src, plate, label, netId)` : si `pop_inventory` lancé → `exports.pop_inventory:GiveItem(src, 'carkeys', 1, { plate = plate, model = label, description = L('key_description', plate) })` dans un `pcall` ; sinon `pcall(Config.GiveKeys, src, plate, netId)`.
- `Keys.Persist(src, plate)` : si `pop_vehiclepersistence` lancé → `exports.pop_vehiclepersistence:OnKeyGranted(src, plate)` dans un `pcall`. Appelé seulement après `seated` (ou le filet 15 s) : l'export demande au client de renvoyer le véhicule conduit, le joueur doit donc être au volant.

---

## 8. config.lua (complet ; commentaires en anglais, français entre parenthèses si utile)

```lua
Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'        -- fr, en, es, de, ar (missing key -> en)
Config.Debug = false
Config.Framework = 'auto'   -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'   -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'   -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'   -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem = 'cash'
Config.Keys = {             -- controls used by the bridge (touches du bridge, PAS les clés de véhicule)
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_vehicleshop
------------------------------------------------------------------------
Config.Currency    = 'USD'       -- price format in the UI (Intl currency code)
Config.SpeedUnit   = 'kmh'       -- 'kmh' | 'mph'
Config.PlateFormat = 'POP ####'  -- # = digit, @ = letter, max 8 characters
Config.UseDistance = 5.0         -- max distance (server check) to the interaction point
Config.RegisterOwned = 'auto'    -- 'auto': also insert into owned_vehicles (ESX) / player_vehicles (QB/Qbox) if found ; false: never

Config.TestDrive = {
    Duration    = 60,     -- seconds
    MaxDistance = 500.0,  -- meters from the test spawn point
    Cooldown    = 120,    -- seconds between two test drives (server side)
}

-- Vehicle keys when pop_inventory is NOT running (server side). With pop_inventory: 'carkeys' item, automatic.
-- Default: known client event of qb-vehiclekeys / qbx_vehiclekeys, otherwise nothing. Edit for your key script.
Config.GiveKeys = function(src, plate, netId)
    if GetResourceState('qb-vehiclekeys') == 'started' or GetResourceState('qbx_vehiclekeys') == 'started' then
        TriggerClientEvent('vehiclekeys:client:SetOwner', src, plate)
    end
end

-- Colors offered (GTA color indexes). Label = locale key 'color_<id>'.
Config.Colors = {
    { id = 'black',  primary = 0,   secondary = 0,   hex = '#0d1116' },
    { id = 'white',  primary = 111, secondary = 111, hex = '#f0f0f0' },
    { id = 'silver', primary = 4,   secondary = 4,   hex = '#a5a9a7' },
    { id = 'grey',   primary = 10,  secondary = 10,  hex = '#4f5459' },
    { id = 'red',    primary = 27,  secondary = 27,  hex = '#c00e1a' },
    { id = 'blue',   primary = 64,  secondary = 64,  hex = '#2354a1' },
    { id = 'green',  primary = 53,  secondary = 53,  hex = '#3a7d3f' },
    { id = 'yellow', primary = 88,  secondary = 88,  hex = '#ffcf20' },
}

-- Categories (labels shown as is, rename freely). type = server spawn type, default 'automobile'.
Config.Categories = {
    { id = 'compacts',    label = 'Compactes' },
    { id = 'sedans',      label = 'Berlines' },
    { id = 'suvs',        label = 'SUV' },
    { id = 'sports',      label = 'Sportives' },
    { id = 'muscle',      label = 'Muscle' },
    { id = 'motorcycles', label = 'Motos', type = 'bike' },
}

-- Dealerships. vehicles: { model, category, price, label? } (no label -> game name).
Config.Shops = {
    {
        id        = 'pdm',
        label     = 'Premium Deluxe Motorsport',
        blip      = { sprite = 326, color = 3, scale = 0.8 },          -- nil = no blip
        interact  = vector4(-56.79, -1098.77, 26.42, 25.0),           -- interaction point (xyz + zone heading)
        display   = vector4(-47.5, -1097.2, 25.4, 120.0),             -- showroom preview spot
        camera    = { coords = vector3(-53.2, -1095.0, 26.9), fov = 50.0 }, -- points at display
        testDrive = vector4(-31.0, -1090.6, 26.0, 330.0),             -- test drive spawn
        delivery  = {                                                 -- purchase spawn points (first free one)
            vector4(-31.0, -1090.6, 26.0, 330.0),
            vector4(-28.6, -1085.6, 26.0, 330.0),
        },
        vehicles = {
            { model = 'blista',    category = 'compacts',    price = 15000 },
            { model = 'brioso',    category = 'compacts',    price = 18000 },
            { model = 'issi2',     category = 'compacts',    price = 14000 },
            { model = 'asea',      category = 'sedans',      price = 12000 },
            { model = 'fugitive',  category = 'sedans',      price = 24000 },
            { model = 'tailgater', category = 'sedans',      price = 30000 },
            { model = 'schafter2', category = 'sedans',      price = 45000 },
            { model = 'cavalcade', category = 'suvs',        price = 35000 },
            { model = 'granger',   category = 'suvs',        price = 38000 },
            { model = 'rocoto',    category = 'suvs',        price = 42000 },
            { model = 'baller2',   category = 'suvs',        price = 55000 },
            { model = 'buffalo',   category = 'sports',      price = 35000 },
            { model = 'sultan',    category = 'sports',      price = 40000 },
            { model = 'elegy2',    category = 'sports',      price = 95000 },
            { model = 'comet2',    category = 'sports',      price = 110000 },
            { model = 'jester',    category = 'sports',      price = 120000 },
            { model = 'dukes',     category = 'muscle',      price = 32000 },
            { model = 'sabregt',   category = 'muscle',      price = 28000 },
            { model = 'gauntlet',  category = 'muscle',      price = 38000 },
            { model = 'dominator', category = 'muscle',      price = 45000 },
            { model = 'faggio',    category = 'motorcycles', price = 3000 },
            { model = 'sanchez',   category = 'motorcycles', price = 8000 },
            { model = 'pcj',       category = 'motorcycles', price = 9000 },
            { model = 'akuma',     category = 'motorcycles', price = 22000 },
            { model = 'bati',      category = 'motorcycles', price = 25000 },
        },
    },
}
```

Note : la décision initiale appelait `Config.Keys` la fonction de clés ; ce nom est déjà pris par les touches du bridge (`Config.Keys.Interact` / `Cancel`). La fonction s'appelle donc **`Config.GiveKeys`**.

Validation au démarrage (server/main.lua, une ligne console par problème, jamais bloquant) : `id` de shop unique ; chaque véhicule a un `model` string, une `category` existante et un `price` entier > 0 (sinon ignoré par `VS.GetVehicle`) ; `PlateFormat` ≤ 8 ; OneSync.

---

## 9. Locales

Fichiers `locales/fr.lua`, `en.lua`, `es.lua`, `de.lua`, `ar.lua` : `Locales['xx'] = { ... }`. **Mêmes clés partout**, `%s` dans le même ordre. `ar.lua` contient `_rtl = true`. Bloc commun (`cancel` … `error`) copié tel quel depuis `templates/pop_base/locales/<langue>.lua`, puis `-- Textes propres au script :`. fr au tutoiement. Le dev Client écrit es/de/ar à partir de fr/en (traductions courtes et naturelles). Vérifier : `lua5.4 tools/check-locales.lua "resources/[pop]/pop_vehicleshop"` → OK.

### Lua (notifications, target, plaque)

| Clé | fr | en |
|---|---|---|
| `open_shop` | Voir les véhicules | Browse vehicles |
| `cannot_now` | Tu ne peux pas faire ça maintenant | You can't do that right now |
| `no_spot` | Le parking de livraison est plein, réessaie dans un instant | The delivery area is full, try again in a moment |
| `spawn_failed` | Livraison impossible, tu as été remboursé | Delivery failed, you have been refunded |
| `purchase_success` | Félicitations ! %s est à toi (plaque %s) | Congratulations! The %s is yours (plate %s) |
| `delivery_wait` | Ton véhicule t'attend devant la concession | Your vehicle is waiting outside the dealership |
| `key_description` | Plaque : %s | Plate: %s |
| `plate_test` | ESSAI | TEST |
| `test_started` | Essai lancé : %s s | Test drive started: %s s |
| `test_ended` | Essai terminé | Test drive over |
| `test_too_far` | Tu es allé trop loin, essai terminé | You went too far, test drive over |
| `test_left` | Tu es sorti du véhicule, essai terminé | You left the vehicle, test drive over |

`plate_test` : 8 caractères max, lettres latines uniquement (une plaque GTA n'affiche pas l'arabe : `ar` = `TEST`). Clés communes utilisées : `too_far`, `not_enough_money`, `cooldown`, `busy`, `error`, `close`.

### NUI

| Clé | fr | en |
|---|---|---|
| `ui_cash` | Espèces | Cash |
| `ui_card` | Carte | Card |
| `ui_vehicles` | Véhicules | Vehicles |
| `ui_empty` | Aucun véhicule | No vehicles |
| `ui_price` | Prix | Price |
| `ui_speed` | Vitesse max | Top speed |
| `ui_acceleration` | Accélération | Acceleration |
| `ui_braking` | Freinage | Braking |
| `ui_seats` | Places | Seats |
| `ui_color` | Couleur | Color |
| `ui_payment` | Paiement | Payment |
| `ui_test` | Essayer | Test drive |
| `ui_buy` | Acheter | Buy |
| `ui_confirm_buy` | Confirmer · %s | Confirm · %s |
| `ui_loading` | Chargement… | Loading… |
| `ui_hint_rotate` | Fais glisser pour tourner | Drag to rotate |
| `ui_hint_close` | Échap pour fermer | Esc to close |
| `ui_test_remaining` | Essai · %s | Test drive · %s |
| `ui_test_hint` | Reste près de la concession | Stay near the dealership |
| `unit_kmh` | km/h | km/h |
| `unit_mph` | mph | mph |
| `color_black` | Noir | Black |
| `color_white` | Blanc | White |
| `color_silver` | Argent | Silver |
| `color_grey` | Gris | Grey |
| `color_red` | Rouge | Red |
| `color_blue` | Bleu | Blue |
| `color_green` | Vert | Green |
| `color_yellow` | Jaune | Yellow |

Chaque couleur ajoutée dans `Config.Colors` demande une clé `color_<id>` dans les 5 langues.

---

## 10. Client : comportement (client/*)

- **main.lua** : `VS = { shop = nil, catalog = nil, busy = false }`. `VS.IsDead()` = `exports.pop_death:isDead()` si lancé (pcall), sinon `IsEntityDead(PlayerPedId())`. Au premier `Bridge.OnPlayerLoaded` (une seule fois) : blips (`AddBlipForCoord`, sprite/couleur/échelle, `SetBlipAsShortRange`, nom = `shop.label`) et une zone par shop : `Bridge.Target.AddBoxZone('pop_vehicleshop:' .. shop.id, shop.interact.xyz, vec3(1.5, 1.5, 2.0), shop.interact.w, { { label = L('open_shop'), icon = 'fas fa-car', distance = 2.0, canInteract = function() return not VS.busy end, onSelect = function() VS.OpenShop(shop) end } })`.
- `VS.OpenShop(shop)` : refuse si `VS.busy` ou mort ; `Callback.Await('pop_vehicleshop:open', shop.id)` ; catalogue construit (mis en cache par shop) ; `VS.shop = shop` ; `VS.busy = true` ; `DisplayRadar(false)` ; `Preview.Start(shop)` ; message `open` ; `SetNuiFocus(true, true)`. Thread de garde `Wait(500)` tant que `VS.shop` est ouvert : mort ou ped à > `Config.UseDistance` de `shop.interact` → `VS.CloseShop(true)`.
- `VS.CloseShop(fromLua)` : si `fromLua`, message `close` + `SetNuiFocus(false, false)` ; `Preview.Stop()` ; `DisplayRadar(true)` ; `VS.shop = nil` ; `VS.busy = false` (`TestDrive.Start` le remet à `true`).
- **preview.lua** : `Preview.Start(shop)` crée la caméra (`CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', camera.coords, 0.0, 0.0, 0.0, camera.fov)`, `PointCamAtCoord` sur `display.xyz` + 0,5 m en z, `SetCamActive`, `RenderScriptCams(true, true, 300, true, true)`). `Preview.Show(model, colorIndex)` → stats \| nil : `RequestModel` (max 5 s), supprime l'ancien véhicule, `CreateVehicle(hash, display.xyz, display.w, false, false)`, `SetVehicleOnGroundProperly`, `FreezeEntityPosition`, `SetEntityInvincible`, `SetVehicleDoorsLocked(veh, 2)`, `SetVehicleDirtLevel(veh, 0.0)`, plaque `L('plate_test')`, couleur, `SetModelAsNoLongerNeeded`. `Preview.SetColor(i)`, `Preview.Rotate(delta)`, `Preview.Stop()` (supprime le véhicule, `RenderScriptCams(false, true, 300, true, true)`, `DestroyCam`).
- **testdrive.lua** : `TestDrive.Start(shop, model, colorIndex, duration)` : `VS.busy = true` ; mémorise la position et le heading du ped (retour) ; fondu 250 ms ; `CreateVehicle(hash, shop.testDrive.xyz, shop.testDrive.w, false, false)`, couleur, plaque `L('plate_test')`, `TaskWarpPedIntoVehicle` ; notif `L('test_started', duration)` ; thread `Wait(500)` : fin si temps écoulé (`test_ended`), distance à `shop.testDrive` > `Config.TestDrive.MaxDistance` (`test_too_far`), `not IsPedInVehicle(ped, veh, false)` (`test_left`), mort (sans notif). Message `testdrive` à chaque nouvelle seconde. `TestDrive.Stop(reasonKey)` : fondu, supprime le véhicule, `SetEntityCoords` + heading au point mémorisé, message `testdrive` `show:false`, notif `reasonKey` si non nil, `VS.busy = false`. Limite connue (README) : véhicule local, les autres joueurs voient le ped sans véhicule.
- **nui.lua** : les 5 `RegisterNUICallback` du script (section 5.2 : `select`, `color`, `rotate`, `test`, `buy`) + `Bridge.OnUiClose(function() VS.CloseShop(false) end)`. Ne pas enregistrer `close` ni `pop:ready` (déjà dans le bridge).
- **Nettoyage** (`onResourceStop` de la ressource, main.lua) : `TestDrive.Stop(nil)` si actif (retour au point mémorisé), `Preview.Stop()`, `RenderScriptCams(false, false, 0, true, true)`, `DisplayRadar(true)`, `DoScreenFadeIn(0)`, `SetNuiFocus(false, false)`, `RemoveBlip` de chaque blip (les zones sont retirées par le bridge).
- `exports('IsBusy', function() return VS.busy end)`.

## 11. Serveur : état et nettoyage (server/*)

- `server/main.lua` : `VS.GetShop(id)`, `VS.GetVehicle(shop, model)` (entrée valide du catalogue de ce shop, ou nil), `VS.GetCategory(id)`, `VS.IsNear(src, shop)` = `Bridge.IsNear(src, shop.interact, Config.UseDistance)`, `VS.IsDead(src)` = `Bridge.IsDead(src)` ou `exports.pop_death:isDead(src)` si lancé (pcall), `VS.FindFreeSpot(shop)`, `VS.Spawn(...)`, `VS.OneSync`. Création SQL, `Owned.Init()`, validation config, `exports('GetSales', ...)`.
- Tables mémoire indexées par `src` (dans purchase.lua) : `busy`, `lastTest`, `pending`. `busy` et `pending` vidées dans `Bridge.OnPlayerDropped` et `Bridge.OnPlayerUnloaded` ; `lastTest` vidée au drop seulement.
- Logs uniquement si `Config.Debug`.

---

## 12. Règles de sécurité (vérifiées côté serveur ; l'auditeur coche chaque ligne)

1. Chaque callback et l'event `seated` utilisent `source` (jamais un id envoyé par le client) ; limite d'appels du système de callbacks (`Config.CallbackRateLimit`) conservée.
2. Types stricts : strings bornées (1–32), `colorIndex` integer dans `Config.Colors`, `payment` ∈ {`'cash'`, `'bank'`}, `netId` integer. Toute valeur invalide → refus `error`, aucun effet.
3. `shopId` connu, `model` présent dans le catalogue de **cette** concession ; prix lu dans la config serveur, jamais reçu du client.
4. Distance `Bridge.IsNear(src, shop.interact, Config.UseDistance)` sur `open`, `testDrive` et `purchase`.
5. Mort refusée (`Bridge.IsDead` + pop_death si lancé) sur `open`, `testDrive`, `purchase`.
6. Verrou par joueur `busy[src]` sur `purchase`, libéré sur toutes les sorties (pcall).
7. Paiement uniquement par `Bridge.RemoveMoney` (vérifie le solde) **avant** l'apparition ; remboursement `Bridge.AddMoney` si l'apparition ou l'enregistrement échoue ; point de livraison et plaque vérifiés **avant** le paiement.
8. Cooldown d'essai côté serveur (`Config.TestDrive.Cooldown`), posé au moment de l'autorisation.
9. Plaque générée par le serveur, unique (table propre, table du framework, monde, persistance, achats en cours) + `UNIQUE` SQL ; posée côté serveur.
10. Véhicule acheté créé **côté serveur** uniquement ; le client ne crée que des véhicules locaux non réseau (aperçu, essai), qui ne donnent ni clé ni propriété.
11. Clé donnée uniquement dans le déroulé `purchase` (aucun event « donne-moi une clé ») ; `OnKeyGranted` uniquement pour la livraison en attente de ce joueur (`pending[src].netId`).
12. Requêtes SQL paramétrées (`?`) ; noms de tables et de colonnes de `owned.lua` issus d'une liste fixe.
13. Aucun appel direct à ESX / QBCore / Qbox / inventaires tiers hors `bridge/`. Seuls appels directs autorisés : exports POP documentés (`pop_inventory:GiveItem`, `pop_vehiclepersistence:OnKeyGranted` / `IsTracked`, `pop_death:isDead`) et `Config.GiveKeys`, toujours derrière `GetResourceState(...) == 'started'` + `pcall`.

## 13. Vérifications avant push

`luacheck "resources/[pop]/pop_vehicleshop"` (0/0), `luac5.4 -p` sur chaque `.lua`, `node --check` sur `html/*.js`, `lua5.4 tools/check-locales.lua "resources/[pop]/pop_vehicleshop"` OK, captures NUI fr et ar (RTL), test en jeu ESX : essai, achat espèces et carte, solde insuffisant, parking plein, clé `carkeys`, persistance, ligne dans `owned_vehicles`.

## 14. Amendement du Chef 2 (PRIORITAIRE sur les sections ci-dessus)
**Véhicule d'essai réseau, créé par le serveur** (un véhicule local est invisible pour les autres joueurs : le ped « conduirait dans le vide »).
- Callback `pop_vehicleshop:testDrive(shopId, model, color)` : mêmes contrôles qu'avant (+ `color` index valide dans `Config.Colors`, sinon 1) ; le serveur choisit le point `shop.testDrive` (s'il est occupé à < 3 m : point de livraison libre via la même fonction que l'achat, sinon `L('no_spot')` et `false`) ; crée le véhicule avec `VS.Spawn(model, coords)` ; plaque `L('plate_test')` posée côté serveur (`SetVehicleNumberPlateText`) ; mémorise `tests[src] = { veh = entity, expires = os.time() + Duration + 5 }`. Retour : `true, duration, netId`.
- Aucune clé ni persistance n'est donnée pour ce véhicule (pas de carkeys, pas d'OnKeyGranted, pas d'écriture SQL).
- Nouvel event client → serveur `pop_vehicleshop:server:endTest` (sans paramètre) : le serveur supprime `tests[src].veh` s'il existe (`DeleteEntity`) et vide l'entrée. Le serveur supprime aussi le véhicule : à l'expiration (thread serveur `Wait(5000)` seulement tant que `tests` n'est pas vide), à `playerDropped`, et à `onResourceStop`.
- Client `TestDrive.Start(shop, model, colorIndex, duration, netId)` : attend l'entité (`NetworkDoesEntityExistWithNetworkId`, bornée 5 s), applique la couleur, s'installe au volant (`TaskWarpPedIntoVehicle`), même surveillance qu'avant (temps, distance, sortie, mort). `TestDrive.Stop(reasonKey)` : fondu, `TriggerServerEvent('pop_vehicleshop:server:endTest')`, retour au point mémorisé, HUD masqué, notif. Le client ne supprime pas le véhicule lui-même (le serveur le fait).
- La limite « les autres joueurs voient le ped sans véhicule » est supprimée du README.
- Sécurité (ajout section 12) : un seul essai à la fois par joueur (`tests[src]` existant → `busy`) ; `endTest` n'agit que sur le véhicule de `tests[src]`.

## 15. Immersion (29/11/2026, PRIORITAIRE ; voir `docs/direction-artistique.md`, section « Immersion »)
- **Couleur côté serveur** : `VS.Spawn` pose `SetVehicleColours` sur l'entité serveur (index validé dans `Config.Colors`, sinon le premier) pour l'essai et l'achat ; le client la réapplique seulement.
- **Véhicule acheté** : `SetEntityOrphanMode(entity, 2)` côté serveur (gardé si le propriétaire réseau se déconnecte ; pop_vehiclepersistence le reprend). Jamais pour le véhicule d'essai.
- **Fondu de 300 ms** (`VS.FADE_MS`) pour toute téléportation : début / fin d'essai, livraison.
- **Vendeur PNJ** (`client/immersion.lua`) : `Config.Shops[i].seller = { model, coords = vector4 }`. Un seul thread `Wait(1500)` : PNJ local (non réseau), figé, invincible, sans réaction, scénario `WORLD_HUMAN_CLIPBOARD`, créé à < 60 m et supprimé au-delà. « Voir les véhicules » est posé dessus (`Bridge.Target.AddLocalEntity`, retiré à sa suppression). Il se tourne vers le joueur à l'ouverture. Sans `seller` : zone sur `interact` comme avant. Le serveur vérifie toujours la distance à `shop.interact` (le PNJ doit en rester proche).
- **Signature du contrat** : achat confirmé dans la NUI → panneau fermé (focus rendu) → `Bridge.Progress(L('progress_signing'), Config.SignDuration, { anim = missfam4/base flag 49, canCancel = true })` avec `p_amb_clipboard_01` en main gauche (bone 36029, chargé à ce moment, supprimé à la fin). Annulé → catalogue rouvert sur le même véhicule (couleur et paiement gardés), rien n'est payé. Signé → callback `pop_vehicleshop:purchase` inchangé côté sécurité.
- **Facture papier** : le retour du callback `purchase` contient aussi `price`, `payment`, `shop` (libellé) et `date` (`os.time()`), lus côté serveur. La NUI reçoit `{ action = 'receipt', data = { shop, vehicle, plate, price, payment, date, locale, currency, duration } }` et affiche un ticket clair à droite (à gauche en RTL), légèrement incliné, chiffres en police mono, filet `#5d90ec`, mention « Clés remises » ; disparaît après `Config.ReceiptDuration` (fondu 150 ms).
- **Barre de progression** : la NUI affiche `pop:progress` (carte verre sombre en bas au centre, filet `#5d90ec`, « [X] Annuler »).
- Nouvelles clés de langue : `progress_signing`, `ui_receipt_title`, `ui_receipt_vehicle`, `ui_receipt_plate`, `ui_receipt_price`, `ui_receipt_payment`, `ui_receipt_date`, `ui_receipt_keys`.

## 16. Corrections d'audit (29/11/2026)
- **Points de parking** : `VS.ReleaseSpot(shop, spot)` retire la réservation ; achat et essai gardent le point dans `ctx.spot` et le libèrent dès que l'opération ne se termine pas par un succès. Avant `FindFreeSpot`, contrôle `Bridge.GetMoney(src, payment) < price` → `not_enough_money` (`RemoveMoney` reste le juge).
- **Essai** : plaque propre à chaque essai (`L('plate_test'):sub(1, 4) .. math.random(1000, 9999)`, hors `Plates`), gardée dans `tests[src].plate` ; `removeTest` la fait oublier à pop_vehiclepersistence (`IsTracked` puis `Forget`, en pcall). Le callback `testDrive` renvoie en 4e valeur le point réellement utilisé `{ x, y, z, w }`, base de la distance max côté client (repli `shop.testDrive`, puis `shop.delivery[1]`). Catalogue fermé pendant l'attente : `endTest` et `{ ok = false }`.
- **Achat lent ou refusé** : délai du callback dépassé (`nil`) → `delivery_wait` côté client ; achat de plus de 8 s → `delivery_wait` aussi envoyé par le serveur. Refus du serveur → catalogue rouvert sur le même véhicule, couleur et paiement.
- **Déconnexion** : `GetPlayerName(src)` testé juste avant `RemoveMoney`. Filet de 15 s : acheteur parti avant d'être au volant → véhicule supprimé et, s'il a été inscrit, `Owned.MarkStored(plate)` (`stored` / `state` = 1).
- **Après l'INSERT de la vente** : `Owned.Register`, `Keys.Give` et l'event `purchased` sont en pcall ; le callback renvoie toujours `true, data`, avec `keys` = résultat réel de `Keys.Give` (la facture masque « Clés remises » si `false`).
- **Plaques** : réservation mémoire posée avant les requêtes SQL (retirée si la plaque est prise) ; requêtes `WHERE plate = ? OR plate = ?` (plaque formatée et sans espace) au lieu de `REPLACE(...)`.
- **Config** : `Config.GiveKeys` utilise `exports.qbx_vehiclekeys:GiveKeys(src, entity)` (pcall) si lancé, sinon l'event de qb-vehiclekeys. Libellés de catégories par défaut en anglais, renommables.
- **NUI** : `accent = Config.AccentColor` dans le message `open` ; `pop:notify` affiché en petite carte verre sombre (filet `#5d90ec`) qui disparaît seule ; bord bas de la facture droit (plus de dégradé dentelé). `Preview.Show` libère le modèle quand une sélection plus récente arrive.
- **README** : tout modèle de la config doit être streamé sur le serveur.
