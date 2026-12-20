-- Callbacks NUI -> Lua : relais vers le serveur (liste blanche) et actions locales.
-- `pop:ready` et `close` sont gérés par le bridge. Rien n'est relayé si l'ordinateur n'est pas ouvert.

Computer = Computer or {}
Computer.Client = Computer.Client or {}
local C = Computer.Client

local NOT_OPEN = { ok = false, err = 'error' }
local APP_DATA_MAX = (Computer.Limits and Computer.Limits.appData) or 4096

-- Noms NUI relayés tels quels vers `pop_computer:<nom>` (le serveur refait tous les contrôles).
local RELAY = {
    'docs:list', 'docs:get', 'docs:save', 'docs:delete',
    'settings:set',
    'mail:list', 'mail:get', 'mail:send', 'mail:delete', 'mail:search',
    'web:directory',
    'ads:list', 'ads:create', 'ads:delete',
}

local function reply(cb)
    return function(res)
        if type(res) ~= 'table' then res = { ok = false, err = 'error' } end
        cb(res)
    end
end

for _, name in ipairs(RELAY) do
    local cbName = 'pop_computer:' .. name
    RegisterNUICallback(name, function(data, cb)
        if not C.IsOpen() then return cb(NOT_OPEN) end
        Callback.Trigger(cbName, reply(cb), type(data) == 'table' and data or {})
    end)
end

-- Applis tierces : l'appId vient de l'iframe (external.js), le serveur contrôle jobs et tailles.
RegisterNUICallback('app:call', function(data, cb)
    if not C.IsOpen() then return cb(NOT_OPEN) end
    if type(data) ~= 'table' or type(data.appId) ~= 'string' or type(data.action) ~= 'string' then
        return cb({ ok = false, err = 'app_error' })
    end
    local payload = data.data
    if payload ~= nil and #json.encode(payload) > APP_DATA_MAX then
        return cb({ ok = false, err = 'app_error' })
    end
    Callback.Trigger('pop_computer:app:call', reply(cb), data.appId, data.action, payload)
end)

-- GPS de l'Annuaire : local, coordonnées lues dans la config (jamais envoyées par la NUI).
RegisterNUICallback('web:gps', function(data, cb)
    if not C.IsOpen() then return cb(NOT_OPEN) end
    local index = type(data) == 'table' and tonumber(data.index) or nil
    local entry = index and Config.Directory and Config.Directory[math.floor(index)]
    if type(entry) ~= 'table' or not entry.coords then return cb({ ok = false, err = 'error' }) end
    SetNewWaypoint(entry.coords.x + 0.0, entry.coords.y + 0.0)
    Bridge.Notify(L('web_gps_set'), 'success')
    cb({ ok = true })
end)
