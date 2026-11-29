-- luacheck: globals Mech
-- Véhicule proche (en service seulement) : options d'interaction placées selon les os du modèle.
-- Boucle à 500 ms, à pied ; aucun thread hors service.

local RES = GetCurrentResourceName()
local SCAN_RADIUS = 5.0
local OPTION_DISTANCE = 2.5
local POINT_DISTANCE = 1.6  -- capot, réservoir
local WHEEL_DISTANCE = 1.3  -- roue

local current = nil -- { veh, netId, targetId, points = { engine, tank, wheels = { [i] } } }
local loopRunning = false
local loopGen = 0

------------------------------------------------------------------------
-- Points de réparation (os en cache à l'ajout)
------------------------------------------------------------------------

-- Point = { bone = index } ou { offset = vec3 } (repli sur la boîte du modèle).
local function bonePoint(veh, names, fallback)
    for _, name in ipairs(names) do
        local idx = GetEntityBoneIndexByName(veh, name)
        if idx ~= -1 then return { bone = idx } end
    end
    return fallback and { offset = fallback } or nil
end

local function cachePoints(veh)
    local mn, mx = GetModelDimensions(GetEntityModel(veh))
    local points = {
        engine = bonePoint(veh, { 'engine', 'bonnet' }, vec3(0.0, mx.y, 0.0)),
        tank = bonePoint(veh, { 'petroltank' }, vec3(0.0, mn.y, 0.0)),
        door = bonePoint(veh, { 'door_dside_f', 'seat_dside_f' }, vec3(mn.x, 0.0, 0.0)),
        wheels = {},
    }
    for i = 0, 5 do
        points.wheels[i] = bonePoint(veh, { Mech.WHEEL_BONES[i] }, nil)
    end
    return points
end

local function pointCoords(veh, p)
    if p.bone then return GetWorldPositionOfEntityBone(veh, p.bone) end
    return GetOffsetFromEntityInWorldCoords(veh, p.offset.x, p.offset.y, p.offset.z)
end

local function near(veh, p, dist)
    if not p then return false end
    return #(GetEntityCoords(PlayerPedId()) - pointCoords(veh, p)) <= dist
end

------------------------------------------------------------------------
-- Conditions
------------------------------------------------------------------------

local function free()
    return not Bridge.IsBusy() and not Mech.busy
end

-- Devis en cours pour ce véhicule.
local function quoteFor(veh)
    local q = Mech.quote
    if not q or not current or current.veh ~= veh or q.netId ~= current.netId then return nil end
    return q
end

-- Système à réparer d'après le devis (état serveur figé), pas encore fait.
local function needsRepair(q, rtype)
    if q.done and q.done[rtype] then return false end
    local sys = q.systems and q.systems[rtype]
    return type(sys) == 'table' and sys.status ~= nil and sys.status ~= 'ok'
end

local function tyreBurst(q, wheel)
    if q.done and q.done[('tyre_%d'):format(wheel)] then return false end
    local tyres = q.systems and q.systems.tyres
    if type(tyres) ~= 'table' or type(tyres.burst) ~= 'table' then return false end
    for _, w in ipairs(tyres.burst) do
        if w == wheel then return true end
    end
    return false
end

------------------------------------------------------------------------
-- Options (construites une fois : voiture et moto ne diffèrent que par le nom des roues)
------------------------------------------------------------------------

local function repairOption(rtype, pointKey)
    return {
        label = L('target_repair', L('sys_' .. rtype)), icon = 'fas fa-wrench', distance = OPTION_DISTANCE,
        canInteract = function(veh)
            if not free() then return false end
            local q = quoteFor(veh)
            if not q or not needsRepair(q, rtype) then return false end
            return pointKey == nil or near(veh, current.points[pointKey], POINT_DISTANCE)
        end,
        onSelect = function(veh) CreateThread(function() Mech.Repair(veh, rtype) end) end,
    }
end

local function tyreOption(wheel, wheels)
    return {
        label = L('target_tyre', Mech.WheelLabel(wheel, wheels)), icon = 'fas fa-circle-dot', distance = OPTION_DISTANCE,
        canInteract = function(veh)
            if not free() then return false end
            local q = quoteFor(veh)
            if not q or not tyreBurst(q, wheel) then return false end
            return near(veh, current.points.wheels[wheel], WHEEL_DISTANCE)
        end,
        onSelect = function(veh) CreateThread(function() Mech.Repair(veh, 'tyre', wheel) end) end,
    }
end

local function buildOptions(wheels)
    local options = {
        {
            label = L('target_diagnose'), icon = 'fas fa-tablet-screen-button', distance = OPTION_DISTANCE,
            -- Seulement près de la porte conducteur : pas de prompt permanent sans système de ciblage.
            canInteract = function(veh)
                return free() and current ~= nil and current.veh == veh and near(veh, current.points.door, POINT_DISTANCE)
            end,
            onSelect = function(veh) CreateThread(function() Mech.Diagnose(veh) end) end,
        },
        {
            label = L('target_tablet'), icon = 'fas fa-file-invoice', distance = OPTION_DISTANCE,
            canInteract = function(veh) return free() and quoteFor(veh) ~= nil end,
            onSelect = function() CreateThread(Mech.ShowTablet) end,
        },
        repairOption('engine', 'engine'),
        repairOption('body', nil),
        repairOption('tank', 'tank'),
        repairOption('battery', 'engine'),
    }
    for i = 0, 5 do options[#options + 1] = tyreOption(i, wheels) end
    return options
end

local OPTIONS_CAR = buildOptions(4)
local OPTIONS_BIKE = buildOptions(2)

------------------------------------------------------------------------
-- Ajout / retrait
------------------------------------------------------------------------

local function removeCurrent()
    if not current then return end
    Bridge.Target.Remove(current.targetId)
    current = nil
    Mech.vehicle = nil
end

local function setCurrent(veh)
    removeCurrent()
    local netId = NetworkGetEntityIsNetworked(veh) and NetworkGetNetworkIdFromEntity(veh) or nil
    if not netId then return end
    local options = GetVehicleNumberOfWheels(veh) == 2 and OPTIONS_BIKE or OPTIONS_CAR
    current = { veh = veh, netId = netId, points = cachePoints(veh) }
    current.targetId = Bridge.Target.AddLocalEntity(veh, options)
    Mech.vehicle = veh
end

local function nearestVehicle(pos)
    local best, bestDist = nil, SCAN_RADIUS
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local d = #(pos - GetEntityCoords(veh))
        if d <= bestDist then best, bestDist = veh, d end
    end
    return best
end

------------------------------------------------------------------------
-- Boucle (seulement en service)
------------------------------------------------------------------------

function Mech.UpdateVehicleLoop()
    if not Mech.onDuty then
        loopRunning = false
        removeCurrent()
        return
    end
    if loopRunning then return end
    loopRunning = true
    loopGen = loopGen + 1
    local gen = loopGen
    CreateThread(function()
        while loopRunning and Mech.onDuty and gen == loopGen do
            local ped = PlayerPedId()
            local veh = nil
            if not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) then
                veh = nearestVehicle(GetEntityCoords(ped))
            end
            if veh ~= (current and current.veh) then
                if veh then setCurrent(veh) else removeCurrent() end
            elseif current and not DoesEntityExist(current.veh) then
                removeCurrent()
            end
            Wait(500)
        end
        if gen == loopGen then
            loopRunning = false
            removeCurrent()
        end
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    loopRunning = false
    removeCurrent()
end)
