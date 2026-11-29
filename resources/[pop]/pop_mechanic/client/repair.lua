-- luacheck: globals Mech
-- Diagnostic, réparation pièce par pièce, application des natives (applyRepair).
-- Le client ne décide rien : il demande, le serveur valide et renvoie la valeur.

local REPAIR_TYPES = { engine = true, body = true, tyre = true, tank = true, battery = true }
local GUARD_DISTANCE = 2.0

local function netIdOf(veh)
    if not veh or not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh) then return nil end
    return NetworkGetNetworkIdFromEntity(veh)
end

local function vehicleModel(veh)
    local name = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
    local label = GetLabelText(name)
    return (label and label ~= 'NULL') and label or name
end

local function vehicleFuel(veh)
    local fuel = Entity(veh).state.fuel
    fuel = tonumber(fuel) or GetVehicleFuelLevel(veh)
    return math.floor((fuel or 0) + 0.5)
end

------------------------------------------------------------------------
-- Diagnostic
------------------------------------------------------------------------

function Mech.Diagnose(veh)
    if Mech.busy or Bridge.IsBusy() then return end
    local netId = netIdOf(veh)
    if not netId then return Mech.Error('no_vehicle') end
    Mech.busy = true

    Mech.Gesture.Play('tablet', veh)
    local done = Bridge.Progress(L('progress_diagnose'), Config.Diagnostic.duration, Mech.PROGRESS_OPTS)
    if not done then
        Mech.Gesture.Stop(false)
        Mech.busy = false
        return
    end

    local ok, diag, arg = Callback.Await('pop_mechanic:diagnose', netId)
    if not ok or type(diag) ~= 'table' then
        Mech.Error(ok == nil and 'error' or diag, arg)
        Mech.Gesture.Stop(false)
        Mech.busy = false
        return
    end

    -- Succès : bip, porte refermée, la tablette reste en main.
    Mech.Sound(Mech.Gesture.EndSound('tablet'), false)
    Mech.Gesture.CloseDoor()
    if DoesEntityExist(veh) then
        diag.model = vehicleModel(veh)
        diag.fuel = vehicleFuel(veh)
        diag.wheels = GetVehicleNumberOfWheels(veh)
    end
    diag.netId = netId
    diag.done = {}
    Mech.quote = diag
    Mech.OpenTablet()
    Mech.busy = false
end

--- Rouvre la tablette du devis en cours (geste sans progression).
function Mech.ShowTablet()
    if Mech.busy or Bridge.IsBusy() or not Mech.quote then return end
    Mech.busy = true
    Mech.Gesture.Play('tablet')
    Mech.OpenTablet()
    Mech.busy = false
end

------------------------------------------------------------------------
-- Réparation
------------------------------------------------------------------------

local function doneKey(rtype, wheel)
    return rtype == 'tyre' and ('tyre_%d'):format(wheel) or rtype
end

local function repairLabel(rtype, wheel)
    if rtype == 'tyre' then
        return L('line_tyre', Mech.WheelLabel(wheel, Mech.quote and Mech.quote.wheels))
    end
    return L('sys_' .. rtype)
end

function Mech.Repair(veh, rtype, wheel)
    if Mech.busy or Bridge.IsBusy() or not REPAIR_TYPES[rtype] then return end
    if rtype ~= 'tyre' then wheel = nil end
    local netId = netIdOf(veh)
    if not netId then return Mech.Error('no_vehicle') end
    Mech.busy = true

    -- 1. Demande au serveur (job, distance, pièce, état réel).
    local ok, res, arg = Callback.Await('pop_mechanic:startRepair', netId, rtype, wheel)
    if ok == nil then
        -- Réponse perdue : on libère la réservation côté serveur.
        Callback.Trigger('pop_mechanic:cancelRepair', function() end)
    end
    if not ok then
        if res == 'missing_item' and Config.Repairs[rtype] then
            Mech.Error('missing_item', Config.Repairs[rtype].label)
        else
            Mech.Error(ok == nil and 'error' or res, arg)
        end
        Mech.busy = false
        return
    end
    local duration = tonumber(res) or (Config.Repairs[rtype] and Config.Repairs[rtype].duration) or 5000

    -- 2. Geste : porte, outils au sol, outil en main, son en boucle.
    Mech.Gesture.Play(rtype, veh, wheel)

    -- 3. Garde : véhicule disparu ou déplacé.
    local guard, gone = true, false
    local origin = GetEntityCoords(veh)
    CreateThread(function()
        while guard do
            Wait(250)
            if not guard then break end
            if not DoesEntityExist(veh) or #(GetEntityCoords(veh) - origin) > GUARD_DISTANCE then
                gone = true
                Bridge.CancelProgress()
                break
            end
        end
    end)

    -- 4. Progression.
    local done = Bridge.Progress(L('progress_' .. rtype), duration, Mech.PROGRESS_OPTS)
    guard = false

    -- 5. Validation ou annulation.
    local fok, value, farg
    if done then
        fok, value, farg = Callback.Await('pop_mechanic:finishRepair', netId, rtype, wheel)
    else
        Callback.Await('pop_mechanic:cancelRepair')
    end

    -- 6. Outils ramassés.
    Mech.Sound(nil)
    Mech.Gesture.Stop(true)
    Mech.busy = false

    -- 7. Résultat.
    if gone then
        Mech.Error('vehicle_gone')
    elseif done and fok then
        if Mech.quote and Mech.quote.netId == netId then
            Mech.quote.done[doneKey(rtype, wheel)] = true
        end
        value = tonumber(value) or 1000
        if (rtype == 'engine' or rtype == 'body') and value < 1000 then
            Bridge.Notify(L('repair_partial'), 'warning')
        else
            Bridge.Notify(L('repair_done', repairLabel(rtype, wheel)), 'success')
        end
    elseif done then
        if value == 'missing_item' and Config.Repairs[rtype] then
            Mech.Error('missing_item', Config.Repairs[rtype].label)
        else
            Mech.Error(fok == nil and 'error' or value, farg)
        end
    end
end

------------------------------------------------------------------------
-- Application (serveur -> propriétaire réseau et mécano)
------------------------------------------------------------------------

RegisterNetEvent('pop_mechanic:client:applyRepair', function(netId, rtype, wheel, value)
    if math.type(netId) ~= 'integer' or not REPAIR_TYPES[rtype] then return end
    value = tonumber(value)
    if not value then return end
    value = math.max(0.0, math.min(1000.0, value + 0.0))

    CreateThread(function()
        if not NetworkDoesNetworkIdExist(netId) then return end
        local veh = NetToVeh(netId)
        if not veh or veh == 0 or not DoesEntityExist(veh) then return end

        -- Sans contrôle : chez le mécano seulement, 1 s max ; sinon le propriétaire applique.
        if not NetworkHasControlOfEntity(veh) then
            if not Mech.isMechanic or not Mech.RequestControl(veh, 1000) then return end
        end

        if rtype == 'engine' then
            SetVehicleEngineHealth(veh, value)
            SetVehicleUndriveable(veh, false)
        elseif rtype == 'body' then
            SetVehicleBodyHealth(veh, value)
            if value >= 1000.0 then SetVehicleDeformationFixed(veh) end
        elseif rtype == 'tank' or rtype == 'battery' then
            SetVehiclePetrolTankHealth(veh, value)
        elseif rtype == 'tyre' then
            local w = tonumber(wheel)
            if w and w >= 0 and w <= 5 then SetVehicleTyreFixed(veh, math.floor(w)) end
        end
    end)
end)
