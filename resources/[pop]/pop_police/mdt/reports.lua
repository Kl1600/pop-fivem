-- POP Police : MDT v2, rapports. Rien n'est supprimé : archivage avec motif.
-- Brouillons d'autrui jamais envoyés (sauf aux agents liés, co-rédacteurs). Liens tous vérifiés.

local Mdt = Mdt -- table globale de mdt/core.lua (alias local : luacheck)
local CFG = Config.Mdt.Reports
local BODY_MAX = CFG.BodyMax or 3500
local TYPES = {}
for _, t in ipairs(CFG.Types) do TYPES[t] = true end
local LINK_KINDS = { agents = 'agent', civilians = 'civilian', suspects = 'suspect' }

local function rnum(id) return ('R-%05d'):format(id) end

-- Visible : publié, ou rédigé par moi, ou je suis agent lié.
local VIS = [[(r.status = 'published' OR r.author_id = ? OR EXISTS (SELECT 1 FROM pop_police_report_links la
    WHERE la.report_id = r.id AND la.kind = 'agent' AND la.target = ?))]]
local WRITER = [[(r.author_id = ? OR EXISTS (SELECT 1 FROM pop_police_report_links la
    WHERE la.report_id = r.id AND la.kind = 'agent' AND la.target = ?))]]

local function isCoAgent(reportId, identifier)
    return MySQL.scalar.await("SELECT 1 FROM pop_police_report_links WHERE report_id = ? AND kind = 'agent' AND target = ? LIMIT 1",
        { reportId, identifier }) ~= nil
end

local function isArchived(r) return r.archived == 1 or r.archived == true end

-- Lecture autorisée ? (writer = auteur ou agent lié)
local function canRead(src, r, writer)
    if isArchived(r) and not writer and not Mdt.Can(src, 'reports.archive') then return false end
    if r.status ~= 'published' and not writer then return false end
    return true
end

-- Modification autorisée ? Renvoie true ou false + code.
local function editState(src, r, writer)
    if isArchived(r) then return false, 'verrouille' end
    if Mdt.Can(src, 'reports.edit_any') then return true end
    if not writer then return false, 'pas_droit' end
    if r.status == 'draft' then return true end
    local pub = Mdt.Ts(r.published_at)
    if pub and os.time() - pub < CFG.EditHours * 3600 then return true end
    return false, 'verrouille'
end

local function loadReport(src, ctx, id)
    local r = id and MySQL.single.await('SELECT * FROM pop_police_reports WHERE id = ?', { id })
    if not r then return nil end
    local writer = r.author_id == ctx.identifier or isCoAgent(id, ctx.identifier or '')
    if not canRead(src, r, writer) then return nil end
    return r, writer
end

-- 'YYYY-MM-DDTHH:MM' → 'YYYY-MM-DD HH:MM:00', ou nil si invalide.
local function parseFacts(v)
    if v == nil or v == '' then return os.date('%Y-%m-%d %H:%M:00') end
    if type(v) ~= 'string' then return nil end
    local y, mo, d, h, mi = v:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d)$')
    y, mo, d, h, mi = tonumber(y), tonumber(mo), tonumber(d), tonumber(h), tonumber(mi)
    if not y or y < 1970 or y > 2100 or mo < 1 or mo > 12 or d < 1 or d > 31 or h > 23 or mi > 59 then return nil end
    return ('%04d-%02d-%02d %02d:%02d:00'):format(y, mo, d, h, mi)
end

local function factsOut(v)
    local t = Mdt.Ts(v)
    return t and os.date('%Y-%m-%dT%H:%M', t) or ''
end

------------------------------------------------------------------------
-- Liste
------------------------------------------------------------------------
Mdt.Action('reports', { duty = true }, function(src, data, ctx)
    local me = ctx.identifier or ''
    local where, params
    local filter = data.filter
    if filter == 'mine' then
        where, params = 'r.archived = 0 AND ' .. WRITER, { me, me }
    elseif filter == 'drafts' then
        where, params = "r.archived = 0 AND r.status = 'draft' AND r.author_id = ?", { me }
    elseif filter == 'archived' then
        if not Mdt.Can(src, 'reports.archive') then return { err = 'pas_droit' } end
        where, params = 'r.archived = 1 AND ' .. VIS, { me, me }
    else
        where, params = 'r.archived = 0 AND ' .. VIS, { me, me }
    end
    if type(data.type) == 'string' and TYPES[data.type] then
        where = where .. ' AND r.type = ?'
        params[#params + 1] = data.type
    end
    local q = Mdt.Query(data.q)
    if q then
        local p = '%' .. Mdt.Like(q) .. '%'
        where = where .. [[ AND (r.title LIKE ? OR r.id = ? OR EXISTS (SELECT 1 FROM pop_police_report_links lq
            WHERE lq.report_id = r.id AND lq.label LIKE ?))]]
        params[#params + 1], params[#params + 2], params[#params + 3] = p, Mdt.Num(q, 'R') or 0, p
    end
    local limit, offset = Mdt.Page(data.page)
    local rows = MySQL.query.await(([[SELECT r.id, r.title, r.type, r.author, r.facts_at, r.status, r.archived,
        (SELECT COUNT(*) FROM pop_police_report_links l WHERE l.report_id = r.id) AS links
        FROM pop_police_reports r WHERE %s ORDER BY r.facts_at DESC, r.id DESC LIMIT %d OFFSET %d]]):format(where, limit + 1, offset), params) or {}
    local list = {}
    for i = 1, math.min(#rows, limit) do
        local r = rows[i]
        list[i] = {
            id = r.id, title = r.title, type = r.type, author = r.author, factsAt = Mdt.Date(r.facts_at),
            status = r.status, links = tonumber(r.links) or 0, archived = isArchived(r),
        }
    end
    return { list = list, more = #rows > limit }
end)

------------------------------------------------------------------------
-- Lecture
------------------------------------------------------------------------
Mdt.Action('reportGet', { duty = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    local r, writer = loadReport(src, ctx, id)
    if not r then return { err = 'introuvable' } end
    local out = {
        id = r.id, title = r.title, type = r.type, body = r.body or '', place = r.place or '', factsAt = factsOut(r.facts_at),
        status = r.status, author = r.author, createdAt = Mdt.Date(r.created_at), updatedAt = Mdt.Date(r.updated_at),
        callId = r.call_id, editable = (editState(src, r, writer)), archived = isArchived(r),
        archivedReason = r.archived_reason, archivedBy = r.archived_by, archivedAt = r.archived_at and Mdt.Date(r.archived_at) or nil,
        agents = {}, civilians = {}, suspects = {}, evidence = {},
    }
    local pub = Mdt.Ts(r.published_at)
    if r.status == 'published' and pub then out.editableUntil = os.date('%d/%m/%Y %H:%M', pub + CFG.EditHours * 3600) end
    local links = MySQL.query.await("SELECT kind, target, label FROM pop_police_report_links WHERE report_id = ? AND kind <> 'evidence' ORDER BY id", { id }) or {}
    for _, l in ipairs(links) do
        local list = l.kind == 'agent' and out.agents or l.kind == 'civilian' and out.civilians or out.suspects
        list[#list + 1] = { ref = Mdt.Ref(src, l.target), name = l.label }
    end
    local ev = MySQL.query.await([[SELECT e.id, e.title, e.status FROM pop_police_report_links l
        JOIN pop_police_evidence e ON l.target = CAST(e.id AS CHAR) WHERE l.report_id = ? AND l.kind = 'evidence' ORDER BY l.id]], { id }) or {}
    for _, e in ipairs(ev) do out.evidence[#out.evidence + 1] = { id = e.id, title = e.title, status = e.status } end
    if Mdt.Can(src, 'reports.edit_any') then
        out.history = {}
        for _, h in ipairs(Mdt.Decode(r.history, {})) do
            out.history[#out.history + 1] = { at = h.at, by = h.by, title = h.title, body = h.body }
        end
    end
    return { report = out }
end)

------------------------------------------------------------------------
-- Enregistrement
------------------------------------------------------------------------

-- Résout et vérifie tous les liens. Renvoie la liste { kind, target, label } ou nil + code.
local function resolveLinks(src, data)
    local raw = 0
    for field in pairs(LINK_KINDS) do
        if data[field] ~= nil and type(data[field]) ~= 'table' then return nil, 'champ_requis' end
        raw = raw + #(data[field] or {})
    end
    if data.evidence ~= nil and type(data.evidence) ~= 'table' then return nil, 'champ_requis' end
    raw = raw + #(data.evidence or {})
    if raw > CFG.MaxLinks then return nil, 'trop_long' end

    local out, seen = {}, {}
    for field, kind in pairs(LINK_KINDS) do
        for _, ref in ipairs(data[field] or {}) do
            local ident = Mdt.Id(src, ref)
            if not ident then return nil, 'introuvable' end
            local key = kind .. ':' .. ident
            if not seen[key] then
                seen[key] = true
                local label
                if kind == 'agent' then
                    local o = MySQL.single.await('SELECT firstname, lastname, matricule FROM tab_police_officers WHERE identifier = ? LIMIT 1', { ident })
                    label = o and Mdt.Label(('%s %s'):format(o.firstname or '', o.lastname or ''), o.matricule)
                else
                    label = Db.CitizenName(ident)
                end
                if not label then return nil, 'introuvable' end
                out[#out + 1] = { kind = kind, target = ident, label = Mdt.Trunc(label, 100) }
            end
        end
    end
    for _, v in ipairs(data.evidence or {}) do
        local eid = Mdt.IdNum(v)
        if not eid then return nil, 'introuvable' end
        if not seen['evidence:' .. eid] then
            seen['evidence:' .. eid] = true
            local title = MySQL.scalar.await('SELECT title FROM pop_police_evidence WHERE id = ? AND archived = 0', { eid })
            if not title then return nil, 'introuvable' end
            out[#out + 1] = { kind = 'evidence', target = tostring(eid), label = title }
        end
    end
    return out
end

Mdt.Action('reportSave', { duty = true, write = true }, function(src, data, ctx)
    local title, e1 = Mdt.Text(data.title, 80)
    if not title then return { err = e1 } end
    if title == '' then return { err = 'champ_requis' } end
    if type(data.type) ~= 'string' or not TYPES[data.type] then return { err = 'champ_requis' } end
    local place, e2 = Mdt.Text(data.place, 100)
    if not place then return { err = e2 } end
    local body, e3 = Mdt.Text(data.body, BODY_MAX)
    if not body then return { err = e3 } end
    local publish = data.publish == true
    local facts = parseFacts(data.factsAt)
    if not facts then return { err = 'champ_requis' } end
    local callId
    if data.callId ~= nil then
        callId = Mdt.IdNum(data.callId)
        if not callId or not MySQL.scalar.await('SELECT id FROM pop_police_calls WHERE id = ?', { callId }) then return { err = 'introuvable' } end
    end
    local links, le = resolveLinks(src, data)
    if not links then return { err = le } end

    local id = data.id ~= nil and Mdt.IdNum(data.id) or nil
    if data.id ~= nil and not id then return { err = 'introuvable' } end

    local queries = {}
    local function q(sql, values) queries[#queries + 1] = { query = sql, values = values or {} } end

    if id then
        local r, writer = loadReport(src, ctx, id)
        if not r then return { err = 'introuvable' } end
        local ok, err = editState(src, r, writer)
        if not ok then return { err = err } end
        local wasPublished = r.status == 'published'
        local status = (wasPublished or publish) and 'published' or 'draft' -- un publié ne redevient jamais brouillon
        if status == 'published' and body == '' then return { err = 'champ_requis' } end

        local history = Mdt.Decode(r.history, {})
        if wasPublished then
            history[#history + 1] = { at = os.date('%d/%m/%Y %H:%M'), by = ctx.label, title = r.title, body = r.body }
            while #history > 10 do table.remove(history, 1) end
        end
        local oldEv = {}
        for _, l in ipairs(MySQL.query.await("SELECT target FROM pop_police_report_links WHERE report_id = ? AND kind = 'evidence'", { id }) or {}) do
            oldEv[l.target] = true
        end

        q([[UPDATE pop_police_reports SET title = ?, type = ?, body = ?, place = ?, facts_at = ?, call_id = ?, status = ?, history = ?,
            published_at = IF(published_at IS NULL AND ? = 'published', NOW(), published_at) WHERE id = ?]],
            { title, data.type, body, place, facts, callId, status, #history > 0 and json.encode(history) or nil, status, id })
        -- NOTE: les liens sont remplacés à chaque sauvegarde (SPEC §4.5) : seul DELETE des tables v2, sur les liens uniquement.
        q('DELETE FROM pop_police_report_links WHERE report_id = ?', { id })
        for _, l in ipairs(links) do
            q('INSERT INTO pop_police_report_links (report_id, kind, target, label) VALUES (?, ?, ?, ?)', { id, l.kind, l.target, l.label })
            if l.kind == 'evidence' and not oldEv[l.target] then
                q("INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail) VALUES (?, 'linked', ?, ?, ?)",
                    { tonumber(l.target), ctx.identifier, ctx.label, rnum(id) })
            end
        end
        if not MySQL.transaction.await(queries) then return { err = 'serveur' } end
        if status == 'published' and not wasPublished then TriggerEvent('pop_police:reportPublished', id, data.type) end
        Mdt.Log('report %s saved by %s (%s)', rnum(id), ctx.label, status)
        return { ok = true, id = id }
    end

    -- Création : rapport, liens et journal des preuves dans une seule transaction (@rid).
    local status = publish and 'published' or 'draft'
    if publish and body == '' then return { err = 'champ_requis' } end
    q([[INSERT INTO pop_police_reports (type, title, body, place, facts_at, status, call_id, author_id, author, published_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, IF(? = 'published', NOW(), NULL))]],
        { data.type, title, body, place, facts, status, callId, ctx.identifier, ctx.label, status })
    q('SET @pop_rid = LAST_INSERT_ID()')
    for _, l in ipairs(links) do
        q('INSERT INTO pop_police_report_links (report_id, kind, target, label) VALUES (@pop_rid, ?, ?, ?)', { l.kind, l.target, l.label })
        if l.kind == 'evidence' then
            q([[INSERT INTO pop_police_evidence_log (evidence_id, action, actor_id, actor, detail)
                VALUES (?, 'linked', ?, ?, CONCAT('R-', LPAD(@pop_rid, 5, '0')))]], { tonumber(l.target), ctx.identifier, ctx.label })
        end
    end
    if not MySQL.transaction.await(queries) then return { err = 'serveur' } end
    -- L'écriture est limitée à 1 / 1,5 s par agent : le dernier rapport de l'auteur est celui-ci.
    local newId = MySQL.scalar.await('SELECT MAX(id) FROM pop_police_reports WHERE author_id = ?', { ctx.identifier })
    if not newId then return { err = 'serveur' } end
    if status == 'published' then TriggerEvent('pop_police:reportPublished', newId, data.type) end
    Mdt.Log('report %s created by %s (%s)', rnum(newId), ctx.label, status)
    return { ok = true, id = newId }
end)

------------------------------------------------------------------------
-- Archivage
------------------------------------------------------------------------
Mdt.Action('reportArchive', { duty = true, write = true }, function(src, data, ctx)
    local id = Mdt.IdNum(data.id)
    local reason, err = Mdt.Text(data.reason, 200)
    if not reason then return { err = err } end
    if (utf8.len(reason) or #reason) < 3 then return { err = 'champ_requis' } end
    local r = loadReport(src, ctx, id)
    if not r then return { err = 'introuvable' } end
    if isArchived(r) then return { err = 'verrouille' } end
    local allowed = Mdt.Can(src, 'reports.archive') or (r.status == 'draft' and r.author_id == ctx.identifier)
    if not allowed then return { err = 'pas_droit' } end
    MySQL.update.await('UPDATE pop_police_reports SET archived = 1, archived_by = ?, archived_at = NOW(), archived_reason = ? WHERE id = ? AND archived = 0',
        { ctx.label, reason, id })
    Mdt.Log('report %s archived by %s : %s', rnum(id), ctx.label, reason)
    return { ok = true }
end)

------------------------------------------------------------------------
-- Sélecteurs
------------------------------------------------------------------------
local JOB_IN = ('(%s)'):format(('?,'):rep(#Config.LawJobs):sub(1, -2))

Mdt.Action('agentSearch', { duty = true }, function(src, data)
    local q = Mdt.Query(data.q)
    if not q then return { list = {} } end
    local p = '%' .. Mdt.Like(q) .. '%'
    local params = { p, p }
    for _, j in ipairs(Config.LawJobs) do params[#params + 1] = j end
    local rows = MySQL.query.await(([[SELECT identifier, firstname, lastname, matricule, grade FROM tab_police_officers
        WHERE (CONCAT(firstname, ' ', lastname) LIKE ? OR matricule LIKE ?) AND job IN %s LIMIT 20]]):format(JOB_IN), params) or {}
    local list, seen = {}, {}
    for _, r in ipairs(rows) do
        if not seen[r.identifier] and #list < 10 then
            seen[r.identifier] = true
            list[#list + 1] = {
                ref = Mdt.Ref(src, r.identifier), name = ('%s %s'):format(r.firstname or '', r.lastname or ''),
                matricule = r.matricule or '', grade = r.grade or '',
            }
        end
    end
    return { list = list }
end)

Mdt.Action('citizenPick', { duty = true }, function(src, data)
    local q = Mdt.Query(data.q)
    if not q then return { list = {} } end
    local list = {}
    for _, c in ipairs(Db.SearchCitizens(q, 10)) do
        list[#list + 1] = { ref = Mdt.Ref(src, c.id), name = c.name, dob = c.dob }
    end
    return { list = list }
end)

--- Fiche citoyen : 5 derniers rapports non archivés où il est civil ou suspect (brouillons d'autrui exclus).
function Mdt.ReportsOf(identifier, me)
    local rows = MySQL.query.await([[SELECT r.id, r.title, l.kind, r.facts_at FROM pop_police_report_links l
        JOIN pop_police_reports r ON r.id = l.report_id
        WHERE l.kind IN ('civilian', 'suspect') AND l.target = ? AND r.archived = 0 AND ]] .. VIS .. [[
        ORDER BY r.facts_at DESC, r.id DESC LIMIT 5]], { identifier, me or '', me or '' }) or {}
    local out = {}
    for i, r in ipairs(rows) do out[i] = { id = r.id, title = r.title, kind = r.kind, date = Mdt.Date(r.facts_at) } end
    return out
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_reports (
        id INT AUTO_INCREMENT PRIMARY KEY,
        type VARCHAR(20) NOT NULL,
        title VARCHAR(80) NOT NULL,
        body TEXT NULL,
        place VARCHAR(100) NULL,
        facts_at DATETIME NOT NULL,
        status ENUM('draft','published') NOT NULL DEFAULT 'draft',
        call_id INT NULL,
        author_id VARCHAR(64) NOT NULL,
        author VARCHAR(100) NULL,
        history LONGTEXT NULL,
        published_at DATETIME NULL,
        archived TINYINT(1) NOT NULL DEFAULT 0,
        archived_by VARCHAR(100) NULL,
        archived_at DATETIME NULL,
        archived_reason VARCHAR(200) NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        INDEX (archived, status, facts_at), INDEX (author_id)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_report_links (
        id INT AUTO_INCREMENT PRIMARY KEY,
        report_id INT NOT NULL,
        kind ENUM('agent','civilian','suspect','evidence') NOT NULL,
        target VARCHAR(64) NOT NULL,
        label VARCHAR(100) NULL,
        INDEX (report_id), INDEX (kind, target)
    )]])
end)
