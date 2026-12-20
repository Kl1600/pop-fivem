-- pop_ems : soins sur un joueur. Option « Soigner » du menu d'interaction (en service) qui ouvre le
-- panneau NUI 'care' (silhouette, constantes, gestes). Enchaînement begin -> geste (animation +
-- objet en main) -> finish : le serveur contrôle la durée et le résultat. Moniteur cardiaque
-- pendant la défibrillation. Côté patient : réception des soins (treated / revived).
--
-- NUI 'care' (Lua -> JS, avec focus) : { show, diag = { dead, bagged, health, pulse, bleeding, limp,
--   zones = { head, torso, larm, rarm, lleg, rleg }, estimated }, actions = { { id, enabled }, ... } }
-- NUI careAction (JS -> Lua) : { id } -> 'ok'.

local PARTS = { 'head', 'torso', 'leftArm', 'rightArm', 'leftLeg', 'rightLeg' }
-- Nom serveur -> nom de zone de la silhouette NUI.
local ZONE_KEYS = { head = 'head', torso = 'torso', leftArm = 'larm', rightArm = 'rarm', leftLeg = 'lleg', rightLeg = 'rleg' }

-- Ordre fixe des gestes envoyés à la NUI.
local ORDER = { 'diagnose', 'bandage', 'kit', 'revive', 'load', 'stretcher', 'wheelchair', 'bodybag' }
local VALID_ACTION = {}
for _, a in ipairs(ORDER) do VALID_ACTION[a] = true end
-- Gestes après lesquels le panneau se rouvre avec le diag renvoyé par le serveur.
local REOPEN = { diagnose = true, bandage = true, kit = true, revive = true, stretcher = true, wheelchair = true }
local DIAG_TTL = 60000 -- ms : diag en cache par patient

-- Gestes à genoux près du patient, RCP pour la réanimation.
local ANIMS = {
    diagnose   = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a', flag = 1 },
    bandage    = { dict = 'amb@medic@standing@tendtodead@base', clip = 'base', flag = 1 },
    kit        = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a', flag = 1 },
    revive     = { dict = 'mini@cpr@char_a@cpr_str', clip = 'cpr_pumpchest', flag = 1 },
    load       = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
    stretcher  = { dict = 'amb@medic@standing@tendtodead@base', clip = 'base', flag = 1 },
    wheelchair = { dict = 'amb@medic@standing@kneel@base', clip = 'base', flag = 1 },
    bodybag    = { dict = 'amb@medic@standing@kneel@base', clip = 'base', flag = 1 },
}
local LYING = { dict = 'dead', clip = 'dead_a' }

-- Objet en main pendant la progression (Bridge.Progress opts.prop).
local PROP_CFG = Config.Props or {}
local PROPS = { bandage = PROP_CFG.bandage, revive = PROP_CFG.defib }

-- Objet exigé par action (Config.Items).
local ACTION_ITEM = { bandage = 'bandage', kit = 'kit', revive = 'defib' }

local playerTarget = nil
local bagObject = nil    -- sac local posé au sol pendant le kit
local reviving = false
local diagCache = {}     -- [server id] = { t = GetGameTimer(), result = table serveur }
local carePatient = nil  -- ped du panneau ouvert

------------------------------------------------------------------------
-- Affichage des gestes (test client seulement, le serveur revérifie tout)
------------------------------------------------------------------------

local cache = {}  -- [clé] = { t = GetGameTimer(), v = valeur }

local function cached(key, fn)
    local now = GetGameTimer()
    local c = cache[key]
    if c and now - c.t < 1000 then return c.v end
    local v = fn()
    cache[key] = { t = now, v = v }
    return v
end

local function hasItem(kind)
    if not Ems.ItemsRequired() then return true end
    local name = Config.Items[kind]
    if not name then return true end
    return cached('item_' .. kind, function()
        return Bridge.HasItem(name, 1) ~= false -- nil = inconnu : on affiche
    end)
end

local function ambulanceNearby()
    return cached('ambulance', function()
        return Ems.NearestAmbulance(GetEntityCoords(PlayerPedId()), Config.Distances.vehicle) ~= nil
    end)
end

local function isPatient(e)
    return e ~= nil and e ~= 0 and DoesEntityExist(e) and IsPedAPlayer(e) and e ~= PlayerPedId()
end

local function serverIdOf(e)
    local player = NetworkGetPlayerIndexFromPed(e)
    if player == -1 then return nil end
    return GetPlayerServerId(player)
end

local function patientState(e, key)
    local id = serverIdOf(e)
    if not id then return nil end
    return Player(id).state[key]
end

local function isDown(e)
    return IsPedDeadOrDying(e, true)
end

local function isBleeding(e)
    local s = patientState(e, 'popEmsInjury')
    return type(s) == 'table' and s.bleeding == true
end

local function isBagged(e)
    return patientState(e, 'popEmsBagged') == true
end

local function isTransported(e)
    return patientState(e, 'popEmsTransport') ~= nil
end

-- Type de l'équipement sur lequel le patient est assis ('stretcher' | 'wheelchair'), ou nil.
local function seatKind(e)
    local netId = patientState(e, 'popEmsSeat')
    if netId == nil then return nil end
    local s = Ems.EquipState(Ems.EntityFromNet(netId))
    return s and s.kind or 'unknown'
end

local function nearEquipment(kind, e)
    return Ems.FindEquipment(kind, GetEntityCoords(e), Config.Distances.interact + 1.0)
end

local CAN = {
    diagnose = function(e) return isPatient(e) end,
    bandage = function(e)
        if not isPatient(e) or isBagged(e) or not hasItem('bandage') then return false end
        return isBleeding(e) or GetEntityHealth(e) < GetEntityMaxHealth(e)
    end,
    kit = function(e) return isPatient(e) and not isDown(e) and not isBagged(e) and hasItem('kit') end,
    revive = function(e)
        if not isPatient(e) or not isDown(e) or isBagged(e) or not hasItem('defib') then return false end
        return not (Config.Injuries.enabled and isBleeding(e))
    end,
    load = function(e)
        return isPatient(e) and isDown(e) and not isTransported(e) and seatKind(e) ~= 'wheelchair'
            and ambulanceNearby()
    end,
    stretcher = function(e)
        return isPatient(e) and isDown(e) and seatKind(e) == nil and not isTransported(e)
            and nearEquipment('stretcher', e) ~= nil
    end,
    wheelchair = function(e)
        return isPatient(e) and not isDown(e) and seatKind(e) == nil and not isTransported(e)
            and not isBagged(e) and nearEquipment('wheelchair', e) ~= nil
    end,
    bodybag = function(e)
        return isPatient(e) and isDown(e) and not isBagged(e) and seatKind(e) == nil and not isTransported(e)
    end,
}

-- Fonctionnalité désactivée dans la config (ou sans modèle valide) : le geste n'est pas envoyé.
local FEATURE = {
    stretcher = function() return Ems.EquipEnabled('stretcher') end,
    wheelchair = function() return Ems.EquipEnabled('wheelchair') end,
    bodybag = function() return Ems.EquipEnabled('bodybag') end,
}

------------------------------------------------------------------------
-- Panneau de soins
------------------------------------------------------------------------

local function buildDiagnosis(r, e)
    local dead = r.dead == true
    local health = math.floor(math.max(0, math.min(100, tonumber(r.health) or 0)) + 0.5)
    local bleeding, limp = r.bleeding == true, r.limp == true
    local source = type(r.parts) == 'table' and r.parts or nil

    local zones = {}
    for _, k in ipairs(PARTS) do
        local v = source and tonumber(source[k])
        if not v then
            if k == 'torso' then
                v = dead and 0 or health
            elseif limp and (k == 'leftLeg' or k == 'rightLeg') then
                v = 50
            else
                v = 100
            end
        end
        zones[ZONE_KEYS[k]] = math.floor(math.max(0, math.min(100, v)) + 0.5)
    end

    -- Pouls inventé, cohérent avec l'état : absent si inconscient, plus rapide si blessé.
    local pulse = 0
    if not dead then
        pulse = math.floor(64 + (100 - health) * 0.5 + (bleeding and 14 or 0) + math.random(-3, 3))
    end

    return {
        dead = dead, bagged = r.bagged == true or (e ~= nil and isBagged(e)),
        health = health, pulse = pulse, bleeding = bleeding, limp = limp,
        zones = zones, estimated = source == nil,
    }
end

local function buildActions(e)
    cache = {}
    local list = {}
    for _, id in ipairs(ORDER) do
        if not FEATURE[id] or FEATURE[id]() then
            local ok, res = pcall(CAN[id], e)
            list[#list + 1] = { id = id, enabled = ok and res == true }
        end
    end
    return list
end

local function showCare(e, result)
    if not Ems.onDuty or not isPatient(e) or type(result) ~= 'table' then return end
    carePatient = e
    Ems.OpenPanel('care', { diag = buildDiagnosis(result, e), actions = buildActions(e) })
    local maxDist = Config.Distances.interact + 2.0
    Ems.WatchPanel('care', function()
        return carePatient ~= nil and DoesEntityExist(carePatient)
            and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(carePatient)) <= maxDist
    end)
end

Ems.OnPanelClosed('care', function()
    carePatient = nil
end)

------------------------------------------------------------------------
-- Gestes : sac au sol, PNJ qui regardent, défibrillateur
------------------------------------------------------------------------

local function deleteBag()
    local obj = bagObject
    bagObject = nil
    if obj and DoesEntityExist(obj) then
        SetEntityAsMissionEntity(obj, true, true)
        DeleteEntity(obj)
    end
end

-- Sac posé au sol à côté du patient pendant le kit (objet local au geste).
local function placeBag(patient)
    local cfg = PROP_CFG.bag
    if not cfg or bagObject or not DoesEntityExist(patient) then return end
    local hash = Ems.LoadModel(cfg.model)
    if not hash then return end
    local off = cfg.offset or vec3(0.45, 0.35, 0.0)
    local p = GetOffsetFromEntityInWorldCoords(patient, off.x, off.y, off.z)
    local obj = CreateObject(hash, p.x, p.y, p.z, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    if obj == 0 then return end
    bagObject = obj
    SetEntityHeading(obj, GetEntityHeading(patient))
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
end

-- PNJ à moins de 10 m : ils regardent la scène pendant la réanimation seulement.
local function crowdLook(medic)
    CreateThread(function()
        while reviving do
            local pos = GetEntityCoords(medic)
            local count = 0
            for _, npc in ipairs(GetGamePool('CPed')) do
                if npc ~= medic and not IsPedAPlayer(npc) and not IsPedInAnyVehicle(npc, false)
                    and not IsPedDeadOrDying(npc, true) and #(pos - GetEntityCoords(npc)) < 10.0 then
                    TaskLookAtEntity(npc, medic, 5000, 2048, 3)
                    count = count + 1
                    if count >= 10 then break end
                end
            end
            Wait(5000)
        end
    end)
end

-- Charge du défibrillateur 2 s avant la fin du geste : moniteur + son natif v1.
local function chargeSound(duration, patient)
    CreateThread(function()
        local endAt = GetGameTimer() + math.max(duration - 2000, 0)
        while reviving and GetGameTimer() < endAt do Wait(250) end
        if reviving then
            Ems.Monitor('charge')
            Ems.PlayNativeSound('charge', patient)
        end
    end)
end

------------------------------------------------------------------------
-- Enchaînement d'une action
------------------------------------------------------------------------

local function itemOf(action)
    return ACTION_ITEM[action] and Config.Items[ACTION_ITEM[action]] or nil
end

-- Erreur serveur : argument = 3e retour (secondes, nom d'objet) ; nom d'objet local en secours.
local function notifyFail(key, extra, action)
    if extra == nil and key == 'missing_item' then extra = itemOf(action) end
    Ems.NotifyError(key, extra)
end

--- Lance un geste sur le patient (à appeler dans un thread). Renvoie done, result.
local function runAction(action, entity)
    if not VALID_ACTION[action] or not Ems.onDuty or not isPatient(entity) then return false end
    if Ems.busy or Bridge.IsBusy() then
        Bridge.Notify(L('busy'), 'error')
        return false
    end
    local targetId = serverIdOf(entity)
    if not targetId then return false end
    if targetId == Ems.MyId() then
        Bridge.Notify(L('patient_self'), 'error')
        return false
    end

    -- 3e paramètre de begin : véhicule (load), équipement (stretcher, wheelchair), index du modèle (bodybag).
    local veh, entityNetId = nil, nil
    if action == 'load' then
        veh = Ems.NearestAmbulance(GetEntityCoords(PlayerPedId()), Config.Distances.vehicle)
        if not veh then
            Bridge.Notify(L('no_vehicle'), 'error')
            return false
        end
        entityNetId = NetworkGetNetworkIdFromEntity(veh)
    elseif action == 'stretcher' or action == 'wheelchair' then
        local _, netId = nearEquipment(action, entity)
        if not netId then
            Bridge.Notify(L('no_equipment'), 'error')
            return false
        end
        entityNetId = netId
    elseif action == 'bodybag' then
        local cfg = Ems.EquipConfig('bodybag')
        entityNetId = cfg and Ems.FirstModel(cfg.models)
        if not entityNetId then
            Ems.NotifyError('error')
            return false
        end
    end

    local ok, duration, extra = Ems.Request('pop_ems:begin', targetId, action, entityNetId)
    if not ok then
        notifyFail(duration, extra, action)
        return false
    end

    -- Le soigneur se tourne vers le patient avant le geste (sauf s'il pousse un équipement).
    local ped = PlayerPedId()
    if not (Ems.IsPushing and Ems.IsPushing()) then
        TaskTurnPedToFaceEntity(ped, entity, 800)
        Wait(800)
    end

    if action == 'kit' then
        Ems.PickupGesture(ped, function() placeBag(entity) end)
    elseif action == 'load' then
        Ems.SetRearDoors(veh, true)
    elseif action == 'revive' then
        reviving = true
        Ems.Monitor('flat')
        crowdLook(ped)
        chargeSound(duration, entity)
    end

    local completed = Bridge.Progress(L('progress_' .. action), duration, { anim = ANIMS[action], prop = PROPS[action] })
    reviving = false

    local done, result, finishExtra = false, nil, nil
    if completed then done, result, finishExtra = Ems.Request('pop_ems:finish', targetId, action) end
    cache = {} -- objets et état ont pu changer

    if action == 'kit' then
        if bagObject then Ems.PickupGesture(PlayerPedId(), deleteBag) end
        deleteBag()
    elseif action == 'load' then
        if done and Ems.StartTransportLights then Ems.StartTransportLights(veh) end
        CreateThread(function()
            if done then Wait(1500) end -- le temps d'installer le patient
            Ems.SetRearDoors(veh, false)
        end)
    elseif action == 'revive' then
        if done then
            Ems.Monitor('shock')
            Ems.PlayNativeSound('shock', entity)
            SetTimeout(300, function() Ems.Monitor('pulse', math.random(64, 80)) end)
        else
            Ems.Monitor('stop')
        end
    end

    if not completed then return false end
    if not done then
        notifyFail(result, finishExtra, action)
        return false
    end

    if action == 'load' then
        diagCache[targetId] = nil
        Bridge.Notify(L('patient_loaded'), 'success')
    else
        Bridge.Notify(L('done_' .. action), 'success')
    end
    if action == 'bodybag' then diagCache[targetId] = nil end

    if type(result) == 'table' and REOPEN[action] then
        diagCache[targetId] = { t = GetGameTimer(), result = result }
        if DoesEntityExist(entity)
            and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(entity)) <= Config.Distances.interact + 1.0 then
            showCare(entity, result)
        end
    end
    return true, result
end
Ems.RunAction = runAction

--- Ouvre le panneau de soins sur un patient : diag en cache (< 60 s), sinon diagnostic d'abord.
--- À appeler dans un thread.
function Ems.OpenCare(entity)
    if not Ems.onDuty or not isPatient(entity) then return end
    local id = serverIdOf(entity)
    if not id then return end
    local c = diagCache[id]
    if c and GetGameTimer() - c.t < DIAG_TTL then return showCare(entity, c.result) end
    runAction('diagnose', entity) -- rouvre le panneau avec le résultat
end

RegisterNUICallback('careAction', function(body, cb)
    cb('ok')
    local id = type(body) == 'table' and body.id or nil
    if not VALID_ACTION[id] then return end
    local e = carePatient
    SetNuiFocus(false, false)
    Ems.ClosePanel('care')
    if e then CreateThread(function() runAction(id, e) end) end
end)

------------------------------------------------------------------------
-- Menu d'interaction : une seule option, seulement en service (hors service, aucun scan)
------------------------------------------------------------------------

Ems.OnDuty(function(state)
    if state then
        if playerTarget then return end
        playerTarget = Bridge.Target.AddModel(Config.PlayerModels, {
            {
                label = L('target_care'), icon = 'fas fa-kit-medical', distance = Config.Distances.interact,
                canInteract = function(e) return Ems.onDuty and isPatient(e) end,
                onSelect = function(e) CreateThread(function() Ems.OpenCare(e) end) end,
            },
        })
    else
        if playerTarget then Bridge.Target.Remove(playerTarget) end
        playerTarget = nil
        reviving = false
        cache, diagCache, carePatient = {}, {}, nil
    end
end)

------------------------------------------------------------------------
-- Côté patient
------------------------------------------------------------------------

RegisterNetEvent('pop_ems:client:treated', function(kind)
    local ped = PlayerPedId()
    if kind == 'bandage' then
        if not IsEntityDead(ped) then
            SetEntityHealth(ped, math.min(GetEntityHealth(ped) + Config.BandageHealth, GetEntityMaxHealth(ped)))
        end
        Ems.ClearBleeding()
        Ems.SyncHealth()
        Bridge.Notify(L('treated_bandage_you'), 'success')
    elseif kind == 'kit' then
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
        Ems.ClearInjuries()
        Ems.SyncHealth()
        Bridge.Notify(L('treated_kit_you'), 'success')
    end
end)

-- Choc du défibrillateur, puis le patient se relève sur place (allongé -> ragdoll court ->
-- relevé naturel du jeu), sans téléportation.
RegisterNetEvent('pop_ems:client:revived', function(health)
    if Ems.DetachSelf then Ems.DetachSelf(false) end
    if Ems.ClearSeat then Ems.ClearSeat(true) end
    local lying = Ems.LoadDict(LYING.dict) -- chargé avant la résurrection : aucune image debout

    Ems.PlayNativeSound('shock')
    ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.12)

    local ped = PlayerPedId()
    local coords, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, heading, true, false)
    ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    if lying then
        TaskPlayAnim(ped, LYING.dict, LYING.clip, 1000.0, -8.0, -1, 1, 0.0, false, false, false)
    end
    SetEntityHealth(ped, math.min(tonumber(health) or Config.ReviveHealth, GetEntityMaxHealth(ped)))
    ClearPedBloodDamage(ped)
    Ems.ClearInjuries()
    Ems.SyncHealth()
    Bridge.Notify(L('revived_you'), 'success')

    Wait(900)
    if lying then
        StopAnimTask(ped, LYING.dict, LYING.clip, 2.0)
        RemoveAnimDict(LYING.dict)
    end
    SetPedCanRagdoll(ped, true)
    SetPedToRagdoll(ped, 800, 800, 0, false, false, false)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    reviving = false
    deleteBag()
end)
