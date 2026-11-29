-- pop_impound, client : état du job, véhicule proche, options « Mettre en fourrière » et
-- « Charger sur la dépanneuse », sous-menu des motifs. Thread actif seulement avec le job.

local SCAN_RADIUS = 5.0 -- m, véhicule le plus proche à pied
local SCAN_DELAY = 1000 -- ms

local hasJob = false
local running = false
local current = nil -- véhicule qui porte les options 'vehicle'

local function notifyError(err)
    Bridge.Notify(L(err or 'error'), 'error')
end

------------------------------------------------------------------------
-- Job (même format que Config.Jobs : { job = grade minimum } ou { 'job', ... })
------------------------------------------------------------------------

local function allowed(job)
    if type(job) ~= 'table' or not job.name then return false end
    if Config.RequireDuty and not job.onDuty then return false end
    local grade = tonumber(job.grade) or 0
    for k, v in pairs(Config.Jobs) do
        local name, minGrade = k, tonumber(v) or 0
        if type(k) == 'number' then name, minGrade = v, 0 end
        if job.name == name and grade >= minGrade then return true end
    end
    return false
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

local function impound(veh, reason)
    if not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh) then return notifyError('error') end
    local ok, err = Callback.Await('pop_impound:begin', 'impound', VehToNet(veh))
    if not ok then return notifyError(err) end
    if not Gesture.Run('ticket', L('progress_impound'), Config.Impound.Duration, { face = veh }) then return end

    ok, err = Callback.Await('pop_impound:finish', reason)
    if not ok then return notifyError(err) end
    -- Succès : le serveur notifie l'agent et supprime le véhicule.
    if current == veh then
        Menu.Clear('vehicle')
        current = nil
    end
end

-- Dernière dépanneuse du joueur, à portée du véhicule visé.
local function lastTowTruck(veh)
    local tow = GetVehiclePedIsIn(PlayerPedId(), true)
    if tow == 0 or tow == veh or not Tow.IsTowTruck(tow) then return nil end
    if #(GetEntityCoords(tow) - GetEntityCoords(veh)) > Config.Tow.MaxDistance then return nil end
    return tow
end

local vehicleOptions = {
    {
        label = L('action_impound'),
        icon = 'fas fa-truck-ramp-box',
        distance = Config.Impound.Distance,
        canInteract = function(veh)
            return veh ~= nil and not Bridge.IsBusy() and GetPedInVehicleSeat(veh, -1) == 0
        end,
        onSelect = function(veh)
            if not veh or not DoesEntityExist(veh) then return end
            Menu.Sub('vehicle', veh, Menu.Reasons('vehicle', Config.Impound.Distance, function(reason)
                impound(veh, reason)
            end), 15000)
        end,
    },
    {
        label = L('action_tow'),
        icon = 'fas fa-link',
        distance = Config.Impound.Distance,
        canInteract = function(veh)
            return veh ~= nil and not Bridge.IsBusy() and not Tow.IsTowing() and lastTowTruck(veh) ~= nil
        end,
        onSelect = Menu.Async(function(veh)
            if not veh or not DoesEntityExist(veh) then return end
            local tow = lastTowTruck(veh)
            if not tow then return notifyError('no_tow_truck') end
            Tow.Load(veh, tow)
        end),
    },
}

------------------------------------------------------------------------
-- Véhicule le plus proche (1000 ms, seulement avec le job)
------------------------------------------------------------------------

local function nearestVehicle(ped)
    if IsPedInAnyVehicle(ped, false) then return nil end
    local pos = GetEntityCoords(ped)
    local towed = Tow.Vehicle()
    local best, bestDist = nil, SCAN_RADIUS
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if veh ~= towed then
            local d = #(pos - GetEntityCoords(veh))
            if d <= bestDist and not Tow.IsTowTruck(veh) then best, bestDist = veh, d end
        end
    end
    return best
end

local function clearVehicle()
    if current or Menu.Entity('vehicle') then Menu.Clear('vehicle') end
    current = nil
end

local function startScan()
    if running then return end
    running = true
    CreateThread(function()
        while hasJob do
            local veh = nearestVehicle(PlayerPedId())
            if current and not DoesEntityExist(current) then clearVehicle() end
            if veh ~= current and not Menu.IsSub('vehicle') then
                if veh then
                    Menu.Set('vehicle', veh, vehicleOptions)
                    current = veh
                else
                    clearVehicle()
                end
            end
            Wait(SCAN_DELAY)
        end
        clearVehicle()
        running = false
    end)
end

local function refresh(job)
    hasJob = allowed(job)
    if hasJob then
        startScan()
    else
        clearVehicle()
    end
end

Bridge.OnPlayerLoaded(function()
    refresh(Bridge.GetJob())
end)

Bridge.OnJobUpdate(function(job)
    refresh(job)
end)
