Config = {}

-- Vitesse maximale des avions de chasse, en km/h.
Config.MaxSpeed = 1000.0

-- Poussée des réacteurs multipliée par ce nombre pour pouvoir atteindre la vitesse max
-- (les avions de GTA plafonnent vers 350 km/h d'origine). 1.0 = poussée d'origine.
Config.ThrustMultiplier = 3.0

-- Aide à l'accélération : poussée en plus quand on met les gaz et qu'on est sous la vitesse max.
-- 0.0 = désactivée. Augmenter si les avions n'atteignent pas la vitesse max en jeu.
Config.Boost = 6.0

-- Modèles concernés.
Config.Jets = {
    'lazer', 'hydra', 'besra', 'pyro', 'molotok', 'starling', 'rogue',
    'nokota', 'strikeforce', 'seabreeze', 'raiju', 'streamer216',
}
