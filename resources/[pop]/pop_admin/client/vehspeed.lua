-- Menu admin > Véhicules > Vitesse max : change vraiment la vitesse du véhicule où l'on conduit.
-- 1) fiche du véhicule : vitesse max et force du moteur (ou poussée pour un avion) proportionnelles,
--    pour sentir l'accélération ; 2) aide à l'accélération quand le moteur seul ne suffit plus ;
-- 3) plafond exact. Tout revient à l'origine avec « D'origine » ou en quittant le véhicule.

local active = nil -- { veh, kmh, orig = { flat, force, thrust }, plane }

local function getF(veh, class, field)
    local ok, v = pcall(GetVehicleHandlingFloat, veh, class, field)
    return ok and v or nil
end

local function restore()
    if not active then return end
    local veh, o = active.veh, active.orig
    if DoesEntityExist(veh) then
        if o.flat then SetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveMaxFlatVel', o.flat) end
        if o.force then SetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveForce', o.force) end
        if o.thrust then SetVehicleHandlingFloat(veh, 'CFlyingHandlingData', 'fThrust', o.thrust) end
        ModifyVehicleTopSpeed(veh, 1.0)
        SetVehicleCheatPowerIncrease(veh, 1.0)
        SetEntityMaxSpeed(veh, 1000.0)
    end
    active = nil
end

function AdminSetVehicleSpeed(kmh)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then
        return AdminNotify(L('not_in_vehicle'), 'error')
    end
    if active and active.veh ~= veh then restore() end
    if kmh <= 0 then
        restore()
        return AdminNotify(L('veh_speed_reset'), 'success')
    end

    local first = not active
    if first then
        active = {
            veh = veh,
            plane = IsThisModelAPlane(GetEntityModel(veh)) or IsThisModelAHeli(GetEntityModel(veh)),
            orig = {
                flat = getF(veh, 'CHandlingData', 'fInitialDriveMaxFlatVel'),
                force = getF(veh, 'CHandlingData', 'fInitialDriveForce'),
                thrust = getF(veh, 'CFlyingHandlingData', 'fThrust'),
            },
            base = math.max(GetVehicleEstimatedMaxSpeed(veh) * 3.6, 60.0),
        }
    end
    active.kmh = kmh

    local o = active.orig
    local ratio = math.max(0.3, math.min(kmh / active.base, 6.0))
    if o.flat then SetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveMaxFlatVel', kmh) end
    if o.force then SetVehicleHandlingFloat(veh, 'CHandlingData', 'fInitialDriveForce', o.force * math.max(1.0, ratio)) end
    if active.plane and o.thrust and o.thrust > 0.0 then
        SetVehicleHandlingFloat(veh, 'CFlyingHandlingData', 'fThrust', o.thrust * math.max(1.0, ratio))
    end
    ModifyVehicleTopSpeed(veh, 1.0) -- applique la nouvelle fiche
    SetEntityMaxSpeed(veh, kmh / 3.6)
    AdminNotify(L('veh_speed_set', kmh), 'success')
    print(('[pop_admin] vitesse %d km/h (origine %d km/h, avion %s)'):format(kmh, math.floor(active.base), tostring(active.plane)))

    if not first then return end
    CreateThread(function()
        while active and active.veh == veh do
            Wait(0)
            if not DoesEntityExist(veh) or GetVehiclePedIsIn(PlayerPedId(), false) ~= veh then
                restore()
                break
            end
            local target = active.kmh / 3.6
            local speed = GetEntitySpeed(veh)
            local r = active.kmh / active.base
            SetVehicleCheatPowerIncrease(veh, math.max(1.0, math.min(r, 6.0))) -- accélération ressentie
            if speed > target + 0.5 then
                -- Plafond exact (le jeu peut dépasser en descente ou en piqué).
                local v = GetEntityVelocity(veh)
                local k = target / speed
                SetEntityVelocity(veh, v.x * k, v.y * k, v.z * k)
            elseif r > 1.0 and speed > active.base / 3.6 * 0.85 and speed < target then
                -- Au-delà de ce que le moteur d'origine sait faire : aide dans l'axe du véhicule.
                local gas
                if active.plane then
                    gas = IsControlPressed(0, 87) and IsEntityInAir(veh)
                else
                    gas = IsControlPressed(0, 71) and IsVehicleOnAllWheels(veh)
                end
                if gas then
                    local accel = active.plane and 25.0 or 8.0
                    local v = GetEntityVelocity(veh)
                    local f = GetEntityForwardVector(veh)
                    local add = accel * GetFrameTime()
                    SetEntityVelocity(veh, v.x + f.x * add, v.y + f.y * add, v.z + f.z * add)
                end
            end
        end
    end)
end
