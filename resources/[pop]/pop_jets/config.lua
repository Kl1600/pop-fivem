Config = {}

-- Vitesse maximale des avions de chasse, en km/h.
Config.MaxSpeed = 1000.0

-- Poussée des réacteurs multipliée par ce nombre pour pouvoir atteindre la vitesse max
-- (les avions de GTA plafonnent vers 350 km/h d'origine). 1.0 = poussée d'origine.
Config.ThrustMultiplier = 3.0

-- Aide à l'accélération en vol, en m/s² en plus quand on met les gaz sous la vitesse max.
-- 25 = environ 0 à 1000 km/h en 11 s. 0.0 = désactivée.
Config.Boost = 25.0

-- Modèles concernés.
Config.Jets = {
    'lazer', 'hydra', 'besra', 'pyro', 'molotok', 'starling', 'rogue',
    'nokota', 'strikeforce', 'seabreeze', 'raiju', 'streamer216',
}
