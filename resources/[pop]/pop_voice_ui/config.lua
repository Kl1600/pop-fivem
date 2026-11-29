Config = {}

-- Language of the texts: 'fr', 'en', 'es', 'de', 'ar' (langue des textes, anglais en secours)
Config.Locale = 'fr'

Config.Debug = false

-- Command that shows / hides the voice bar (commande qui affiche / cache la barre de voix)
Config.Command = 'voice-ui'

-- Update rate in ms: bar shown (20 FPS) / bar hidden (cadence : barre affichée / cachée)
Config.ActiveInterval = 50
Config.IdleInterval = 500

-- Simulated flow while talking: between VolumeMin and VolumeMin + VolumeRange, 0 to 1
-- (débit simulé quand le joueur parle)
Config.VolumeMin = 0.6
Config.VolumeRange = 0.4
