-- POP Skillcheck : mini-jeu de timing pour les autres scripts.
--   local ok = exports.pop_skillcheck:Start('medium')                  -- bloquant (dans un thread), true / false
--   local ok = exports.pop_skillcheck:Start({ zone = 40, speed = 0.8, rounds = 3, title = 'Démarrage à chaud' })
--   exports.pop_skillcheck:IsActive() / Cancel()
-- Aucune boucle au repos : la NUI gère l'animation, le Lua attend seulement sa réponse.

local active = nil -- promise en cours

local function resolve(ok)
    if not active then return end
    local p = active
    active = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    p:resolve(ok == true)
end

local function clampNum(v, lo, hi, def)
    v = tonumber(v)
    if not v then return def end
    return math.max(lo, math.min(hi, v))
end

local function Start(opts)
    if active then return false end
    if type(opts) ~= 'table' then opts = Config.Difficulty[opts or 'medium'] or Config.Difficulty.medium end
    local base = Config.Difficulty.medium
    local game = {
        zone = clampNum(opts.zone, 10, 160, base.zone),
        speed = clampNum(opts.speed, 0.2, 2.5, base.speed),
        rounds = math.floor(clampNum(opts.rounds, 1, 10, base.rounds)),
        title = type(opts.title) == 'string' and opts.title:sub(1, 40) or L('ui_title'),
        key = Config.KeyLabel,
        locale = GetLocaleTable(),
    }
    active = promise.new()
    local p = active
    SendNUIMessage({ action = 'open', data = game })
    SetNuiFocus(true, false)
    return Citizen.Await(p)
end

exports('Start', Start)
exports('IsActive', function() return active ~= nil end)
exports('Cancel', function() resolve(false) end)

RegisterNUICallback('result', function(data, cb) cb('ok') resolve(data and data.ok == true) end)
RegisterNUICallback('close', function(_, cb) cb('ok') resolve(false) end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and active then SetNuiFocus(false, false) end
end)

if Config.Debug and Config.TestCommand ~= '' then
    RegisterCommand(Config.TestCommand, function(_, args)
        CreateThread(function()
            local ok = Start(args[1] or 'medium')
            Bridge.Notify(L(ok and 'ui_success' or 'ui_fail'), ok and 'success' or 'error')
        end)
    end, false)
end
