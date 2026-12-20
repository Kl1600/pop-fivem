# pop_doorlock

**English** | [Français](#français)

Lockable doors (native GTA door system) and a **Doorbuilder** for admins: create door groups in game and hand out a key.
Works on ESX, QBCore, Qbox and standalone. Languages: fr, en, es, de, ar (right to left).

Original base: XD_Doorlock (LielXD), Doorbuilder edition.

## Install (3 steps)
1. Put `pop_doorlock` in your resources and add `ensure pop_doorlock` after your framework, inventory and target.
2. Declare the key item `cle` in your inventory with the files in `install/` (`items_ox.lua`, `items_qb.lua`, `items_esx.sql`, `items_pop.lua`) and copy `install/images/cle.png` (or `.webp`).
3. Set `Config.Locale` in `config.lua`, restart, then open the Doorbuilder from pop_admin (or trigger `pop_doorlock:builder:request` as an admin).

No database: Doorbuilder groups are saved in `doors.json`, changes to `config.lua` groups in `overrides.json` (inside the resource folder).

## How it works
- Doors come from `Config.Doors` (static) and `doors.json` (Doorbuilder). The server keeps the state and syncs it.
- Aim at a door: **Lock** (red) or **Unlock** (green). With ox_target the icons are coloured; otherwise qb-target or the E key prompt is used. The server checks distance and access, then confirms (key fob animation + notification).
- Access priority: Doorbuilder key (item `cle` with `metadata.doorgroup`) > simple item > job (`Jobs`).
- Doorbuilder: aim at doors (E), confirm (Enter), cancel (X), then name, distance and default lock. Manage groups: rename, remove a door, assign / regenerate / receive the key, delete.

## Configuration
| Setting | Role |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de`, `ar` |
| `Config.Framework`, `Config.Inventory`, `Config.Target`, `Config.Notify` | `auto` by default |
| `Config.KeyItem` | key item name (default `cle`) |
| `Config.AcePermissions`, `Config.AdminIdentifiers` | admin access when pop_admin is not running (the framework admin group and ACE `pop.admin` also work) |
| `Config.Builder` | builder keys, ray distance, marker colours |
| `Config.Doors` | static doors |

Doorbuilder keys need an inventory with metadata (pop_inventory, ox_inventory, qb-inventory, ps-inventory...). Job doors work with every inventory.

## Events
| Event | Side | Use |
|---|---|---|
| `pop_doorlock:builder:request` | server | opens the Doorbuilder for an admin (used by pop_admin) |
| `pop_doorlock:changeState` (doorId, locked) | server | lock / unlock request (distance and access checked) |
| `pop_doorlock:changeDoorState` (doorId, locked) | client | door state sync |

## Server exports
For other server scripts (e.g. pop_lockpick). No player check: the caller validates first.
| Export | Returns |
|---|---|
| `GetDoor(doorId)` | `{ id, model, coords, distance, lockpick, state }` or `nil` (`state`: true = locked) |
| `GetDoors()` | list of the same tables |
| `SetDoorState(doorId, locked)` | `true` if applied (synced to every client) |

`Lockpick = true` in a `Config.Doors` group lets pop_lockpick pick its doors.

Optional resources: pop_admin (same admin list), pop_notify, pop_inventory, ox_target or qb-target.

---

## Français

Portes verrouillables (système de portes natif de GTA) et **Doorbuilder** pour les admins : créer des groupes de portes en jeu et distribuer une clé.
Marche sur ESX, QBCore, Qbox et sans framework. Langues : fr, en, es, de, ar (droite à gauche).

Base d'origine : XD_Doorlock (LielXD), édition Doorbuilder.

## Installation (3 étapes)
1. Place `pop_doorlock` dans tes ressources et ajoute `ensure pop_doorlock` après ton framework, ton inventaire et ton système de ciblage.
2. Déclare l'objet clé `cle` dans ton inventaire avec les fichiers de `install/` (`items_ox.lua`, `items_qb.lua`, `items_esx.sql`, `items_pop.lua`) et copie `install/images/cle.png` (ou `.webp`).
3. Règle `Config.Locale` dans `config.lua`, redémarre, puis ouvre le Doorbuilder depuis pop_admin (ou déclenche `pop_doorlock:builder:request` en admin).

Pas de base de données : les groupes du Doorbuilder sont enregistrés dans `doors.json`, les changements des groupes de `config.lua` dans `overrides.json` (dans le dossier du script).

## Fonctionnement
- Les portes viennent de `Config.Doors` (statiques) et de `doors.json` (Doorbuilder). Le serveur garde l'état et le synchronise.
- On vise une porte : **Verrouiller** (rouge) ou **Déverrouiller** (vert). Avec ox_target les icônes sont en couleur ; sinon qb-target ou la touche E. Le serveur vérifie la distance et l'accès, puis confirme (animation de télécommande + notification).
- Accès, par priorité : clé Doorbuilder (objet `cle` avec `metadata.doorgroup`) > objet simple > métier (`Jobs`).
- Doorbuilder : viser les portes (E), valider (Entrée), annuler (X), puis nom, distance et verrouillage par défaut. Gestion des groupes : renommer, retirer une porte, attribuer / régénérer / recevoir la clé, supprimer.

## Configuration
| Réglage | Rôle |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de`, `ar` |
| `Config.Framework`, `Config.Inventory`, `Config.Target`, `Config.Notify` | `auto` par défaut |
| `Config.KeyItem` | nom de l'objet clé (par défaut `cle`) |
| `Config.AcePermissions`, `Config.AdminIdentifiers` | accès admin si pop_admin ne tourne pas (le groupe admin du framework et l'ACE `pop.admin` marchent aussi) |
| `Config.Builder` | touches du builder, portée, couleurs des marqueurs |
| `Config.Doors` | portes statiques |

Les clés du Doorbuilder demandent un inventaire avec métadonnées (pop_inventory, ox_inventory, qb-inventory, ps-inventory...). Les portes par métier marchent avec tous les inventaires.

## Évènements
| Évènement | Côté | Usage |
|---|---|---|
| `pop_doorlock:builder:request` | serveur | ouvre le Doorbuilder pour un admin (utilisé par pop_admin) |
| `pop_doorlock:changeState` (doorId, verrouillée) | serveur | demande de verrouillage (distance et accès vérifiés) |
| `pop_doorlock:changeDoorState` (doorId, verrouillée) | client | synchronisation de l'état |

## Exports serveur
Pour les autres scripts serveur (ex. pop_lockpick). Aucun contrôle du joueur : l'appelant vérifie avant.
| Export | Retour |
|---|---|
| `GetDoor(doorId)` | `{ id, model, coords, distance, lockpick, state }` ou `nil` (`state` : true = verrouillée) |
| `GetDoors()` | liste des mêmes tables |
| `SetDoorState(doorId, verrouillée)` | `true` si appliqué (synchronisé à tous les clients) |

`Lockpick = true` dans un groupe de `Config.Doors` permet à pop_lockpick de crocheter ses portes.

Ressources facultatives : pop_admin (même liste d'admins), pop_notify, pop_inventory, ox_target ou qb-target.
