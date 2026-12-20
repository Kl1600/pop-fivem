-- =====================================================================
--  SANCTIONS : relais de l'historique (NUI <-> serveur) et affichage
--  de l'avertissement. Seul thread : l'avertissement (8 s puis fin).
-- =====================================================================
local WARN_DURATION = 8000
local warnToken = 0   -- un nouvel avertissement remplace celui affiché
local warnMovie = nil

-- ---------- Recherche, fiche, levée de ban ----------
RegisterNUICallback('sanctionsSearch', function(data, cb)
    local query = type(data) == 'table' and data.query
    TriggerServerEvent('pop_admin:sanctions:search', type(query) == 'string' and query or '')
    cb({})
end)

RegisterNUICallback('sanctionsPlayer', function(data, cb)
    local target = type(data) == 'table' and data.target
    if type(target) == 'number' then
        TriggerServerEvent('pop_admin:sanctions:player', math.floor(target))
    elseif type(target) == 'string' and target ~= '' then
        -- ID serveur transmis en texte par la NUI, sinon license.
        TriggerServerEvent('pop_admin:sanctions:player', tonumber(target) or target)
    end
    cb({})
end)

RegisterNUICallback('sanctionUnban', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    if id then TriggerServerEvent('pop_admin:sanctions:unban', id) end
    cb({})
end)

RegisterNetEvent('pop_admin:sanctions:found', function(query, list)
    AdminSend('sanctionsFound', { query = type(query) == 'string' and query or '', list = type(list) == 'table' and list or {} })
end)

RegisterNetEvent('pop_admin:sanctions:history', function(data)
    if type(data) ~= 'table' then return end
    AdminSend('sanctionsHistory', { data = data })
end)

-- ---------- Avertissement reçu (tous les joueurs) ----------
local function releaseMovie()
    if warnMovie then
        SetScaleformMovieAsNoLongerNeeded(warnMovie)
        warnMovie = nil
    end
end

RegisterNetEvent('pop_admin:warned', function(reason)
    -- Les codes de couleur GTA (~r~...) sont retirés du motif affiché.
    reason = tostring(reason or ''):gsub('~', '')
    AdminNotify(('Tu as reçu un avertissement : %s'):format(reason), 'error', WARN_DURATION)

    warnToken = warnToken + 1
    local token = warnToken
    CreateThread(function()
        local movie = warnMovie or RequestScaleformMovie('MIDSIZED_MESSAGE')
        warnMovie = movie
        local limit = GetGameTimer() + 3000
        while not HasScaleformMovieLoaded(movie) do
            if token ~= warnToken then return end
            if GetGameTimer() > limit then releaseMovie() return end
            Wait(0)
        end
        BeginScaleformMovieMethod(movie, 'SHOW_SHARD_MIDSIZED_MESSAGE')
        ScaleformMovieMethodAddParamTextureNameString('AVERTISSEMENT')
        ScaleformMovieMethodAddParamTextureNameString(reason)
        EndScaleformMovieMethod()

        local endAt = GetGameTimer() + WARN_DURATION
        while token == warnToken and GetGameTimer() < endAt do
            DrawScaleformMovieFullscreen(movie, 255, 255, 255, 255, 0)
            Wait(0)
        end
        if token == warnToken then releaseMovie() end
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    warnToken = warnToken + 1
    releaseMovie()
end)
