# pop_phone : cahier des charges

Version du 20/12/2026. Contrat commun aux devs **Serveur**, **Client** et **NUI**, qui travaillent en parallèle.
Les noms (events, callbacks, clés, champs JSON, fichiers) sont **exacts** : ne pas les changer sans mettre à jour ce fichier.

Références : `CLAUDE.md`, `docs/standard-international.md`, `docs/gabarit-pop.md`, `templates/pop_base/README.md`
(API `Bridge.*`, `Callback.*`, `L()`), `resources/[pop]/pop_tablet/SPEC.md` et `DECISIONS.md` (POP Tab),
`resources/[pop]/pop_tablet/docs/api-applis.md`, source d'interface `ui/pop-os/`.
Aucun script payant tiers n'est une source (ni lb-phone, ni aucun autre téléphone payant) : on ne lit pas leur code.

---

## 0. Décisions d'architecture (à lire en premier)

### 0.1 Partage avec POP Tab (Téléphone, Messages, Contacts de la tablette)

| Quoi | Partagé ? | Comment | Pourquoi |
|---|---|---|---|
| **Code de l'interface** | **Oui** | Même source React `ui/pop-os/`. Le téléphone réutilise les applis `telephone`, `messages`, `contacts`, `camera`, `photos` en mise en page `compact`, avec un nouveau « système appareil » `src/device-phone/` (à la place de `src/device/` de la tablette). | C'était prévu dès le départ (`DECISIONS.md` : « un futur téléphone POP réutilisera les applis de la tablette », SPEC tablette 6.2). Un seul endroit pour corriger un bug d'appli. Même rendu, mêmes tests. |
| **Code serveur** | **Non** (pas d'appel à pop_tablet) | pop_phone a son propre petit serveur. Ses callbacks ont **les mêmes noms courts et les mêmes réponses JSON** que ceux de la tablette (`messages:send`, `phone:call`, `contacts:list`...), préfixés `pop_phone:` au lieu de `pop_tablet:`. | Le serveur de la tablette est lié au numéro de série de l'objet, au code à 4 chiffres et à la session (`Tablet.Guard`). Le téléphone est lié au **personnage**. Réutiliser ce code rendrait pop_phone dépendant de pop_tablet, ce qui est interdit (un script POP marche seul). Le contrat JSON identique suffit pour que les applis React tournent sans changement. |
| **Numéro** | **Non, un numéro par appareil** | Le téléphone a le numéro du personnage. La tablette garde le numéro de l'objet. Un joueur qui a les deux a deux numéros (comme une tablette avec sa propre carte SIM). | Deux décisions du client incompatibles avec un numéro unique : « données de la tablette liées à l'objet » (DECISIONS tablette) et « numéro par personnage » (téléphone). |
| **Annuaire des numéros** | **Oui, table commune `pop_numbers`** | Une ligne par numéro attribué, quel que soit l'appareil (`kind` = `phone` ou `tablet`). Clé primaire = numéro : **un numéro ne peut jamais exister deux fois** sur le serveur. Sert aussi à savoir vers quelle ressource router un SMS. | Un seul plan de numérotation (même format `###-####`), pas de doublon possible, routage simple. |
| **Messages** | **Non, mais interopérables** | Chaque appareil garde **sa** copie (comme de vrais SMS) : `pop_phone_messages` pour les téléphones, `pop_tablet_messages` pour les tablettes. Même format de ligne. Un SMS vers un numéro `kind = 'tablet'` est remis par l'export `exports.pop_tablet:NetDeliver(msg)`, et la tablette remet vers un téléphone par `exports.pop_phone:NetDeliver(msg)` (section 6). | Pas d'écriture dans les tables d'une autre ressource. Chaque ressource reste seule propriétaire de ses données. |
| **Contacts, photos, appels** | **Non** | Tables `pop_phone_*` par personnage. | Propriétaires différents (personnage contre objet). |

Conséquences :
- **pop_phone fonctionne seul.** Sans pop_tablet, un SMS vers un numéro inconnu répond `err_not_found`.
- **Lot séparé, hors de ce SPEC, à faire dans pop_tablet** (« Réseau POP », section 15.2) : inscrire ses numéros dans `pop_numbers`, vérifier l'unicité dans `pop_numbers`, exposer `NetDeliver`, et remettre vers pop_phone. Tant que ce lot n'existe pas, téléphone et tablette ne s'écrivent pas : rien ne casse.
- **Appels téléphone vers tablette : hors V1** (deux machines à états différentes). Appeler un numéro de tablette répond `err_unreachable`.

### 0.2 Interface : React (pas de HTML/JS simple)

Choix : **React + TypeScript + Vite, dans `ui/pop-os/`**, sortie versionnée dans `resources/[pop]/pop_phone/web/dist/`.
- Pour : 5 applis déjà écrites et testées (vitest, Playwright), même rendu que POP Tab, composants communs (`kit/`), aucun code en double.
- Contre : une étape de build (faite sur le poste ou la CI, **jamais sur le serveur**, `dist/` versionné comme la tablette). Bundle chargé une fois ; au repos, la page ne fait rien (0,00 ms).
- Un HTML/JS simple obligerait à réécrire Téléphone, Messages, Contacts, Appareil photo et Photos : deux systèmes à maintenir. Refusé.

### 0.3 Style : « comme un iPhone », mais sobre et sans Apple

- Système **« POP OS »**. Aucun nom, logo, icône, fond, son ni police d'Apple. Pas d'« île » en haut de l'écran : un simple point de caméra rond centré.
- Téléphone portrait, coins arrondis, fin contour sombre, barre d'état, écran verrouillé, accueil en grille 4 colonnes + dock de 4 applis, barre de geste en bas.
- **Pas de verre partout** : fonds opaques (sombre `#0b0b0d`, clair `#f2f2f7`). Flou (`backdrop-filter`) **seulement** sur : le dock, les bannières de notification, le bas de l'écran verrouillé. Le réglage `glass` du kit est forcé bas par le système appareil.
- Accent `Config.AccentColor` (`#5d90ec`, pas de rose). Police : celle déjà embarquée par `ui/pop-os` (Inter), secours `'Segoe UI', Tahoma, sans-serif` (arabe).
- Placé **en bas à droite** de l'écran (marge 3vh), hauteur `min(78vh, 860px)`, ratio 9/19,5. Fondu/glissement 150 ms. `prefers-reduced-motion` respecté.

---

## 1. Description et fonctionnalités

Un téléphone personnel, ouvert avec l'objet `phone` (ou une touche si on le porte). Le numéro appartient au personnage.

| # | Fonction | Détail |
|---|---|---|
| F1 | Ouverture / fermeture | Touche réglable (`F1` par défaut, `RegisterKeyMapping`) ou utilisation de l'objet. Animation `cellphone@` + objet en main. Échap ferme. Refus si mort ou sans objet. |
| F2 | Écran verrouillé | Heure et date **du jeu**, fond d'écran, 5 dernières notifications (SMS non lus, appels manqués). Un clic, un glissement vers le haut ou Entrée déverrouille. **Pas de code** (données liées au personnage, pas à l'objet). |
| F3 | Accueil | Grille 4 colonnes : Contacts, Photos, Banque, Services. Dock : Téléphone, Messages, Appareil photo, Réglages (voir 7.4). Pastilles : SMS non lus, appels manqués. Barre d'état : heure du jeu, icône silencieux. Rien de faux (ni réseau ni batterie). |
| F4 | Téléphone | Appels joueur à joueur. Voix par **pma-voice** si lancé (sinon appels refusés `err_no_voice`, SMS inchangés). Historique, clavier, favoris, message vocal écrit (`phone:voicemail`) si l'appelé ne répond pas. Sonnerie (sauf silencieux), durée max `Config.RingSeconds`. |
| F5 | Messages | SMS par numéro : texte, position (donnée par le serveur), photo de la galerie. Non-lus, accusé « Lu », blocage d'un numéro. Pas de groupes, pas d'épingles. |
| F6 | Contacts | Nom, numéro, note, favori. Ma fiche (mon numéro). 200 contacts max. |
| F7 | Appareil photo + Photos | Si `screencapture` ou `screenshot-basic` est lancé : prise de vue (natives `CellCam*`), selfie, galerie (voir, favori, supprimer, mettre en fond d'écran, joindre à un SMS). `Config.MaxPhotos` par personnage. Sinon les deux applis sont masquées. |
| F8 | Réglages | Fond d'écran (liste `Config.Wallpapers` ou une photo), sonnerie (`Config.Ringtones`) et volume, mode silencieux, mode sombre, numéros bloqués, mon numéro. |
| F9 | Banque | Visible si `pop_bank` est lancé **et** un framework est détecté. Solde du compte `bank`, virement vers un **numéro** (destinataire en ligne), 20 derniers virements. |
| F10 | Services | Appeler Police / Urgences médicales / Mécano (liste `Config.Services`) avec un court message. Le serveur prend la position. Police : `exports.pop_police:createCall` si lancé ; sinon (et pour les autres) alerte directe aux joueurs du métier en service (notification + point GPS). Masquée en standalone. |
| F11 | Interop POP Tab | Annuaire commun `pop_numbers` ; SMS entre téléphone et tablette par `NetDeliver` (section 0.1). |

Hors V1 : groupes de SMS, appels vidéo, appels téléphone vers tablette, applis tierces (API de la tablette), Mail, Navigateur, notes, musique, code de verrouillage, cartes SIM (le conteneur SIM de l'objet `phone` de pop_inventory est ignoré).

---

## 2. Arborescence

Départ : `cp -r templates/pop_base "resources/[pop]/pop_phone"`. Fichiers `bridge/`, `shared/callback.lua`, `shared/locale.lua`, `web/kit/` : **copies exactes, jamais modifiées ici**. Retirer `locales/it|pt|nl|pl|tr.lua` (5 langues). Supprimer `web/index.html`, `web/script.js`, `client/main.lua`, `server/main.lua` du gabarit (réécrits).

```
resources/[pop]/pop_phone/
  fxmanifest.lua            name 'pop_phone', author 'KL', lua54 'yes', version '1.0.0', dependency 'oxmysql'
  config.lua                section 9
  README.md                 en + fr (installation en 3 étapes, config, exports, events)
  SPEC.md                   ce fichier
  bridge/client.lua         copie
  bridge/server.lua         copie
  shared/callback.lua       copie
  shared/locale.lua         copie
  shared/phone.lua          constantes partagées : PhoneShared (limites, liste blanche du relais, ids d'applis, NetPeers, NumberValid)
  locales/en.lua fr.lua es.lua de.lua ar.lua
  client/anim.lua           animation + objet en main (texte, appel, voiture)
  client/camera.lua         CreateMobilePhone, CellCam, selfie, zoom, visée
  client/alerts.lua         alertes de service reçues (point sur la carte, durée limitée)
  client/nui.lua            tous les RegisterNUICallback
  client/main.lua           ouverture/fermeture, focus, touche, events serveur -> client, nettoyage
  client/api.lua            exports client
  server/db.lua             toutes les requêtes oxmysql + création des tables
  server/numbers.lua        génération, annuaire pop_numbers, cache des joueurs en ligne (numéro <-> source)
  server/guard.lua          Phone.Guard (contrôles communs), Phone.Fail, limites par action
  server/settings.lua       pop_phone:open, pop_phone:settings:save
  server/messages.lua       pop_phone:messages:*
  server/calls.lua          pop_phone:phone:* (appels, pma-voice)
  server/contacts.lua       pop_phone:contacts:*
  server/photos.lua         pop_phone:photos:* (screencapture / screenshot-basic)
  server/bank.lua           pop_phone:bank:*
  server/services.lua       pop_phone:services:call, dispatch
  server/api.lua            exports serveur (dont NetDeliver)
  server/main.lua           démarrage (tables, nettoyage), chargement/départ des joueurs, objet utilisable
  install/sql.sql           même schéma que section 8 (pour installation manuelle)
  install/items_ox.lua      déclaration de l'objet phone (ox_inventory)
  install/items_qb.lua      (qb-core shared items)
  install/items_esx.sql     (table items ESX)
  install/items_pop.lua     rappel : pop_inventory déclare déjà `phone` (config/items_1.lua), voir 15.1
  install/images/phone.webp
  web/kit/                  copie du gabarit, NON chargée par la page (comme pop_tablet)
  web/dist/                 interface construite et versionnée (index.html, assets/*)
  web/wallpapers/           pop-1.webp pop-2.webp pop-3.webp pop-4.webp (créés par nous, sobres)
  web/sounds/               ring-1.ogg ring-2.ogg ring-3.ogg sms.ogg (créés par nous ou libres de droits, licence notée dans README)
  tests/run.lua             tests Lua purs : NumberValid, génération, validation des charges, montants
```

`fxmanifest.lua` (ordre obligatoire) :
```lua
ui_page 'web/dist/index.html'
files { 'web/dist/**', 'web/wallpapers/*', 'web/sounds/*' }
shared_scripts { 'config.lua', 'shared/callback.lua', 'shared/locale.lua', 'shared/phone.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/anim.lua', 'client/camera.lua', 'client/alerts.lua', 'client/nui.lua', 'client/main.lua', 'client/api.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'server/db.lua', 'server/numbers.lua', 'server/guard.lua',
  'server/settings.lua', 'server/messages.lua', 'server/calls.lua', 'server/contacts.lua', 'server/photos.lua',
  'server/bank.lua', 'server/services.lua', 'server/api.lua', 'server/main.lua' }
dependency 'oxmysql'
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
```
Chaque fichier serveur commence par `Phone = Phone or {}`. Chaque fichier client par `PhoneC = PhoneC or {}`.

### 2.1 Source de l'interface (hors déploiement) : ajouts dans `ui/pop-os/`

```
ui/pop-os/
  phone.html                   entrée Vite du téléphone (monte src/phone-main.tsx)
  vite.phone.config.ts         input phone.html, base './', outDir '../../resources/[pop]/pop_phone/web/dist',
                               emptyOutDir true, le fichier de sortie s'appelle index.html
  package.json                 scripts ajoutés : "dev:phone", "build:phone" (tsc --noEmit && vite build -c vite.phone.config.ts)
  src/phone-main.tsx
  src/device-phone/            système appareil du téléphone (n'importe rien de src/device/)
    PhoneShell.tsx             cadre, états locked | home | app, fournisseurs du kit (SettingsContext...), ouverture d'appli
    LockScreen.tsx             heure/date du jeu, notifications, déverrouillage
    Home.tsx                   grille 4 colonnes + dock 4, pastilles
    StatusBar.tsx              heure du jeu, icône silencieux
    Banner.tsx                 bannière de notification (SMS, alerte de service avec bouton GPS)
    CallPill.tsx               pastille hors focus quand le téléphone est fermé : appel entrant / en cours (durée)
    nui.ts                     fetch `phone:*`, écoute `phone:*`, NuiApi { call -> phone:relay, post -> phone:<action> }
    i18n.ts                    t() du téléphone : textes Lua d'abord, puis tables partagées src/i18n, puis anglais, puis clé
    registry.ts                applis du téléphone (section 7.4)
    caps.ts                    capacités par appli (section 7.5)
    sounds.ts                  sonnerie et son SMS (HTMLAudioElement, fichiers ../sounds/)
    clock.ts                   heure du jeu calculée depuis l'instantané `clock` (aucune requête)
    mock.ts                    réponses simulées hors jeu (dev, Playwright)
    phone.css
    *.test.tsx                 rendu sans erreur, verrouillage, pastilles, RTL
  src/apps/banque/             index.tsx, manifest.ts (compact seulement)
  src/apps/services/           index.tsx, manifest.ts (compact seulement)
  src/apps/reglages-tel/       index.tsx, manifest.ts (compact seulement ; la tablette garde src/apps/reglages/)
  e2e/phone.spec.ts            parcours : déverrouiller, SMS, appel simulé, photo, virement, service
```

`SettingsApi` du kit (attendu par les applis partagées) : le système du téléphone fournit `settings`, `lang`, `set`, `info.phone` (mon numéro), `info.os = 'POP OS'` ; les champs propres à la tablette (`serial`, `battery`, `changeCode`, `install`, `uninstall`, `rename`, `apps`) reçoivent des valeurs neutres (`''`, `100`, fonctions qui renvoient `{ ok = false, err = 'err_unavailable' }`, liste des applis visibles).

Règles pour les applis **partagées** (`src/apps/telephone|messages|contacts|camera|photos`) :
1. Rendre la mise en page `compact` réellement utilisable (portrait, ~390 x 845 de référence, `vh/vw/clamp`). La mise en page `regular` de la tablette ne change pas.
2. Ajouter la prop facultative `caps?: Record<string, boolean>` à `AppProps` (`kit/types.ts`). **Absente = tout activé** : la tablette ne change pas de comportement.
3. Après toute modification de `src/apps/` ou `src/kit/` : `pnpm test`, `pnpm e2e` de la tablette **et** `pnpm build` + `pnpm build:phone`, puis commit des deux `dist/`.
4. Les applis n'importent rien de `src/device/` ni de `src/device-phone/` (le script `check-imports` existant le vérifie, l'étendre à `device-phone`).
5. Budget : point d'entrée du téléphone <= 300 Ko, total JS de `pop_phone/web/dist` <= 1 Mo (hors polices, sons, fonds).

---

## 3. Events

Le client n'envoie **aucun** event réseau au serveur : tout passe par les callbacks (section 4). Aucun `RegisterNetEvent` côté serveur hors bridge/callbacks.

### 3.1 Serveur -> client (`TriggerClientEvent`)

| Event | Paramètres | Effet côté client |
|---|---|---|
| `pop_phone:client:open` | aucun | Ouvre le téléphone (utilisation de l'objet, export `Open`). Le client appelle quand même `pop_phone:open` (le serveur revérifie). |
| `pop_phone:client:message` | `msg = { id, from, name?, to, kind, body, at, silent, sys? }` | `body` = aperçu <= 80 car. (déjà traduit pour photo/position). `name` = nom du contact chez le destinataire, sinon absent. `sys = true` si envoyé par un script (pas de réponse possible). Toujours relayé à la NUI (`phone:message`). Téléphone fermé : `Bridge.Notify(L('msg_notif', name or from, body), 'info')`. |
| `pop_phone:client:read` | `{ by }` | Accusé de lecture : `by` a lu nos messages. Relayé à la NUI si ouvert. |
| `pop_phone:client:call` | `{ id, state, from, name?, why?, silent? }` ; `state` = `ring` \| `active` \| `end` ; `why` (fin) = `hangup` \| `declined` \| `missed` \| `cancelled` \| `lost` \| `busy` | Relayé à la NUI (`phone:call`) même fermé (sonnerie, pastille). Anim d'appel au passage à `active`, arrêt à `end`. Fermé + `ring` : `Bridge.Notify(L('call_incoming', name or from))`. Fermé + `end` avec `why = 'missed'` côté appelé : `Bridge.Notify(L('call_missed', name or from))`. |
| `pop_phone:client:alert` | `{ id, service, from, text, x, y }` | Reçu par les joueurs du métier : notification `L('alert_received', L('service_' .. service), from)`, point sur la carte (`client/alerts.lua`, sprite/couleur de `Config.Services`, nom `L('alert_blip', ...)`, supprimé après `Config.AlertBlipSeconds` par `SetTimeout`), bannière NUI `phone:alert` (toujours envoyée, affichée si ouvert). |

### 3.2 Event local serveur (pas réseau)

| Event | Paramètres | Rôle |
|---|---|---|
| `pop_phone:serviceCall` | `src, serviceId, coords (vector3), text, number` | `TriggerEvent` après chaque appel de service accepté, pour brancher un autre dispatch. **`AddEventHandler` uniquement**, jamais `RegisterNetEvent`. |

---

## 4. Callbacks (`shared/callback.lua`)

Convention : `pop_phone:<domaine>:<action>`, `Callback.Register` serveur. Le client les appelle par `Callback.Trigger` depuis le relais NUI `phone:relay` (section 5), sauf `pop_phone:open` appelé directement par `client/main.lua`.
**Réponse standard (comme la tablette, les applis React l'attendent)** : `{ ok = true, ... }` ou `{ ok = false, err = '<clé de locale>' }`. Timeout du module : `nil` -> le client renvoie `{ ok = false, err = 'err_timeout' }`.

Chaque callback commence par `Phone.Guard(src, opts)` (section 11). Limites par action dans la colonne « Limites » (en plus de `Config.CallbackRateLimit`).

### 4.1 Appareil

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:open` | aucun | `{ ok, boot }` (Boot, ci-dessous) | 1/s ; vivant ; objet porté |
| `pop_phone:settings:save` | `{ wall?, ring?, vol?, silent?, dark? }` | `{ ok, settings }` | 2/s ; <= 256 o ; `wall` dans `Config.Wallpapers` ou `'photo:<id>'` d'une photo du joueur ; `ring` dans `Config.Ringtones` ; `vol` entier 0-100 ; `silent`, `dark` booléens ; autres clés ignorées |

Boot :
```lua
{
  number   = '555-0142',
  settings = { wall = 'pop-1.webp', ring = 'ring-1.ogg', vol = 70, silent = false, dark = true },
  apps     = { 'telephone', 'messages', 'contacts', 'camera', 'photos', 'reglages', 'banque', 'services' }, -- déjà filtrée (7.4)
  badges   = { messages = 3, telephone = 1 },
  recent   = { { app = 'messages', title = 'Mia', body = 'On se voit ?', at = 1766230000 }, ... }, -- 5 max, titre = nom du contact ou numéro
  services = { { id = 'police', color = '#2f6fd6', icon = 'shield' }, ... },
  wallpapers = Config.Wallpapers, ringtones = Config.Ringtones, currency = Config.Currency,
  call     = { id = 12, state = 'active', from = '555-7781' } -- ou nil : appel en cours ou en sonnerie quand on rouvre
}
```
Réglages par défaut d'un nouveau personnage : `{ wall = Config.Wallpapers[1], ring = Config.Ringtones[1], vol = 70, silent = false, dark = true }`.

### 4.2 Messages (mêmes réponses que `pop_tablet:messages:*`)

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:messages:threads` | aucun | `{ ok, items = [{ id = numéro, group = false, unread, last = { kind, body, me, at, read } }], pins = {}, blocked = { numéros }, me = numéro }` | 3/s ; 100 conversations max, la plus récente d'abord ; les messages vocaux (`ref = 'vm'`) n'y figurent pas |
| `pop_phone:messages:thread` | `{ phone, before? }` | `{ ok, items = [{ id, me, from, kind, body, ref, at, read, vm? }], more }` | 4/s ; 30 messages, du plus ancien au plus récent ; seulement les messages où je suis `from` ou `to` |
| `pop_phone:messages:send` | `{ to, body?, kind? = 'text' \| 'photo' \| 'location', ref? }` | `{ ok, msg = { id, me = true, from, kind, body, ref, at, read = false } }` | 1/s ; `to` valide, différent du mien (`err_self`), existe dans `pop_numbers` (`err_not_found`) ; pas bloqué par le destinataire (`err_unreachable`) ; `text` : 1-500 car., sans caractère de contrôle sauf `\n` ; `photo` : `ref` = id d'une photo **du joueur** ; `location` : coordonnées prises par `Bridge.GetCoords(src)`, jamais du client (`ref = 'x,y'` 1 décimale). Destinataire `kind = 'tablet'` : `NetDeliver` (section 6.2), `photo` refusée (`err_unavailable`) |
| `pop_phone:messages:read` | `{ phone }` | `{ ok }` | 4/s ; si des lignes changent, `pop_phone:client:read { by = moi }` à l'expéditeur en ligne |
| `pop_phone:messages:block` | `{ phone, on }` | `{ ok, blocked }` | 3/s ; 50 numéros max (`err_limit`) ; pas soi-même |
| `pop_phone:messages:media` | `id` (message) | `{ ok, data, kind = 'photo' }` | 4/s ; message `kind = 'photo'` où je suis `from` ou `to` ; image lue dans la galerie de l'expéditeur (jamais copiée) ; photo supprimée -> `err_not_found` |

### 4.3 Téléphone (mêmes réponses que `pop_tablet:phone:*`)

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:phone:call` | `{ to }` | `{ ok, callId }` ou `{ ok = false, err, callId? }` | 1 appel / 5 s ; pma-voice lancé (`err_no_voice`) ; `to` valide, pas moi (`err_self`), existe (`err_not_found`) ; `kind = 'tablet'` -> `err_unreachable` (V1) ; bloqué -> `err_unreachable` ; appelant déjà en appel -> `err_busy` ; appelé hors ligne ou sans objet -> ligne `missed`, `err_unreachable` ; appelé occupé -> ligne `busy`, `err_busy` |
| `pop_phone:phone:answer` | `callId` | `{ ok, channel }` | 2/s ; appel en mémoire, `src` = appelé, état `ring` |
| `pop_phone:phone:decline` | `callId` | `{ ok }` | 2/s ; `src` = appelé, état `ring` |
| `pop_phone:phone:hangup` | `callId` | `{ ok }` | 2/s ; `src` participant ; autorisé mort (`allowDead`) |
| `pop_phone:phone:history` | aucun | `{ ok, items = [{ id, peer, dir = 'in' \| 'out' \| 'missed', at, secs }] }` | 2/s ; 50 derniers ; met `seen_calls = maintenant` (pastille à 0) |
| `pop_phone:phone:voicemail` | `{ to, text }` | `{ ok, id }` | 1/s ; texte 1-300 car. ; stocké comme message `ref = 'vm'` ; numéro `kind = 'phone'` seulement ; bloqué -> `err_unreachable` |
| `pop_phone:phone:voicemails` | aucun | `{ ok, items = [{ id, from, text, at }] }` | 2/s ; 30 derniers |

Déroulé d'un appel (mémoire serveur `calls[id] = { id, from = src, to = src, fn, tn, state, answeredAt }`, `byPlayer[src] = id`) :
1. `call` : insère `pop_phone_calls` (`status = 'missed'` par défaut), envoie `pop_phone:client:call { id, state = 'ring', from = fn, name?, silent }` à l'appelé, `SetTimeout(Config.RingSeconds * 1000)` -> fin `missed` si toujours `ring`.
2. `answer` : `state = 'active'`, `channel = Config.CallChannelBase + id`, `exports['pma-voice']:setPlayerCall(from, channel)` et `(to, channel)` (exports **serveur**, sous `pcall`), `state = 'active'` envoyé à l'appelant. Puis, **pendant l'appel seulement**, une vérification toutes les 20 s (`SetTimeout` en chaîne) : les deux joueurs chargés et portant l'objet, sinon fin `lost`.
3. Fin (`hangup`, `decline`, sonnerie écoulée, départ, perte de l'objet) : `setPlayerCall(src, 0)` pour les deux si actif, `UPDATE pop_phone_calls (status, answered_at, ended_at)`, `state = 'end'` avec `why` à l'autre participant.
Pourquoi `setPlayerCall` côté serveur plutôt que `setCallChannel` côté client : le serveur reste seul juge de qui rejoint quel canal, et c'est déjà le choix de POP Tab.

### 4.4 Contacts (mêmes réponses que `pop_tablet:contacts:*`)

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:contacts:list` | aucun | `{ ok, items = [{ id, name, phone, mail = '', addr = '', notes, grp = '', fav }] }` | 3/s ; triés par nom |
| `pop_phone:contacts:save` | `{ id?, name, phone, notes?, fav? }` | `{ ok, id }` | 3/s ; <= 1 Ko ; nom 1-60 car. ; numéro valide ou `''` ; note <= 200 car. ; `mail`, `addr`, `grp` ignorés ; 200 contacts max (`err_limit`) ; modification : `WHERE id = ? AND identifier = ?` |
| `pop_phone:contacts:delete` | `id` | `{ ok }` | 3/s ; `WHERE id = ? AND identifier = ?` |

### 4.5 Photos (même contrat que `pop_tablet:photos:*`, réduit)

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:photos:capture` | `{ kind? = 'photo' \| 'portrait', crop? = { x, y, w, h } }` | sans `crop` : `{ ok, id }` ; avec `crop` : `{ ok, token, img, crop, kind }` (rien d'enregistré) | 1 prise / 3 s ; capteur dispo (`err_unavailable`) ; `Config.MaxPhotos` (`err_photos_full`) ; `crop` en fractions 0-1, `w,h > 0.05`, `x+w <= 1`, `y+h <= 1` ; image `data:image/(webp\|jpeg\|png);base64,...` seulement ; sans crop <= 200 Ko, brute avec crop <= 1,5 Mo ; jeton 24 car., 30 s, 2 max par joueur, usage unique |
| `pop_phone:photos:save` | `{ token, img }` | `{ ok, id }` | 2/s ; jeton valide, à ce joueur ; image <= 200 Ko, type vérifié ; recompte `MaxPhotos` |
| `pop_phone:photos:list` | `{ scope? = 'all' \| 'fav', offset? }` | `{ ok, items = [{ id, fav, taken, thumb }], more, counts? = { all, fav } }` | 6/s ; 30 par page ; `counts` seulement si `offset = 0` |
| `pop_phone:photos:get` | `id` | `{ ok, photo = { id, data, fav, taken } }` | 10/s ; `WHERE id = ? AND identifier = ?` |
| `pop_phone:photos:delete` | `id` | `{ ok, permanent = true, wallReset }` | 5/s ; suppression définitive ; si c'était le fond d'écran : `wall = Config.Wallpapers[1]`, `wallReset = true` |
| `pop_phone:photos:favorite` | `id` ou `{ id, on? }` | `{ ok, fav }` | 6/s |
| `pop_phone:photos:thumb` | `{ id, data }` | `{ ok }` | 20/s ; vignette faite par la NUI, image <= 24 Ko |

Capture (serveur, jamais d'URL ni de clé côté client) :
- `screencapture` lancé : `exports.screencapture:serverCapture(src, { encoding = 'webp', maxWidth = 960 }, cb(img))` (avec `crop` : `maxWidth = 1280, maxHeight = 720`). Même usage que `pop_tablet/server/apps/photos.lua`.
- Sinon `screenshot-basic` lancé : `exports['screenshot-basic']:requestClientScreenshot(src, { encoding = 'jpg', quality = 0.7 }, cb(err, data))`.
- Attente bornée 7 s (`promise` + `SetTimeout`), puis revérifier que le joueur porte toujours l'objet.

### 4.6 Banque

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:bank:get` | aucun | `{ ok, balance, items = [{ id, peer, amount, dir = 'in' \| 'out', at }] }` | 2/s ; appli autorisée (7.4) ; `Bridge.GetMoney(src, 'bank')` ; 20 derniers virements |
| `pop_phone:bank:transfer` | `{ to, amount }` | `{ ok, balance, item }` | 1 / 5 s ; appli autorisée ; `amount` entier `1..Config.Bank.MaxTransfer` (`err_amount`) ; `to` valide, pas moi (`err_self`), numéro `kind = 'phone'` d'un joueur **en ligne** (`err_unreachable`) ; `Bridge.RemoveMoney(src, 'bank', amount, 'pop_phone')` (faux -> `not_enough_money`) puis `Bridge.AddMoney(cible, 'bank', amount, 'pop_phone')` ; si l'ajout échoue : rembourser l'émetteur, `err_db` ; puis `INSERT pop_phone_transfers` ; `Bridge.Notify(cible, L('bank_received', montant formaté, numéro))` |

Note : l'argent passe par le compte `bank` du framework (le même que pop_bank crédite pour les chèques). pop_phone ne touche pas aux coffres de pop_bank. Montant formaté côté serveur : séparateur de milliers espace + `Config.Currency`.

### 4.7 Services

| Callback | Arguments | Retour | Limites / contrôles propres |
|---|---|---|---|
| `pop_phone:services:call` | `{ id, text? }` | `{ ok }` | 1 / 60 s par joueur **et** par service (`{ ok = false, err = 'cooldown', wait = secondes }`) ; `id` existe dans `Config.Services` ; texte 0-200 car. ; position `Bridge.GetCoords(src)` |

Dispatch, dans l'ordre :
1. `id == 'police'` et `pop_police` lancé : `exports.pop_police:createCall(2, L('service_call_label', text ~= '' and text or L('service_police')), coords, numéro, 'PHONE')` sous `pcall`. Vrai -> étape 3.
2. Sinon (et pour tout autre service) : destinataires = `Bridge.GetPlayers()` filtrés par `Bridge.HasJob(p, service.jobs)` et `Bridge.GetJob(p).onDuty ~= false`. Aucun -> `err_no_unit`. Sinon `pop_phone:client:alert { id = compteur, service = id, from = numéro, text, x, y }` à chacun.
3. Dans les deux cas : `TriggerEvent('pop_phone:serviceCall', src, id, coords, text, numéro)`, réponse `{ ok = true }`.
`pop_ems:createCall` n'est **pas** utilisé : il ferme l'appel si le patient n'est pas à terre (voir `pop_ems/server/calls.lua`), or un joueur mort ne peut pas ouvrir son téléphone.

---

## 5. Messages NUI

Préfixe `phone:` dans les deux sens. Lua -> NUI : `SendNUIMessage({ action = 'phone:<nom>', data = ... })`. NUI -> Lua : `RegisterNUICallback('phone:<nom>', fn(data, cb))`, `cb` immédiat ou à la réponse du serveur, toujours `{ ok, ... }`. Les messages `pop:*` du kit sont ignorés par la page.

### 5.1 Lua -> NUI

| action | data | Quand |
|---|---|---|
| `phone:open` | `Boot` (4.1) + `{ clock = { h, m, day, month, year, msPerMin }, lang, rtl, accent, ring? }` | Ouverture réussie. `clock` : `GetClockHours/Minutes`, `GetClockDayOfMonth`, `GetClockMonth`, `GetClockYear`, `GetMillisecondsPerGameMinute`. `ring` : présent si un appel sonne -> ouvre directement l'appli Téléphone avec `data = { ring = { id, from } }` (sans passer par l'écran verrouillé). |
| `phone:close` | `{}` | Fermeture (Échap, export, mort, objet perdu). La page démonte l'écran (aucune minuterie) sauf `CallPill` si un appel existe. |
| `phone:message` | `msg` (3.1) + `{ open }` | SMS reçu. Ouvert : bannière + pastille + event `pop-message` pour l'appli. Son `sms.ogg` si `silent = false` (ouvert ou fermé). |
| `phone:read` | `{ by }` | Accusé de lecture : event `pop-message` `{ read = by }` (même forme que la tablette). |
| `phone:call` | `{ id, state, from, name?, why?, silent?, open }` | Event `pop-call` pour l'appli. Ouvert + `ring` : ouvre Téléphone avec `data.ring`. Fermé : `CallPill` (entrant : `call_pill_incoming` + `call_open_hint` ; actif : `call_pill_active` + durée). Sonnerie `settings.ring` au volume `settings.vol` si `ring` et pas silencieux, arrêt à `active`/`end`. |
| `phone:alert` | `{ id, service, from, text, x, y, open }` | Ouvert : bannière avec bouton `alert_gps` -> `phone:waypoint`. |

Avant la première ouverture, la NUI ne connaît pas les réglages : le serveur joint `silent` aux events, et le client envoie `{ ring, vol }` du cache serveur dans `phone:call` (champs `ringFile`, `vol`) pour que la sonnerie marche téléphone jamais ouvert. Le serveur les ajoute à l'event `pop_phone:client:call` de sonnerie.

### 5.2 NUI -> Lua (`RegisterNUICallback`)

| Nom | data | Réponse | Effet / contrôles client |
|---|---|---|---|
| `phone:ready` | `{}` | `{ ok, locale, rtl, accent }` | Page chargée. `locale` = table anglaise complétée par `Config.Locale` (+ `_rtl`). Si le téléphone est ouvert, renvoie aussi `phone:open`. |
| `phone:close` | `{}` | `{ ok }` | Ferme : focus rendu, animation et objet retirés (sauf appel actif : anim d'appel), caméra coupée. |
| `phone:relay` | `{ name, data }` | réponse du serveur | Relais générique vers `pop_phone:<name>`. Refus `err_unknown_call` si `name` n'est pas dans `PhoneShared.Relay`, `err_session` si le téléphone est fermé, `err_too_large` si `#json.encode(data)` dépasse 1,6 Mo pour `photos:save` ou 4 Ko pour tout autre nom. |
| `phone:camera` | `{ action = 'start' \| 'stop' \| 'selfie' \| 'zoom' \| 'look', on?, level?, dx?, dy? }` | `{ ok }` | Natives `CreateMobilePhone(0)`, `CellCamActivate(true, true)`, `CellCamActivateSelfieMode`, zoom par FOV (3 niveaux), visée souris. L'objet en main est caché pendant la caméra. `stop` : `CellCamActivate(false, false)`, `DestroyMobilePhone()`. |
| `phone:waypoint` | `{ x, y }` | `{ ok }` | `SetNewWaypoint(x, y)` (nombres finis, `|x|, |y| <= 10000`). |

`PhoneShared.Relay` (liste blanche exacte) :
```
settings:save
messages:threads messages:thread messages:send messages:read messages:block messages:media
phone:call phone:answer phone:decline phone:hangup phone:history phone:voicemail phone:voicemails
contacts:list contacts:save contacts:delete
photos:capture photos:save photos:list photos:get photos:delete photos:favorite photos:thumb
bank:get bank:transfer
services:call
```

### 5.3 Côté page

- `NuiApi.call(name, data)` -> `phone:relay { name, data }` ; `NuiApi.post(action, data)` -> `phone:<action>` (ex. l'appli Caméra poste `camera` -> `phone:camera`).
- Events DOM attendus par les applis partagées (mêmes noms que la tablette) : `pop-message`, `pop-call`, `pop-open-app`, `pop-camera-look`. Le système `device-phone` les émet.
- Échap = `phone:close`. Hors jeu (`GetParentResourceName` absent) : `mock.ts`.
- Au repos (fermé, sans appel) : aucune minuterie, aucune animation, aucun son. La pastille d'appel n'a qu'un `setInterval` de 1 s pendant un appel actif.
- Montants (Banque) : `Intl.NumberFormat(lang)` + `currency` du Boot. Dates : heure du jeu pour la barre d'état, heure réelle (`at` en secondes) pour les listes, comme la tablette.

---

## 6. Exports publics

### 6.1 Serveur (`exports.pop_phone:<Nom>`)

| Export | Retour | Rôle |
|---|---|---|
| `GetNumber(src)` | string \| nil | Numéro du personnage chargé. |
| `GetSourceByNumber(number)` | number \| nil | Joueur en ligne qui a ce numéro. |
| `Open(src)` | bool | Ouvre le téléphone si le joueur porte l'objet et est vivant (`pop_phone:client:open`). Sert à pop_inventory (15.1). |
| `IsInCall(src)` | bool | Appel actif ou en sonnerie. |
| `SendMessage(from, to, body)` | bool, err? | SMS d'un script (ex. garage) : `from` = nom court 1-20 car. (lettres, chiffres, espace), `to` = numéro de téléphone, `body` 1-500 car. Stocké `ref = 'sys'` : on ne peut pas y répondre (la NUI masque le champ, `msg_no_reply`). Journalisé avec `GetInvokingResource()` en `Config.Debug`. |
| `NumberExists(number)` | bool | Numéro présent dans `pop_numbers` (tout appareil). |
| `NetDeliver(msg)` | bool, err? | Remise d'un SMS venant d'un autre appareil POP. `msg = { from, to, body, kind = 'text' \| 'location', ref? }`. Accepté seulement si `GetInvokingResource()` est dans `PhoneShared.NetPeers = { 'pop_tablet' }`, `to` est `kind = 'phone'`, `from` existe dans `pop_numbers`, mêmes contrôles de taille que `messages:send`, `from` non bloqué par le destinataire. Insère dans `pop_phone_messages` et pousse `pop_phone:client:message`. |

### 6.2 Appel sortant vers la tablette

`messages:send` vers un numéro `kind = 'tablet'` : si `GetResourceState('pop_tablet') == 'started'`, `pcall(function() return exports.pop_tablet:NetDeliver(m) end)` avec `m = { from = mon numéro, to, body, kind, ref }`. Export absent, erreur ou `false` -> `err_unreachable`, rien n'est enregistré. `true` -> la copie envoyée est enregistrée dans `pop_phone_messages`.

### 6.3 Client (`exports.pop_phone:<Nom>`)

| Export | Retour | Rôle |
|---|---|---|
| `IsOpen()` | bool | Téléphone ouvert. |
| `Close()` | | Ferme. |
| `Open()` | | Demande l'ouverture (mêmes contrôles serveur que la touche). |

---

## 7. Client : comportement

### 7.1 Ouverture
1. Commande `pop_phone` + `RegisterKeyMapping('pop_phone', L('key_open'), 'keyboard', Config.OpenKey)`. Refus local si déjà ouvert ou `IsPauseMenuActive()`.
2. `Callback.Await('pop_phone:open')`. Échec : `Bridge.Notify(L(err), 'error')`.
3. `SetNuiFocus(true, true)`, `SendNUIMessage phone:open`, animation + objet (7.2).
4. Mort pendant l'ouverture : event `gameEventTriggered` (`CEventNetworkEntityDamage`, victime = `PlayerPedId()` et `IsEntityDead`) -> fermeture. Aucune boucle.

### 7.2 Animation et objet (`client/anim.lua`)
- Ouvert sans appel : `cellphone@` / `cellphone_text_read_base` (à pied) ou `anim@cellphone@in_car@ps` / `cellphone_text_read_base` (en véhicule), flag 49.
- Appel actif (ouvert ou non) : `cellphone@` / `cellphone_call_listen_base` (ou `anim@cellphone@in_car@ps` / `cellphone_call_listen_base`).
- Objet `Config.Prop` attaché à l'os `Config.Prop.bone`. Chargements bornés à 1 s. Tout est retiré à la fermeture (sans appel), à la fin d'appel (fermé), à la caméra et à `onResourceStop`.

### 7.3 Performance client
- Au repos : **0 thread**. Pendant la caméra seulement : un thread `Wait(0)` (`HideHudAndRadarThisFrame`, contrôles de la caméra), arrêté avec la caméra.
- Points d'alerte : supprimés par `SetTimeout`, aucune boucle.
- Nettoyage à `onResourceStop` : focus, caméra, animation, objet, points d'alerte. Le client n'appelle jamais `setCallChannel` (la voix est posée par le serveur).

### 7.4 Applis visibles (`apps` du Boot, décidé par le serveur)

| id | Visible si | Source |
|---|---|---|
| `telephone` | toujours | `src/apps/telephone` (partagée) |
| `messages` | toujours | `src/apps/messages` (partagée) |
| `contacts` | toujours | `src/apps/contacts` (partagée) |
| `camera` | `screencapture` ou `screenshot-basic` lancé | `src/apps/camera` (partagée) |
| `photos` | même condition que `camera` | `src/apps/photos` (partagée) |
| `reglages` | toujours | `src/apps/reglages-tel` (nouvelle) |
| `banque` | `pop_bank` lancé et `Bridge.Framework ~= 'standalone'` | `src/apps/banque` (nouvelle) |
| `services` | `Bridge.Framework ~= 'standalone'` | `src/apps/services` (nouvelle) |

Accueil, ordre fixe (pas de configuration) :
- **Dock** : `telephone`, `messages`, `camera`, `reglages`.
- **Grille** : `contacts`, `photos`, `banque`, `services`.
- Une appli non visible est retirée et les suivantes se tassent (pas de trou). Sans `camera`, le dock garde 3 icônes centrées.

### 7.5 Capacités passées aux applis partagées (`caps`)

| Appli | caps (valeur sur le téléphone) |
|---|---|
| messages | `groups: false, pins: false, attachPhoto: true, attachContact: false, attachLocation: true, block: true` (`attachPhoto` vaut `false` si `photos` n'est pas visible) |
| telephone | `voicemail: true, callControls: false` (muet et haut-parleur masqués : pma-voice ne les gère pas, aucune fonction factice) |
| contacts | `extraFields: false` (mail, adresse, groupe masqués), `share: false` |
| photos | `albums: false, rating: false, filters: false, trash: false, wallpaper: true` |
| camera | `modes: false` (photo + selfie seulement) |

---

## 8. Schéma SQL

Créé au démarrage (`CREATE TABLE IF NOT EXISTS`, `server/db.lua`), copie dans `install/sql.sql`. InnoDB, utf8mb4. Dates en `BIGINT` (epoch secondes serveur, `os.time()`).

```sql
-- Annuaire commun à tous les appareils POP (téléphone, tablette). Un numéro n'existe qu'une fois.
CREATE TABLE IF NOT EXISTS pop_numbers (
  number      VARCHAR(16)  NOT NULL PRIMARY KEY,
  kind        ENUM('phone','tablet') NOT NULL,
  owner       VARCHAR(64)  NOT NULL,              -- identifier du personnage (phone) ou serial (tablet)
  created_at  BIGINT       NOT NULL,
  UNIQUE KEY uq_owner (kind, owner)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_users (
  identifier  VARCHAR(64)  NOT NULL PRIMARY KEY,  -- Bridge.GetIdentifier
  number      VARCHAR(16)  NOT NULL UNIQUE,
  settings    TEXT         NULL,                  -- JSON { wall, ring, vol, silent, dark }
  blocked     TEXT         NULL,                  -- JSON [ numéros ], 50 max
  seen_calls  BIGINT       NOT NULL DEFAULT 0,
  created_at  BIGINT       NOT NULL,
  last_seen   BIGINT       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_messages (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(20)  NOT NULL,              -- numéro, ou nom court d'un script (ref = 'sys')
  to_number   VARCHAR(16)  NOT NULL,
  body        TEXT         NOT NULL,              -- <= 500 car.
  kind        ENUM('text','photo','location') NOT NULL DEFAULT 'text',
  ref         VARCHAR(64)  NULL,                  -- id photo, 'x,y', 'vm', 'sys'
  sent_at     BIGINT       NOT NULL,
  read_at     BIGINT       NULL,
  KEY idx_to_read (to_number, read_at),
  KEY idx_pair (from_number, to_number, id),
  KEY idx_sent (sent_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_calls (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(16)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  started_at  BIGINT       NOT NULL,
  answered_at BIGINT       NULL,
  ended_at    BIGINT       NULL,
  status      ENUM('missed','answered','declined','busy') NOT NULL DEFAULT 'missed',
  KEY idx_from (from_number, id),
  KEY idx_to (to_number, status, started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_contacts (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  identifier  VARCHAR(64)  NOT NULL,
  name        VARCHAR(60)  NOT NULL,
  number      VARCHAR(16)  NOT NULL DEFAULT '',
  note        VARCHAR(200) NOT NULL DEFAULT '',
  favorite    TINYINT(1)   NOT NULL DEFAULT 0,
  KEY idx_owner (identifier, name),
  KEY idx_owner_number (identifier, number)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_photos (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  identifier  VARCHAR(64)  NOT NULL,
  data        MEDIUMTEXT   NOT NULL,              -- data URI <= 200 Ko
  thumb       TEXT         NULL,                  -- data URI <= 24 Ko
  taken_at    BIGINT       NOT NULL,
  favorite    TINYINT(1)   NOT NULL DEFAULT 0,
  KEY idx_owner (identifier, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_transfers (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(16)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  amount      INT UNSIGNED NOT NULL,
  at          BIGINT       NOT NULL,
  KEY idx_from (from_number, id),
  KEY idx_to (to_number, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

Règles :
- **Numéro** : format `Config.NumberFormat` (`#` = chiffre, autre caractère = littéral). Génération aléatoire, 5 essais : si la table `pop_tablet_devices` existe (vérifié **une fois** au démarrage par `SHOW TABLES LIKE 'pop_tablet_devices'`), `SELECT 1 FROM pop_tablet_devices WHERE phone = ?` d'abord (lecture seule, protège les tablettes créées avant le lot « Réseau POP ») ; puis `INSERT IGNORE INTO pop_numbers` (1 ligne insérée = libre) ; puis `INSERT pop_phone_users`. 5 échecs : erreur claire en console, `pop_phone:open` répond `err_db`.
- Listes : jamais de `SELECT data` dans `photos:list` (seulement `id, favorite, taken_at, thumb`).
- Nettoyage au **démarrage seulement** : `DELETE` des messages, appels et virements plus vieux que `Config.RetentionDays`. Aucune boucle.
- Aucun solde en base : le solde reste au framework ; `pop_phone_transfers` n'est qu'un historique.

---

## 9. `config.lua`

```lua
Config = {}

-- ===== Réglages communs POP (copiés de templates/pop_base, ne pas renommer) =====
Config.Locale = 'fr'          -- en, fr, es, de, ar (a missing key falls back to 'en')
Config.Debug = false          -- console logs (journal)
Config.Framework = 'auto'     -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'     -- unused by pop_phone, kept for the common block
Config.Notify    = 'auto'     -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5d90ec'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

-- ===== pop_phone =====
-- Item needed to use the phone (objet requis). Ignored when no item inventory is found (standalone / 'none'). false = never required.
Config.Item = 'phone'
-- Default key (touche par défaut) ; each player can change it in FiveM key bindings.
Config.OpenKey = 'F1'
-- Phone number format: # = digit (même format que POP Tab).
Config.NumberFormat = '###-####'
-- Seconds before an unanswered call becomes missed (sonnerie).
Config.RingSeconds = 25
-- pma-voice call channel = CallChannelBase + call id (far from POP Tab channels 9000+).
Config.CallChannelBase = 1000000
-- Photos kept per character (photos par personnage).
Config.MaxPhotos = 50
-- Messages, calls and transfers older than this are deleted at startup (jours).
Config.RetentionDays = 60
-- Files in web/wallpapers/ and web/sounds/ (add your own files, list them here).
Config.Wallpapers = { 'pop-1.webp', 'pop-2.webp', 'pop-3.webp', 'pop-4.webp' }
Config.Ringtones  = { 'ring-1.ogg', 'ring-2.ogg', 'ring-3.ogg' }
-- Currency symbol shown in the Bank app (symbole monétaire).
Config.Currency = '$'
-- Bank app (shown only if pop_bank is started and a framework is found).
Config.Bank = { MaxTransfer = 100000 }
-- Emergency services. Name shown = locale key service_<id>. jobs = Bridge.HasJob format.
Config.Services = {
    { id = 'police',   jobs = { 'police', 'sheriff' }, color = '#2f6fd6', icon = 'shield', blip = { sprite = 60,  color = 3 } },
    { id = 'ems',      jobs = { 'ambulance' },         color = '#d64545', icon = 'cross',  blip = { sprite = 61,  color = 1 } },
    { id = 'mechanic', jobs = { 'mechanic' },          color = '#e0a030', icon = 'wrench', blip = { sprite = 446, color = 5 } },
}
-- How long a service alert stays on the responder's map (secondes).
Config.AlertBlipSeconds = 120
-- Prop in hand (objet en main).
Config.Prop = { model = 'prop_npc_phone_02', bone = 28422, offset = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) }
```

Icônes `shield`, `cross`, `wrench` : jeu d'icônes SVG embarqué dans `src/apps/services` (traits simples). Un id inconnu affiche une icône générique et le nom `service_<id>` (sinon l'id brut).

---

## 10. Clés de traduction

Fichiers `locales/en.lua`, `fr.lua`, `es.lua`, `de.lua`, `ar.lua` (`Locales.ar._rtl = true`). **Mêmes clés dans les 5**, mêmes `%s`/`%d` dans le même ordre. Tutoiement en fr. **Aucun tiret long** dans les textes. Vérification : `lua5.4 tools/check-locales.lua "resources/[pop]/pop_phone"`.

Les textes **internes aux applis partagées** (`tel.*`, `msg.*`, `con.*`, `cam.*`, `pho.*`, `com.*`) restent dans `ui/pop-os/src/i18n/*.ts` (déjà traduits). Le `t()` du téléphone lit **d'abord** la table Lua (le serveur peut donc tout surcharger), puis ces tables, puis l'anglais, puis la clé. Tout texte propre au téléphone est en Lua, jamais en dur dans le TS.

Clés communes du gabarit (gardées) : `cancel`, `confirm`, `close`, `interact`, `progress_cancelled`, `no_permission`, `wrong_job`, `too_far`, `not_enough_money`, `missing_item`, `inventory_full`, `cooldown`, `busy`, `error`.

| Clé | fr | en |
|---|---|---|
| `os_name` | POP OS | POP OS |
| `key_open` | Ouvrir le téléphone | Open phone |
| `no_phone` | Tu n'as pas de téléphone. | You don't have a phone. |
| `lock_hint` | Glisse vers le haut pour déverrouiller | Swipe up to unlock |
| `lock_empty` | Aucune notification | No notifications |
| `app_telephone` | Téléphone | Phone |
| `app_messages` | Messages | Messages |
| `app_contacts` | Contacts | Contacts |
| `app_camera` | Appareil photo | Camera |
| `app_photos` | Photos | Photos |
| `app_reglages` | Réglages | Settings |
| `app_banque` | Banque | Bank |
| `app_services` | Services | Services |
| `msg_notif` | Message de %s : %s | Message from %s: %s |
| `msg_photo` | Photo | Photo |
| `msg_location` | Position | Location |
| `msg_no_reply` | Tu ne peux pas répondre à ce message. | You can't reply to this message. |
| `call_incoming` | Appel entrant : %s | Incoming call: %s |
| `call_missed` | Appel manqué : %s | Missed call: %s |
| `call_voicemail` | Nouveau message vocal de %s | New voicemail from %s |
| `call_pill_incoming` | Appel entrant : %s | Incoming call: %s |
| `call_pill_active` | En appel avec %s | On a call with %s |
| `call_open_hint` | Ouvre ton téléphone pour répondre | Open your phone to answer |
| `set_number` | Mon numéro | My number |
| `set_wallpaper` | Fond d'écran | Wallpaper |
| `set_wallpaper_n` | Fond %d | Wallpaper %d |
| `set_wallpaper_photo` | Choisir une photo | Choose a photo |
| `set_ringtone` | Sonnerie | Ringtone |
| `set_ringtone_n` | Sonnerie %d | Ringtone %d |
| `set_volume` | Volume | Volume |
| `set_silent` | Mode silencieux | Silent mode |
| `set_dark` | Mode sombre | Dark mode |
| `set_blocked` | Numéros bloqués | Blocked numbers |
| `set_blocked_empty` | Aucun numéro bloqué | No blocked numbers |
| `set_unblock` | Débloquer | Unblock |
| `set_about` | À propos | About |
| `bank_balance` | Solde | Balance |
| `bank_transfer` | Virement | Transfer |
| `bank_to` | Numéro du destinataire | Recipient number |
| `bank_amount` | Montant | Amount |
| `bank_send` | Envoyer | Send |
| `bank_history` | Derniers virements | Recent transfers |
| `bank_empty` | Aucun virement | No transfers |
| `bank_sent` | Virement de %s envoyé au %s | Transfer of %s sent to %s |
| `bank_received` | Tu as reçu %s du %s | You received %s from %s |
| `bank_confirm` | Envoyer %s au %s ? | Send %s to %s? |
| `services_title` | Appeler un service | Call a service |
| `service_police` | Police | Police |
| `service_ems` | Urgences médicales | Medical services |
| `service_mechanic` | Mécano | Mechanic |
| `service_hint` | Décris ta situation (facultatif) | Describe your situation (optional) |
| `service_position` | Ta position sera envoyée. | Your location will be shared. |
| `service_send` | Appeler | Call |
| `service_sent` | Ton appel a été transmis. | Your call has been sent. |
| `service_call_label` | Appel téléphone : %s | Phone call: %s |
| `alert_received` | Appel %s : %s | %s call: %s |
| `alert_gps` | Itinéraire | Directions |
| `alert_blip` | Appel %s | %s call |
| `err_payload` | Demande invalide. | Invalid request. |
| `err_not_found` | Numéro introuvable. | Number not found. |
| `err_unreachable` | Ce numéro est injoignable. | This number is unreachable. |
| `err_busy` | La ligne est occupée. | The line is busy. |
| `err_self` | Tu ne peux pas faire ça avec ton propre numéro. | You can't do that with your own number. |
| `err_rate` | Doucement, réessaie dans un instant. | Slow down, try again in a moment. |
| `err_no_voice` | Les appels ne sont pas disponibles sur ce serveur. | Calls are not available on this server. |
| `err_no_item` | Tu n'as plus ton téléphone. | You no longer have your phone. |
| `err_dead` | Impossible pour le moment. | Not possible right now. |
| `err_session` | Le téléphone est fermé. | The phone is closed. |
| `err_unknown_call` | Action inconnue. | Unknown action. |
| `err_too_large` | C'est trop long. | That's too long. |
| `err_limit` | Limite atteinte. | Limit reached. |
| `err_photos_full` | Galerie pleine : supprime des photos. | Gallery full: delete some photos. |
| `err_unavailable` | Indisponible pour le moment. | Unavailable right now. |
| `err_amount` | Montant invalide. | Invalid amount. |
| `err_no_unit` | Personne n'est disponible pour le moment. | Nobody is available right now. |
| `err_timeout` | Pas de réponse, réessaie. | No answer, try again. |
| `err_db` | Erreur du serveur, réessaie. | Server error, try again. |

es, de, ar : traductions naturelles et courtes des mêmes clés (`os_name` reste « POP OS »).

---

## 11. Sécurité (le serveur est seul juge)

`Phone.Guard(src, opts)` à **chaque** callback, sans cache de confiance :
1. `src` est un joueur chargé (`Bridge.GetPlayer`) et son entrée de cache existe (numéro chargé à `Bridge.OnPlayerLoaded`). Sinon `err_session`.
2. Objet porté : `Bridge.HasItem(src, Config.Item)` si un inventaire à objets est détecté (`Bridge.Inventory ~= 'none'`, framework non standalone) et `Config.Item ~= false`. Sinon `err_no_item`.
3. Vivant (`Bridge.IsDead`) sauf `opts.allowDead` (`phone:hangup`, `phone:decline`). Sinon `err_dead`.
4. Charge utile : type attendu, taille `#json.encode(data) <= opts.maxBytes`, chaînes en UTF-8 valide (`utf8.len`), sans caractère de contrôle (sauf `\n` dans un SMS), nombres `math.tointeger` + bornes, énumérations fermées. Sinon `err_payload` / `err_too_large`.
5. Anti-spam : `Config.CallbackRateLimit` (module Callback) + limite par action (colonnes « Limites ») stockée par `src` en mémoire, vidée au départ. Dépassement : `err_rate`.
6. Propriété : toute requête sur contacts, photos, utilisateur a `identifier = ?` (celui du serveur) dans le `WHERE`. Messages : seulement ceux où le numéro **du serveur** est `from_number` ou `to_number`. L'identité (numéro, identifier) vient **toujours** du serveur, jamais d'un argument.
7. Appels : seul l'appelé répond ou refuse ; seuls les deux participants raccrochent ; canal pma-voice choisi et posé **par le serveur** ; fin propre au départ (`Bridge.OnPlayerDropped`, `Bridge.OnPlayerUnloaded`) et à la perte de l'objet.
8. Banque : montant entier borné, solde vérifié par `Bridge.RemoveMoney`, retrait **avant** l'ajout, remboursement si l'ajout échoue, destinataire en ligne, jamais soi-même. Appli autorisée revérifiée à chaque appel (pop_bank lancé, framework présent).
9. Position (SMS, services) : `Bridge.GetCoords(src)` uniquement.
10. Photos : capture demandée par le serveur ; type d'image vérifié par motif strict ; tailles bornées ; jeton de recadrage lié au joueur, 30 s, usage unique ; une photo jointe ou mise en fond doit appartenir au joueur.
11. Exports : `NetDeliver` refuse toute ressource hors `PhoneShared.NetPeers` ; `SendMessage` valide `from`, `to`, `body` comme un SMS.
12. Le relais NUI (`phone:relay`) a une liste blanche, mais **n'est pas** une sécurité : le serveur refait tout.
13. Refus journalisés seulement si `Config.Debug`.

---

## 12. Serveur : cycle de vie

- Démarrage (`server/main.lua`) : création des tables, nettoyage de rétention, détection unique de `pop_tablet_devices`, `Bridge.RegisterUsableItem(Config.Item, function(src) Phone.Open(src) end)` (si l'inventaire le permet ; pop_inventory : voir 15.1).
- `Bridge.OnPlayerLoaded(src)` (aussi émis au redémarrage pour les joueurs déjà là) : `SELECT` utilisateur par identifier, création + numéro si absent, cache `users[src] = { identifier, number, settings, blocked }`, tables `bySrc` / `byNumber`. `last_seen` mis à jour.
- `Bridge.OnPlayerUnloaded(src)` et `Bridge.OnPlayerDropped(src)` : fin d'appel (`lost`), vidage du cache, des limites, des jetons photo.
- Aucune boucle serveur. Minuteries : sonnerie d'un appel, vérification toutes les 20 s **pendant** un appel actif. Au plus une requête SQL par callback, sauf `open` (non-lus + appels manqués + 5 récents) et `bank:transfer`.

---

## 13. Performance (objectif 0,00 ms au repos, client et serveur)

| Où | Règle |
|---|---|
| Client au repos | Aucun thread. Touche par `RegisterKeyMapping`. Mort détectée par event. |
| Client ouvert | Aucun `Wait(0)` sauf caméra active. Animation en boucle par flag, pas par thread. |
| NUI | Démontée à la fermeture (hors pastille d'appel). Heure calculée localement depuis `clock`. `React.memo` sur les listes, liste virtualisée au-delà de 100. Un seul plan avec `backdrop-filter` visible à la fois. |
| Réseau | Push seulement, pas de sondage. Paquets < 1 Ko (sauf photos demandées). |
| Serveur | Index sur chaque filtre. Pas de `SELECT *`. Cache numéro <-> source en mémoire. |

---

## 14. Vérifications avant push

1. `luacheck "resources/[pop]/pop_phone"` 0/0 ; `luac5.4 -p` sur chaque `.lua` ; `lua tests/run.lua` OK.
2. `lua5.4 tools/check-locales.lua "resources/[pop]/pop_phone"` OK (5 langues, mêmes clés).
3. `cd ui/pop-os && pnpm typecheck && pnpm test && pnpm check && pnpm build && pnpm build:phone && pnpm e2e`.
4. Captures de la NUI en **fr** et en **ar** (RTL) : écran verrouillé, accueil, Messages, Téléphone (appel), Banque, Services.
5. En jeu (client, sur ESX) : ouverture par touche et par objet, SMS et appel entre deux joueurs (avec pma-voice), photo, virement, appel police, `resmon` 0,00 ms au repos client et serveur.
6. Tablette non régressée : ouvrir POP Tab, Messages, Téléphone, Contacts, Photos, Appareil photo.

---

## 15. Intégrations hors de ce lot (à faire par le Chef, dans les ressources concernées)

### 15.1 pop_inventory (`config/items_1.lua`, objet `phone`)
pop_inventory déclare ses objets utilisables dans sa config (le bridge ne peut pas les enregistrer). Dans `phone.onUse`, ajouter une branche **après lb-phone et avant pop_tablet** :
```lua
elseif GetResourceState('pop_phone') == 'started' then
  pcall(function() exports.pop_phone:Open(source) end)
```
Toujours `return false` (l'objet n'est pas consommé). Le conteneur « carte SIM » de l'objet reste sans effet pour pop_phone.

### 15.2 pop_tablet : lot « Réseau POP » (facultatif, pour les SMS entre téléphone et tablette)
1. À la création d'une tablette : `INSERT INTO pop_numbers (number, kind, owner, created_at) VALUES (?, 'tablet', serial, ?)`, et générer le numéro en vérifiant `pop_numbers` (unicité commune). Migration unique au démarrage : `INSERT IGNORE INTO pop_numbers SELECT phone, 'tablet', serial, created_at FROM pop_tablet_devices`.
2. Export `NetDeliver(msg)` : mêmes champs et règles que 6.1 (`NetPeers = { 'pop_phone' }`), insère dans `pop_tablet_messages`, alerte la tablette (`Tablet.Peer.Alert`).
3. Dans `messages:send` et `phone:voicemail` : si le numéro n'est pas une tablette mais est `kind = 'phone'` dans `pop_numbers`, appeler `exports.pop_phone:NetDeliver(...)` et garder la copie envoyée.
4. Appels tablette <-> téléphone : V2.
