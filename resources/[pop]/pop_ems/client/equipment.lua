-- pop_ems : brancard et fauteuil roulant. Côté secouriste : sortir de l'ambulance, pousser, lâcher,
-- ranger, faire descendre le patient, charger le brancard. Côté patient : installé (seat), descendu
-- (unseat), se lever seul du fauteuil (touche équipement). Les props sont créés et supprimés par le
-- serveur ; le client ne fait que les attacher (pousser) et demander.
-- Threads : seulement pendant que je pousse (Wait 500) ou que je suis assis (Wait 1000).

local PUSH_ANIM = { dict = 'missfinale_c2ig_11', clip = 'pushcar_offcliff_m', flag = 49 }
local SIT_ANIM = { dict = 'missfinale_c2leadinoutfin_c_int', clip = '_leadin_loop2_lester', flag = 1 }
local ROLL_KINDS = { stretcher = true, wheelchair = true }

local vehicleTarget = nil
local equipTarget = nil
local pushing = nil   -- { netId, obj, kind } : équipement que je pousse
local seat = nil      -- { netId, obj, kind } : équipement sur lequel je suis (patient)

local VEHICLE_MODELS = {}
for i, v in ipairs(Config.Vehicles) do VEHICLE_MODELS[i] = v.model end

local function v3(v)
    return v and vec3(v.x or 0.0, v.y or 0.0, v.z or 0.0) or vec3(0.0, 0.0, 0.0)
end

local function serviceVehicle(veh)
    return veh ~= nil and veh ~= 0 and DoesEntityExist(veh) and NetworkGetEntityIsNetworked(veh)
        and Entity(veh).state.popEmsService == true
end

local function ambulanceNear(coords)
    return Ems.NearestAmbulance(coords, Config.Distances.vehicle)
end

------------------------------------------------------------------------
-- Sortir un équipement (aussi utilisé par medbag.lua)
------------------------------------------------------------------------

--- Sort un équipement de l'ambulance (kind = stretcher | wheelchair | bag). À appeler dans un thread.
--- Renvoie netId, obj si ok.
function Ems.TakeEquipment(kind, veh)
    if not Ems.onDuty or not serviceVehicle(veh) then return nil end
    local cfg = Ems.EquipConfig(kind)
    local index = cfg and cfg.enabled and Ems.FirstModel(cfg.models)
    if not index then return Ems.NotifyError('error') end

    Ems.SetRearDoors(veh, true)
    local ok, netId, extra = Ems.Request('pop_ems:equipTake', kind, NetworkGetNetworkIdFromEntity(veh), index)
    CreateThread(function()
        Wait(1500)
        Ems.SetRearDoors(veh, false)
    end)
    if not ok then return Ems.NotifyError(netId, extra) end

    Ems.ResetOwnEquipment()
    local obj = Ems.WaitEntity(netId, 3000)
    if obj and Ems.RequestControl(obj, 1000) then
        PlaceObjectOnGroundProperly(obj)
        FreezeEntityPosition(obj, true)
    end
    Bridge.Notify(L('equip_taken'), 'success')
    return netId, obj
end

--- Équipement libre le plus proche de coords (kind donné, poussé ou possédé par moi, sans patient).
--- Renvoie obj, netId, ou nil.
function Ems.FindEquipment(kind, coords, maxDist)
    local hashes = {}
    for _, m in ipairs(Ems.EquipModels(kind)) do hashes[type(m) == 'string' and joaat(m) or m] = true end
    if not next(hashes) then return nil end
    local me = Ems.MyId()
    local best, bestDist = nil, maxDist
    for _, obj in ipairs(GetGamePool('CObject')) do
        if hashes[GetEntityModel(obj)] then
            local s = Ems.EquipState(obj)
            if s and s.kind == kind and s.patient == nil and (s.pusher == me or s.owner == me) then
                local d = #(coords - GetEntityCoords(obj))
                if d <= bestDist then best, bestDist = obj, d end
            end
        end
    end
    if not best then return nil end
    return best, NetworkGetNetworkIdFromEntity(best)
end

------------------------------------------------------------------------
-- Pousser / lâcher
------------------------------------------------------------------------

function Ems.IsPushing()
    return pushing ~= nil
end

local function playPushAnim(ped)
    TaskPlayAnim(ped, PUSH_ANIM.dict, PUSH_ANIM.clip, 3.0, 3.0, -1, PUSH_ANIM.flag, 0.0, false, false, false)
end

--- Lâche l'équipement poussé : posé au sol et figé. notify = prévenir le serveur (false si le serveur
--- l'a déjà supprimé ou libéré : fin de service, admission, morgue, chargement).
function Ems.ReleasePush(notify)
    local p = pushing
    if not p then return end
    pushing = nil
    local ped = PlayerPedId()
    if DoesEntityExist(p.obj) then
        if IsEntityAttachedToEntity(p.obj, ped) then DetachEntity(p.obj, true, true) end
        PlaceObjectOnGroundProperly(p.obj)
        FreezeEntityPosition(p.obj, true)
    end
    StopAnimTask(ped, PUSH_ANIM.dict, PUSH_ANIM.clip, 2.0)
    RemoveAnimDict(PUSH_ANIM.dict)
    Ems.Hint(nil, 'equip_release')
    if notify ~= false then
        CreateThread(function() Callback.Await('pop_ems:equipPush', p.netId, false) end)
    end
end

-- Un seul thread, Wait(500), tant que je pousse : lâche si l'objet disparaît, si je tombe, si je
-- monte dans un véhicule ou si l'animation ne reprend pas.
local function watchPush(p)
    CreateThread(function()
        local relaunched = false
        while pushing == p do
            Wait(500)
            if pushing ~= p then break end
            local ped = PlayerPedId()
            if not DoesEntityExist(p.obj) then
                Ems.ReleasePush(false)
                break
            end
            if IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedInAnyVehicle(ped, true) then
                Ems.ReleasePush(true)
                break
            end
            if Bridge.IsBusy() then
                relaunched = false -- geste en cours (installer le patient) : l'animation reprend après
            elseif not IsEntityPlayingAnim(ped, PUSH_ANIM.dict, PUSH_ANIM.clip, 3) then
                if relaunched then
                    Ems.ReleasePush(true)
                    break
                end
                relaunched = true
                playPushAnim(ped)
            else
                relaunched = false
            end
        end
    end)
end

local function startPush(obj)
    if pushing or (Ems.IsCarryingBag and Ems.IsCarryingBag()) then return Bridge.Notify(L('busy'), 'error') end
    local s = Ems.EquipState(obj)
    if not s or not ROLL_KINDS[s.kind] then return end
    local cfg = Ems.EquipConfig(s.kind)
    if not cfg or not cfg.push then return end
    local netId = NetworkGetNetworkIdFromEntity(obj)

    local ok, data, extra = Ems.Request('pop_ems:equipPush', netId, true)
    if not ok then return Ems.NotifyError(data, extra) end
    if not DoesEntityExist(obj) or not Ems.RequestControl(obj, 1000) then
        CreateThread(function() Callback.Await('pop_ems:equipPush', netId, false) end)
        return Ems.NotifyError('error')
    end

    local ped = PlayerPedId()
    FreezeEntityPosition(obj, false)
    local pos, rot = v3(cfg.push.pos), v3(cfg.push.rot)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, 0), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z,
        false, false, false, false, 2, true)
    if Ems.LoadDict(PUSH_ANIM.dict) then playPushAnim(ped) end
    Ems.Hint('equip_release')
    pushing = { netId = netId, obj = obj, kind = s.kind }
    watchPush(pushing)
end

------------------------------------------------------------------------
-- Ranger, faire descendre, charger
------------------------------------------------------------------------

local function storeEquipment(obj)
    local netId = NetworkGetNetworkIdFromEntity(obj)
    local veh = ambulanceNear(GetEntityCoords(obj))
    if not veh then return Bridge.Notify(L('no_vehicle'), 'error') end
    if pushing and pushing.netId == netId then Ems.ReleasePush(true) end
    Ems.SetRearDoors(veh, true)
    local ok, data, extra = Ems.Request('pop_ems:equipStore', netId, NetworkGetNetworkIdFromEntity(veh))
    CreateThread(function()
        Wait(ok and 1500 or 0)
        Ems.SetRearDoors(veh, false)
    end)
    Ems.ResetOwnEquipment()
    if not ok then return Ems.NotifyError(data, extra) end
    Bridge.Notify(L('equip_stored'), 'success')
end

local function unseatPatient(obj)
    local ok, data, extra = Ems.Request('pop_ems:equipUnseat', NetworkGetNetworkIdFromEntity(obj))
    if not ok then return Ems.NotifyError(data, extra) end
end

local function loadStretcher(obj)
    local s = Ems.EquipState(obj)
    local ped = s and Ems.PedOfServerId(s.patient)
    if not ped then return Bridge.Notify(L('no_patient'), 'error') end
    if pushing and pushing.obj == obj then Ems.ReleasePush(true) end
    if Ems.RunAction then Ems.RunAction('load', ped) end
end

------------------------------------------------------------------------
-- Targets (en service seulement)
------------------------------------------------------------------------

local function rollOptionsVisible()
    return Ems.onDuty and Ems.OwnEquipment('roll') == nil and not pushing
end

local function addTargets()
    if vehicleTarget then return end
    local distance = Config.Distances.vehicle
    vehicleTarget = Bridge.Target.AddModel(VEHICLE_MODELS, {
        {
            label = L('target_take_stretcher'), icon = 'fas fa-bed-pulse', distance = distance,
            canInteract = function(veh)
                return serviceVehicle(veh) and Ems.EquipEnabled('stretcher') and rollOptionsVisible()
            end,
            onSelect = function(veh) CreateThread(function() Ems.TakeEquipment('stretcher', veh) end) end,
        },
        {
            label = L('target_take_wheelchair'), icon = 'fas fa-wheelchair', distance = distance,
            canInteract = function(veh)
                return serviceVehicle(veh) and Ems.EquipEnabled('wheelchair') and rollOptionsVisible()
            end,
            onSelect = function(veh) CreateThread(function() Ems.TakeEquipment('wheelchair', veh) end) end,
        },
    })

    local models = {}
    for _, kind in ipairs({ 'stretcher', 'wheelchair' }) do
        if Ems.EquipEnabled(kind) then
            for _, m in ipairs(Ems.EquipModels(kind)) do models[#models + 1] = m end
        end
    end
    if #models == 0 then return end

    local reach = Config.Distances.interact
    local function state(obj)
        if not Ems.onDuty then return nil end
        local s = Ems.EquipState(obj)
        return s and ROLL_KINDS[s.kind] and s or nil
    end
    equipTarget = Bridge.Target.AddModel(models, {
        {
            label = L('target_push'), icon = 'fas fa-hand', distance = reach,
            canInteract = function(obj)
                local s = state(obj)
                return s ~= nil and s.pusher == nil and not pushing
                    and not (Ems.IsCarryingBag and Ems.IsCarryingBag())
            end,
            onSelect = function(obj) CreateThread(function() startPush(obj) end) end,
        },
        {
            label = L('target_release'), icon = 'fas fa-hand', distance = reach,
            canInteract = function(obj)
                local s = state(obj)
                return s ~= nil and s.pusher == Ems.MyId()
            end,
            onSelect = function() Ems.ReleasePush(true) end,
        },
        {
            label = L('target_unseat'), icon = 'fas fa-person-walking-arrow-right', distance = reach,
            canInteract = function(obj)
                local s = state(obj)
                return s ~= nil and s.patient ~= nil
            end,
            onSelect = function(obj) CreateThread(function() unseatPatient(obj) end) end,
        },
        {
            label = L('target_load_stretcher'), icon = 'fas fa-truck-medical', distance = reach,
            canInteract = function(obj)
                local s = state(obj)
                return s ~= nil and s.kind == 'stretcher' and s.patient ~= nil
                    and ambulanceNear(GetEntityCoords(PlayerPedId())) ~= nil
            end,
            onSelect = function(obj) CreateThread(function() loadStretcher(obj) end) end,
        },
        {
            label = L('target_store'), icon = 'fas fa-box-archive', distance = reach,
            canInteract = function(obj)
                local s = state(obj)
                return s ~= nil and s.owner == Ems.MyId() and s.patient == nil
                    and ambulanceNear(GetEntityCoords(obj)) ~= nil
            end,
            onSelect = function(obj) CreateThread(function() storeEquipment(obj) end) end,
        },
    })
end

local function removeTargets()
    if vehicleTarget then Bridge.Target.Remove(vehicleTarget) end
    if equipTarget then Bridge.Target.Remove(equipTarget) end
    vehicleTarget, equipTarget = nil, nil
end

Ems.OnDuty(function(state)
    if state then
        addTargets()
    else
        removeTargets()
        Ems.ReleasePush(false) -- le serveur supprime mes équipements et libère ceux que je poussais
    end
end)

------------------------------------------------------------------------
-- Patient : installé sur un brancard ou dans un fauteuil
------------------------------------------------------------------------

local function stopSitAnim()
    local ped = PlayerPedId()
    if IsEntityPlayingAnim(ped, SIT_ANIM.dict, SIT_ANIM.clip, 3) then
        StopAnimTask(ped, SIT_ANIM.dict, SIT_ANIM.clip, 2.0)
    end
    RemoveAnimDict(SIT_ANIM.dict)
end

local function playSitAnim(ped)
    if Ems.LoadDict(SIT_ANIM.dict) then
        TaskPlayAnim(ped, SIT_ANIM.dict, SIT_ANIM.clip, 3.0, 3.0, -1, SIT_ANIM.flag, 0.0, false, false, false)
    end
end

--- Oublie le siège local. detach = se détacher de l'objet (false si un autre attachement a pris
--- le relais : ambulance, admission, morgue). Renvoie l'ancien siège.
function Ems.ClearSeat(detach)
    local s = seat
    if not s then return nil end
    seat = nil
    local ped = PlayerPedId()
    if detach ~= false and IsEntityAttached(ped)
        and (not DoesEntityExist(s.obj) or IsEntityAttachedToEntity(ped, s.obj)) then
        DetachEntity(ped, true, false)
    end
    if s.kind == 'wheelchair' then stopSitAnim() end
    Ems.Hint(nil, 'equip_leave')
    return s
end

function Ems.SeatKind()
    return seat and seat.kind or nil
end

-- Thread Wait(1000) tant que je suis assis.
local function watchSeat(s)
    CreateThread(function()
        while seat == s do
            Wait(1000)
            if seat ~= s then break end
            local inAmbulance = Ems.InAmbulance and Ems.InAmbulance()
            if inAmbulance then
                Ems.ClearSeat(false)
                break
            end
            local dead = Ems.IsLocalDead()
            if not DoesEntityExist(s.obj) or (s.kind == 'stretcher' and not dead) then
                Ems.ClearSeat(true)
                break
            end
            if s.kind == 'wheelchair' and not dead then
                local ped = PlayerPedId()
                if not IsEntityPlayingAnim(ped, SIT_ANIM.dict, SIT_ANIM.clip, 3) then playSitAnim(ped) end
            end
        end
    end)
end

RegisterNetEvent('pop_ems:client:seat', function(netId, kind)
    if math.type(netId) ~= 'integer' or not ROLL_KINDS[kind] then return end
    local cfg = Ems.EquipConfig(kind)
    if not cfg or not cfg.patient then return end
    local obj = Ems.WaitEntity(netId, 3000)
    if not obj then return end

    if Ems.DetachSelf and Ems.InAmbulance and Ems.InAmbulance() then Ems.DetachSelf(false) end
    if seat then Ems.ClearSeat(true) end

    local ped = PlayerPedId()
    local pos, rot = v3(cfg.patient.pos), v3(cfg.patient.rot)
    AttachEntityToEntity(ped, obj, 0, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, false, false, false, false, 2, true)
    seat = { netId = netId, obj = obj, kind = kind }

    if kind == 'wheelchair' and not Ems.IsLocalDead() then
        playSitAnim(ped)
        Ems.Hint('equip_leave')
    end
    watchSeat(seat)
    Bridge.Notify(L('seated_you_' .. kind), 'info')
end)

RegisterNetEvent('pop_ems:client:unseat', function(place)
    local s = Ems.ClearSeat(true)
    local ped = PlayerPedId()
    if not s and IsEntityAttached(ped) and not (Ems.InAmbulance and Ems.InAmbulance()) then
        DetachEntity(ped, true, false)
    end
    if place == true and s and DoesEntityExist(s.obj) then
        local pos = GetOffsetFromEntityInWorldCoords(s.obj, 1.0, 0.0, 0.0)
        SetEntityCoords(ped, pos.x, pos.y, pos.z, false, false, false, false)
    end
end)

local function leaveSeat()
    local ok, data, extra = Ems.Request('pop_ems:leaveSeat')
    if not ok then return Ems.NotifyError(data, extra) end
    -- Le serveur envoie pop_ems:client:unseat(true).
end

------------------------------------------------------------------------
-- Touche équipement (G) : lâcher, poser le sac, ou se lever du fauteuil
------------------------------------------------------------------------

RegisterCommand('pop_ems_equip', function()
    if pushing then return Ems.ReleasePush(true) end
    if Ems.IsCarryingBag and Ems.IsCarryingBag() then
        return CreateThread(function() Ems.DropBag() end)
    end
    if seat and seat.kind == 'wheelchair' and not Ems.IsLocalDead() then
        CreateThread(leaveSeat)
    end
end, false)
RegisterKeyMapping('pop_ems_equip', L('keymap_equip'), 'keyboard', Config.EquipKey or 'G')

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local ped = PlayerPedId()
    local p = pushing
    pushing = nil
    if p and DoesEntityExist(p.obj) and IsEntityAttachedToEntity(p.obj, ped) then
        DetachEntity(p.obj, true, true)
    end
    if p then StopAnimTask(ped, PUSH_ANIM.dict, PUSH_ANIM.clip, 2.0) end
    local s = seat
    seat = nil
    if s then
        if IsEntityAttached(ped) then DetachEntity(ped, true, false) end
        if s.kind == 'wheelchair' then StopAnimTask(ped, SIT_ANIM.dict, SIT_ANIM.clip, 2.0) end
    end
end)
