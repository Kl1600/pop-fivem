-- Avions de chasse : vitesse max relevée et plafonnée à Config.MaxSpeed.
-- Rien ne tourne à pied : une vérification par seconde, puis une boucle seulement aux commandes d'un chasseur.

local jets = {}
for _, name in ipairs(Config.Jets) do jets[joaat(name)] = true end

local maxMs = Config.MaxSpeed / 3.6
local tuned = {} -- véhicule -> poussée d'origine

local function tune(veh)
    if tuned[veh] then return end
    local base = GetVehicleHandlingFloat(veh, 'CFlyingHandlingData', 'fThrust')
    tuned[veh] = base
    if base and base > 0.0 and Config.ThrustMultiplier ~= 1.0 then
        SetVehicleHandlingFloat(veh, 'CFlyingHandlingData', 'fThrust', base * Config.ThrustMultiplier)
    end
    -- La vitesse max d'un véhicule vient aussi de sa fiche (fInitialDriveMaxFlatVel) : on la relève.
    SetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveMaxFlatVel', Config.MaxSpeed)
    ModifyVehicleTopSpeed(veh, 1.0)
    SetEntityMaxSpeed(veh, maxMs)
end

local function restore(veh)
    local base = tuned[veh]
    tuned[veh] = nil
    if base and DoesEntityExist(veh) then
        SetVehicleHandlingFloat(veh, 'CFlyingHandlingData', 'fThrust', base)
    end
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and jets[GetEntityModel(veh)] and GetPedInVehicleSeat(veh, -1) == ped then
            tune(veh)
            -- Aux commandes : plafond et aide à l'accélération à chaque image.
            while GetVehiclePedIsIn(ped, false) == veh and GetPedInVehicleSeat(veh, -1) == ped and DoesEntityExist(veh) do
                Wait(0)
                local speed = GetEntitySpeed(veh)
                if speed > maxMs then
                    local v = GetEntityVelocity(veh)
                    local k = maxMs / speed
                    SetEntityVelocity(veh, v.x * k, v.y * k, v.z * k)
                elseif Config.Boost > 0.0 and IsEntityInAir(veh) and GetIsVehicleEngineRunning(veh)
                    and IsControlPressed(0, 87) then -- gaz (W en avion), seulement en vol
                    -- Accélération directe dans l'axe de l'avion : Config.Boost m/s² en plus.
                    local v = GetEntityVelocity(veh)
                    local f = GetEntityForwardVector(veh)
                    local add = Config.Boost * GetFrameTime()
                    SetEntityVelocity(veh, v.x + f.x * add, v.y + f.y * add, v.z + f.z * add)
                end
            end
            restore(veh)
        end
        Wait(1000)
    end
end)
