# pop_pause

Menu pause POP : Échap et P ouvrent ce menu à la place de celui de GTA.

- **Accueil** : tuiles façon Unity RP en bleu POP : carte (le vrai radar en direct dans la tuile, carte en grand au clic), boutique, paramètres, statistiques, aide (touches), communauté ; profil avec la photo du personnage.
- **Paramètres** : HUD, mini-carte, mode cinéma, flou (gardés sur le PC du joueur). Graphismes, commandes, son et caméra
  restent les réglages de GTA V (aucun script ne peut les modifier) : le bouton les ouvre, puis on revient au menu POP.
- **Signaler un bug** : console serveur + webhook Discord facultatif (`set pop_pause_webhook "https://..."` dans server.cfg,
  jamais dans le dépôt).
- **Quitter** : confirmation, puis déconnexion propre.

Compatible ESX, QBCore, Qbox et standalone (bridge/). Langues : fr, en, es, de, ar. Réglages dans `config.lua`.
pop_hud cache sa mini-carte et ses barres pendant le menu (statebag `pauseOpen`) et suit le réglage mini-carte (`popMapHidden`).
