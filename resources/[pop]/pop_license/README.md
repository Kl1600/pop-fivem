# pop_license

Driving school and licenses for any server (ESX Legacy and older, QBCore, Qbox, standalone), in 5 languages (fr, en, es, de, ar). A clerk at the driving school, a theory test (multiple choice), a practical exam watched by the server, a license card, and police checks with revocation. ~0.00 ms at rest.

*Version française plus bas.*

## English

### Installation (3 steps)
1. Drop `pop_license` into your resources and make sure `oxmysql` starts first. The `pop_license_licenses` table is created on start (`install/sql.sql` for a manual install). OneSync is required (the server spawns and watches the exam vehicle).
2. Start your framework, inventory and target **before** `[pop]`. ESX with esx_license: optionally run `install/esx_licenses.sql` for the license labels.
3. `ensure pop_license`, then check `Config.School` (clerk, spawn point) and `Config.Routes` in game. With `Config.Debug = true`, `/pop_license_pos` (admins) prints your position as `vector3(...)` in the F8 console.

### Features
- **Driving school**: a clerk (spawned only when you are near), map blip. Options: theory test, car / motorcycle / truck test (once the theory test is passed), my licenses.
- **Theory test**: `Config.Theory.Count` random questions, in random order. Passed with `score >= Config.Theory.Pass`. Questions live in the locales. The server alone knows the right answers; an answer under `Count * 2` seconds fails.
- **Practical exam**: the server spawns the vehicle, the player is placed in it behind a short fade, then follows checkpoints (native checkpoint + GPS route). Faults, detected by the server: speeding (above the section limit + tolerance for `SpeedGrace` s) and crashes (body loses `DamageStep` at once). Fails: too many faults, out of the vehicle too long, vehicle destroyed, out of time, abandon (`/abandonexam`), disconnect. Traffic lights are not checked.
- **Licenses**: `theory`, `car`, `bike`, `truck`. Stored in `pop_license_licenses` (source of truth) **and** mirrored to the framework: ESX `user_licenses` (`dmv`, `drive`, `drive_bike`, `drive_truck`, like esx_dmvschool), QBCore / Qbox `metadata.licences` (`driver` for the car). On load, licenses found in the framework are imported (no loss when replacing esx_dmvschool).
- **Police**: `/permis` shows the licenses of the nearest player (3 m) on a side card. Officers with the grade in `Config.Police.RevokeJobs` can revoke a license from the card. A revoked or failed license can be retaken after `Config.RetryDelay` minutes.
- **My licenses**: `/mespermis` or the clerk option, card shown for 8 s.

### Configuration
Everything is in `config.lua` (commented): common POP block, `Currency`, `SpeedUnit` (`kmh` | `mph`), `UseDistance`, `RetryDelay`, `School`, `Theory` (price, count, pass mark, time, questions and right answers), `Licenses` (price, model, route, framework keys), `Practical` (faults, tolerance, timers, plate, max exams at once), `Routes`, `Police`, `ShowCommand`, `AbandonCommand`. A route with fewer than 2 points falls back to `city` (fill `highway` in game for the truck). Texts: `locales/` (to add a language, copy `en.lua`).

### Exports
| Side | Export | Returns |
|---|---|---|
| server | `HasLicense(srcOrIdentifier, licType)` | bool |
| server | `GetLicenses(srcOrIdentifier)` | `{ car = { status = 'valid', issuedAt = ... }, ... }` |
| server | `GrantLicense(src, licType)` | bool (`theory`, `car`, `bike`, `truck`) |
| server | `RevokeLicense(srcOrIdentifier, licType, bySrc?)` | bool |
| client | `HasLicense(licType)` | bool (local cache, display only) |

`srcOrIdentifier`: online player source (number) or framework identifier (string, works offline).

### Events
| Name | Direction | Parameters |
|---|---|---|
| `pop_license:server:granted` | server local | `src, licType` |
| `pop_license:server:revoked` | server local | `identifier, licType, bySrc\|nil` |
| `pop_license:server:examFinished` | server local | `src, licType, passed, faults, reason` |
| `pop_license:client:refresh` | server → client | `licenses` |
| `pop_license:client:checkpoint` / `fault` / `warn` / `examEnd` | server → client | exam display |

Internal callbacks (client → server): `getMine`, `startTheory`, `submitTheory`, `startPractical`, `abandon`, `inspect`, `revoke`, `showOwn` (prefixed `pop_license:`).

### Police integration
pop_police and the POP Tab police app can add `licenses = exports.pop_license:GetLicenses(target)` to an identity check when `GetResourceState('pop_license') == 'started'`. Courts or an MDT can call `RevokeLicense`.

### Security
The server decides everything: distance to the clerk, price and payment (cash, then bank; free in standalone), cooldowns, question draw and grading, vehicle, faults and end of exam, police job, grade, duty and distance (checked again on revoke). The client never grants anything. Logs go to `pop_logs` (`license` category) when it is started.

### Restart
`restart pop_license` (running exams are cancelled and their vehicles removed).

---

## Français

### Installation (3 étapes)
1. Dépose `pop_license` dans tes ressources, `oxmysql` démarré avant. La table `pop_license_licenses` est créée au démarrage (`install/sql.sql` pour une installation manuelle). OneSync obligatoire.
2. Lance ton framework, ton inventaire et ton target **avant** `[pop]`. ESX avec esx_license : `install/esx_licenses.sql` (facultatif) pour les libellés.
3. `ensure pop_license`, puis vérifie `Config.School` (moniteur, place de départ) et `Config.Routes` en jeu. Avec `Config.Debug = true`, `/pop_license_pos` (admins) affiche ta position en `vector3(...)` dans la console F8.

### Fonctionnement
- **Auto-école** : un moniteur (créé seulement à l'approche), un blip. Options : passer le code, permis voiture / moto / poids lourd (code acquis), mes permis.
- **Code** : `Config.Theory.Count` questions tirées au hasard, dans un ordre aléatoire. Réussi si `score >= Config.Theory.Pass`. Le serveur seul connaît les bonnes réponses ; une réponse en moins de `Count * 2` s est un échec.
- **Pratique** : le serveur crée le véhicule, le joueur y est placé derrière un court fondu, puis suit des checkpoints (checkpoint natif + GPS). Fautes relevées par le serveur : vitesse (au-dessus de la limite du tronçon + tolérance pendant `SpeedGrace` s) et chocs (perte de `DamageStep` d'un coup). Échec : trop de fautes, véhicule quitté trop longtemps, véhicule détruit, temps dépassé, abandon (`/abandonexam`), déconnexion. Les feux ne sont pas contrôlés.
- **Permis** : `theory`, `car`, `bike`, `truck`, dans `pop_license_licenses` (source de vérité) **et** dans le framework (ESX `user_licenses`, QBCore / Qbox `metadata.licences`). Au chargement, les permis déjà présents dans le framework sont importés.
- **Police** : `/permis` affiche les permis du joueur le plus proche (3 m). Un agent du grade de `Config.Police.RevokeJobs` peut retirer un permis depuis la carte. Un permis raté ou retiré se repasse après `Config.RetryDelay` minutes.
- **Mes permis** : `/mespermis` ou l'option du moniteur, carte affichée 8 s.

### Configuration
Tout est dans `config.lua` (commenté). Un parcours de moins de 2 points utilise `city` (remplir `highway` en jeu pour le poids lourd). Textes : `locales/` (fr, en, es, de, ar).

### Exports et événements
Voir les tableaux de la partie anglaise. Intégration police : `exports.pop_license:GetLicenses(target)` dans le contrôle d'identité de pop_police et le dossier citoyen de POP Tab.

### Relancer
`restart pop_license` (examens en cours annulés, véhicules supprimés).
