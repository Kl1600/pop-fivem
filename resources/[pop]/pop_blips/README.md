# pop_blips

**FR** — Range la carte : une catégorie par service (banques, stations-service, parkings, hôpitaux…), un style commun par catégorie, une légende propre sur la grande carte et aucun blip en double.

- Les scripts POP déclarent leurs blips avec `Bridge.AddBlip(catégorie, coords, nom, style)`. Si pop_blips tourne, il les range ; sinon chaque script affiche ses blips lui-même.
- Un blip n'existe que si le script du service tourne : pas de blip de banque sans pop_bank.
- `config.lua` : styles des catégories, catégories cachées (`Config.Hidden`), taille, ordre de la légende.
- Installation : `ensure pop_blips` dans le `server.cfg`, de préférence avant les autres scripts POP.

Exports client : `exports.pop_blips:add(catégorie, coords, nom, style)` renvoie une clé, `exports.pop_blips:remove(clé)`.

**EN** — Organizes the map: one category per service, one shared style per category, a clean legend on the pause map and no duplicate blips. POP scripts declare their blips with `Bridge.AddBlip(category, coords, label, style)`; without pop_blips each script draws its own blips. Add `ensure pop_blips` to `server.cfg`, ideally before the other POP scripts.
