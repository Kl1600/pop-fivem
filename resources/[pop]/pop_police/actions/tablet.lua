-- POP Police : application « Police » de POP Tab (routeur). Enregistre l'appli et passe chaque appel à Mdt.OnCall
-- (mdt/core.lua : métier, service, droits, limites, pcall). Actions d'origine ici, actions v2 dans mdt/*.lua.
-- La page ne connaît jamais un identifiant : le serveur lui donne des « ref » opaques (Mdt.Ref / Mdt.Id).

local RES = GetCurrentResourceName()
local APP_ID = Mdt.APP_ID

local FINES = {}
for _, f in ipairs(Config.Fines) do FINES[f.id] = f end

local function clean(s, max) return Mdt.Trunc(s, max) end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_records (
        id INT AUTO_INCREMENT PRIMARY KEY,
        identifier VARCHAR(64) NOT NULL,
        name VARCHAR(100) NULL,
        officer VARCHAR(100) NULL,
        offenses TEXT NULL,
        sentence INT NOT NULL DEFAULT 0,
        note VARCHAR(500) NULL,
        archived TINYINT(1) NOT NULL DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (identifier)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_notes (
        id INT AUTO_INCREMENT PRIMARY KEY,
        identifier VARCHAR(64) NOT NULL,
        officer VARCHAR(100) NULL,
        text VARCHAR(500) NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (identifier)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_bulletin (
        id INT AUTO_INCREMENT PRIMARY KEY,
        author_id VARCHAR(64) NOT NULL,
        author VARCHAR(100) NULL,
        title VARCHAR(80) NOT NULL,
        body VARCHAR(600) NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_police_warrants (
        id INT AUTO_INCREMENT PRIMARY KEY,
        identifier VARCHAR(64) NOT NULL,
        name VARCHAR(100) NULL,
        officer VARCHAR(100) NULL,
        reason VARCHAR(300) NOT NULL,
        active TINYINT(1) NOT NULL DEFAULT 1,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX (identifier), INDEX (active)
    )]])
end)

local R = { duty = false }               -- lecture (comportement d'origine : sans service)
local W = { duty = false, write = true } -- écriture, 1 / 1,5 s

-- Accueil : chiffres du moment, derniers dossiers, agents en service, annonces.
Mdt.Action('home', R, function(src, _, ctx)
    local unpaid = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_fines WHERE paid = 0') or 0
    local jailed = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_jail WHERE seconds > 0') or 0
    local records = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_records WHERE archived = 0 AND created_at > NOW() - INTERVAL 7 DAY') or 0
    local recent = MySQL.query.await('SELECT identifier, name, officer, offenses, sentence, created_at FROM pop_police_records WHERE archived = 0 ORDER BY id DESC LIMIT 6') or {}
    local list = {}
    for _, r in ipairs(recent) do
        list[#list + 1] = { ref = Mdt.Ref(src, r.identifier), name = r.name, officer = r.officer, offenses = Mdt.Decode(r.offenses, {}), sentence = r.sentence, date = Mdt.Date(r.created_at) }
    end
    -- Agents en service (F10) : plus d'id serveur, l'indicatif le remplace.
    local units = {}
    for _, u in ipairs(Mdt.Units(src)) do
        units[#units + 1] = { ref = u.ref, name = u.name, grade = u.grade, callsign = u.callsign, status = u.status }
    end
    local manage = Mdt.Can(src, 'bulletin.manage')
    local posts = MySQL.query.await('SELECT id, author_id, author, title, body, created_at FROM pop_police_bulletin ORDER BY id DESC LIMIT 8') or {}
    local bulletin = {}
    for _, b in ipairs(posts) do
        bulletin[#bulletin + 1] = { id = b.id, author = b.author, title = b.title, body = b.body, date = Mdt.Date(b.created_at),
            mine = b.author_id == ctx.identifier or manage }
    end
    local warrants = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_warrants WHERE active = 1') or 0
    return {
        unpaid = unpaid, jailed = jailed, records = records, agents = #units, units = units, recent = list, bulletin = bulletin, warrants = warrants,
        me = ctx.name, grade = ctx.gradeLabel or '', callsign = Mdt.Callsign(ctx.duty, src), boss = manage,
        newCalls = MdtCalls and MdtCalls.NewCount() or 0, onDuty = #units,
    }
end)

-- Recherche de citoyens par nom (2 caractères minimum, 20 résultats).
Mdt.Action('search', R, function(src, data)
    local q = clean(data.q, 40)
    if #q < 2 then return { list = {} } end
    local list = {}
    for _, c in ipairs(Db.SearchCitizens(q, 20)) do
        list[#list + 1] = { ref = Mdt.Ref(src, c.id), name = c.name, dob = c.dob }
    end
    return { list = list }
end)

-- Dossier d'un citoyen : identité, casier, amendes, notes, véhicules, rapports et preuves liés.
Mdt.Action('citizen', R, function(src, data, ctx)
    local id = Mdt.Id(src, data.ref)
    if not id then return { err = 'introuvable' } end
    local u = Db.GetCitizen(id)
    if not u then return { err = 'introuvable' } end
    local recs = MySQL.query.await('SELECT id, officer, offenses, sentence, note, created_at FROM pop_police_records WHERE identifier = ? AND archived = 0 ORDER BY id DESC LIMIT 20', { id }) or {}
    local fines = MySQL.query.await('SELECT id, officer, offenses, amount, paid, created_at FROM pop_police_fines WHERE identifier = ? ORDER BY id DESC LIMIT 20', { id }) or {}
    local notes = MySQL.query.await('SELECT officer, text, created_at FROM pop_police_notes WHERE identifier = ? ORDER BY id DESC LIMIT 15', { id }) or {}
    local jail = MySQL.single.await('SELECT seconds, reason FROM pop_police_jail WHERE identifier = ?', { id })
    local wr = MySQL.query.await('SELECT id, reason, officer, created_at FROM pop_police_warrants WHERE identifier = ? AND active = 1 ORDER BY id DESC LIMIT 5', { id }) or {}
    local out = {
        ref = data.ref, name = u.name, dob = u.dob, sex = u.sex, height = u.height, job = u.job,
        jail = jail and jail.seconds > 0 and { minutes = math.ceil(jail.seconds / 60), reason = jail.reason } or nil,
        records = {}, fines = {}, notes = {}, vehicles = {}, warrants = {},
        reports = Mdt.ReportsOf and Mdt.ReportsOf(id, ctx.identifier) or {},
        evidence = Mdt.EvidenceOf and Mdt.EvidenceOf(id) or {},
    }
    for _, w in ipairs(wr) do out.warrants[#out.warrants + 1] = { id = w.id, reason = w.reason, officer = w.officer, date = Mdt.Date(w.created_at) } end
    for _, r in ipairs(recs) do out.records[#out.records + 1] = { id = r.id, officer = r.officer, offenses = Mdt.Decode(r.offenses, {}), sentence = r.sentence, note = r.note, date = Mdt.Date(r.created_at) } end
    for _, f in ipairs(fines) do out.fines[#out.fines + 1] = { id = f.id, officer = f.officer, offenses = Mdt.Decode(f.offenses, {}), amount = f.amount, paid = f.paid == 1 or f.paid == true, date = Mdt.Date(f.created_at) } end
    for _, n in ipairs(notes) do out.notes[#out.notes + 1] = { officer = n.officer, text = n.text, date = Mdt.Date(n.created_at) } end
    for _, v in ipairs(Db.VehiclesOf(id, 10)) do out.vehicles[#out.vehicles + 1] = v.plate end
    return out
end)

-- Ajout au casier judiciaire (infractions du code pénal, peine en minutes, note).
Mdt.Action('addRecord', W, function(src, data, ctx)
    local id = Mdt.Id(src, data.ref)
    if not id or type(data.ids) ~= 'table' then return { err = 'champ_requis' } end
    local labels, seen = {}, {}
    for _, fid in ipairs(data.ids) do
        local f = type(fid) == 'string' and FINES[fid]
        if f and not seen[fid] then seen[fid] = true labels[#labels + 1] = f.label end
        if #labels >= Config.FineMaxLines then break end
    end
    if #labels == 0 then return { err = 'champ_requis' } end
    local name = Db.CitizenName(id)
    if not name then return { err = 'introuvable' } end
    local sentence = math.max(0, math.min(math.floor(tonumber(data.sentence) or 0), Config.Jail.maxMinutes))
    MySQL.insert.await('INSERT INTO pop_police_records (identifier, name, officer, offenses, sentence, note) VALUES (?, ?, ?, ?, ?, ?)',
        { id, name, ctx.name, json.encode(labels), sentence, clean(data.note, 500) })
    Mdt.Log('record added by %s (%d min)', ctx.label, sentence)
    return { ok = true }
end)

Mdt.Action('addNote', W, function(src, data, ctx)
    local id = Mdt.Id(src, data.ref)
    local text = clean(data.text, 500)
    if not id or text == '' then return { err = 'champ_requis' } end
    MySQL.insert.await('INSERT INTO pop_police_notes (identifier, officer, text) VALUES (?, ?, ?)', { id, ctx.name, text })
    return { ok = true }
end)

-- Retirer une entrée du casier : archivée, jamais supprimée (droit records.archive).
Mdt.Action('archiveRecord', { duty = false, write = true, right = 'records.archive' }, function(_, data, ctx)
    local rid = Mdt.IdNum(data.id)
    if not rid then return { err = 'champ_requis' } end
    MySQL.update.await('UPDATE pop_police_records SET archived = 1 WHERE id = ?', { rid })
    Mdt.Log('record %d archived by %s', rid, ctx.label)
    return { ok = true }
end)

-- Amendes : les plus récentes, ou seulement les impayées.
Mdt.Action('fines', R, function(src, data)
    local unpaidOnly = data.unpaid == true
    local rows = MySQL.query.await(('SELECT id, identifier, name, officer, offenses, amount, paid, created_at FROM pop_police_fines %s ORDER BY id DESC LIMIT 40')
        :format(unpaidOnly and 'WHERE paid = 0' or '')) or {}
    local list = {}
    for _, f in ipairs(rows) do
        list[#list + 1] = { id = f.id, ref = Mdt.Ref(src, f.identifier), name = f.name, officer = f.officer, offenses = Mdt.Decode(f.offenses, {}), amount = f.amount, paid = f.paid == 1 or f.paid == true, date = Mdt.Date(f.created_at) }
    end
    return { list = list }
end)

-- Véhicule par plaque : propriétaire et dossier.
Mdt.Action('vehicle', R, function(src, data)
    local plate = clean(data.plate, 12):upper()
    if #plate < 2 then return { list = {} } end
    local list = {}
    for _, r in ipairs(Db.SearchPlates(plate, 15)) do
        list[#list + 1] = { plate = r.plate, owner = r.ownerName, ref = r.ownerId and Mdt.Ref(src, r.ownerId) or nil }
    end
    return { list = list }
end)

-- Tableau d'affichage : annonces courtes, supprimables par leur auteur ou avec bulletin.manage.
Mdt.Action('postBulletin', W, function(_, data, ctx)
    local title, body = clean(data.title, 80), clean(data.body, 600)
    if title == '' then return { err = 'champ_requis' } end
    MySQL.insert.await('INSERT INTO pop_police_bulletin (author_id, author, title, body) VALUES (?, ?, ?, ?)', { ctx.identifier, ctx.name, title, body })
    return { ok = true }
end)

Mdt.Action('deleteBulletin', R, function(src, data, ctx)
    local bid = Mdt.IdNum(data.id)
    local row = bid and MySQL.single.await('SELECT author_id FROM pop_police_bulletin WHERE id = ?', { bid })
    if not row then return { err = 'introuvable' } end
    if row.author_id ~= ctx.identifier and not Mdt.Can(src, 'bulletin.manage') then return { err = 'pas_droit' } end
    MySQL.update.await('DELETE FROM pop_police_bulletin WHERE id = ?', { bid })
    return { ok = true }
end)

-- Mandats d'arrêt : émis sur un dossier, clos à l'arrestation (jamais supprimés).
Mdt.Action('warrants', R, function(src)
    local rows = MySQL.query.await('SELECT id, identifier, name, officer, reason, created_at FROM pop_police_warrants WHERE active = 1 ORDER BY id DESC LIMIT 40') or {}
    local list = {}
    for _, w in ipairs(rows) do
        list[#list + 1] = { id = w.id, ref = Mdt.Ref(src, w.identifier), name = w.name, officer = w.officer, reason = w.reason, date = Mdt.Date(w.created_at) }
    end
    return { list = list }
end)

Mdt.Action('addWarrant', W, function(src, data, ctx)
    local id = Mdt.Id(src, data.ref)
    local reason = clean(data.reason, 300)
    if not id or reason == '' then return { err = 'champ_requis' } end
    local name = Db.CitizenName(id)
    if not name then return { err = 'introuvable' } end
    MySQL.insert.await('INSERT INTO pop_police_warrants (identifier, name, officer, reason) VALUES (?, ?, ?, ?)',
        { id, name, ctx.name, reason })
    Mdt.Log('warrant issued by %s', ctx.label)
    return { ok = true }
end)

Mdt.Action('closeWarrant', W, function(_, data, ctx)
    local wid = Mdt.IdNum(data.id)
    if not wid then return { err = 'champ_requis' } end
    MySQL.update.await('UPDATE pop_police_warrants SET active = 0 WHERE id = ?', { wid })
    Mdt.Log('warrant %d closed by %s', wid, ctx.label)
    return { ok = true }
end)

Mdt.Action('penal', R, function()
    return { list = Config.Fines, maxSentence = Config.Jail.maxMinutes }
end)

------------------------------------------------------------------------
-- Enregistrement dans POP Tab (facultatif : sans pop_tablet, le reste fonctionne)
------------------------------------------------------------------------
local function register()
    -- Nom de l'appli et notifications : textes des 5 langues construits depuis locales/.
    local keys = { 'mdt_app_name' }
    for k in pairs(Locales.en or {}) do
        if type(k) == 'string' and k:sub(1, 10) == 'mdt_notif_' then keys[#keys + 1] = k end
    end
    local ok, why = exports.pop_tablet:RegisterApp({
        id = APP_ID, nameKey = 'mdt_app_name', texts = Mdt.Texts(keys),
        page = ('nui://%s/html/mdt/index.html'):format(RES),
        icon = 'shield', color = '#2f5d9b', jobs = Config.LawJobs, store = false, category = 'work',
        onCall = Mdt.OnCall,
    })
    if not ok then print(('[%s] tablet app refused: %s'):format(RES, tostring(why))) end
end

-- Standalone : aucun métier, l'appli n'est pas enregistrée.
local function canRegister()
    return Bridge.Framework ~= 'standalone' and GetResourceState('pop_tablet') == 'started'
end

if canRegister() then register() end
AddEventHandler('onServerResourceStart', function(res) if res == 'pop_tablet' and canRegister() then register() end end)
