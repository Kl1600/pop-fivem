-- pop_interim/server.lua
-- Applique le job demandé depuis le menu d'intérim (ESX, QBCore, Qbox via bridge/).
-- L'id reçu du client est validé contre la whitelist Config.Jobs : on ne
-- fait jamais confiance à un nom de job envoyé directement par le client.

------------------------------------------------------------------------
-- Framework direct : le Bridge n'a pas de fonction pour changer de job
-- ni pour lister / créer les jobs ESX. Tout appel framework est ici.
------------------------------------------------------------------------
local ESX = nil
if Bridge.Framework == 'esx' then
    local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
    if ok and obj then
        ESX = obj
    else
        TriggerEvent('esx:getSharedObject', function(o) ESX = o end)
    end
end

-- false si le framework sait que ce job n'existe pas (ESX.DoesJobExist), sinon true.
local function jobExists(job, grade)
    if ESX and type(ESX.DoesJobExist) == 'function' then
        return ESX.DoesJobExist(job, grade) and true or false
    end
    return true
end

-- Change le job du joueur. isJob2 : job secondaire si le framework l'a (ESX setJob2).
-- Renvoie false si rien n'a pu être appliqué (standalone, job refusé par QBCore/Qbox).
local function setPlayerJob(src, job, grade, isJob2)
    local player = Bridge.GetPlayer(src)
    if not player then return false end
    if Bridge.Framework == 'esx' then
        if isJob2 and type(player.setJob2) == 'function' then
            player.setJob2(job, grade)
        else
            player.setJob(job, grade)
        end
        return true
    elseif player.Functions and type(player.Functions.SetJob) == 'function' then
        -- QBCore / Qbox : SetJob renvoie false si le job n'existe pas.
        return player.Functions.SetJob(job, grade) ~= false
    end
    return false
end
------------------------------------------------------------------------

-- Index id -> entrée de config (whitelist).
local JOB_BY_ID = {}
for _, entry in ipairs(Config.Jobs) do
    JOB_BY_ID[entry.id] = entry
end

-- Le joueur doit être à l'agence (ou sur la vue de prévisualisation d'un poste,
-- où le menu le téléporte) pour prendre un job.
local function isNearAgency(src)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local c = GetEntityCoords(ped)
    if #(c - Config.Location) < 30.0 then return true end
    for _, e in ipairs(Config.Jobs) do
        local p = e.pedPos or (type(e.camera) == 'table' and e.camera.pos) or e.camera
        if p and #(c - vector3(p.x, p.y, p.z)) < 50.0 then return true end
    end
    return false
end

RegisterNetEvent('pop_interim:setJob', function(id)
    local src = source
    local entry = JOB_BY_ID[id]
    if not entry then
        -- id inconnu = tentative invalide / config désynchronisée.
        return
    end
    if not isNearAgency(src) then return end

    if not Bridge.GetPlayer(src) then return end

    local function unavailable()
        Bridge.Notify(src, {
            title    = L('notify_title'),
            message  = L('job_unavailable'),
            icon     = 'fas fa-triangle-exclamation',
            duration = 4000,
        })
    end

    -- Vérifie que le job existe côté ESX (évite un SetJob silencieusement ignoré).
    if not jobExists(entry.job, entry.grade) then
        print(("[pop_interim] Job ESX introuvable : '%s' (grade %s). Vérifie ta table `jobs`."):format(entry.job, tostring(entry.grade)))
        unavailable()
        return
    end

    if not setPlayerJob(src, entry.job, entry.grade, entry.isJob2) then
        unavailable()
        return
    end
    Bridge.Notify(src, {
        title    = L('notify_title'),
        message  = L('job_assigned', entry.label),
        icon     = 'fas fa-briefcase',
        duration = 4000,
    })
end)

-- Framework direct (ESX seulement, le Bridge n'a pas d'équivalent) : création au démarrage
-- des jobs d'intérim absents de la base (ESX.GetJobs / ESX.CreateJob).
CreateThread(function()
    if not ESX then return end
    -- Wait for ESX Jobs to load (ESX.GetJobs sur les ESX récents, 30 s max)
    local function getJobs()
        if type(ESX.GetJobs) == 'function' then return ESX.GetJobs() end
        return ESX.Jobs
    end
    local tries = 0
    while (not getJobs() or next(getJobs()) == nil) and tries < 300 do Wait(100); tries = tries + 1 end
    local jobs = getJobs() or {}

    local jobsToCreate = {
        {
            name = 'pesticides',
            label = 'Répandeur de pesticides',
            grades = {
                { grade = 0, name = 'interim', label = 'Intérimaire', salary = 100 }
            }
        },
        {
            name = 'gopostal',
            label = 'Livreur GoPostal',
            grades = {
                { grade = 0, name = 'interim', label = 'Intérimaire', salary = 100 },
                { grade = 1, name = 'employee', label = 'Employé', salary = 150 }
            }
        },
        {
            name = 'transport_organe',
            label = "Transport d'urgence",
            grades = {
                { grade = 0, name = 'interim', label = 'Intérimaire', salary = 100 }
            }
        }
    }

    for _, jobData in ipairs(jobsToCreate) do
        if not jobs[jobData.name] and type(ESX.CreateJob) == 'function' then
            print(("[pop_interim] Job '%s' absent de la base de donnees. Creation en cours..."):format(jobData.name))
            ESX.CreateJob(jobData.name, jobData.label, jobData.grades)
        end
    end
end)

-- Logique brancard déplacée dans pop_inventory
