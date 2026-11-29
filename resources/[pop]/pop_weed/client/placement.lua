-- Placement d'une plante : commande /plantweed et utilisation du pot.
-- object_gizmo s'il est lancé ; sinon placement simple : la plante suit la visée,
-- molette pour tourner, E pour valider, X pour annuler.

local function groundZ(x, y, z)
    local ok, gz = GetGroundZFor_3dCoord(x, y, z + 1.0, false)
    return ok and gz or z
end

-- Point visé par la caméra, limité à Config.PlaceDistance du joueur
local function aimPoint(ped)
    local camPos = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local dir = vector3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
    local dest = camPos + dir * 12.0
    local ray = StartShapeTestLosProbe(camPos.x, camPos.y, camPos.z, dest.x, dest.y, dest.z, 1 + 16, ped, 4)
    local status, hit, coords = GetShapeTestResult(ray)
    while status == 1 do
        Wait(0)
        status, hit, coords = GetShapeTestResult(ray)
    end
    local pedPos = GetEntityCoords(ped)
    local point = (hit == 1) and coords or dest
    local flat = vector3(point.x - pedPos.x, point.y - pedPos.y, 0.0)
    local maxD = Config.PlaceDistance
    if #flat > maxD then
        flat = flat / #flat * maxD
        point = vector3(pedPos.x + flat.x, pedPos.y + flat.y, pedPos.z)
    end
    return vector3(point.x, point.y, groundZ(point.x, point.y, point.z))
end

-- Renvoie { position = vector3, rotation = vector3 } ou nil si annulé
local function simplePlacement(ghost)
    local ped = PlayerPedId()
    local heading = GetEntityHeading(ped)
    SetEntityAlpha(ghost, 180, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)

    local keyOk, keyCancel = Config.Keys.Interact.control, Config.Keys.Cancel.control
    while true do
        local pos = aimPoint(ped)
        SetEntityCoordsNoOffset(ghost, pos.x, pos.y, pos.z, false, false, false)
        SetEntityHeading(ghost, heading)

        DisableControlAction(0, 14, true) -- molette (armes)
        DisableControlAction(0, 15, true)
        if IsDisabledControlPressed(0, 14) then heading = heading - 4.0 end
        if IsDisabledControlPressed(0, 15) then heading = heading + 4.0 end

        BeginTextCommandDisplayHelp('STRING')
        AddTextComponentSubstringPlayerName(L('place_help', Config.Keys.Interact.label, Config.Keys.Cancel.label))
        EndTextCommandDisplayHelp(0, false, false, -1)

        if IsControlJustPressed(0, keyOk) then
            return { position = pos, rotation = vector3(0.0, 0.0, heading) }
        end
        if IsControlJustPressed(0, keyCancel) or IsControlJustPressed(0, 177) or IsEntityDead(ped) then
            return nil
        end
        Wait(0)
    end
end

-- zOffset : hauteur du fantôme par rapport au joueur (/plantweed : -1.05, pot : 0.0).
local function placePlant(zOffset)
    local hash = GetHashKey(Config.Stages[1].model)
    if not Weed.LoadModel(hash, 5000) then return end

    local ped       = PlayerPedId()
    local pedCoords = GetEntityCoords(ped)
    local heading   = GetEntityHeading(ped)
    local rad       = math.pi / 180.0
    local spawnPos  = vector3(
        pedCoords.x - math.sin(heading * rad) * 1.5,
        pedCoords.y + math.cos(heading * rad) * 1.5,
        pedCoords.z + zOffset
    )

    local ghost = CreateObject(hash, spawnPos.x, spawnPos.y, spawnPos.z, false, false, false)
    SetEntityHeading(ghost, heading)

    local result
    if Weed.Started('object_gizmo') then
        local ok, res = pcall(function() return exports.object_gizmo:useGizmo(ghost) end)
        result = ok and res or nil
    else
        result = simplePlacement(ghost)
    end

    -- Le gizmo peut invalider le ghost : on le supprime quoi qu'il arrive
    if DoesEntityExist(ghost) then DeleteEntity(ghost) end

    if not result then
        SetModelAsNoLongerNeeded(hash)
        return
    end

    -- Placeholder visible à la position confirmée jusqu'à la réponse serveur
    local pending = CreateObject(hash, result.position.x, result.position.y, result.position.z, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    Weed.pendingGhost = pending
    SetEntityHeading(pending, result.rotation.z)
    SetEntityAlpha(pending, 180, false)
    FreezeEntityPosition(pending, true)
    SetEntityCollision(pending, false, false)

    TriggerServerEvent('pop_weed:plant', result.position.x, result.position.y, result.position.z, result.rotation.z)

    -- Fallback : supprime le placeholder après 3 s si le serveur ne répond pas
    CreateThread(function()
        Wait(3000)
        if Weed.pendingGhost == pending then
            DeleteEntity(pending)
            Weed.pendingGhost = nil
        end
    end)
end

-- ─────────────────────────────────────────────
-- Commande /plantweed
-- ─────────────────────────────────────────────

RegisterCommand(Config.PlantCommand, function()
    placePlant(-1.05)
end, false)

-- Utilisation du pot depuis l'inventaire → placement (le serveur vérifie la graine)
RegisterNetEvent('pop_weed:usePot', function()
    Callback.Trigger('pop_weed:hasSeed', function(hasSeed)
        if not hasSeed then
            Weed.Notify(L('need_seed_for_pot'), Config.NotifyDuration.Normal)
            return
        end
        CreateThread(function() placePlant(0.0) end)
    end)
end)
