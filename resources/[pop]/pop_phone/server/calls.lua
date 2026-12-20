-- Appels joueur à joueur. L'état vit en mémoire (une table par appel) ; la base garde l'historique.
-- Voix : pma-voice côté serveur (setPlayerCall), le serveur seul choisit le canal. Aucune boucle : une échéance de
-- sonnerie par appel, puis, pendant la communication seulement, une vérification toutes les 20 s (SetTimeout en chaîne).

Phone = Phone or {}
Phone.Calls = {}
local Calls = Phone.Calls
local S = PhoneShared

local CHECK_MS = 20000

local calls = {}    -- [id] = { id, from, to, fn, tn, state = 'ring' | 'active', answeredAt }
local byPlayer = {} -- [src] = id

local function voiceReady() return GetResourceState('pma-voice') == 'started' end

local function voice(src, channel)
    if not voiceReady() then return end
    local ok, err = pcall(function() exports['pma-voice']:setPlayerCall(src, channel) end)
    if not ok and Config.Debug then print(('[pop_phone] pma-voice setPlayerCall: %s'):format(tostring(err))) end
end

local function tell(src, data)
    if src and GetPlayerName(src) then TriggerClientEvent('pop_phone:client:call', src, data) end
end

local function settingsOf(src)
    local u = Phone.Numbers.All()[src]
    return u and u.settings or Phone.Numbers.DefaultSettings()
end

--- Termine l'appel : voix coupée, historique, fin envoyée aux participants (sauf `actor`, qui a déjà sa réponse).
local function finish(c, status, why, actor)
    if not calls[c.id] then return end
    calls[c.id] = nil
    if byPlayer[c.from] == c.id then byPlayer[c.from] = nil end
    if byPlayer[c.to] == c.id then byPlayer[c.to] = nil end
    if c.state == 'active' then
        voice(c.from, 0)
        voice(c.to, 0)
    end
    Phone.DB.UpdateCall(c.id, status, c.answeredAt, os.time())
    if actor ~= c.from then tell(c.from, { id = c.id, state = 'end', why = why, from = c.tn, out = true }) end
    if actor ~= c.to then tell(c.to, { id = c.id, state = 'end', why = why, from = c.fn, name = c.name }) end
end

local function alive(src)
    return Bridge.GetPlayer(src) ~= nil and Phone.Numbers.Get(src) ~= nil and Phone.Carries(src)
end

local function check(id)
    local c = calls[id]
    if not c or c.state ~= 'active' then return end
    if not alive(c.from) or not alive(c.to) then return finish(c, 'answered', 'lost') end
    SetTimeout(CHECK_MS, function() check(id) end)
end

--- Appel en cours ou en sonnerie de `src`, pour la réouverture du téléphone : { id, state, from, out?, name? }.
function Calls.Current(src)
    local c = calls[byPlayer[src] or 0]
    if not c then return nil end
    local mine = c.from == src
    return { id = c.id, state = c.state, from = mine and c.tn or c.fn, out = mine or nil, name = (not mine) and c.name or nil }
end

function Calls.InCall(src) return byPlayer[src] ~= nil end

--- Fin propre au départ du joueur, au changement de personnage ou à la perte de l'objet.
function Calls.Forget(src)
    local c = calls[byPlayer[src] or 0]
    if c then finish(c, c.state == 'active' and 'answered' or 'missed', 'lost', src) end
end

--- pop_phone:phone:call { to }
function Calls.Call(src, data)
    local u, err = Phone.Guard(src, { name = 'phoneCall', rate = 1, window = 5, payload = data, maxBytes = 128 })
    if not u then return Phone.Fail(err) end
    if not voiceReady() then return Phone.Fail('err_no_voice') end
    if type(data) ~= 'table' or not S.NumberValid(data.to) then return Phone.Fail('err_payload') end
    if data.to == u.number then return Phone.Fail('err_self') end
    local row = Phone.DB.Lookup(data.to)
    if not row then return Phone.Fail('err_not_found') end
    if row.kind ~= 'phone' then return Phone.Fail('err_unreachable') end
    if Phone.Numbers.BlockedBy(Phone.Numbers.BlockedOf(data.to, row), u.number) then return Phone.Fail('err_unreachable') end
    if byPlayer[src] then return Phone.Fail('err_busy') end
    local now = os.time()
    local id = Phone.DB.InsertCall(u.number, data.to, now)
    if not id then return Phone.Fail('err_db') end
    local to = Phone.Numbers.SourceOf(data.to)
    if not to or not Phone.Carries(to) then
        Phone.DB.UpdateCall(id, 'missed', nil, now)
        return Phone.Fail('err_unreachable', { callId = id })
    end
    if byPlayer[to] then
        Phone.DB.UpdateCall(id, 'busy', nil, now)
        return Phone.Fail('err_busy', { callId = id })
    end
    local tu = Phone.Numbers.All()[to]
    local c = { id = id, from = src, to = to, fn = u.number, tn = data.to, state = 'ring' }
    c.name = Phone.DB.ContactName(tu.identifier, u.number)
    calls[id], byPlayer[src], byPlayer[to] = c, id, id
    local st = settingsOf(to)
    tell(to, { id = id, state = 'ring', from = u.number, name = c.name, silent = st.silent == true, ringFile = st.ring, vol = st.vol })
    SetTimeout(Config.RingSeconds * 1000, function()
        local cur = calls[id]
        if cur and cur.state == 'ring' then finish(cur, 'missed', 'missed') end
    end)
    return { ok = true, callId = id }
end

local function mine(src, callId)
    local id = S.Int(callId, 1, S.BIG)
    local c = id and calls[id]
    if not c or (c.from ~= src and c.to ~= src) then return nil end
    return c
end

--- pop_phone:phone:answer callId : seul l'appelé, pendant la sonnerie.
function Calls.Answer(src, callId)
    local u, err = Phone.Guard(src, { name = 'phoneAnswer', rate = 2, payload = callId, maxBytes = 64 })
    if not u then return Phone.Fail(err) end
    local c = mine(src, callId)
    if not c or c.to ~= src or c.state ~= 'ring' then return Phone.Fail('err_not_found') end
    c.state, c.answeredAt = 'active', os.time()
    local channel = Config.CallChannelBase + c.id
    voice(c.from, channel)
    voice(c.to, channel)
    tell(c.from, { id = c.id, state = 'active', from = c.tn, out = true })
    local id = c.id
    SetTimeout(CHECK_MS, function() check(id) end)
    return { ok = true, channel = channel }
end

--- pop_phone:phone:decline callId : refus par l'appelé pendant la sonnerie.
function Calls.Decline(src, callId)
    local u, err = Phone.Guard(src, { name = 'phoneDecline', rate = 2, payload = callId, maxBytes = 64, allowDead = true })
    if not u then return Phone.Fail(err) end
    local c = mine(src, callId)
    if not c or c.to ~= src or c.state ~= 'ring' then return Phone.Fail('err_not_found') end
    finish(c, 'declined', 'declined', src)
    return { ok = true }
end

--- pop_phone:phone:hangup callId : l'un des deux participants (autorisé mort).
function Calls.Hangup(src, callId)
    local u, err = Phone.Guard(src, { name = 'phoneHangup', rate = 2, payload = callId, maxBytes = 64, allowDead = true, noItem = true })
    if not u then return Phone.Fail(err) end
    local c = mine(src, callId)
    if not c then return Phone.Fail('err_not_found') end
    if c.state == 'ring' then
        finish(c, 'missed', c.from == src and 'cancelled' or 'declined', src)
    else
        finish(c, 'answered', 'hangup', src)
    end
    return { ok = true }
end

--- pop_phone:phone:history : 50 derniers appels ; remet la pastille à zéro.
function Calls.History(src)
    local u, err = Phone.Guard(src, { name = 'phoneHistory', rate = 2 })
    if not u then return Phone.Fail(err) end
    local items = {}
    for _, r in ipairs(Phone.DB.CallHistory(u.number)) do
        local out = r.from_number == u.number
        local dir = out and 'out' or (r.status == 'answered' and 'in' or 'missed')
        local secs = (r.answered_at and r.ended_at) and math.max(0, r.ended_at - r.answered_at) or 0
        items[#items + 1] = { id = tonumber(r.id), peer = out and r.to_number or r.from_number, dir = dir, at = tonumber(r.started_at), secs = secs }
    end
    local now = os.time()
    u.seen = now
    Phone.DB.SetSeenCalls(u.identifier, now)
    return { ok = true, items = items }
end

--- pop_phone:phone:voicemail { to, text } : message vocal écrit (stocké comme message `ref = 'vm'`).
function Calls.Voicemail(src, data)
    local u, err = Phone.Guard(src, { name = 'phoneVm', rate = 1, payload = data, maxBytes = 1536 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' or not S.NumberValid(data.to) then return Phone.Fail('err_payload') end
    local ok, terr = S.Text(data.text, 1, S.Limits.voicemail, true)
    if not ok then return Phone.Fail(terr) end
    if data.to == u.number then return Phone.Fail('err_self') end
    local row = Phone.DB.Lookup(data.to)
    if not row then return Phone.Fail('err_not_found') end
    if row.kind ~= 'phone' then return Phone.Fail('err_unreachable') end
    if Phone.Numbers.BlockedBy(Phone.Numbers.BlockedOf(data.to, row), u.number) then return Phone.Fail('err_unreachable') end
    local id = Phone.DB.InsertMessage(u.number, data.to, data.text, 'text', 'vm', os.time())
    if not id then return Phone.Fail('err_db') end
    local dst = Phone.Numbers.SourceOf(data.to)
    if dst then
        local du = Phone.Numbers.All()[dst]
        Bridge.Notify(dst, L('call_voicemail', Phone.DB.ContactName(du.identifier, u.number) or u.number), 'info')
    end
    return { ok = true, id = id }
end

--- pop_phone:phone:voicemails : 30 derniers messages vocaux reçus.
function Calls.Voicemails(src)
    local u, err = Phone.Guard(src, { name = 'phoneVms', rate = 2 })
    if not u then return Phone.Fail(err) end
    local items = {}
    for _, r in ipairs(Phone.DB.Voicemails(u.number)) do
        items[#items + 1] = { id = tonumber(r.id), from = r.from_number, text = r.body, at = tonumber(r.sent_at) }
    end
    return { ok = true, items = items }
end

Callback.Register('pop_phone:phone:call', function(src, data) return Calls.Call(src, data) end)
Callback.Register('pop_phone:phone:answer', function(src, id) return Calls.Answer(src, id) end)
Callback.Register('pop_phone:phone:decline', function(src, id) return Calls.Decline(src, id) end)
Callback.Register('pop_phone:phone:hangup', function(src, id) return Calls.Hangup(src, id) end)
Callback.Register('pop_phone:phone:history', function(src) return Calls.History(src) end)
Callback.Register('pop_phone:phone:voicemail', function(src, data) return Calls.Voicemail(src, data) end)
Callback.Register('pop_phone:phone:voicemails', function(src) return Calls.Voicemails(src) end)
