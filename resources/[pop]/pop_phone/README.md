# pop_phone

Personal phone for FiveM: calls (pma-voice), messages, contacts, camera and photos, bank transfers, emergency services.
Portrait phone in the bottom right corner, sober "POP OS" system. ~0.00 ms at rest (client and server).
5 languages (en, fr, es, de, ar with RTL). ESX, QBCore, Qbox or standalone.

*Version française plus bas.*

## Installation (3 steps)

1. Copy `pop_phone` into your resources and add `ensure pop_phone` **after** your framework, your inventory, `oxmysql` and `pma-voice`.
2. Declare the `phone` item if your inventory does not have it: `install/items_ox.lua` (ox_inventory), `install/items_qb.lua` (qb-core),
   `install/items_esx.sql` (ESX). pop_inventory already has it (see `install/items_pop.lua`). Image: `install/images/phone.webp`.
3. Start the server. Tables are created automatically (or import `install/sql.sql`).

Optional: `pma-voice` (calls), `screencapture` or `screenshot-basic` (Camera and Photos apps), `pop_bank` (Bank app),
`pop_police` (police calls go to its dispatch), `pop_tablet` (SMS between phones and POP Tab tablets).

## Configuration (`config.lua`)

| Key | Default | Role |
|---|---|---|
| `Config.Locale` | `'fr'` | en, fr, es, de, ar |
| `Config.Item` | `'phone'` | item required (`false` = never) ; ignored in standalone or without item inventory |
| `Config.OpenKey` | `'F1'` | default key (each player can change it in FiveM key bindings) |
| `Config.NumberFormat` | `'###-####'` | `#` = digit (same format as POP Tab) |
| `Config.RingSeconds` | `25` | ring time before a missed call |
| `Config.CallChannelBase` | `1000000` | pma-voice channel = base + call id |
| `Config.MaxPhotos` | `50` | photos per character |
| `Config.RetentionDays` | `60` | messages, calls and transfers older than this are deleted at startup |
| `Config.Wallpapers` / `Config.Ringtones` | 4 / 3 files | files in `web/wallpapers/` and `web/sounds/` |
| `Config.Currency` | `'$'` | Bank app symbol |
| `Config.Bank.MaxTransfer` | `100000` | max transfer |
| `Config.Services` | police, ems, mechanic | service id, jobs, color, icon, blip |
| `Config.AlertBlipSeconds` | `120` | lifetime of a service alert blip |
| `Config.Prop` | `prop_npc_phone_02` | prop in hand |

The phone number belongs to the **character** (identifier of the framework). The phone has no lock code.

## Exports

Server (`exports.pop_phone:<Name>`):

| Export | Returns | Role |
|---|---|---|
| `GetNumber(src)` | string \| nil | number of the loaded character |
| `GetSourceByNumber(number)` | number \| nil | online player with this number |
| `Open(src)` | bool | opens the phone if the player carries it and is alive |
| `IsInCall(src)` | bool | call active or ringing |
| `SendMessage(from, to, body)` | bool, err? | SMS from a script (`from` = short name, 1-20 letters/digits/spaces). Cannot be answered |
| `NumberExists(number)` | bool | number exists (any POP device) |
| `NetDeliver(msg)` | bool, err? | SMS from another POP device (only `pop_tablet`) |

Client: `IsOpen()`, `Open()`, `Close()`.

## Events

| Event | Side | Use |
|---|---|---|
| `pop_phone:serviceCall` (`src, serviceId, coords, text, number`) | server, local | `AddEventHandler` to plug another dispatch |
| `pop_phone:client:open` | server -> client | open the phone (same checks as the key) |

## Interface

React source in `ui/pop-os` (shared with POP Tab): `pnpm build:phone` writes `web/dist/` (versioned, never built on the server).
Wallpapers and sounds were created for POP (no third-party file, free to use with this resource).

---

# pop_phone (français)

Téléphone personnel : appels (pma-voice), messages, contacts, appareil photo et photos, virements, services d'urgence.
Téléphone portrait en bas à droite, système sobre « POP OS ». ~0,00 ms au repos. 5 langues, ESX, QBCore, Qbox ou standalone.

## Installation (3 étapes)

1. Copier `pop_phone` dans les ressources et ajouter `ensure pop_phone` **après** le framework, l'inventaire, `oxmysql` et `pma-voice`.
2. Déclarer l'objet `phone` si l'inventaire ne l'a pas : `install/items_ox.lua`, `install/items_qb.lua`, `install/items_esx.sql`.
   pop_inventory l'a déjà (voir `install/items_pop.lua`). Image : `install/images/phone.webp`.
3. Démarrer le serveur : les tables sont créées toutes seules (ou importer `install/sql.sql`).

Facultatif : `pma-voice` (appels), `screencapture` ou `screenshot-basic` (Appareil photo et Photos), `pop_bank` (Banque),
`pop_police` (les appels police vont dans son dispatch), `pop_tablet` (SMS entre téléphones et tablettes POP Tab).

## Configuration

Voir le tableau anglais ci-dessus : chaque clé est commentée dans `config.lua`. Le numéro appartient au **personnage**.
Pas de code de verrouillage. Une appli non disponible (pas de capteur photo, pas de pop_bank, standalone) est retirée de l'accueil.

## Exports et événements

Mêmes exports et événements que ci-dessus. `SendMessage` sert aux scripts (garage, livraison...) : on ne peut pas y répondre.
`pop_phone:serviceCall` est un event **local** serveur (`AddEventHandler`, jamais `RegisterNetEvent`).

## Interface

Source React dans `ui/pop-os` (commune avec POP Tab) : `pnpm build:phone` écrit `web/dist/` (versionné, jamais construit sur le serveur).
Fonds d'écran et sons créés pour POP (aucun fichier tiers, libres d'usage avec cette ressource).
