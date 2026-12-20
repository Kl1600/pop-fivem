-- POP Police : MDT v2, caméras fixes de la ville (Config.Mdt.Cameras). Droit 'cameras' + service vérifiés
-- à l'ouverture et à chaque changement. Aucune boucle côté serveur.

local Mdt = Mdt -- table globale de mdt/core.lua (alias local : luacheck)
local CAMS = Config.Mdt.Cameras
local BY_ID = {}
for i, c in ipairs(CAMS) do BY_ID[c.id] = i end

local online = {}  -- [id] = false si hors ligne (absent = en ligne)
local viewing = {} -- [src] = id de la caméra regardée
local lastSwitch = {} -- [src] = GetGameTimer()

local function isOnline(id) return online[id] ~= false end

-- Position dans le groupe (caméras en ligne du même groupe) : index, total.
local function groupIndex(cam)
    local index, total = 0, 0
    for _, c in ipairs(CAMS) do
        if c.group == cam.group and isOnline(c.id) then
            total = total + 1
            if c.id == cam.id then index = total end
        end
    end
    return index, total
end

local function send(src, cam)
    local index, total = groupIndex(cam)
    viewing[src] = cam.id
    TriggerClientEvent('pop_police:client:cameraView', src, {
        id = cam.id, label = cam.label, group = cam.group,
        coords = { x = cam.coords.x, y = cam.coords.y, z = cam.coords.z },
        rot = { x = cam.rot.x, y = cam.rot.y, z = cam.rot.z },
        fov = cam.fov, index = index, total = total,
    })
end

--- Coupe la vue (fin de service, changement de job, départ). dropped = true : rien à envoyer.
function Mdt.CameraCut(src, dropped)
    if viewing[src] == nil then return end
    viewing[src] = nil
    lastSwitch[src] = nil
    if not dropped then TriggerClientEvent('pop_police:client:cameraLost', src) end
end

local function allowed(src)
    return Mdt.IsOfficer(src) and Mdt.OnDuty(src) and Mdt.Can(src, 'cameras')
end

Mdt.Action('cameras', { duty = true, right = 'cameras' }, function()
    local list = {}
    for i, c in ipairs(CAMS) do list[i] = { id = c.id, label = c.label, group = c.group, online = isOnline(c.id) } end
    return { list = list }
end)

Mdt.Action('cameraOpen', { duty = true, right = 'cameras' }, function(src, data)
    if not Mdt.Limit(src, 'cameraOpen', 1, 2000) then return { err = 'trop_vite' } end
    local i = type(data.id) == 'string' and BY_ID[data.id]
    if not i then return { err = 'introuvable' } end
    local cam = CAMS[i]
    if not isOnline(cam.id) then return { err = 'serveur' } end
    send(src, cam)
    Mdt.Log('camera %s opened by %s', cam.id, src)
    return { ok = true }
end)

RegisterNetEvent('pop_police:server:cameraSwitch', function(dir)
    local src = source
    local current = viewing[src]
    if not current then return end
    if not allowed(src) then Mdt.CameraCut(src) return end
    local now = GetGameTimer()
    if lastSwitch[src] and now - lastSwitch[src] < 400 then return end
    lastSwitch[src] = now
    dir = tonumber(dir) == -1 and -1 or 1
    local cur = CAMS[BY_ID[current]]
    if not cur then Mdt.CameraCut(src) return end
    -- Suivante / précédente en ligne du même groupe, en boucle.
    local group = {}
    for _, c in ipairs(CAMS) do
        if c.group == cur.group and (isOnline(c.id) or c.id == cur.id) then group[#group + 1] = c end
    end
    local pos = 1
    for k, c in ipairs(group) do if c.id == cur.id then pos = k break end end
    for step = 1, #group do
        local c = group[((pos - 1 + dir * step) % #group) + 1]
        if isOnline(c.id) then send(src, c) return end
    end
    if not isOnline(cur.id) then Mdt.CameraCut(src) end
end)

RegisterNetEvent('pop_police:server:cameraClosed', function()
    local src = source
    viewing[src] = nil
    lastSwitch[src] = nil
end)

--- Export serveur : SetCameraOnline(id, bool). Hors ligne : chaque spectateur reçoit cameraLost.
exports('SetCameraOnline', function(id, state)
    if type(id) ~= 'string' or not BY_ID[id] then return false end
    if state ~= false then
        online[id] = nil
    else
        online[id] = false
        for s, cid in pairs(viewing) do
            if cid == id then Mdt.CameraCut(s) end
        end
    end
    return true
end)
