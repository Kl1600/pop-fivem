-- POP Police : actions de terrain (ALT + clic sur un joueur, objets, prison).
-- Menotter, fouiller, escorter et mettre/sortir d'un véhicule sont fournis par pop_inventory.

-- Métiers qui ont les actions de police (le dispatch, lui, garde Config.PoliceJobs).
Config.LawJobs = { 'police', 'lspd', 'bcso', 'sasp' }

-- Distance maximale entre l'agent et la personne (mètres), vérifiée par le serveur.
Config.ActionDistance = 3.0

-- Amendes : le montant vient TOUJOURS d'ici (jamais du client).
-- Payée depuis le compte en banque ; si le solde ne suffit pas, elle reste due (dossier MDT).
Config.Fines = {
    { id = 'speed_small',  label = 'Excès de vitesse (moins de 30 km/h)', amount = 150 },
    { id = 'speed_big',    label = 'Excès de vitesse (+30 km/h)',         amount = 250 },
    { id = 'red_light',    label = 'Feu rouge grillé',                    amount = 150 },
    { id = 'no_license',   label = 'Conduite sans permis',                amount = 500 },
    { id = 'parking',      label = 'Stationnement gênant',                amount = 80 },
    { id = 'dangerous',    label = 'Conduite dangereuse',                 amount = 400 },
    { id = 'refusal',      label = 'Refus d’obtempérer',                  amount = 750 },
    { id = 'insult',       label = 'Outrage à agent',                     amount = 300 },
    { id = 'weapon',       label = 'Port d’arme sans permis',             amount = 1500 },
    { id = 'drugs',        label = 'Détention de stupéfiants',            amount = 1000 },
}
Config.FineMaxLines = 8           -- infractions par amende
Config.FineSociety = 'society_police' -- compte esx_addonaccount qui reçoit l'argent (si présent)

-- Prison (Bolingbroke). Les coordonnées sont celles de la prison de GTA V.
Config.Jail = {
    maxMinutes = 120,
    cell     = vector4(1691.53, 2565.94, 45.56, 180.0),   -- arrivée dans la cour
    release  = vector4(1847.14, 2585.95, 45.67, 270.0),   -- sortie devant l'entrée
    center   = vector3(1690.0, 2580.0, 45.6),
    radius   = 170.0,                                    -- au-delà : ramené dans la cour
    -- Travaux qui réduisent la peine (secondes retirées). E pour commencer.
    tasks = {
        { label = 'Nettoyer la cour',   coords = vector3(1700.43, 2551.98, 45.56), seconds = 60,  duration = 8000,
          scenario = 'WORLD_HUMAN_JANITOR' },
        { label = 'Aider en cuisine',   coords = vector3(1781.12, 2557.52, 45.67), seconds = 120, duration = 12000,
          scenario = 'PROP_HUMAN_BBQ' },
        { label = 'Atelier menuiserie', coords = vector3(1761.94, 2541.53, 45.56), seconds = 180, duration = 15000,
          scenario = 'WORLD_HUMAN_HAMMERING' },
    },
    taskCooldown = 90, -- secondes entre deux travaux
}

-- Éthylotest : taux lu dans le statebag « alcohol » s'il existe (g/L), sinon 0.
Config.Breathalyzer = { limit = 0.5, duration = 6000 }

-- Objets à poser (commande /police_objets ou touche ci-dessous). Ramassés par ALT + clic.
Config.ObjectsKey = 'F9'
Config.Objects = {
    { id = 'cone',    label = 'Cône',     model = 'prop_roadcone02a' },
    { id = 'barrier', label = 'Barrière', model = 'prop_barrier_work05' },
    { id = 'spike',   label = 'Herse',    model = 'p_ld_stinger_s', spike = true },
}
Config.ObjectsMax = 15 -- par agent
