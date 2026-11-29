# pop_mechanic

Short, immersive mechanic job: clock in, buy parts at the counter, plug a diagnostic tablet into the car, repair part by part where it makes sense (bonnet, wheel, rear), then send a paper-style invoice to the customer.

[Français plus bas](#français)

## English

### Install (3 steps)
1. Drop `pop_mechanic` into `resources/[pop]/` and add `ensure pop_mechanic` to `server.cfg` (after your framework, inventory and target).
2. Declare the 5 items for your inventory, from `install/`:
   - ox_inventory: `items_ox.lua` | QBCore / qb-inventory: `items_qb.lua` | ESX: `items_esx.sql` | pop_inventory: `items_pop.lua`
   - Images: `install/images/` (png 100x100, webp for pop_inventory).
   - ESX only: run `install/jobs_esx.sql` (job `mechanic`, grades, `society_mechanic` account). QBCore and Qbox already ship the job.
3. Check the garage coordinates in `config.lua` (`Config.Garages`), then `restart pop_mechanic`.

No required dependency. OneSync is required (server-side vehicle health natives). No database: quotes, invoices and duty live in memory and reset on restart.
Standalone: give the ACE `pop.mechanic` (`add_ace group.mechanic pop.mechanic allow`), set prices to 0 and `Config.RequireParts = false` if you have no inventory.

### Configuration (`config.lua`)
| Key | Purpose |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de`, `ar` (missing key falls back to English) |
| `Config.Job` | job(s) and minimum grade, e.g. `{ mechanic = 0 }` |
| `Config.Duty` | must clock in at a garage before working |
| `Config.RequireParts` | repairs consume a part |
| `Config.SoundVolume` | tool sounds, 0.0 to 1.0 |
| `Config.Distance` | server-checked distances (vehicle, invoice, points) |
| `Config.Thresholds` | health below `repair` needs repair, below `critical` is out of order |
| `Config.FieldRepairMax` | engine/body cap when repairing outside a workshop |
| `Config.Diagnostic` | duration, fee, cooldown |
| `Config.Repairs` | item, label, part price, billed price, duration per system |
| `Config.PayOrder` | accounts tried to pay parts |
| `Config.Billing` | payment choices, mechanic share, society account, timeouts |
| `Config.ElectricModels` | models using a battery instead of a fuel tank |
| `Config.Garages` | workshop zone, duty and parts points, blip |

### Exports
| Side | Export | Returns |
|---|---|---|
| server | `exports.pop_mechanic:IsOnDuty(src)` | bool |
| server | `exports.pop_mechanic:GetOnDutyCount()` | number of mechanics on duty |
| client | `exports.pop_mechanic:IsOnDuty()` | bool |

### Events
| Event | Side | Parameters |
|---|---|---|
| `pop_mechanic:invoicePaid` | server (local, for logs) | `mechanicSrc, customerSrc, total, plate` |
| `pop_mechanic:client:setDuty` | server -> client | `onDuty` |
| `pop_mechanic:client:invoice` | server -> client | `invoice` |
| `pop_mechanic:client:invoiceClosed` | server -> client | `invoiceId, reason, total` |
| `pop_mechanic:client:applyRepair` | server -> client | `netId, type, wheel, value` |

Clients only send callbacks; the server checks job, duty, distances, items, money and cooldowns and never trusts a client amount.

### Optional POP resources
- `pop_kilometrage`: mileage shown on the tablet.
- `pop_vehiclepersistence`: marks the customer holding the keys; repairs are saved automatically.
- `pop_notify`: notifications.
- `pop_enterprisegarage`: to give mechanics a tow truck, add a garage with `job = 'mechanic'` to its `Config.Garages` (label, coords, spawn, blip, vehicles such as `{ model = 'flatbed', label = 'Flatbed' }`).

---

## Français

Métier de mécanicien court et immersif : prise de service, achat des pièces au comptoir, tablette de diagnostic branchée sur le véhicule, réparation pièce par pièce à l'endroit utile (capot, roue, arrière), puis facture façon ticket papier envoyée au client.

### Installation (3 étapes)
1. Placer `pop_mechanic` dans `resources/[pop]/` et ajouter `ensure pop_mechanic` dans `server.cfg` (après le framework, l'inventaire et le target).
2. Déclarer les 5 objets dans ton inventaire, depuis `install/` :
   - ox_inventory : `items_ox.lua` | QBCore / qb-inventory : `items_qb.lua` | ESX : `items_esx.sql` | pop_inventory : `items_pop.lua`
   - Images : `install/images/` (png 100x100, webp pour pop_inventory).
   - ESX seulement : exécuter `install/jobs_esx.sql` (job `mechanic`, grades, compte `society_mechanic`). QBCore et Qbox ont déjà le job.
3. Vérifier les coordonnées des garages dans `config.lua` (`Config.Garages`), puis `restart pop_mechanic`.

Aucune dépendance obligatoire. OneSync requis (natives serveur de santé du véhicule). Pas de base de données : devis, factures et services sont en mémoire et remis à zéro au redémarrage.
Standalone : donner l'ACE `pop.mechanic` (`add_ace group.mechanic pop.mechanic allow`), mettre les prix à 0 et `Config.RequireParts = false` sans inventaire.

### Configuration (`config.lua`)
| Clé | Rôle |
|---|---|
| `Config.Locale` | `fr`, `en`, `es`, `de`, `ar` (clé absente : anglais) |
| `Config.Job` | job(s) et grade minimum, ex. `{ mechanic = 0 }` |
| `Config.Duty` | prise de service obligatoire dans un garage |
| `Config.RequireParts` | les réparations consomment une pièce |
| `Config.SoundVolume` | sons des outils, de 0.0 à 1.0 |
| `Config.Distance` | distances vérifiées par le serveur (véhicule, facture, points) |
| `Config.Thresholds` | santé sous `repair` : à réparer ; sous `critical` : hors service |
| `Config.FieldRepairMax` | plafond moteur / carrosserie hors atelier |
| `Config.Diagnostic` | durée, frais, délai entre deux diagnostics |
| `Config.Repairs` | objet, nom, prix de la pièce, prix facturé, durée par système |
| `Config.PayOrder` | comptes utilisés pour payer les pièces |
| `Config.Billing` | moyens de paiement, part du mécano, compte société, délais |
| `Config.ElectricModels` | modèles avec batterie au lieu du réservoir |
| `Config.Garages` | zone atelier, points service et comptoir, blip |

### Exports
| Côté | Export | Retour |
|---|---|---|
| serveur | `exports.pop_mechanic:IsOnDuty(src)` | bool |
| serveur | `exports.pop_mechanic:GetOnDutyCount()` | nombre de mécanos en service |
| client | `exports.pop_mechanic:IsOnDuty()` | bool |

### Évènements
| Évènement | Côté | Paramètres |
|---|---|---|
| `pop_mechanic:invoicePaid` | serveur (local, pour les logs) | `mechanicSrc, customerSrc, total, plate` |
| `pop_mechanic:client:setDuty` | serveur -> client | `onDuty` |
| `pop_mechanic:client:invoice` | serveur -> client | `invoice` |
| `pop_mechanic:client:invoiceClosed` | serveur -> client | `invoiceId, reason, total` |
| `pop_mechanic:client:applyRepair` | serveur -> client | `netId, type, wheel, value` |

Le client n'envoie que des callbacks ; le serveur vérifie job, service, distances, objets, argent et délais, et ne croit jamais un montant venu du client.

### Ressources POP facultatives
- `pop_kilometrage` : kilométrage affiché sur la tablette.
- `pop_vehiclepersistence` : repère le client qui a les clés ; les réparations sont sauvegardées automatiquement.
- `pop_notify` : notifications.
- `pop_enterprisegarage` : pour donner une dépanneuse aux mécanos, ajouter dans son `Config.Garages` un garage avec `job = 'mechanic'` (label, coords, spawn, blip, véhicules comme `{ model = 'flatbed', label = 'Dépanneuse' }`).
