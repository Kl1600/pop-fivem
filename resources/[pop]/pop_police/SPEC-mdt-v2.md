# pop_police · MDT v2 (appli Police de POP Tab) : cahier des charges

Contrat pour les devs Serveur, Client et NUI, qui travaillent en parallèle. Les noms (fichiers, actions, événements, clés, colonnes) sont **exacts** : ne pas les changer.

Base existante (ne pas casser) : `actions/tablet.lua` (appli `pop_police_mdt`, actions `home`, `search`, `citizen`, `addRecord`, `addNote`, `archiveRecord`, `fines`, `vehicle`, `postBulletin`, `deleteBulletin`, `warrants`, `addWarrant`, `closeWarrant`, `penal`), `html/mdt/index.html` + `mdt.js` (style « Réglages iPad »), dispatch F10 (`server.lua`, `client.lua`, table `tab_police_calls`), actions de terrain (`actions/*`).

Référence fonctionnelle : `docs/pop_tablet/specs/03-police.md` (fiches MET-POL-04, 08 à 10, 13, 22, 23, 36, 39, 40). Les écarts volontaires sont listés au §12.

---

## 1. Description et fonctionnalités

La v2 ajoute 4 onglets à l'appli Police, plus un statut radio dans l'en-tête.

1. **Dispatch** : appels en cours (911 des joueurs via `/911`, alertes automatiques du F10 : coups de feu, renforts, export `createCall`, appels créés par un agent), détail, prise d'appel (seul ou avec sa patrouille F10), itinéraire GPS, clôture avec motif, historique 30 jours. Statut radio de l'agent / de sa patrouille en 1 clic (10-8, 10-76, 10-23, 10-6, 10-7). Liste des agents en service.
2. **Rapports** : rédaction (titre, type, date des faits, lieu, texte, agents, civils, suspects, preuves liées, appel d'origine), brouillon ou publication, liste filtrée, recherche, lecture, archivage avec motif (rien n'est supprimé).
3. **Preuves** : casier à preuves numérique (photos par URL d'un domaine autorisé, description, lien à un ou plusieurs rapports et à un dossier citoyen), chaîne de garde simple (création, lien, transfert de garde, restitution, destruction, archivage), journal en écriture seule.
4. **Caméras** : caméras fixes de la ville déclarées dans la config, vue caméra scriptée côté client (souris, molette, flèches, sortie par Échap), réservée à un grade.

Règles générales :
- Toutes les actions v2 exigent **le service F10** (`hors_service` sinon). Les onglets existants gardent leur comportement actuel.
- Serveur seul juge : métier, grade, service, distance, existence des cibles, longueurs. La NUI ne reçoit **jamais** d'identifier (refs opaques, §4.2) ni de coordonnées d'appel (le serveur envoie une distance).
- 5 langues : fr, en, es, de, ar (RTL). Aucun texte en dur (Lua, JS, HTML), y compris l'existant de `mdt.js` qui passe aux locales dans cette version.
- Compatible ESX (Legacy et ancien), QBCore, Qbox via `bridge/` (§11). Seule dépendance : `oxmysql`. `pop_tablet` reste facultatif (sans lui, l'appli n'est pas enregistrée, le reste marche).
- 0,00 ms au repos : aucune boucle permanente ajoutée. Seule boucle `Wait(0)` : pendant la vue caméra, arrêtée à la sortie.

---

## 2. Arborescence (fichiers nouveaux ★, modifiés ✎)

```
resources/[pop]/pop_police/
├── fxmanifest.lua            ✎ ordre de chargement ci-dessous, es_extended retiré des dépendances
├── config.lua                ✎ + Config.Locale, Config.Debug, Config.Framework/Inventory/Notify/Target
├── SPEC-mdt-v2.md            ★ ce fichier
├── bridge/
│   ├── server.lua            ★ copie de templates/pop_base/bridge/server.lua (+ Bridge.OnJobChange, §11)
│   ├── client.lua            ★ copie de templates/pop_base/bridge/client.lua
│   └── db.lua                ★ serveur : requêtes personnages / véhicules par framework (§11.3)
├── shared/
│   └── locale.lua            ★ copie de templates/pop_base/shared/locale.lua
├── locales/
│   ├── fr.lua en.lua es.lua de.lua ar.lua   ★ mêmes clés partout, en = secours, ar._rtl = true
├── server.lua                ✎ F10 : expose la table globale PopPolice (§5.3), relais vers MdtCalls
├── client.lua                ✎ F10 : passe par Bridge (aucun ajout fonctionnel)
├── actions/
│   ├── config.lua            inchangé (Config.LawJobs, Config.Fines...)
│   ├── server.lua            ✎ passe par Bridge
│   ├── client.lua            ✎ passe par Bridge
│   └── tablet.lua            ✎ devient le routeur : enregistre l'appli, onCall → Mdt.Dispatch (§4)
├── mdt/
│   ├── config.lua            ★ partagé : Config.Mdt (§8)
│   ├── core.lua              ★ serveur : Mdt (refs, droits, service, limites, nettoyage, i18n, push)
│   ├── calls.lua             ★ serveur : MdtCalls (dispatch, 911, statut)
│   ├── reports.lua           ★ serveur : rapports
│   ├── evidence.lua          ★ serveur : preuves
│   ├── cameras.lua           ★ serveur : caméras (droits, en ligne / hors ligne, export)
│   └── client.lua            ★ client : /911, GPS, rue, vue caméra
├── html/mdt/
│   ├── index.html            ✎ nouveaux onglets, data-i18n, CSS déplacé
│   ├── mdt.css               ★ CSS existant (sorti de index.html) + composants v2 (§10.6)
│   └── mdt.js                ✎ textes par t(), onglets v2
└── install/
    └── sql.sql               ★ toutes les tables pop_police_* (existantes + v2)
```

`fxmanifest.lua` (ordre obligatoire) :

```lua
dependencies { 'oxmysql' }
shared_scripts { 'config.lua', 'actions/config.lua', 'mdt/config.lua', 'shared/locale.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client.lua', 'actions/client.lua', 'mdt/client.lua' }
server_scripts {
  '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'bridge/db.lua',
  'server.lua', 'actions/server.lua',
  'mdt/core.lua', 'mdt/calls.lua', 'mdt/reports.lua', 'mdt/evidence.lua', 'mdt/cameras.lua',
  'actions/tablet.lua',
}
files { ...existant..., 'html/mdt/mdt.css' }
escrow_ignore { 'config.lua', 'actions/config.lua', 'mdt/config.lua', 'locales/*.lua', 'bridge/*.lua' }
```

Tous les fichiers serveur d'une ressource partagent le même environnement Lua : les tables globales `PopPolice`, `Mdt`, `MdtCalls` sont visibles partout. Toujours tester leur présence avant usage depuis `server.lua` (`if MdtCalls then ... end`).

---

## 3. Événements réseau (noms exacts)

Les événements existants du F10 et des actions ne changent pas. Nouveaux :

| Nom | Sens | Paramètres | Rôle / contrôles serveur |
|---|---|---|---|
| `pop_police:server:call911` | client → serveur | `message: string`, `street: string` | Appel 911 d'un joueur (commande `/911`). Serveur : joueur chargé, cooldown `Config.Mdt.Emergency.cooldown` s, message nettoyé 3 à 200 car., rue nettoyée 80 car., **coordonnées prises sur le ped côté serveur**. |
| `pop_police:server:callStreet` | client → serveur | `callId: number`, `street: string` | Réponse à `client:streetFor`. Acceptée une seule fois, seulement du joueur à qui la demande a été faite, seulement si la rue de l'appel est vide. |
| `pop_police:server:cameraSwitch` | client → serveur | `dir: 1 \| -1` | Caméra suivante / précédente du même groupe. Revérifie droit, service, vue en cours. |
| `pop_police:server:cameraClosed` | client → serveur | aucun | Fin de vue (efface `viewing[src]`). |
| `pop_police:client:waypoint` | serveur → client | `{ x, y, label }` | Pose `SetNewWaypoint(x, y)` + notification `mdt_gps_set`. |
| `pop_police:client:streetFor` | serveur → client | `callId, { x, y, z }` | Le client calcule `GetStreetNameAtCoord` + `GetStreetNameFromHashKey` (rue 1, et « rue 1 / rue 2 » si croisement) et répond `server:callStreet`. |
| `pop_police:client:cameraView` | serveur → client | `{ id, label, group, coords = {x,y,z}, rot = {x,y,z}, fov, index, total }` | Ouvre (ou change) la vue caméra. |
| `pop_police:client:cameraLost` | serveur → client | aucun | Caméra passée hors ligne ou fin de service : « Signal perdu » 2 s puis sortie. |

Notifications au joueur : `Bridge.Notify(src, L(cle, ...), type)` (événement du bridge `pop_police:bridge:notify`). Aucun nouvel événement pour ça.

Événement serveur local (non réseau) émis pour les autres scripts : `TriggerEvent('pop_police:callCreated', id, { code, title, level, source })` et `TriggerEvent('pop_police:reportPublished', id, type)`.

---

## 4. Actions de l'appli (`onCall`) et messages iframe

### 4.1 Transport (inchangé)
La page envoie `window.parent.postMessage({ type: 'pop-app:call', appId: 'pop_police_mdt', action, data, id }, '*')` et reçoit `{ type: 'pop-app:result', id, ok, data }`. Contraintes POP : `action` ≤ 32 car. `[A-Za-z0-9_.-]`, `data` ≤ 4 Ko, réponse ≤ 16 Ko, 10 appels / s max par tablette.
La page reçoit aussi `pop-app:init` `{ layout, dark, accent, locale, rtl, data }` (`data.open` = onglet à ouvrir, voir caméras) et `pop-app:event` `{ name, data }`.

Réponse d'erreur : toujours `{ err = '<code>' }`. Codes : `pas_droit`, `hors_service`, `introuvable`, `champ_requis`, `trop_long`, `trop_vite`, `image`, `deja_clos`, `complet`, `verrouille`, `serveur`. La NUI affiche `t('mdt_err_' .. code)`.

### 4.2 Routeur (`actions/tablet.lua` + `mdt/core.lua`)
- Chaque action est déclarée une fois : `Mdt.Action(name, opts, fn)` avec `opts = { duty = bool, right = 'cle' | nil, write = bool }`. `fn(src, data, ctx)` où `ctx = { identifier, name, job, grade, duty }`.
- `onCall(src, serial, action, data)` : 1) `Mdt.IsOfficer(src)` (job dans `Config.LawJobs`) sinon `pas_droit` ; 2) action connue sinon `introuvable` ; 3) `opts.duty` et `PopPolice.IsOnDuty(src)` faux → `hors_service` ; 4) `opts.right` et `Mdt.Can(src, right)` faux → `pas_droit` ; 5) limite : lecture 15 / 10 s, écriture 1 / 1,5 s (règle `writeOk` actuelle), sinon `trop_vite` ; 6) `pcall(fn)` ; erreur → log `[pop_police] mdt <action> : <err>` + `serveur`.
- Les 14 actions existantes passent par `Mdt.Action` avec `duty = false` (comportement actuel). `archiveRecord` utilise `right = 'records.archive'` et `deleteBulletin` (cas non-auteur) `Mdt.Can(src, 'bulletin.manage')`, à la place de `grade_name == 'boss'`.
- **Refs** : `Mdt.Ref(src, identifier)` / `Mdt.Id(src, ref)` = les fonctions `refOf` / `idOf` actuelles, déplacées dans `core.lua`. Même table pour citoyens et agents. Vidée à `playerDropped`.
- Les ids numériques de rapports, preuves et appels ne sont pas des données personnelles : ils sont envoyés tels quels. Affichage : `A-%05d`, `R-%05d`, `P-%05d` (calculé côté NUI à partir de l'id, aucune colonne `numero`).

### 4.3 Actions communes v2

| Action | duty | droit | `data` | Retour |
|---|---|---|---|---|
| `i18n` | non | — | `{ lang, part }` (`part` ≥ 1) | `{ texts = { cle = 'texte' }, part, parts, rtl }`. Clés `mdt_*` de la langue demandée complétées par `en` ; découpé en morceaux ≤ 12 Ko. Langue inconnue → `Config.Locale`. |
| `me` | non | — | `{}` | `{ name, grade, dept, matricule, callsign, onDuty, status, rights = { ['calls.close_any'] = true, ... }, newCalls, cameras = bool }` |
| `dutySet` | non | — | `{ on = bool }` | `{ ok = true, onDuty }`. Appelle `PopPolice.SetDuty(src, on)`. |
| `statusSet` | oui | — | `{ code }` | `{ ok = true, status }`. `code` doit être dans `Config.Mdt.Status`. Appelle `PopPolice.SetSituation(src, code)` (s'applique à toute la patrouille F10, comme le F10). Limite propre 10 / 10 s. |
| `units` | oui | — | `{}` | `{ list = { { ref, name, matricule, grade, callsign, patrol, status } } }` (agents F10 en service, triés par patrouille puis matricule). |

`me.rights` contient toutes les clés de `Config.Mdt.Rights` avec `true/false` (la NUI grise ou cache ; le serveur revérifie toujours).

### 4.4 Dispatch (`mdt/calls.lua`)

| Action | duty | droit | `data` | Retour |
|---|---|---|---|---|
| `calls` | oui | — | `{ tab = 'open' \| 'history', q, page }` | `{ list = { Call }, more = bool }` |
| `callGet` | oui | — | `{ id }` | `{ call = CallDetail }` ou `introuvable` |
| `callTake` | oui | — | `{ id }` | `{ ok = true }` / `deja_clos` / `complet` |
| `callLeave` | oui | — | `{ id }` | `{ ok = true }` |
| `callGps` | oui | — | `{ id }` | `{ ok = true }` (envoie `client:waypoint`, sans rien modifier) |
| `callClose` | oui | preneur, sinon `calls.close_any` | `{ id, reason, note }` | `{ ok = true }` (déjà clos : `{ ok = true }` sans effet) |
| `callCreate` | oui | — | `{ type, level, text }` | `{ ok = true, id }` |

Formats :
```
Call = { id, code, title, titleKey, street, level (1 faible, 2 normal, 3 urgent), source ('911'|'gunshot'|'backup'|'alert'|'agent'),
         status ('new'|'taken'|'closed'), age (s depuis création), dist (m, entier arrondi à 10, nil si inconnu),
         hits, takers = { 'ADAM-12', '#14 J. Doe' }, mine = bool,
         closedReason, closedBy, closedAt ('dd/mm/YYYY HH:MM') }   -- 3 derniers champs seulement dans l'historique
CallDetail = Call + { description, caller = { name, ref } | nil, canClose = bool, reportId = number | nil }
```
- `title` : texte libre (911 : `L('mdt_call_911_title')` n'est pas stocké, voir `titleKey`) ; `titleKey` : clé de locale pour les alertes système (`mdt_call_gunshot`, `mdt_call_backup`, `mdt_call_911`, `mdt_calltype_<type>`). La NUI affiche `t(titleKey)` s'il existe, sinon `title`.
- Tri `open` : niveau décroissant (3 d'abord), puis plus récent. Pagination 20.
- `history` : appels `closed` des `Config.Mdt.Calls.HistoryDays` derniers jours, plus récent d'abord, `q` (2 à 40 car., `%` `_` échappés) sur titre, rue, ou numéro `A-xxxxx` / nombre. Lu en base.
- `callCreate` : `type` ∈ ids de `Config.Mdt.Calls.Types` (fixe code et niveau par défaut), `level` 1 à 3 (facultatif), `text` ≤ 300 car. Position = ped de l'agent (serveur). Limite propre 1 / 30 s. Passe par `PopPolice.CreateExternalCall` (§5.3) : le F10 pose blip et son comme pour toute alerte. Le créateur (ou sa patrouille) devient preneur.

### 4.5 Rapports (`mdt/reports.lua`)

| Action | duty | droit | `data` | Retour |
|---|---|---|---|---|
| `reports` | oui | — | `{ filter = 'all'\|'mine'\|'drafts'\|'archived', type, q, page }` | `{ list = { ReportRow }, more }` |
| `reportGet` | oui | — | `{ id }` | `{ report = Report }` |
| `reportSave` | oui | — (édition d'un autre : `reports.edit_any`) | `ReportInput` | `{ ok = true, id }` |
| `reportArchive` | oui | auteur si brouillon, sinon `reports.archive` | `{ id, reason }` | `{ ok = true }` |
| `agentSearch` | oui | — | `{ q }` | `{ list = { { ref, name, matricule, grade } } }` (10 max) |
| `citizenPick` | oui | — | `{ q }` | `{ list = { { ref, name, dob } } }` (= `search`, 10 max ; sert aux sélecteurs) |

```
ReportRow = { id, title, type, author, factsAt, status ('draft'|'published'), links (nombre), archived }
Report = { id, title, type, body, place, factsAt ('YYYY-MM-DDTHH:MM' pour <input type=datetime-local>), status,
           author, createdAt, updatedAt, callId | nil, editable = bool, archived = bool, archivedReason,
           agents = { { ref, name } }, civilians = { { ref, name } }, suspects = { { ref, name } },
           evidence = { { id, title, status } }, history = { { at, by } } }   -- history visible si reports.edit_any
ReportInput = { id | nil, title, type, factsAt, place, body, publish = bool, callId | nil,
                agents = { ref }, civilians = { ref }, suspects = { ref }, evidence = { id } }
```
- `filter = 'drafts'` : seulement **mes** brouillons ; les brouillons des autres ne sont jamais envoyés (sauf co-agents liés, qui peuvent les lire et les modifier). `archived` : exige `reports.archive`, sinon `pas_droit`.
- `q` (2 à 40 car.) : titre, `R-xxxxx` / nombre, ou nom d'une personne liée (colonne `label` des liens).
- `reportSave` : création si `id` absent. Modification autorisée à l'auteur et aux agents liés tant que : brouillon, ou publié depuis moins de `Config.Mdt.Reports.EditHours` h ; au-delà, `reports.edit_any` requis, sinon `verrouille`. Archivé → `verrouille`. Un publié ne redevient jamais brouillon.
- Chaque modification d'un rapport **publié** pousse l'ancienne version `{ at, by, title, body }` dans `history` (10 max, la plus ancienne sort).
- Tous les liens sont **remplacés** à chaque sauvegarde (en transaction) ; chaque ref est résolue (`Mdt.Id`) et vérifiée : citoyen existe (`Db.CitizenName`), agent existe dans `tab_police_officers`, preuve existe et non archivée, appel existe. Une seule cible invalide → refus total `introuvable`. Max `Config.Mdt.Reports.MaxLinks` liens au total.
- Nouveau lien preuve ↔ rapport → ligne `linked` dans le journal de la preuve.
- `publish = true` : titre et texte obligatoires (`champ_requis`). Brouillon : titre obligatoire seulement.

### 4.6 Preuves (`mdt/evidence.lua`)

| Action | duty | droit | `data` | Retour |
|---|---|---|---|---|
| `evidence` | oui | — | `{ q, page, reportId, ref, archived = bool }` | `{ list = { EvRow }, more }` |
| `evidenceGet` | oui | — | `{ id }` | `{ item = Evidence, log = { LogRow } }` |
| `evidenceCreate` | oui | — | `EvInput` | `{ ok = true, id }` |
| `evidenceLink` | oui | — | `{ id, reportId }` ou `{ id, ref }` | `{ ok = true }` |
| `evidenceTransfer` | oui | gardien actuel, sinon `evidence.manage` | `{ id, agentRef }` | `{ ok = true }` |
| `evidenceStatus` | oui | `evidence.manage` | `{ id, status = 'released'\|'destroyed', reason }` | `{ ok = true }` |
| `evidenceArchive` | oui | `evidence.manage` | `{ id, reason }` | `{ ok = true }` |

```
EvRow = { id, type, title, status ('stored'|'released'|'destroyed'), holder, citizen | nil, date, images (nombre) }
Evidence = { id, type, title, description, images = { url }, place, status, holder, createdBy, date,
             citizen = { ref, name } | nil, reports = { { id, title } }, archived, canManage = bool, isHolder = bool }
LogRow = { action, actor, detail, date }
EvInput = { type ('photo'|'object'|'document'|'other'), title, description, images = { url }, place, reportId | nil, ref | nil }
```
- `type = 'photo'` : au moins 1 image (`champ_requis`). Max `Config.Mdt.Evidence.MaxImages`.
- **URL d'image** (serveur, sinon `image`) : chaîne ≤ 300 car., commence par `https://`, aucun espace ni `"` `'` `<` `>` `\`, hôte (entre `https://` et le premier `/`, `?` ou `#`, sans port ni `@`) égal à un domaine de `Config.Mdt.Evidence.AllowedDomains` ou finissant par `.` + ce domaine.
- `evidenceTransfer` : la cible doit être un agent **en service** (ref d'un agent de `units`) et différente du gardien.
- `evidenceStatus` : motif obligatoire (3 à 200 car.) ; seulement depuis `stored`.
- Chaque écriture ajoute une ligne au journal dans la même transaction. Le journal n'est jamais modifié ni supprimé.

### 4.7 Caméras (`mdt/cameras.lua`)

| Action | duty | droit | `data` | Retour |
|---|---|---|---|---|
| `cameras` | oui | `cameras` | `{}` | `{ list = { { id, label, group, online } } }` (ordre de la config) |
| `cameraOpen` | oui | `cameras` | `{ id }` | `{ ok = true }` / `introuvable` / `{ err = 'serveur' }` si hors ligne |

`cameraOpen` : limite propre 1 / 2 s ; caméra connue et en ligne ; enregistre `viewing[src] = id` ; envoie `pop_police:client:cameraView`. La NUI ne fait rien d'autre : le client ferme la tablette lui-même.

### 4.8 Push vers la page (`pop-app:event`)
Envoyé par `Mdt.Push(name, data)` à chaque agent en service via `exports.pop_tablet:AppEvent(src, 'pop_police_mdt', name, data)` (ignoré si l'appli n'est pas au premier plan, < 1 Ko) :

| `name` | `data` | Réaction NUI |
|---|---|---|
| `calls` | `{ newCalls }` | Met à jour la pastille Dispatch ; si l'onglet Dispatch ou Accueil est affiché, recharge la liste (anti-rebond 500 ms). |
| `units` | `{}` | Recharge la colonne Agents si affichée. |
| `duty` | `{ onDuty }` | Recharge `me` et l'onglet courant. |

### 4.9 Ajouts aux actions existantes
- `home` : ajoute `newCalls` (appels `new`) et `onDuty` (nombre d'agents F10 en service) ; `units` liste désormais les agents **en service** avec `{ ref, name, grade, callsign, status }` (plus d'id serveur envoyé : `callsign` remplace `#id`).
- `citizen` : ajoute `reports = { { id, title, kind ('civilian'|'suspect'), date } }` (5 derniers, non archivés) et `evidence = { { id, title } }` (5 derniers).

---

## 5. Serveur : logique métier

### 5.1 Service, statut, patrouilles
- Source unique du service : `onDuty` du F10. Le MDT ne crée pas sa propre liste.
- Patrouille = patrouille F10 (`onDuty[src].patrol.callsign`). Le MDT ne crée pas d'unités en v2 (création restée au F10).
- Statut = `onDuty[src].situation` (codes 10). Prise d'appel → `10-76` ; clôture du dernier appel pris → `10-8`.

### 5.2 Appels
- Mémoire : `MdtCalls.open[id] = { ... }` pour les appels non clos ; base écrite à la création, la prise, le retrait et la clôture.
- **Démarrage** : tous les appels `new`/`taken` passent `closed`, motif `expired` (le F10 efface aussi ses renforts au démarrage).
- **Expiration** sans boucle : à chaque `calls` et à chaque création, un appel `new` sans preneur plus vieux que `Config.Mdt.Calls.ExpireMinutes` passe `closed` / `expired` et est retiré du F10.
- **Prendre** : si l'agent est en patrouille F10, c'est la patrouille qui prend (`takers` reçoit `{ kind = 'patrol', key = patrolId, label = callsign }`) et chaque membre reçoit le GPS ; sinon l'agent seul (`{ kind = 'agent', key = identifier, label = '#<matricule> <nom>' }`). Déjà preneur → succès sans doublon. Max `Config.Mdt.Calls.MaxTakers`. Statut `taken`. Le F10 est informé par `PopPolice.MarkAccepted`.
- **Se retirer** : enlève l'agent / sa patrouille ; plus personne → `new`, et le délai d'expiration repart de maintenant.
- **Clôturer** : motifs `handled`, `false_alarm`, `no_follow`, `transferred` (le serveur seul pose `expired` et `f10`). Note ≤ 300 car. Retire l'appel du F10 (`PopPolice.RemoveCall`). Notifie les autres preneurs (`mdt_notif_call_closed`).
- **Notification d'un nouvel appel** : chaque agent en service qui porte une tablette reçoit `exports.pop_tablet:Notify(src, { app = 'pop_police_mdt', titleKey = 'mdt_notif_call_title', bodyKey = 'mdt_notif_call_body', args = { num, title, street }, texts = TEXTS })`. Le son et le blip restent ceux du F10 (pas de double alerte).
- **911** : appel `source = '911'`, code `911`, `titleKey = 'mdt_call_911'`, `description` = message, `caller_id` / `caller_name` = joueur. L'appelant reçoit `mdt_911_sent` (ou `mdt_911_nobody` si aucun agent en service ; l'appel est créé quand même), puis `mdt_911_taken` à la première prise.
- **Rue** : 911 → envoyée par l'appelant. Autres appels → `client:streetFor` envoyé au créateur s'il est agent, sinon au premier agent en service ; aucun agent → rue vide, la NUI affiche `mdt_street_unknown`.

### 5.3 Liaison avec le F10 (`server.lua`)
`server.lua` expose une table globale (refactor sans changer le comportement F10) :

```lua
PopPolice = {
  IsOnDuty = function(src) end,            -- bool
  GetDuty = function(src) end,             -- copie { name, grade, matricule, callsign, situation, patrolId, patrolCallsign } ou nil
  DutySources = function() end,            -- { src, ... }
  SetDuty = function(src, state) end,      -- même logique que l'événement pop_police:setDuty (extraite dans une fonction locale)
  SetSituation = function(src, code) end,  -- même logique que pop_police:setSituation
  CreateExternalCall = function(level, label, coords, requesterName, callsign, extra) end, -- extra facultatif, voir ci-dessous
  MarkAccepted = function(f10Id, src, label) end, -- c.accepted[tostring(src)] = label + UPDATE + broadcastCalls
  RemoveCall = function(f10Id) end,        -- calls[id] = nil + DELETE + callRemoved + broadcastCalls
}
```
- Les 3 points de création du F10 (`requestBackup`, `gunshotDetected`, `createExternalCall`) appellent, dans le callback d'insertion, `MdtCalls.FromF10(call, extra)` avec `extra = { source, titleKey, code, description, street, callerId, callerName, creatorSrc }`. Valeurs par défaut : renfort → `source 'backup'`, `code '10-78'`, `titleKey 'mdt_call_backup'`, `creatorSrc = src` ; tir → `'gunshot'`, `'10-71'`, `'mdt_call_gunshot'` ; externe → `'alert'`, `'10-90'`, `title = label`.
- Correspondance des niveaux : identique au F10 (1 faible, 2 modéré, 3 urgent).
- Fermeture côté F10 (`removeCall`, `clearAllCalls`, `autoRemoveCalls`) → `MdtCalls.CloseFromF10(f10Id)` (motif `f10`, auteur = agent F10 ou système).
- Fermeture côté MDT → `PopPolice.RemoveCall(f10Id)`.
- Correctif de sécurité inclus : `pop_police:server:createExternalCall` remplace les coordonnées par celles du ped émetteur si l'écart dépasse 50 m (aujourd'hui elles sont acceptées telles quelles).

### 5.4 Rapports et preuves
Voir §4.5 et §4.6. Noms d'agents affichés = `'#' .. matricule .. ' ' .. nom` si matricule, sinon nom (matricule lu dans `tab_police_officers`).

### 5.5 Caméras
- État en mémoire : `online[id] = true` par défaut. Export serveur `SetCameraOnline(id, bool)` : si `false`, chaque spectateur de `id` reçoit `client:cameraLost`.
- `cameraSwitch(dir)` : caméra suivante/précédente **en ligne** du même `group` (boucle), revérifie service et droit.
- Fin de service (`SetDuty false`, `playerDropped`, changement de job) → `client:cameraLost` si en vue, `viewing[src] = nil`.

---

## 6. Client (`mdt/client.lua`)

- **`/911 <message>`** : `RegisterCommand(Config.Mdt.Emergency.command, ...)`. Message vide → notification `mdt_911_usage`. Calcule la rue à la position du joueur, envoie `pop_police:server:call911`. `TriggerEvent('chat:addSuggestion', '/911', L('mdt_911_help'))` si le chat est présent.
- **Waypoint** : `pop_police:client:waypoint` → `SetNewWaypoint`, `Bridge.Notify(L('mdt_gps_set'))`.
- **Rue** : `pop_police:client:streetFor` → calcul → `pop_police:server:callStreet`.
- **Vue caméra** (`pop_police:client:cameraView`) :
  1. Si pas déjà en vue : `exports.pop_tablet:Close()` (si démarré), `DoScreenFadeOut(200)`, gèle le ped (`FreezeEntityPosition`), `SetFocusPosAndVel(x, y, z, 0, 0, 0)`.
  2. `CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', x, y, z, rot.x, rot.y, rot.z, fov, false, 2)`, `RenderScriptCams(true, false, 0, true, true)`, `SetTimecycleModifier('CAMERA_secuirity')` (nom exact du jeu) + `SetTimecycleModifierStrength(0.6)`, `DoScreenFadeIn(200)`.
  3. Thread actif **seulement pendant la vue** (`Wait(0)`) : `DisableAllControlActions(0)` ; souris (contrôles 1/2) → rotation Z limitée à ± `Config.Mdt.CameraMaxTurn`° et X à ± 20° autour de l'angle d'origine ; molette (14/15 ou 241/242) → FOV entre 20 et `fov` ; flèches gauche/droite (174/175) → `server:cameraSwitch` (anti-répétition 500 ms) ; Échap ou Retour arrière (200, 202, 177) → sortie. Texte natif dessiné en bas à gauche : `label`, `group`, heure du jeu (`GetClockHours`/`GetClockMinutes`), `mdt_cam_rec`, et la ligne d'aide `mdt_cam_help`. Si la caméra est à plus de 400 m du ped : ligne `mdt_cam_range`.
  4. Sortie forcée : ped mort, santé en baisse depuis l'entrée (dégâts), `client:cameraLost` (affiche `mdt_cam_lost` 2 s).
  5. Sortie : `RenderScriptCams(false, false, 0, true, true)`, `DestroyCam`, `ClearFocus()`, `ClearTimecycleModifier()`, dégel, `TriggerServerEvent('pop_police:server:cameraClosed')`, puis `exports.pop_tablet:OpenApp('pop_police_mdt', { open = 'cameras' })` si pop_tablet est démarré (la tablette rouvre sur l'onglet Caméras ; le code de verrouillage reste exigé).
- **Aide au réglage** : si `Config.Debug = true`, commande `/mdtcam` qui imprime dans F8 la ligne de config de la caméra de jeu actuelle (`coords`, `rot`, `fov`). Rien en production.

---

## 7. Schéma SQL (`install/sql.sql` + `CREATE TABLE IF NOT EXISTS` au démarrage dans chaque module)

Tables existantes inchangées : `pop_police_records`, `pop_police_notes`, `pop_police_bulletin`, `pop_police_warrants`, `pop_police_fines`, `pop_police_jail` (et celles du F10 : `tab_police_*`).

```sql
CREATE TABLE IF NOT EXISTS pop_police_calls (
  id INT AUTO_INCREMENT PRIMARY KEY,
  f10_id INT NULL,
  source ENUM('911','gunshot','backup','alert','agent') NOT NULL,
  code VARCHAR(12) NOT NULL,
  title VARCHAR(64) NULL,
  title_key VARCHAR(40) NULL,
  description VARCHAR(300) NULL,
  street VARCHAR(80) NULL,
  x FLOAT NOT NULL, y FLOAT NOT NULL, z FLOAT NOT NULL,
  level TINYINT NOT NULL DEFAULT 2,
  hits INT NOT NULL DEFAULT 1,
  caller_id VARCHAR(64) NULL,
  caller_name VARCHAR(100) NULL,
  status ENUM('new','taken','closed') NOT NULL DEFAULT 'new',
  takers TEXT NULL,                       -- JSON [{kind,key,label}]
  closed_reason ENUM('handled','false_alarm','no_follow','transferred','expired','f10') NULL,
  closed_note VARCHAR(300) NULL,
  closed_by VARCHAR(100) NULL,
  closed_by_id VARCHAR(64) NULL,
  closed_at DATETIME NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (status, closed_at), INDEX (f10_id)
);

CREATE TABLE IF NOT EXISTS pop_police_reports (
  id INT AUTO_INCREMENT PRIMARY KEY,
  type VARCHAR(20) NOT NULL,
  title VARCHAR(80) NOT NULL,
  body TEXT NULL,                         -- 8000 car. max (vérifié serveur)
  place VARCHAR(100) NULL,
  facts_at DATETIME NOT NULL,
  status ENUM('draft','published') NOT NULL DEFAULT 'draft',
  call_id INT NULL,
  author_id VARCHAR(64) NOT NULL,
  author VARCHAR(100) NULL,
  history LONGTEXT NULL,                  -- JSON, 10 versions max
  published_at DATETIME NULL,
  archived TINYINT(1) NOT NULL DEFAULT 0,
  archived_by VARCHAR(100) NULL,
  archived_at DATETIME NULL,
  archived_reason VARCHAR(200) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX (archived, status, facts_at), INDEX (author_id)
);

CREATE TABLE IF NOT EXISTS pop_police_report_links (
  id INT AUTO_INCREMENT PRIMARY KEY,
  report_id INT NOT NULL,
  kind ENUM('agent','civilian','suspect','evidence') NOT NULL,
  target VARCHAR(64) NOT NULL,            -- identifier (agent, civil, suspect) ou id de preuve
  label VARCHAR(100) NULL,                -- nom au moment du lien (recherche, affichage)
  INDEX (report_id), INDEX (kind, target)
);

CREATE TABLE IF NOT EXISTS pop_police_evidence (
  id INT AUTO_INCREMENT PRIMARY KEY,
  type ENUM('photo','object','document','other') NOT NULL,
  title VARCHAR(80) NOT NULL,
  description VARCHAR(1000) NULL,
  images TEXT NULL,                       -- JSON [url], 5 max
  place VARCHAR(100) NULL,
  citizen_id VARCHAR(64) NULL,
  citizen_name VARCHAR(100) NULL,
  status ENUM('stored','released','destroyed') NOT NULL DEFAULT 'stored',
  holder_id VARCHAR(64) NOT NULL,
  holder VARCHAR(100) NULL,
  created_by_id VARCHAR(64) NOT NULL,
  created_by VARCHAR(100) NULL,
  archived TINYINT(1) NOT NULL DEFAULT 0,
  archived_by VARCHAR(100) NULL,
  archived_at DATETIME NULL,
  archived_reason VARCHAR(200) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (archived, created_at), INDEX (citizen_id)
);

CREATE TABLE IF NOT EXISTS pop_police_evidence_log (
  id INT AUTO_INCREMENT PRIMARY KEY,
  evidence_id INT NOT NULL,
  action ENUM('created','linked','transferred','released','destroyed','archived') NOT NULL,
  actor_id VARCHAR(64) NULL,
  actor VARCHAR(100) NULL,
  detail VARCHAR(200) NULL,               -- ex. « R-00012 », « #014 J. Doe → #022 A. Smith », motif
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (evidence_id)
);
```
Toutes les requêtes sont préparées (`?`), jamais de concaténation de valeur joueur. Le seul `format` autorisé est celui d'une clause fixe choisie par le serveur (comme `fines`).

---

## 8. `mdt/config.lua` (contenu complet, valeurs par défaut)

```lua
-- MDT (Police app of POP Tab). Grades are framework grade numbers (ESX job_grades.grade, QBCore/Qbox grade.level).
Config.Mdt = {}

-- Minimum grade per right. A number applies to every job of Config.LawJobs; a table sets it per job: { police = 2, sheriff = 1 }.
-- Rights not listed here are open to every officer on duty. Server admins (ACE pop.admin or admin group) have every right.
Config.Mdt.Rights = {
    ['calls.close_any']  = 2, -- close a call you did not take (clôturer l'appel d'un autre)
    ['reports.edit_any'] = 2, -- edit any report, also after the edit window
    ['reports.archive']  = 4, -- archive a published report, see archived reports
    ['evidence.manage']  = 2, -- transfer any evidence, release, destroy, archive
    ['cameras']          = 2, -- city cameras
    ['records.archive']  = 4, -- existing: archive a criminal record line (was grade "boss")
    ['bulletin.manage']  = 4, -- existing: remove someone else's announcement (was grade "boss")
}

-- Radio status buttons (code shown as is, label from locales).
Config.Mdt.Status = {
    { code = '10-8',  key = 'mdt_status_available' },
    { code = '10-76', key = 'mdt_status_enroute' },
    { code = '10-23', key = 'mdt_status_onscene' },
    { code = '10-6',  key = 'mdt_status_busy' },
    { code = '10-7',  key = 'mdt_status_break' },
}

Config.Mdt.Calls = {
    ExpireMinutes = 30, -- unanswered call closes itself
    HistoryDays = 30,
    MaxTakers = 4,
    -- Calls an officer can create from the tablet (label: locale mdt_calltype_<id>). level: 1 low, 2 normal, 3 urgent.
    Types = {
        { id = 'traffic',  code = '10-38', level = 1 },
        { id = 'suspect',  code = '10-37', level = 2 },
        { id = 'accident', code = '10-50', level = 2 },
        { id = 'pursuit',  code = '10-80', level = 3 },
        { id = 'backup',   code = '10-78', level = 3 },
    },
}

Config.Mdt.Emergency = { command = '911', cooldown = 60, level = 2 }

Config.Mdt.Reports = {
    Types = { 'arrest', 'incident', 'accident', 'investigation', 'seizure', 'complaint', 'other' }, -- label: mdt_rtype_<type>
    EditHours = 24,
    MaxLinks = 30,
}

Config.Mdt.Evidence = {
    AllowedDomains = { 'r2.fivemanage.com', 'i.imgur.com' }, -- photo links accepted (subdomains included)
    MaxImages = 5,
}

-- City cameras. label/group are place names (kept here so servers can rename them). Adjust with /mdtcam (Config.Debug).
Config.Mdt.CameraMaxTurn = 45
Config.Mdt.Cameras = {
    { id = 'fleeca_legion', group = 'Banques',  label = 'Fleeca Legion',      coords = vec3(150.6, -1038.6, 31.4),  rot = vec3(-25.0, 0.0, 135.0), fov = 60.0 },
    { id = 'fleeca_r68',    group = 'Banques',  label = 'Fleeca Route 68',    coords = vec3(1178.9, 2705.0, 40.1),  rot = vec3(-25.0, 0.0, 320.0), fov = 60.0 },
    { id = 'pacific',       group = 'Banques',  label = 'Pacific Standard',   coords = vec3(239.0, 216.0, 109.5),   rot = vec3(-20.0, 0.0, 60.0),  fov = 70.0 },
    { id = 'vangelico',     group = 'Commerces', label = 'Vangelico',         coords = vec3(-627.0, -239.5, 40.4),  rot = vec3(-25.0, 0.0, 300.0), fov = 70.0 },
    { id = 'ltd_strawberry', group = 'Commerces', label = '24/7 Strawberry',  coords = vec3(29.5, -1340.5, 31.4),   rot = vec3(-25.0, 0.0, 135.0), fov = 70.0 },
    { id = 'mrpd_front',    group = 'Ville',    label = 'Mission Row PD',     coords = vec3(412.0, -995.0, 35.0),   rot = vec3(-15.0, 0.0, 300.0), fov = 60.0 },
    { id = 'legion_square', group = 'Ville',    label = 'Legion Square',      coords = vec3(220.0, -900.0, 45.0),   rot = vec3(-20.0, 0.0, 150.0), fov = 60.0 },
}
```

Ajouts à `config.lua` (en tête) : `Config.Locale = 'fr'`, `Config.Debug = false`, `Config.Framework = 'auto'`, `Config.Inventory = 'auto'`, `Config.Notify = 'auto'`, `Config.Target = 'auto'` (lus par le bridge).

---

## 9. Locales

### 9.1 Règles
- Fichiers `locales/{fr,en,es,de,ar}.lua` : `Locales['fr'] = { ... }`, **mêmes clés partout**, `en` complet (secours), `Locales.ar._rtl = true`.
- Lua : `L('cle', ...)` (format `%s`/`%d`). NUI : `t('cle', a, b)` remplace les `%s`/`%d` dans l'ordre ; clé absente → la clé brute. Attributs HTML : `data-i18n="cle"` (texte), `data-i18n-ph="cle"` (placeholder), `data-i18n-aria="cle"`.
- La NUI charge ses textes au démarrage : `i18n { lang = init.locale, part = 1 }` puis les parts suivantes ; elle n'affiche rien avant (écran vide 1 frame). `rtl` → `dir="rtl"`.
- Ton : vouvoiement, phrases courtes, style Apple (comme `mdt.js` actuel et 03-police). **Aucun tiret long** dans les textes. Valeur vide affichée : `mdt_none`.
- Libellés d'infractions (`Config.Fines`), noms de caméras et de groupes, nom du service (`Config.DeptNames`) restent dans la config.
- L'appli et ses notifications passent `texts` à `RegisterApp` / `Notify` : `{ fr = {...}, en = {...}, es = {...}, de = {...}, ar = {...} }` construits depuis `Locales` pour les clés `mdt_app_name`, `mdt_notif_*`.

### 9.2 Clés existantes à créer (migration de `mdt.js` / `index.html`) : texte fr

| Clé | fr |
|---|---|
| `mdt_app_name` | Police |
| `mdt_subtitle` | Terminal mobile |
| `mdt_agent` | Agent |
| `mdt_loading` | Chargement… |
| `mdt_none` | Non renseigné |
| `mdt_nav_home` / `_citizens` / `_vehicles` / `_warrants` / `_fines` / `_penal` / `_units` | Accueil / Citoyens / Véhicules / Mandats / Amendes / Code pénal / Agents |
| `mdt_tile_agents` / `_warrants` / `_unpaid` / `_jailed` / `_calls` | Agents en service / Mandats actifs / Amendes impayées / Personnes en prison / Appels en attente |
| `mdt_home_recent` / `mdt_home_recent_empty` | Derniers dossiers / Aucun dossier pour le moment. |
| `mdt_bulletin` / `_new` / `_title_ph` / `_body_ph` / `_publish` / `_need_title` / `_posted` / `_remove` / `_empty` | Annonces / Nouvelle / Titre / Message (facultatif) / Publier / Donnez un titre à l'annonce. / Annonce publiée. / Retirer / Aucune annonce. |
| `mdt_units_empty` | Personne en service. |
| `mdt_warrants_title` / `_wanted` / `_empty` / `_hint` / `_by` | Mandats actifs / Recherché / Aucun mandat actif. / Un mandat s'émet depuis la fiche d'un citoyen. / agent %s |
| `mdt_cit_title` / `_ph` / `_short` / `_born` / `_none` / `_search` / `_back` | Citoyens / Nom ou prénom / Tapez au moins 2 caractères. / Né(e) le %s / Aucun résultat pour « %s ». / Rechercher / Citoyens |
| `mdt_cit_identity` / `_dob` / `_sex` / `_female` / `_male` / `_height` / `_cm` / `_vehicles` | Identité / Naissance / Sexe / Femme / Homme / Taille / %s cm / Véhicules |
| `mdt_cit_jail` / `_warrant` / `_warrant_close` / `_warrant_closed` | En prison : %s min restantes. %s / Mandat actif : %s. %s / Clore (arrêté) / Mandat clos. |
| `mdt_rec_title` / `_nosentence` / `_empty` / `_min` / `_sentence_aria` / `_note_ph` / `_add` / `_pick` / `_added` / `_sentence` / `_max` | Casier judiciaire / Sans peine / Casier vierge. / %s min / Peine en minutes / Note (facultatif) / Ajouter au casier / Choisissez au moins une infraction. / Ajouté au casier. / Peine (min) / Peine maximale : %s minutes. L'ajout est signé à votre nom. |
| `mdt_fines_title` / `_paid` / `_unpaid` / `_empty` / `_all` / `_only_unpaid` | Amendes / Payée / Impayée / Aucune amende. / Toutes / Impayées |
| `mdt_war_add` / `_reason_ph` / `_issue` / `_need_reason` / `_issued` | Émettre un mandat / Motif du mandat / Émettre / Indiquez le motif. / Mandat émis. |
| `mdt_notes_title` / `_empty` / `_ph` / `_add` / `_added` | Notes / Aucune note. / Ajouter une note au dossier / Ajouter / Note ajoutée. |
| `mdt_veh_title` / `_ph` / `_owner` / `_owner_unknown` / `_empty` | Véhicules / Plaque / Propriétaire : %s / Propriétaire inconnu / Aucune plaque trouvée. |
| `mdt_penal_title` / `_sev1` / `_sev2` / `_sev3` / `_empty` / `_max` | Code pénal / Contravention / Délit / Crime / Aucune infraction. / Peine de prison maximale : %s minutes. |

### 9.3 Clés v2 : texte fr

| Clé | fr |
|---|---|
| **Erreurs** | |
| `mdt_err_pas_droit` | Vous n'avez pas les droits nécessaires. |
| `mdt_err_hors_service` | Vous n'êtes pas en service. |
| `mdt_err_introuvable` | Introuvable. |
| `mdt_err_champ_requis` | Champ requis. |
| `mdt_err_trop_long` | Texte trop long. |
| `mdt_err_trop_vite` | Patientez un instant. |
| `mdt_err_image` | Lien d'image refusé. Utilisez un hébergeur autorisé. |
| `mdt_err_deja_clos` | Cet appel a été clôturé. |
| `mdt_err_complet` | Assez d'unités sont déjà sur cet appel. |
| `mdt_err_verrouille` | Ce rapport est verrouillé. |
| `mdt_err_serveur` | Erreur du serveur. Réessayez. |
| **Service et statut** | |
| `mdt_duty_off_title` / `mdt_duty_on_btn` / `mdt_duty_off_btn` | Vous n'êtes pas en service. / Prendre mon service / Fin de service |
| `mdt_duty_started` / `mdt_duty_ended` | Vous êtes en service. / Service terminé. |
| `mdt_status_available` / `_enroute` / `_onscene` / `_busy` / `_break` | Disponible / En route / Sur place / Occupé / Pause |
| **Dispatch** | |
| `mdt_nav_dispatch` / `mdt_dispatch_open` / `mdt_dispatch_history` | Dispatch / En cours / Historique |
| `mdt_dispatch_empty` / `mdt_dispatch_history_empty` | Aucun appel en cours. / Aucun appel clôturé sur cette période. |
| `mdt_dispatch_search_ph` | Numéro, titre ou rue |
| `mdt_level_1` / `_2` / `_3` | Faible / Normal / Urgent |
| `mdt_callstatus_new` / `_taken` / `_closed` | Nouveau / Pris / Clos |
| `mdt_src_911` / `_gunshot` / `_backup` / `_alert` / `_agent` | Appel 911 / Détection de tirs / Demande de renfort / Alerte automatique / Créé par un agent |
| `mdt_call_911` / `mdt_call_gunshot` / `mdt_call_backup` | Appel d'urgence / Coups de feu signalés / Demande de renfort |
| `mdt_calltype_traffic` / `_suspect` / `_accident` / `_pursuit` / `_backup` | Contrôle routier / Individu suspect / Accident de la route / Poursuite en cours / Demande de renfort |
| `mdt_ago_now` / `mdt_ago_min` / `mdt_ago_h` | À l'instant / Il y a %s min / Il y a %s h |
| `mdt_dist_m` / `mdt_dist_km` | %s m / %s km |
| `mdt_street_unknown` | Lieu inconnu |
| `mdt_hits` | %s signalements |
| `mdt_call_caller` / `_description` / `_takers` / `_nobody` / `_source` / `_code` / `_level` / `_street` / `_dist` | Appelant / Message / Sur l'appel / Personne / Origine / Code / Priorité / Lieu / Distance |
| `mdt_call_take` / `_leave` / `_gps` / `_close` / `_report` / `_open_file` | Prendre l'appel / Me retirer / Itinéraire GPS / Clôturer / Rédiger un rapport / Ouvrir le dossier |
| `mdt_call_taken` / `_left` / `_closed_ok` / `_created` | Appel %s pris. GPS activé. / Vous vous êtes retiré de l'appel %s. / Appel %s clôturé. / Appel %s créé. |
| `mdt_close_title` / `_reason` / `_note_ph` / `_confirm` | Clôturer l'appel %s / Motif / Note (facultatif) / Clôturer |
| `mdt_reason_handled` / `_false_alarm` / `_no_follow` / `_transferred` / `_expired` / `_f10` | Traité / Fausse alerte / Sans suite / Transféré / Expiré / Clos depuis le dispatch |
| `mdt_create_title` / `_type` / `_level` / `_text_ph` / `_btn` / `_hint` | Nouvel appel / Type / Priorité / Description (facultatif) / Créer l'appel / L'appel est placé à votre position. |
| `mdt_units_title` / `mdt_units_patrol` / `mdt_units_solo` | Agents en service / Patrouille %s / Seul |
| `mdt_gps_set` | Itinéraire posé sur votre GPS. |
| **911 (joueur)** | |
| `mdt_911_usage` / `mdt_911_help` | Utilisation : /911 votre message / Appeler la police |
| `mdt_911_sent` / `mdt_911_nobody` / `mdt_911_taken` / `mdt_911_wait` | Appel transmis à la police. / Aucun agent disponible. Votre appel est enregistré. / Une unité a pris votre appel. / Patientez avant de rappeler. |
| **Notifications agents** | |
| `mdt_notif_call_title` / `mdt_notif_call_body` | Appel %s / %s. %s |
| `mdt_notif_call_closed` | Appel %s clôturé par %s. |
| `mdt_notif_patrol_took` | Votre patrouille a pris l'appel %s. |
| `mdt_notif_evidence_holder` | Vous êtes gardien de la preuve %s. |
| **Rapports** | |
| `mdt_nav_reports` / `mdt_reports_new` / `mdt_reports_empty` / `mdt_reports_nomatch` | Rapports / Nouveau rapport / Aucun rapport. Rédigez le premier. / Aucun rapport ne correspond. |
| `mdt_reports_filter_all` / `_mine` / `_drafts` / `_archived` | Tous / Mes rapports / Brouillons / Archivés |
| `mdt_reports_search_ph` | Numéro, titre ou nom |
| `mdt_rtype_arrest` / `_incident` / `_accident` / `_investigation` / `_seizure` / `_complaint` / `_other` | Arrestation / Incident / Accident / Enquête / Saisie / Plainte / Autre |
| `mdt_rstatus_draft` / `mdt_rstatus_published` / `mdt_rstatus_archived` | Brouillon / Publié / Archivé |
| `mdt_report_title` / `_type` / `_facts_at` / `_place` / `_body` / `_body_ph` | Titre / Type / Date des faits / Lieu / Rapport / Décrivez les faits, dans l'ordre. |
| `mdt_report_agents` / `_civilians` / `_suspects` / `_evidence` / `_call` | Agents / Civils / Suspects / Preuves / Appel d'origine |
| `mdt_report_add_agent` / `_add_civilian` / `_add_suspect` / `_add_evidence` / `_remove_link` | Ajouter un agent / Ajouter un civil / Ajouter un suspect / Lier une preuve / Retirer |
| `mdt_report_save_draft` / `_publish` / `_edit` / `_archive` | Enregistrer le brouillon / Publier / Modifier / Archiver |
| `mdt_report_saved` / `_published` / `_archived_ok` | Brouillon enregistré. / Rapport %s publié. / Rapport archivé. |
| `mdt_report_by` / `_locked_hint` / `_archived_by` / `_history` / `_history_row` | Rédigé par %s le %s / Modifiable jusqu'à %s. / Archivé par %s. Motif : %s / Versions précédentes / %s, par %s |
| `mdt_report_max_links` | %s éléments liés maximum. |
| `mdt_archive_title` / `_reason_ph` / `_confirm` | Archiver %s ? / Motif (obligatoire) / Archiver |
| `mdt_pick_search_ph` / `mdt_pick_empty` | Rechercher / Aucun résultat. |
| **Preuves** | |
| `mdt_nav_evidence` / `mdt_ev_new` / `mdt_ev_empty` / `mdt_ev_search_ph` | Preuves / Nouvelle preuve / Aucune preuve enregistrée. / Numéro, titre ou nom |
| `mdt_ev_type_photo` / `_object` / `_document` / `_other` | Photo / Objet / Document / Autre |
| `mdt_ev_status_stored` / `_released` / `_destroyed` | Au casier / Restituée / Détruite |
| `mdt_ev_title` / `_description` / `_images` / `_image_ph` / `_image_add` / `_image_hint` / `_place` / `_citizen` / `_report` | Titre / Description / Photos / Lien https de l'image / Ajouter / Hébergeurs acceptés : %s / Lieu / Dossier lié / Rapport lié |
| `mdt_ev_holder` / `_created_by` / `_reports` / `_chain` | Gardien / Enregistrée par / Rapports liés / Chaîne de garde |
| `mdt_ev_link_report` / `_link_citizen` / `_transfer` / `_release` / `_destroy` / `_archive` | Lier à un rapport / Lier à un dossier / Transférer la garde / Restituer / Détruire / Archiver |
| `mdt_ev_created` / `_linked` / `_transferred` / `_released` / `_destroyed` / `_archived` | Preuve %s enregistrée. / Lien ajouté. / Garde transférée à %s. / Preuve restituée. / Preuve détruite. / Preuve archivée. |
| `mdt_ev_need_image` / `mdt_ev_max_images` | Ajoutez au moins une photo. / %s photos maximum. |
| `mdt_evlog_created` / `_linked` / `_transferred` / `_released` / `_destroyed` / `_archived` | Création / Lien / Transfert de garde / Restitution / Destruction / Archivage |
| `mdt_status_reason_ph` | Motif (obligatoire) |
| **Caméras** | |
| `mdt_nav_cameras` / `mdt_cam_empty` / `mdt_cam_view` | Caméras / Aucune caméra configurée. / Voir |
| `mdt_cam_online` / `mdt_cam_offline` | En ligne / Hors ligne |
| `mdt_cam_rec` / `mdt_cam_lost` / `mdt_cam_range` | REC / Signal perdu / Personnes éloignées possiblement invisibles. |
| `mdt_cam_help` | Souris : tourner. Molette : zoom. Flèches : caméra suivante. Échap : quitter. |
| **Commun** | |
| `mdt_cancel` / `mdt_back` / `mdt_more` / `mdt_retry` / `mdt_slow` / `mdt_need_grade` | Annuler / Retour / Afficher plus / Réessayer / Le chargement prend plus de temps que prévu. / Grade insuffisant. |

Les clés groupées `a` / `_b` / `_c` se lisent `a`, `a_b`… sauf mention (ex. `mdt_status_enroute`). Une clé = une ligne dans chaque fichier de langue.

---

## 10. NUI (`html/mdt/`)

### 10.1 Démarrage
1. `pop-app:init` → thème (`dark`, `accent`), puis `i18n` (toutes les parts), applique `dir`, remplit `data-i18n*`.
2. `me` → en-tête (nom, grade, `cs` = indicatif de patrouille ou `#matricule`), segmenté de statut, droits, pastille Dispatch.
3. Ouvre `init.data.open` s'il vaut un onglet connu (`cameras` après une vue caméra), sinon `home`.
4. Tous les textes venus du serveur passent par `textContent` (fonction `el()` actuelle). Jamais d'`innerHTML` avec des données.

### 10.2 Navigation (barre latérale, style actuel)
Groupes, dans l'ordre :
1. Accueil
2. **Dispatch** (icône `#ff9f0a`, pastille rouge du nombre `newCalls` à droite), Citoyens, Véhicules
3. **Rapports** (`#5856d6`), **Preuves** (`#a2845e`), Mandats, Amendes, Code pénal
4. **Caméras** (`#636366`, caché si `rights.cameras` faux), Agents

En-tête (`.top .who`) : à gauche du nom, un segmenté compact `.seg.status` des 5 statuts (code en gras + libellé en petit) quand l'agent est en service ; sinon un bouton pilule `mdt_duty_on_btn`. Menu du nom : bouton `mdt_duty_off_btn` (confirmation).

Hors service : les onglets Dispatch, Rapports, Preuves, Caméras affichent une carte centrée `mdt_duty_off_title` + bouton `mdt_duty_on_btn`. Les autres onglets restent comme aujourd'hui.

### 10.3 Dispatch
- `h2` + segmenté `En cours | Historique`.
- **En cours** : grille 2 colonnes (`2fr 1fr`). Gauche : liste `.list` ; chaque ligne : pastille de niveau (`.pill.lv3` rouge « Urgent », `.lv2` orange, `.lv1` gris), `A-00012 · 10-71 Coups de feu signalés` en gras, dessous `rue · 420 m · Il y a 3 min · Pris par ADAM-12` ; à droite `.pill` du statut ; ×N si `hits > 1`. Bouton pilule « Nouvel appel » au-dessus. Droite : carte « Agents en service » (une ligne par agent : `.cs` indicatif, nom, `.pill` statut).
- **Détail** (bouton retour `‹ Dispatch`) : titre en grand, `.kv` (Code, Priorité, Origine, Lieu, Distance, Sur l'appel, Appelant avec lien « Ouvrir le dossier » si `caller.ref`), bloc Message, puis boutons pilules : `Prendre l'appel` (ou `Me retirer` si `mine`), `Itinéraire GPS` (ghost), `Clôturer` (ghost rouge, grisé si `canClose` faux). Après clôture, bouton `Rédiger un rapport` (ouvre l'éditeur avec titre, lieu = rue, `callId`).
- **Clôture** : feuille `.sheet` (titre `mdt_close_title`), segmenté de 4 motifs, champ note, boutons Annuler / Clôturer.
- **Nouvel appel** : feuille : liste `select` du type, segmenté priorité, champ description, aide `mdt_create_hint`.
- **Historique** : champ de recherche + liste paginée (bouton `mdt_more`), ligne : numéro, titre, rue, motif, date, clos par.

### 10.4 Rapports
- Liste : segmenté `Tous | Mes rapports | Brouillons | Archivés` (Archivés caché sans `reports.archive`), `select` de type, recherche, liste (`R-00012 · titre`, dessous `type · auteur · date des faits`, à droite `.pill` statut). Bouton pilule « Nouveau rapport ».
- **Éditeur** (groupes façon Réglages, chaque groupe = `h3` + carte) : « Rapport » (Titre, Type `select`, Date des faits `datetime-local`, Lieu), « Texte » (`textarea` 12 lignes, compteur `n / 8000`), puis 4 groupes de liens (Agents, Civils, Suspects, Preuves) : une ligne par élément avec `Retirer`, dernière ligne bleue « Ajouter… » qui ouvre la feuille de sélection (recherche `agentSearch` / `citizenPick` / `evidence`). Groupe « Appel d'origine » en lecture si `callId`. Barre du bas collante : `Enregistrer le brouillon` (ghost) et `Publier`. Un rapport publié n'a plus que `Enregistrer`.
- **Lecture** : en-tête (numéro, titre, `.pill` statut, `mdt_report_by`), `.kv` (type, date, lieu, appel), texte (paragraphes, `white-space: pre-wrap`), listes liées cliquables (citoyen → dossier, preuve → fiche, appel → détail), boutons `Modifier` (si `editable`) et `Archiver` (si droit), versions précédentes (repliées).
- Fiche citoyen existante : nouvelle section « Rapports » (5 derniers) + bouton « Nouveau rapport » (pré-remplit le citoyen comme suspect).

### 10.5 Preuves
- Liste : recherche + filtre implicite (depuis un rapport ou un dossier) + bouton « Nouvelle preuve ». Ligne : vignette 44×44 de la 1re image (sinon icône du type), `P-00007 · titre`, dessous `type · gardien · date`, `.pill` statut.
- **Création** (feuille) : segmenté type, Titre, Description (`textarea`), Photos (champ URL + `Ajouter`, vignettes avec ×, aide `mdt_ev_image_hint` avec la liste des domaines reçue dans `me`… voir §10.7), Lieu, Rapport lié (sélecteur), Dossier lié (sélecteur).
- **Fiche** : galerie (clic = agrandi plein cadre, Échap ferme), `.kv` (type, statut, gardien, enregistrée par, lieu, dossier lié), rapports liés, boutons selon droits (`Lier à un rapport`, `Transférer la garde`, `Restituer`, `Détruire`, `Archiver`), puis section « Chaîne de garde » : liste chronologique inversée (`date · action · agent · détail`).
- Images : `<img referrerpolicy="no-referrer" loading="lazy">`, `src` défini par propriété (jamais par HTML concaténé), image cassée → icône du type.

### 10.6 Caméras
Liste groupée par `group` (`h3` = nom du groupe), ligne : nom, `.pill.ok` En ligne / `.pill` Hors ligne, bouton `Voir` (grisé hors ligne). Clic → `cameraOpen` ; rien d'autre côté NUI (la tablette se ferme).

### 10.7 Données passées par `me`
`me` renvoie aussi `statusList = Config.Mdt.Status` (codes + clés), `callTypes` (ids), `reportTypes`, `imageDomains = Config.Mdt.Evidence.AllowedDomains`, `maxImages`, `maxLinks`. La NUI ne lit aucune autre config.

### 10.8 CSS (`mdt.css`)
Le CSS actuel de `index.html` est déplacé tel quel dans `mdt.css` (mêmes variables `--acc`, `--card`, `--line`…). Ajouts, dans le même style (Inter / system-ui, rayons 12 px, pilules, séparateurs 1 px inset) :
- `textarea`, `select`, `input[type=datetime-local]` : mêmes règles que `input[type=text]` (fond `--field`, rayon 10 px), `textarea` rayon 12 px, `resize: vertical`.
- `.sheet` : fenêtre modale centrée, 560 px max, fond `--card`, rayon 14 px, ombre douce, voile `rgba(0,0,0,.35)` ; Échap = Annuler.
- `.pill.lv1/.lv2/.lv3` : gris / `#ff9f0a` / `--bad`.
- `.navcount` : pastille rouge ronde dans la barre latérale.
- `.thumb` : 44×44, rayon 8 px, `object-fit: cover`.
- `.bar` : barre d'actions collante en bas de l'éditeur.
- `.seg.status button` : 2 lignes (code 13 px gras, libellé 11 px).
- RTL : utiliser `inset-inline-*`, `margin-inline-*`, `text-align: start/end` (comme l'existant), jamais `left/right` en dur.

---

## 11. Multi-framework : le bridge

### 11.1 Mise en place
- Copier `templates/pop_base/bridge/server.lua`, `bridge/client.lua` et `shared/locale.lua` sans les modifier dans pop_police.
- Ajouter **dans le gabarit** (puis recopier) `Bridge.OnJobChange(cb)` serveur, `cb(src, job)` au format commun : ESX `esx:setJob` (playerId, job), QBCore / Qbox `QBCore:Server:OnJobUpdate` (src, job). Le job passé au rappel est relu par `Bridge.GetJob(src)`.

### 11.2 Remplacements dans le code existant
| Avant (ESX) | Après |
|---|---|
| `exports['es_extended']:getSharedObject()` | supprimé |
| `ESX.GetPlayerFromId(src)` + `x.job.name` / `x.job.grade_label` | `Bridge.GetJob(src).name` / `.gradeLabel` |
| `x.identifier` | `Bridge.GetIdentifier(src)` |
| `x.get('firstName') .. x.get('lastName')`, `x.getName()` | `Bridge.GetName(src)` |
| `x.getGroup() == 'admin'` | `Bridge.IsAdmin(src)` |
| `ESX.GetExtendedPlayers()` / `ESX.GetPlayers()` | `Bridge.GetPlayers()` |
| `x.getAccount('bank').money`, `x.removeAccountMoney('bank', n)` | `Bridge.GetMoney(src, 'bank')`, `Bridge.RemoveMoney(src, 'bank', n, reason)` |
| `esx_addonaccount` (compte société) | `Bridge.AddSocietyMoney(job, n)` ajouté dans `bridge/db.lua` (voir 11.3) |
| `esx:playerLoaded` (serveur, reprise de prison) | `Bridge.OnPlayerLoaded(function(src) ... end)` |
| `esx:setJob` (serveur) | `Bridge.OnJobChange` |
| client `ESX.GetPlayerData()`, `esx:setJob`, `esx:playerLoaded` | `Bridge.GetJob()`, `Bridge.OnJobUpdate`, `Bridge.OnPlayerLoaded` |
| `@es_extended/imports.lua` (manifest) | retiré |
| SQL sur `users`, `owned_vehicles` | fonctions `Db.*` (11.3) |
| `grade_name == 'boss'` | `Mdt.Can(src, '<droit>')` |

Le F10 (`server.lua`, `client.lua`) suit les mêmes remplacements. Au passage, ses résultats de recherche citoyen ne renvoient plus `identifier` à sa NUI (aujourd'hui affiché en clair dans `script.js`), ni `myProfile.identifier`.

### 11.3 `bridge/db.lua` (serveur, seul fichier qui connaît les tables des frameworks)
| Fonction | Retour | ESX | QBCore / Qbox |
|---|---|---|---|
| `Db.SearchCitizens(q, limit)` | `{ { id, name, dob } }` | `users` : `CONCAT(firstname,' ',lastname) LIKE ?` | `players` : `CONCAT(JSON_UNQUOTE(JSON_EXTRACT(charinfo,'$.firstname')),' ',JSON_UNQUOTE(JSON_EXTRACT(charinfo,'$.lastname'))) LIKE ?`, id = `citizenid` |
| `Db.GetCitizen(id)` | `{ name, dob, sex ('m'\|'f'\|nil), height (nil si absent), job }` | `firstname, lastname, dateofbirth, sex, height, job` | `charinfo` (`birthdate`, `gender` 0 → `m`, 1 → `f`), `job` JSON → `label` ; taille absente |
| `Db.CitizenName(id)` | `string` ou nil | idem | idem |
| `Db.VehiclesOf(id, limit)` | `{ plate }` | `owned_vehicles.owner` | `player_vehicles.citizenid` |
| `Db.SearchPlates(q, limit)` | `{ { plate, ownerId, ownerName } }` | `owned_vehicles` ⟕ `users` | `player_vehicles` ⟕ `players` |
| `Db.AddSocietyMoney(job, amount)` | bool | `esx_addonaccount` (`society_<job>`) | QBCore : `qb-banking` `AddMoney(job, n)` si démarré, sinon `qb-management` `AddMoney(job, n)` ; Qbox : `Renewed-Banking` `addAccountMoney(job, n)` si démarré ; sinon `false` |

Requêtes préparées, `LIMIT` fixé par le serveur, `%` `_` `\` échappés. Standalone : toutes ces fonctions renvoient vide / nil et l'appli n'est pas enregistrée (pas de métier).

---

## 12. Écarts assumés avec 03-police.md

1. **Tables** préfixées `pop_police_` (cohérent avec l'existant) au lieu de `pop_tablet_police_`, colonnes en anglais ; numéros `A-/R-/P-` calculés depuis l'id (pas de colonne `numero`).
2. **Service, unités, statuts** : ceux du F10 (pas de `PoliceEnService` ni d'unités MDT, pas de création d'unité dans la tablette en v2). 5 statuts radio uniques (agent = patrouille) au lieu de 3 personnels + 5 d'unité.
3. **Niveaux** d'appel = échelle du F10 (3 = urgent), pas 1 = urgent.
4. **Pas de mini-carte** dans le détail d'appel : distance + GPS (pas d'accès client depuis l'iframe).
5. **Droits** par grade minimum dans la config (7 clés), pas de réglage case par case dans ENT-GES (n'existe pas dans la base actuelle).
6. **Anti double clic** : limite d'écriture actuelle (1 / 1,5 s) + bouton grisé, pas d'`actionId`.
7. **Rapports** : texte libre unique, sans modèles ni sections (MET-POL-21 reporté), sans véhicules liés ni photos, sans transmission à la justice. Agents liés = co-rédacteurs.
8. **Preuves** : photo par URL (pas de Galerie), sans objet retiré de l'inventaire, sans cadre d'obtention ni recevabilité, sans empreintes, sans casier physique. Journal sans « consultation ».
9. **Caméras** : liste fixe dans la config (pas de placement par l'admin, pas de table), pas de vision de nuit, pas de caméra piéton, pas de journal des vues en base.
10. **Détresse, avis de recherche, recherche rapide Ctrl+K** : hors v2.

---

## 13. Règles de sécurité (à vérifier côté serveur)

1. Chaque `onCall` : job dans `Config.LawJobs` (POP vérifie aussi `jobs`, on revérifie), puis service F10, puis droit, puis limite. Aucune confiance dans `me.rights` côté NUI.
2. Aucun identifier, id serveur ou coordonnée d'appel envoyé à la NUI. Refs opaques par session, résolues côté serveur ; ref inconnue → `introuvable`.
3. Toute position utilisée vient de `GetEntityCoords(GetPlayerPed(src))` (911, création d'appel, distance). La rue envoyée par un client est nettoyée (80 car.) et n'est acceptée que du joueur sollicité, une fois.
4. Textes : nettoyage (`Mdt.Clean` : caractères de contrôle retirés, `<` `>` remplacés, espaces de bord) puis longueur max vérifiée : au-delà **refus `trop_long`** pour les nouveaux champs (titre 80, texte 8000, description 1000, note 300, motif 200, message 911 200). Valeurs d'énumération (type, motif, statut, niveau, code) comparées à des listes fermées.
5. Requêtes SQL préparées ; `LIKE` échappé ; pagination bornée (20) ; `page` entier ≥ 1 et ≤ 50.
6. URLs d'images : contrôle strict du §4.6, refus `image` sinon ; affichées sans `innerHTML`, `referrerpolicy="no-referrer"`.
7. Rapports : brouillons d'autrui jamais renvoyés ; modification limitée (auteur / agents liés / `reports.edit_any`) ; verrouillage après `EditHours` ; aucun `DELETE` : archivage seulement (`archived`, par, date, motif). Liens tous vérifiés, refus total si un seul est invalide.
8. Preuves : aucun `UPDATE` ni `DELETE` sur `pop_police_evidence_log` ; transfert seulement vers un agent en service ; restitution / destruction / archivage seulement avec `evidence.manage` et motif.
9. Appels : clôture par un preneur ou `calls.close_any` ; motifs `expired` et `f10` réservés au serveur ; 911 : cooldown par joueur, longueur 3 à 200 ; création par agent : 1 / 30 s ; `server:createExternalCall` (F10) recalé sur la position serveur au-delà de 50 m.
10. Caméras : droit `cameras` + service vérifiés à l'ouverture et à chaque changement ; caméra hors ligne refusée ; fin de service = coupure.
11. Aucun `DELETE` sur les tables police v2. La suppression des annonces (`deleteBulletin`, existant) reste telle quelle.
12. `pcall` autour de chaque action ; aucune erreur Lua ne remonte à la NUI (code `serveur`).

---

## 14. Répartition et ordre de travail

- **Serveur** : `bridge/db.lua`, `mdt/core.lua`, `calls.lua`, `reports.lua`, `evidence.lua`, `cameras.lua`, routeur `actions/tablet.lua`, refactor `server.lua` (table `PopPolice`, relais `MdtCalls`), passage au Bridge de `server.lua` et `actions/server.lua`, `install/sql.sql`, locales (fr complet + en, es, de, ar).
- **Client** : `mdt/client.lua`, passage au Bridge de `client.lua` et `actions/client.lua`, manifest.
- **NUI** : `mdt.css`, `index.html`, `mdt.js` (i18n, onglets v2, migration des textes existants).
- Vérifications avant push : `luacheck`, `luac5.4 -p` sur chaque `.lua`, `node --check html/mdt/mdt.js`, `lua5.4 tools/check-locales.lua "resources/[pop]/pop_police"`.
