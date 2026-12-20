-- pop_admin : staff en ligne, état « en service », alertes et anti-spam des events.
-- Tout est en mémoire serveur, nettoyé à la déconnexion. Aucun thread.
-- luacheck: globals Staff Roles Need

Staff = {}

local duty = {}       -- [src] = bool (calculé à la première demande)
local throttle = {}   -- [src] = { [clé] = GetGameTimer() du dernier appel accepté }

function Staff.IsStaff(src)
    return Roles.Has(src, 'menu')
end

function Staff.OnDuty(src)
    if not Staff.IsStaff(src) then return false end
    if duty[src] == nil then duty[src] = Config.DutyDefault ~= false end
    return duty[src]
end

function Staff.SetDuty(src, state)
    duty[src] = state == true
    TriggerClientEvent('pop_admin:duty:state', src, duty[src])
end

-- Parcourt le staff en ligne ayant `perm` (en service ou non).
function Staff.Each(perm, fn)
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        if s and Roles.Has(s, 'menu') and Roles.Has(s, perm) then fn(s) end
    end
end

-- Notifie le staff en ligne et en service ayant `perm` (sound = true : son d'alerte côté client).
function Staff.Alert(perm, msg, kind, sound)
    Staff.Each(perm, function(s)
        if Staff.OnDuty(s) then
            TriggerClientEvent('pop_admin:notify', s, msg, kind or 'info', sound == true)
        end
    end)
end

-- false si la même action est rappelée moins de `ms` millisecondes après la précédente.
function Staff.Throttle(src, key, ms)
    local now = GetGameTimer()
    local t = throttle[src]
    if not t then
        t = {}
        throttle[src] = t
    end
    if t[key] and now - t[key] < ms then return false end
    t[key] = now
    return true
end

-- Staff connecté, staff en service.
function Staff.Counts()
    local online, onDuty = 0, 0
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        if s and Staff.IsStaff(s) then
            online = online + 1
            if Staff.OnDuty(s) then onDuty = onDuty + 1 end
        end
    end
    return online, onDuty
end

-- Interrupteur « En service ». La notification est affichée par le client.
RegisterNetEvent('pop_admin:duty:set', function(state)
    local src = source
    if not Need(src, 'menu') then return end
    if not Staff.Throttle(src, 'duty', 500) then return end
    Staff.SetDuty(src, state == true)
end)

AddEventHandler('playerDropped', function()
    local src = source
    duty[src] = nil
    throttle[src] = nil
end)
