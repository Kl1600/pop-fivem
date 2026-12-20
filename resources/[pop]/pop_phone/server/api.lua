-- Exports serveur (exports.pop_phone:<Nom>) : voir README.

Phone = Phone or {}
Phone.Api = {}
local Api = Phone.Api
local S = PhoneShared

--- Ouvre le téléphone si le joueur porte l'objet et est vivant (event client, le client redemande pop_phone:open).
function Phone.Open(src)
    src = tonumber(src)
    if not src or not Bridge.GetPlayer(src) then return false end
    if not Phone.Numbers.Get(src) and not Phone.Numbers.Load(src) then return false end
    if not Phone.Carries(src) then
        Bridge.Notify(src, L('no_phone'), 'error')
        return false
    end
    if Bridge.IsDead(src) then return false end
    TriggerClientEvent('pop_phone:client:open', src)
    return true
end

local function invoker()
    return type(GetInvokingResource) == 'function' and GetInvokingResource() or nil
end

local function peerAllowed(res)
    for _, p in ipairs(S.NetPeers) do if p == res then return true end end
    return false
end

--- SMS d'un script : `from` = nom court (1-20 caractères), `to` = numéro de téléphone, `body` 1-500 caractères.
--- On ne peut pas y répondre (ref = 'sys').
function Api.SendMessage(from, to, body)
    if not S.SysNameValid(from) then return false, 'err_payload' end
    if not S.NumberValid(to) then return false, 'err_payload' end
    local ok, err = S.Text(body, 1, S.Limits.text, true)
    if not ok then return false, err end
    local row = Phone.DB.Lookup(to)
    if not row or row.kind ~= 'phone' then return false, 'err_not_found' end
    if Config.Debug then print(('[pop_phone] SendMessage from %s (%s) to %s'):format(from, tostring(invoker()), to)) end
    return Phone.Messages.Store(from, to, body, 'text', 'sys', true)
end

--- Remise d'un SMS venant d'un autre appareil POP (pop_tablet). msg = { from, to, body, kind = 'text' | 'location', ref? }.
function Api.NetDeliver(msg)
    local res = invoker()
    if not peerAllowed(res) then return false, 'err_unknown_call' end
    if type(msg) ~= 'table' or Phone.Size(msg) > 2560 then return false, 'err_payload' end
    if not S.NumberValid(msg.from) or not S.NumberValid(msg.to) or msg.from == msg.to then return false, 'err_payload' end
    local kind = msg.kind == nil and 'text' or msg.kind
    local body, ref = '', nil
    if kind == 'text' then
        local ok, err = S.Text(msg.body, 1, S.Limits.text, true)
        if not ok then return false, err end
        body = msg.body
        if msg.ref == 'vm' then ref = 'vm' end
    elseif kind == 'location' then
        if not S.LocRefValid(msg.ref) then return false, 'err_payload' end
        ref = msg.ref
    else
        return false, 'err_unavailable'
    end
    local row = Phone.DB.Lookup(msg.to)
    if not row or row.kind ~= 'phone' then return false, 'err_not_found' end
    if not Phone.DB.NumberExists(msg.from) then return false, 'err_not_found' end
    if Phone.Numbers.BlockedBy(Phone.Numbers.BlockedOf(msg.to, row), msg.from) then return false, 'err_unreachable' end
    if ref == 'vm' then
        local id = Phone.DB.InsertMessage(msg.from, msg.to, body, 'text', 'vm', os.time())
        if not id then return false, 'err_db' end
        local dst = Phone.Numbers.SourceOf(msg.to)
        if dst then Bridge.Notify(dst, L('call_voicemail', msg.from), 'info') end
        return true
    end
    return Phone.Messages.Store(msg.from, msg.to, body, kind, ref, false)
end

exports('GetNumber', function(src) return Phone.Numbers.NumberOf(tonumber(src)) end)
exports('GetSourceByNumber', function(number) return S.NumberValid(number) and Phone.Numbers.SourceOf(number) or nil end)
exports('Open', function(src) return Phone.Open(src) end)
exports('IsInCall', function(src) return Phone.Calls.InCall(tonumber(src)) end)
exports('SendMessage', function(from, to, body) return Api.SendMessage(from, to, body) end)
exports('NumberExists', function(number) return S.NumberValid(number) and Phone.DB.NumberExists(number) or false end)
exports('NetDeliver', function(msg) return Api.NetDeliver(msg) end)
