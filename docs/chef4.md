# Notes Chef 4 — Lot 4 (véhicules, banque et divers)

## Fait
- pop_bank (choix du client) : un chèque encaissé arrive sur le compte ESX `bank` du bénéficiaire. Le chèque perso débite le compte `bank` de l'émetteur (solde vérifié côté serveur, en ligne ou hors ligne via la base). Chèque d'entreprise ou à l'ordre d'une entreprise : coffre entreprise, comme avant. Remboursement de l'émetteur si le crédit échoue.
- pop_vehiclepersistence : données client comparées à l'entité serveur (netId, modèle, plaque, position serveur), export `Forget(plate)` / `IsTracked(plate)`, connexion ≠ interaction, apparition à proximité (250 m), plus de doublon à la déconnexion, vehicleSpawned/despawnFailed contrôlés, décor fFuel déclaré.
- pop_enterprisegarage : rangement contrôlé (netId, plaque, modèle, 8 m, état out, une seule fois), Forget + clés reprises, véhicule détruit/disparu récupérable, plaques uniques.
- pop_kilometrage : valeur comparée à la base (hausse, 10 km max par envoi), requestMileage limité à 1/s.
- pop_boards : propriétaire enregistré, 5 tableaux max par joueur, distance 30 m, déplacement/suppression réservés au propriétaire ou aux admins, images limitées (dessin ou fichier du script, 10 Mo), délais anti-spam, DUI détruit au-delà de 60 m. pop_affiche : liens http(s) seulement, distance, délai 2 s, champs filtrés, DUI libéré à distance.
- pop_v3dui (envoi NUI toutes les 30 ms), pop_medexam (affichage limité, job `ambulance` au lieu de `youtool`), pop_hud (caché tant que le perso n'est pas chargé, vie juste pour un ped femme, pma-voice configuré une fois, callback closeChecklist), pop_notify (HTML filtré : span/br/b/strong/i/em), pop_doorlock (pcall, pop_notify), pop_chat (/me limité à 2 s, nom RP), manifests en cerulean + lua54.
- pop_emotes : plus d'objet réseau créé à chaque emote (fuite), .ytyp des props custom chargés, emote partagée relayée par son nom seulement (demande préalable, 10 m), seul le partenaire peut arrêter l'emote, deuxième prop corrigé.
- pop_bennys : prix recalculé côté serveur (items), distance au Benny's vérifiée, `/bennys` réservé aux admins (ACE `pop.admin`), texte de plaque non modifiable (style seulement), `lua54`.


## Gabarit POP (restructuration) — terminé le 22/11
Les 13 scripts du lot sont au gabarit (luacheck 0/0 sur 141 fichiers, luac5.4 et node --check OK). pop_notify et pop_bank : faits par le Chef 1. vg_engine gardé (partagé avec ox_target, tiers).
- pop_doorlock : gabarit complet (client/doors, builder ; server/common, doors, builder), callbacks ESX → Callback, textes dans locales/fr.lua, README réécrit.
- pop_affiche : gabarit complet (client/panels, editor, placement ; server/common, database, affiches), réglages VIP dans config.lua.
- pop_boards : gabarit complet (client/panels, editor, placement, sync ; server/common, database, boards, sync), lib.callback → Callback, ox_lib retiré.
- pop_emotes : gabarit (client/ aplati en emote, menu, events, crouch, favorites, radio_anim ; config, locales), évènements emotes:* renommés pop_emotes:*, aucune emote supprimée (en plus des 3 déjà retirées avec accord).
- pop_medexam : gabarit complet (client/injuries+exam, server/main, locales), options ox_target renommées pop_medexam_examine / pop_medexam_treat.
- pop_bennys : gabarit complet (client/vehicle, camera, menu, preview, zone ; server/payment, admin), paiement via Bridge.GetItemCount/RemoveItem, admin via Bridge.IsAdmin.
- pop_enterprisegarage : gabarit complet (client/main+zones, server/common+fleet+garage), notifications via pop_notify (avant : ESX), ESX.Game gardé en direct.
- pop_kilometrage : gabarit (config, client/main.lua, server/main.lua, README), export GetMileage inchangé.
- pop_vehiclepersistence : gabarit complet, client.lua (982 l.) découpé en client/props.lua, main.lua, debug_hud.lua, notify.lua ; server/ en common, keys, storage, spatial, events. Notifications via pop_notify (avant : ox_lib). Exports inchangés.
- pop_hud : gabarit complet (client/status.lua, client/minimap.lua), chargement du perso via Bridge.OnPlayerLoaded, exports inchangés.
- pop_chat : gabarit complet (bridge, config, locales, client/server, README), nom RP via Bridge.GetName.
- pop_speedometer : gabarit (config.lua, client/main.lua, README), sans bridge comme pop_notify.
- pop_v3dui : gabarit (config.lua, client/main.lua, README), exports Create/Remove/Update/UpdateCoords/ClearAll inchangés.

## Chantier 5 langues + tous serveurs
- pop_voice_ui (29/11) : 5 langues (titre, sous-titre, aide de /voice-ui), RTL (barre depuis la droite), README en+fr, version 1.0.0. Liste du Chef 4 terminée, sauf pop_bank (exclu : système bancaire « plus tard », décision client attendue).
- pop_bikerental (29/11) : 5 langues, plus d'ESX ni d'ox_lib (natives FiveM pour le véhicule loué), ox_target facultatif (repli Bridge.Target), inventaire redétecté au démarrage, bridge à jour, README en+fr, version 1.0.0. Pas de NUI.
- pop_fuel (29/11) : 5 langues (écran de la pompe, RTL), dépendance obligatoire pop_inventory retirée (inventaire redétecté au démarrage d'une ressource), bridge à jour, README en+fr, version 1.0.0. Exports GetFuel/SetFuel et prix serveur inchangés.
- pop_doorlock (29/11) : 5 langues (Doorbuilder complet, options de ciblage, notifications), RTL, ox_target facultatif (repli Bridge.Target), admin via Bridge.IsAdmin (l'ancien test ESX ne marchait pas), clés via Bridge (pop_inventory sous pcall), install/ (objet cle + image), README en+fr, version 1.0.0. Options renommées pop_doorlock_lock/unlock. Limite : clés de groupe impossibles sur ESX sans inventaire à métadonnées.
- pop_emotes (29/11) : 5 langues (menu F5 : titre, recherche, catégories, bouton d'arrêt, messages), RTL, noms des emotes non traduits (données), aucune emote supprimée, repli Config.Languages gardé pour le chargement, bridge à jour, README en+fr, version 1.0.0.
- pop_bennys (29/11) : 5 langues (tout le menu NUI, RTL : menu à gauche en arabe), pop_inventory et pop_v3dui facultatifs (repli : nom depuis config, aide native), install/ (objets + 9 images), README en+fr, version 1.0.0. Textes français identiques à avant. Sécurité inchangée.
- pop_enterprisegarage (29/11) : 5 langues (menu NUI, RTL), plus aucun appel ESX (natives FiveM pour spawn/propriétés/suppression), clés via Bridge (Config.KeyItem, removeItemById pop_inventory gardé sous pcall), pop_vehiclepersistence facultatif, install/sql.sql, README en+fr, version 1.0.0. Pour le Chef 1 : ajouter au bridge un retrait d'objet par métadonnée.
- pop_vehiclepersistence (29/11) : 5 langues (debug et HUD admin /showvehicles), pop_inventory facultatif pour les clés (sans lui : tout véhicule conduit est sauvegardé, comme UseTabInventory = false), install/sql.sql, bridge à jour, README en+fr, version 1.0.0. Fonctionnement inchangé avec pop_inventory.
- pop_kilometrage (29/11) : 5 langues (kit commun, aucun texte affiché), install/sql.sql, bridge à jour, README en+fr, version 1.0.0.
- pop_speedometer (29/11) : 5 langues (unités), RTL sur la ligne du kilométrage, pop_kilometrage devenu facultatif (ligne masquée s'il est absent), README en+fr, version 1.0.0.
- pop_chat (29/11) : 5 langues (suggestions /me et /staff, préfixe staff), chaque ligne du chat suit son sens d'écriture, bridge à jour, README en+fr, version 1.0.0. Pas de NUI propre (thème CSS du chat FiveM).
- pop_notify (29/11) : 5 langues (titre par défaut de la checklist), RTL (texte à droite, icône à droite), client.lua déplacé en client/main.lua, README en+fr, version 1.0.0. Export ShowNotify et évènements inchangés (66 scripts). Les textes des notifications viennent des scripts appelants.
- pop_hud (29/11) : 5 langues, langue envoyée à la NUI, bandeau admin en RTL (le HUD reste collé à la mini-carte), faim/soif ESX (esx_status), QBCore/Qbox (métadonnées) et standalone (exports) isolés dans client/framework.lua, README en+fr, version 1.0.0. Heure en 21h07 (fr) et 21:07 (autres langues).
- pop_v3dui (25/11) : locales fr/en/es/de/ar (kit commun + icon_alt), langue envoyée à la NUI au démarrage, RTL (touche à droite), README en+fr, version 1.0.0. Pas de bridge, SQL ni objets (script d'affichage). Les textes des prompts viennent des scripts appelants. luacheck : seul le W131 « L non utilisé » du modèle shared/locale.lua.

## Scripts indispensables
- pop_impound 1.0.0 (29/11) : nouveau (5 langues, tous frameworks, table SQL créée au démarrage). Mise en fourrière sur place ou par dépanneuse (flatbed) via ox_target avec gestes, avis de fourrière papier au propriétaire, guichet avec PNJ, registre en carte latérale, reçu papier, véhicule rendu sur une place réservée. Prime du dépanneur payée seulement à la sortie (anti-abus). Anti-duplication (verrou de plaque, vérification du monde avant et après paiement, remboursement). Audit fait et corrigé. pop_vehiclepersistence : exports Forget(plate, keepEntity, keepRow), GetVehicle, Restore (rétrocompatibles). À vérifier en jeu : coordonnées de la fourrière de Davis, PNJ, places de sortie, positions des objets. Décision client en attente : garder ou non la récupération des véhicules « perdus » (Config.Prices.Lost, Config.LostDelay).
- pop_mechanic 1.0.0 (29/11) : nouveau, construit au standard (5 langues, tous frameworks, install/ avec objets et images, README en+fr). Tout par ox_target (Bridge.Target, repli touche E), gestes avec objet en main, tablette de diagnostic (silhouette du véhicule), facture papier chez le client (espèces/carte/refuser), 25 % au mécano et le reste à la société. Aucune table SQL, aucune dépendance obligatoire. Audit fait et corrigé. À vérifier en jeu : coordonnées des garages (LS Customs Burton, Hayes Autos), positions des objets en main, 5 objets à déclarer dans pop_inventory (install/items_pop.lua, Chef 2).

## Bugs connus / risques
- Persistance : véhicules non réseau (sans netId) plus sauvegardés. Comparaison du modèle modulo 2^32 à confirmer en jeu.
- pop_boards : les anciens tableaux n'ont pas de propriétaire (seuls les admins peuvent les déplacer). Peindre reste ouvert à tous (d'origine).
- pop_medexam : si le job médical s'appelle vraiment `youtool`, le remettre dans config.lua.
- Benny's : la peinture reste gratuite (d'origine). Un menu de triche peut toujours modifier un véhicule hors Benny's.

## pop_emotes — poids (décision du client en attente pour le reste)
Total 121 Mo (stream : props 63 Mo, emotes custom 58 Mo).

Par pack :
| Pack | Poids |
|---|---|
| Custom Emotes / Vision (danses de boîte de nuit, breakdance) | 39,7 Mo |
| Props / Crowded1337 (sac à main) | 23,2 Mo |
| Props / PataMods (nourriture de Noël, gâteaux) | 13,4 Mo |
| Custom Emotes / BoringNeptune (danses) | 10,8 Mo |
| Props / KayKayMods (peluches) | 7,3 Mo |
| Props / Brummiee | 6,1 Mo |
| Custom Emotes / Alpha | 5,2 Mo |
| Props / TayMcKenzieNZ | 4,0 Mo |
| Tous les autres packs | < 2,5 Mo chacun |

Fichiers les plus lourds :
| Fichier | Poids | Utilisé par |
|---|---|---|
| Vision/…crowddance_facedj@.ycd | 12,9 Mo | 6 emotes |
| BoringNeptune/dancing_wave_part_one@anim.ycd | 8,4 Mo | 15 emotes |
| Crowded1337/lambert1_normal.dds | 8,0 Mo | aucune (fichier .dds : non chargé par FiveM, poids mort) |
| Crowded1337/lambert1_albedo.dds | 8,0 Mo | aucune (idem) |
| Crowded1337/prop_amb_handbag_01.ydr | 7,2 Mo | 3 emotes |
| Vision/…crowddance_single_props@.ycd | 6,3 Mo | 5 emotes |
| Vision/…crowddance_groups@groupd@.ycd | 4,0 Mo | 1 emote |
| PataMods/pata_christmasfood6.ydr | 3,1 Mo | 1 emote |
| KayKayMods/gremlin_plush.ydr | 3,1 Mo | 1 emote |
| Vision/divined@breakdances@new.ycd | 2,9 Mo | 15 emotes |
| Vision/divined@brdancesv2@new.ycd | 2,3 Mo | 12 emotes |
| Vision/divined@dances@new.ycd | 2,0 Mo | 13 emotes |
| PataMods/pata_cake.ydr | 2,0 Mo | 2 emotes |

**Fait (accord du client) : les deux .dds (16 Mo) sont supprimés, ainsi que 3 emotes lourdes (≈10 Mo) : `danceclubj` (Dance Club 10, groupd), `xmascc` (cupcake, pata_christmasfood6), `teddy2` (peluche Gremlin).** Total gagné ≈ 26 Mo.
