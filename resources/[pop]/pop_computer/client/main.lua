-- Ouverture / fermeture de l'ordinateur, focus NUI, animation, surveillance (distance, mort, prop)
-- et heure du jeu. Le thread de surveillance n'existe que pendant l'ouverture.

Computer = Computer or {}
Computer.Client = Computer.Client or {}
local C = Computer.Client

local RES = GetCurrentResourceName()
local ANIM = Config.Animation or {}
local CLOSE_DIST = Config.InteractDistance + 1.5

local isOpen = false
local opening = false
local currentId = nil
local session = 0     -- change à chaque ouverture/fermeture : invalide les threads d'une session précédente
local animPlaying = false

-- Arguments des clés d'erreur qui en attendent un (le serveur peut aussi envoyer `arg`).
local ERROR_ARGS = {
    place_limit = function() return Config.Placeable.MaxPerPlayer end,
    missing_item = function() return Config.Placeable.Item end,
}

--- Notification d'erreur à partir d'une réponse serveur `{ ok = false, err, arg? }` (nil = timeout).
function C.NotifyError(res)
    local err = type(res) == 'table' and type(res.err) == 'string' and res.err or 'error'
    local arg = type(res) == 'table' and res.arg or nil
    if arg == nil and ERROR_ARGS[err] then arg = ERROR_ARGS[err]() end
    if arg ~= nil then
        Bridge.Notify(L(err, arg), 'error')
    else
        Bridge.Notify(L(err), 'error')
    end
end

--- Ordinateur ouvert (session acceptée par le serveur).
function C.IsOpen()
    return isOpen
end

--- Ouvert ou ouverture en cours (masque les options de target pendant l'attente du serveur).
function C.IsActive()
    return isOpen or opening
end

local function clockTime()
    return { h = GetClockHours(), m = GetClockMinutes() }
end

local function playAnim(ped)
    if not ANIM.dict or not ANIM.clip then return end
    RequestAnimDict(ANIM.dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(ANIM.dict) and GetGameTimer() < timeout do Wait(10) end
    if not HasAnimDictLoaded(ANIM.dict) then return end
    TaskPlayAnim(ped, ANIM.dict, ANIM.clip, 3.0, 3.0, -1, 49, 0.0, false, false, false)
    animPlaying = true
end

local function stopAnim(ped)
    if not animPlaying then return end
    animPlaying = false
    StopAnimTask(ped, ANIM.dict, ANIM.clip, 1.0)
    RemoveAnimDict(ANIM.dict)
end

--- Ferme l'ordinateur. notifyServer = false quand la fermeture vient du serveur (session déjà libérée).
function C.Close(notifyServer)
    if not isOpen then return end
    isOpen = false
    currentId = nil
    session = session + 1
    stopAnim(PlayerPedId())
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if notifyServer then TriggerServerEvent('pop_computer:server:close') end
end

-- Surveillance pendant l'ouverture : distance au prop, mort, prop disparu, minute du jeu.
local function watch(token, computerId)
    CreateThread(function()
        local lastMinute = GetClockMinutes()
        while isOpen and session == token do
            Wait(500)
            if not isOpen or session ~= token then break end
            local ped = PlayerPedId()
            local entity = C.GetEntity(computerId)
            if not entity or IsEntityDead(ped) or IsPedDeadOrDying(ped, true)
                or #(GetEntityCoords(ped) - GetEntityCoords(entity)) > CLOSE_DIST then
                C.Close(true)
                break
            end
            -- Animation interrompue (choc, ragdoll) : relancée.
            if animPlaying and not IsEntityPlayingAnim(ped, ANIM.dict, ANIM.clip, 3) then
                TaskPlayAnim(ped, ANIM.dict, ANIM.clip, 3.0, 3.0, -1, 49, 0.0, false, false, false)
            end
            local minute = GetClockMinutes()
            if minute ~= lastMinute then
                lastMinute = minute
                local t = clockTime()
                SendNUIMessage({ action = 'time', h = t.h, m = t.m })
            end
        end
    end)
end

--- Ouvre l'ordinateur `computerId` (le serveur vérifie distance, job, disponibilité).
function C.Open(computerId)
    if isOpen or opening or Bridge.IsBusy() or C.IsPlacing() then return end
    if type(computerId) ~= 'string' or not C.GetEntity(computerId) then return end
    opening = true
    CreateThread(function()
        local res = Callback.Await('pop_computer:open', computerId)
        opening = false
        if type(res) ~= 'table' or not res.ok or type(res.boot) ~= 'table' then
            return C.NotifyError(res)
        end
        local entity = C.GetEntity(computerId)
        if not entity then
            return TriggerServerEvent('pop_computer:server:close')
        end

        isOpen = true
        currentId = computerId
        session = session + 1
        local token = session

        local ped = PlayerPedId()
        TaskTurnPedToFaceEntity(ped, entity, 800)
        Wait(800)
        -- Fermé entre-temps (event serveur, prop retiré) : on s'arrête là.
        if not isOpen or session ~= token then return end

        playAnim(ped)
        if not isOpen or session ~= token then return stopAnim(ped) end

        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', boot = res.boot, time = clockTime() })
        watch(token, computerId)
    end)
end

--- Ordinateur ouvert actuellement (identifiant), ou nil.
function C.CurrentId()
    return currentId
end

-- Échap ou menu POP > Éteindre : le bridge a déjà rendu le focus.
Bridge.OnUiClose(function()
    C.Close(true)
end)

-- Fermeture forcée par le serveur (session invalide, ordinateur ramassé...).
RegisterNetEvent('pop_computer:client:close', function(reasonKey)
    local wasOpen = isOpen
    C.Close(false)
    if wasOpen and type(reasonKey) == 'string' and reasonKey ~= '' then
        Bridge.Notify(L(reasonKey), 'error')
    end
end)

-- Nouveau mail : NUI si ouvert, sinon notification en jeu (si activée).
RegisterNetEvent('pop_computer:client:mail', function(data)
    if type(data) ~= 'table' then return end
    if isOpen then
        SendNUIMessage({
            action = 'mail:new', id = data.id, from = data.from, from_label = data.from_label,
            subject = data.subject, unread = data.unread,
        })
    elseif Config.Mail and Config.Mail.NotifyInGame then
        local from = (type(data.from_label) == 'string' and data.from_label ~= '') and data.from_label or tostring(data.from or '')
        Bridge.Notify(L('mail_new_notify', from), 'info')
    end
end)

RegisterNetEvent('pop_computer:client:apps', function(apps)
    if not isOpen or type(apps) ~= 'table' then return end
    SendNUIMessage({ action = 'apps', apps = apps })
end)

RegisterNetEvent('pop_computer:client:appEvent', function(appId, name, data)
    if not isOpen or type(appId) ~= 'string' or type(name) ~= 'string' then return end
    SendNUIMessage({ action = 'app:event', appId = appId, name = name, data = data })
end)

RegisterNetEvent('pop_computer:client:openApp', function(appId, data)
    if not isOpen or type(appId) ~= 'string' then return end
    SendNUIMessage({ action = 'app:open', appId = appId, data = data })
end)

exports('IsOpen', function()
    return isOpen
end)

exports('Close', function()
    C.Close(true)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    if isOpen then
        isOpen = false
        session = session + 1
        stopAnim(PlayerPedId())
        SetNuiFocus(false, false)
    end
end)
