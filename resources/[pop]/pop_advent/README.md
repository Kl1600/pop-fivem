# pop_advent — calendrier de l'Avent

Une loueuse au marché de Noël de Mirror Park (`Config.Clerk`), un panneau « CALENDRIER DE NOËL » au-dessus du chalet. Touche E : la fenêtre du calendrier s'ouvre (style AllSide) ; la case du jour se clique pour recevoir sa récompense.

- Cases : `Config.Days` (22, 23, 24 décembre par défaut), récompense en argent et/ou objets.
- Une case par joueur et par jour, **le jour même seulement** (une case manquée reste fermée).
- Date : horloge du serveur décalée de `Config.UtcOffset` heures (Paris = +1). Test : `Config.TestDay = 22`.
- Le serveur décide de tout (date, distance au chalet, récompense). Ouvertures gardées dans le KVP de la ressource (pas de base de données).
- Unbbound (AllSide) : point d'interaction avec PNJ, Notify, log ECONOMY. Sinon : PNJ, bouton E et notifications du script.
