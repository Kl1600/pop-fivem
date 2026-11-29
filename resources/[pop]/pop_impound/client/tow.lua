-- pop_impound, client : dépanneuse (attache / détache, état du remorquage, options de la dépanneuse)
-- et exports IsTowing / GetTowedVehicle. Le serveur valide chaque étape.

Tow = {}

local UNTOW_DURATION = 3000 -- ms
local state = nil           -- { tow, veh, netId }
local offsets = nil         -- [hash 32 bits non signé] = vec3 (Config.Tow.Models)

------------------------------------------------------------------------
-- Modèles de dépanneuse
------------------------------------------------------------------------

local function towOffset(entity)
    if not offsets then
        offsets = {}
        for model, offset in pairs(Config.Tow.Models) do
            offsets[joaat(model) & 0xFFFFFFFF] = offset
        end
    end
    return offsets[GetEntityModel(entity) & 0xFFFFFFFF]
end

function Tow.IsTowTruck(entity)
    return entity ~= 0 and DoesEntityExist(entity) and towOffset(entity) ~= nil
end

function Tow.IsTowing()
    return state ~= nil
end

function Tow.Vehicle()
    return state and state.veh or nil
end

--- Lot dont la zone de dépôt contient la dépanneuse (nil sinon).
function Tow.DropLot(tow)
    if not tow or not DoesEntityExist(tow) then return nil end
    local pos = GetEntityCoords(tow)
    for _, lot in ipairs(Config.Lots) do
        if lot.drop and #(pos - lot.drop.coords) <= lot.drop.radius then return lot end
    end
    return nil
end

local function notifyError(err)
    Bridge.Notify(L(err or 'error'), 'error')
end

------------------------------------------------------------------------
-- État
------------------------------------------------------------------------

local function reset()
    if state then Menu.Clear('tow') end
    state = nil
end

local function detach(veh)
    if not veh or not DoesEntityExist(veh) then return end
    Vehicle.RequestControl(veh, 2000)
    DetachEntity(veh, true, true)
end

-- Surveillance (2000 ms) pendant le remorquage seulement.
local function watch(current)
    CreateThread(function()
        while state == current do
            Wait(2000)
            if state ~= current then break end
            if not DoesEntityExist(current.tow) or not DoesEntityExist(current.veh) then reset() end
        end
    end)
end

------------------------------------------------------------------------
-- Actions sur la dépanneuse
------------------------------------------------------------------------

local function unload()
    local current = state
    if not current then return notifyError('not_towing') end
    if not Gesture.Run('remote', L('progress_untow'), UNTOW_DURATION, { tow = current.tow, face = current.tow }) then return end

    local ok, err = Callback.Await('pop_impound:untow')
    if not ok then return notifyError(err) end
    if state ~= current then return end

    local veh, tow = current.veh, current.tow
    reset()
    if DoesEntityExist(veh) and DoesEntityExist(tow) then
        detach(veh)
        local pos = GetOffsetFromEntityInWorldCoords(tow, 0.0, -8.0, 0.0)
        SetEntityCoords(veh, pos.x, pos.y, pos.z, false, false, false, false)
        SetEntityHeading(veh, GetEntityHeading(tow))
        SetVehicleOnGroundProperly(veh)
    end
    Bridge.Notify(L('tow_unloaded'), 'success')
end

local function drop(reason)
    local current = state
    if not current then return notifyError('not_towing') end
    if not Tow.DropLot(current.tow) then return notifyError('drop_too_far') end

    local ok, err = Callback.Await('pop_impound:begin', 'drop', current.netId)
    if not ok then return notifyError(err) end
    if not Gesture.Run('ticket', L('progress_drop'), Config.Impound.DropDuration, { face = current.tow }) then return end

    ok, err = Callback.Await('pop_impound:finish', reason)
    if not ok then return notifyError(err) end
    -- Succès : le serveur supprime le véhicule et envoie pop_impound:client:forceDetach.
end

local towOptions = {
    {
        label = L('action_untow'),
        icon = 'fas fa-link-slash',
        distance = Config.Impound.Distance,
        canInteract = function() return state ~= nil and not Bridge.IsBusy() end,
        onSelect = Menu.Async(unload),
    },
    {
        label = L('action_drop'),
        icon = 'fas fa-square-parking',
        distance = Config.Impound.Distance,
        canInteract = function(entity)
            return state ~= nil and not Bridge.IsBusy() and Tow.DropLot(entity or state.tow) ~= nil
        end,
        onSelect = function(entity)
            local tow = entity or (state and state.tow)
            if not tow then return end
            Menu.Sub('tow', tow, Menu.Reasons('tow', Config.Impound.Distance, drop), 15000)
        end,
    },
}

------------------------------------------------------------------------
-- Chargement (appelé depuis l'option action_tow du véhicule)
------------------------------------------------------------------------

local function attach(veh, tow)
    local offset = towOffset(tow)
    if not offset or not DoesEntityExist(veh) or not DoesEntityExist(tow) then return false end
    Vehicle.RequestControl(veh, 2000)
    AttachEntityToEntity(veh, tow, GetEntityBoneIndexByName(tow, 'bodyshell'), offset.x, offset.y, offset.z,
        0.0, 0.0, 0.0, false, false, true, false, 20, true)
    Wait(100)
    return IsEntityAttachedToEntity(veh, tow)
end

function Tow.Load(veh, tow)
    if state then return notifyError('already_towing') end
    if not Tow.IsTowTruck(tow) then return notifyError('no_tow_truck') end
    if not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh) or not NetworkGetEntityIsNetworked(tow) then
        return notifyError('cannot_tow')
    end
    local vehNetId, towNetId = VehToNet(veh), VehToNet(tow)

    local ok, err = Callback.Await('pop_impound:begin', 'tow', vehNetId, towNetId)
    if not ok then return notifyError(err) end
    if not Gesture.Run('remote', L('progress_tow'), Config.Tow.LoadDuration, { tow = tow, face = veh }) then return end

    ok, err = Callback.Await('pop_impound:finish')
    if not ok then return notifyError(err) end
    if state then return end
    if not attach(veh, tow) then
        -- Attache ratée : le serveur libère le remorquage, sinon le dépanneur resterait bloqué.
        if DoesEntityExist(veh) and IsEntityAttached(veh) then DetachEntity(veh, true, true) end
        Callback.Await('pop_impound:untow')
        return notifyError('cannot_tow')
    end

    state = { tow = tow, veh = veh, netId = vehNetId }
    Menu.Set('tow', tow, towOptions)
    watch(state)
    Bridge.Notify(L('tow_loaded'), 'success')
end

------------------------------------------------------------------------
-- Serveur : fin ou annulation du remorquage
------------------------------------------------------------------------

RegisterNetEvent('pop_impound:client:forceDetach', function(vehNetId)
    if not state then return end
    local veh = state.veh
    if (not veh or not DoesEntityExist(veh)) and tonumber(vehNetId) and NetworkDoesNetworkIdExist(vehNetId) then
        veh = NetToVeh(vehNetId)
    end
    if veh and DoesEntityExist(veh) and IsEntityAttached(veh) then detach(veh) end
    reset()
end)

------------------------------------------------------------------------
-- Exports
------------------------------------------------------------------------

exports('IsTowing', function()
    return state ~= nil, state and state.netId or nil
end)

exports('GetTowedVehicle', function()
    if state and DoesEntityExist(state.veh) then return state.veh end
    return nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not state then return end
    local veh = state.veh
    state = nil
    if veh and DoesEntityExist(veh) and IsEntityAttached(veh) then DetachEntity(veh, true, true) end
end)
