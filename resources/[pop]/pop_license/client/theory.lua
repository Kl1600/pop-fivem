-- pop_license : code de la route (QCM en NUI). Le client affiche ; le serveur tire, chronomètre et corrige.

local open = false -- QCM affiché (avant la fermeture par Échap ou le bouton « Fermer »)

function PopLicense.StartTheory()
    if open then return end
    local ok, data, args = Callback.Await('pop_license:startTheory')
    if not ok then return PopLicense.Error(data, args) end
    open = true
    SendNUIMessage({
        action = 'theory', show = true, token = data.token,
        timeLimit = data.timeLimit, questions = data.questions,
    })
    SetNuiFocus(true, true)
end

-- { token, answers = { ["1"] = 2, ... } } : clés converties en entiers avant l'envoi au serveur.
RegisterNUICallback('theorySubmit', function(body, cb)
    body = type(body) == 'table' and body or {}
    local answers = {}
    if type(body.answers) == 'table' then
        for k, v in pairs(body.answers) do
            local i, n = tonumber(k), tonumber(v)
            i, n = i and math.tointeger(i), n and math.tointeger(n)
            if i and n then answers[i] = n end
        end
    end
    local ok, result = Callback.Await('pop_license:submitTheory', tostring(body.token or ''), answers)
    if not ok then
        PopLicense.Error(result)
        cb({ ok = false, error = type(result) == 'string' and result or 'error' })
        return
    end
    if open then
        SendNUIMessage({ action = 'theoryResult', passed = result.passed, score = result.score, total = result.total, pass = result.pass })
    else
        -- QCM déjà fermé (Échap) : le résultat passe par une notification.
        if result.passed then
            Bridge.Notify(L('theory_passed', result.score, result.total), 'success')
        else
            Bridge.Notify(L('theory_failed', result.score, result.total, result.pass), 'error')
        end
    end
    cb({ ok = true, result = result })
end)

Bridge.OnUiClose(function()
    if not open then return end
    open = false
    SendNUIMessage({ action = 'theory', show = false })
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)
