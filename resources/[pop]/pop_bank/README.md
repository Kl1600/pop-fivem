# pop_bank 2.0.0

**EN** Simple, complete bank for any server (ESX Legacy and older, QBCore, Qbox, standalone), in 5 languages (fr, en, es, de, ar).
**FR** Banque simple et complète pour tout serveur (ESX Legacy et ancien, QBCore, Qbox, standalone), en 5 langues (fr, en, es, de, ar).

- Branches (agences) with a counter and a blip: balance, deposit, withdraw, transfer, history, company account, cheques, services, safes.
- ATMs (distributeurs, every GTA ATM prop): card insertion, balance, deposit, withdraw (cap per operation), last 5 operations.
- Transfers by **server ID** (online player) or **account number** (online, offline or company), optional note.
- SQL history (`pop_bank_transactions`), 10 rows per page, personal and company.
- Company account (boss only): the framework society account (`esx_addonaccount`, `qb-banking`, `qb-management`, `Renewed-Banking`), otherwise an internal account.
- Cheques (`checksystem` built in): write with a checkbook, cash in at a branch, order checkbooks at the counter.
- Optional bank card (`Config.Card.Enabled`): ATMs then require the `creditcard` item.
- pop_inventory safes kept from v1 (personal and company), ESX only.

## Installation (3 steps / 3 étapes)

1. **EN** Drop `pop_bank` in `resources/[pop]/`. **FR** Placer `pop_bank` dans `resources/[pop]/`.
2. **EN** Items: ox_inventory `install/items_ox.lua`, QBCore `install/items_qb.lua`, ESX `install/items_esx.sql`, images in `install/images/`. pop_inventory already declares `checkbook`, `checkbook_company`, `check`, `creditcard`.
   **FR** Objets : mêmes fichiers. pop_inventory déclare déjà ces objets.
3. **EN** `ensure oxmysql`, your framework, inventory and target, then `ensure pop_bank`. Tables are created at start (`install/sql.sql` is the same SQL).
   **FR** `ensure oxmysql`, le framework, l'inventaire et le target, puis `ensure pop_bank`. Les tables sont créées au démarrage.

Only hard dependency: `oxmysql`. pop_inventory, pop_logs and society scripts are detected when started.

## Upgrade from v1 / Mise à jour depuis la v1

No data is lost (aucune donnée perdue):

1. **Back up the database / sauvegarder la base.**
2. Deploy pop_bank 2.0.0 and **remove the `resources/[pop]/checksystem` folder** (otherwise `ensure [pop]` starts it again). / Déployer pop_bank 2.0.0 et **retirer le dossier `checksystem`**.
3. Restart the server. The console shows `[pop_bank] migration M1 ok (N comptes)` and `M2 ok` when something was migrated (or with `Config.Debug`).

| Step | What it does |
|---|---|
| M1 | Account numbers of checksystem (`bank_accounts`) copied into `pop_bank_accounts`, numbers unchanged. `bank_accounts` is neither changed nor dropped. A qb-banking `bank_accounts` table (other columns) is ignored. |
| M2 | Adds the `note` column to `pop_bank_transactions` if it was created by `server/pop_install_all.sql`. |
| M3 | Lazy, once per company: the cash (`cash` items) of the old pop_inventory safe `bank_company_<job>` is paid into the company account (history line "Old safe carried over"). Other items stay in the safe. |

Unchanged: ESX personal accounts (already the ESX `bank` account), personal safes `bank_personal_<identifier>` (items and cash stay as items), `banking_checks` table and cheque metadata (v1 cheques can still be cashed), checkbooks and their counter, pop_management company checkbooks.

If `checksystem` is still running, pop_bank prints a red warning, does not open its own cheque window and refuses cheque writing (`cheques_disabled`). Cashing cheques keeps working.

## Configuration

`config.lua` (commented): common POP settings, `Config.Currency`, `Config.MaxAmount`, `Config.HistoryDays`, branches `Config.Banks` (labels can be renamed, Fleeca coordinates to check in game), `Config.Atm` (models, distance, `MaxWithdraw`, quick amounts), `Config.Transfer`, `Config.AccountNumber`, `Config.Company.Prefix` (ESX `society_`), `Config.Cheques`, `Config.Card`, `Config.Safe`.

Money source:

| Account | ESX / QBCore / Qbox | Standalone |
|---|---|---|
| Cash | framework cash, or `cash` item with pop_inventory | `cash` item with pop_inventory, otherwise unavailable |
| Personal | framework `bank` account | `pop_bank_accounts.balance` |
| Company | society script, otherwise internal | internal `company_<job>` |

## Usage / Utilisation

| Where | Action |
|---|---|
| Branch counter (target or `[E]`) | Open my account, Personal safe, Company safe (boss) |
| ATM prop (target or `[E]`) | Use the ATM (card insertion 1.5 s, cancel with `X`) |
| Checkbook item | Opens the cheque (pop_inventory: `pop_inventory:openNUIcheck`) |

The panel closes with `Escape`, the close button, moving away, dying or entering a vehicle.

## Exports (server)

| Export | Returns | Role |
|---|---|---|
| `GetAccountNumber(src)` | string \| nil | Player account number (created if missing) |
| `GetCompanyMoney(job)` | number \| nil | Company balance |
| `AddCompanyMoney(job, amount, reason?)` | bool | Credit + history `deposit` |
| `RemoveCompanyMoney(job, amount, reason?)` | bool | Debit if enough + history `withdraw` |
| `AddTransaction(srcOrOwner, type, amount, other?, note?)` | bool | History line only (salary, invoice), moves no money |

```lua
exports.pop_bank:AddTransaction(source, 'transfer_in', 1500, 'LSPD', 'Salary')
```

## Events

| Name | Direction | Role |
|---|---|---|
| `pop_inventory:openNUIcheck` (`item`, `def`) | pop_inventory → client | Checkbook used (name set by pop_inventory) |
| `pop_bank:client:openSafe` | server → client | Opens the validated safe |
| `pop_bank:client:openCheque` | server → client | Checkbook used with another inventory |
| `pop_bank:client:received` (`amount`, `from`) | server → client | Transfer received |
| `pop_bank:server:transaction` (`{ owner, type, amount, other, note, src }`) | server local | After each history line. `AddEventHandler` only |

All client actions go through callbacks (`pop_bank:open`, `deposit`, `withdraw`, `transfer`, `history`, `companyDeposit`, `companyWithdraw`, `orderCard`, `orderCheckbook`, `getChecks`, `depositCheque`, `openSafe`, `chequeInfo`, `writeCheque`, `close`, `state`). The server checks everything: session (10 min), distance, boss grade, balances, items.

## Files / Fichiers

| File | Role |
|---|---|
| `config.lua` | settings |
| `locales/*.lua` | texts (fr, en, es, de, ar) |
| `client/main.lua` | blips, branch zones, ATMs, open / close |
| `client/nui.lua` | NUI callbacks |
| `client/cheques.lua` | checkbook use, cheque window |
| `server/common.lua` | shared functions (`Bank.*`) |
| `server/database.lua` | tables, migrations, history purge |
| `server/accounts.lua` | personal account (online, offline) |
| `server/company.lua` | company account adapters |
| `server/items.lua` | items with metadata |
| `server/bank.lua` | sessions and operations |
| `server/cheques.lua` | cheques |
| `server/exports.lua` | exports |
| `web/` | NUI (POP dark glass, Outfit) |
| `install/` | SQL, items, images |
| `bridge/`, `shared/` | common POP files (fix them in `templates/pop_base`) |

## Restart / Relancer

`restart pop_bank`
