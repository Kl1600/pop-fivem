-- Réseau POP : SMS entre tablettes et téléphones pop_phone (SPEC pop_phone, section 15.2).
-- Annuaire commun `pop_numbers` (créé par DB.NetInstall). Chaque appareil garde sa copie des messages ;
-- pop_phone remet vers une tablette par l'export NetDeliver ci-dessous, la tablette remet vers un téléphone par
-- exports.pop_phone:NetDeliver. Appels tablette <-> téléphone : V2. Aucune boucle.

Tablet = Tablet or {}
Tablet.Net = {}
local N = Tablet.Net
local P = Tablet.Peer

local PEERS = { pop_phone = true }
local KINDS = { text = true, location = true }

local function phoneOk(p) return type(p) == 'string' and Tablet.Device.PhoneValid(p, Config.Phone.Format) end

--- true si `number` appartient à un téléphone pop_phone.
function N.IsPhone(number)
    return MySQL.scalar.await("SELECT 1 FROM pop_numbers WHERE number = ? AND kind = 'phone' LIMIT 1", { number }) ~= nil
end

--- Remet `m = { from, to, body, kind, ref }` à pop_phone. true si le téléphone l'a accepté.
function N.ToPhone(m)
    if GetResourceState('pop_phone') ~= 'started' then return false end
    local ok, res = pcall(function() return exports.pop_phone:NetDeliver(m) end)
    return ok and res == true
end

--- Export NetDeliver : SMS venant d'un téléphone pop_phone. msg = { from, to, body, kind = 'text' | 'location', ref? }.
function N.Deliver(msg)
    local res = type(GetInvokingResource) == 'function' and GetInvokingResource() or nil
    if not PEERS[res] then return false, 'err_unknown_call' end
    if type(msg) ~= 'table' or not Tablet.Limits.Payload(msg, 2560) then return false, 'err_payload' end
    if not phoneOk(msg.from) or not phoneOk(msg.to) or msg.from == msg.to then return false, 'err_payload' end
    local kind = msg.kind == nil and 'text' or msg.kind
    if type(kind) ~= 'string' or not KINDS[kind] then return false, 'err_payload' end
    local body, ref = '', nil
    if kind == 'text' then
        local ok, ferr = Tablet.Limits.Field('message', msg.body, { min = 1, multiline = true })
        if not ok then return false, ferr end
        body = msg.body
    else
        if type(msg.ref) ~= 'string' or #msg.ref > 32 or not msg.ref:match('^%-?%d+%.?%d*,%-?%d+%.?%d*$') then return false, 'err_payload' end
        ref = msg.ref
    end
    local serial = Tablet.DB.SerialOfPhone(msg.to)
    if not serial then return false, 'err_not_found' end
    if not N.IsPhone(msg.from) then return false, 'err_not_found' end
    if P.Blocked(serial, msg.from) then return false, 'err_unreachable' end
    local now = Tablet.Now()
    local id = Tablet.DB.InsertMessage(msg.from, msg.to, body, kind, ref, now)
    if not id then return false, 'err_db' end
    local pv = kind == 'location' and L('msg_location') or body:sub(1, Tablet.Comm.preview)
    P.Alert(msg.to, 'messages', { name = 'message', data = { id = id, from = msg.from, to = msg.to, kind = kind, body = pv, at = now } },
        L('msg_notif', msg.from, pv))
    return true
end

exports('NetDeliver', function(msg) return N.Deliver(msg) end)
