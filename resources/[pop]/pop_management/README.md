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

The employee list, offline actions, lockers and vehicle registration read the ESX tables `users`, `jobs`, `owned_vehicles`, `addon_account_data`. On QBCore/Qbox these screens stay empty and oxmysql logs the missing tables.

FR : le patron doit avoir le grade nommé `boss` (ESX) ou `isboss` (QBCore/Qbox). Les écrans qui lisent les tables ESX restent vides sur QBCore/Qbox (erreurs SQL dans la console).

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
