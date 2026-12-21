-- pop_flycar: client. Staff alt-click (third eye) their vehicle -> "Faire voler": the vehicle
-- flies, driven with the usual vehicle keys. Same option again (or /vol) -> back to normal.
-- One check every 500 ms when not flying; the flight loop runs only for the driver of a flying
-- vehicle. (Véhicule volant pour le staff.)

local cfg = Config.Flight
local staff = false

local function useUnbbound()
    return Config.Unbbound ~= false and GetResourceState('unbbound') == 'started'
end

local function notify(msg, kind)
    if useUnbbound() and pcall(function() exports.unbbound:Notify(msg, kind or 'info') end) then return end
    Bridge.Notify(msg, kind or 'info')
end
RegisterNetEvent('pop_flycar:client:notify', notify)

local function refreshStaff()
    staff = Callback.Await('pop_flycar:isStaff') == true
end

local function flying(veh)
    return veh ~= 0 and DoesEntityExist(veh) and Entity(veh).state.popFly == true
end

local function canFly(veh)
    return veh ~= 0 and not (Config.BlockedClasses or {})[GetVehicleClass(veh)]
end

local function toggle(veh)
    if not staff then return notify(L('no_permission'), 'error') end
    if not canFly(veh) then return notify(L('cannot_fly'), 'error') end
    if not NetworkGetEntityIsNetworked(veh) then NetworkRegisterEntityAsNetworked(veh) end
    TriggerServerEvent('pop_flycar:server:toggle', NetworkGetNetworkIdFromEntity(veh))
end

------------------------------------------------------------------------
-- Alt-click / third eye on every vehicle (staff only)
------------------------------------------------------------------------
local function addTarget()
    if GetResourceState('ox_target') == 'started' then
        exports.ox_target:addGlobalVehicle({
            {
                name = 'pop_flycar_on', icon = 'fa-solid fa-plane-up', label = L('target_on'), distance = 4.0,
                canInteract = function(entity) return staff and canFly(entity) and not flying(entity) end,
                onSelect = function(data) toggle(data.entity) end,
            },
            {
                name = 'pop_flycar_off', icon = 'fa-solid fa-plane-arrival', label = L('target_off'), distance = 4.0,
                canInteract = function(entity) return staff and flying(entity) end,
                onSelect = function(data) toggle(data.entity) end,
            },
        })
        return 'ox'
    elseif GetResourceState('qb-target') == 'started' then
        exports['qb-target']:AddGlobalVehicle({
            options = {
                {
                    icon = 'fas fa-plane-up', label = L('target_on'),
                    canInteract = function(entity) return staff and canFly(entity) and not flying(entity) end,
                    action = function(entity) toggle(entity) end,
                },
                {
                    icon = 'fas fa-plane-arrival', label = L('target_off'),
                    canInteract = function(entity) return staff and flying(entity) end,
                    action = function(entity) toggle(entity) end,
                },
            },
            distance = 4.0,
        })
        return 'qb'
    end
end

------------------------------------------------------------------------
-- Command / key: the vehicle you drive, else the closest one within 5 m
------------------------------------------------------------------------
if Config.Command then
    RegisterCommand(Config.Command, function()
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh == 0 then
            local p = GetEntityCoords(ped)
            veh = GetClosestVehicle(p.x, p.y, p.z, 5.0, 0, 70)
        end
        if veh == 0 then return notify(L('no_vehicle'), 'error') end
        toggle(veh)
    end, false)
    RegisterKeyMapping(Config.Command, L('key_label'), 'keyboard', Config.DefaultKey or '')
end

------------------------------------------------------------------------
-- Flight
------------------------------------------------------------------------
local DISABLED = { 71, 72, 59, 60, 61, 62, 76, 36, 21, 73 }

local function fly(veh)
    local vx, vy, vz = 0.0, 0.0, 0.0
    local heading = GetEntityHeading(veh)
    SetVehicleGravity(veh, false)
    notify(L('controls'), 'info')
    while flying(veh) do
        local ped = PlayerPedId()
        if GetPedInVehicleSeat(veh, -1) ~= ped then
            -- Driver left: it stays where it is while this client still controls it.
            if NetworkHasControlOfEntity(veh) and #(GetEntityCoords(ped) - GetEntityCoords(veh)) < 150.0 then
                SetEntityVelocity(veh, 0.0, 0.0, 0.0)
                Wait(0)
            else
                break
            end
        else
            for _, c in ipairs(DISABLED) do DisableControlAction(0, c, true) end
            local dt = GetFrameTime()
            local fwd = GetDisabledControlNormal(0, 71) - GetDisabledControlNormal(0, 72)
            local turn = GetDisabledControlNormal(0, 59)
            local up = (IsDisabledControlPressed(0, 76) and 1.0 or 0.0) - (IsDisabledControlPressed(0, 36) and 1.0 or 0.0)
            local speed = IsDisabledControlPressed(0, 21) and cfg.boost or cfg.speed

            heading = (heading - turn * cfg.turn * dt) % 360.0
            local h = math.rad(heading)
            local tx, ty, tz = -math.sin(h) * fwd * speed, math.cos(h) * fwd * speed, up * cfg.climb
            local k = math.min(1.0, cfg.smoothing * dt)
            vx, vy, vz = vx + (tx - vx) * k, vy + (ty - vy) * k, vz + (tz - vz) * k

            SetEntityRotation(veh, -fwd * cfg.tilt, 0.0, heading, 2, true)
            SetEntityVelocity(veh, vx, vy, vz)
            Wait(0)
        end
    end
    if DoesEntityExist(veh) then SetVehicleGravity(veh, true) end
end

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    refreshStaff()
    addTarget()
    local lastRefresh = GetGameTimer()
    while true do
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == PlayerPedId() and flying(veh) then
            fly(veh)
        end
        if GetGameTimer() - lastRefresh > 300000 then
            lastRefresh = GetGameTimer()
            refreshStaff()
        end
        Wait(500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh ~= 0 then SetVehicleGravity(veh, true) end
    if GetResourceState('ox_target') == 'started' then
        pcall(function() exports.ox_target:removeGlobalVehicle({ 'pop_flycar_on', 'pop_flycar_off' }) end)
    end
end)
