-- POP Police : application « Police » de POP Tab (dossiers, casier judiciaire, amendes, véhicules, code pénal).
-- La page (html/mdt/index.html) ne connaît jamais un identifiant : le serveur lui donne des « ref » opaques.

local ESX = exports['es_extended']:getSharedObject()
local RES = GetCurrentResourceName()
local APP_ID = 'pop_police_mdt'

local LAW = {}
for _, j in ipairs(Config.LawJobs) do LAW[j] = true end
local FINES = {}
for _, f in ipairs(Config.Fines) do FINES[f.id] = f end

local refs = {}  -- [src] = { [ref] = identifier }
local rev = {}   -- [src] = { [identifier] = ref }
local last = {}  -- [src] = horodatage de la dernière écriture (anti-spam)

local function refOf(src, identifier)
    refs[src] = refs[src] or {}; rev[src] = rev[src] or {}
    if rev[src][identifier] then return rev[src][identifier] end
    local r
    repeat r = ('%x%x'):format(math.random(0, 0xffffff), math.random(0, 0xffffff)) until not refs[src][r]
    refs[src][r] = identifier; rev[src][identifier] = r
    return r
end
local function idOf(src, ref) return refs[src] and refs[src][ref] end

local function clean(s, max)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('[%z\1-\8\11\12\14-\31]', ''):gsub('<', '‹'):gsub('>', '›')
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    return #s > max and s:sub(1, max) or s
end

local function officer(src)
    local x = ESX.GetPlayerFromId(src)
    if not x or not x.job or not LAW[x.job.name] then return nil end
    return x
end

local function nameOf(x)
    local f, l = x.get and x.get('firstName'), x.get and x.get('lastName')
    return (f and l) and (f .. ' ' .. l) or (x.getName and x.getName() or GetPlayerName(x.source))
end

local function writeOk(src)
    local now = GetGameTimer()
    if last[src] and now - last[src] < 1500 then return false end
    last[src] = now
    return true
end

local function fmtDate(v)
    if type(v) == 'number' then return os.date('%d/%m/%Y %H:%M', math.floor(v / 1000)) end
    return v and tostring(v) or ''
end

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

local actions = {}

-- Accueil : chiffres du moment et derniers dossiers.
function actions.home(src)
    local unpaid = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_fines WHERE paid = 0') or 0
    local jailed = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_jail WHERE seconds > 0') or 0
    local records = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_records WHERE archived = 0 AND created_at > NOW() - INTERVAL 7 DAY') or 0
    local recent = MySQL.query.await('SELECT identifier, name, officer, offenses, sentence, created_at FROM pop_police_records WHERE archived = 0 ORDER BY id DESC LIMIT 6') or {}
    local list = {}
    for _, r in ipairs(recent) do
        list[#list + 1] = { ref = refOf(src, r.identifier), name = r.name, officer = r.officer, offenses = json.decode(r.offenses or '[]'), sentence = r.sentence, date = fmtDate(r.created_at) }
    end
    local units = {}
    for _, x in pairs(ESX.GetExtendedPlayers()) do
        if x.job and LAW[x.job.name] then units[#units + 1] = { id = x.source, name = nameOf(x), grade = x.job.grade_label or x.job.grade_name or '' } end
    end
    table.sort(units, function(a, b) return a.id < b.id end)
    local me = officer(src)
    local posts = MySQL.query.await('SELECT id, author_id, author, title, body, created_at FROM pop_police_bulletin ORDER BY id DESC LIMIT 8') or {}
    local bulletin = {}
    for _, b in ipairs(posts) do
        bulletin[#bulletin + 1] = { id = b.id, author = b.author, title = b.title, body = b.body, date = fmtDate(b.created_at),
            mine = b.author_id == me.identifier or me.job.grade_name == 'boss' }
    end
    local warrants = MySQL.scalar.await('SELECT COUNT(*) FROM pop_police_warrants WHERE active = 1') or 0
    return { unpaid = unpaid, jailed = jailed, records = records, agents = #units, units = units, recent = list, bulletin = bulletin, warrants = warrants,
        me = nameOf(me), grade = me.job.grade_label or '', callsign = src, boss = me.job.grade_name == 'boss' }
end

-- Recherche de citoyens par nom (2 caractères minimum, 20 résultats).
function actions.search(src, data)
    local q = clean(data and data.q, 40)
    if #q < 2 then return { list = {} } end
    q = q:gsub('[%%_\\]', '\\%0')
    local rows = MySQL.query.await([[SELECT identifier, firstname, lastname, dateofbirth FROM users
        WHERE CONCAT(firstname, ' ', lastname) LIKE ? OR lastname LIKE ? LIMIT 20]], { '%' .. q .. '%', q .. '%' }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { ref = refOf(src, r.identifier), name = (r.firstname or '') .. ' ' .. (r.lastname or ''), dob = r.dateofbirth }
    end
    return { list = list }
end

-- Dossier d'un citoyen : identité, casier, amendes, notes, véhicules.
function actions.citizen(src, data)
    local id = idOf(src, data and data.ref)
    if not id then return { err = 'introuvable' } end
    local u = MySQL.single.await('SELECT firstname, lastname, dateofbirth, sex, height, job FROM users WHERE identifier = ?', { id })
    if not u then return { err = 'introuvable' } end
    local recs = MySQL.query.await('SELECT id, officer, offenses, sentence, note, created_at FROM pop_police_records WHERE identifier = ? AND archived = 0 ORDER BY id DESC LIMIT 20', { id }) or {}
    local fines = MySQL.query.await('SELECT id, officer, offenses, amount, paid, created_at FROM pop_police_fines WHERE identifier = ? ORDER BY id DESC LIMIT 20', { id }) or {}
    local notes = MySQL.query.await('SELECT officer, text, created_at FROM pop_police_notes WHERE identifier = ? ORDER BY id DESC LIMIT 15', { id }) or {}
    local vehs = MySQL.query.await('SELECT plate FROM owned_vehicles WHERE owner = ? LIMIT 10', { id }) or {}
    local jail = MySQL.single.await('SELECT seconds, reason FROM pop_police_jail WHERE identifier = ?', { id })
    local wr = MySQL.query.await('SELECT id, reason, officer, created_at FROM pop_police_warrants WHERE identifier = ? AND active = 1 ORDER BY id DESC LIMIT 5', { id }) or {}
    local out = {
        ref = data.ref, name = (u.firstname or '') .. ' ' .. (u.lastname or ''), dob = u.dateofbirth, sex = u.sex, height = u.height, job = u.job,
        jail = jail and jail.seconds > 0 and { minutes = math.ceil(jail.seconds / 60), reason = jail.reason } or nil,
        records = {}, fines = {}, notes = {}, vehicles = {}, warrants = {},
    }
    for _, w in ipairs(wr) do out.warrants[#out.warrants + 1] = { id = w.id, reason = w.reason, officer = w.officer, date = fmtDate(w.created_at) } end
    for _, r in ipairs(recs) do out.records[#out.records + 1] = { id = r.id, officer = r.officer, offenses = json.decode(r.offenses or '[]'), sentence = r.sentence, note = r.note, date = fmtDate(r.created_at) } end
    for _, f in ipairs(fines) do out.fines[#out.fines + 1] = { id = f.id, officer = f.officer, offenses = json.decode(f.offenses or '[]'), amount = f.amount, paid = f.paid == 1 or f.paid == true, date = fmtDate(f.created_at) } end
    for _, n in ipairs(notes) do out.notes[#out.notes + 1] = { officer = n.officer, text = n.text, date = fmtDate(n.created_at) } end
    for _, v in ipairs(vehs) do out.vehicles[#out.vehicles + 1] = v.plate end
    return out
end

-- Ajout au casier judiciaire (infractions du code pénal, peine en minutes, note).
function actions.addRecord(src, data)
    local x = officer(src)
    local id = idOf(src, data and data.ref)
    if not id or type(data.ids) ~= 'table' then return { err = 'champ_requis' } end
    if not writeOk(src) then return { err = 'trop_vite' } end
    local labels, seen = {}, {}
    for _, fid in ipairs(data.ids) do
        local f = type(fid) == 'string' and FINES[fid]
        if f and not seen[fid] then seen[fid] = true labels[#labels + 1] = f.label end
        if #labels >= Config.FineMaxLines then break end
    end
    if #labels == 0 then return { err = 'champ_requis' } end
    local sentence = math.max(0, math.min(math.floor(tonumber(data.sentence) or 0), Config.Jail.maxMinutes))
    local u = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { id }) or {}
    MySQL.insert.await('INSERT INTO pop_police_records (identifier, name, officer, offenses, sentence, note) VALUES (?, ?, ?, ?, ?, ?)',
        { id, (u.firstname or '') .. ' ' .. (u.lastname or ''), nameOf(x), json.encode(labels), sentence, clean(data.note, 500) })
    return { ok = true }
end

function actions.addNote(src, data)
    local x = officer(src)
    local id = idOf(src, data and data.ref)
    local text = clean(data and data.text, 500)
    if not id or text == '' then return { err = 'champ_requis' } end
    if not writeOk(src) then return { err = 'trop_vite' } end
    MySQL.insert.await('INSERT INTO pop_police_notes (identifier, officer, text) VALUES (?, ?, ?)', { id, nameOf(x), text })
    return { ok = true }
end

-- Retirer une entrée du casier : archivée, jamais supprimée (grade patron seulement).
function actions.archiveRecord(src, data)
    local x = officer(src)
    if not x.job or x.job.grade_name ~= 'boss' then return { err = 'pas_droit' } end
    local rid = math.floor(tonumber(data and data.id) or 0)
    if rid <= 0 then return { err = 'champ_requis' } end
    MySQL.update.await('UPDATE pop_police_records SET archived = 1 WHERE id = ?', { rid })
    return { ok = true }
end

-- Amendes : les plus récentes, ou seulement les impayées.
function actions.fines(src, data)
    local unpaidOnly = data and data.unpaid == true
    local rows = MySQL.query.await(('SELECT id, identifier, name, officer, offenses, amount, paid, created_at FROM pop_police_fines %s ORDER BY id DESC LIMIT 40')
        :format(unpaidOnly and 'WHERE paid = 0' or '')) or {}
    local list = {}
    for _, f in ipairs(rows) do
        list[#list + 1] = { id = f.id, ref = refOf(src, f.identifier), name = f.name, officer = f.officer, offenses = json.decode(f.offenses or '[]'), amount = f.amount, paid = f.paid == 1 or f.paid == true, date = fmtDate(f.created_at) }
    end
    return { list = list }
end

-- Véhicule par plaque : propriétaire et dossier.
function actions.vehicle(src, data)
    local plate = clean(data and data.plate, 12):upper()
    if #plate < 2 then return { list = {} } end
    plate = plate:gsub('[%%_\\]', '\\%0')
    local rows = MySQL.query.await([[SELECT v.plate, v.owner, u.firstname, u.lastname FROM owned_vehicles v
        LEFT JOIN users u ON u.identifier = v.owner WHERE v.plate LIKE ? LIMIT 15]], { '%' .. plate .. '%' }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { plate = r.plate, owner = r.firstname and (r.firstname .. ' ' .. r.lastname) or nil, ref = r.owner and refOf(src, r.owner) or nil }
    end
    return { list = list }
end

-- Tableau d'affichage du service : annonces courtes, supprimables par leur auteur ou le patron.
function actions.postBulletin(src, data)
    local x = officer(src)
    local title, body = clean(data and data.title, 80), clean(data and data.body, 600)
    if title == '' then return { err = 'champ_requis' } end
    if not writeOk(src) then return { err = 'trop_vite' } end
    MySQL.insert.await('INSERT INTO pop_police_bulletin (author_id, author, title, body) VALUES (?, ?, ?, ?)', { x.identifier, nameOf(x), title, body })
    return { ok = true }
end

function actions.deleteBulletin(src, data)
    local x = officer(src)
    local bid = math.floor(tonumber(data and data.id) or 0)
    local row = bid > 0 and MySQL.single.await('SELECT author_id FROM pop_police_bulletin WHERE id = ?', { bid })
    if not row then return { err = 'introuvable' } end
    if row.author_id ~= x.identifier and x.job.grade_name ~= 'boss' then return { err = 'pas_droit' } end
    MySQL.update.await('DELETE FROM pop_police_bulletin WHERE id = ?', { bid })
    return { ok = true }
end

-- Mandats d'arrêt : émis sur un dossier, clos à l'arrestation (jamais supprimés).
function actions.warrants(src)
    local rows = MySQL.query.await('SELECT id, identifier, name, officer, reason, created_at FROM pop_police_warrants WHERE active = 1 ORDER BY id DESC LIMIT 40') or {}
    local list = {}
    for _, w in ipairs(rows) do
        list[#list + 1] = { id = w.id, ref = refOf(src, w.identifier), name = w.name, officer = w.officer, reason = w.reason, date = fmtDate(w.created_at) }
    end
    return { list = list }
end

function actions.addWarrant(src, data)
    local x = officer(src)
    local id = idOf(src, data and data.ref)
    local reason = clean(data and data.reason, 300)
    if not id or reason == '' then return { err = 'champ_requis' } end
    if not writeOk(src) then return { err = 'trop_vite' } end
    local u = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { id }) or {}
    MySQL.insert.await('INSERT INTO pop_police_warrants (identifier, name, officer, reason) VALUES (?, ?, ?, ?)',
        { id, (u.firstname or '') .. ' ' .. (u.lastname or ''), nameOf(x), reason })
    return { ok = true }
end

function actions.closeWarrant(src, data)
    officer(src)
    local wid = math.floor(tonumber(data and data.id) or 0)
    if wid <= 0 then return { err = 'champ_requis' } end
    if not writeOk(src) then return { err = 'trop_vite' } end
    MySQL.update.await('UPDATE pop_police_warrants SET active = 0 WHERE id = ?', { wid })
    return { ok = true }
end

function actions.penal()
    return { list = Config.Fines, maxSentence = Config.Jail.maxMinutes }
end

local function onCall(src, _, action, data)
    if not officer(src) then return { err = 'pas_droit' } end
    local fn = actions[action]
    if not fn then return { err = 'introuvable' } end
    local ok, res = pcall(fn, src, type(data) == 'table' and data or {})
    if not ok then print(('[%s] mdt %s : %s'):format(RES, action, res)) return { err = 'serveur' } end
    return res
end

local TEXTS = {
    fr = { name = 'Police' }, en = { name = 'Police' }, es = { name = 'Policía' }, de = { name = 'Polizei' }, ar = { name = 'الشرطة' },
}

local function register()
    local ok, why = exports.pop_tablet:RegisterApp({
        id = APP_ID, nameKey = 'name', texts = TEXTS,
        page = ('nui://%s/html/mdt/index.html'):format(RES),
        icon = 'shield', color = '#2f5d9b', jobs = Config.LawJobs, store = false, category = 'work',
        onCall = onCall,
    })
    if not ok then print(('[%s] application tablette refusée : %s'):format(RES, tostring(why))) end
end

if GetResourceState('pop_tablet') == 'started' then register() end
AddEventHandler('onServerResourceStart', function(res) if res == 'pop_tablet' then register() end end)
AddEventHandler('playerDropped', function() refs[source] = nil rev[source] = nil last[source] = nil end)
