# pop_management

**EN** · Company management on an in-game 3D laptop (DUI): SecuroServ (bank, staff, grades, lockers, contracts, orders), Premium Deluxe Motorsport (vehicle imports), Dynasty 8 (properties, keys, chests), BC Administration (VAT, grants, councils, EyeFind posts), GoPostal B2B (parcel orders) and the GoPostal delivery job.

**FR** · Gestion d'entreprise sur un ordinateur portable 3D (DUI) : SecuroServ (banque, employés, grades, casiers, contrats, commandes), Premium Deluxe Motorsport (importations de véhicules), Dynasty 8 (biens, clés, coffres), Administration BC (TVA, subventions, conseils, publications EyeFind), GoPostal B2B (commandes de colis) et le métier de livreur GoPostal.

## Installation

1. Put `pop_management` in `resources/[pop]/` (start your framework, inventory, `oxmysql`, `ox_lib`, `pop_duiengine` **before** `[pop]`).
2. Edit `config.lua` (language, laptops, port, GoPostal job, blips). Tables are created on start.
3. `ensure pop_management`.

FR : déposez le dossier, réglez `config.lua`, puis `ensure pop_management` (framework, inventaire, oxmysql, ox_lib et pop_duiengine lancés avant).

## Dependencies / Dépendances

| Required | Optional |
|---|---|
| `oxmysql`, `ox_lib`, `pop_duiengine` | `pop_inventory` (parcel boxes, company bank vault, D8 chests), `pop_notify`, `pop_v3dui` (3D prompts, native help otherwise), `pop_notepad` (printed contract), `object_gizmo` (dev placement), `ox_target` / `qb-target` |

## Frameworks

ESX, QBCore, Qbox and standalone through `bridge/` (`Config.Framework = 'auto'`). Things the bridge does not cover are grouped at the top of `server.lua` (“FRAMEWORK DIRECT” block): boss detection (`grade_name = 'boss'` on ESX, `isboss` on QBCore/Qbox), job change, grade check, society accounts (`esx_addonaccount`, `Renewed-Banking`, `qb-banking`, `qb-management`).

Employee list, offline actions (fire, grade, salary), lockers, Dynasty 8 search and vehicle registration use the framework tables through small `Fw.*` functions of that block: ESX `users`, `jobs`, `owned_vehicles`, `addon_account_data` (unchanged); QBCore/Qbox `players` (job / charinfo / money JSON), jobs from `QBCore.Shared.Jobs` / `exports.qbx_core:GetJobs()`, `player_vehicles`, and the table `pop_management_lockers` (created on start, also in `install/sql.sql`). On Qbox, offline job changes also call `AddPlayerToJob` / `RemovePlayerFromJob`; `player_vehicles` has a foreign key to `players`, so a society vehicle is registered to the employee who picked it up. Standalone: these screens are empty, no SQL.

FR : le patron doit avoir le grade nommé `boss` (ESX) ou `isboss` (QBCore/Qbox). Employés, actions hors ligne, casiers et véhicules marchent sur ESX, QBCore et Qbox (table `players`, `player_vehicles`, casiers dans `pop_management_lockers`, voir `install/sql.sql`). En standalone, ces écrans restent vides, sans erreur SQL.

## Languages / Langues

`Config.Locale = 'fr'` : `fr`, `en`, `es`, `de`, `ar` (RTL). Texts are in `locales/*.lua` (Lua, laptop UI and the printed contract). The laptop page gets them through the bridge callback `pop:ready`. Item labels and catalogs stay in `html/config.js` / `html/app.js` (read by the server for prices).

## Config (main keys)

`Config.Style` (`'2026'` / `'80s'`), `Config.Laptops`, `Config.Blips`, `Config.Port`, `Config.YouToolJob`, `Config.YouToolValidationRequired`, `Config.YouToolShelf`, `Config.YouToolBot*`, `Config.DeliveryTime`, `Config.PaymentAccount`, `Config.GouvUSAccount`, `Config.CompanyCheckbookPrice`, `Config.UseTabInventoryKeys`, `Config.NotificationType` (`'custom'` titled notification, `'esx'` plain framework notification), `Config.HelpNotificationType` (`'pop_v3dui'` or native help).

## Commands / Commandes

`/lapclose` (F3) close the laptop. Dev (`Config.DevMode`): `/lapplace`, `/lapnext`, `/lapside`, `/lapedity`, `/lapcorners`, `/lapoffset`, `/laptest`, `/ytshelf`, `/ytcarton`, `/ytcartonfin`, `/ytbot`, `/d8coords`.

## Events & exports

| Name | Side | Use |
|---|---|---|
| `pop_management:server:printContract(title, text)` | server event | boss only, document given by `pop_notepad` |
| `exports.pop_management:getEmployeeLockerNumber(identifier, job, cb)` | server | locker number (pop_inventory) |
| `exports.pop_management:checkLockerCode(job, matricule, code, cb)` | server | locker code check |
| `pop_management:shelfRefresh` | client event | refresh the GoPostal shelf boxes |

## Restart

`restart pop_management` (laptops, shelf, blips and D8 chests are respawned).
