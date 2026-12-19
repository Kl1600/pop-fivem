# pop_showcase : vitrine des interfaces POP (F1)

Menu réservé aux admins qui présente toutes les interfaces POP en jeu, pour une démo, une vidéo ou des captures.

- **En production** : la vraie NUI de chaque script (pop_ems, pop_mechanic, pop_impound, pop_vehicleshop), chargée telle quelle et pilotée avec des données de démo. Les scripts ne sont pas modifiés. Bouton FR / EN / AR pour montrer les langues et le sens de droite à gauche.
- **Concepts DA** : 5 écrans propres à la vitrine, chacun avec sa direction artistique (inventaire « Atelier », menu pause « Néon », barbier « Noir et rouge », HUD « Signal », interaction et formulaire « Acide »).

## Installation
1. Copier le dossier dans `resources/[pop]/`.
2. `server.cfg` :
   ```
   ensure pop_showcase
   add_ace group.admin pop.showcase allow
   ```
3. En jeu : **F1** (modifiable dans Paramètres > Raccourcis > FiveM), ou la commande `/pop_showcase`.

Serveur de test sans droits configurés : `Config.AdminOnly = false` dans `config.lua`.

## Touches
| Où | Touche | Action |
|---|---|---|
| Menu | ↑ ↓ | choisir un écran |
| Menu | Entrée | afficher l’écran |
| Menu | Tab | En production / Concepts DA |
| Menu | Échap | fermer |
| Écran | Échap ou Retour arrière | revenir au menu |
| Écran | R | rejouer la démo |
| Écran | L | changer de langue (production) |
| Écran | I | interagir avec l’écran (tablette, concession, concepts) |
| Écran | H | masquer le dock, pour des captures propres |

## Fonctionnement
- Le serveur vérifie l’ACE `pop.showcase` avant l’ouverture.
- Les écrans de production sont chargés dans un cadre (`https://cfx-nui-<ressource>/...`) et reçoivent les mêmes messages que dans le vrai script (formats des `SPEC.md`). La langue est lue dans `locales/<langue>.lua` du script, dans un environnement isolé.
- Pendant la démo, le cadre ne reçoit pas la souris sauf en mode « Interagir » : aucun clic n’atteint par erreur un vrai callback.
- Aucun thread permanent : 0,00 ms au repos (à confirmer avec `resmon`).
- Polices embarquées (`web/fonts`, licence OFL) : rien n’est chargé en ligne.

## À vérifier au premier lancement
- Les écrans de production s’affichent dans le cadre (adresse `cfx-nui`).
- La concession affiche le panneau ; les statistiques et le véhicule 3D ne viennent qu’à la vraie concession (le script refuse `select` hors de son catalogue, c’est voulu).
