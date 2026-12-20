-- Messages (SMS) : conversations par numéro, texte, photo de la galerie, position donnée par le serveur.
-- Non-lus, accusé « Lu », blocage. Un SMS vers une tablette POP passe par exports.pop_tablet:NetDeliver (SPEC 6.2).
-- Aucune boucle : un envoi = une insertion + un push au destinataire en ligne.

Phone = Phone or {}
Phone.Messages = {}
local M = Phone.Messages
local S = PhoneShared
local Lim = S.Limits

local KINDS = { text = true, photo = true, location = true }

local function preview(kind, body)
    return S.Preview(kind, body, kind == 'photo' and L('msg_photo') or kind == 'location' and L('msg_location') or nil)
end
M.PreviewOf = preview

--- Interlocuteur valide : un numéro, ou le nom court d'un script (messages `sys`).
local function peerOk(p)
    return S.NumberValid(p) or S.SysNameValid(p)
end

--- Prévient le téléphone `to` s'il est en ligne (push NUI + notification si fermé, côté client).
function M.Push(to, id, from, kind, body, at, sys)
    local dst = Phone.Numbers.SourceOf(to)
    if not dst then return false end
    local du = Phone.Numbers.All()[dst]
    local name = (not sys) and Phone.DB.ContactName(du.identifier, from) or nil
    TriggerClientEvent('pop_phone:client:message', dst, {
        id = id, from = from, name = name, to = to, kind = kind, body = preview(kind, body), at = at,
        silent = du.settings.silent == true, sys = sys or nil,
        vol = du.settings.vol,
    })
    return true
end

--- Valide le contenu d'un SMS (texte, photo, position). Renvoie body, ref ou nil + erreur.
local function content(src, u, kind, data)
    if kind == 'text' then
        local ok, err = S.Text(data.body, 1, Lim.text, true)
        if not ok then return nil, nil, err end
        return data.body, nil
    elseif kind == 'photo' then
        local pid = S.Int(data.ref, 1, S.BIG)
        if not pid or not Phone.DB.PhotoOwned(u.identifier, pid) then return nil, nil, 'err_not_found' end
        return '', tostring(pid)
    end
    local pos = Bridge.GetCoords(src)
    if not pos then return nil, nil, 'err_unavailable' end
    return '', S.LocRef(pos.x, pos.y)
end

--- Envoi vers une tablette POP. true si la tablette l'a accepté.
local function toTablet(m)
    if GetResourceState('pop_tablet') ~= 'started' then return false end
    local ok, res = pcall(function() return exports.pop_tablet:NetDeliver(m) end)
    return ok and res == true
end

--- pop_phone:messages:send { to, body?, kind?, ref? }
function M.Send(src, data)
    local u, err = Phone.Guard(src, { name = 'msgSend', rate = 1, payload = data, maxBytes = 2560 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' then return Phone.Fail('err_payload') end
    local kind = data.kind == nil and 'text' or data.kind
    if type(kind) ~= 'string' or not KINDS[kind] then return Phone.Fail('err_payload') end
    if not S.NumberValid(data.to) then return Phone.Fail('err_payload') end
    if data.to == u.number then return Phone.Fail('err_self') end
    local row = Phone.DB.Lookup(data.to)
    if not row then return Phone.Fail('err_not_found') end
    if row.kind == 'tablet' then
        if kind == 'photo' then return Phone.Fail('err_unavailable') end
    elseif Phone.Numbers.BlockedBy(Phone.Numbers.BlockedOf(data.to, row), u.number) then
        return Phone.Fail('err_unreachable')
    end
    local body, ref, cerr = content(src, u, kind, data)
    if not body then return Phone.Fail(cerr) end
    local now = os.time()
    if row.kind == 'tablet' then
        if not toTablet({ from = u.number, to = data.to, body = body, kind = kind, ref = ref }) then return Phone.Fail('err_unreachable') end
    end
    local id = Phone.DB.InsertMessage(u.number, data.to, body, kind, ref, now)
    if not id then return Phone.Fail('err_db') end
    if row.kind == 'phone' then M.Push(data.to, id, u.number, kind, body, now) end
    return { ok = true, msg = { id = id, me = true, from = u.number, kind = kind, body = body, ref = ref, at = now, read = false } }
end

--- pop_phone:messages:threads : 100 conversations au plus, la plus récente d'abord (messages vocaux exclus).
function M.Threads(src)
    local u, err = Phone.Guard(src, { name = 'msgThreads', rate = 3 })
    if not u then return Phone.Fail(err) end
    local items = {}
    for _, m in ipairs(Phone.DB.Threads(u.number)) do
        local mine = m.from_number == u.number
        local peer = mine and m.to_number or m.from_number
        items[#items + 1] = {
            id = peer, group = false, unread = tonumber(m.unread) or 0, sys = (not S.NumberValid(peer)) or nil,
            last = { kind = m.kind, body = preview(m.kind, m.body), me = mine, at = tonumber(m.sent_at), read = m.read_at ~= nil },
        }
    end
    return { ok = true, items = items, pins = {}, blocked = u.blocked, me = u.number }
end

--- pop_phone:messages:thread { phone, before? } : 30 messages, du plus ancien au plus récent.
function M.Thread(src, data)
    local u, err = Phone.Guard(src, { name = 'msgThread', rate = 4, payload = data, maxBytes = 256 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' or not peerOk(data.phone) then return Phone.Fail('err_payload') end
    local before = data.before == nil and S.BIG or S.Int(data.before, 1, S.BIG)
    if not before then return Phone.Fail('err_payload') end
    local rows = Phone.DB.Thread(u.number, data.phone, before)
    local items = {}
    for i = #rows, 1, -1 do
        local m = rows[i]
        items[#items + 1] = {
            id = tonumber(m.id), me = m.from_number == u.number, from = m.from_number, kind = m.kind, body = m.body, ref = m.ref,
            at = tonumber(m.sent_at), read = m.read_at ~= nil, sys = m.ref == 'sys' or nil,
        }
    end
    return { ok = true, items = items, more = #rows >= Lim.thread }
end

--- pop_phone:messages:read { phone } : marque lu, accusé « Lu » à l'expéditeur en ligne.
function M.Read(src, data)
    local u, err = Phone.Guard(src, { name = 'msgRead', rate = 4, payload = data, maxBytes = 256 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' or not peerOk(data.phone) then return Phone.Fail('err_payload') end
    local n = Phone.DB.MarkRead(u.number, data.phone, os.time())
    if n > 0 then
        local peer = S.NumberValid(data.phone) and Phone.Numbers.SourceOf(data.phone)
        if peer then TriggerClientEvent('pop_phone:client:read', peer, { by = u.number }) end
    end
    return { ok = true }
end

--- pop_phone:messages:block { phone, on } : 50 numéros au plus.
function M.Block(src, data)
    local u, err = Phone.Guard(src, { name = 'msgBlock', rate = 3, payload = data, maxBytes = 256 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' or type(data.on) ~= 'boolean' or not S.NumberValid(data.phone) then return Phone.Fail('err_payload') end
    if data.phone == u.number then return Phone.Fail('err_self') end
    local out = {}
    for _, p in ipairs(u.blocked) do if p ~= data.phone then out[#out + 1] = p end end
    if data.on then
        if #out >= Lim.blocked then return Phone.Fail('err_limit') end
        out[#out + 1] = data.phone
    end
    u.blocked = out
    Phone.DB.SetBlocked(u.identifier, out)
    return { ok = true, blocked = out }
end

--- pop_phone:messages:media id : image d'un message photo (lue chez l'expéditeur, jamais copiée).
function M.Media(src, id)
    local u, err = Phone.Guard(src, { name = 'msgMedia', rate = 4, payload = id, maxBytes = 64 })
    if not u then return Phone.Fail(err) end
    local mid = S.Int(id, 1, S.BIG)
    if not mid then return Phone.Fail('err_payload') end
    local data = Phone.DB.MessagePhoto(mid, u.number)
    if type(data) ~= 'string' then return Phone.Fail('err_not_found') end
    return { ok = true, data = data, kind = 'photo' }
end

--- Remise d'un SMS venant d'une autre source (script ou appareil POP), déjà validé. Insère et pousse.
function M.Store(from, to, body, kind, ref, sys)
    local now = os.time()
    local id = Phone.DB.InsertMessage(from, to, body, kind, ref, now)
    if not id then return false, 'err_db' end
    M.Push(to, id, from, kind, body, now, sys)
    return true
end

Callback.Register('pop_phone:messages:threads', function(src) return M.Threads(src) end)
Callback.Register('pop_phone:messages:thread', function(src, data) return M.Thread(src, data) end)
Callback.Register('pop_phone:messages:send', function(src, data) return M.Send(src, data) end)
Callback.Register('pop_phone:messages:read', function(src, data) return M.Read(src, data) end)
Callback.Register('pop_phone:messages:block', function(src, data) return M.Block(src, data) end)
Callback.Register('pop_phone:messages:media', function(src, id) return M.Media(src, id) end)
