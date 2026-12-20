Config = {}

-- Language: fr, en, es, de, ar (a missing key falls back to 'en'). (Langue)
Config.Locale = 'fr'

-- Console diagnostics (and sensitive MDT actions logged to the console). (Journal console)
Config.Debug = false

-- Optional Discord webhook for sensitive MDT actions (empty = disabled). Keep it out of the repository.
Config.Webhook = ''

-- 'auto' detects what is running. Otherwise force: (lus par bridge/)
Config.Framework = 'auto' -- 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto' -- 'pop_inventory' | 'ox_inventory' | 'qs-inventory' | 'qb-inventory' | 'ps-inventory' | 'framework' | 'none'
Config.Notify    = 'auto' -- 'framework' | 'ox_lib' | 'pop' | 'native'
Config.Target    = 'auto' -- 'ox_target' | 'qb-target' | 'prompt'

-- Common bridge keys (template pop_base).
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
  Interact = { control = 38, label = 'E' },
  Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10 -- calls per second, per player and per callback (shared/callback.lua)

-- THEME : 'modern' (2026) ou 'retro80' (MDT année 80s phosphore ambre)
Config.Theme = 'modern'

-- DEV MODE : ignore le job, tout le monde peut ouvrir/utiliser le dispatch
Config.DevMode = false

-- Nom affiché dans le header de l'UI selon le job du joueur
-- Clé 'default' = fallback si le job ne correspond à aucune entrée
Config.DeptNames = {
  ['police'] = 'POLICE',
  ['lspd']   = 'LSPD',
  ['bcso']   = 'BCSO',
  ['sasp']   = 'SASP',
  ['ems']    = 'EMS',
  ['default'] = 'LSPD',
}

Config.ManagementGrades = {
  ['Capitaine'] = true,
  ['Commandant'] = true,
  ['Commissaire'] = true
}

-- Jobs considérés comme police (ou autorisés à utiliser le dispatch)
Config.PoliceJobs = { 'police', 'lspd', 'bcso', 'sasp', 'ems' }

-- Job simulé en DevMode (pour tester l'affichage d'un département spécifique)
-- Valeurs possibles : 'police', 'lspd', 'bcso', 'sasp', 'ems'
Config.DevJob = 'bcso'

-- Grade affiché en DevMode quand le vrai job ESX n'est pas un job police
Config.DevGrade = 'Capitaine'

-- Liste des grades disponibles dans le menu d'édition des agents
Config.Grades = {
  'Stagiaire', 'Agent', 'Brigadier', 'Inspecteur',
  'Sergent', 'Lieutenant', 'Capitaine', 'Commandant', 'Commissaire',
}

-- Touche par défaut pour ouvrir l'UI
Config.OpenKey = 'F10'

-- Touche par défaut pour le bind renfort (modifiable dans l'UI)
Config.DefaultBackupKey = 'F7'

-- Modèles de véhicules considérés comme véhicules de police
-- (laisser vide pour utiliser le détection par classe/22 = LE)
Config.PoliceVehicleClass = 18

-- Cadence d'envoi de la position véhicule (ms)
Config.VehicleSyncInterval = 500

-- Niveaux de renfort
Config.BackupLevels = {
  [1] = { label = 'Faible',  color = '#3498db', sprite = 161, soundFile = nil    },
  [2] = { label = 'Modéré',  color = '#f39c12', sprite = 161, soundFile = 'Beep_Red' },
  [3] = { label = 'Urgent',  color = '#e74c3c', sprite = 161, soundFile = 'Beep_Red' }
}

-- Codes de situation (10-codes)
Config.SituationCodes = {
  { code = '10-8',  label = 'En service / Disponible' },
  { code = '10-6',  label = 'Occupé' },
  { code = '10-7',  label = 'Hors service' },
  { code = '10-23', label = 'Sur place' },
  { code = '10-50', label = 'Accident' },
  { code = '10-80', label = 'Poursuite' },
  { code = 'CODE 2', label = 'Intervention prioritaire' },
  { code = 'CODE 3', label = 'Intervention urgente sirène' },
  { code = 'CODE 4', label = 'Situation sous contrôle' },
}
