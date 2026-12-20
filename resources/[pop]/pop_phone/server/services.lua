-- Services : appel de la police, des urgences ou d'un mécano avec un court message. Position prise par le serveur.
-- Police : exports.pop_police:createCall si lancé. Sinon (et pour les autres services) alerte directe aux joueurs du
-- métier en service. Event local `pop_phone:serviceCall` pour brancher un autre dispatch (AddEventHandler).

Phone = Phone or {}
Phone.Services = {}
local Sv = Phone.Services
local S = PhoneShared

local COOLDOWN = 60
local last = {} -- [src][serviceId] = seconde
local counter = 0

function Sv.Find(id)
    for _, s in ipairs(Config.Services) do if s.id == id then return s end end
    return nil
end

--- Joueurs du métier `service.jobs`, en service.
local function responders(service)
    local out = {}
    for _, p in ipairs(Bridge.GetPlayers()) do
        if Bridge.HasJob(p, service.jobs) then
            local job = Bridge.GetJob(p)
            if job and job.onDuty ~= false then out[#out + 1] = p end
        end
    end
    return out
end

--- pop_phone:services:call { id, text? }
function Sv.Call(src, data)
    local u, err = Phone.Guard(src, { name = 'service', rate = 1, payload = data, maxBytes = 1024 })
    if not u then return Phone.Fail(err) end
    if not Phone.Settings.ServicesAllowed() then return Phone.Fail('err_unavailable') end
    if type(data) ~= 'table' or type(data.id) ~= 'string' then return Phone.Fail('err_payload') end
    local service = Sv.Find(data.id)
    if not service then return Phone.Fail('err_payload') end
    local text = data.text == nil and '' or data.text
    if text ~= '' then
        local ok, terr = S.Text(text, 0, S.Limits.serviceText, false)
        if not ok then return Phone.Fail(terr) end
    end
    local now = os.time()
    last[src] = last[src] or {}
    local prev = last[src][service.id]
    if prev and now - prev < COOLDOWN then return Phone.Fail('cooldown', { wait = COOLDOWN - (now - prev) }) end
    local coords = Bridge.GetCoords(src)
    if not coords then return Phone.Fail('err_unavailable') end

    local done = false
    if service.id == 'police' and GetResourceState('pop_police') == 'started' then
        local label = L('service_call_label', text ~= '' and text or L('service_police'))
        local ok, res = pcall(function() return exports.pop_police:createCall(2, label, coords, u.number, 'PHONE') end)
        done = ok and res ~= false and res ~= nil
    end
    if not done then
        local list = responders(service)
        if #list == 0 then return Phone.Fail('err_no_unit') end
        counter = counter + 1
        local alert = { id = counter, service = service.id, from = u.number, text = text, x = coords.x, y = coords.y }
        for _, p in ipairs(list) do TriggerClientEvent('pop_phone:client:alert', p, alert) end
    end
    last[src][service.id] = now
    TriggerEvent('pop_phone:serviceCall', src, service.id, coords, text, u.number)
    return { ok = true }
end

function Sv.Forget(src) last[src] = nil end

Callback.Register('pop_phone:services:call', function(src, data) return Sv.Call(src, data) end)
