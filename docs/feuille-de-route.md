# Feuille de route : finir la base POP (décidée le 19/12/2026)

Décisions du client :
- La liste des UI (pop_showcase, touche F1) reste telle quelle : elle sert aux recruteurs. On n'y touche plus sauf demande.
- La base se finit **dans la DA d'origine** (couleurs et style d'origine de chaque script, pas les DA des concepts F1).
- Police et banque : on les reprend.
- **Style des nouvelles UI : « liquid glass »** (19/12) : verre clair avec reflets (dégradé blanc léger + teinte sombre ~60 %), bord blanc 22 %, liseré lumineux en haut, coins 22 px, champs 14 px, boutons en pilule, police Outfit et bleu #5695C8 du créateur de personnage. En jeu, `backdrop-filter` ne floute pas le monde derrière la NUI : le verre tient par sa teinte. Chaque nouvelle UI passe d'abord par le canvas Claude Design « POP Base · UI ».
  Appliqué le 19/12 à toutes les UI de la base par une feuille `glass.css` par script (copie de `templates/pop_base/web/kit/glass.css` + sélecteurs du script), chargée en dernier : créateur, notifications, inventaire, mort, HUD, EMS, mécano, fourrière, concession, vêtements, Benny's, carburant, examen médical, admin, management, crew, emotes, garage entreprise, portes, deal, territoires, prompts 3D, police, intérim, chat (dans chat_theme.css), carnet. Pas touchés : carte d'identité et passeport (documents dessinés), éditeurs d'affiches et de tableaux, écran de chargement, POP Tab (appli compilée), pop_showcase (liste pour les recruteurs).
- Les tests en jeu se feront **tous d'un coup à la fin** : chaque étape doit être lintée et relue avant d'être poussée.

## Étape 1 : chaque script marche sans erreur
Vérification statique faite le 19/12 sur les 42 ressources POP :
- Syntaxe Lua (`luac5.4 -p`) et JS (`node --check`) : 0 erreur. `luacheck templates` : 0/0.
- luacheck sur `[pop]` : aucune erreur, seulement des espaces en fin de ligne et des variables inutilisées.
- Vérification des liens entre fichiers (manifest, langues, callbacks NUI, événements) : voici les vrais problèmes trouvés.

| Script | Problème | Effet en jeu |
|---|---|---|
| pop_inventory | « Changer le torse » envoie `pop_inventory:client:changeTorse`, que personne n'écoute | Bouton sans effet |
| pop_inventory | Le serveur envoie `updateGroundDrops`, `syncTime`, `startMoveContainer` sans écouteur côté client | Objets au sol (vue admin), heure, déplacement de conteneur : sans effet |
| pop_inventory | Le panneau admin appelle `adminOpenPlayers`, `adminSetTime`, `adminFreezeTime` sans callback Lua | Boutons admin sans effet (l'heure est gérée par pop_admin) |
| pop_inventory | Kit de réparation : `pop_interacts:client:repairVehicle` (script absent) | Objet sans effet |
| pop_inventory | `pop_hud:client:showDamageChecklist` non écouté par pop_hud | Liste des dégâts absente |
| pop_inventory | Bloc-notes, imprimante, document : scripts `lkrp_notepad` et `mt_printers` absents | Objets sans effet |
| pop_inventory | `phone:toggleOpen` (téléphone absent), `CallRadioDefault` (non écouté) | Objet téléphone sans effet |
| pop_management | Callbacks NUI `notify` et `recruitEmployee` absents ; `html/*.svg` dans le manifest sans fichier | Recrutement et messages du panneau sans effet ; avertissement au démarrage |

**Fait le 19/12** :
- pop_inventory : heure, météo et « Joueurs » du panneau admin passent par pop_admin (repli sur l'inventaire sans pop_admin) ; kit de réparation rebranché ; téléphone → appli Téléphone de POP Tab si lb-phone absent ; code mort retiré (diffusion des objets au sol, déplacement de conteneur). « Changer le torse » et la liste des dégâts marchaient déjà (gérés par la page et par ox_target).
- Nouveau **pop_notepad** : carnet (écrire, arracher la page), imprimante (copies, 1 feuille par copie), lecture des documents. 5 langues, tous serveurs.
- pop_management : recrutement par ID et messages du panneau branchés ; contrat de travail imprimé via pop_notepad (le serveur vérifie le grade patron) ; `html/*.svg` retiré du manifest.

## Étape 2 : finir les 15 scripts (5 langues + tous serveurs)
pop_admin, pop_affiche, pop_bank, pop_boards, pop_charcreator, pop_clothes, pop_computer, pop_dealing (en cours), pop_death, pop_interim, pop_inventory, pop_livraison, pop_loading, pop_management, pop_medexam, pop_passport, pop_police. Méthode : `docs/standard-international.md`.

## Étape 3 : scripts qui manquent
1. **Police** : reprendre pop_police au gabarit (menottes et fouille déjà dans pop_inventory), puis prison.
2. **Banque** : distributeurs, virements, comptes, chéquier (pop_bank + pop_inventory).
3. **Téléphone** : décider entre l'appli de POP Tab et un `pop_phone`.
4. **Permis** (auto-école), **logs Discord**, **météo et heure automatiques**.
5. Ensuite : logements, braquages, liste des joueurs.

### Police : fait le 19/12 (pop_police/actions)
ALT + clic sur un joueur (police) : vérifier l'identité, amende (montants dans Config.Fines, payée en banque sinon due, table pop_police_fines), prison (menotté requis, Bolingbroke, temps qui ne passe qu'en ligne, travaux qui réduisent la peine, sortie de zone = retour dans la cour, table pop_police_jail, /unjail ID pour l'admin), éthylotest (statebag « alcohol »). Objets : F9 ou /police_objets (cône, barrière, herse avec aperçu, molette pour tourner), ramassés par ALT + clic. Menotter, fouiller, escorter, véhicule : déjà dans pop_inventory. Textes en français seulement pour l'instant (passage 5 langues avec l'étape 2).

Application **Police** de POP Tab (19/12, `pop_police/actions/tablet.lua` + `html/mdt/`) : enregistrée par l'API `RegisterApp` (réservée aux métiers de `Config.LawJobs`, installée d'office). Accueil (agents, dossiers de la semaine, amendes impayées, détenus), Citoyens (recherche, dossier : identité, véhicules, prison en cours, casier, ajout au casier depuis le code pénal avec peine et note, amendes, notes), Véhicules (plaque → propriétaire → dossier), Amendes (toutes / impayées), Code pénal. Tables `pop_police_records` (archivées, jamais supprimées) et `pop_police_notes`. Les identifiants ne sortent jamais du serveur (refs opaques). Le dispatch reste sur F10 pour l'instant ; la spec complète du MDT est dans `docs/pop_tablet/specs/03-police.md`.

### Fait le 19-20/12 (en ligne, lint et rendu navigateur vérifiés, PAS encore testé en jeu)
- **pop_pause** : menu pause maison (Échap / P), le menu de GTA ne s'ouvre plus. Accueil en tuiles (inspiration Unity RP, bleu POP) : carte (radar du jeu dans la tuile, correction `Config.MapFix` mesurée sur capture), logo POP, paramètres (HUD, mini-carte, cinéma, flou ; graphismes / touches = écran de GTA, aucun script ne peut les changer), statistiques, aide, communauté, signaler un bug (convar `pop_pause_webhook`), quitter. Carte en grand : GPS, zoom, déplacement borné.
- **pop_dialog**, **pop_skillcheck** : vraies UI du concept « kit menthe » du showcase, exports `Open` / `AddPed` et `Start`.
- **pop_garage** : vraie UI du concept garage ; sortir, ranger, récupérer un véhicule introuvable ; ESX / QBCore / Qbox.
- **pop_barber** : concept barbier au style POP ; aperçu en direct, couleurs, intensité, avant / après, panier ; barbiers retirés de pop_clothes.
- **pop_admin** : affichage Petit (liste) ou Grand (panneau souris) ; gestion des rôles (hiérarchie, permissions, membres) dans les deux ; permissions vérifiées côté serveur ; identifiants admin sortis du dépôt (convar `pop_admin_owners`).
- **pop_tablet** : un seul widget, grille 5 colonnes, applis secondaires coupées par `Config.Apps`. Appli Police : en-tête du service, accueil 3 colonnes, annonces, agents, mandats, code pénal en cartes.

### Fait le 20/12 (en ligne, lint et rendu navigateur vérifiés, PAS encore testé en jeu)
- **pop_ems v2** : brancard, fauteuil, sac médical, radio EMS (pma-voice), pharmacie, housse mortuaire et morgue, menu patron (pop_management), panneau de soins avec silhouette et moniteur. pop_death : export `forceRespawn`.
- **pop_police MDT v2** (appli Police de la tablette) : dispatch (appels, `/911`, agents en service, GPS), rapports (brouillons, archives, versions, 3 500 caractères max), preuves avec chaîne de garde, caméras. F10 et ALT + clic passés au Bridge, 5 langues, failles du F10 corrigées.
- **pop_admin v2** : tableau de bord, reports (`/report`), sanctions (avertir, expulser, bannir, historique, lever), téléportations partagées, logs Discord, en Petit et en Grand.
- **pop_bank v2** : virements (ID, numéro, hors ligne, entreprise), historique, compte entreprise, chèques intégrés (compatibles v1, checksystem reste en place), distributeurs, 7 agences.
- **pop_license** : auto-école (code en QCM, examen voiture / moto / poids lourd), carte de permis, retrait par la police (`/permis`). `Config.ImportQB = false` par défaut.
- **pop_logs** : logs Discord centralisés (webhooks par convar `pop_logs_webhook_*`), chat, morts, connexions, export pour les autres scripts.
- **pop_phone** : téléphone type iPhone (verrouillage, accueil, appels, messages, contacts, appareil photo, photos, banque, services, réglages), numéros communs avec la tablette.
- **pop_computer** : ordinateur type macOS (Dock, fenêtres, Fichiers, Éditeur, Notes, Navigateur, Mail, Gestion, Calculatrice, Réglages), posable en jeu.
- **pop_admin** en 5 langues (RTL arabe). **pop_chat** : `/me` et `/staff` envoyés à pop_logs. **pop_computer** : fichiers d'installation de l'objet.
- **5 langues + tous frameworks** : affiche, boards, charcreator, clothes, dealing, death, interim, inventory, livraison, loading, management, medexam, passport, police, bank, computer.

### Fait le 20/12 après-midi : carte rangée (pop_blips)
- Nouveau script **pop_blips** : une catégorie par service, un style commun, une légende propre sur la grande carte, aucun doublon. `Bridge.AddBlip` ajouté au gabarit et recopié dans les scripts.
- pop_management n'affiche plus que les entreprises et administrations (85 blips avant, 19 après) : banques, stations-service, vêtements, barbiers, tatoueurs, LTD, intérim et PDM sont affichés par leur propre script.
- Corrigés : Binco hors carte (y = -10523), Pearl's posé sur le Lucky Plucker, codes couleur GTA dans les noms. Garages de service visibles seulement par leur métier. Supérettes (24/7, LTD, Robs Liquor) ajoutées.

- **pop_lockpick** : crochetage de véhicules (ALT + clic, mini-jeu pop_skillcheck, casse, alarme, alerte police) et de portes pop_doorlock (`Lockpick = true`), démarrage à chaud (touche Y). Validation serveur avec jeton.
- **pop_admin** passé au Bridge (tous frameworks). **pop_management** sur QBCore / Qbox, boucle infinie de l'argent de société corrigée sur ESX.

### Reste à faire
2. pop_license : parcours autoroute du poids lourd et coordonnées de l'auto-école à vérifier.
3. Canevas Claude Design : ajouter les nouvelles UI.
4. Brancher skillcheck / dialog sur le crochetage, le vol de véhicule et les PNJ.
6. Test complet en jeu, puis corrections.

## Étape 4 : EMS
Améliorer les UI et l'immersion du métier EMS, dans sa DA d'origine (pop_ems v1.1.0 a déjà le pager et le diagnostic refaits).

## Étape 5 : test complet en jeu
Redémarrage du serveur, test de chaque script, liste des bugs, corrections.
