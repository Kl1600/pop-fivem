# pop_computer : cahier des charges

Version du 20/12/2026. Contrat commun des devs Serveur, Client et NUI, qui travaillent en parallèle : **les noms écrits ici sont définitifs**. Toute question ouverte se trouve en section 14 ; en cas de doute, on suit ce fichier, puis `docs/standard-international.md`, puis `templates/pop_base/README.md`.

## 0. Résumé

Ordinateur de bureau en jeu, système **« POP OS »**, dans l'esprit d'un bureau macOS : barre de menus en haut, Dock en bas, fenêtres déplaçables, réductibles et agrandissables, fond d'écran. **Aucun nom, icône, police ni fond d'Apple** (pas de pomme, pas de « Finder », pas de feux tricolores copiés, pas de police SF). On l'ouvre en interagissant avec le prop `computer` (déjà streamé par cette ressource) placé dans les entreprises et les maisons : positions en config, ou objet posable par les joueurs.

Fonctionnalités (V1, rien de plus) :

| Appli | id | Ce qu'elle fait | Stockage |
|---|---|---|---|
| Fichiers | `files` | Liste des documents texte du personnage : créer, ouvrir, renommer, supprimer, rechercher | SQL |
| Éditeur | `editor` | Ouvre un document de Fichiers, l'édite, l'enregistre (pas d'icône au Dock tant qu'il est fermé) | SQL |
| Notes | `notes` | Notes courtes, épinglables, enregistrement automatique | SQL |
| Navigateur | `browser` | Pages internes : **Annuaire** des entreprises (ouvert/fermé, téléphone, GPS) et **Petites annonces** | config + SQL |
| Mail | `mail` | Messagerie interne entre personnages : réception, envoyés, écrire, répondre, supprimer | SQL |
| Gestion | `management` | Affiche l'interface de `pop_management` dans une fenêtre, seulement si `pop_management` est lancé | aucun (pop_management) |
| Calculatrice | `calculator` | Calculs simples (+ − × ÷ %, virgule, signe), sans `eval` | aucun |
| Réglages | `settings` | Fond d'écran, adresse mail du personnage, version de POP OS | SQL |
| Applis tierces | libre | Ajoutées par d'autres ressources via `exports.pop_computer:RegisterApp` (même principe que pop_tablet) | ressource appelante |

Les données suivent le **personnage** (`Bridge.GetIdentifier`), pas l'ordinateur : n'importe quel ordinateur donne accès à ses propres documents, notes et mails. Un ordinateur n'est utilisable que par **un joueur à la fois**.

## 1. Règles (non négociables)

1. ESX (Legacy et ancien), QBCore, Qbox, standalone via `Bridge.*` (copie exacte de `templates/pop_base`). Aucun appel direct à un framework, un inventaire ou un target hors de `bridge/`. On ne modifie jamais `bridge/`, `shared/callback.lua`, `shared/locale.lua`, `web/kit/`.
2. Seule dépendance obligatoire : `oxmysql`. ox_lib n'est pas utilisé. `pop_management` est facultatif (`GetResourceState`).
3. 5 langues : `fr`, `en`, `es`, `de`, `ar` (RTL), mêmes clés partout, `en` = secours. Aucun texte en dur dans le Lua, le JS ou le HTML. Le serveur répond par des **clés** d'erreur (`err = 'mail_unknown_address'`), la NUI traduit. Jamais de tiret long (—) dans un texte affiché.
4. ~0,00 ms au repos, client et serveur (section 11). Aucune boucle `Wait(0)` permanente.
5. Le serveur est seul juge : session ouverte, distance, propriétaire, tailles, quotas, anti-spam, argent, objets.
6. Aucun script payant tiers comme source (ni code, ni visuel). Icônes, fonds et logo POP OS : créations de l'équipe.
7. Style : verre sombre POP (`rgba(10,10,12,.4)` + `blur(12px)`, bordure blanche 10 %, rayon 4 à 8 px), accent `#5d90ec`, police `'TT Firs Neue', 'Segoe UI', Tahoma, sans-serif`, fondus de 150 ms, pas de rose, pas de dégradé dans les composants (les fonds d'écran sont des images).

## 2. Arborescence exacte

Départ : `cp -r templates/pop_base/* "resources/[pop]/pop_computer/"` **sans écraser** `stream/` (le prop `computer` est utilisé aussi par pop_management en style `80s` : ne jamais le renommer ni le supprimer).

```
resources/[pop]/pop_computer/
  fxmanifest.lua          (section 2.1)
  config.lua              (section 9)
  SPEC.md  README.md      README en + fr (installation en 3 étapes, config, exports, events)
  stream/computer.ydr     existant, inchangé
  stream/computer.ytyp    existant, inchangé
  bridge/client.lua       copie exacte de pop_base
  bridge/server.lua       copie exacte de pop_base
  shared/callback.lua     copie exacte de pop_base
  shared/locale.lua       copie exacte de pop_base
  shared/computer.lua     constantes partagées : Computer.Limits, Computer.NativeApps, Computer.AdCategories, Computer.Version
  locales/en.lua fr.lua es.lua de.lua ar.lua     (les fichiers it, pt, nl, pl, tr de pop_base sont supprimés)
  client/props.lua        apparition/disparition des props selon la distance, options de target
  client/main.lua         ouverture/fermeture, focus NUI, animation, surveillance (distance, mort), heure du jeu
  client/placement.lua    pose d'un ordinateur (objet ou commande admin)
  client/nui.lua          tous les RegisterNUICallback (relais vers le serveur + actions locales)
  server/common.lua       table Computer = {} : sessions, Computer.Guard, nettoyage des textes, utilitaires
  server/db.lua           création des tables, purge au démarrage, toutes les requêtes oxmysql
  server/main.lua         ouverture/fermeture, ordinateurs posés, objet utilisable, commande admin, joueurs
  server/docs.lua         Fichiers, Éditeur, Notes, Réglages
  server/mail.lua         Mail
  server/web.lua          Annuaire, Petites annonces
  server/apps.lua         API d'applis tierces et exports serveur
  install/sql.sql         même SQL que server/db.lua
  install/items_ox.lua  install/items_qb.lua  install/items_esx.sql
  install/images/pop_computer.png
  web/index.html
  web/kit/pop.css  web/kit/pop.js  web/kit/glass.css      copie exacte de pop_base
  web/style.css           tout le style de POP OS
  web/js/core.js          OS : état, appels Lua (OS.api), traduction, dates, utilitaires (escape, debounce)
  web/js/wm.js            gestionnaire de fenêtres (section 5.3)
  web/js/desktop.js       démarrage, bureau, barre de menus, Dock, dialogues, horloge
  web/js/apps/files.js  editor.js  notes.js  browser.js  mail.js  management.js  calculator.js  settings.js  external.js
  web/img/logo.svg        logo POP OS (original)
  web/img/icons/<id>.svg  une icône par appli native (originales, style ligne, fond carré arrondi sombre)
  web/img/wallpapers/<id>.webp   6 fonds (section 9 : Config.Wallpapers), <= 300 Ko chacun, 1920x1080
```

### 2.1 fxmanifest.lua

```lua
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_computer'
author 'KL'
description 'POP OS desktop computer'

dependency 'oxmysql'

data_file 'DLC_ITYP_REQUEST' 'stream/computer.ytyp'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/props.lua', 'client/main.lua', 'client/placement.lua', 'client/nui.lua' }
server_scripts {
    '@oxmysql/lib/MySQL.lua', 'bridge/server.lua',
    'server/common.lua', 'server/db.lua', 'server/main.lua',
    'server/docs.lua', 'server/mail.lua', 'server/web.lua', 'server/apps.lua',
}

ui_page 'web/index.html'
files { 'web/index.html', 'web/**' }

escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }

version '1.0.0'
```

## 3. Ordinateurs : identifiants, ouverture, pose

### 3.1 Identifiant d'ordinateur (`computerId`, chaîne)

- Ordinateur de la config : `'c' .. index` dans `Config.Computers` (ex. `'c1'`).
- Ordinateur posé (SQL) : `'p' .. id` (ex. `'p42'`).
- Le serveur valide avec `^[cp]%d+$` puis retrouve les coordonnées **chez lui** (jamais celles du client).

### 3.2 Ouverture (déroulé)

1. `client/props.lua` fait apparaître le prop (objet local, non réseau, figé) quand le joueur est à moins de `Config.SpawnDistance`, et ajoute `Bridge.Target.AddLocalEntity(entity, options)` :
   - `{ label = L('use_computer'), icon = 'fas fa-desktop', distance = Config.InteractDistance, canInteract = not open, onSelect = Open(computerId) }`
   - ordinateurs posés seulement : `{ label = L('pickup_computer'), icon = 'fas fa-hand', distance = Config.InteractDistance, canInteract = entry.mine or isAdmin, onSelect = Pickup(computerId) }`
   Sans ox_target ni qb-target, le bridge affiche le prompt « [E] Utiliser l'ordinateur ».
2. Client : refuse si `Bridge.IsBusy()` ou déjà ouvert. Appelle `Callback.Await('pop_computer:open', computerId)`.
3. Serveur (section 12) : vérifie, réserve l'ordinateur, crée la session, renvoie le contenu de démarrage.
4. Client : tourne le ped vers le prop (`TaskTurnPedToFaceEntity`, 800 ms), lance `Config.Animation` en boucle (flag 49), `SetNuiFocus(true, true)`, envoie `open` à la NUI.
5. La NUI affiche l'écran de démarrage (logo POP OS, 800 ms), puis le bureau.

### 3.3 Fermeture

- Échap (géré par `web/kit/pop.js`, qui appelle `close`), menu POP > « Éteindre », ou fermeture forcée.
- `Bridge.OnUiClose` (client) : arrête l'animation, envoie `close` à la NUI, `TriggerServerEvent('pop_computer:server:close')`.
- Le client ferme aussi seul si : distance au prop > `Config.InteractDistance + 1.5`, joueur mort, prop disparu (vérifié dans le thread de surveillance, `Wait(500)`, qui n'existe que pendant l'ouverture).
- Le serveur libère la session à `pop_computer:server:close`, à `Bridge.OnPlayerUnloaded` et à `Bridge.OnPlayerDropped`.

### 3.4 Objet posable

- Objet `Config.Placeable.Item` (`pop_computer`) enregistré par `Bridge.RegisterUsableItem`. À l'usage : le serveur vérifie `Bridge.HasItem`, le quota, puis envoie `pop_computer:client:startPlacement`.
- `client/placement.lua` : prop fantôme (alpha 150, sans collision) au point visé par la caméra (raycast <= 4 m), molette ou flèches gauche/droite = rotation 5°, `Config.Keys.Interact` = poser, `Config.Keys.Cancel` = annuler, texte d'aide natif `L('place_help')`. Boucle `Wait(0)` **seulement pendant la pose**, arrêtée à la validation, à l'annulation, à la mort ou après 60 s.
- Validation : `Callback.Await('pop_computer:place', { x, y, z, h })`. Le serveur revérifie tout et retire l'objet **avant** l'insertion SQL ; si l'insertion échoue, il rend l'objet.
- Ramasser : `pop_computer:pickup` (propriétaire ou admin), `Bridge.CanCarry` puis suppression SQL puis `Bridge.AddItem`. Si quelqu'un l'utilise, sa session est fermée (`pop_computer:client:close`).
- Commande admin `/pop_computer_place` (`Bridge.IsAdmin`) : même pose sans objet ni quota, propriétaire `'__admin'`.
- Si `Config.Placeable.Enabled = false` ou `Bridge.Inventory == 'none'` : pas d'objet ; seule la commande admin reste.

## 4. Contrat client <-> serveur

Convention : callbacks `pop_computer:<domaine>:<action>` via `shared/callback.lua` (anti-spam `Config.CallbackRateLimit`). Réponse **toujours** une table : `{ ok = true, ... }` ou `{ ok = false, err = '<clé de locale>' }`. Timeout (nil) = le client renvoie `{ ok = false, err = 'error' }` à la NUI.

« Session » = callback refusé sans session ouverte valide (`Computer.Guard`, section 12).

### 4.1 Callbacks (client -> serveur)

| Nom | Paramètres | Retour (si `ok`) | Session |
|---|---|---|---|
| `pop_computer:getPlaced` | aucun | `{ ok, admin = bool, items = { { id = 'p42', x, y, z, h, mine = bool }, ... } }` | non |
| `pop_computer:open` | `computerId` | `{ ok, boot = Boot }` (4.4) | crée |
| `pop_computer:place` | `{ x, y, z, h }` (nombres) | `{ ok, id = 'p42' }` | non |
| `pop_computer:pickup` | `computerId` (`'p..'`) | `{ ok }` | non |
| `pop_computer:docs:list` | `{ kind = 'doc' \| 'note', q = string? }` | `{ ok, items = { { id, title, pinned, updated_at, preview } } }` (preview = 80 premiers caractères ; tri : épinglées puis `updated_at` desc) | oui |
| `pop_computer:docs:get` | `{ id }` | `{ ok, doc = { id, kind, title, body, pinned, updated_at } }` | oui |
| `pop_computer:docs:save` | `{ id = number?, kind, title, body, pinned = bool? }` (sans id = création) | `{ ok, id, updated_at }` | oui |
| `pop_computer:docs:delete` | `{ id }` | `{ ok }` | oui |
| `pop_computer:settings:set` | `{ wallpaper }` | `{ ok }` | oui |
| `pop_computer:mail:list` | `{ folder = 'inbox' \| 'sent', before = id? }` (30 par page) | `{ ok, items = { { id, from, from_label, to, subject, sent_at, read } }, unread, more = bool }` | oui |
| `pop_computer:mail:get` | `{ id }` | `{ ok, mail = { id, from, from_label, to, subject, body, sent_at } , unread }` (marque lu si destinataire) | oui |
| `pop_computer:mail:send` | `{ to, subject, body }` | `{ ok, id }` | oui |
| `pop_computer:mail:delete` | `{ id }` | `{ ok }` | oui |
| `pop_computer:mail:search` | `{ q }` (>= 2 caractères) | `{ ok, items = { 'adresse', ... } }` (8 max, préfixe) | oui |
| `pop_computer:web:directory` | aucun | `{ ok, open = { [index] = bool } }` (index dans `Config.Directory`) | oui |
| `pop_computer:ads:list` | `{ category = string? }` | `{ ok, items = { { id, category, title, body, price, author, created_at, expires_at, mine } } }` (50 plus récentes non expirées) | oui |
| `pop_computer:ads:create` | `{ category, title, body, price = number? }` | `{ ok, id }` | oui |
| `pop_computer:ads:delete` | `{ id }` | `{ ok }` (auteur ou admin) | oui |
| `pop_computer:app:call` | `appId, action, data` | `{ ok, data = table }` (résultat de `onCall`) | oui |

### 4.2 Events client -> serveur

| Nom | Paramètres | Rôle |
|---|---|---|
| `pop_computer:server:close` | aucun | Fin de session (libère l'ordinateur). Ignoré si pas de session. |

Aucun autre event client -> serveur : tout passe par callback.

### 4.3 Events serveur -> client (push, aucun polling)

| Nom | Paramètres | Envoyé à | Effet client |
|---|---|---|---|
| `pop_computer:client:placed` | `{ id, x, y, z, h, mine }` | tous (`-1`, `mine = false`), puis au propriétaire (`mine = true`) | ajoute/remplace l'entrée par `id` |
| `pop_computer:client:removed` | `id` | tous | supprime le prop et sa target |
| `pop_computer:client:startPlacement` | `admin = bool` | le joueur | lance la pose |
| `pop_computer:client:close` | `reasonKey?` | le joueur | ferme l'ordinateur (+ `Bridge.Notify(L(reasonKey))` si fourni) |
| `pop_computer:client:mail` | `{ id, from, from_label, subject, unread }` | destinataire en ligne | ordinateur ouvert : NUI `mail:new` ; fermé et `Config.Mail.NotifyInGame` : notification `L('mail_new_notify', from)` |
| `pop_computer:client:apps` | `apps` (liste `AppInfo`, 4.4) | sessions ouvertes | NUI `apps` |
| `pop_computer:client:appEvent` | `appId, name, data` | le joueur | NUI `app:event` |
| `pop_computer:client:openApp` | `appId, data` | le joueur | NUI `app:open` |

### 4.4 Contenu de démarrage `Boot`

```lua
{
  computer   = 'c1',
  version    = Computer.Version,                    -- '1.0.0'
  lang       = Config.Locale,                       -- pour Intl.DateTimeFormat côté JS
  profile    = { name = 'John Doe', address = 'john.doe@popmail.ls', wallpaper = 'pop_dusk' },
  wallpapers = Config.Wallpapers,
  unread     = 2,
  limits     = Computer.Limits,                     -- compteurs de caractères dans la NUI
  categories = Computer.AdCategories,
  adPrice    = Config.Ads.Price,
  directory  = { { label, info, phone, hasGps = bool }, ... }, -- tiré de Config.Directory (sans coords)
  apps       = { AppInfo, ... },
}
-- AppInfo native   : { id = 'files', native = true }
-- AppInfo gestion  : { id = 'management', native = true, page = 'nui://pop_management/html/index.html?lap=0&theme=2026' }
-- AppInfo tierce   : { id, name (texte déjà traduit), icon (url nui:// ou nom d'icône native), color, page, width, height }
```

`management` n'est dans `apps` que si `GetResourceState(Config.Management.Resource) == 'started'`. Les applis tierces ne figurent que si `jobs` est respecté (`Bridge.HasJob`).

## 5. NUI : architecture (`web/`)

### 5.1 Principes

- **HTML/CSS/JS vanilla, aucun build, aucune bibliothèque, aucun CDN, aucune requête externe.** Chargement : `kit/pop.css`, `style.css`, `kit/pop.js`, `js/core.js`, `js/wm.js`, `js/desktop.js`, puis `js/apps/*.js` (ordre listé en section 2).
- `kit/pop.js` est chargé : il fournit `Pop.post`, `Pop.on`, `Pop.t`, la langue (`pop:ready`), l'accent, **et le HUD du prompt natif** du bridge (indispensable sans ox_target/qb-target). Échap = `close` (ferme tout l'ordinateur, voulu).
- Au repos, `#os` est en `display: none` : aucun fond chargé, aucune minuterie, aucun iframe. À la fermeture : toutes les fenêtres sont détruites (iframes retirés), l'horloge s'arrête.
- **Textes : uniquement `textContent`** ou `data-locale`. `innerHTML` interdit pour toute donnée (documents, mails, annonces, noms). Champs texte avec `dir="auto"`.
- Tailles : `html { font-size: clamp(12px, 1.4vh, 18px) }` et unités `rem` ; s'adapte à toute résolution.
- RTL (`ar`) : `dir="rtl"` posé par le kit ; barre de menus inversée, boutons de fenêtre à droite, Dock centré inchangé, Calculatrice et adresses mail en `dir="ltr"`.
- Une seule couche `backdrop-filter` par plan : barre de menus, Dock, menus ouverts. Les fenêtres ont un fond opaque `#16171b` (pas de flou) pour rester légères.

### 5.2 Bureau

- **Barre de menus** (hauteur 1.75rem, en haut) : à gauche le logo POP OS (menu : « À propos de POP OS », « Réglages », « Éteindre »), le nom de l'appli au premier plan en gras, menu « Fenêtre » (Réduire, Agrandir, Fermer). À droite : nom du personnage, heure du jeu `HH:MM`.
- **Dock** (bas, centré, verre) : `files`, `notes`, `browser`, `mail`, `management` (si présent), `calculator`, `settings`, séparateur, applis tierces, puis `editor` seulement s'il est ouvert. Point sous l'icône = appli ouverte ; pastille = mails non lus. Infobulle = nom de l'appli. Grossissement léger au survol (scale 1.15, 150 ms), pas d'effet loupe.
- **Fond d'écran** : `web/img/wallpapers/<id>.webp` en `background-size: cover`, chargé à l'ouverture seulement.
- **Dialogues** (`OS.dialog.confirm(textKey, args) -> Promise<bool>`, `OS.dialog.alert`) : feuille dans la fenêtre concernée, jamais `window.confirm`.
- **Toast système** (`OS.toast(key, args, type)`) en haut à droite sous la barre de menus, 3 s : confirmations (« Enregistré », « Mail envoyé »).

### 5.3 Gestionnaire de fenêtres (`web/js/wm.js`, objet global `WM`)

| Fonction | Rôle |
|---|---|
| `WM.open(appId, data?)` | Ouvre ou ramène au premier plan (une seule fenêtre par appli). Refus si 8 fenêtres ouvertes (`OS.toast('wm_too_many')`). |
| `WM.close(appId)` | Appelle `app.canClose()` (Promise, ex. document non enregistré), puis `app.unmount()`, retire le DOM. |
| `WM.minimize(appId)` / `WM.restore(appId)` | Masque avec une animation de 150 ms vers l'icône du Dock / la rétablit. |
| `WM.toggleMaximize(appId)` | Remplit le bureau (entre barre de menus et Dock) ; double-clic sur la barre de titre fait pareil. |
| `WM.focus(appId)` | z-index le plus haut, nom dans la barre de menus. |
| `WM.isOpen(appId)` / `WM.closeAll()` | |

Comportements :
- Barre de titre : 3 boutons ronds **monochromes** (gris clair, symbole × − + au survol, accent au survol), à gauche (à droite en RTL), titre centré.
- Déplacement : `pointerdown` sur la barre de titre + `setPointerCapture`, déplacement par `transform: translate()` pendant le glisser (pas de reflow), position bornée pour que la barre de titre reste visible sous la barre de menus.
- Redimensionnement : poignée en bas à droite (bas à gauche en RTL), taille minimale de l'appli (`minWidth`, `minHeight`).
- Ouverture en cascade : décalage de 1.5rem par fenêtre ouverte, à partir du centre.
- Clic sur l'icône du Dock : fermée = ouvre ; réduite = rétablit ; ouverte = premier plan.
- Raccourcis (fenêtre au premier plan) : `Ctrl+S` enregistrer (Éditeur), `Ctrl+W` fermer la fenêtre, `Ctrl+N` nouveau (Fichiers, Notes).
- Positions non mémorisées entre deux ouvertures (simplicité).

Contrat d'une appli (`web/js/apps/<id>.js`) :

```js
OS.apps.register({
  id: 'notes', nameKey: 'app_notes', icon: 'img/icons/notes.svg',
  width: 720, height: 460, minWidth: 420, minHeight: 300,
  dock: true,                       // false pour editor
  mount(win, ctx) {},               // win.body = conteneur ; ctx = { data, api: OS.api, t: Pop.t, dialog, toast, profile }
  unmount() {},                     // retire écouteurs et minuteries
  canClose() { return Promise.resolve(true) },
  onMessage(action, data) {}        // facultatif : mail:new, app:event...
});
```

### 5.4 Applis natives (comportement NUI)

- **Fichiers** : barre latérale « Documents » et « Notes » (ce dernier ouvre l'appli Notes) ; liste triée par date, recherche (`q`, envoyée au serveur, debounce 300 ms) ; boutons Nouveau, Renommer (dialogue avec champ), Supprimer (confirmation). Double-clic = `WM.open('editor', { id })`. Vide : `files_empty`.
- **Éditeur** : champ titre + zone de texte brut (`textarea`, pas de mise en forme), compteur `editor_chars`, bouton Enregistrer et `Ctrl+S`. `canClose` demande confirmation si non enregistré (`editor_unsaved`). Un seul document ouvert ; ouvrir un autre document pose la même question.
- **Notes** : deux colonnes (liste, texte). Enregistrement automatique 1,5 s après la dernière frappe, au plus une requête toutes les 2 s, et à la fermeture. Titre = première ligne (80 car. max côté NUI, coupé à 60 par le serveur). Épingler, supprimer.
- **Navigateur** : barre d'onglets internes Accueil / Annuaire / Petites annonces, boutons précédent/suivant, champ d'adresse **en lecture seule** affichant `pop://` + clé traduite de la page. Pas d'URL libre.
  - Annuaire : cartes `label`, `info`, `phone`, pastille `web_open`/`web_closed` (de `web:directory`, rafraîchi à chaque affichage), bouton GPS si `hasGps` (`web:gps`, local).
  - Petites annonces : filtres par catégorie, liste, bouton « Publier » (formulaire : catégorie, titre, texte, prix facultatif ; coût affiché si `adPrice > 0`), « Contacter » = `WM.open('mail', { compose: { to: author, subject: title } })`, « Supprimer » sur les siennes.
- **Mail** : dossiers Réception / Envoyés, liste paginée (« plus » via `before`), lecture, Répondre (`Re: ` + objet, tronqué à 80), Nouveau (champ « À » avec suggestions `mail:search` après 2 caractères, debounce 300 ms), Supprimer. Mon adresse affichée en bas de la barre latérale (`mail_my_address`).
- **Gestion** : fenêtre 1100x680 contenant `<iframe src="{page}">` créé à l'ouverture, détruit à la fermeture. Aucun relais par pop_computer : la page parle directement à `pop_management` (ses propres callbacks et contrôles). Texte `mgmt_loading` pendant le chargement.
- **Calculatrice** : clavier à l'écran + clavier physique (chiffres, `+ - * / % . , Enter Backspace Escape` : Échap ici n'efface pas, le kit ferme l'ordinateur ; effacement = `Delete` ou bouton C). Calcul par analyseur maison (pas d'`eval` ni `Function`), 12 chiffres significatifs, division par zéro = `calc_error`.
- **Réglages** : section Fond d'écran (vignettes des `wallpapers`, sélection immédiate + `settings:set`), section Compte (nom, adresse mail, lecture seule), section À propos (`about_text` avec la version).
- **Applis tierces** (`external.js`) : section 7.

### 5.5 Messages Lua -> JS (`SendNUIMessage`)

| `action` | Données | Effet |
|---|---|---|
| `open` | `{ boot = Boot, time = { h, m } }` | affiche `#os`, démarrage, bureau |
| `close` | `{}` | `WM.closeAll()`, masque `#os`, arrête l'horloge |
| `time` | `{ h, m }` | heure du jeu (envoyée par le client quand la minute change, depuis le thread de surveillance) |
| `mail:new` | `{ id, from, from_label, subject, unread }` | pastille du Dock + toast `mail_new_toast` + rafraîchit Mail s'il est ouvert |
| `apps` | `{ apps = { AppInfo, ... } }` | met à jour le Dock (ferme la fenêtre d'une appli retirée) |
| `app:event` | `{ appId, name, data }` | `postMessage({ type: 'pop-app:event', name, data })` vers l'iframe si l'appli est au premier plan |
| `app:open` | `{ appId, data }` | `WM.open(appId, data)` |

Messages du kit (`pop:prompt`, `pop:progress`, `pop:notify`, `pop:locale`) : gérés par `kit/pop.js`, ne pas les réutiliser.

### 5.6 Callbacks JS -> Lua (`RegisterNUICallback`, appelés par `OS.api(name, data)` = `Pop.post`)

Tous renvoient `{ ok = true, ... }` ou `{ ok = false, err = 'cle' }`.

| Nom NUI | Données JSON | Côté client |
|---|---|---|
| `pop:ready` | `{}` | bridge (langue + accent), ne pas redéclarer |
| `close` | `{}` | bridge -> `Bridge.OnUiClose` |
| `docs:list` `docs:get` `docs:save` `docs:delete` | comme 4.1 | relais `Callback.Await('pop_computer:' .. name, data)` |
| `settings:set` | `{ wallpaper }` | relais |
| `mail:list` `mail:get` `mail:send` `mail:delete` `mail:search` | comme 4.1 | relais |
| `web:directory` | `{}` | relais |
| `ads:list` `ads:create` `ads:delete` | comme 4.1 | relais |
| `app:call` | `{ appId, action, data }` | relais `Callback.Await('pop_computer:app:call', appId, action, data)` |
| `web:gps` | `{ index }` | local : `SetNewWaypoint` vers `Config.Directory[index].coords` + `Bridge.Notify(L('web_gps_set'))` |

`client/nui.lua` enregistre les relais à partir d'une **liste blanche** (table `RELAY`) ; tout autre nom est ignoré. Le client ne relaie rien si l'ordinateur n'est pas ouvert (`{ ok = false, err = 'error' }`).

## 6. Exports publics

Serveur (`exports.pop_computer:<Nom>`) :

| Export | Retour | Rôle |
|---|---|---|
| `RegisterApp(def)` | `true` \| `false, raison` | section 7 |
| `UnregisterApp(id)` | bool | seulement par la ressource propriétaire |
| `OpenApp(src, appId, data?)` | bool | ordinateur ouvert + appli autorisée -> `pop_computer:client:openApp` ; `data` <= 2 Ko |
| `AppEvent(src, appId, name, data?)` | bool | push vers l'appli ouverte ; `data` <= 1 Ko |
| `IsUsing(src)` | `computerId` \| nil | session en cours |
| `GetMailAddress(src)` | string \| nil | adresse du personnage (créée si absente) |
| `SendMail(to, mail)` | bool | mail système. `to` = source joueur ou adresse ; `mail = { from_label, subject, body }` (texte brut fourni par l'appelant, mêmes limites que 4.1) ; expéditeur `noreply@<Config.Mail.Domain>` |
| `GetApiVersion()` | `1` | |

Client :

| Export | Retour |
|---|---|
| `IsOpen()` | bool |
| `Close()` | ferme l'ordinateur proprement |

## 7. API d'applis tierces (même principe que `pop_tablet/docs/api-applis.md`)

```lua
exports.pop_computer:RegisterApp({
    id       = 'police_records',      -- obligatoire, [a-z0-9_]{3,32}, unique ; préfixer par la ressource
    nameKey  = 'records_name',        -- clé résolue dans texts[Config.Locale], sinon texts.en, sinon name
    name     = nil,                   -- texte brut de secours
    texts    = { en = { records_name = 'Records' }, fr = { records_name = 'Casiers' } },
    icon     = 'nui://pop_police/web/icon.svg', -- ou nom d'icône native
    color    = '#2b2d33',             -- fond de l'icône, facultatif
    page     = 'nui://pop_police/web/records.html',
    width    = 800, height = 520,     -- facultatif (défaut 720 x 480, bornés 360..1400 x 240..900)
    jobs     = { 'police', sheriff = 2 },        -- facultatif, format Bridge.HasJob
    onCall   = function(src, computerId, action, data) return { ok = true } end, -- facultatif
})
```

Règles vérifiées par le serveur :
- `id` unique (doublon d'une autre ressource refusé), pas un id natif (`Computer.NativeApps`).
- `page` et `icon` (si url) commencent par `nui://<GetInvokingResource()>/` ; la page doit figurer dans les `files` de cette ressource.
- `jobs` contrôlé à l'ouverture (liste `apps`) et à chaque `app:call`.
- Retrait automatique à `onResourceStop` de la ressource propriétaire ; les sessions ouvertes reçoivent `pop_computer:client:apps`.
- Enregistrement possible avant ou après le démarrage de pop_computer : l'exemple de README utilise `GetResourceState` + `onServerResourceStart`, sans boucle d'attente.

Côté page de l'appli (iframe `sandbox="allow-scripts"`, sans `allow-same-origin`) :

```js
// la page envoie
window.parent.postMessage({ type: 'pop-app:call', appId: 'police_records', action: 'search', data: { q: 'x' }, id: 12 }, '*')
// elle reçoit
{ type: 'pop-app:init', locale, rtl, accent, data }      // au chargement (data = données de OpenApp ou {})
{ type: 'pop-app:result', id: 12, ok: true, data: ... }
{ type: 'pop-app:event', name, data }
```

`external.js` n'accepte un message que si `event.source === iframe.contentWindow` ; l'`appId` utilisé est **celui de l'iframe**, jamais celui du message. `onCall` : identité (`src`, `computerId`) fournie par POP ; `data` <= 4 Ko (JSON), résultat <= 16 Ko, sinon `{ ok = false, err = 'app_error' }` ; `onCall` est appelé dans un `pcall`. L'appli ne reçoit aucune donnée de POP OS (documents, mails).

## 8. Schéma SQL (`server/db.lua` au démarrage + `install/sql.sql`)

Tables créées par `CREATE TABLE IF NOT EXISTS`, InnoDB, `utf8mb4_unicode_ci`. Dates = epoch secondes serveur (`os.time()`). `owner` = `Bridge.GetIdentifier(src)`.

```sql
CREATE TABLE IF NOT EXISTS `pop_computer_profiles` (
  `owner`      VARCHAR(64)  NOT NULL,
  `address`    VARCHAR(64)  NOT NULL,
  `name`       VARCHAR(64)  NOT NULL,
  `wallpaper`  VARCHAR(32)  NOT NULL DEFAULT '',
  `created_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`owner`),
  UNIQUE KEY `uq_address` (`address`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_documents` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)  NOT NULL,
  `kind`       ENUM('doc','note') NOT NULL DEFAULT 'doc',
  `title`      VARCHAR(60)  NOT NULL,
  `body`       MEDIUMTEXT   NOT NULL,
  `pinned`     TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at` INT UNSIGNED NOT NULL,
  `updated_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner_kind` (`owner`, `kind`, `updated_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_mails` (
  `id`                INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `sender`            VARCHAR(64)  NOT NULL,
  `sender_label`      VARCHAR(40)  NULL,
  `recipient`         VARCHAR(64)  NOT NULL,
  `subject`           VARCHAR(80)  NOT NULL,
  `body`              TEXT         NOT NULL,
  `sent_at`           INT UNSIGNED NOT NULL,
  `read_at`           INT UNSIGNED NULL,
  `sender_deleted`    TINYINT(1)   NOT NULL DEFAULT 0,
  `recipient_deleted` TINYINT(1)   NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_inbox` (`recipient`, `recipient_deleted`, `id`),
  KEY `idx_sent`  (`sender`, `sender_deleted`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_ads` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)  NOT NULL,
  `author`     VARCHAR(64)  NOT NULL,
  `category`   VARCHAR(16)  NOT NULL,
  `title`      VARCHAR(60)  NOT NULL,
  `body`       VARCHAR(500) NOT NULL,
  `price`      INT UNSIGNED NULL,
  `created_at` INT UNSIGNED NOT NULL,
  `expires_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_expires` (`expires_at`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_placed` (
  `id`         INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)   NOT NULL,
  `x`          DECIMAL(10,3) NOT NULL,
  `y`          DECIMAL(10,3) NOT NULL,
  `z`          DECIMAL(10,3) NOT NULL,
  `h`          DECIMAL(6,2)  NOT NULL,
  `created_at` INT UNSIGNED  NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

Règles de données :
- Le profil (et l'adresse) est créé à la **première ouverture** d'un ordinateur. Adresse = `prenom.nom@<Config.Mail.Domain>` : nom du personnage (`Bridge.GetName`) en minuscules, accents retirés, seuls `[a-z0-9]` gardés, mots joints par `.`, 30 caractères max ; vide (ex. nom en arabe) -> `user` + 4 chiffres ; collision -> suffixe `2`, `3`, ... (5 essais, puis `user` + 6 chiffres). Le `name` est mis à jour à chaque ouverture ; l'adresse ne change jamais.
- `wallpaper` vide = `Config.Wallpapers[1]`. Valeur hors de `Config.Wallpapers` (config modifiée) = premier fond.
- Mails supprimés des deux côtés : `DELETE`. Purge au **démarrage seulement** : mails de plus de `Config.Mail.RetentionDays` jours, annonces expirées. Aucune minuterie de purge.
- Toutes les requêtes sont paramétrées (`?`), jamais de concaténation de valeurs.
- Aucun montant d'argent stocké, sauf `price` d'annonce (affichage seulement, aucune transaction).

## 9. `config.lua` (complet, commentaires en anglais, français entre parenthèses)

```lua
Config = {}

-- ===== POP common settings (Réglages communs POP) =====
Config.Locale    = 'fr'      -- 'en' | 'fr' | 'es' | 'de' | 'ar' (missing key falls back to 'en')
Config.Debug     = false
Config.Framework = 'auto'    -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'    -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'    -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'    -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem  = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- ===== Computer (Ordinateur) =====
Config.Model            = 'computer'  -- streamed prop (prop streamé, also used by pop_management)
Config.InteractDistance = 1.5         -- meters
Config.SpawnDistance    = 60.0        -- props appear within this distance (apparition des props)
Config.Animation        = { dict = 'anim@heists@prison_heiststation@cop_reactions', clip = 'cop_b_idle' }

-- Fixed computers (Ordinateurs fixes). jobs = nil: everyone; same format as Bridge.HasJob.
Config.Computers = {
    -- { coords = vector4(-1083.0, -245.9, 37.76, 207.0), jobs = nil },
    -- { coords = vector4(441.8, -978.9, 30.69, 180.0), jobs = { 'police' } },
}

-- Placeable computer item (Objet ordinateur posable)
Config.Placeable = {
    Enabled      = true,
    Item         = 'pop_computer',
    MaxPerPlayer = 2,
}

-- Mail
Config.Mail = {
    Domain        = 'popmail.ls',
    NotifyInGame  = true,   -- notify the recipient when the computer is closed (notifier hors ordinateur)
    RetentionDays = 30,     -- older mails are deleted on server start
}

-- Classified ads (Petites annonces)
Config.Ads = {
    Price        = 0,       -- bank cost to publish, 0 = free (coût de publication, 0 = gratuit)
    DurationDays = 7,
    MaxPerPlayer = 3,
}

-- Business directory (Annuaire des entreprises). Names stay here, not in locales.
-- job: open when at least one employee is on duty. coords: GPS button (facultatif).
Config.Directory = {
    { label = 'Los Santos Police Department', job = 'police',    phone = '911',      info = '', coords = vector3(425.1, -979.5, 30.7) },
    { label = 'Pillbox Hill Medical Center',  job = 'ambulance', phone = '912',      info = '', coords = vector3(298.6, -584.5, 43.3) },
    { label = 'Benny\'s Original Motor Works',job = 'mechanic',  phone = '555-0142', info = '', coords = vector3(-205.7, -1310.6, 31.3) },
}

-- Business management app (Appli Gestion) : shown only if this resource is started.
Config.Management = {
    Resource = 'pop_management',
    Page     = 'html/index.html?lap=0&theme=2026',
}

-- Wallpapers: files web/img/wallpapers/<id>.webp. The first one is the default.
Config.Wallpapers = { 'pop_dusk', 'pop_city', 'pop_coast', 'pop_desert', 'pop_night', 'pop_slate' }
```

Valeurs fixes (pas en config, dans `shared/computer.lua`) :

```lua
Computer = Computer or {}
Computer.Version    = '1.0.0'
Computer.NativeApps = { 'files', 'editor', 'notes', 'browser', 'mail', 'management', 'calculator', 'settings' }
Computer.AdCategories = { 'vehicles', 'realestate', 'jobs', 'services', 'other' }
Computer.Limits = {
    title = 60, docBody = 20000, noteBody = 5000, docsMax = 100, notesMax = 100,
    mailSubject = 80, mailBody = 2000, mailCooldown = 10, -- secondes entre deux envois
    adTitle = 60, adBody = 500, adPriceMax = 99999999,
    appData = 4096, appResult = 16384, openData = 2048, eventData = 1024,
}
```

## 10. Locales (`locales/<lang>.lua`, mêmes clés dans les 5 fichiers)

Clés communes de pop_base à garder : `cancel`, `confirm`, `close`, `interact`, `progress_cancelled`, `no_permission`, `wrong_job`, `too_far`, `not_enough_money`, `missing_item`, `inventory_full`, `cooldown`, `busy`, `error`.
`ar.lua` : `_rtl = true`. Les `%s` / `%d` restent dans le même ordre dans toutes les langues. Tutoiement en fr.

| Clé | fr | en |
|---|---|---|
| `os_name` | POP OS | POP OS |
| `use_computer` | Utiliser l'ordinateur | Use computer |
| `pickup_computer` | Ramasser l'ordinateur | Pick up computer |
| `computer_busy` | Quelqu'un utilise déjà cet ordinateur | Someone is already using this computer |
| `computer_not_found` | Cet ordinateur n'existe plus | This computer no longer exists |
| `computer_closed` | L'ordinateur s'est éteint | The computer shut down |
| `place_help` | ~INPUT_CONTEXT~ Poser  ~INPUT_VEH_DUCK~ Annuler  Molette : tourner | ~INPUT_CONTEXT~ Place  ~INPUT_VEH_DUCK~ Cancel  Wheel: rotate |
| `place_invalid` | Impossible de poser ici | You can't place it here |
| `place_too_close` | Trop près d'un autre ordinateur | Too close to another computer |
| `place_limit` | Tu as déjà posé %d ordinateurs | You already placed %d computers |
| `place_done` | Ordinateur posé | Computer placed |
| `pickup_done` | Ordinateur ramassé | Computer picked up |
| `booting` | Démarrage... | Starting... |
| `menu_about` | À propos de POP OS | About POP OS |
| `menu_settings` | Réglages... | Settings... |
| `menu_shutdown` | Éteindre | Shut down |
| `menu_window` | Fenêtre | Window |
| `menu_minimize` | Réduire | Minimize |
| `menu_maximize` | Agrandir | Zoom |
| `menu_close_window` | Fermer la fenêtre | Close window |
| `about_text` | POP OS, version %s | POP OS, version %s |
| `wm_too_many` | Trop de fenêtres ouvertes | Too many windows open |
| `app_files` | Fichiers | Files |
| `app_editor` | Éditeur | Editor |
| `app_notes` | Notes | Notes |
| `app_browser` | Navigateur | Browser |
| `app_mail` | Mail | Mail |
| `app_management` | Gestion | Management |
| `app_calculator` | Calculatrice | Calculator |
| `app_settings` | Réglages | Settings |
| `save` | Enregistrer | Save |
| `saved` | Enregistré | Saved |
| `delete` | Supprimer | Delete |
| `rename` | Renommer | Rename |
| `new` | Nouveau | New |
| `search` | Rechercher | Search |
| `back` | Précédent | Back |
| `forward` | Suivant | Forward |
| `loading` | Chargement... | Loading... |
| `more` | Afficher plus | Show more |
| `title_required` | Il faut un titre | A title is required |
| `text_too_long` | Texte trop long (%d caractères max) | Text too long (%d characters max) |
| `limit_reached` | Limite atteinte (%d) | Limit reached (%d) |
| `files_documents` | Documents | Documents |
| `files_empty` | Aucun document | No documents |
| `files_untitled` | Sans titre | Untitled |
| `files_rename_prompt` | Nouveau nom | New name |
| `files_delete_confirm` | Supprimer « %s » ? | Delete "%s"? |
| `files_updated` | Modifié le %s | Modified %s |
| `editor_title_placeholder` | Titre | Title |
| `editor_chars` | %d / %d | %d / %d |
| `editor_unsaved` | Modifications non enregistrées. Fermer quand même ? | Unsaved changes. Close anyway? |
| `notes_empty` | Aucune note | No notes |
| `notes_pin` | Épingler | Pin |
| `notes_unpin` | Désépingler | Unpin |
| `notes_delete_confirm` | Supprimer cette note ? | Delete this note? |
| `browser_home` | Accueil | Home |
| `browser_directory` | Annuaire | Directory |
| `browser_ads` | Petites annonces | Classifieds |
| `browser_welcome` | Bienvenue sur le réseau de Los Santos | Welcome to the Los Santos network |
| `web_open` | Ouvert | Open |
| `web_closed` | Fermé | Closed |
| `web_gps` | GPS | GPS |
| `web_gps_set` | Position ajoutée au GPS | Location set on GPS |
| `dir_empty` | Aucune entreprise | No businesses |
| `ads_all` | Toutes | All |
| `ads_new` | Publier une annonce | Post an ad |
| `ads_category` | Catégorie | Category |
| `ads_title` | Titre | Title |
| `ads_body` | Texte | Text |
| `ads_price` | Prix (facultatif) | Price (optional) |
| `ads_publish` | Publier | Post |
| `ads_published` | Annonce publiée | Ad posted |
| `ads_cost` | Publication : %s $ | Posting fee: $%s |
| `ads_contact` | Contacter | Contact |
| `ads_mine` | Mes annonces | My ads |
| `ads_empty` | Aucune annonce | No ads |
| `ads_expires` | Expire le %s | Expires %s |
| `ads_delete_confirm` | Supprimer cette annonce ? | Delete this ad? |
| `ad_cat_vehicles` | Véhicules | Vehicles |
| `ad_cat_realestate` | Immobilier | Real estate |
| `ad_cat_jobs` | Emplois | Jobs |
| `ad_cat_services` | Services | Services |
| `ad_cat_other` | Divers | Other |
| `mail_inbox` | Réception | Inbox |
| `mail_sent` | Envoyés | Sent |
| `mail_compose` | Nouveau mail | New mail |
| `mail_to` | À | To |
| `mail_from` | De : %s | From: %s |
| `mail_subject` | Objet | Subject |
| `mail_no_subject` | (sans objet) | (no subject) |
| `mail_body` | Message | Message |
| `mail_send` | Envoyer | Send |
| `mail_sent_ok` | Mail envoyé | Mail sent |
| `mail_reply` | Répondre | Reply |
| `mail_reply_prefix` | Re : | Re: |
| `mail_empty` | Aucun mail | No mail |
| `mail_delete_confirm` | Supprimer ce mail ? | Delete this mail? |
| `mail_unknown_address` | Adresse inconnue | Unknown address |
| `mail_self` | Tu ne peux pas t'écrire à toi-même | You can't mail yourself |
| `mail_my_address` | Mon adresse : %s | My address: %s |
| `mail_new_toast` | Nouveau mail de %s | New mail from %s |
| `mail_new_notify` | Nouveau mail de %s. Consulte-le sur un ordinateur | New mail from %s. Check it on a computer |
| `mgmt_loading` | Ouverture de la gestion... | Opening management... |
| `mgmt_unavailable` | Gestion indisponible | Management unavailable |
| `calc_error` | Erreur | Error |
| `settings_wallpaper` | Fond d'écran | Wallpaper |
| `settings_account` | Compte | Account |
| `settings_name` | Nom | Name |
| `settings_address` | Adresse mail | Mail address |
| `settings_about` | À propos | About |
| `app_unavailable` | Cette appli n'est pas disponible | This app is not available |
| `app_error` | L'appli ne répond pas | The app is not responding |

Dates : formatées dans la NUI par `Intl.DateTimeFormat(boot.lang, { dateStyle: 'short', timeStyle: 'short' })` (aucune clé). Le nom des pages du Navigateur dans le champ d'adresse : `pop://` + texte de `browser_directory` / `browser_ads` en minuscules.
Ajouter une langue : copier `en.lua`, changer le code ; contrôle `lua5.4 tools/check-locales.lua "resources/[pop]/pop_computer"`.

## 11. Performance (chiffrée)

- **Client au repos** : un seul thread (`client/props.lua`) qui mesure la distance aux ordinateurs connus toutes les **1500 ms** et crée/supprime les props et leurs targets. Le prompt E est la boucle partagée du bridge. Aucune autre boucle. Modèle chargé à l'apparition puis `SetModelAsNoLongerNeeded`.
- **Ordinateur ouvert** : un thread de surveillance `Wait(500)` (distance, mort, prop, minute du jeu -> `time`). Aucune boucle `Wait(0)`. Pas de caméra scriptée.
- **Pose** : boucle `Wait(0)` temporaire, 60 s max.
- **Serveur** : aucune boucle, aucune minuterie. Statut de l'Annuaire calculé à la demande (`Bridge.GetPlayers` + `Bridge.GetJob`), mis en cache 30 s. Purges au démarrage.
- **NUI** : rien n'est rendu au repos ; horloge mise à jour par message Lua (pas de `setInterval`) ; listes limitées (30 mails, 50 annonces, 100 documents) ; iframes détruits à la fermeture des fenêtres.
- Cible resmon : 0,00 ms au repos, <= 0,02 ms ordinateur ouvert.

## 12. Sécurité : vérifications côté serveur

`Computer.Guard(src)` (dans `server/common.lua`), appelé en premier par **tous** les callbacks marqués « Session » :
1. `Sessions[src]` existe ;
2. `Bridge.GetIdentifier(src)` égal à l'identifiant mémorisé à l'ouverture (changement de personnage = session fermée) ;
3. l'ordinateur existe toujours et `Bridge.IsNear(src, coords, Config.InteractDistance + 2.0)` ;
4. `not Bridge.IsDead(src)`.
En échec : session supprimée, `pop_computer:client:close` envoyé, retour `{ ok = false, err = 'too_far' | 'error' }`.

Ouverture (`pop_computer:open`) : `computerId` valide (`^[cp]%d+$`), ordinateur existant, joueur chargé (identifiant non nil), vivant, `Bridge.IsNear(src, coords, Config.InteractDistance + 1.0)`, `jobs` respecté (`Bridge.HasJob`, sinon `wrong_job`), ordinateur libre (`InUse[computerId]`, sinon `computer_busy`), une seule session par joueur (l'ancienne est fermée).

Pose / ramassage :
- `place` : `Config.Placeable.Enabled`, objet possédé (`Bridge.HasItem`) sauf mode admin vérifié par `Bridge.IsAdmin` **au moment de la pose** (le drapeau `admin` du client est ignoré), nombres finis, `Bridge.IsNear(src, vector3(x,y,z), 5.0)`, distance >= 1.0 m de tout autre ordinateur, quota `MaxPerPlayer` (requête `COUNT` en base), `h` ramené dans [0, 360). Retrait de l'objet **avant** l'insertion ; rendu si l'insertion échoue.
- `pickup` : `'p'` seulement, propriétaire (`owner == identifier`) ou `Bridge.IsAdmin`, `Bridge.IsNear(..., Config.InteractDistance + 1.0)`, `Bridge.CanCarry` avant suppression ; verrou par ordinateur pendant l'opération (pas de double ramassage).
- `mine` et `admin` envoyés au client servent **seulement** à l'affichage.

Données :
- Types vérifiés (`type()`, `math.type(id) == 'integer'`), id > 0.
- Textes : `tostring`, suppression des caractères de contrôle sauf `\n` et `\t`, `trim`, longueur en caractères (`utf8.len`, nil = texte invalide refusé) bornée par `Computer.Limits`. Titre vide = `title_required` (Notes : `files_untitled` côté NUI avant envoi).
- Propriété : toute lecture, modification ou suppression de document filtre `WHERE id = ? AND owner = ?`. Un mail n'est lisible que par son expéditeur ou son destinataire ; `delete` ne met que le drapeau du côté de l'appelant.
- Quotas : `docsMax` / `notesMax` par personnage, `MaxPerPlayer` annonces actives, `mailCooldown` entre deux envois (mémoire, par identifiant), en plus de `Config.CallbackRateLimit`.
- Mail : `to` normalisé en minuscules, doit exister dans `pop_computer_profiles`, différent de sa propre adresse ; l'expéditeur est **toujours** l'adresse du profil de la session, jamais une valeur client. `mail:search` : préfixe >= 2 caractères, `LIKE ?` avec `%` et `_` échappés, 8 résultats max.
- Annonces : `category` dans `Computer.AdCategories`, `price` entier 0..`adPriceMax` ou nil ; si `Config.Ads.Price > 0` : `Bridge.RemoveMoney(src, 'bank', Config.Ads.Price, 'pop_computer_ad')` doit réussir **avant** l'insertion (sinon `not_enough_money`) ; en standalone (pas d'argent) la publication payante est refusée proprement. Suppression : auteur ou `Bridge.IsAdmin`.
- Réglages : `wallpaper` doit figurer dans `Config.Wallpapers`.
- Applis tierces : section 7 (page/icône dans la ressource appelante, jobs à chaque appel, tailles JSON, `pcall`).
- Exports `OpenApp`, `AppEvent`, `SendMail` : mêmes limites de taille ; `SendMail` limité à 5 mails par seconde et par ressource appelante (rejet silencieux, journal en `Config.Debug`).
- Gestion : pop_computer n'ajoute aucun droit. La page de pop_management appelle ses propres callbacks, protégés par **son** serveur (contrôle du job/grade chez lui).
- Aucune donnée d'identifiant (license, citizenid) n'est envoyée aux clients.

NUI :
- `textContent` uniquement pour les données ; aucun `eval` / `Function` / `innerHTML` de donnée.
- Iframe tierce : `sandbox="allow-scripts"` ; iframe Gestion : `sandbox="allow-scripts allow-same-origin allow-forms"` (origine `nui://pop_management`, distincte de `nui://pop_computer`, donc sans accès au DOM parent).
- `postMessage` : contrôle de `event.source`, `appId` lié à l'iframe.

## 13. Définition de « fini » et vérifications

- Ouverture/fermeture sur un ordinateur de config et sur un ordinateur posé ; deuxième joueur refusé (`computer_busy`) ; s'éloigner ferme l'ordinateur.
- Fichiers/Éditeur/Notes/Mail/Annonces persistent après redémarrage ; un autre personnage ne voit rien.
- Fenêtres : déplacer, réduire, rétablir via le Dock, agrandir, fermer, 8 max ; RTL correct en `ar`.
- Gestion visible seulement avec pop_management lancé.
- Exemple d'appli tierce dans `examples/pop_computer_example/` (hors `resources/[pop]`) : RegisterApp, onCall, AppEvent, OpenApp.
- `luacheck "resources/[pop]/pop_computer"` 0/0, `luac5.4 -p` sur chaque `.lua`, `node --check` sur chaque `.js`, `check-locales` OK.
- Captures de la NUI en fr et en ar pour le client ; test en jeu par le client sur ESX.

## 14. Points ouverts (à trancher par le chef ; en attendant, ce qui est écrit ci-dessus s'applique)

1. **Intégration de pop_management** : pop_management n'a aucun export d'ouverture, sa page est prévue pour un DUI (curseur virtuel, `openKeyboard` qui ouvre le clavier natif GTA) et ses textes sont en français en dur, ESX seulement. L'iframe devrait fonctionner (ses appels `fetch('https://pop_management/...')` sont routés vers sa ressource), mais c'est **à valider en jeu**. Si ça échoue : afficher `mgmt_unavailable` et demander un export `OpenManagement()` à l'équipe de pop_management (hors de ce script).
2. **Locale par défaut** : `Config.Locale = 'fr'` (standard du dépôt du 25/11/2026), alors que la consigne générique de l'architecte dit `'en'`. Le secours reste `en` dans les deux cas.
3. **Langues** : 5 fichiers (fr, en, es, de, ar), comme demandé. Les 5 autres fichiers de pop_base (it, pt, nl, pl, tr) sont supprimés : vérifier que `tools/check-locales.lua` n'exige pas les 10.
4. **Prop `computer`** : dimensions, origine et face avant inconnues (pas de visualisation hors jeu). La pose et l'orientation du ped (`TaskTurnPedToFaceEntity`) sont à régler en jeu ; même modèle que pop_management en style `80s` : éviter de placer un `Config.Computers` exactement sur un `Config.Laptops`.
5. **Intérieurs instanciés (routing buckets)** : les ordinateurs posés sont visibles dans tous les buckets. Dans un shell de maison partagé (mêmes coordonnées pour tous), deux joueurs peuvent voir l'ordinateur de l'autre. V1 : accepté (les données suivent le personnage, rien ne fuit). À décider : colonne `bucket` + filtrage.
6. **Statut « Ouvert » de l'Annuaire** : dépend de `onDuty` du bridge. Sur ESX sans service, à vérifier ce que renvoie `Bridge.GetJob` (si toujours `false`, compter les employés connectés).
7. **Police TT Firs Neue** : non présente dans `web/kit/` ; si le fichier n'est pas fourni par le client, repli `Segoe UI` / `Tahoma`.
8. **Animation par défaut** (`anim@heists@prison_heiststation@cop_reactions` / `cop_b_idle`, frappe au clavier debout) : à confirmer en jeu ; le scénario assis `PROP_HUMAN_SEAT_COMPUTER` serait plus réaliste mais demande une chaise.
9. **Fonds d'écran** : 6 images originales à produire (ou captures du jeu faites par l'équipe). Aucune image Apple ni tirée d'un script payant.
