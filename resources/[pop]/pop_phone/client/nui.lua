-- Callbacks NUI (`phone:*`). La page ne parle au serveur que par le relais `phone:relay` (liste blanche) :
-- le serveur refait tous les contrôles, ce relais n'est pas une sécurité.

PhoneC = PhoneC or {}
local S = PhoneShared

--- Envoie un message à la page (`SendNUIMessage`).
function PhoneC.Post(action, data)
    SendNUIMessage({ action = action, data = data or {} })
end

local function localeInfo()
    local loc = GetLocaleTable()
    return loc, loc._rtl == true
end

RegisterNUICallback('phone:ready', function(_, cb)
    local loc, rtl = localeInfo()
    cb({ ok = true, locale = loc, rtl = rtl, accent = Config.AccentColor, lang = Config.Locale })
    if PhoneC.IsOpen() and PhoneC.Reopen then PhoneC.Reopen() end
end)

RegisterNUICallback('phone:close', function(_, cb)
    PhoneC.Close()
    cb({ ok = true })
end)

RegisterNUICallback('phone:relay', function(data, cb)
    local name = type(data) == 'table' and data.name or nil
    if type(name) ~= 'string' or not S.Relay[name] then return cb({ ok = false, err = 'err_unknown_call' }) end
    if not PhoneC.IsOpen() then return cb({ ok = false, err = 'err_session' }) end
    local payload = data.data
    local ok, encoded = pcall(json.encode, payload == nil and {} or payload)
    local max = name == 'photos:save' and S.Limits.relayPhoto or S.Limits.relaySmall
    if not ok or #encoded > max then return cb({ ok = false, err = 'err_too_large' }) end
    Callback.Trigger('pop_phone:' .. name, function(res)
        if type(res) ~= 'table' then res = { ok = false, err = 'err_timeout' } end
        cb(res)
    end, payload)
end)

RegisterNUICallback('phone:camera', function(data, cb)
    if type(data) ~= 'table' or not PhoneC.IsOpen() then return cb({ ok = false }) end
    local Cam = PhoneC.Camera
    local action = data.action
    if action == 'start' then return cb(Cam.Start()) end
    if action == 'stop' then Cam.Stop() return cb({ ok = true }) end
    if action == 'selfie' then return cb({ ok = Cam.Selfie(data.on == true) }) end
    if action == 'zoom' then return cb({ ok = Cam.Zoom(data.level) }) end
    if action == 'look' then return cb({ ok = Cam.Look(data.dx, data.dy) }) end
    cb({ ok = false })
end)

RegisterNUICallback('phone:waypoint', function(data, cb)
    local x, y = type(data) == 'table' and data.x, type(data) == 'table' and data.y
    local function fine(v) return type(v) == 'number' and v == v and math.abs(v) <= 10000 end
    if not fine(x) or not fine(y) then return cb({ ok = false }) end
    SetNewWaypoint(x + 0.0, y + 0.0)
    cb({ ok = true })
end)
