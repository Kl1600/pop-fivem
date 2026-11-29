# pop_vehicleshop

Simple vehicle dealership: catalogue, test drive, purchase. ESX (Legacy and old), QBCore, Qbox, standalone. Languages: fr, en, es, de, ar (RTL).
Concession automobile simple : catalogue, essai, achat. ESX (Legacy et ancien), QBCore, Qbox, standalone. Langues : fr, en, es, de, ar (RTL).

---

## English

### Install (3 steps)
1. Copy `pop_vehicleshop` into your resources and add `ensure pop_vehicleshop` after `oxmysql` and your framework.
2. OneSync must be enabled (purchased and test drive vehicles are created by the server). The SQL table is created automatically (`install/sql.sql` is provided if you prefer to import it).
3. Edit `config.lua` (language, shops, catalogue, prices, colors), then restart.

### Config
- `Config.Locale`: `fr`, `en`, `es`, `de`, `ar` (missing key falls back to English).
- `Config.Shops`: blip, interaction point, optional NPC seller `seller = { model, coords }`, showroom spot, camera, test drive spot, delivery spots, catalogue `{ model, category, price, label? }`. Keep the seller within a few meters of `interact` (server distance check).
- Every model in the config (vehicles and seller) must be streamed on your server (base game or an add-on resource); a missing model is hidden from the catalogue or cannot be delivered.
- `Config.SignDuration` (contract signing, ms) and `Config.ReceiptDuration` (paper receipt, ms).
- `Config.Categories` (labels shown as is, rename them freely; `type = 'bike'` for motorcycles), `Config.Colors` (each color needs a `color_<id>` key in every locale).
- `Config.PlateFormat` (`#` digit, `@` letter, 8 characters max), `Config.UseDistance`, `Config.TestDrive` (duration, max distance, cooldown).
- `Config.RegisterOwned = 'auto'`: also writes the vehicle into `owned_vehicles` (ESX) or `player_vehicles` (QBCore/Qbox) when the table exists; `false` to disable.
- `Config.GiveKeys(src, plate, netId)`: vehicle keys when pop_inventory is not running (default: qbx_vehiclekeys export, otherwise qb-vehiclekeys event). The receipt only shows "Keys handed over" when the keys were really given.

### Immersion
An NPC seller with a clipboard waits at the desk (spawned locally only when you are within 60 m); "Browse vehicles" is on him. When you confirm a purchase, your character signs the contract (clipboard in hand, cancelable with X: back to the catalogue, nothing paid), then a paper receipt (dealership, vehicle, plate, price, payment, date) appears on the side for a few seconds. Teleports use a short fade to black.

### Keys and items
No item of its own. With pop_inventory, the buyer receives the `carkeys` item (already declared by pop_inventory) with the plate. Otherwise `Config.GiveKeys` is called. With pop_vehiclepersistence, the vehicle is saved once the player is behind the wheel.

### Events / exports
- Server local event `pop_vehicleshop:server:purchased` `(src, { plate, model, price, payment, shop, netId, identifier })` after a successful purchase (logs, other scripts).
- Server export `exports.pop_vehicleshop:GetSales(identifier)`: last 50 sales, newest first.
- Client export `exports.pop_vehicleshop:IsBusy()`: true while the catalogue or a test drive is open.

### Limits
- Standalone: no money in the bridge, so purchases answer "not enough money"; catalogue and test drive work.
- No resale, financing, stock, job management or tuning.

---

## Français

### Installation (3 étapes)
1. Copie `pop_vehicleshop` dans tes ressources et ajoute `ensure pop_vehicleshop` après `oxmysql` et ton framework.
2. OneSync doit être activé (les véhicules achetés et d'essai sont créés par le serveur). La table SQL est créée automatiquement (`install/sql.sql` est fourni si tu préfères l'importer).
3. Modifie `config.lua` (langue, concessions, catalogue, prix, couleurs), puis redémarre.

### Configuration
- `Config.Locale` : `fr`, `en`, `es`, `de`, `ar` (clé absente : anglais).
- `Config.Shops` : blip, point d'interaction, vendeur PNJ facultatif `seller = { model, coords }`, point d'exposition, caméra, point d'essai, points de livraison, catalogue `{ model, category, price, label? }`. Garde le vendeur à quelques mètres de `interact` (distance vérifiée par le serveur).
- Tout modèle de la config (véhicules et vendeur) doit être streamé sur ton serveur (jeu de base ou ressource add-on) ; un modèle absent est masqué du catalogue ou ne peut pas être livré.
- `Config.SignDuration` (signature du contrat, ms) et `Config.ReceiptDuration` (facture papier, ms).
- `Config.Categories` (libellés affichés tels quels, renommables ; `type = 'bike'` pour les motos), `Config.Colors` (chaque couleur demande une clé `color_<id>` dans chaque langue).
- `Config.PlateFormat` (`#` chiffre, `@` lettre, 8 caractères max), `Config.UseDistance`, `Config.TestDrive` (durée, distance max, délai entre deux essais).
- `Config.RegisterOwned = 'auto'` : inscrit aussi le véhicule dans `owned_vehicles` (ESX) ou `player_vehicles` (QBCore/Qbox) si la table existe ; `false` pour désactiver.
- `Config.GiveKeys(src, plate, netId)` : clés du véhicule sans pop_inventory (par défaut : export de qbx_vehiclekeys, sinon event de qb-vehiclekeys). La facture n'affiche « Clés remises » que si les clés ont vraiment été données.

### Immersion
Un vendeur PNJ avec son porte-bloc attend au bureau (créé en local seulement quand tu es à moins de 60 m) ; « Voir les véhicules » se fait sur lui. Quand tu confirmes un achat, ton personnage signe le contrat (porte-bloc en main, annulable avec X : retour au catalogue, rien n'est payé), puis une facture papier (concession, véhicule, plaque, prix, paiement, date) s'affiche sur le côté quelques secondes. Les téléportations passent par un court fondu au noir.

### Clés et objets
Aucun objet propre. Avec pop_inventory, l'acheteur reçoit l'objet `carkeys` (déjà déclaré par pop_inventory) avec la plaque. Sinon `Config.GiveKeys` est appelé. Avec pop_vehiclepersistence, le véhicule est sauvegardé dès que le joueur est au volant.

### Events / exports
- Event serveur local `pop_vehicleshop:server:purchased` `(src, { plate, model, price, payment, shop, netId, identifier })` après un achat réussi (logs, autres scripts).
- Export serveur `exports.pop_vehicleshop:GetSales(identifier)` : 50 dernières ventes, plus récentes d'abord.
- Export client `exports.pop_vehicleshop:IsBusy()` : vrai pendant le catalogue ou un essai.

### Limites
- Standalone : pas d'argent dans le bridge, l'achat répond « pas assez d'argent » ; catalogue et essai fonctionnent.
- Pas de revente, financement, stock, gestion par un métier ni tuning.
