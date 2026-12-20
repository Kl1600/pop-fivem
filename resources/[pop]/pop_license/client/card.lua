-- pop_license : carte de permis (la sienne, contrôle de police) et retrait depuis la carte.
-- Le joueur le plus proche est calculé ici ; le serveur revérifie métier, grade et distance.

local SHOW_MS = 8000
local focused = false

local function showCard(card, focus)
    if type(card) ~= 'table' then return end
    local wasFocused = focused
    focused = focus == true
    SendNUIMessage({
        action = 'card', show = true, name = card.name, licenses = card.licenses or {},
        canRevoke = card.canRevoke == true, target = card.target, duration = focused and 0 or SHOW_MS,
    })
    -- Sans focus : on ne touche pas au focus d'une autre fenêtre (QCM ouvert).
    if focused or wasFocused then SetNuiFocus(focused, focused) end
end

--- Joueur actif le plus proche (sans soi) à moins de Config.Police.Distance, ou nil.
local function nearestPlayer()
    local me = PlayerId()
    local pos = GetEntityCoords(PlayerPedId())
    local best, bestDist = nil, Config.Police.Distance
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= me then
            local dist = #(GetEntityCoords(GetPlayerPed(player)) - pos)
            if dist <= bestDist then best, bestDist = player, dist end
        end
    end
    return best
end

function PopLicense.ShowOwn()
    local ok, card, args = Callback.Await('pop_license:showOwn')
    if not ok then return PopLicense.Error(card, args) end
    showCard(card, false)
end

if Config.Police.Command then
    RegisterCommand(Config.Police.Command, function()
        local player = nearestPlayer()
        if not player then return Bridge.Notify(L('no_player_near'), 'error') end
        local ok, card, args = Callback.Await('pop_license:inspect', GetPlayerServerId(player))
        if not ok then return PopLicense.Error(card, args) end
        showCard(card, card.canRevoke == true)
    end, false)
    TriggerEvent('chat:addSuggestion', '/' .. Config.Police.Command, L('cmd_police_help'))
end

RegisterNUICallback('revoke', function(body, cb)
    body = type(body) == 'table' and body or {}
    local target = tonumber(body.target)
    target = target and math.tointeger(target)
    if not target or type(body.licType) ~= 'string' then
        cb({ ok = false, error = 'error' })
        return
    end
    local ok, card, args = Callback.Await('pop_license:revoke', target, body.licType)
    if not ok then
        PopLicense.Error(card, args)
        cb({ ok = false, error = type(card) == 'string' and card or 'error' })
        return
    end
    Bridge.Notify(L('revoked_ok'), 'success')
    cb({ ok = true, card = card })
end)

Bridge.OnUiClose(function()
    focused = false
    SendNUIMessage({ action = 'card', show = false })
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and focused then SetNuiFocus(false, false) end
end)
