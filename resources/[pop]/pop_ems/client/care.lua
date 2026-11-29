-- pop_ems : soins sur un joueur. Option « Soins » du menu d'interaction (en service) avec un
-- sous-menu, enchaînement begin -> geste (animation + objet en main) -> finish (le serveur contrôle
-- la durée et le résultat), réception des soins côté patient (treated / revived) et diagnostic.
--
-- Message NUI 'diagnosis' (Lua -> JS), carte « dossier médical », sans focus :
--   SendNUIMessage({ action = 'diagnosis', data = {
--       show        = true,
--       duration    = 6000,          -- ms avant fermeture automatique
--       unconscious = false,         -- diag_unconscious / diag_conscious (dead = même valeur, format serveur)
--       dead        = false,
--       health      = 72,            -- 0..100
--       pulse       = 78,            -- bpm inventé selon la santé ; 0 = absent (diag_pulse_none), sinon diag_pulse (%d)
--       bleeding    = true,          -- diag_bleeding / diag_no_bleeding
--       limp        = false,
--       zones = { head = 100, torso = 72, larm = 100, rarm = 100, lleg = 50, rleg = 50 },
--                                    -- silhouette SVG, 0..100 par zone (blanc = ok, #5d90ec clair = léger,
--                                    -- #e5484d = grave ; seuils choisis par la NUI)
--       parts = { head = 100, torso = 72, leftArm = 100, rightArm = 100, leftLeg = 50, rightLeg = 50 },
--                                    -- mêmes valeurs avec les noms du serveur / de pop_medexam
--       estimated = true,            -- true : pop_medexam absent, zones déduites de la santé et de la boiterie
--   } })
--   Masquer (Échap, géré ici sans focus NUI, ou fin de service) :
--       SendNUIMessage({ action = 'diagnosis', data = { show = false } })
--   Textes : diag_title, diag_conscious, diag_unconscious, diag_pulse, diag_pulse_none,
--            diag_bleeding, diag_no_bleeding, part_<zone> (libellés de la silhouette).

local MENU = 'pop_ems_care'
local DIAG_DURATION = 6000
local PARTS = { 'head', 'torso', 'leftArm', 'rightArm', 'leftLeg', 'rightLeg' }
-- Nom serveur -> nom de zone de la silhouette NUI.
local ZONE_KEYS = { head = 'head', torso = 'torso', leftArm = 'larm', rightArm = 'rarm', leftLeg = 'lleg', rightLeg = 'rleg' }

-- Gestes à genoux près du patient, RCP pour la réanimation.
local ANIMS = {
    diagnose = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a', flag = 1 },
    bandage  = { dict = 'amb@medic@standing@tendtodead@base', clip = 'base', flag = 1 },
    kit      = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a', flag = 1 },
    revive   = { dict = 'mini@cpr@char_a@cpr_str', clip = 'cpr_pumpchest', flag = 1 },
    load     = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
}
local PICKUP = { dict = 'pickup_object', clip = 'pickup_low', ms = 1000 }
local LYING = { dict = 'dead', clip = 'dead_a' }

-- Objet en main pendant la progression (Bridge.Progress opts.prop).
local PROP_CFG = Config.Props or {}
local PROPS = { bandage = PROP_CFG.bandage, revive = PROP_CFG.defib }

-- Objet exigé par action (Config.Items).
local ACTION_ITEM = { bandage = 'bandage', kit = 'kit', revive = 'defib' }

local playerTarget = nil
local bagObject = nil       -- sac posé au sol pendant le kit
local reviving = false
local diagOpen, diagToken = false, 0
local itemsRequired = true  -- pop_ems:itemsRequired (serveur) : false = aucun objet testé à l'affichage

-- Le serveur indique si les objets sont exigés (inventaire présent, Config.Items).
CreateThread(function()
    local a, b = Callback.Await('pop_ems:itemsRequired')
    local value = a
    if a == true and type(b) == 'boolean' then value = b end -- format uniforme ok, data
    if value == false then itemsRequired = false end
end)

------------------------------------------------------------------------
-- Affichage des options (test client seulement, le serveur revérifie tout)
------------------------------------------------------------------------

local cache = {}  -- [clé] = { t = GetGameTimer(), v = valeur } : canInteract est appelé très souvent

local function cached(key, fn)
    local now = GetGameTimer()
    local c = cache[key]
    if c and now - c.t < 1000 then return c.v end
    local v = fn()
    cache[key] = { t = now, v = v }
    return v
end

local function hasItem(kind)
    if not itemsRequired then return true end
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

local CAN = {
    diagnose = function(e) return isPatient(e) end,
    bandage = function(e)
        if not isPatient(e) or not hasItem('bandage') then return false end
        return isBleeding(e) or GetEntityHealth(e) < GetEntityMaxHealth(e)
    end,
    kit = function(e) return isPatient(e) and not isDown(e) and hasItem('kit') end,
    revive = function(e)
        if not isPatient(e) or not isDown(e) or not hasItem('defib') then return false end
        return not (Config.Injuries.enabled and isBleeding(e))
    end,
    load = function(e)
        return isPatient(e) and isDown(e) and patientState(e, 'popEmsTransport') == nil and ambulanceNearby()
    end,
}

------------------------------------------------------------------------
-- Diagnostic
------------------------------------------------------------------------

local function hideDiagnosis()
    if not diagOpen then return end
    diagOpen = false
    diagToken = diagToken + 1
    SendNUIMessage({ action = 'diagnosis', data = { show = false } })
end

local function buildDiagnosis(r)
    local dead = r.dead == true
    local health = math.floor(math.max(0, math.min(100, tonumber(r.health) or 0)) + 0.5)
    local bleeding, limp = r.bleeding == true, r.limp == true
    local source = type(r.parts) == 'table' and r.parts or nil

    local parts, zones = {}, {}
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
        v = math.floor(math.max(0, math.min(100, v)) + 0.5)
        parts[k], zones[ZONE_KEYS[k]] = v, v
    end

    -- Pouls inventé, cohérent avec l'état : absent si inconscient (défibrillateur), plus rapide si blessé.
    local pulse = 0
    if not dead then
        pulse = math.floor(64 + (100 - health) * 0.5 + (bleeding and 14 or 0) + math.random(-3, 3))
    end

    return {
        show = true, duration = DIAG_DURATION,
        unconscious = dead, dead = dead, health = health, pulse = pulse, bleeding = bleeding, limp = limp,
        parts = parts, zones = zones, estimated = source == nil,
    }
end

-- Carte affichée 6 s sans focus ; Échap la ferme (le menu pause est bloqué pendant ce temps).
local function showDiagnosis(result)
    hideDiagnosis()
    local data = buildDiagnosis(result)
    diagOpen = true
    diagToken = diagToken + 1
    local token = diagToken
    SendNUIMessage({ action = 'diagnosis', data = data })
    CreateThread(function()
        local endAt = GetGameTimer() + DIAG_DURATION
        while token == diagToken and GetGameTimer() < endAt do
            DisableControlAction(0, 200, true)
            if IsDisabledControlJustReleased(0, 200) then break end
            Wait(0)
        end
        if token == diagToken then hideDiagnosis() end
    end)
end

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

-- Animation courte « poser / ramasser » ; mid() est appelée à mi-geste.
local function pickupGesture(ped, mid)
    local loaded = Ems.LoadDict(PICKUP.dict)
    if loaded then
        TaskPlayAnim(ped, PICKUP.dict, PICKUP.clip, 8.0, -8.0, PICKUP.ms, 0, 0.0, false, false, false)
    end
    Wait(PICKUP.ms // 2)
    if mid then mid() end
    Wait(PICKUP.ms // 2)
    if loaded then RemoveAnimDict(PICKUP.dict) end
end

-- Sac posé au sol à côté du patient (offset depuis l'entité patient).
local function placeBag(patient)
    local cfg = PROP_CFG.bag
    if not cfg or bagObject or not DoesEntityExist(patient) then return end
    local hash = Ems.LoadModel(cfg.model)
    if not hash then return end
    local off = cfg.offset or vec3(0.45, 0.35, 0.0)
    local p = GetOffsetFromEntityInWorldCoords(patient, off.x, off.y, off.z)
    local obj = CreateObject(hash, p.x, p.y, p.z, true, true, false)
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

-- Son de charge du défibrillateur juste avant la fin du geste.
local function chargeSound(duration, patient)
    CreateThread(function()
        local endAt = GetGameTimer() + math.max(duration - 2000, 0)
        while reviving and GetGameTimer() < endAt do Wait(250) end
        if reviving then Ems.PlayNativeSound('charge', patient) end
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

local function runAction(action, entity)
    if not Ems.onDuty or not isPatient(entity) then return end
    if Ems.busy or Bridge.IsBusy() then return Bridge.Notify(L('busy'), 'error') end
    local targetId = serverIdOf(entity)
    if not targetId then return end
    if targetId == GetPlayerServerId(PlayerId()) then return Bridge.Notify(L('patient_self'), 'error') end

    local veh, vehicleNetId = nil, nil
    if action == 'load' then
        veh = Ems.NearestAmbulance(GetEntityCoords(PlayerPedId()), Config.Distances.vehicle)
        if not veh then return Bridge.Notify(L('no_vehicle'), 'error') end
        vehicleNetId = NetworkGetNetworkIdFromEntity(veh)
    end

    local ok, duration, extra = Ems.Request('pop_ems:begin', targetId, action, vehicleNetId)
    if not ok then return notifyFail(duration, extra, action) end

    -- Le soigneur se tourne vers le patient avant le geste.
    local ped = PlayerPedId()
    TaskTurnPedToFaceEntity(ped, entity, 800)
    Wait(800)

    if action == 'kit' then
        pickupGesture(ped, function() placeBag(entity) end)
    elseif action == 'load' then
        Ems.SetRearDoors(veh, true)
    elseif action == 'revive' then
        reviving = true
        crowdLook(ped)
        chargeSound(duration, entity)
    end

    local completed = Bridge.Progress(L('progress_' .. action), duration, { anim = ANIMS[action], prop = PROPS[action] })
    reviving = false

    local done, result, finishExtra = false, nil, nil
    if completed then done, result, finishExtra = Ems.Request('pop_ems:finish', targetId, action) end
    cache = {} -- objets et état ont pu changer

    if action == 'kit' then
        if bagObject then pickupGesture(PlayerPedId(), deleteBag) end
        deleteBag()
    elseif action == 'load' then
        if done and Ems.StartTransportLights then Ems.StartTransportLights(veh) end
        CreateThread(function()
            if done then Wait(1500) end -- le temps d'installer le patient
            Ems.SetRearDoors(veh, false)
        end)
    end

    if not completed then return end
    if not done then return notifyFail(result, finishExtra, action) end

    if action == 'diagnose' then
        if type(result) == 'table' then showDiagnosis(result) end
        Bridge.Notify(L('done_diagnose'), 'success')
    elseif action == 'load' then
        Bridge.Notify(L('patient_loaded'), 'success')
    else
        if action == 'revive' then Ems.PlayNativeSound('shock', entity) end
        Bridge.Notify(L('done_' .. action), 'success')
    end
end

------------------------------------------------------------------------
-- Menu d'interaction : seulement en service (hors service, aucun scan)
------------------------------------------------------------------------

local function careOptions()
    local distance = Config.Distances.interact
    local function option(action, icon)
        return {
            label = L('menu_' .. action), icon = icon, distance = distance, menuName = MENU,
            canInteract = CAN[action],
            onSelect = function(e) CreateThread(function() runAction(action, e) end) end,
        }
    end
    return {
        {
            label = L('target_care'), icon = 'fas fa-kit-medical', distance = distance, openMenu = MENU,
            canInteract = function(e) return Ems.onDuty and isPatient(e) end,
        },
        option('diagnose', 'fas fa-stethoscope'),
        option('bandage', 'fas fa-bandage'),
        option('kit', 'fas fa-briefcase-medical'),
        option('revive', 'fas fa-heart-pulse'),
        option('load', 'fas fa-truck-medical'),
    }
end

Ems.OnDuty(function(state)
    if state then
        if playerTarget then return end
        playerTarget = Bridge.Target.AddModel(Config.PlayerModels, careOptions())
    else
        if playerTarget then Bridge.Target.Remove(playerTarget) end
        playerTarget = nil
        reviving = false
        cache = {}
        hideDiagnosis()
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
    if diagOpen then SendNUIMessage({ action = 'diagnosis', data = { show = false } }) end
end)
