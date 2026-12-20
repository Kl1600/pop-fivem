-- POP Lockpick : flux commun d'une tentative (serveur → geste → mini-jeu → serveur) et statebags.
-- Aucune boucle au repos.

Lockpick = { busy = false }

local SUCCESS = { vehicle = 'vehicle_unlocked', hotwire = 'hotwire_success', door = 'door_unlocked' }
local prop = nil

local function loadDict(dict)
    if not dict then return false end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do Wait(0) end
    return HasAnimDictLoaded(dict)
end

local function playAnim(ped, anim)
    if anim and loadDict(anim.dict) then
        TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, 3.0, -1, anim.flag or 49, 0.0, false, false, false)
    end
end

local function stopAnim(ped, anim)
    if anim and anim.dict then
        StopAnimTask(ped, anim.dict, anim.clip, 1.0)
        RemoveAnimDict(anim.dict)
    end
end

local function deleteProp()
    local obj = prop
    prop = nil
    if obj and DoesEntityExist(obj) then
        DetachEntity(obj, true, false)
        SetEntityAsMissionEntity(obj, true, true)
        DeleteEntity(obj)
    end
end

-- Outil en main pendant le geste et le mini-jeu (créé à l'action, jamais au repos).
local function createProp(ped)
    local p = Config.Prop
    if type(p) ~= 'table' or not p.model then return end
    local hash = type(p.model) == 'string' and joaat(p.model) or p.model
    if not IsModelInCdimage(hash) then return end
    RequestModel(hash)
    local timeout = GetGameTimer() + 2000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(0) end
    if not HasModelLoaded(hash) then return end
    local c = GetEntityCoords(ped)
    local obj = CreateObject(hash, c.x, c.y, c.z + 0.2, true, true, false)
    SetModelAsNoLongerNeeded(hash)
    if obj == 0 then return end
    prop = obj
    SetEntityCollision(obj, false, false)
    local pos, rot = p.pos or vec3(0.0, 0.0, 0.0), p.rot or vec3(0.0, 0.0, 0.0)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, p.bone or 57005),
        pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, 1, true)
end

local function notifyReason(key, arg)
    Bridge.Notify(L(key or 'error', arg), 'error')
end

--- Une tentative complète. À appeler dans un thread.
--- kind : 'vehicle' | 'hotwire' | 'door' ; target : netId ou doorId ; class : classe GTA du véhicule (nil pour une porte).
--- onSuccess() : effet local immédiat (le serveur a déjà validé et appliqué l'effet réseau).
function Lockpick.Run(kind, target, class, onSuccess)
    if Lockpick.busy or Bridge.IsBusy() then return notifyReason('busy') end
    local hasSkill = GetResourceState('pop_skillcheck') == 'started'
    if hasSkill then
        local ok, active = pcall(function() return exports.pop_skillcheck:IsActive() end)
        if ok and active then return notifyReason('busy') end
    end
    Lockpick.busy = true

    local ok, token, difficulty, progressMs = Callback.Await('pop_lockpick:start', kind, target, class)
    if ok ~= true then
        Lockpick.busy = false
        if ok == nil then return notifyReason('error') end
        return notifyReason(token, difficulty) -- false, clé de langue, argument
    end

    local ped = PlayerPedId()
    local anim = Config.Anims[kind]
    if kind ~= 'hotwire' then createProp(ped) end

    local done = Bridge.Progress(L('progress_' .. kind), progressMs, {
        anim = anim, canCancel = true, disableMovement = true, disableCombat = true,
    })
    if not done then
        deleteProp()
        Callback.Await('pop_lockpick:finish', token, 'cancel')
        Lockpick.busy = false
        return
    end

    -- Le geste continue pendant le mini-jeu.
    playAnim(ped, anim)
    local result = nil -- nil : pas de mini-jeu, le serveur tire le résultat
    if hasSkill and GetResourceState('pop_skillcheck') == 'started' then
        local d = Config.Difficulties[difficulty] or Config.Difficulties.medium
        local okSkill, res = pcall(function()
            return exports.pop_skillcheck:Start({ zone = d.zone, speed = d.speed, rounds = d.rounds, title = L('title_' .. kind) })
        end)
        result = okSkill and res == true
    end
    stopAnim(ped, anim)
    deleteProp()

    local out = Callback.Await('pop_lockpick:finish', token, result)
    Lockpick.busy = false
    if type(out) ~= 'table' then return notifyReason('error') end

    if out.ok then
        Bridge.Notify(L(SUCCESS[kind]), 'success')
        if onSuccess then pcall(onSuccess) end
    elseif not out.cancelled then
        if out.reason then notifyReason(out.reason, out.arg) else notifyReason('attempt_failed') end
        if out.broke then Bridge.Notify(L('pick_broken'), 'warning') end
    end
    if out.alarm then Bridge.Notify(L('alarm_triggered'), 'warning') end
end

------------------------------------------------------------------------
-- Statebags posés par le serveur (aucun coût au repos)
------------------------------------------------------------------------

local function entityFromBag(bagName)
    local entity = GetEntityFromStateBagName(bagName)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    return entity
end

AddStateBagChangeHandler('popLockpickUnlock', nil, function(bagName, _, value)
    if not value then return end
    local veh = entityFromBag(bagName)
    if not veh then return end
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleDoorsLockedForAllPlayers(veh, false)
    SetVehicleNeedsToBeHotwired(veh, false)
end)

AddStateBagChangeHandler('popLockpickAlarm', nil, function(bagName, _, value)
    if not value then return end
    local veh = entityFromBag(bagName)
    -- Seul le client qui contrôle l'entité la modifie (l'alarme est ensuite synchronisée).
    if not veh or NetworkGetEntityOwner(veh) ~= PlayerId() then return end
    SetVehicleAlarm(veh, true)
    SetVehicleAlarmTimeLeft(veh, 30000)
    StartVehicleAlarm(veh)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    deleteProp()
    if Lockpick.busy then ClearPedTasks(PlayerPedId()) end
end)
