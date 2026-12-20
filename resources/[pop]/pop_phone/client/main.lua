-- Ouverture et fermeture, focus, touche, events serveur -> client, nettoyage.
-- Au repos : aucun thread. La touche passe par RegisterKeyMapping, la mort est détectée par event.

PhoneC = PhoneC or {}

local isOpen = false
local opening = false
local lastBoot = nil
local call = nil -- { id, state } : appel en cours ou en sonnerie

function PhoneC.IsOpen() return isOpen end

local function clock()
    return {
        h = GetClockHours(), m = GetClockMinutes(), day = GetClockDayOfMonth(), month = GetClockMonth(), year = GetClockYear(),
        msPerMin = GetMillisecondsPerGameMinute(),
    }
end

--- Données de `phone:open` : Boot + heure du jeu + langue + sonnerie en cours éventuelle.
local function openData(boot)
    local loc = GetLocaleTable()
    local data = {}
    for k, v in pairs(boot) do data[k] = v end
    data.clock = clock()
    data.lang = Config.Locale
    data.rtl = loc._rtl == true
    data.accent = Config.AccentColor
    local c = boot.call
    if c and c.state == 'ring' and not c.out then data.ring = { id = c.id, from = c.from, name = c.name } end
    return data
end

--- Animation selon l'état : appel actif = écoute, ouvert = lecture, sinon rien.
local function refreshAnim()
    if PhoneC.Camera.Active() then return end
    if call and call.state == 'active' then
        CreateThread(function() PhoneC.Anim.Start('call') end)
    elseif isOpen then
        CreateThread(function() PhoneC.Anim.Start('text') end)
    else
        PhoneC.Anim.Stop()
    end
end

function PhoneC.Close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    PhoneC.Camera.Stop()
    PhoneC.Post('phone:close', {})
    refreshAnim()
end

--- Renvoie `phone:open` à une page rechargée pendant que le téléphone est ouvert.
function PhoneC.Reopen()
    if isOpen and lastBoot then PhoneC.Post('phone:open', openData(lastBoot)) end
end

function PhoneC.Open()
    if isOpen or opening or IsPauseMenuActive() then return end
    opening = true
    CreateThread(function()
        local res = Callback.Await('pop_phone:open')
        opening = false
        if type(res) ~= 'table' or not res.ok or type(res.boot) ~= 'table' then
            Bridge.Notify(L(type(res) == 'table' and res.err or 'err_timeout'), 'error')
            return
        end
        if isOpen then return end
        isOpen = true
        lastBoot = res.boot
        local c = res.boot.call
        call = c and { id = c.id, state = c.state } or nil
        SetNuiFocus(true, true)
        PhoneC.Post('phone:open', openData(res.boot))
        refreshAnim()
    end)
end

RegisterCommand('pop_phone', function() PhoneC.Open() end, false)
RegisterKeyMapping('pop_phone', L('key_open'), 'keyboard', Config.OpenKey)

------------------------------------------------------------------------
-- Events serveur -> client
------------------------------------------------------------------------

RegisterNetEvent('pop_phone:client:open', function() PhoneC.Open() end)

RegisterNetEvent('pop_phone:client:message', function(msg)
    if type(msg) ~= 'table' then return end
    if not isOpen then Bridge.Notify(L('msg_notif', msg.name or msg.from, msg.body or ''), 'info') end
    msg.open = isOpen
    PhoneC.Post('phone:message', msg)
end)

RegisterNetEvent('pop_phone:client:read', function(data)
    if type(data) == 'table' and isOpen then PhoneC.Post('phone:read', { by = data.by }) end
end)

RegisterNetEvent('pop_phone:client:call', function(data)
    if type(data) ~= 'table' then return end
    local who = data.name or data.from
    if data.state == 'end' then
        call = nil
        if not isOpen and data.why == 'missed' and not data.out then
            -- `out` : je suis l'appelant (pas d'appel manqué à signaler).
            Bridge.Notify(L('call_missed', who), 'info')
        end
    else
        call = { id = data.id, state = data.state }
        if data.state == 'ring' and not isOpen then Bridge.Notify(L('call_incoming', who), 'info') end
    end
    data.open = isOpen
    PhoneC.Post('phone:call', data)
    refreshAnim()
end)

RegisterNetEvent('pop_phone:client:alert', function(data) PhoneC.Alerts.Receive(data) end)

------------------------------------------------------------------------
-- Mort pendant l'ouverture : fermeture (event, pas de boucle)
------------------------------------------------------------------------

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' or not isOpen then return end
    local ped = PlayerPedId()
    if args[1] == ped and IsEntityDead(ped) then PhoneC.Close() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) end
    isOpen = false
    PhoneC.Camera.Stop()
    PhoneC.Anim.Stop()
end)
