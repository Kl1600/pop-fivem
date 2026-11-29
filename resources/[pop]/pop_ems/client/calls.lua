-- pop_ems : appels d'urgence côté secouriste. Liste reçue du serveur, blips, GPS, touche
-- d'acceptation et bipeur NUI. Le thread d'affichage ne tourne que s'il y a des appels.
--
-- Message NUI 'pager' (Lua -> JS), remplace l'ancien 'calls' :
--   SendNUIMessage({ action = 'pager', data = {
--       calls = {                    -- tous les appels, du plus récent au plus ancien ; {} = bipeur rangé
--           { id = 12,               -- pager_call (%d) : "Appel n°12"
--             street = 'Strawberry Ave',
--             distance = 840,        -- mètres, call_distance (%d)
--             ago = 2,               -- minutes, call_age (%d) / call_age_now si 0
--             status = 'pending',    -- 'pending' | 'taken'
--             medic = 'Nom Prénom',  -- ou nil ; call_status_taken (%s)
--             mine = false },        -- true : call_status_mine
--       },
--       acceptKey = 'Y',             -- touche affichée avec call_accept_key (s'il y a un appel en attente)
--       sound = true,               -- Config.Sounds.enabled : la NUI joue le bip court
--       volume = 0.3,                -- Config.Sounds.volume (0..1)
--   } })
--   Un seul appel affiché (le plus récent en attente), compteur "+N" (pager_more) pour les autres ;
--   à un nouvel appel (id inconnu de la NUI) : bip + vibration, déplié 8 s puis réduit tant qu'un
--   appel est en attente ; caché s'il n'y a aucun appel 'pending'.
--   Envoyé à chaque changement de liste, puis toutes les secondes (distance, âge) tant qu'il y a des appels.
--   Textes : call_title, pager_call, pager_more, call_distance, call_age, call_age_now,
--            call_status_pending / call_status_taken / call_status_mine, call_accept_key.

local calls = {}     -- liste reçue (triée du plus récent au plus ancien)
local blips = {}     -- [id] = blip
local streets = {}   -- [id] = nom de rue (calculé une fois)
local displayRunning = false

local function streetOf(id, coords)
    local street = streets[id]
    if not street then
        local s1, s2 = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
        street = GetStreetNameFromHashKey(s1)
        if street == '' and s2 ~= 0 then street = GetStreetNameFromHashKey(s2) end
        streets[id] = street
    end
    return street
end

local function removeBlip(id)
    local blip = blips[id]
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
    blips[id] = nil
end

local function addBlip(call)
    local cfg = Config.Blips.call
    local blip = AddBlipForCoord(call.coords.x, call.coords.y, call.coords.z)
    SetBlipSprite(blip, cfg.sprite)
    SetBlipColour(blip, cfg.color)
    SetBlipScale(blip, cfg.scale)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L('call_blip'))
    EndTextCommandSetBlipName(blip)
    blips[call.id] = blip
end

local function sendPager()
    local sounds = Config.Sounds or {}
    local pos = GetEntityCoords(PlayerPedId())
    local now = GetCloudTimeAsInt()
    local out = {}
    for i, c in ipairs(calls) do
        out[i] = {
            id = c.id,
            street = streetOf(c.id, c.coords),
            distance = math.floor(#(pos - c.coords) + 0.5),
            ago = math.max(0, math.floor((now - (c.time or now)) / 60)),
            status = c.status,
            medic = c.medic,
            mine = c.mine == true,
        }
    end
    SendNUIMessage({ action = 'pager', data = {
        calls = out,
        acceptKey = Config.AcceptCallKey,
        sound = sounds.enabled ~= false,
        volume = tonumber(sounds.volume) or 0.3,
    } })
end

local function startDisplay()
    if displayRunning then return end
    displayRunning = true
    CreateThread(function()
        while Ems.onDuty and #calls > 0 do
            Wait(1000)
            if Ems.onDuty and #calls > 0 then sendPager() end
        end
        displayRunning = false
    end)
end

local function clearAll()
    for id in pairs(blips) do removeBlip(id) end
    calls, streets = {}, {}
    sendPager()
end

--- Remplace la liste locale (event serveur ou 3e retour de la prise de service) : blips + bipeur.
function Ems.SetCalls(list)
    if not Ems.onDuty then return end
    if type(list) ~= 'table' then list = {} end

    local valid, present = {}, {}
    for _, c in ipairs(list) do
        if type(c) == 'table' and c.id and (type(c.coords) == 'vector3' or type(c.coords) == 'table') then
            c.coords = vec3(c.coords.x, c.coords.y, c.coords.z)
            valid[#valid + 1] = c
            present[c.id] = true
            if not blips[c.id] then addBlip(c) end
            SetBlipRoute(blips[c.id], c.mine == true)
        end
    end
    for id in pairs(blips) do
        if not present[id] then
            removeBlip(id)
            streets[id] = nil
        end
    end
    calls = valid

    sendPager()
    if #calls > 0 then startDisplay() end
end

-- newId n'est plus utile ici : la NUI reconnaît elle-même les nouveaux appels (bip une seule fois).
RegisterNetEvent('pop_ems:client:calls', function(list)
    Ems.SetCalls(list)
end)

-- Prendre le plus récent appel en attente.
RegisterCommand('pop_ems_accept', function()
    if not Ems.onDuty then return end
    local target
    for _, c in ipairs(calls) do
        if c.status == 'pending' then target = c break end
    end
    if not target then return Bridge.Notify(L('call_none'), 'info') end
    CreateThread(function()
        local ok, data, extra = Ems.Request('pop_ems:acceptCall', target.id)
        if not ok then return Ems.NotifyError(data, extra) end
        SetNewWaypoint(target.coords.x, target.coords.y)
        Bridge.Notify(L('call_taken_you', target.id), 'success')
    end)
end, false)
RegisterKeyMapping('pop_ems_accept', L('keymap_accept'), 'keyboard', Config.AcceptCallKey)

Ems.OnDuty(function(state)
    if not state then clearAll() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(blips) do removeBlip(id) end
end)
