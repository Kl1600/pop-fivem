# Travaux en cours

Une ligne par script en cours de modification : `pop_xxx : Chef N (tâche)`.
Ajouter sa ligne avant de commencer, la retirer quand c'est fini.
Répartition de l'audit (`docs/audit.md`) : démarrage au GO du client.

- pop.cfg, .github/, CLAUDE.md, docs/coordination-chefs.md : Chef 1 (coordination)
- pop_mechanic (nouveau), pop_impound (nouveau) : Chef 4 (scripts indispensables). pop_hud 5 langues en pause.
- pop_territories : Chef 3 (5 langues + tous serveurs)
- Hors travaux : pop_police et pop_prison (mis de côté par le client, confirmé le 25/11). pop_police80 supprimé (copie de pop_police, demande du client). pop_grandtheftauto (vol de véhicule) supprimé (demande du client) : ne pas le recréer.
- Plus tard (décision du client) : système bancaire complet (pop_bank + chéquier pop_inventory au même comptoir). Ne pas y toucher pour l'instant.
- Pour le Chef 1 (gabarit, signalé par le Chef 2) : 1) le bridge détecte l'inventaire au démarrage ; dans `[pop]`, un script qui paie via `Bridge.*Money(src, 'cash')` doit déclarer `dependency 'pop_inventory'` (sinon l'argent ESX est débité si pop_inventory démarre après). 2) `templates/pop_base/README.md` (« Contrat de pop_inventory ») cite des exports GetItemCount/AddItem/Search… que pop_inventory n'a pas ; le bridge utilise bien getItemCount/addItem/removeItem/getInventory.
- pop_vehicleshop (nouveau) : Chef 2 (scripts indispensables). pop_passport 5 langues en pause.
- pop_ems : Chef 1 (en cours : client + NUI écrits, serveur en cours d'écriture ; à faire ensuite : passe immersion = soins via ox_target, bipeur, silhouette du corps, brancard/portes/sirène ; puis audit, aperçu, push)
