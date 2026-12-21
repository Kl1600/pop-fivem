# pop_iceskate

## Français

Patinoire : location de patins au comptoir, puis glisse sur la glace avec une vraie inertie (poussées, virages en carre, freinage, saut, chutes). Écrit pour **AllSide (base Unbbound)**, avec repli automatique sur le bridge POP pour tout autre serveur.

### Installation en 3 étapes
1. Mets le dossier `pop_iceskate` dans tes ressources.
2. Ajoute `ensure pop_iceskate` dans ton server.cfg, **après** `ensure unbbound` (ou après ton framework).
3. La patinoire est réglée sur la map de Noël Olentrix de Mirror Park (ressources `olentrix_mpc_*`, à lancer aussi). Pour une autre patinoire, change `Config.Rinks` (mets `Config.Debug = true` pour voir la zone en jeu).

Pas de base de données, pas d'objet à déclarer.

### Fonctionnement
1. Au comptoir : **Louer 15 min / 30 min / 1 h** (`Config.Durations`). Le serveur vérifie l'argent, une confirmation affiche le prix, puis tu laces tes patins (3,5 s, annulable). Location + caution prélevées.
2. Sur la glace (zone de la patinoire) la glisse s'active toute seule, et s'arrête quand tu sors de la zone.
3. Au comptoir : **Rendre les patins** avant la fin du temps. Caution remboursée. Rappels à 5 min et 1 min (`Config.TimeWarnings`) ; temps écoulé = patins repris, caution perdue.
4. Si tu t'éloignes trop avec les patins (`Config.AutoReturnDistance`), la caution est perdue.

### Touches
| Touche | Action |
|---|---|
| Avancer (Z/W) | pousser (une foulée à la fois) ; le patineur suit la caméra |
| Reculer (S) | freiner |
| Gauche / droite (Q/A, D) | tourner en carre |
| Saut (Espace) | petit saut, l'élan est gardé |

Percuter un obstacle au-dessus de `Config.Skate.CrashSpeed` fait chuter.

### Compatibilité Unbbound (AllSide)
Si la ressource `unbbound` tourne (et `Config.Unbbound = true`) :
| Unbbound | Utilisation |
|---|---|
| `addInteractionPoint` | comptoir avec PNJ et deux choix (molette) |
| `Notify` | notifications |
| `showKeyHints` / `hideKeyHints` | barre de touches pendant la glisse |
| `registerVariableCategory` / `registerVariable` / `getVariable` | prix de chaque durée et caution modifiables en direct depuis le panel (catégorie « Patinoire ») |
| `log` | location, retour et caution perdue (catégorie ECONOMY) |
| `listenHook('deathscreen:dead')` | arrêt immédiat de la glisse |
| state bag `cuffed` | pas de location ni de glisse menotté |

Sans Unbbound : `Bridge.Target` (ox_target, qb-target ou touche E), `Bridge.Notify`, texte d'aide GTA, prix de `config.lua`.

### Sécurité
Le client n'envoie que l'index de la patinoire et celui de la durée. Le serveur vérifie la distance au comptoir, l'état (menotté, mort), l'argent, et calcule lui-même prix et caution. Anti-spam de 1,5 s par joueur. La caution est remboursée seulement si le serveur connaît la location.

### Évènements
| Nom | Sens | Rôle |
|---|---|---|
| callback `pop_iceskate:canRent` (index, durée) | client vers serveur | vérifie avant de lacer : ok, raison, prix, caution, minutes |
| `pop_iceskate:server:rent` (index, durée) | client vers serveur | paiement et pose des patins |
| `pop_iceskate:server:return` (index) | client vers serveur | retour et remboursement |
| `pop_iceskate:client:notify` (msg, type) | serveur vers client | notification |
| `pop_iceskate:client:forceStop` | serveur vers client | coupe la glisse |
| state bag joueur `pop_iceskate` | serveur vers tous | index de la patinoire louée, ou nil |

### À valider en jeu
- Les animations de `Config.Anims` sont des animations GTA de base : foulée pied gauche / pied droit en alternance (`move_ballistic`), reprises du script « Skates » de ZenMaster. Une animation absente est ignorée sans erreur.
- Modèle du patin : `stream/s_prop_hdphones_1.ydr`, issu du script « Skates » de ZenMaster (2024). Il remplace l'accessoire de cinématique `s_prop_hdphones_1` et se fixe sur les os IK des pieds (65245 / 35502). Avant une mise en production, obtenir l'accord de l'auteur pour réutiliser ce modèle.
- La glisse règle la vitesse du ped chaque image : vérifier que l'anticheat Unbbound (noclip / sol) ne la détecte pas. Vitesse max par défaut : 9 m/s.

## English

Ice rink: rent skates at the counter, then glide with real momentum (strides, carving turns, braking, jump, falls). Built for **AllSide (Unbbound base)**, with automatic fallback to the POP bridge on any other server.

### Install in 3 steps
1. Drop the `pop_iceskate` folder into your resources.
2. Add `ensure pop_iceskate` to server.cfg, **after** `ensure unbbound` (or your framework).
3. Place your rink: replace the example coordinates in `Config.Rinks` (`Config.Debug = true` draws the zone in game).

No database, no item to declare.

### Controls
Forward: push (follows the camera). Back: brake. Left/right: carve. Jump: small hop, momentum kept. Hitting something above `Config.Skate.CrashSpeed` makes you fall.

### Unbbound
When `unbbound` runs: interaction point with ped, Notify, key hints, live price and deposit from the panel, logs, death hook, cuffed state. Otherwise: POP bridge (ox_target / qb-target / E key, framework notifications, config prices).

### Security
The client only sends the rink index. The server checks counter distance, state, money, and computes price and deposit itself. 1.5 s anti-spam per player.
