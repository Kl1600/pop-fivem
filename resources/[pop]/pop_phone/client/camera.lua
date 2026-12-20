-- Appareil photo : natives du téléphone du jeu (CreateMobilePhone, CellCam*). Selfie, zoom par FOV, visée à la souris.
-- Un seul thread `Wait(0)`, vivant seulement pendant la caméra (HUD caché, contrôles du jeu coupés). La capture
-- elle-même est demandée par le serveur (photos:capture).

PhoneC = PhoneC or {}
PhoneC.Camera = {}
local Cam = PhoneC.Camera

local FOVS = { 70.0, 50.0, 25.0 } -- 0,5x, 1x, 2x
local BLOCKED = { 24, 25, 37, 140, 141, 142, 257, 263, 199, 200, 1, 2, 14, 15, 16, 17 }

local active = nil -- { selfie, zoom, yaw, pitch }

local function applyZoom(a)
    -- Le téléphone du jeu suit la caméra de jeu : son champ de vision règle le zoom.
    local cam = GetRenderingCam()
    if cam ~= -1 then SetCamFov(cam, FOVS[a.zoom] or 50.0) end
end

local function loop(a)
    while active == a do
        HideHudAndRadarThisFrame()
        for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end
        Wait(0)
    end
end

function Cam.Active() return active ~= nil end

--- Démarre la caméra. Renvoie { ok, mode, zoom, selfie }.
function Cam.Start()
    if not active then
        active = { selfie = false, zoom = 2, yaw = 0.0, pitch = 0.0 }
        PhoneC.Anim.HideProp(true)
        CreateMobilePhone(0)
        CellCamActivate(true, true)
        local a = active
        CreateThread(function() loop(a) end)
    end
    return { ok = true, mode = 'native', zoom = true, selfie = true }
end

--- Arrête la caméra et libère le téléphone du jeu. Sans effet si inactive.
function Cam.Stop()
    if not active then return end
    active = nil
    CellCamActivateSelfieMode(false)
    CellCamActivate(false, false)
    DestroyMobilePhone()
    PhoneC.Anim.HideProp(false)
end

function Cam.Selfie(on)
    if not active then return false end
    active.selfie = on == true
    CellCamActivateSelfieMode(active.selfie)
    return true
end

--- Zoom 1 (0,5x), 2 (1x) ou 3 (2x).
function Cam.Zoom(level)
    if not active or type(level) ~= 'number' then return false end
    local z = math.tointeger(level)
    if not z or z < 1 or z > 3 then return false end
    active.zoom = z
    applyZoom(active)
    return true
end

--- Visée : dx, dy en degrés (bornés), tirés d'un glissement sur le viseur.
function Cam.Look(dx, dy)
    if not active or type(dx) ~= 'number' or type(dy) ~= 'number' or dx ~= dx or dy ~= dy then return false end
    dx = math.max(-30.0, math.min(30.0, dx))
    dy = math.max(-30.0, math.min(30.0, dy))
    active.yaw = math.max(-180.0, math.min(180.0, active.yaw - dx))
    active.pitch = math.max(-60.0, math.min(60.0, active.pitch - dy))
    SetGameplayCamRelativeHeading(active.yaw)
    SetGameplayCamRelativePitch(active.pitch, 1.0)
    return true
end

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then Cam.Stop() end
end)
