# SPEC pop_bank v2 : banque complète

Contrat commun des devs **Serveur**, **Client** et **NUI**. Les noms de ce document (fichiers, events, callbacks, clés, colonnes, tables) sont **exacts** : on ne les change pas sans mettre ce fichier à jour.

Références : `docs/standard-international.md`, `docs/gabarit-pop.md`, `templates/pop_base/README.md` (API `Bridge.*`, `Callback.*`, `L`, kit `Pop.*`), `templates/pop_base/web/kit/glass.css` (style « liquid glass », décision du 19/12), `docs/feuille-de-route.md` (Étape 3, point 2).

Version cible : `2.0.0`. Remplace la v1.1.0 (agences ESX + coffres pop_inventory + chèques via `checksystem`).

---

## 1. Description

Banque simple et complète, sur n'importe quel serveur (ESX Legacy et ancien, QBCore, Qbox, standalone), en 5 langues (fr, en, es, de, ar).

1. **Agences** (`Config.Banks`) : un guichet par agence (zone `Bridge.Target`, sinon prompt « [E] »), blip sur la carte. Tout y est disponible.
2. **Distributeurs** : tous les props ATM de GTA (`Config.Atm.Models`) via `Bridge.Target.AddModel`. Geste : insertion de la carte (1,5 s, annulable), puis l'écran. Solde, dépôt, retrait (plafond par opération), 5 dernières opérations. Pas de virement, pas d'entreprise, pas de chèque au distributeur.
3. **Solde, dépôt, retrait** : espèces (`Bridge.GetMoney(src, 'cash')`, objet `cash` avec pop_inventory) vers le compte, et inversement.
4. **Virement** à un joueur, par **ID serveur** (joueur connecté) ou par **numéro de compte** (joueur connecté ou non, ou entreprise). Motif facultatif.
5. **Historique** des opérations en SQL (`pop_bank_transactions`), par pages de 10, pour le compte perso et pour le compte d'entreprise.
6. **Compte d'entreprise** (patron seulement) : solde, verser depuis son compte, retirer vers son compte, historique. Le compte est celui du système société du framework (même source que pop_tablet et pop_ems), sinon un compte interne.
7. **Chèques** (existant gardé, `checksystem` intégré) : écrire un chèque avec un chéquier (`checkbook`, `checkbook_company`), déposer un chèque au guichet. Mêmes règles qu'en v1. Commande d'un chéquier au guichet.
8. **Carte bancaire** (option, `Config.Card.Enabled = false` par défaut) : si activée, le distributeur demande la carte (`creditcard`). Commande de la carte au guichet.
9. **Coffres** (existant gardé) : « Coffre personnel » et « Coffre de l'entreprise » (coffres pop_inventory `bank_personal_<identifier>` / `bank_company_<job>`), seulement si pop_inventory est lancé (voir §10.7).

Hors champ (pas d'option) : prêts, intérêts, codes PIN, comptes partagés, braquages.

### Source de l'argent

| Compte | ESX / QBCore / Qbox | Standalone |
|---|---|---|
| Espèces | `Bridge.GetMoney/AddMoney/RemoveMoney(src, 'cash')` | idem (objet `cash` avec pop_inventory, sinon 0 : dépôt et retrait refusés `cash_unavailable`) |
| Compte perso | `Bridge.*Money(src, 'bank')` (compte `bank` du framework, aucune copie) | colonne `pop_bank_accounts.balance` (compte interne) |
| Compte d'entreprise | adaptateur société (§6.3), sinon compte interne | compte interne `pop_bank_accounts.balance` de `company_<job>` |

`Bank.Mode` (serveur) vaut `'internal'` si `Bridge.Framework == 'standalone'`, sinon `'framework'`. Calculé une fois au démarrage.

---

## 2. Arborescence

```
pop_bank/
  fxmanifest.lua          name 'pop_bank', author 'KL', lua54 'yes', dependency 'oxmysql', version '2.0.0' en dernier
  config.lua              réglages communs POP + réglages du script (section 8)
  locales/fr.lua en.lua es.lua de.lua ar.lua     mêmes clés partout ; ar : _rtl = true
  bridge/client.lua       copie exacte de templates/pop_base
  bridge/server.lua       copie exacte
  shared/locale.lua       copie exacte
  shared/callback.lua     copie exacte
  client/main.lua         blips, zones des agences, modèles ATM, geste de la carte, ouverture / fermeture de session
  client/nui.lua          RegisterNUICallback (section 5), relais vers les callbacks serveur, focus
  client/cheques.lua      utilisation d'un chéquier (pop_inventory et autres inventaires), NUI chèque
  server/common.lua       table Bank = {} : notify, joueurs en ligne, numéros de compte, IsBoss, GetJobs, logs, verrous
  server/database.lua     CREATE TABLE, migrations (section 7), purge de l'historique
  server/accounts.lua     compte perso : solde, crédit, débit, en ligne et hors ligne (SQL framework direct)
  server/company.lua      compte d'entreprise : adaptateurs société + interne
  server/items.lua        objets avec métadonnées : adaptateur pop_inventory et adaptateur générique (Bridge)
  server/bank.lua         sessions, open, deposit, withdraw, transfer, history, entreprise, carte, chéquier, coffres
  server/cheques.lua      écriture et dépôt des chèques
  server/exports.lua      exports publics (section 6)
  web/index.html          kit/pop.css, glass.css, style.css, kit/pop.js, script.js ; #bank et #cheque
  web/glass.css           copie de templates/pop_base/web/kit/glass.css + sélecteurs du script
  web/style.css
  web/script.js
  web/kit/pop.js          copie exacte
  web/kit/pop.css         copie exacte
  install/sql.sql         mêmes CREATE TABLE que server/database.lua
  install/items_ox.lua    checkbook, checkbook_company, check, creditcard (ox_inventory)
  install/items_qb.lua    idem (qb-core shared items)
  install/items_esx.sql   idem (table items ESX)
  install/images/         checkbook.webp, check.webp, creditcard.webp (copiés de pop_inventory)
  README.md               en + fr : installation en 3 étapes, migration v1 → v2, config, exports, events
```

Fichiers v1 supprimés ou réécrits : `client/main.lua` (réécrit), `server/accounts.lua` (réécrit), `server/common.lua` (réécrit), `server/cheques.lua` (réécrit). Moins de 600 lignes par fichier.

Manifeste (ordre imposé) :
```lua
shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/main.lua', 'client/nui.lua', 'client/cheques.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'server/common.lua', 'server/database.lua',
                 'server/accounts.lua', 'server/company.lua', 'server/items.lua', 'server/bank.lua',
                 'server/cheques.lua', 'server/exports.lua' }
ui_page 'web/index.html'
files { 'web/index.html', 'web/**' }
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
dependency 'oxmysql'
```
**Aucune autre dépendance** : plus de `es_extended`, `ox_lib`, `ox_target`, `pop_inventory`, `checksystem`. pop_inventory, pop_logs et les scripts de société sont détectés par `GetResourceState(...) == 'started'`.

---

## 3. Events

Toutes les actions client → serveur passent par des **callbacks** (section 4). Le serveur n'a **aucun** `RegisterNetEvent` propre au script, sauf la compatibilité ci-dessous.

| Nom | Sens | Paramètres | Rôle |
|---|---|---|---|
| `pop_inventory:openNUIcheck` | serveur pop_inventory → client (net) | `item` (`{ id, defId, meta }`), `def` | **Nom imposé par pop_inventory** (`clientEvent` de `checkbook` et `checkbook_company` dans `pop_inventory/config/items_5.lua`). Le client appelle `pop_bank:chequeInfo('pop:' .. item.id)` puis ouvre la NUI chèque. Écouté seulement si `pop_bank:chequeInfo` répond (voir §10.6, conflit avec checksystem). |
| `pop_bank:client:openSafe` | serveur → client (net) | `chestId` (string), `label` (string), `slots` (int), `maxWeight` (number) | Ouvre le coffre validé par le serveur : `exports.pop_inventory:OpenStaticChestUI(chestId, label, slots, maxWeight)`. Ignoré si pop_inventory n'est pas lancé ou si un argument a un mauvais type. |
| `pop_bank:client:openCheque` | serveur → client (net) | `ref` (string), `info` (`{ holder, companyLabel, remaining, currency }`) | Inventaire autre que pop_inventory : le serveur a validé l'utilisation d'un chéquier (`Bridge.RegisterUsableItem`), le client ouvre la NUI chèque. |
| `pop_bank:client:received` | serveur → client (net) | `amount` (int), `from` (string, nom affiché) | Virement reçu : notification `transfer_received` ; si la NUI banque est ouverte, le client rappelle `pop_bank:state` pour rafraîchir. |
| `pop_bank:server:transaction` | serveur local (`TriggerEvent`) | `data` : `{ owner, type, amount, other, note, src }` | Émis après chaque ligne d'historique écrite. Pour les autres scripts. `AddEventHandler` seulement, **jamais** `RegisterNetEvent`. |

Notifications simples : `Bank.Notify(src, L('cle', ...), type)` → `Bridge.Notify(src, msg, type, Config.NotifyDuration)`. Côté client : `Bridge.Notify(L(err), 'error')`.

---

## 4. Callbacks (`shared/callback.lua`)

Règle commune à **tous** les handlers serveur, dans cet ordre :
1. `Bridge.GetPlayer(src)` et `Bridge.GetIdentifier(src)` non nil, sinon `false, 'error'` ;
2. types des arguments (voir §10.1), sinon `false, 'invalid_amount'` ou `false, 'error'` ;
3. session valide (§10.2) quand l'opération en demande une, sinon `false, 'session_expired'` ;
4. verrou `Bank.Lock(src)` pendant toute opération d'argent (deuxième appel simultané : `false, 'busy'`), libéré dans tous les cas (`pcall` autour du corps) ;
5. contrôles métier.

Refus : `false, '<clé de locale>'` (+ arguments de la clé éventuels en 3e valeur, table). Succès : `true, state` où `state` est l'**état** du §4.2, recalculé après l'opération. Le client notifie `L(err, table.unpack(args or {}))` en cas de refus.

### 4.1 Client → serveur

| Nom | Paramètres | Retour | Contrôles serveur |
|---|---|---|---|
| `pop_bank:open` | `kind` (`'bank'`\|`'atm'`), `id` (string, id d'agence) **ou** `atm` (`{ x, y, z, model }`) | `true, state` \| `false, err` | `bank` : agence existante, `Bridge.IsNear(src, bank.coords, Config.UseDistance)`. `atm` : `model` dans `Config.Atm.Models` (hash comparé à `joaat(nom)`), `Bridge.IsNear(src, atm, Config.Atm.Distance)`, carte si `Config.Card.Enabled` (`card_none`). Crée `Bank.Sessions[src] = { kind, id, coords, at = os.time() }` (écrase l'ancienne). Crée le numéro de compte s'il n'existe pas. Lance la migration paresseuse du coffre de l'entreprise (§7, M3) si le joueur est patron. |
| `pop_bank:close` | aucun | `true` | Supprime la session. |
| `pop_bank:state` | aucun | `true, state` \| `false, err` | Session valide. Ne modifie rien. |
| `pop_bank:deposit` | `amount` | `true, state` \| `false, err` | Session (`bank` ou `atm`), montant valide, `amount <= Config.MaxAmount`. `Bridge.RemoveMoney(src, 'cash', amount)` (`not_enough_cash`), puis `Bank.Accounts.Add(src, amount)` ; échec → espèces rendues, `error`. Historique `deposit`. |
| `pop_bank:withdraw` | `amount` | idem | Session ; au distributeur `amount <= Config.Atm.MaxWithdraw` (`amount_too_high`, arg `{ max }`). `Bank.Accounts.Remove(src, amount)` (`not_enough_bank`), puis `Bridge.AddMoney(src, 'cash', amount)` ; échec (inventaire plein, standalone sans espèces) → compte recrédité, `cash_unavailable` ou `inventory_full`. Historique `withdraw`. |
| `pop_bank:transfer` | `target` (string : ID serveur en chiffres ou numéro de compte), `amount`, `note` (string, peut être vide) | idem | Session `bank` (`not_at_bank`). Montant `>= Config.Transfer.Min` et `<= Config.Transfer.Max`. Destinataire résolu par le serveur (§10.4) : `target_not_found`, `target_self`. Débit `Bank.Accounts.Remove` (`not_enough_bank`), puis crédit (joueur en ligne, hors ligne ou entreprise) ; échec du crédit → remboursement, `transfer_failed`. Historique `transfer_out` (émetteur) et `transfer_in` (destinataire). `pop_bank:client:received` au destinataire en ligne. |
| `pop_bank:history` | `scope` (`'personal'`\|`'company'`), `page` (int >= 1) | `true, { items, page, more }` \| `false, err` | Session. `company` : patron (`company_boss_only`), session `bank`. 10 lignes par page, `page <= 50`. `more = true` s'il reste des lignes. |
| `pop_bank:companyDeposit` | `amount` | `true, state` \| `false, err` | Session `bank`, patron. `Bank.Accounts.Remove(src)` (`not_enough_bank`), puis `Bank.Company.Add(job)` ; échec → remboursement, `company_unavailable`. Historique : perso `transfer_out` (other = label du job), entreprise `deposit` (other = nom du patron). |
| `pop_bank:companyWithdraw` | `amount` | idem | Session `bank`, patron. `Bank.Company.Remove(job)` (`company_no_funds`), puis `Bank.Accounts.Add(src)` ; échec → entreprise recréditée. Historique : entreprise `withdraw`, perso `transfer_in`. |
| `pop_bank:orderCard` | aucun | `true, state` \| `false, err` | Session `bank`, `Config.Card.Enabled`, pas déjà de carte (`card_already`). `Bridge.CanCarry` (`inventory_full`), paiement `Config.Card.Price` sur le compte (`not_enough_bank`), `Bank.Items.Give(src, Config.Card.Item, { account = n°, holder = nom })`. Échec du don → remboursement. Historique `purchase`. |
| `pop_bank:orderCheckbook` | `company` (bool) | `true, state` \| `false, err` | Session `bank`, chèques actifs (`cheques_disabled`). Perso : paiement `Config.Cheques.Price` sur le compte, objet `checkbook` sans meta. Entreprise : patron, paiement `Config.Cheques.CompanyPrice` sur le compte d'entreprise (`company_no_funds`), objet `checkbook_company` avec meta `{ company = job.name, companyLabel = job.label }`. Échec du don → remboursement. Historique `purchase`. |
| `pop_bank:getChecks` | aucun | `true, { checks }` \| `false, err` | Session `bank`. Chèques portés (§4.3), lus par le serveur dans l'inventaire. |
| `pop_bank:depositCheque` | `checkId` (string) | `true, state` \| `false, err` | Session `bank`. Logique v1 gardée (§10.6). |
| `pop_bank:openSafe` | `scope` (`'personal'`\|`'company'`) | `true` \| `false, err` | Session `bank`, `Bank.SafeAvailable()` (`safe_unavailable`), patron pour `company`. Le serveur calcule `chestId` (jamais le client) et envoie `pop_bank:client:openSafe` avec `L('safe_personal')` ou `L('safe_company', job.label)`, `Config.Safe.Slots`, `Config.Safe.MaxWeight`. |
| `pop_bank:chequeInfo` | `ref` (string) | `true, { holder, companyLabel, remaining, currency }` \| `false, err` | Chèques actifs. Le chéquier `ref` est dans l'inventaire du joueur (§6.4). `remaining = Config.Cheques.PerCheckbook - chequesIssued`. |
| `pop_bank:writeCheque` | `ref` (string), `payee` (string), `amount`, `memo` (string, peut être vide) | `true, { id, amount }` \| `false, err` | Chèques actifs, chéquier `ref` porté, `chequesIssued < Config.Cheques.PerCheckbook` (`checkbook_empty`, arg `{ max }`), `payee` nettoyé 2 à 60 caractères (`cheque_invalid_payee`), montant valide `<= Config.MaxAmount`. Logique checksystem gardée (§10.6). **Aucun débit à l'écriture.** |

### 4.2 État (`state`) envoyé au client
```lua
{
  kind = 'bank',                    -- 'bank' | 'atm'
  label = 'Banque - Los Santos',    -- label de l'agence (config) ; ATM : L('atm_title')
  name = 'John Doe',                -- Bridge.GetName
  account = 'FB-0123456789',
  balance = 12500,                  -- compte perso
  cash = 300,                       -- espèces, -1 si indisponibles (standalone sans pop_inventory)
  history = { ... },                -- 10 dernières lignes perso (ATM : 5), format §4.4
  company = nil,                    -- patron en agence : { label, account, balance } ; balance = -1 si indisponible
  card = { enabled = false, has = false, price = 100 },
  cheques = { enabled = true, price = 250, companyPrice = 1500 },  -- nil si chèques inactifs
  safe = true,                      -- coffres disponibles
  limits = { min = 1, max = 1000000, atmMax = 5000, transferMin = 1, transferMax = 500000 },
  quick = { 100, 500, 1000, 5000 }, -- Config.Atm.QuickAmounts
  currency = '$',
}
```

### 4.3 Chèque porté (`getChecks`)
`{ checkId = 'CHK-1795000000-1234', amount = 500, payee = 'John Doe', companyLabel = 'LSPD' | nil, memo = '' }`

### 4.4 Ligne d'historique
`{ type = 'transfer_in', amount = 500, other = 'John Doe', note = 'Loyer', time = 1795000000 }`. `amount` toujours positif ; le sens vient du type.

Types : `deposit`, `withdraw`, `transfer_in`, `transfer_out`, `cheque_in`, `cheque_out`, `purchase`, `other`. Sens : entrée pour `deposit`, `transfer_in`, `cheque_in` ; sortie pour les autres.

### 4.5 Déroulés client
- **Agence** : option `target_bank` → `Callback.Await('pop_bank:open', 'bank', bank.id)` → si `true` : `SetNuiFocus(true, true)`, NUI `open`. Sinon notification.
- **Distributeur** : option `target_atm` (sur l'entité) → `Bridge.Progress(L('progress_card'), 1500, { canCancel = true, disableMovement = true, anim = { dict = 'amb@prop_human_atm@male@enter', clip = 'enter' } })` → si terminé : `open('atm', nil, { x, y, z, model = GetEntityModel(entity) })` (coordonnées de l'entité ATM) → NUI `open`. Pendant que l'écran est ouvert : anim en boucle `amb@prop_human_atm@male@idle_a` / `idle_a` (flag 1) ; à la fermeture : `amb@prop_human_atm@male@exit` / `exit` puis `ClearPedTasks`. Dictionnaires chargés au moment du geste, libérés après (`RemoveAnimDict`).
- **Coffres** (options d'agence, visibles si `safe`) : `target_safe` → `pop_bank:openSafe('personal')` ; `target_company_safe` (`canInteract` : patron d'après `Bridge.GetPlayerData()`, affichage seulement) → `openSafe('company')`.
- **Fermeture** : `Bridge.OnUiClose` (Échap ou bouton) → NUI `close`, `pop_bank:close`, animation de sortie si ATM. Fermeture forcée si le joueur s'éloigne de plus de `Config.UseDistance + 2` m (agence) ou `Config.Atm.Distance + 1` m (ATM), meurt, ou entre dans un véhicule : vérification toutes les 500 ms **seulement pendant que la NUI est ouverte**.
- **Chéquier** : `pop_inventory:openNUIcheck(item)` → `pop_bank:chequeInfo('pop:' .. item.id)` ; ou `pop_bank:client:openCheque(ref, info)` → `SetNuiFocus(true, true)`, NUI `cheque`.

---

## 5. Messages NUI

### 5.1 Style : « liquid glass » POP
- Matière : `web/glass.css` (copie de `templates/pop_base/web/kit/glass.css`) : fond `var(--glass-bg)`, bord `var(--glass-border)` (blanc 22 %), liseré lumineux en haut (`var(--glass-shadow)`), coins **22 px** (panneau) et **14 px** (champs, lignes), boutons en **pilule** (`border-radius: 999px`), accent **#5695C8** (`--glass-accent`, `--glass-accent-bg` pour le bouton principal). `backdrop-filter` gardé mais le verre doit tenir par sa teinte (pas de flou en jeu).
- Police : **Outfit** (Google Fonts, même lien que `pop_barber/web/index.html`, poids 300 à 700), pile de secours `'Outfit', 'Segoe UI', Tahoma, sans-serif` (arabe). Chiffres en `font-variant-numeric: tabular-nums`.
- Pas de rose, pas d'ombre colorée, fondu 150 ms (`Pop.show`). Icônes SVG inline (pas de CDN d'icônes).
- Placement : panneau `#bank` de 440 px, collé au bord droit avec 48 px de marge, centré verticalement, hauteur max 80 vh (défilement interne). RTL : bord gauche, `dir="rtl"` posé par le kit ; vérifier les montants, les onglets et les flèches de sens en RTL.
- **Banque** : en-tête (icône banque dans un rond verre, `label`, sous-titre `account` avec bouton copier → `navigator.clipboard` indisponible en NUI : sélection du texte), carte de solde (gros chiffre `balance`, ligne `cash`). Onglets en pilules : `tab_account`, `tab_transfer`, `tab_history`, `tab_company` (si `company`), `tab_cheques` (si `cheques`), `tab_services` (carte, chéquiers). ATM : seulement `tab_account` et une liste `history` courte sous le solde, en-tête `atm_title`.
- **Compte** : champ montant (14 px de rayon), boutons rapides `quick` (pilules), boutons `deposit` / `withdraw`. ATM : boutons rapides limités à `atmMax`.
- **Virement** : champ `transfer_to` (placeholder `transfer_hint`), montant, `note` (60 caractères max), bouton `send`, puis étape de confirmation dans le panneau (`transfer_confirm` avec montant et destinataire saisi) avant l'appel.
- **Historique** : lignes (icône flèche entrante accent ou sortante blanc 60 %, libellé `tx_<type>`, `other`, `note` en petit, date `toLocaleString(L('date_locale'))`, montant signé `+`/`-`). Bouton `history_more` si `more`. Vide : `history_empty`.
- **Entreprise** : `company_balance` (ou `company_unavailable` si -1), montant, `company_deposit` / `company_withdraw`, historique entreprise (même rendu), bouton `target_company_safe` absent (le coffre est une option d'agence).
- **Chèques** : liste des chèques portés (`cheque_line`, `cheque_company` si `companyLabel`), bouton `cheque_cash` par ligne. Vide : `cheques_empty`.
- **Services** : `order_card` (si `card.enabled` et pas `card.has`), `order_checkbook`, `order_checkbook_company` (si `company`). Libellés avec prix.
- **Chèque** (`#cheque`) : document dessiné, **exception diégétique** : reprendre la mise en page de `checksystem/html` (papier, champs ligne), centré, 620 px. Textes par `data-locale`. Champs : `cheque_date` (date du jour, lecture seule), `cheque_pay_to` (placeholder `cheque_payee_ph`), `cheque_amount`, `cheque_words` (texte libre, non envoyé), `cheque_memo`, `cheque_signature` (= `holder`, lecture seule), bandeau `cheque_company_banner` si `companyLabel`, compteur `cheque_remaining`. Boutons `cancel` et `cheque_sign`.
- Erreurs : texte rouge doux sous le bouton concerné **et** notification (le client notifie déjà) ; boutons désactivés pendant un appel (anti double clic).

### 5.2 Lua → JS (`SendNUIMessage`)
```json
{ "action": "open", "state": { ...state §4.2... } }
{ "action": "state", "state": { ...state §4.2... } }
{ "action": "history", "scope": "personal", "page": 2, "items": [ { "type": "deposit", "amount": 500, "other": null, "note": null, "time": 1795000000 } ], "more": false }
{ "action": "checks", "checks": [ { "checkId": "CHK-1795000000-1234", "amount": 500, "payee": "John Doe", "companyLabel": null, "memo": "" } ] }
{ "action": "cheque", "ref": "pop:abc123", "holder": "John Doe", "companyLabel": null, "remaining": 18, "currency": "$" }
{ "action": "close" }
```
`open` affiche `#bank` ; `cheque` affiche `#cheque` ; `close` masque tout. Les textes viennent du kit (`pop:ready` → `GetLocaleTable()`).

### 5.3 JS → Lua (`RegisterNUICallback`, dans `client/nui.lua`)
Chaque callback NUI appelle le callback serveur du même nom (`pop_bank:<nom>`), puis répond à la NUI avec `{ ok = true, state = ... }` ou `{ ok = false, error = 'cle' }` (et notifie `L(error)`). `state` reçu → aussi poussé par `{ action = 'state' }`.

| Callback NUI | Corps JSON | Réponse |
|---|---|---|
| `deposit` | `{ "amount": 500 }` | `{ "ok": true, "state": {...} }` |
| `withdraw` | `{ "amount": 500 }` | idem |
| `transfer` | `{ "target": "12" \| "FB-0123456789", "amount": 500, "note": "Loyer" }` | idem |
| `history` | `{ "scope": "personal" \| "company", "page": 1 }` | `{ "ok": true, "items": [...], "page": 1, "more": true }` |
| `companyDeposit` | `{ "amount": 500 }` | `{ "ok": true, "state": {...} }` |
| `companyWithdraw` | `{ "amount": 500 }` | idem |
| `getChecks` | `{}` | `{ "ok": true, "checks": [...] }` |
| `depositCheque` | `{ "checkId": "CHK-..." }` | `{ "ok": true, "state": {...} }` |
| `orderCard` | `{}` | idem |
| `orderCheckbook` | `{ "company": false }` | idem |
| `writeCheque` | `{ "ref": "pop:abc123", "payee": "John Doe", "amount": 500, "memo": "" }` | `{ "ok": true }` puis NUI masquée, focus rendu, notification `cheque_created` |
| `chequeCancel` | `{}` | `{ "ok": true }`, NUI masquée, focus rendu |

`close` est déjà enregistré par le bridge : **ne pas** le réenregistrer, utiliser `Bridge.OnUiClose`. Les montants sont convertis côté Lua par `math.floor(tonumber(x))` avant l'envoi ; le serveur revalide tout.

---

## 6. Exports et fonctions serveur

### 6.1 Exports publics (`server/exports.lua`)
| Export | Retour | Rôle |
|---|---|---|
| `GetAccountNumber(src)` | string \| nil | Numéro de compte du joueur (créé s'il n'existe pas). |
| `GetCompanyMoney(job)` | number \| nil | Solde du compte d'entreprise (nil si indisponible). |
| `AddCompanyMoney(job, amount, reason?)` | bool | Crédite l'entreprise, écrit l'historique (`deposit`, other = `reason`). |
| `RemoveCompanyMoney(job, amount, reason?)` | bool | Débite si le solde suffit, écrit l'historique (`withdraw`). |
| `AddTransaction(srcOrOwner, type, amount, other?, note?)` | bool | Ligne d'historique pour un autre script (salaire, facture). `srcOrOwner` : source en ligne, identifier, ou `'company_<job>'`. `type` hors liste §4.4 → `other`. Ne bouge **aucun** argent. |

Les montants des exports passent par la même validation que les callbacks (entier > 0, `<= Config.MaxAmount`). Exports serveur seulement : un client ne peut pas les appeler.

### 6.2 `server/accounts.lua` : `Bank.Accounts`
| Fonction | Rôle |
|---|---|
| `Bank.Accounts.Get(src)` | solde perso (framework `Bridge.GetMoney(src, 'bank')`, interne : colonne `balance`) |
| `Bank.Accounts.Add(src, amount, reason)` | bool |
| `Bank.Accounts.Remove(src, amount, reason)` | bool, vérifie le solde (interne : `UPDATE ... SET balance = balance - ? WHERE identifier = ? AND balance >= ?`, affected = 1) |
| `Bank.Accounts.AddOffline(identifier, amount)` | bool, joueur hors ligne (SQL framework direct, §10.5) |
| `Bank.Accounts.RemoveOffline(identifier, amount)` | bool, seulement si le solde suffit (chèque d'un émetteur hors ligne) |

### 6.3 `server/company.lua` : `Bank.Company`
Adaptateur choisi **une fois** au démarrage (`Bank.Company.Source`), même ordre que pop_ems et pop_tablet, chaque appel sous `pcall` :

| Framework | Ordre de détection | Appels |
|---|---|---|
| ESX | `esx_addonaccount` | `TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, cb)` (réponse synchrone) → `account.money`, `account.addMoney(n)`, `account.removeMoney(n)` après vérification `account.money >= n` dans le même tick |
| QBCore | `qb-banking`, sinon `qb-management` | `exports['qb-banking']:GetAccountBalance(job)` / `AddMoney(job, n, reason)` / `RemoveMoney(job, n, reason)` ; `exports['qb-management']:GetAccount(job)` / `AddMoney(job, n)` / `RemoveMoney(job, n)` |
| Qbox | `Renewed-Banking`, sinon `qb-banking` | `exports['Renewed-Banking']:getAccountMoney(job)` / `addAccountMoney(job, n)` / `removeAccountMoney(job, n)` |
| tous | aucun système trouvé, ou standalone | `internal` : ligne `company_<job>` de `pop_bank_accounts` (créée à 0), débit atomique comme §6.2 |

Fonctions : `Bank.Company.Get(job)` → number \| nil ; `Bank.Company.Add(job, amount, reason)` → bool ; `Bank.Company.Remove(job, amount, reason)` → bool (vérifie le solde avant). Une valeur de retour autre que `true` (ou un nombre pour `Get`) = échec. Nom du compte société : `Config.Company.Prefix .. job` pour ESX (`'society_'`), `job` seul pour QB/Qbox.

### 6.4 `server/items.lua` : `Bank.Items`
Référence d'objet `ref` (string, opaque pour le client) :
- pop_inventory : `'pop:' .. item.id` ; lecture `exports.pop_inventory:GetPlayerItems(src, defId)` (champs `id`, `defId`, `meta`), retrait `removeItemById(src, id)`, meta `UpdateItemMetadata(src, id, meta)`, don `addItem(src, defId, 1, meta)`.
- autre inventaire avec `Bridge.SupportsMetadata()` : `'slot:' .. slot` ; lecture `Bridge.GetItems(src, name)`, retrait `Bridge.RemoveItem(src, name, 1, nil, slot)`, meta : retrait puis `Bridge.AddItem(src, name, 1, newMeta)` (remise de l'ancien en cas d'échec), don `Bridge.AddItem`.
- sans métadonnées (`Bridge.SupportsMetadata() == false` et pas pop_inventory) : **chèques inactifs** (`Bank.ChequesEnabled() == false`), carte vérifiée par simple présence (`Bridge.HasItem`).

Fonctions : `Bank.Items.Find(src, name, ref)` → `{ ref, name, meta }` \| nil ; `Bank.Items.List(src, name)` → liste ; `Bank.Items.Remove(src, found)` → bool ; `Bank.Items.SetMeta(src, found, meta)` → bool ; `Bank.Items.Give(src, name, meta)` → bool.

Chéquier hors pop_inventory : au démarrage, `Bridge.RegisterUsableItem('checkbook', cb)` et `('checkbook_company', cb)` ; `cb(src, item, metadata)` → le serveur cherche la première pile de ce nom dont la meta correspond, puis `pop_bank:client:openCheque(src, ref, info)`. Avec pop_inventory, rien n'est enregistré : l'objet déclenche déjà `pop_inventory:openNUIcheck`.

### 6.5 `server/common.lua` : `Bank`
`Bank.Notify(src, msg, type)`, `Bank.Online` (`[identifier] = src`, tenu par `Bridge.OnPlayerLoaded/Unloaded/Dropped`), `Bank.GetAccountNumber(owner)` (crée si absent, 5 essais max en cas de collision, sinon nil), `Bank.FindByAccountNumber(number)` → owner \| nil, `Bank.IsBoss(src)` → bool, job (§10.3), `Bank.GetJobs()` → `{ [name] = label }` (ESX `ESX.GetJobs()`, QBCore `QBCore.Shared.Jobs`, Qbox `exports.qbx_core:GetJobs()`, standalone `{}` ; framework direct, `pcall`), `Bank.FindJobByLabel(label)` (v1 gardée), `Bank.Lock(src)` / `Bank.Unlock(src)`, `Bank.AddHistory(owner, type, amount, other, note)` (écrit la ligne puis émet `pop_bank:server:transaction`), `Bank.Log(titleKey, fields)` (pop_logs si lancé, §6.6), `Bank.SafeAvailable()`, `Bank.ChequesEnabled()`.

### 6.6 Logs (pop_logs facultatif)
`Bank.Log` appelle `exports.pop_logs:SendPlayer('bank', L(titleKey), src, fields)` sous `pcall`, seulement si `GetResourceState('pop_logs') == 'started'`. Événements loggés : `log_deposit`, `log_withdraw`, `log_transfer`, `log_company`, `log_cheque_created`, `log_cheque_cashed`, `log_purchase`. Champs : `log_amount`, `log_target`, `log_note`, `log_place` (agence ou `atm_title`).

---

## 7. Schéma SQL et migration

### 7.1 Tables (`server/database.lua`, `install/sql.sql`)
```sql
CREATE TABLE IF NOT EXISTS `pop_bank_accounts` (
    `identifier`     VARCHAR(64) NOT NULL,          -- identifier du joueur, ou 'company_<job>'
    `account_number` VARCHAR(20) NOT NULL,
    `balance`        BIGINT      NOT NULL DEFAULT 0, -- utilisé seulement en mode interne
    `created_at`     TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`),
    UNIQUE KEY `uniq_account_number` (`account_number`)
);

-- Table déjà prévue dans server/pop_install_all.sql : mêmes colonnes, + `note` (migration M2).
CREATE TABLE IF NOT EXISTS `pop_bank_transactions` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `identifier` VARCHAR(64)  NOT NULL,             -- propriétaire : identifier ou 'company_<job>'
    `type`       VARCHAR(16)  NOT NULL,
    `amount`     INT UNSIGNED NOT NULL,
    `balance`    BIGINT       NOT NULL DEFAULT 0,   -- solde après l'opération si connu, sinon 0
    `other`      VARCHAR(64)  NULL DEFAULT NULL,    -- nom, label d'entreprise ou numéro de compte
    `note`       VARCHAR(64)  NULL DEFAULT NULL,
    `created_at` INT UNSIGNED NOT NULL,             -- os.time()
    PRIMARY KEY (`id`),
    KEY `idx_identifier_time` (`identifier`, `created_at`)
);

-- Table de checksystem, gardée telle quelle (nom et colonnes inchangés).
CREATE TABLE IF NOT EXISTS `banking_checks` (
    `id` INT AUTO_INCREMENT PRIMARY KEY,
    `unique_check_id` VARCHAR(50) NOT NULL UNIQUE,
    `issuer_identifier` VARCHAR(50) NOT NULL,
    `account_number` VARCHAR(20) NOT NULL,
    `receiver_name` VARCHAR(100) NOT NULL,
    `issuer_company` VARCHAR(50) DEFAULT NULL,
    `amount` INT NOT NULL,
    `status` VARCHAR(20) DEFAULT 'active',
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `deposited_at` TIMESTAMP NULL DEFAULT NULL
);

CREATE TABLE IF NOT EXISTS `pop_bank_migrations` (
    `name`    VARCHAR(64) NOT NULL,
    `done_at` TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`name`)
);
```
Purge au démarrage : `DELETE FROM pop_bank_transactions WHERE created_at < ?` (`os.time() - Config.HistoryDays * 86400`), une fois. Aucune table supprimée, aucune colonne d'une autre ressource modifiée.

### 7.2 Migration v1 → v2 (sans perte de données)
Chaque étape est **idempotente** : on vérifie `pop_bank_migrations` avant, on insère la ligne après succès. Une étape qui échoue est retentée au prochain démarrage, les autres continuent. Tout est fait au démarrage, dans un thread, avant d'accepter les callbacks (`Bank.Ready = true` à la fin ; avant : `false, 'busy'`).

| Étape | Condition | Action |
|---|---|---|
| **M1** `accounts_from_checksystem` | la table `bank_accounts` existe **et** a les colonnes `identifier` et `account_number` (`INFORMATION_SCHEMA.COLUMNS`, base courante). Attention : `qb-banking` v2 a aussi une table `bank_accounts`, avec d'autres colonnes : elle est ignorée. | `INSERT IGNORE INTO pop_bank_accounts (identifier, account_number, created_at) SELECT identifier, account_number, created_at FROM bank_accounts`. Numéros de compte gardés (perso et `company_<job>`). `bank_accounts` n'est **ni modifiée ni supprimée**. |
| **M2** `transactions_note` | la colonne `note` manque dans `pop_bank_transactions` | `ALTER TABLE pop_bank_transactions ADD COLUMN note VARCHAR(64) NULL DEFAULT NULL AFTER other` |
| **M3** `company_cash:<job>` (paresseuse, une par entreprise) | pop_inventory lancé ; au premier accès au compte d'une entreprise (ouverture par un patron, chèque qui la touche, export) | `n = exports.pop_inventory:GetStaticChestItemCount('bank_company_' .. job, 'cash')`. Si `n > 0` : `RemoveItemFromStaticChest(chestId, 'cash', n)` puis `Bank.Company.Add(job, n, 'migration')` ; si le crédit échoue, `AddItemToStaticChest(chestId, 'cash', n)` et l'étape n'est **pas** marquée. Historique entreprise `deposit`, other `migration_v1` (clé de locale affichée). Les autres objets du coffre (dont `checkbook_company`) restent dans le coffre. |

Ce qui ne bouge pas :
- **Compte perso ESX** : c'était déjà le compte `bank` d'ESX (chèques v1). Rien à migrer.
- **Coffres perso** `bank_personal_<identifier>` : gardés tels quels (objets et billets compris), accessibles par « Coffre personnel ». Les billets qui y sont restent des objets : le joueur les sort et les dépose lui-même. Aucune conversion automatique.
- **Chèques** : même table `banking_checks`, mêmes métadonnées d'objet (`checkId`, `beneficiaire`, `montant`, `numeroCompte`, `issuerCompany`, `issuerCompanyLabel`). Les chèques émis en v1 restent encaissables.
- **Chéquiers** : mêmes objets, même compteur `meta.chequesIssued`, même limite (20).
- **pop_management** (commande de chéquier d'entreprise déposé dans `bank_company_<job>`) : continue de marcher, le coffre de l'entreprise reste ouvrable.

### 7.3 Dépendances retirées
| Ancienne dépendance | Remplacement |
|---|---|
| `es_extended` | `Bridge.*` ; ESX direct seulement dans `server/accounts.lua` (hors ligne), `server/company.lua` (société), `server/common.lua` (`GetJobs`, `IsBoss`), chaque appel sous `pcall` |
| `ox_lib` (menu de dépôt de chèque) | onglet `tab_cheques` de la NUI |
| `ox_target` | `Bridge.Target.AddBoxZone` (agences) et `Bridge.Target.AddModel` (ATM) |
| `pop_inventory` | facultatif : coffres, objets avec `Bank.Items` |
| `checksystem` | intégré : écriture (`pop_bank:writeCheque`), numéros de compte (`pop_bank_accounts`), table `banking_checks` gardée |

Mise en service (README, section « Upgrade from v1 / Mise à jour depuis la v1 ») :
1. Sauvegarder la base.
2. Déployer pop_bank 2.0.0 et **retirer le dossier `resources/[pop]/checksystem`** du dépôt (sinon `ensure [pop]` le relance). Le dossier est supprimé dans le même commit que la v2.
3. Redémarrer le serveur : la console affiche `[pop_bank] migration M1 ok (N comptes)`, `M2 ok` (si `Config.Debug` ou si une étape a fait quelque chose). M3 se fait au fil de l'eau.

Si `checksystem` est encore lancé au démarrage de pop_bank : message console rouge `[pop_bank] checksystem is running: stop it, pop_bank 2 replaces it` ; pop_bank **n'écoute pas** `pop_inventory:openNUIcheck` (pas de double fenêtre) et `pop_bank:chequeInfo` / `writeCheque` renvoient `false, 'cheques_disabled'`. Le dépôt de chèques reste actif (même table).

---

## 8. `config.lua`

```lua
Config = {}

------------------------------------------------------------------------
-- Common POP settings (Réglages communs POP, ne pas supprimer)
------------------------------------------------------------------------
Config.Locale = 'fr'            -- fr, en, es, de, ar (missing key falls back to en)
Config.Debug = false
Config.Framework = 'auto'       -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'       -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Target    = 'auto'       -- 'ox_target' | 'qb-target' | 'prompt'
Config.Notify    = 'auto'       -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.AccentColor = '#5695C8'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_bank
------------------------------------------------------------------------
Config.Currency = '$'
Config.NotifyDuration = 6000
Config.MaxAmount = 1000000      -- max per operation (montant max par opération)
Config.HistoryDays = 60         -- history kept (jours d'historique gardés)

-- Bank branches (agences). Labels can be renamed here. coords = counter (guichet).
Config.UseDistance = 3.0
Config.ZoneSize = vector3(1.5, 1.5, 2.0)
Config.Blip = { sprite = 108, color = 2, scale = 0.7 }
Config.Banks = {
    { id = 'usa',         label = 'Banque - Los Santos',          coords = vector3(150.2, -1040.2, 30.3),   heading = 110.0 },
    { id = 'mexico',      label = 'Banque - Mexique (provisoire)', coords = vector3(2469.0, 4071.0, 39.0),   heading = 0.0 },
    { id = 'hawick',      label = 'Fleeca - Hawick',              coords = vector3(314.2, -278.8, 54.2),    heading = 160.0 },
    { id = 'burton',      label = 'Fleeca - Burton',              coords = vector3(-350.8, -49.6, 49.0),    heading = 160.0 },
    { id = 'rockford',    label = 'Fleeca - Rockford Hills',      coords = vector3(-1213.0, -330.4, 37.8),  heading = 207.0 },
    { id = 'greatocean',  label = 'Fleeca - Great Ocean',         coords = vector3(-2962.7, 482.3, 15.7),   heading = 268.0 },
    { id = 'harmony',     label = 'Fleeca - Route 68',            coords = vector3(1175.1, 2706.4, 38.1),   heading = 0.0 },
    { id = 'paleto',      label = 'Blaine County Savings',        coords = vector3(-112.2, 6469.3, 31.6),   heading = 315.0 },
    { id = 'pacific',     label = 'Pacific Standard',             coords = vector3(241.7, 220.7, 106.3),    heading = 340.0 },
}

-- ATMs (distributeurs) : GTA props, no blip.
Config.Atm = {
    Models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' },
    Distance = 2.0,
    MaxWithdraw = 5000,                     -- per operation (par retrait)
    QuickAmounts = { 100, 500, 1000, 5000 },
}

-- Transfers (virements), at a branch only.
Config.Transfer = { Min = 1, Max = 500000 }

-- Account numbers (numéros de compte) : <Prefix>-<Digits>, same format as checksystem.
Config.AccountNumber = { Prefix = 'FB', Digits = 10 }

-- Company account (compte d'entreprise) : boss only. Prefix of the society account on ESX.
Config.Company = { Prefix = 'society_' }

-- Cheques (chèques) : needs an inventory with metadata (pop_inventory, ox, qs, qb...).
Config.Cheques = {
    Enabled = true,
    PerCheckbook = 20,
    Price = 250,            -- personal checkbook, paid from the account
    CompanyPrice = 1500,    -- company checkbook, paid from the company account
}

-- Bank card (carte bancaire) : when enabled, ATMs require it.
Config.Card = { Enabled = false, Item = 'creditcard', Price = 100 }

-- Safes (coffres pop_inventory, gardés de la v1).
Config.Safe = { Slots = 50, MaxWeight = 1000.0 }
```
Ids d'agence `usa` et `mexico` gardés de la v1. Les coordonnées des Fleeca sont à vérifier en jeu (guichet, pas porte). Les noms d'objets `checkbook`, `checkbook_company`, `check` sont fixes (objets existants en base).

---

## 9. Clés de traduction

Fichiers `locales/fr.lua`, `en.lua`, `es.lua`, `de.lua`, `ar.lua` : **mêmes clés**, `Locales.ar._rtl = true`. Clés communes du kit en tête (`cancel`, `confirm`, `close`, `interact`, `progress_cancelled`, `no_permission`, `wrong_job`, `too_far`, `not_enough_money`, `missing_item`, `inventory_full`, `cooldown`, `busy`, `error`). Tutoiement en fr, pas de tiret long, mêmes `%s` dans le même ordre. Les devs écrivent es, de, ar à partir de en.

| Clé | fr | en |
|---|---|---|
| `date_locale` | `fr-FR` | `en-US` |
| `bank_title` | Banque | Bank |
| `atm_title` | Distributeur | ATM |
| `target_bank` | Ouvrir mon compte | Open my account |
| `target_atm` | Utiliser le distributeur | Use the ATM |
| `target_safe` | Coffre personnel | Personal safe |
| `target_company_safe` | Coffre de l'entreprise | Company safe |
| `safe_personal` | Coffre personnel | Personal safe |
| `safe_company` | Coffre : %s | Safe: %s |
| `progress_card` | Insertion de la carte | Inserting card |
| `tab_account` | Compte | Account |
| `tab_transfer` | Virement | Transfer |
| `tab_history` | Historique | History |
| `tab_company` | Entreprise | Company |
| `tab_cheques` | Chèques | Cheques |
| `tab_services` | Services | Services |
| `balance` | Solde | Balance |
| `cash` | Espèces | Cash |
| `account_number` | N° de compte | Account no. |
| `holder` | Titulaire | Holder |
| `amount` | Montant | Amount |
| `deposit` | Déposer | Deposit |
| `withdraw` | Retirer | Withdraw |
| `transfer_to` | Destinataire | Recipient |
| `transfer_hint` | ID du joueur ou n° de compte | Player ID or account no. |
| `note` | Motif (facultatif) | Note (optional) |
| `send` | Envoyer | Send |
| `transfer_confirm` | Envoyer %s à %s ? | Send %s to %s? |
| `history_empty` | Aucune opération | No transactions |
| `history_more` | Voir plus | Show more |
| `tx_deposit` | Dépôt | Deposit |
| `tx_withdraw` | Retrait | Withdrawal |
| `tx_transfer_in` | Virement reçu | Transfer received |
| `tx_transfer_out` | Virement envoyé | Transfer sent |
| `tx_cheque_in` | Chèque encaissé | Cheque cashed |
| `tx_cheque_out` | Chèque débité | Cheque paid |
| `tx_purchase` | Achat | Purchase |
| `tx_other` | Opération | Transaction |
| `migration_v1` | Reprise de l'ancien coffre | Old safe carried over |
| `company_balance` | Solde de l'entreprise | Company balance |
| `company_deposit` | Verser | Pay in |
| `company_withdraw` | Retirer | Take out |
| `cheques_empty` | Tu n'as aucun chèque sur toi. | You have no cheques on you. |
| `cheque_line` | Chèque de %s à l'ordre de %s | Cheque for %s to %s |
| `cheque_company` | Entreprise : %s | Company: %s |
| `cheque_cash` | Encaisser | Cash in |
| `order_card` | Commander une carte (%s) | Order a card (%s) |
| `order_checkbook` | Commander un chéquier (%s) | Order a checkbook (%s) |
| `order_checkbook_company` | Chéquier d'entreprise (%s) | Company checkbook (%s) |
| `card_none` | Il te faut ta carte bancaire. | You need your bank card. |
| `card_already` | Tu as déjà une carte. | You already have a card. |
| `card_ok` | Carte bancaire reçue. | Bank card received. |
| `checkbook_ok` | Chéquier reçu. | Checkbook received. |
| `deposit_ok` | Tu as déposé %s. | You deposited %s. |
| `withdraw_ok` | Tu as retiré %s. | You withdrew %s. |
| `transfer_ok` | Virement de %s envoyé à %s. | Transfer of %s sent to %s. |
| `transfer_received` | Virement reçu : %s de %s. | Transfer received: %s from %s. |
| `company_deposit_ok` | %s versés à l'entreprise. | %s paid into the company. |
| `company_withdraw_ok` | %s retirés de l'entreprise. | %s taken from the company. |
| `invalid_amount` | Montant invalide. | Invalid amount. |
| `amount_too_high` | Montant maximum : %s. | Maximum amount: %s. |
| `not_enough_cash` | Tu n'as pas assez d'espèces. | You don't have enough cash. |
| `not_enough_bank` | Solde insuffisant. | Insufficient balance. |
| `cash_unavailable` | Les espèces ne sont pas disponibles ici. | Cash isn't available here. |
| `target_not_found` | Destinataire introuvable. | Recipient not found. |
| `target_self` | Tu ne peux pas te faire un virement. | You can't transfer to yourself. |
| `transfer_failed` | Le virement a échoué, tu as été remboursé. | The transfer failed, you were refunded. |
| `company_boss_only` | Seul le patron de l'entreprise peut faire ça. | Only the company boss can do that. |
| `company_unavailable` | Compte d'entreprise indisponible. | Company account unavailable. |
| `company_no_funds` | Fonds de l'entreprise insuffisants. | Not enough company funds. |
| `not_at_bank` | Disponible seulement en agence. | Only available at a bank branch. |
| `session_expired` | Session expirée, rouvre ton compte. | Session expired, open your account again. |
| `safe_unavailable` | Coffre indisponible sur ce serveur. | Safe unavailable on this server. |
| `cheques_disabled` | Les chèques ne sont pas disponibles. | Cheques aren't available. |
| `check_not_found` | Chèque introuvable. | Cheque not found. |
| `check_already_used` | Ce chèque a déjà été déposé. | This cheque was already cashed. |
| `check_not_held` | Tu n'as pas ce chèque sur toi. | You don't have this cheque on you. |
| `check_invalid` | Chèque invalide. | Invalid cheque. |
| `check_boss_only` | Seul le patron de %s peut déposer ce chèque. | Only the boss of %s can cash this cheque. |
| `issuer_no_funds` | Fonds insuffisants chez l'émetteur du chèque. | The cheque issuer has insufficient funds. |
| `check_just_used` | Ce chèque vient d'être traité. | This cheque was just processed. |
| `check_cashed` | Chèque encaissé : %s | Cheque cashed: %s |
| `cheque_title` | Chèque | Cheque |
| `cheque_date` | Date | Date |
| `cheque_pay_to` | Payer à l'ordre de | Pay to the order of |
| `cheque_payee_ph` | Nom du bénéficiaire | Payee name |
| `cheque_amount` | Montant | Amount |
| `cheque_words` | Montant en lettres | Amount in words |
| `cheque_memo` | Motif | Memo |
| `cheque_signature` | Signature | Signature |
| `cheque_company_banner` | Chèque tiré du compte de l'entreprise : %s | Drawn on the company account: %s |
| `cheque_remaining` | Chèques restants : %s | Cheques left: %s |
| `cheque_sign` | Signer | Sign |
| `cheque_created` | Chèque créé : %s | Cheque written: %s |
| `cheque_invalid_payee` | Bénéficiaire invalide. | Invalid payee. |
| `checkbook_empty` | Ce chéquier est épuisé (%s chèques). | This checkbook is used up (%s cheques). |
| `checkbook_thrown` | Le chéquier est vide, tu l'as jeté. | The checkbook is empty, you threw it away. |
| `checkbook_missing` | Tu n'as pas ce chéquier sur toi. | You don't have this checkbook on you. |
| `log_deposit` | Banque : dépôt | Bank: deposit |
| `log_withdraw` | Banque : retrait | Bank: withdrawal |
| `log_transfer` | Banque : virement | Bank: transfer |
| `log_company` | Banque : compte d'entreprise | Bank: company account |
| `log_cheque_created` | Banque : chèque émis | Bank: cheque written |
| `log_cheque_cashed` | Banque : chèque encaissé | Bank: cheque cashed |
| `log_purchase` | Banque : achat | Bank: purchase |
| `log_amount` | Montant | Amount |
| `log_target` | Destinataire | Recipient |
| `log_note` | Motif | Note |
| `log_place` | Lieu | Place |

Montants affichés dans les messages : le serveur passe une chaîne déjà formatée `Bank.Money(n)` = `Config.Currency .. n` avec séparateur de milliers (espace fine pour fr, virgule sinon : géré dans `Bank.Money` par la clé `date_locale`). Labels d'agence : `config.lua` (renommables), pas les locales.

---

## 10. Règles de sécurité (serveur seul juge)

### 10.1 Entrées
- Montant : `tonumber`, pas NaN ni infini, `math.floor`, `>= 1`, `<= Config.MaxAmount` (et plafonds spécifiques). Sinon `invalid_amount`.
- `note`, `memo`, `payee` : `type == 'string'`, caractères de contrôle retirés (`[%z\1-\31]`), espaces en bord retirés, coupés à 60 caractères (`note`, `memo`) ou 60 (`payee`, minimum 2).
- `target` : string de 1 à 20 caractères ; `^%d+$` → ID serveur ; sinon `^%u%u%-%d+$` (format `Config.AccountNumber`) → numéro de compte ; sinon `target_not_found`.
- `ref` : `^pop:.+$` ou `^slot:%d+$`, et doit correspondre à un objet **porté** de nom attendu.
- `scope` : liste blanche. `page` : entier 1 à 50. `kind`, `id`, `model` : listes de la config.

### 10.2 Sessions et distance
- Toute opération exige `Bank.Sessions[src]` ouverte par `pop_bank:open` depuis moins de `600` s, et revérifie la distance : agence `Bridge.IsNear(src, bank.coords, Config.UseDistance + 1.0)`, ATM `Bridge.IsNear(src, session.coords, Config.Atm.Distance + 1.0)`. Sinon session supprimée, `session_expired`.
- Joueur mort (`Bridge.IsDead`) : refus `error`, session supprimée.
- Les ATM sont des props de la map, invisibles pour le serveur : la position envoyée n'est vérifiée que par rapport au joueur et au modèle. Conséquence acceptée et limitée : au pire, un tricheur retire **son propre** argent hors d'un ATM, plafonné à `Config.Atm.MaxWithdraw`. Virements, entreprise, chèques et achats sont **réservés aux agences** (coordonnées de la config).
- Sessions et verrous nettoyés dans `Bridge.OnPlayerUnloaded` et `Bridge.OnPlayerDropped`.

### 10.3 Patron
`Bank.IsBoss(src)` lit le framework, jamais le client : ESX `xPlayer.job.grade_name == 'boss'` ; QBCore / Qbox `PlayerData.job.isboss == true` ; standalone : `false`. Le job retourné est celui du serveur (nom et label). Recontrôlé à **chaque** opération d'entreprise (un patron rétrogradé perd l'accès tout de suite). Le `canInteract` client n'est qu'un affichage.

### 10.4 Virements
- Destinataire résolu par le serveur : ID → joueur chargé (`Bridge.GetIdentifier(id)` non nil) ; numéro → `pop_bank_accounts`. `owner == identifier de l'émetteur` → `target_self`.
- Owner `company_<job>` → `Bank.Company.Add(job)` (l'adaptateur doit exister, sinon `target_not_found`).
- Ordre : débit (solde vérifié) → crédit → historique. Crédit échoué → remboursement immédiat de l'émetteur, `transfer_failed`, log console.
- Nom affiché au destinataire : `Bridge.GetName(src)` de l'émetteur. Le client ne fournit jamais de nom ni d'identifier.

### 10.5 Hors ligne (SQL framework direct, `server/accounts.lua`, chaque requête sous `pcall`)
- ESX : `UPDATE users SET accounts = JSON_SET(accounts, '$.bank', JSON_EXTRACT(accounts, '$.bank') + ?) WHERE identifier = ?` ; débit avec `AND JSON_EXTRACT(accounts, '$.bank') >= ?` (requêtes v1 gardées).
- QBCore / Qbox : `UPDATE players SET money = JSON_SET(money, '$.bank', JSON_EXTRACT(money, '$.bank') + ?) WHERE citizenid = ?` ; débit avec `AND JSON_EXTRACT(money, '$.bank') >= ?`.
- Interne : `UPDATE pop_bank_accounts SET balance = balance + ? WHERE identifier = ?`.
- Succès seulement si `affectedRows == 1`. Avant toute écriture hors ligne, relire `Bank.Online[identifier]` : si le joueur vient de se connecter, passer par `Bridge.*Money` (pas d'écrasement de sa sauvegarde).

### 10.6 Chèques (logique v1 et checksystem gardée)
- **Écriture** : chéquier vérifié par `ref` (objet exact porté) ; entreprise émettrice lue **dans la meta du chéquier** (`checkbook_company` : `meta.company`, `meta.companyLabel`), jamais envoyée par le client ; numéro de compte de l'émetteur via `Bank.GetAccountNumber(identifier | 'company_' .. company)` ; id `('CHK-%d-%d'):format(os.time(), math.random(1000, 9999))` (réessai si doublon) ; `INSERT` dans `banking_checks` (status `active`) ; objet `check` donné avec meta `{ checkId, beneficiaire = payee, montant = amount, numeroCompte, issuerCompany, issuerCompanyLabel, motif = memo }` ; don impossible → ligne supprimée, `inventory_full` ; sinon `chequesIssued + 1` dans la meta du chéquier ; à la limite, chéquier retiré et notification `checkbook_thrown`. Verrou par joueur pendant toute l'écriture.
- **Dépôt** : ligne `banking_checks` existante, `status == 'active'`, chèque porté (meta `checkId`), montant > 0. À l'ordre d'une entreprise (`Bank.FindJobByLabel(receiver_name)`) → seul son patron, crédit sur le compte d'entreprise. Fonds de l'émetteur vérifiés (`issuer_company` → `Bank.Company.Get`, sinon compte perso en ligne ou hors ligne). Réservation atomique `UPDATE banking_checks SET status = 'deposited', deposited_at = NOW() WHERE unique_check_id = ? AND status = 'active'` (affected 0 → `check_just_used`). Puis débit émetteur → crédit bénéficiaire → retrait de l'objet `check`. Toute étape qui échoue annule les précédentes (remboursement, `status = 'active'`). Historique `cheque_out` (émetteur) et `cheque_in` (bénéficiaire).
- `checksystem` lancé → écriture désactivée (§7.3).

### 10.7 Coffres
- `Bank.SafeAvailable()` : `GetResourceState('pop_inventory') == 'started'` **et** `Bridge.Framework == 'esx'`. Raison : `pop_inventory/server/sv_static_chests.lua` ne vérifie le propriétaire des coffres `bank_*` qu'avec ESX et refuse leur ouverture sinon. À élargir quand pop_inventory passera par le bridge (tâche séparée, hors de ce script).
- `chestId` toujours calculé par le serveur (`'bank_personal_' .. identifier`, `'bank_company_' .. job`) ; pop_inventory revérifie le propriétaire à l'ouverture.

### 10.8 Divers
- Anti-spam : `Config.CallbackRateLimit` du kit + verrou par joueur sur toute opération d'argent.
- Aucun identifier, aucun `citizenid` envoyé au client (historique : `other` = nom, label ou numéro de compte seulement).
- Toute erreur SQL ou d'adaptateur : opération annulée, `error`, ligne console `[pop_bank]` (jamais de données sensibles).
- Performance : aucune boucle au repos. Côté client, seule la boucle de distance (500 ms) tourne pendant que la NUI est ouverte ; les cibles passent par la boucle partagée du bridge. Côté serveur, aucun thread permanent (purge et migrations une fois au démarrage).

---

## 11. Critères d'acceptation (à tester par le client)
- ESX, joueur avec 1 000 $ en banque : virement de 300 $ par ID à un joueur connecté → 700 / +300, deux lignes d'historique, notification chez le destinataire.
- Virement de 200 $ au numéro de compte d'un joueur hors ligne → son `users.accounts.bank` augmente de 200 à sa reconnexion.
- Distributeur avec `Config.Card.Enabled = true` sans carte → `card_none`. Retrait de 6 000 $ à l'ATM → `amount_too_high`.
- Chèque v1 émis avant la mise à jour → encaissable en v2.
- Patron ESX : le compte d'entreprise affiche le solde `society_<job>` (le même que la tablette) ; les billets de l'ancien coffre `bank_company_<job>` y ont été versés une seule fois (ligne `migration_v1`).
- Serveur QBCore avec qb-banking : verser 500 $ à l'entreprise → compte qb-banking du métier +500.
- Standalone avec pop_inventory : dépôt de billets → solde interne augmente ; sans pop_inventory : dépôt / retrait → `cash_unavailable`, le reste marche.
- NUI en ar : panneau à gauche, texte de droite à gauche, montants lisibles.
- `resmon` : pop_bank à 0,00 ms à l'arrêt, NUI fermée.
