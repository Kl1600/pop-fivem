# Travaux en cours

Une ligne par script en cours de modification : `pop_xxx : Chef N (tâche)`.
Ajouter sa ligne avant de commencer, la retirer quand c'est fini.
Répartition de l'audit (`docs/audit.md`) : démarrage au GO du client.

- pop.cfg, .github/, CLAUDE.md, docs/coordination-chefs.md : Chef 1 (coordination)
- pop_bikerental : Chef 4 (5 langues + tous serveurs).
- Pour le Chef 1 (gabarit, signalé par le Chef 4) : 1) bridge/server.lua devrait redétecter l'inventaire sur onResourceStart (fait localement dans pop_fuel en attendant) ; 2) ajouter un retrait d'objet par métadonnée (Bridge.RemoveItem avec meta) pour les clés de véhicule. pop_bank exclu du chantier pour l'instant (système bancaire « plus tard »). pop_mechanic et pop_impound publiés le 29/11.
- Pour le Chef 2 (pop_inventory) : déclarer les 5 objets de pop_mechanic (mechanic_repairkit, mechanic_bodyparts, mechanic_tyre, mechanic_tank, mechanic_battery). Définitions prêtes dans resources/[pop]/pop_mechanic/install/items_pop.lua, images dans install/images/.
- pop_dealing : Chef 3 (5 langues + tous serveurs)
- Hors travaux : pop_police et pop_prison (mis de côté par le client, confirmé le 25/11). pop_police80 supprimé (copie de pop_police, demande du client). pop_grandtheftauto (vol de véhicule) supprimé (demande du client) : ne pas le recréer.
- Plus tard (décision du client) : système bancaire complet (pop_bank + chéquier pop_inventory au même comptoir). Ne pas y toucher pour l'instant.
- Pour le Chef 1 (gabarit, signalé par le Chef 2) : 1) le bridge détecte l'inventaire au démarrage ; dans `[pop]`, un script qui paie via `Bridge.*Money(src, 'cash')` doit déclarer `dependency 'pop_inventory'` (sinon l'argent ESX est débité si pop_inventory démarre après). 2) `templates/pop_base/README.md` (« Contrat de pop_inventory ») cite des exports GetItemCount/AddItem/Search… que pop_inventory n'a pas ; le bridge utilise bien getItemCount/addItem/removeItem/getInventory.
- pop_passport (5 langues) : Chef 2, en pause (travail sur la branche chef2/passport-wip).
- pop_ems : Chef 1, fini (immersion + audit corrigé), à tester en jeu par le client.
