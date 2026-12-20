# pop_computer

**English** | [Français](#français)

POP OS computer: files, notes, mail, directory and classified ads. Fixed computers (`Config.Computers`) and a placeable `pop_computer` item. Works on ESX, QBCore, Qbox and standalone, in 5 languages (fr, en, es, de, ar).

## Installation
1. Drop `pop_computer` in your `resources` folder and add `ensure pop_computer` to `server.cfg` (after `oxmysql` and your framework). Tables are created automatically on start (`install/sql.sql` if you prefer to import them yourself).
2. Add the `pop_computer` item to your inventory (only needed if `Config.Placeable.Enabled = true`):
   - ox_inventory: `install/items_ox.lua` into `ox_inventory/data/items.lua`
   - QBCore / Qbox: `install/items_qb.lua` into `qb-core/shared/items.lua`
   - ESX: import `install/items_esx.sql`
   - Image: copy `install/images/pop_computer.png` into your inventory images folder.
3. Set `Config.Locale` in `config.lua` and restart the server.

The item name must stay equal to `Config.Placeable.Item` (`pop_computer`). Admins can place a computer without the item with `/pop_computer_place`.

---

## Français

Ordinateur POP OS : fichiers, notes, mail, annuaire et petites annonces. Ordinateurs fixes (`Config.Computers`) et objet `pop_computer` à poser. Marche sur ESX, QBCore, Qbox et sans framework, en 5 langues (fr, en, es, de, ar).

## Installation
1. Mets `pop_computer` dans ton dossier `resources` et ajoute `ensure pop_computer` dans `server.cfg` (après `oxmysql` et ton framework). Les tables sont créées toutes seules au démarrage (`install/sql.sql` si tu préfères les importer toi-même).
2. Ajoute l'objet `pop_computer` à ton inventaire (seulement si `Config.Placeable.Enabled = true`) :
   - ox_inventory : `install/items_ox.lua` dans `ox_inventory/data/items.lua`
   - QBCore / Qbox : `install/items_qb.lua` dans `qb-core/shared/items.lua`
   - ESX : importe `install/items_esx.sql`
   - Image : copie `install/images/pop_computer.png` dans le dossier d'images de ton inventaire.
3. Choisis `Config.Locale` dans `config.lua` puis redémarre le serveur.

Le nom de l'objet doit rester égal à `Config.Placeable.Item` (`pop_computer`). Les admins peuvent poser un ordinateur sans objet avec `/pop_computer_place`.
