-- Pose d'un ordinateur : prop fantôme au point visé, rotation, validation demandée au serveur.
-- Boucle Wait(0) seulement pendant la pose (60 s max). Lancée par le serveur (objet ou commande admin).

Computer = Computer or {}
Computer.Client = Computer.Client or {}
local C = Computer.Client

local MODEL = joaat(Config.Model)
local MAX_TIME = 60000     -- ms
local MAX_REACH = 4.0      -- m entre le joueur et le point visé
local RAY_LENGTH = 15.0    -- m depuis la caméra
local ROT_STEP = 5.0       -- degrés
local ARROW_REPEAT = 80    -- ms entre deux pas de rotation flèche maintenue
local RAY_FLAGS = 1 + 16   -- monde + objets
local HELP_ENTRY = 'POP_COMPUTER_PLACE'

-- Contrôles neutralisés pendant la pose (tir, visée, molette des armes).
local BLOCKED = { 14, 15, 16, 17, 24, 25, 37, 140, 141, 142, 257, 263 }

local placing = false
local ghost = nil

function C.IsPlacing()
    return placing
end

local function deleteGhost()
    if ghost and DoesEntityExist(ghost) then DeleteEntity(ghost) end
    ghost = nil
end

local function cameraDirection()
    local rot = GetGameplayCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local cx = math.abs(math.cos(rx))
    return vector3(-math.sin(rz) * cx, math.cos(rz) * cx, math.sin(rx))
end

-- Point visé par la caméra, ou nil s'il est hors de portée du joueur.
local function aimedPoint(ped, pedPos)
    local from = GetGameplayCamCoord()
    local to = from + cameraDirection() * RAY_LENGTH
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, RAY_FLAGS, ped, 4)
    local _, hit, point = GetShapeTestResult(handle)
    if (hit == true or hit == 1) and #(point - pedPos) <= MAX_REACH then return point end
    return nil
end

local function startPlacement()
    if placing or C.IsActive() then return end
    if not C.LoadModel(MODEL) then return C.NotifyError({ err = 'error' }) end
    placing = true

    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    ghost = CreateObjectNoOffset(MODEL, pos.x, pos.y, pos.z - 5.0, false, false, false)
    SetModelAsNoLongerNeeded(MODEL)
    if ghost == 0 then
        ghost, placing = nil, false
        return C.NotifyError({ err = 'error' })
    end
    SetEntityAlpha(ghost, 150, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    SetEntityVisible(ghost, false, false)
    AddTextEntry(HELP_ENTRY, L('place_help'))

    -- Écran face au joueur par défaut (orientation exacte du modèle à régler en jeu).
    local heading = (GetEntityHeading(ped) + 180.0) % 360.0
    local deadline = GetGameTimer() + MAX_TIME
    local nextArrow = 0
    local point = nil
    local confirmed = false

    while placing do
        ped = PlayerPedId()
        pos = GetEntityCoords(ped)
        local now = GetGameTimer()
        if now > deadline or IsEntityDead(ped) or not ghost or not DoesEntityExist(ghost) then break end

        for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end

        -- Rotation : molette (un pas par cran) ou flèches gauche/droite (maintien).
        if IsDisabledControlJustPressed(0, 14) then heading = heading - ROT_STEP end
        if IsDisabledControlJustPressed(0, 15) then heading = heading + ROT_STEP end
        if now >= nextArrow then
            if IsControlPressed(0, 174) then
                heading, nextArrow = heading + ROT_STEP, now + ARROW_REPEAT
            elseif IsControlPressed(0, 175) then
                heading, nextArrow = heading - ROT_STEP, now + ARROW_REPEAT
            end
        end
        heading = heading % 360.0

        point = aimedPoint(ped, pos)
        if point then
            SetEntityCoordsNoOffset(ghost, point.x, point.y, point.z, false, false, false)
            SetEntityHeading(ghost, heading)
            SetEntityVisible(ghost, true, false)
        else
            SetEntityVisible(ghost, false, false)
        end

        DisplayHelpTextThisFrame(HELP_ENTRY, false)

        if IsControlJustReleased(0, Config.Keys.Cancel.control) then break end
        if IsControlJustReleased(0, Config.Keys.Interact.control) then
            if point then
                confirmed = true
                break
            end
            Bridge.Notify(L('place_invalid'), 'error')
        end
        Wait(0)
    end

    deleteGhost()
    placing = false
    if not confirmed or not point then return end

    -- Le serveur revérifie tout (objet, quota, distance, écart avec les autres ordinateurs).
    local res = Callback.Await('pop_computer:place', { x = point.x, y = point.y, z = point.z, h = heading })
    if type(res) == 'table' and res.ok then
        Bridge.Notify(L('place_done'), 'success')
    else
        C.NotifyError(res)
    end
end

-- `admin` sert seulement à l'affichage : le serveur revérifie Bridge.IsAdmin à la validation.
RegisterNetEvent('pop_computer:client:startPlacement', function(_admin)
    CreateThread(startPlacement)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    placing = false
    deleteGhost()
end)
