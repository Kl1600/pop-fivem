-- POP Police : MDT v2, casier à preuves numérique. Photos par URL d'un domaine autorisé, chaîne de garde simple.
-- Le journal (pop_police_evidence_log) est en écriture seule : jamais d'UPDATE ni de DELETE.
-- Chaque écriture ajoute sa ligne de journal dans la même transaction.

local Mdt = Mdt -- table globale de mdt/core.lua (alias local : luacheck)
local CFG = Config.Mdt.Evidence
local TYPES = { photo = true, object = true, document = true, other = true }
local STATUS = { released = true, destroyed = true }

local DOMAINS = {}
for _, d in ipairs(CFG.AllowedDomains) do DOMAINS[#DOMAINS + 1] = tostring(d):lower() end

local function pnum(id) return ('P-%05d'):format(id) end
local function rnum(id) return ('R-%05d'):format(id) end
local function isArchived(e) return e.archived == 1 or e.archived == true end

--- URL d'image : https://, 300 car. max, aucun espace ni " ' < > \, hôte (sans port ni @) = domaine autorisé ou sous-domaine.
local function validUrl(u)
    if type(u) ~= 'string' or #u > 300 or #u < 9 then return false end
    if u:sub(1, 8) ~= 'https://' then return false end
    if u:find('[%s%c"\'<>\\]') then return false end
    local host = u:sub(9):match('^([^/?#]*)')
    if not host or host == '' or host:find('[:@]') then return false end
    host = host:lower()
    for _, d in ipairs(DOMAINS) do
        if host == d or (#host > #d + 1 and host:sub(-(#d + 1)) == '.' .. d) then return true end
    end
    return false
end
Mdt.ValidImageUrl = validUrl

-- Motif obligatoire : 3 à 200 caractères.
local function reason(v)
    local r, err = Mdt.Text(v, 200)
    if not r then return nil, err end
    if (utf8.len(r) or #r) < 3 then return nil, 'champ_requis' end
    return r
end

-- Rapport auquel lier une preuve : existe, non archivé, visible par l'agent, place disponible.
local function linkableReport(ctx, reportId)
    local r = MySQL.single.await('SELECT id, status, author_id, archived FROM pop_police_reports WHERE id = ?', { reportId })
    if not r then return nil, 'introuvable' end
    if r.archived == 1 or r.archived == true then return nil, 'verrouille' end
    if r.status ~= 'published' and r.author_id ~= ctx.identifier then
        local co = MySQL.scalar.await("SELECT 1 FROM pop_police_report_links WHERE report_id = ? AND kind = 'agent' AND target = ? LIMIT 1",
            { reportId, ctx.identifier or '' })
        if not co then return nil, 'introuvable' end
    end
    local n = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_report_links WHERE report_id = ?', { reportId }) or 0
    if n >= Config.Mdt.Reports.MaxLinks then return nil, 'trop_long' end
    return r
end

local function loadEvidence(id)
    return id and MySQL.single.await('SELECT * FROM pop_police_evidence WHERE id = ?', { id }) or nil
end

------------------------------------------------------------------------
-- Liste et fiche
------------------------------------------------------------------------
Mdt.Action('evidence', { duty = true }, function(src, data)
    local archived = data.archived == true
    if archived and not Mdt.Can(src, 'evidence.manage') then return { err = 'pas_droit' } end
    local where, params = 'archived = ?', { archived and 1 or 0 }
    local q = Mdt.Query(data.q)
    if q then
        local p = '%' .. Mdt.Like(q) .. '%'
        where = where .. ' AND (title LIKE ? OR id = ? OR citizen_name LIKE ?)'
        params[#params + 1], params[#params + 2], params[#params + 3] = p, Mdt.Num(q, 'P') or 0, p
    end
    if data.reportId ~= nil then
        local rid = Mdt.IdNum(data.reportId)
        if not rid then return { err = 'introuvable' } end
        where = where .. " AND id IN (SELECT CAST(target AS UNSIGNED) FROM pop_police_report_links WHERE report_id = ? AND kind = 'evidence')"
        params[#params + 1] = rid
    end
    if data.ref ~= nil then
        local ident = Mdt.Id(src, data.ref)
        if not ident then return { err = 'introuvable' } end
        where = where .. ' AND citizen_id = ?'
        params[#params + 1] = ident
    end
    local limit, offset = Mdt.Page(data.page)
    local rows = MySQL.query.await(([[SELECT id, type, title, status, holder, citizen_name, images, created_at FROM pop_police_evidence
        WHERE %s ORDER BY id DESC LIMIT %d OFFSET %d]]):format(where, limit + 1, offset), params) or {}
    local list = {}
    for i = 1, math.min(#rows, limit) do
        local e = rows[i]
        local imgs = Mdt.Decode(e.images, {})
        list[i] = {
            id = e.id, type = e.type, title = e.title, status = e.status, holder = e.holder, citizen = e.citizen_name,
            date = Mdt.Date(e.created_at), images = #imgs, image = imgs[1],
        }
    end
    return { list = list, more = #rows > limit }
end)

Mdt.Action('evidenceGet', { duty = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    local e = loadEvidence(id)
    if not e then return { err = 'introuvable' } end
    local canManage = Mdt.Can(src, 'evidence.manage')
    if isArchived(e) and not canManage then return { err = 'pas_droit' } end
    local me = ctx.identifier or ''
    local reports = MySQL.query.await([[SELECT r.id, r.title FROM pop_police_report_links l JOIN pop_police_reports r ON r.id = l.report_id
        WHERE l.kind = 'evidence' AND l.target = ? AND r.archived = 0 AND (r.status = 'published' OR r.author_id = ?
        OR EXISTS (SELECT 1 FROM pop_police_report_links la WHERE la.report_id = r.id AND la.kind = 'agent' AND la.target = ?))
        ORDER BY r.id DESC]], { tostring(id), me, me }) or {}
    local item = {
        id = e.id, type = e.type, title = e.title, description = e.description or '', images = Mdt.Decode(e.images, {}),
        place = e.place or '', status = e.status, holder = e.holder, createdBy = e.created_by, date = Mdt.Date(e.created_at),
        citizen = e.citizen_id and { ref = Mdt.Ref(src, e.citizen_id), name = e.citizen_name } or nil,
        reports = {}, archived = isArchived(e), canManage = canManage, isHolder = e.holder_id == ctx.identifier,
    }
    for _, r in ipairs(reports) do item.reports[#item.reports + 1] = { id = r.id, title = r.title } end
    -- Chaîne de garde : de la plus récente à la plus ancienne.
    local rows = MySQL.query.await('SELECT action, actor, detail, created_at FROM pop_police_evidence_log WHERE evidence_id = ? ORDER BY id DESC LIMIT 100', { id }) or {}
    local log = {}
    for i, l in ipairs(rows) do log[i] = { action = l.action, actor = l.actor, detail = l.detail, date = Mdt.Date(l.created_at) } end
    return { item = item, log = log }
end)

------------------------------------------------------------------------
-- Écritures
------------------------------------------------------------------------
Mdt.Action('evidenceCreate', { duty = true, write = true }, function(src, data, ctx)
    if type(data.type) ~= 'string' or not TYPES[data.type] then return { err = 'champ_requis' } end
    local title, e1 = Mdt.Text(data.title, 80)
    if not title then return { err = e1 } end
    if title == '' then return { err = 'champ_requis' } end
    local desc, e2 = Mdt.Text(data.description, 1000)
    if not desc then return { err = e2 } end
    local place, e3 = Mdt.Text(data.place, 100)
    if not place then return { err = e3 } end
    if data.images ~= nil and type(data.images) ~= 'table' then return { err = 'image' } end
    local images = {}
    for _, u in ipairs(data.images or {}) do
        if not validUrl(u) then return { err = 'image' } end
        images[#images + 1] = u
    end
    if #images > CFG.MaxImages then return { err = 'trop_long' } end
    if data.type == 'photo' and #images == 0 then return { err = 'champ_requis' } end

    local citizenId, citizenName
    if data.ref ~= nil then
        citizenId = Mdt.Id(src, data.ref)
        citizenName = citizenId and Db.CitizenName(citizenId)
        if not citizenName then return { err = 'introuvable' } end
    end
    local reportId
    if data.reportId ~= nil then
        reportId = Mdt.IdNum(data.reportId)
        if not reportId then return { err = 'introuvable' } end
        local _, err = linkableReport(ctx, reportId)
        if err then return { err = err } end
    end

    -- Preuve, journal et lien éventuel dans une seule transaction (@pop_eid).
    local queries = {
        { query = [[INSERT INTO pop_police_evidence (type, title, description, images, place, citizen_id, citizen_name, status,
            holder_id, holder, created_by_id, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, 'stored', ?, ?, ?, ?)]],
          values = { data.type, title, desc ~= '' and desc or nil, json.encode(images), place ~= '' and place or nil, citizenId, citizenName,
            ctx.identifier, ctx.label, ctx.identifier, ctx.label } },
        { query = 'SET @pop_eid = LAST_INSERT_ID()', values = {} },
        { query = "INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (@pop_eid, 'created', ?, ?, NULL)",
          values = { ctx.identifier, ctx.label } },
    }
    if reportId then
        queries[#queries + 1] = { query = "INSERT INTO pop_police_report_links (report_id, kind, target, label) VALUES (?, 'evidence', CAST(@pop_eid AS CHAR), ?)",
            values = { reportId, title } }
        queries[#queries + 1] = { query = "INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (@pop_eid, 'linked', ?, ?, ?)",
            values = { ctx.identifier, ctx.label, rnum(reportId) } }
    end
    if not MySQL.transaction.await(queries) then return { err = 'serveur' } end
    -- L'écriture est limitée à 1 / 1,5 s par agent : la dernière preuve créée par l'agent est celle-ci.
    local id = MySQL.scalar.await('SELECT MAX(id) FROM pop_police_evidence WHERE created_by_id = ?', { ctx.identifier })
    if not id then return { err = 'serveur' } end
    Mdt.Log('evidence %s created by %s', pnum(id), ctx.label)
    return { ok = true, id = id }
end)

Mdt.Action('evidenceLink', { duty = true, write = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    local e = loadEvidence(id)
    if not e then return { err = 'introuvable' } end
    if isArchived(e) then return { err = 'verrouille' } end

    if data.reportId ~= nil then
        local rid = Mdt.IdNum(data.reportId)
        if not rid then return { err = 'introuvable' } end
        local exists = MySQL.scalar.await("SELECT 1 FROM pop_police_report_links WHERE report_id = ? AND kind = 'evidence' AND target = ? LIMIT 1",
            { rid, tostring(id) })
        if exists then return { ok = true } end
        local _, err = linkableReport(ctx, rid)
        if err then return { err = err } end
        local ok = MySQL.transaction.await({
            { query = "INSERT INTO pop_police_report_links (report_id, kind, target, label) VALUES (?, 'evidence', ?, ?)", values = { rid, tostring(id), e.title } },
            { query = "INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (?, 'linked', ?, ?, ?)",
              values = { id, ctx.identifier, ctx.label, rnum(rid) } },
        })
        if not ok then return { err = 'serveur' } end
        Mdt.Log('evidence %s linked to %s by %s', pnum(id), rnum(rid), ctx.label)
        return { ok = true }
    end

    if data.ref ~= nil then
        local ident = Mdt.Id(src, data.ref)
        local name = ident and Db.CitizenName(ident)
        if not name then return { err = 'introuvable' } end
        if e.citizen_id == ident then return { ok = true } end
        local ok = MySQL.transaction.await({
            { query = 'UPDATE pop_police_evidence SET citizen_id = ?, citizen_name = ? WHERE id = ?', values = { ident, name, id } },
            { query = "INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (?, 'linked', ?, ?, ?)",
              values = { id, ctx.identifier, ctx.label, Mdt.Trunc(name, 200) } },
        })
        if not ok then return { err = 'serveur' } end
        Mdt.Log('evidence %s linked to a citizen file by %s', pnum(id), ctx.label)
        return { ok = true }
    end
    return { err = 'champ_requis' }
end)

Mdt.Action('evidenceTransfer', { duty = true, write = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    local e = loadEvidence(id)
    if not e then return { err = 'introuvable' } end
    if e.holder_id ~= ctx.identifier and not Mdt.Can(src, 'evidence.manage') then return { err = 'pas_droit' } end
    if isArchived(e) or e.status ~= 'stored' then return { err = 'verrouille' } end
    local ident = Mdt.Id(src, data.agentRef)
    local target = ident and Mdt.DutySrcOf(ident)
    if not target then return { err = 'introuvable' } end -- seulement vers un agent en service
    if ident == e.holder_id then return { err = 'champ_requis' } end
    local d = PopPolice.GetDuty(target)
    local newLabel = Mdt.Label(d and d.name or '', d and d.matricule)
    local detail = Mdt.Trunc(('%s → %s'):format(e.holder or '', newLabel), 200)
    local ok = MySQL.transaction.await({
        { query = 'UPDATE pop_police_evidence SET holder_id = ?, holder = ? WHERE id = ?', values = { ident, newLabel, id } },
        { query = "INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (?, 'transferred', ?, ?, ?)",
          values = { id, ctx.identifier, ctx.label, detail } },
    })
    if not ok then return { err = 'serveur' } end
    Bridge.Notify(target, L('mdt_notif_evidence_holder', pnum(id)), 'info')
    Mdt.Log('evidence %s transferred by %s : %s', pnum(id), ctx.label, detail)
    return { ok = true }
end)

Mdt.Action('evidenceStatus', { duty = true, write = true, right = 'evidence.manage' }, function(_, data, ctx)
    local id = Mdt.IdNum(data.id)
    if type(data.status) ~= 'string' or not STATUS[data.status] then return { err = 'champ_requis' } end
    local why, err = reason(data.reason)
    if not why then return { err = err } end
    local e = loadEvidence(id)
    if not e then return { err = 'introuvable' } end
    if isArchived(e) or e.status ~= 'stored' then return { err = 'verrouille' } end
    local ok = MySQL.transaction.await({
        { query = "UPDATE pop_police_evidence SET status = ? WHERE id = ? AND status = 'stored'", values = { data.status, id } },
        { query = 'INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (?, ?, ?, ?, ?)',
          values = { id, data.status, ctx.identifier, ctx.label, why } },
    })
    if not ok then return { err = 'serveur' } end
    Mdt.Log('evidence %s %s by %s : %s', pnum(id), data.status, ctx.label, why)
    return { ok = true }
end)

Mdt.Action('evidenceArchive', { duty = true, write = true, right = 'evidence.manage' }, function(_, data, ctx)
    local id = Mdt.IdNum(data.id)
    local why, err = reason(data.reason)
    if not why then return { err = err } end
    local e = loadEvidence(id)
    if not e then return { err = 'introuvable' } end
    if isArchived(e) then return { err = 'verrouille' } end
    local ok = MySQL.transaction.await({
        { query = 'UPDATE pop_police_evidence SET archived = 1, archived_by = ?, archived_at = NOW(), archived_reason = ? WHERE id = ? AND archived = 0',
          values = { ctx.label, why, id } },
        { query = "INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (?, 'archived', ?, ?, ?)",
          values = { id, ctx.identifier, ctx.label, why } },
    })
    if not ok then return { err = 'serveur' } end
    Mdt.Log('evidence %s archived by %s : %s', pnum(id), ctx.label, why)
    return { ok = true }
end)

--- Fiche citoyen : 5 dernières preuves non archivées liées au dossier.
function Mdt.EvidenceOf(identifier)
    local rows = MySQL.query.await('SELECT id, title FROM pop_police_evidence WHERE citizen_id = ? AND archived = 0 ORDER BY id DESC LIMIT 5', { identifier }) or {}
    local out = {}
    for i, e in ipairs(rows) do out[i] = { id = e.id, title = e.title } end
    return out
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_evidence (
        id INT AUTO_INCREMENT PRIMARY KEY,
        type ENUM('photo','object','document','other') NOT NULL,
        title VARCHAR(80) NOT NULL,
        description VARCHAR(1000) NULL,
        images TEXT NULL,
        place VARCHAR(100) NULL,
        citizen_id VARCHAR(64) NULL,
        citizen_name VARCHAR(100) NULL,
        status ENUM('stored','released','destroyed') NOT NULL DEFAULT 'stored',
        holder_id VARCHAR(64) NOT NULL,
        holder VARCHAR(100) NULL,
        created_by_id VARCHAR(64) NOT NULL,
        created_by VARCHAR(100) NULL,
        archived TINYINT(1) NOT NULL DEFAULT 0,
        archived_by VARCHAR(100) NULL,
        archived_at DATETIME NULL,
        archived_reason VARCHAR(200) NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (archived, created_at), INDEX (citizen_id)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_evidence_log (
        id INT AUTO_INCREMENT PRIMARY KEY,
        evidence_id INT NOT NULL,
        action ENUM('created','linked','transferred','released','destroyed','archived') NOT NULL,
        actor_id VARCHAR(64) NULL,
        actor VARCHAR(100) NULL,
        detail VARCHAR(200) NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (evidence_id)
    )]])
end)
