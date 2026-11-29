-- pop_vehicleshop : caméra du showroom, véhicule d'exposition local (non réseau), stats.
-- luacheck: globals VS Preview

Preview = { cam = nil, veh = nil, shop = nil, request = 0, color = 1, heading = nil }

local function clampPct(v)
    v = math.floor(v + 0.5)
    if v < 0 then return 0 end
    if v > 100 then return 100 end
    return v
end

local function deleteVehicle()
    local veh = Preview.veh
    Preview.veh = nil
    if veh and DoesEntityExist(veh) then
        SetEntityAsMissionEntity(veh, true, true)
        DeleteVehicle(veh)
        if DoesEntityExist(veh) then DeleteEntity(veh) end
    end
end

--- Stats lues par natives (fiche du catalogue).
function Preview.Stats(hash)
    local ms = GetVehicleModelEstimatedMaxSpeed(hash)
    local speed = Config.SpeedUnit == 'mph' and ms * 2.236936 or ms * 3.6
    return {
        speed = math.floor(speed + 0.5),
        speedPct = clampPct(ms / 90.0 * 100),
        accelPct = clampPct(GetVehicleModelAcceleration(hash) / 0.5 * 100),
        brakePct = clampPct(GetVehicleModelMaxBraking(hash) / 1.5 * 100),
        seats = GetVehicleModelNumberOfSeats(hash),
    }
end

function Preview.Start(shop)
    Preview.Stop()
    Preview.shop, Preview.color, Preview.heading = shop, 1, shop.display.w

    local c = shop.camera
    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', c.coords.x, c.coords.y, c.coords.z,
        0.0, 0.0, 0.0, c.fov or 50.0, false, 0)
    PointCamAtCoord(cam, shop.display.x, shop.display.y, shop.display.z + 0.5)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 300, true, true)
    Preview.cam = cam
end

--- Affiche `model` sur le point d'exposition. Renvoie les stats, ou nil en cas d'échec.
--- Seule la dernière demande crée un véhicule (sélections rapides).
function Preview.Show(model, colorIndex)
    local shop = Preview.shop
    if not shop then return nil end
    Preview.request = Preview.request + 1
    local req = Preview.request
    if Config.Colors[colorIndex] then Preview.color = colorIndex end

    local hash = GetHashKey(model)
    if not VS.LoadModel(hash) then return nil end

    -- Une autre sélection (ou la fermeture) est arrivée pendant le chargement.
    if req ~= Preview.request or Preview.shop ~= shop then
        local stats = Preview.Stats(hash)
        SetModelAsNoLongerNeeded(hash)
        return stats
    end

    deleteVehicle()
    local d = shop.display
    local veh = CreateVehicle(hash, d.x, d.y, d.z, Preview.heading or d.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not veh or veh == 0 then return nil end

    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleNumberPlateText(veh, L('plate_test'))
    VS.ApplyColor(veh, Preview.color)
    Preview.veh = veh

    return Preview.Stats(hash)
end

function Preview.SetColor(index)
    if not Config.Colors[index] then return false end
    Preview.color = index
    VS.ApplyColor(Preview.veh, index)
    return true
end

function Preview.Rotate(delta)
    local veh = Preview.veh
    if not veh or not DoesEntityExist(veh) then return end
    local heading = (GetEntityHeading(veh) + delta) % 360.0
    SetEntityHeading(veh, heading)
    Preview.heading = heading
end

function Preview.Stop()
    Preview.request = Preview.request + 1 -- annule un chargement en cours
    Preview.shop = nil
    deleteVehicle()
    if Preview.cam then
        RenderScriptCams(false, true, 300, true, true)
        DestroyCam(Preview.cam, false)
        Preview.cam = nil
    end
end
