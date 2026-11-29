# pop_bennys

Benny's Motor Works: a vehicle customization menu (wheels, bodywork, performance, neons, windows, plate style, livery, extras) paid with items. 5 languages (fr, en, es, de, ar), works on ESX, QBCore, Qbox and standalone.

## English

### Installation in 3 steps
1. Copy `pop_bennys` into your resources folder and add `ensure pop_bennys` to your `server.cfg`.
2. Declare the items used as cost in your inventory: `install/items_ox.lua` (ox_inventory), `install/items_qb.lua` (qb-core), `install/items_esx.sql` (ESX), `install/items_pop.lua` (pop_inventory, already included there). Images are in `install/images/`.
3. Set `Config.Locale` and the Benny's position in `config.lua`, then restart the server.

No database table is needed.

### Configuration (`config.lua`)
- `Config.Locale`: `'fr'`, `'en'`, `'es'`, `'de'` or `'ar'` (right to left).
- `Config.Framework`, `Config.Inventory`, `Config.Target`, `Config.Notify`: `'auto'` by default.
- `Config.ItemCosts`: items and quantities per category. `body` and `extra` are charged per modified part. `{}` makes a category free.
- `Config.ItemsResource`: inventory used to show item icons and owned counts in the menu (optional, default `pop_inventory`).
- `Config.BennysCoords`, `Config.BennysRadius`: interaction point. `Config.PayDistance`: max distance to pay.
- `Config.Command`: admin command that opens the menu anywhere (admins only).
- `Config.Cameras`, `Config.CameraFov`: camera per category.

### How it works
- Stand at the Benny's point and press E (3D prompt with pop_v3dui, native help text otherwise). Sit in or stand next to the vehicle.
- Every change is previewed live. Cancel restores the vehicle.
- On Apply, the client only sends the list of changed categories. The server recomputes the cost from `Config.ItemCosts`, checks the distance and the items, then removes them.
- The plate text cannot be changed (only the style), to prevent plate copying.

### Exports and events
- Client export: `exports.pop_bennys:open()` opens the menu on the nearest vehicle.
- Server event (internal): `pop_bennys:payItems` (changed categories). Client event: `pop_bennys:payResult`.

## Français

### Installation en 3 étapes
1. Copie `pop_bennys` dans tes ressources et ajoute `ensure pop_bennys` dans ton `server.cfg`.
2. Déclare les objets utilisés comme coût dans ton inventaire : `install/items_ox.lua` (ox_inventory), `install/items_qb.lua` (qb-core), `install/items_esx.sql` (ESX), `install/items_pop.lua` (pop_inventory, déjà inclus). Les images sont dans `install/images/`.
3. Règle `Config.Locale` et la position du Benny's dans `config.lua`, puis redémarre le serveur.

Aucune table de base de données n'est nécessaire.

### Configuration (`config.lua`)
- `Config.Locale` : `'fr'`, `'en'`, `'es'`, `'de'` ou `'ar'` (droite à gauche).
- `Config.Framework`, `Config.Inventory`, `Config.Target`, `Config.Notify` : `'auto'` par défaut.
- `Config.ItemCosts` : objets et quantités par catégorie. `body` et `extra` sont facturés par pièce modifiée. `{}` rend une catégorie gratuite.
- `Config.ItemsResource` : inventaire qui fournit les icônes et quantités affichées dans le menu (facultatif, `pop_inventory` par défaut).
- `Config.BennysCoords`, `Config.BennysRadius` : point d'interaction. `Config.PayDistance` : distance max pour payer.
- `Config.Command` : commande admin qui ouvre le menu partout (admins seulement).
- `Config.Cameras`, `Config.CameraFov` : caméra par catégorie.

### Fonctionnement
- Place-toi au point Benny's et appuie sur E (bulle 3D avec pop_v3dui, sinon texte d'aide du jeu). Sois dans le véhicule ou à côté.
- Chaque modification s'affiche en direct. Annuler remet le véhicule comme avant.
- À la validation, le client n'envoie que la liste des catégories modifiées. Le serveur recalcule le coût à partir de `Config.ItemCosts`, vérifie la distance et les objets, puis les retire.
- Le texte de la plaque ne se modifie pas (seulement le style), pour empêcher la copie de plaque.

### Exports et évènements
- Export client : `exports.pop_bennys:open()` ouvre le menu sur le véhicule le plus proche.
- Évènement serveur (interne) : `pop_bennys:payItems` (catégories modifiées). Évènement client : `pop_bennys:payResult`.
