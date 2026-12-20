-- pop_admin : reports joueurs (/report) et traitement par le staff.
-- Reports ouverts en mémoire (rechargés au démarrage), chaque modification fait un UPDATE de la ligne.
-- Un joueur n'écrit que dans SON report (lié à sa license). Aucun thread.
-- luacheck: globals Reports FW Discord Staff Need Roles

Reports = {}

local CFG = Config.Reports or {}
local MIN_LEN = tonumber(CFG.MinLength) or 5
local MAX_LEN = tonumber(CFG.MaxLength) or 250
local MAX_MSG = tonumber(CFG.MaxMessages) or 30
local COOLDOWN = tonumber(CFG.Cooldown) or 60
local KEEP_DAYS = tonumber(CFG.KeepDays) or 30
local COMMAND = CFG.Command or 'report'
local MSG_GAP = 5000   -- ms minimum entre deux messages d'un joueur

local ready = false
local reports = {}         -- [id] = report ouvert ou pris en charge
local openByLicense = {}   -- [license] = id
local lastCreate = {}      -- [license] = os.time() de la dernière création
local lastMsg = {}         -- [license] = GetGameTimer() du dernier message

local function notify(src, msg, kind)
    TriggerClientEvent('pop_admin:notify', src, msg, kind or 'info')
end

local function preview(text)
    return FW.Clean(text or '', 80)
end

function Reports.Counts()
    local open, claimed = 0, 0
    for _, r in pairs(reports) do
        open = open + 1
        if r.status == 'claimed' then claimed = claimed + 1 end
    end
    return open, claimed
end

-- Résumé (format §5.3) vu par un staff donné (`viewerLicense` pour claimedByMe).
local function summary(r, viewerLicense)
    local first = r.messages and r.messages[1]
    return {
        id = r.id, status = r.status, src = r.src, name = r.name, char = r.char,
        preview = r.preview or preview(first and first.text),
        count = r.count or (r.messages and #r.messages or 0),
        claimedBy = r.claimedName, claimedByMe = viewerLicense ~= nil and r.claimedLicense == viewerLicense,
        createdAt = r.createdAt, updatedAt = r.updatedAt, closedAt = r.closedAt, closedBy = r.closedName,
    }
end

local function detail(r, viewerLicense)
    local d = summary(r, viewerLicense)
    d.messages = r.messages or {}
    return d
end

-- Prévient tout le staff ayant reports.view (en service ou non) d'un changement.
local function broadcast(r)
    local openCount = Reports.Counts()
    Staff.Each('reports.view', function(s)
        TriggerClientEvent('pop_admin:reports:update', s, summary(r, FW.License(s)), openCount)
    end)
end

-- Alerte (notification + son côté client) au staff EN SERVICE ayant reports.view.
-- NOTE: on passe par l'event dédié pop_admin:reports:alert (SPEC §3.2) et pas par Staff.Alert :
-- le client notifie et joue déjà le son sur cet event, Staff.Alert ferait une double notification.
local function alert(kind, r)
    Staff.Each('reports.view', function(s)
        if Staff.OnDuty(s) then
            TriggerClientEvent('pop_admin:reports:alert', s, kind, summary(r, FW.License(s)))
        end
    end)
end

local function toPlayer(r, kind, text, staffName)
    if r.src and FW.Online(r.src) then
        TriggerClientEvent('pop_admin:reports:player', r.src, kind, r.id, text, staffName)
    end
end

local function saveMessages(r)
    MySQL.update('UPDATE pop_admin_reports SET messages = ?, updated_at = ? WHERE id = ?', { json.encode(r.messages), r.updatedAt, r.id })
end

local function saveClaim(r)
    MySQL.update('UPDATE pop_admin_reports SET status = ?, claimed_license = ?, claimed_name = ?, messages = ?, updated_at = ? WHERE id = ?',
        { r.status, r.claimedLicense, r.claimedName, json.encode(r.messages), r.updatedAt, r.id })
end

------------------------------------------------------------------------
-- Démarrage
------------------------------------------------------------------------
MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_admin_reports (
        id               INT AUTO_INCREMENT PRIMARY KEY,
        reporter_license VARCHAR(64)  NOT NULL,
        reporter_name    VARCHAR(80)  NULL,
        reporter_char    VARCHAR(80)  NULL,
        status           VARCHAR(8)   NOT NULL DEFAULT 'open',
        claimed_license  VARCHAR(64)  NULL,
        claimed_name     VARCHAR(80)  NULL,
        messages         MEDIUMTEXT   NOT NULL,
        created_at       INT          NOT NULL,
        updated_at       INT          NOT NULL,
        closed_at        INT          NULL,
        closed_name      VARCHAR(80)  NULL,
        INDEX idx_status (status),
        INDEX idx_reporter (reporter_license)
    )]])

    MySQL.update.await("DELETE FROM pop_admin_reports WHERE status = 'closed' AND closed_at < ?", { os.time() - KEEP_DAYS * 86400 })

    -- Joueurs déjà connectés (restart de la ressource) : license -> src.
    local online = {}
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        local lic = s and FW.License(s)
        if lic then online[lic] = s end
    end

    local rows = MySQL.query.await("SELECT * FROM pop_admin_reports WHERE status <> 'closed' ORDER BY id ASC") or {}
    for _, row in ipairs(rows) do
        local ok, msgs = pcall(json.decode, row.messages or '[]')
        local r = {
            id = row.id, license = row.reporter_license, name = row.reporter_name, char = row.reporter_char,
            status = row.status == 'claimed' and 'claimed' or 'open',
            claimedLicense = row.claimed_license, claimedName = row.claimed_name,
            messages = (ok and type(msgs) == 'table') and msgs or {},
            createdAt = tonumber(row.created_at), updatedAt = tonumber(row.updated_at),
            src = online[row.reporter_license],
        }
        -- Un seul report ouvert par license : le plus récent gagne.
        local prev = openByLicense[r.license]
        if prev then reports[prev] = nil end
        reports[r.id] = r
        openByLicense[r.license] = r.id
    end
    ready = true
end)

------------------------------------------------------------------------
-- Commande joueur : /report <texte>
------------------------------------------------------------------------
RegisterCommand(COMMAND, function(src, args)
    src = tonumber(src) or 0
    if src <= 0 or not ready then return end
    local text = FW.Clean(table.concat(type(args) == 'table' and args or {}, ' '), MAX_LEN)
    if text == '' then
        notify(src, ('Utilisation : /%s <ton message>'):format(COMMAND), 'error')
        return
    end
    if FW.Len(text) < MIN_LEN then
        notify(src, ('Message trop court (%s caractères minimum)'):format(MIN_LEN), 'error')
        return
    end
    local lic = FW.License(src)
    if not lic then return end

    local nowMs = GetGameTimer()
    if lastMsg[lic] and nowMs - lastMsg[lic] < MSG_GAP then
        notify(src, 'Doucement, attends quelques secondes', 'error')
        return
    end

    local now = os.time()
    local id = openByLicense[lic]
    local r = id and reports[id]

    if r then
        -- Report déjà ouvert : on ajoute le message.
        if #r.messages >= MAX_MSG then
            notify(src, ('Ton report #%s a atteint la limite de messages'):format(r.id), 'error')
            return
        end
        lastMsg[lic] = nowMs
        r.src = src
        r.messages[#r.messages + 1] = { from = 'player', name = FW.PlayerName(src), text = text, at = now }
        r.updatedAt = now
        saveMessages(r)
        toPlayer(r, 'added')
        broadcast(r)
        alert('message', r)
        return
    end

    -- Nouveau report.
    if lastCreate[lic] and now - lastCreate[lic] < COOLDOWN then
        notify(src, ('Patiente %s s avant un nouveau report'):format(COOLDOWN - (now - lastCreate[lic])), 'error')
        return
    end
    lastMsg[lic] = nowMs        -- posés avant l'INSERT : bloque un double /report pendant l'attente
    lastCreate[lic] = now

    local name, char = FW.PlayerName(src), FW.Name(src)
    local messages = { { from = 'player', name = name, text = text, at = now } }
    local newId = MySQL.insert.await([[INSERT INTO pop_admin_reports
        (reporter_license, reporter_name, reporter_char, status, messages, created_at, updated_at)
        VALUES (?, ?, NULLIF(?, ''), 'open', ?, ?, ?)]], { lic, name, char or '', json.encode(messages), now, now })
    if not newId then return end

    r = {
        id = newId, license = lic, name = name, char = char, status = 'open',
        messages = messages, createdAt = now, updatedAt = now, src = FW.Online(src) and src or nil,
    }
    reports[newId] = r
    openByLicense[lic] = newId

    toPlayer(r, 'sent')
    broadcast(r)
    alert('new', r)
    Discord.Log('reports', 'Nouveau report', {
        { name = 'Joueur', value = Discord.Who(src) },
        { name = 'Messages', value = text },
        { name = 'Référence', value = '#' .. newId, inline = true },
    })
end, false)

------------------------------------------------------------------------
-- Staff
------------------------------------------------------------------------
RegisterNetEvent('pop_admin:reports:request', function(scope)
    local src = source
    if not Need(src, 'reports.view') then return end
    local me = FW.License(src)

    if scope == 'history' then
        if not Staff.Throttle(src, 'reportsHistory', 1000) then return end
        local rows = MySQL.query.await([[SELECT id, reporter_name, reporter_char, claimed_license, claimed_name,
            created_at, updated_at, closed_at, closed_name,
            JSON_UNQUOTE(JSON_EXTRACT(messages, '$[0].text')) AS first_text, JSON_LENGTH(messages) AS cnt
            FROM pop_admin_reports WHERE status = 'closed' ORDER BY closed_at DESC LIMIT 50]]) or {}
        local list = {}
        for _, row in ipairs(rows) do
            list[#list + 1] = summary({
                id = row.id, status = 'closed', name = row.reporter_name, char = row.reporter_char,
                preview = preview(row.first_text), count = tonumber(row.cnt) or 0,
                claimedLicense = row.claimed_license, claimedName = row.claimed_name,
                createdAt = tonumber(row.created_at), updatedAt = tonumber(row.updated_at),
                closedAt = tonumber(row.closed_at), closedName = row.closed_name,
            }, me)
        end
        TriggerClientEvent('pop_admin:reports:list', src, 'history', list, (Reports.Counts()))
        return
    end

    local list = {}
    for _, r in pairs(reports) do list[#list + 1] = summary(r, me) end
    table.sort(list, function(a, b) return a.id < b.id end)
    TriggerClientEvent('pop_admin:reports:list', src, 'open', list, #list)
end)

RegisterNetEvent('pop_admin:reports:get', function(id)
    local src = source
    if not Need(src, 'reports.view') then return end
    id = tonumber(id)
    if not id then return end
    local me = FW.License(src)
    local r = reports[id]
    if r then
        TriggerClientEvent('pop_admin:reports:detail', src, detail(r, me))
        return
    end
    if not Staff.Throttle(src, 'reportGet', 300) then return end
    local row = MySQL.single.await("SELECT * FROM pop_admin_reports WHERE id = ? AND status = 'closed'", { id })
    if not row then
        notify(src, 'Report introuvable ou déjà clôturé', 'error')
        return
    end
    local ok, msgs = pcall(json.decode, row.messages or '[]')
    TriggerClientEvent('pop_admin:reports:detail', src, detail({
        id = row.id, status = 'closed', name = row.reporter_name, char = row.reporter_char,
        claimedLicense = row.claimed_license, claimedName = row.claimed_name,
        messages = (ok and type(msgs) == 'table') and msgs or {},
        createdAt = tonumber(row.created_at), updatedAt = tonumber(row.updated_at),
        closedAt = tonumber(row.closed_at), closedName = row.closed_name,
    }, me))
end)

-- Report ouvert ou notification d'erreur.
local function openReport(src, id)
    local r = reports[tonumber(id) or -1]
    if not r then notify(src, 'Report introuvable ou déjà clôturé', 'error') end
    return r
end

local function claim(src, r)
    r.status = 'claimed'
    r.claimedLicense = FW.License(src) or ''
    r.claimedName = FW.PlayerName(src)
    r.updatedAt = os.time()
    saveClaim(r)
    toPlayer(r, 'claimed', nil, r.claimedName)
end

RegisterNetEvent('pop_admin:reports:claim', function(id)
    local src = source
    if not Need(src, 'reports.manage') then return end
    if not Staff.Throttle(src, 'reportClaim', 500) then return end
    local r = openReport(src, id)
    if not r then return end
    if r.status == 'claimed' and r.claimedLicense == FW.License(src) then return end
    claim(src, r)
    broadcast(r)
    notify(src, ('Report #%s pris en charge'):format(r.id), 'success')
    TriggerClientEvent('pop_admin:reports:detail', src, detail(r, FW.License(src)))
end)

RegisterNetEvent('pop_admin:reports:reply', function(id, text)
    local src = source
    if not Need(src, 'reports.manage') then return end
    if type(text) ~= 'string' then return end
    if not Staff.Throttle(src, 'reportReply', 1000) then return end
    local r = openReport(src, id)
    if not r then return end
    text = FW.Clean(text, MAX_LEN)
    if text == '' then return end
    if #r.messages >= MAX_MSG then
        -- NOTE: pas de clé dédiée côté staff, on réutilise report_full.
        notify(src, ('Ton report #%s a atteint la limite de messages'):format(r.id), 'error')
        return
    end
    -- Report libre : pris en charge automatiquement par l'auteur de la réponse.
    if r.status ~= 'claimed' then claim(src, r) end
    local staffName = FW.PlayerName(src)
    r.messages[#r.messages + 1] = { from = 'staff', name = staffName, text = text, at = os.time() }
    r.updatedAt = os.time()
    saveClaim(r)
    toPlayer(r, 'reply', text, staffName)
    broadcast(r)
    TriggerClientEvent('pop_admin:reports:detail', src, detail(r, FW.License(src)))
end)

RegisterNetEvent('pop_admin:reports:close', function(id)
    local src = source
    if not Need(src, 'reports.manage') then return end
    if not Staff.Throttle(src, 'reportClose', 500) then return end
    local r = openReport(src, id)
    if not r then return end

    local now = os.time()
    r.status = 'closed'
    r.closedAt = now
    r.closedName = FW.PlayerName(src)
    r.updatedAt = now
    reports[r.id] = nil
    if openByLicense[r.license] == r.id then openByLicense[r.license] = nil end
    MySQL.update("UPDATE pop_admin_reports SET status = 'closed', closed_at = ?, closed_name = ?, messages = ?, updated_at = ? WHERE id = ?",
        { now, r.closedName, json.encode(r.messages), now, r.id })

    toPlayer(r, 'closed')
    broadcast(r)
    notify(src, ('Report #%s clôturé'):format(r.id), 'success')
    TriggerClientEvent('pop_admin:reports:detail', src, detail(r, FW.License(src)))

    -- Conversation dans la description (tronquée par Discord.Log).
    local lines = {}
    for _, m in ipairs(r.messages) do lines[#lines + 1] = ('**%s** : %s'):format(m.name or '?', m.text or '') end
    Discord.Log('reports', 'Report clôturé', {
        { name = 'Joueur', value = ('%s\n%s'):format(r.name or '?', r.license or '?') },
        { name = 'Staff', value = Discord.Who(src) },
        { name = 'Référence', value = '#' .. r.id, inline = true },
    }, table.concat(lines, '\n'))
end)

------------------------------------------------------------------------
-- Connexions : rattachement du report ouvert à la license
------------------------------------------------------------------------
AddEventHandler('playerJoining', function()
    local src = source
    local lic = FW.License(src)
    local id = lic and openByLicense[lic]
    local r = id and reports[id]
    if not r then return end
    r.src = src
    broadcast(r)
end)

AddEventHandler('playerDropped', function()
    local src = source
    for _, r in pairs(reports) do
        if r.src == src then
            r.src = nil
            broadcast(r)
        end
    end
end)
