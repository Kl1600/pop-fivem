# pop_passport

Passeports américain (US) et mexicain (MX) : délivrance et affichage en NUI avec la photo du titulaire.

## Fonctionnement
- Les objets `passport_us` / `passport_mx` déclenchent `pop_passport:display:us|mx` à l'utilisation (pop_inventory : dans sa config ; autre inventaire : `Bridge.RegisterUsableItem`) : le passeport s'affiche (page imprimée US ou MX).
- Les infos (nom, prénom, sexe, date de naissance, expiration, numéro) sont dans les métadonnées de l'objet. La photo n'est pas stockée : on photographie le ped du titulaire (le sien, ou celui du titulaire s'il est connecté et à portée). Sinon, le fond par défaut de la photo reste affiché.
- Fermeture : Échap / Entrée. La boucle Échap côté Lua ne tourne que passeport ouvert.
- Délivrance : par pop_charcreator (`pop_passport:server:issueInternal`, avec ou sans conteneur portefeuille) ou par la commande admin `givepassport`. Validité 10 ans, numéro `A` (US) / `G` (MX) + 8 chiffres.

## Dépendances
ESX, QBCore, Qbox ou standalone (bridge). oxmysql (lu seulement sous ESX : table `users`). Facultatifs : pop_inventory (portefeuille, exports `GiveItem` / `addItemToContainer`, sinon inventaire détecté par le bridge), pop_notify.

Nom, sexe et date de naissance : ESX table `users`, QBCore/Qbox `charinfo`, standalone nom du bridge et sexe du ped (pas de date).

## Fichiers
| Fichier | Rôle |
|---|---|
| `config.lua` | portées de la photo, validité, durée des notifications |
| `locales/*.lua` | textes (fr, en, es, de, ar), aussi ceux de la NUI |
| `client/photo.lua` | recherche du titulaire et photo (`Passport.GetHolderPed`, `Passport.TakeHeadshot`) |
| `client/main.lua` | affichage NUI, boucle Échap, fermeture |
| `server/common.lua` | fonctions partagées (`Passport.*`), délivrance d'un passeport |
| `server/main.lua` | évènements serveur (délivrance interne, titulaire pour la photo) |
| `server/commands.lua` | commande `givepassport` |
| `html/` | interface (images en WebP) |
| `bridge/`, `shared/` | fichiers communs POP (ne pas modifier ici : `templates/pop_base`) |

## Commandes
| Commande | Rôle |
|---|---|
| `givepassport <id> [us/mx]` | ACE `pop.admin` ou groupe admin du framework ; utilisable en console (id obligatoire) |

## Évènements
| Nom | Sens | Rôle |
|---|---|---|
| `pop_passport:display:us` / `pop_passport:display:mx` (itemData) | serveur → client | affiche le passeport (pop_inventory ou objet utilisable du bridge) |
| `pop_passport:server:issueInternal` (targetId, type, containerId?, customData?) | serveur → serveur | délivre un passeport (appelé par pop_charcreator) |
| `pop_passport:server:holder` (reqId, identifier) | client → serveur | demande le server id du titulaire pour la photo |
| `pop_passport:client:holder` (reqId, serverId) | serveur → client | réponse (0 si absent ou trop loin) |

## Relancer
`restart pop_passport`
