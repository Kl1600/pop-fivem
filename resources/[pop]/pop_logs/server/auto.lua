-- luacheck: globals Logs
-- pop_logs : logs automatiques (connexion, déconnexion, mort, chat), commande pop_logs_reload.

local DEATH_COOLDOWN = 10000 -- ms entre deux morts acceptées pour un même joueur
local lastDeath = {}

local function enabled(name)
    return Config.Auto[name] == true and Logs.HasWebhook(name)
end

-- Connexion : le joueur est vraiment entré (après les deferrals).
AddEventHandler('playerJoining', function()
    local src = source
    if not enabled('connect') then return end
    Logs.SendPlayer('connect', L('title_connect'), src)
end)

-- Déconnexion : champs joueur lus ici, avant que le joueur disparaisse.
AddEventHandler('playerDropped', function(reason)
    local src = source
    lastDeath[src] = nil
    if not enabled('disconnect') then return end
    Logs.SendPlayer('disconnect', L('title_disconnect'), src, {
        { name = L('field_reason'), value = Logs.Clean(reason or '', 1024) },
    })
end)

-- Chat (ressource chat de Cfx). Les commandes « / » ne passent pas par cet event.
AddEventHandler('chatMessage', function(src, _, text)
    src = tonumber(src)
    if not src or src <= 0 or type(text) ~= 'string' then return end
    if not enabled('chat') then return end
    text = Logs.Clean((text:gsub('`', '')), 900)
    if text:match('^%s*$') then text = '-' end
    Logs.SendPlayer('chat', L('title_chat'), src, {
        { name = L('field_message'), value = '```\n' .. text .. '\n```' },
    })
end)

------------------------------------------------------------------------
-- Mort (event client validé)
------------------------------------------------------------------------

local function isDead(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 and GetEntityHealth(ped) <= 100 then return true end
    local ok, dead = pcall(Bridge.IsDead, src)
    return ok and dead == true
end

local function logDeath(src, killer, weapon)
    if not GetPlayerName(src) then return end
    local fields = Logs.PlayerFields(src)
    if killer and GetPlayerName(killer) then
        fields[#fields + 1] = { name = L('field_killer'), value = Logs.Clean(Logs.PlayerName(killer), 1024), inline = true }
    else
        killer = nil
        fields[#fields + 1] = { name = L('field_cause'), value = L('cause_suicide_or_world'), inline = true }
    end
    if weapon then
        fields[#fields + 1] = { name = L('field_weapon'), value = tostring(weapon & 0xFFFFFFFF), inline = true }
    end
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then
        local c = GetEntityCoords(ped)
        fields[#fields + 1] = { name = L('field_position'), value = ('%.1f, %.1f, %.1f'):format(c.x, c.y, c.z), inline = true }
    end
    Logs.Push('death', killer and L('title_kill') or L('title_death'), fields, nil, {
        footer = Config.ServerName .. ' · death · client',
    })
end

RegisterNetEvent('pop_logs:server:death', function(killer, weapon)
    local src = source
    if not enabled('death') then return end
    local ok, player = pcall(Bridge.GetPlayer, src)
    if not ok or not player then return end

    local now = GetGameTimer()
    if lastDeath[src] and now - lastDeath[src] < DEATH_COOLDOWN then return end
    lastDeath[src] = now

    if math.type(killer) ~= 'integer' or killer == src or not GetPlayerName(killer) then killer = nil end
    if math.type(weapon) ~= 'integer' then weapon = nil end

    if isDead(src) then
        logDeath(src, killer, weapon)
        return
    end
    SetTimeout(1000, function()
        if GetPlayerName(src) and isDead(src) then logDeath(src, killer, weapon) end
    end)
end)

------------------------------------------------------------------------
-- Démarrage et rechargement des webhooks
------------------------------------------------------------------------

RegisterCommand('pop_logs_reload', function(src)
    if src ~= 0 then return end
    Logs.Load()
end, true)

Logs.Load()
