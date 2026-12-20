-- Ouverture du téléphone (données de démarrage) et réglages du personnage.

Phone = Phone or {}
Phone.Settings = {}
local St = Phone.Settings
local S = PhoneShared

local function started(name) return GetResourceState(name) == 'started' end

--- Capteur photo disponible (screencapture ou screenshot-basic).
function St.CameraReady()
    return started('screencapture') or started('screenshot-basic')
end

function St.BankAllowed()
    return started('pop_bank') and Bridge.Framework ~= 'standalone'
end

function St.ServicesAllowed()
    return Bridge.Framework ~= 'standalone'
end

--- Applis visibles, dans l'ordre de PhoneShared.Apps (SPEC 7.4).
function St.Apps()
    local show = {
        telephone = true, messages = true, contacts = true, reglages = true,
        camera = St.CameraReady(), photos = St.CameraReady(),
        banque = St.BankAllowed(), services = St.ServicesAllowed(),
    }
    local out = {}
    for _, id in ipairs(S.Apps) do if show[id] then out[#out + 1] = id end end
    return out
end

local function servicesList()
    local out = {}
    for _, s in ipairs(Config.Services) do out[#out + 1] = { id = s.id, color = s.color, icon = s.icon } end
    return out
end

--- Notifications récentes de l'écran verrouillé (5 au plus, la plus récente d'abord).
local function recent(u)
    local rows = Phone.DB.Recent(u.identifier, u.number, u.seen)
    table.sort(rows, function(a, b) return (tonumber(a.at) or 0) > (tonumber(b.at) or 0) end)
    local out = {}
    for i = 1, math.min(#rows, S.Limits.recent) do
        local r = rows[i]
        local title = (type(r.name) == 'string' and r.name ~= '') and r.name or r.peer
        local body
        if r.app == 'telephone' then
            body = L('call_missed', title)
        else
            body = S.Preview(r.kind, r.body, r.kind == 'photo' and L('msg_photo') or L('msg_location'))
        end
        out[#out + 1] = { app = r.app, title = title, body = body, at = tonumber(r.at) or 0 }
    end
    return out
end

--- pop_phone:open : contrôles (vivant, objet porté), puis données de démarrage.
function St.Open(src)
    local u, err = Phone.Guard(src, { name = 'open', rate = 1 })
    if not u then return Phone.Fail(err) end
    local badges = {}
    local unread = Phone.DB.UnreadCount(u.number)
    if unread > 0 then badges.messages = unread end
    local missed = Phone.DB.MissedCount(u.number, u.seen)
    if missed > 0 then badges.telephone = missed end
    return {
        ok = true,
        boot = {
            number = u.number,
            settings = u.settings,
            apps = St.Apps(),
            badges = badges,
            recent = recent(u),
            services = St.ServicesAllowed() and servicesList() or {},
            wallpapers = Config.Wallpapers,
            ringtones = Config.Ringtones,
            currency = Config.Currency,
            call = Phone.Calls and Phone.Calls.Current(src) or nil,
        },
    }
end

local ALLOWED = { wall = true, ring = true, vol = true, silent = true, dark = true }

--- pop_phone:settings:save { wall?, ring?, vol?, silent?, dark? }
function St.Save(src, data)
    local u, err = Phone.Guard(src, { name = 'settings', rate = 2, payload = data, maxBytes = 256 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' then return Phone.Fail('err_payload') end
    local nset = {}
    for k, v in pairs(u.settings) do nset[k] = v end
    for k, v in pairs(data) do
        if ALLOWED[k] then
            if k == 'wall' then
                local pid = type(v) == 'string' and tonumber(v:match('^photo:(%d+)$'))
                if S.IndexOf(Config.Wallpapers, v) then
                    nset.wall = v
                elseif pid and S.Int(pid, 1, S.BIG) and Phone.DB.PhotoOwned(u.identifier, pid) then
                    nset.wall = 'photo:' .. pid
                else
                    return Phone.Fail('err_payload')
                end
            elseif k == 'ring' then
                if not S.IndexOf(Config.Ringtones, v) then return Phone.Fail('err_payload') end
                nset.ring = v
            elseif k == 'vol' then
                local vol = S.Int(v, 0, 100)
                if not vol then return Phone.Fail('err_payload') end
                nset.vol = vol
            else
                if type(v) ~= 'boolean' then return Phone.Fail('err_payload') end
                nset[k] = v
            end
        end
    end
    u.settings = nset
    Phone.DB.SetSettings(u.identifier, nset)
    return { ok = true, settings = nset }
end

Callback.Register('pop_phone:open', function(src) return St.Open(src) end)
Callback.Register('pop_phone:settings:save', function(src, data) return St.Save(src, data) end)
