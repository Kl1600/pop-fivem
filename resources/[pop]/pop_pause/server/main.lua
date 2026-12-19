-- POP Pause côté serveur : profil affiché dans le menu, signalements de bug, déconnexion propre.

local lastReport = {}
Callback.Register('pop_pause:profile', function(src)
    local job = Bridge.GetJob(src) or {}
    return {
        name = Bridge.GetName(src) or GetPlayerName(src),
        cash = Bridge.GetMoney(src, 'cash') or 0,
        bank = Bridge.GetMoney(src, 'bank') or 0,
        job = job.label, grade = job.gradeLabel,
        players = #GetPlayers(), slots = GetConvarInt('sv_maxclients', 48),
    }
end)

Callback.Register('pop_pause:report', function(src, text)
    if type(text) ~= 'string' then return false, 'report_empty' end
    text = text:gsub('[%z\1-\8\11\12\14-\31]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #text < 10 then return false, 'report_empty' end
    if #text > Config.Report.MaxLength then text = text:sub(1, Config.Report.MaxLength) end
    local now = os.time()
    if lastReport[src] and now - lastReport[src] < Config.Report.Cooldown then return false, 'report_wait' end
    lastReport[src] = now
    local who = ('%s (%s, id %d)'):format(Bridge.GetName(src) or '?', Bridge.GetIdentifier(src) or '?', src)
    print(('[pop_pause] bug signalé par %s : %s'):format(who, text))
    local hook = GetConvar('pop_pause_webhook', '')
    if hook:match('^https://') then
        PerformHttpRequest(hook, function() end, 'POST', json.encode({
            username = 'POP · Bugs', allowed_mentions = { parse = {} },
            embeds = { { title = 'Bug signalé', description = text, color = 0x5695C8, footer = { text = who } } },
        }), { ['Content-Type'] = 'application/json' })
    end
    return true
end)

RegisterNetEvent('pop_pause:quit', function()
    local src = source
    DropPlayer(src, L('quit_reason'))
end)

AddEventHandler('playerDropped', function()
    lastReport[source] = nil
end)
