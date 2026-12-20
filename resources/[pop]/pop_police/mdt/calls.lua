-- POP Police : MDT v2, dispatch (table globale MdtCalls). Appels 911, alertes du F10, appels créés par un agent.
-- Mémoire : MdtCalls.open[id] pour les appels non clos ; base écrite à la création, la prise, le retrait et la clôture.

MdtCalls = { open = {} }

local CFG = Config.Mdt.Calls
local open = MdtCalls.open
local SOURCES = { ['911'] = true, gunshot = true, backup = true, alert = true, agent = true }
local REASONS = { handled = true, false_alarm = true, no_follow = true, transferred = true } -- expired / f10 : serveur seul
local TYPES = {}
for _, t in ipairs(CFG.Types) do TYPES[t.id] = t end
local last911 = {}     -- [src] = os.time()
local streetAsk = {}   -- [callId] = src sollicité pour la rue (une seule réponse)

local function num(id) return ('A-%05d'):format(id) end

local function titleText(c)
    if c.titleKey then return L(c.titleKey) end
    return c.title or ''
end

local function takersJson(c)
    return json.encode(c.takers or {})
end

local function sources(c)
    -- Sources en service concernées par les preneurs de l'appel.
    local out, seen = {}, {}
    if not PopPolice then return out end
    for _, s in ipairs(PopPolice.DutySources()) do
        local d = PopPolice.GetDuty(s)
        if d then
            for _, t in ipairs(c.takers) do
                if (t.kind == 'agent' and t.key == d.identifier) or (t.kind == 'patrol' and d.patrolId and t.key == tostring(d.patrolId)) then
                    if not seen[s] then seen[s] = true out[#out + 1] = s end
                end
            end
        end
    end
    return out
end

-- Clé de preneur de l'agent : sa patrouille F10 s'il en a une, sinon lui-même.
local function takerOf(src)
    local d = PopPolice and PopPolice.GetDuty(src)
    if not d or not d.identifier then return nil end
    if d.patrolId then
        return { kind = 'patrol', key = tostring(d.patrolId), label = d.patrolCallsign or d.callsign or '' }
    end
    return { kind = 'agent', key = d.identifier, label = Mdt.Label(d.name, d.matricule) }
end

local function isTaker(c, src)
    local d = PopPolice and PopPolice.GetDuty(src)
    if not d then return false end
    for _, t in ipairs(c.takers) do
        if t.kind == 'agent' and t.key == d.identifier then return true end
        if t.kind == 'patrol' and d.patrolId and t.key == tostring(d.patrolId) then return true end
    end
    return false
end

function MdtCalls.NewCount()
    local n = 0
    for _, c in pairs(open) do if c.status == 'new' then n = n + 1 end end
    return n
end

local function pushCalls()
    Mdt.Push('calls', { newCalls = MdtCalls.NewCount() })
end

local function sendWaypoint(s, c)
    TriggerClientEvent('pop_police:client:waypoint', s, { x = c.x, y = c.y, label = titleText(c) })
end

-- Un agent qui n'a plus aucun appel pris repasse 10-8.
local function hasOtherTaken(s, exceptId)
    for id, c in pairs(open) do
        if id ~= exceptId and c.status == 'taken' and isTaker(c, s) then return true end
    end
    return false
end

-- Clôture (mémoire + base). by = nom affiché (nil = système), byId = identifier.
local function closeCall(c, reason, note, by, byId, actorSrc)
    if not open[c.id] then return end
    local concerned = sources(c)
    open[c.id] = nil
    streetAsk[c.id] = nil
    c.status = 'closed'
    MySQL.update.await([[UPDATE pop_police_calls SET status = 'closed', closed_reason = ?, closed_note = ?, closed_by = ?, closed_by_id = ?,
        closed_at = NOW(), takers = ? WHERE id = ?]], { reason, note, by, byId, takersJson(c), c.id })
    for _, s in ipairs(concerned) do
        if s ~= actorSrc then
            Bridge.Notify(s, L('mdt_notif_call_closed', num(c.id), by or L('mdt_reason_expired')), 'info')
        end
        if PopPolice and PopPolice.IsOnDuty(s) and not hasOtherTaken(s, c.id) then
            PopPolice.SetSituation(s, '10-8')
        end
    end
    Mdt.Log('call %s closed (%s) by %s', num(c.id), reason, tostring(by))
    pushCalls()
end

-- Expiration sans boucle : appelée à chaque liste et à chaque création.
local function expire()
    local limit = os.time() - CFG.ExpireMinutes * 60
    local old = {} -- liste d'abord : closeCall attend la base (pas de modification pendant le parcours)
    for _, c in pairs(open) do
        if c.status == 'new' and #c.takers == 0 and (c.newSince or c.createdAt) < limit then old[#old + 1] = c end
    end
    for _, c in ipairs(old) do
        closeCall(c, 'expired', nil, nil, nil)
        if c.f10Id and PopPolice then PopPolice.RemoveCall(c.f10Id) end
    end
end

-- Demande la rue au créateur (agent) ou au premier agent en service.
local function askStreet(c, creatorSrc)
    if c.street and c.street ~= '' then return end
    local target
    if creatorSrc and Mdt.OnDuty(creatorSrc) then target = creatorSrc
    elseif PopPolice then target = PopPolice.DutySources()[1] end
    if not target then return end
    streetAsk[c.id] = target
    TriggerClientEvent('pop_police:client:streetFor', target, c.id, { x = c.x, y = c.y, z = c.z })
end

-- Notification tablette à chaque agent en service (titre/texte résolus par langue).
local function notifyNew(c)
    if not PopPolice then return end
    local texts = {}
    for _, lang in ipairs(Mdt.LANGS) do
        local title = c.titleKey and Mdt.LText(lang, c.titleKey) or (c.title or '')
        local street = (c.street and c.street ~= '') and c.street or Mdt.LText(lang, 'mdt_street_unknown')
        -- NOTE: pop_tablet remplit titre et texte avec les mêmes args depuis le 1er : le texte est donc
        -- pré-rempli ici par langue (titre, rue) et seul le numéro passe dans args. Les « % » des textes
        -- libres sont retirés pour qu'aucun %s ne soit réinterprété.
        local body = Mdt.LText(lang, 'mdt_notif_call_body', (title:gsub('%%', '')), (street:gsub('%%', '')))
        while #body > 190 do -- pop_tablet refuse plus de 200 octets ; coupe sans casser un caractère
            local n = utf8.len(body)
            if not n then body = body:sub(1, 190) break end
            body = Mdt.Trunc(body, n - 1)
        end
        texts[lang] = {
            mdt_notif_call_title = Mdt.LText(lang, 'mdt_notif_call_title'),
            mdt_notif_call_body = body,
        }
    end
    for _, s in ipairs(PopPolice.DutySources()) do
        Mdt.TabletNotify(s, { titleKey = 'mdt_notif_call_title', bodyKey = 'mdt_notif_call_body', args = { num(c.id) }, texts = texts })
    end
end

--- Appel créé côté F10 (renfort, tir, alerte externe, 911, agent). extra = { source, titleKey, title, code,
--- description, street, callerId, callerName, callerSrc, creatorSrc, sync }. Renvoie l'id MDT si sync.
function MdtCalls.FromF10(call, extra)
    extra = type(extra) == 'table' and extra or {}
    local function run()
        local src = SOURCES[extra.source] and extra.source or 'alert'
        local co = type(call.coords) == 'table' and call.coords or {}
        local c = {
            f10Id = call.id, source = src,
            code = tostring(extra.code or '10-90'):sub(1, 12),
            titleKey = extra.titleKey, title = extra.title and Mdt.Trunc(tostring(extra.title), 64) or nil,
            description = extra.description and Mdt.Trunc(tostring(extra.description), 300) or nil,
            street = extra.street and Mdt.Trunc(tostring(extra.street), 80) or '',
            x = tonumber(co.x) or 0.0, y = tonumber(co.y) or 0.0, z = tonumber(co.z) or 0.0,
            level = math.max(1, math.min(3, math.floor(tonumber(call.level) or 2))),
            hits = 1, callerId = extra.callerId, callerName = extra.callerName, callerSrc = extra.callerSrc,
            status = 'new', takers = {}, createdAt = os.time(),
        }
        c.newSince = c.createdAt
        local id = MySQL.insert.await([[INSERT INTO pop_police_calls (f10_id, source, code, title, title_key, description, street, x, y, z, level,
            caller_id, caller_name, status, takers) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'new', '[]')]],
            { c.f10Id, c.source, c.code, c.title, c.titleKey, c.description, c.street, c.x, c.y, c.z, c.level, c.callerId, c.callerName })
        if not id or id <= 0 then return nil end
        c.id = id
        expire()
        open[id] = c
        askStreet(c, extra.creatorSrc)
        notifyNew(c)
        pushCalls()
        TriggerEvent('pop_police:callCreated', id, { code = c.code, title = titleText(c), level = c.level, source = c.source })
        Mdt.Log('call %s created (%s)', num(id), c.source)
        return id
    end
    if extra.sync then return run() end
    CreateThread(run)
    return nil
end

--- Fermeture venue du F10 (motif f10). src = agent F10, ou nil (système).
function MdtCalls.CloseFromF10(f10Id, src)
    for _, c in pairs(open) do
        if c.f10Id == f10Id then
            CreateThread(function()
                local by, byId
                if src then
                    local ctx = Mdt.Ctx(src)
                    by, byId = ctx.label, ctx.identifier
                end
                closeCall(c, 'f10', nil, by, byId, src)
            end)
            return
        end
    end
end

-- Prise par l'agent (ou sa patrouille). Renvoie nil ou un code d'erreur.
local function take(c, src)
    if isTaker(c, src) then return nil end
    if #c.takers >= CFG.MaxTakers then return 'complet' end
    local t = takerOf(src)
    if not t then return 'hors_service' end
    local first = #c.takers == 0 and c.status ~= 'taken'
    c.takers[#c.takers + 1] = t
    c.status = 'taken'
    MySQL.update.await("UPDATE pop_police_calls SET status = 'taken', takers = ? WHERE id = ?", { takersJson(c), c.id })
    if c.f10Id and PopPolice then PopPolice.MarkAccepted(c.f10Id, src, t.label) end
    PopPolice.SetSituation(src, '10-76')
    -- GPS : l'agent, ou chaque membre de la patrouille.
    for _, s in ipairs(t.kind == 'patrol' and sources({ takers = { t } }) or { src }) do
        sendWaypoint(s, c)
        if s ~= src then Bridge.Notify(s, L('mdt_notif_patrol_took', num(c.id)), 'info') end
    end
    if first and c.callerSrc and GetPlayerName(c.callerSrc) then
        Bridge.Notify(c.callerSrc, L('mdt_911_taken'), 'success')
    end
    Mdt.Log('call %s taken by %s', num(c.id), t.label)
    pushCalls()
    return nil
end

------------------------------------------------------------------------
-- Formats envoyés à la page (jamais de coordonnées : une distance arrondie)
------------------------------------------------------------------------
local function dist(src, c)
    local pos = Bridge.GetCoords(src)
    if not pos or (c.x == 0.0 and c.y == 0.0) then return nil end
    local d = #(pos - vector3(c.x, c.y, c.z))
    return math.floor(d / 10 + 0.5) * 10
end

local function takerLabels(takers)
    local out = {}
    for i, t in ipairs(takers or {}) do out[i] = t.label end
    return out
end

local function toCall(src, c)
    return {
        id = c.id, code = c.code, title = c.title, titleKey = c.titleKey, street = c.street, level = c.level,
        source = c.source, status = c.status, age = math.max(0, os.time() - c.createdAt), dist = dist(src, c),
        hits = c.hits, takers = takerLabels(c.takers), mine = isTaker(c, src),
    }
end

local function rowToCall(r)
    return {
        id = r.id, f10Id = r.f10_id, source = r.source, code = r.code, title = r.title, titleKey = r.title_key,
        description = r.description, street = r.street or '', x = r.x, y = r.y, z = r.z, level = r.level, hits = r.hits,
        callerId = r.caller_id, callerName = r.caller_name, status = r.status,
        takers = Mdt.Decode(r.takers, {}), createdAt = Mdt.Ts(r.created_at) or os.time(),
        closedReason = r.closed_reason, closedBy = r.closed_by, closedAt = r.closed_at,
    }
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------
Mdt.Action('calls', { duty = true }, function(src, data)
    expire()
    local limit, offset = Mdt.Page(data.page)
    local q = Mdt.Query(data.q)
    if data.tab == 'history' then
        local where, params = "status = 'closed' AND closed_at >= NOW() - INTERVAL ? DAY", { math.floor(CFG.HistoryDays) }
        if q then
            local n = Mdt.Num(q, 'A')
            local p = '%' .. Mdt.Like(q) .. '%'
            where = where .. ' AND (title LIKE ? OR street LIKE ? OR id = ?)'
            params[#params + 1], params[#params + 2], params[#params + 3] = p, p, n or 0
        end
        local rows = MySQL.query.await(([[SELECT id, source, code, title, title_key, street, level, hits, takers, created_at,
            closed_reason, closed_by, closed_at FROM pop_police_calls WHERE %s ORDER BY closed_at DESC, id DESC LIMIT %d OFFSET %d]])
            :format(where, limit + 1, offset), params) or {}
        local list = {}
        for i = 1, math.min(#rows, limit) do
            local r = rows[i]
            list[i] = {
                id = r.id, code = r.code, title = r.title, titleKey = r.title_key, street = r.street or '', level = r.level,
                source = r.source, status = 'closed', age = math.max(0, os.time() - (Mdt.Ts(r.created_at) or os.time())),
                hits = r.hits, takers = takerLabels(Mdt.Decode(r.takers, {})), mine = false,
                closedReason = r.closed_reason, closedBy = r.closed_by, closedAt = Mdt.Date(r.closed_at),
            }
        end
        return { list = list, more = #rows > limit }
    end

    local all = {}
    local n = q and Mdt.Num(q, 'A')
    local ql = q and q:lower()
    for _, c in pairs(open) do
        if not q or c.id == n or titleText(c):lower():find(ql, 1, true) or (c.street or ''):lower():find(ql, 1, true) then
            all[#all + 1] = c
        end
    end
    table.sort(all, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.id > b.id
    end)
    local list = {}
    for i = offset + 1, math.min(#all, offset + limit) do list[#list + 1] = toCall(src, all[i]) end
    return { list = list, more = #all > offset + limit }
end)

Mdt.Action('callGet', { duty = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    if not id then return { err = 'introuvable' } end
    local c = open[id]
    local out
    if c then
        out = toCall(src, c)
    else
        local r = MySQL.single.await('SELECT * FROM pop_police_calls WHERE id = ?', { id })
        if not r then return { err = 'introuvable' } end
        c = rowToCall(r)
        out = {
            id = c.id, code = c.code, title = c.title, titleKey = c.titleKey, street = c.street, level = c.level,
            source = c.source, status = c.status, age = math.max(0, os.time() - c.createdAt), hits = c.hits,
            takers = takerLabels(c.takers), mine = false,
            closedReason = c.closedReason, closedBy = c.closedBy, closedAt = Mdt.Date(c.closedAt),
        }
    end
    out.description = c.description
    out.caller = c.callerName and { name = c.callerName, ref = c.callerId and Mdt.Ref(src, c.callerId) or nil } or nil
    out.canClose = c.status ~= 'closed' and (out.mine or Mdt.Can(src, 'calls.close_any'))
    out.reportId = MySQL.scalar.await([[SELECT id FROM pop_police_reports WHERE call_id = ? AND archived = 0
        AND (status = 'published' OR author_id = ?) ORDER BY id DESC LIMIT 1]], { id, ctx.identifier or '' })
    return { call = out }
end)

-- Appel clos ou inconnu : code d'erreur adapté.
local function missing(id)
    local st = MySQL.scalar.await('SELECT status FROM pop_police_calls WHERE id = ?', { id })
    return st and 'deja_clos' or 'introuvable'
end

Mdt.Action('callTake', { duty = true, write = true }, function(src, data)
    local id = Mdt.IdNum(data.id)
    if not id then return { err = 'introuvable' } end
    local c = open[id]
    if not c then return { err = missing(id) } end
    local err = take(c, src)
    if err then return { err = err } end
    return { ok = true }
end)

Mdt.Action('callLeave', { duty = true, write = true }, function(src, data)
    local id = Mdt.IdNum(data.id)
    if not id then return { err = 'introuvable' } end
    local c = open[id]
    if not c then return { err = missing(id) } end
    local d = PopPolice.GetDuty(src)
    local kept = {}
    for _, t in ipairs(c.takers) do
        local mineT = (t.kind == 'agent' and t.key == d.identifier) or (t.kind == 'patrol' and d.patrolId and t.key == tostring(d.patrolId))
        if not mineT then kept[#kept + 1] = t end
    end
    if #kept == #c.takers then return { ok = true } end
    c.takers = kept
    if #kept == 0 then
        c.status = 'new'
        c.newSince = os.time() -- le délai d'expiration repart de maintenant
    end
    MySQL.update.await('UPDATE pop_police_calls SET status = ?, takers = ? WHERE id = ?', { c.status, takersJson(c), id })
    Mdt.Log('call %s left by %s', num(id), src)
    pushCalls()
    return { ok = true }
end)

Mdt.Action('callGps', { duty = true }, function(src, data)
    local id = Mdt.IdNum(data.id)
    local c = id and open[id]
    if not c then return { err = id and missing(id) or 'introuvable' } end
    sendWaypoint(src, c)
    return { ok = true }
end)

Mdt.Action('callClose', { duty = true, write = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    if not id then return { err = 'introuvable' } end
    if type(data.reason) ~= 'string' or not REASONS[data.reason] then return { err = 'champ_requis' } end
    local note, err = Mdt.Text(data.note, 300)
    if not note then return { err = err } end
    local c = open[id]
    if not c then
        local st = MySQL.scalar.await('SELECT status FROM pop_police_calls WHERE id = ?', { id })
        if st then return { ok = true } end -- déjà clos : sans effet
        return { err = 'introuvable' }
    end
    if not isTaker(c, src) and not Mdt.Can(src, 'calls.close_any') then return { err = 'pas_droit' } end
    closeCall(c, data.reason, note ~= '' and note or nil, ctx.label, ctx.identifier, src)
    if c.f10Id and PopPolice then PopPolice.RemoveCall(c.f10Id) end
    return { ok = true }
end)

Mdt.Action('callCreate', { duty = true, write = true }, function(src, data, ctx)
    local t = type(data.type) == 'string' and TYPES[data.type]
    if not t then return { err = 'champ_requis' } end
    local level = t.level
    if data.level ~= nil then
        level = math.floor(tonumber(data.level) or 0)
        if level < 1 or level > 3 then return { err = 'champ_requis' } end
    end
    local text, err = Mdt.Text(data.text, 300)
    if not text then return { err = err } end
    local pos = Bridge.GetCoords(src)
    if not pos then return { err = 'serveur' } end
    if not Mdt.Limit(src, 'callCreate', 1, 30000) then return { err = 'trop_vite' } end
    local key = 'mdt_calltype_' .. t.id
    local d = ctx.duty or {}
    local id = PopPolice.CreateExternalCall(level, L(key), { x = pos.x, y = pos.y, z = pos.z }, ctx.name, Mdt.Callsign(d, src), {
        source = 'agent', code = t.code, titleKey = key, description = text ~= '' and text or nil, creatorSrc = src, sync = true,
    })
    if type(id) ~= 'number' then return { err = 'serveur' } end
    local c = open[id]
    if c then take(c, src) end
    return { ok = true, id = id }
end)

------------------------------------------------------------------------
-- 911 et rue
------------------------------------------------------------------------
RegisterNetEvent('pop_police:server:call911', function(message, street)
    local src = source
    if not Bridge.GetPlayer(src) then return end
    local now = os.time()
    if last911[src] and now - last911[src] < (Config.Mdt.Emergency.cooldown or 60) then
        Bridge.Notify(src, L('mdt_911_wait'), 'error')
        return
    end
    local msg = Mdt.Clean(message)
    local n = utf8.len(msg) or #msg
    if n < 3 or n > 200 then
        Bridge.Notify(src, L('mdt_911_usage'), 'error')
        return
    end
    local pos = Bridge.GetCoords(src)
    if not pos then return end
    last911[src] = now
    street = Mdt.Trunc(street, 80)
    local name = Bridge.GetName(src) or GetPlayerName(src) or ''
    local id = PopPolice.CreateExternalCall(Config.Mdt.Emergency.level or 2, L('mdt_call_911'), { x = pos.x, y = pos.y, z = pos.z }, name, '911', {
        source = '911', code = '911', titleKey = 'mdt_call_911', description = msg, street = street,
        callerId = Bridge.GetIdentifier(src), callerName = name, callerSrc = src, sync = true,
    })
    if type(id) ~= 'number' then return end
    local anyone = #PopPolice.DutySources() > 0
    Bridge.Notify(src, anyone and L('mdt_911_sent') or L('mdt_911_nobody'), anyone and 'success' or 'warning')
end)

RegisterNetEvent('pop_police:server:callStreet', function(callId, street)
    local src = source
    callId = Mdt.IdNum(callId)
    if not callId or streetAsk[callId] ~= src then return end
    streetAsk[callId] = nil -- une seule réponse acceptée
    local c = open[callId]
    if not c or (c.street and c.street ~= '') then return end
    street = Mdt.Trunc(street, 80)
    if street == '' then return end
    c.street = street
    MySQL.update('UPDATE pop_police_calls SET street = ? WHERE id = ? AND (street IS NULL OR street = \'\')', { street, callId })
    pushCalls()
end)

AddEventHandler('playerDropped', function()
    local src = source
    last911[src] = nil
    for id, s in pairs(streetAsk) do if s == src then streetAsk[id] = nil end end
end)

------------------------------------------------------------------------
-- Démarrage : table, puis tous les appels ouverts passent clos / expirés.
------------------------------------------------------------------------
MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_calls (
        id INT AUTO_INCREMENT PRIMARY KEY,
        f10_id INT NULL,
        source ENUM('911','gunshot','backup','alert','agent') NOT NULL,
        code VARCHAR(12) NOT NULL,
        title VARCHAR(64) NULL,
        title_key VARCHAR(40) NULL,
        description VARCHAR(300) NULL,
        street VARCHAR(80) NULL,
        x FLOAT NOT NULL, y FLOAT NOT NULL, z FLOAT NOT NULL,
        level TINYINT NOT NULL DEFAULT 2,
        hits INT NOT NULL DEFAULT 1,
        caller_id VARCHAR(64) NULL,
        caller_name VARCHAR(100) NULL,
        status ENUM('new','taken','closed') NOT NULL DEFAULT 'new',
        takers TEXT NULL,
        closed_reason ENUM('handled','false_alarm','no_follow','transferred','expired','f10') NULL,
        closed_note VARCHAR(300) NULL,
        closed_by VARCHAR(100) NULL,
        closed_by_id VARCHAR(64) NULL,
        closed_at DATETIME NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (status, closed_at), INDEX (f10_id)
    )]])
    MySQL.update.await("UPDATE pop_police_calls SET status = 'closed', closed_reason = 'expired', closed_at = NOW() WHERE status <> 'closed'")
end)
