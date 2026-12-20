-- POP Police : MDT v2, socle serveur (table globale Mdt).
-- Refs opaques, droits, service, limites, nettoyage des textes, i18n, push vers la page, routeur des actions.
-- La page ne reçoit jamais d'identifier ni de coordonnées : seulement des refs, des ids numériques et des distances.

Mdt = {}

local RES = GetCurrentResourceName()
local APP_ID = 'pop_police_mdt'
Mdt.APP_ID = APP_ID

local LAW = {}
for _, j in ipairs(Config.LawJobs) do LAW[j] = true end

local PAGE = 20

------------------------------------------------------------------------
-- Journal (Config.Debug et webhook facultatif)
------------------------------------------------------------------------
function Mdt.Log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    msg = ok and msg or tostring(fmt)
    if Config.Debug then print(('[%s] mdt: %s'):format(RES, msg)) end
    if type(Config.Webhook) == 'string' and Config.Webhook:sub(1, 8) == 'https://' then
        PerformHttpRequest(Config.Webhook, function() end, 'POST',
            json.encode({ username = RES, content = msg:sub(1, 1900) }), { ['Content-Type'] = 'application/json' })
    end
end

------------------------------------------------------------------------
-- Refs opaques (par joueur, vidées au départ)
------------------------------------------------------------------------
local refs, rev = {}, {} -- [src][ref] = identifier, [src][identifier] = ref

function Mdt.Ref(src, identifier)
    if type(identifier) ~= 'string' or identifier == '' then return nil end
    refs[src] = refs[src] or {}
    rev[src] = rev[src] or {}
    if rev[src][identifier] then return rev[src][identifier] end
    local r
    repeat r = ('%x%x'):format(math.random(0, 0xffffff), math.random(0, 0xffffff)) until not refs[src][r]
    refs[src][r], rev[src][identifier] = identifier, r
    return r
end

function Mdt.Id(src, ref)
    if type(ref) ~= 'string' then return nil end
    return refs[src] and refs[src][ref] or nil
end

------------------------------------------------------------------------
-- Textes
------------------------------------------------------------------------
local function ulen(s)
    return utf8.len(s) or #s
end

--- Nettoie : caractères de contrôle retirés, < > remplacés, espaces de bord. Sans troncature.
function Mdt.Clean(s)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('[%z\1-\8\11\12\14-\31\127]', ''):gsub('<', '‹'):gsub('>', '›')
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    return s
end

--- Champ v2 : texte nettoyé, ou nil + 'trop_long' au-delà de max caractères.
function Mdt.Text(s, max)
    s = Mdt.Clean(s)
    if ulen(s) > max then return nil, 'trop_long' end
    return s
end

--- Champs existants : nettoyage puis troncature (comportement d'origine).
function Mdt.Trunc(s, max)
    s = Mdt.Clean(s)
    local n = utf8.len(s)
    if not n then return s:sub(1, max) end -- UTF-8 invalide : coupe en octets
    if n <= max then return s end
    return s:sub(1, utf8.offset(s, max + 1) - 1) -- coupe sans casser un caractère
end

--- Motif LIKE échappé (% _ \).
function Mdt.Like(q)
    return (tostring(q or ''):gsub('[%%_\\]', '\\%0'))
end

--- Recherche : chaîne de 2 à 40 caractères, sinon nil.
function Mdt.Query(q)
    q = Mdt.Clean(q)
    local n = ulen(q)
    if n < 2 or n > 40 then return nil end
    return q
end

--- Numéro saisi : « A-00012 », « a12 », « 12 » → 12 (prefix = 'A', 'R' ou 'P').
function Mdt.Num(q, prefix)
    if type(q) ~= 'string' then return nil end
    local n = q:match('^%s*' .. prefix .. '%-?(%d+)%s*$') or q:match('^%s*' .. prefix:lower() .. '%-?(%d+)%s*$') or q:match('^%s*(%d+)%s*$')
    n = tonumber(n)
    if n and n > 0 and n < 2147483647 then return math.floor(n) end
    return nil
end

--- Entier strictement positif (id), sinon nil.
function Mdt.IdNum(v)
    v = tonumber(v)
    if not v or v ~= v or v < 1 or v > 2147483646 then return nil end
    return math.floor(v)
end

--- Page entière 1 à 50 → (limit, offset).
function Mdt.Page(page)
    page = math.floor(tonumber(page) or 1)
    if page < 1 then page = 1 elseif page > 50 then page = 50 end
    return PAGE, (page - 1) * PAGE
end
Mdt.PAGE = PAGE

--- Horodatage oxmysql (ms) ou chaîne → secondes epoch, ou nil.
function Mdt.Ts(v)
    if type(v) == 'number' then return math.floor(v / 1000) end
    return nil
end

function Mdt.Date(v)
    local t = Mdt.Ts(v)
    if t then return os.date('%d/%m/%Y %H:%M', t) end
    return v and tostring(v) or ''
end

function Mdt.Decode(s, default)
    if type(s) ~= 'string' or s == '' then return default end
    local ok, v = pcall(json.decode, s)
    if ok and v ~= nil then return v end
    return default
end

------------------------------------------------------------------------
-- Agents : métier, service, droits, noms
------------------------------------------------------------------------
function Mdt.IsOfficer(src)
    local job = Bridge.GetJob(src)
    return job ~= nil and LAW[job.name] == true
end

function Mdt.OnDuty(src)
    return PopPolice ~= nil and PopPolice.IsOnDuty(src) == true
end

--- Droit de Config.Mdt.Rights. Clé absente : ouvert à tous les agents. Admin : tout.
function Mdt.Can(src, right)
    if Bridge.IsAdmin(src) then return true end
    local job = Bridge.GetJob(src)
    if not job or not LAW[job.name] then return false end
    local rule = Config.Mdt.Rights[right]
    if rule == nil then return true end
    if type(rule) == 'number' then return (tonumber(job.grade) or 0) >= rule end
    if type(rule) == 'table' then
        local min = rule[job.name]
        -- NOTE: métier absent d'une règle par métier : droit refusé (option la plus sûre).
        if min == nil then return false end
        return (tonumber(job.grade) or 0) >= (tonumber(min) or 0)
    end
    return false
end

function Mdt.Rights(src)
    local out = {}
    for k in pairs(Config.Mdt.Rights) do out[k] = Mdt.Can(src, k) end
    return out
end

--- « #014 J. Doe » si matricule, sinon le nom.
function Mdt.Label(name, matricule)
    name = tostring(name or '')
    if type(matricule) == 'string' and matricule ~= '' then return ('#%s %s'):format(matricule, name) end
    return name
end

local matCache = {} -- [identifier] = { mat, t }

--- Matricule d'un agent (service F10 d'abord, sinon tab_police_officers, cache 60 s).
function Mdt.Matricule(identifier, src)
    if src and PopPolice then
        local d = PopPolice.GetDuty(src)
        if d and d.matricule and d.matricule ~= '' then return d.matricule end
    end
    if type(identifier) ~= 'string' then return '' end
    local c = matCache[identifier]
    local now = os.time()
    if c and now - c.t < 60 then return c.mat end
    local mat = MySQL.scalar.await('SELECT matricule FROM tab_police_officers WHERE identifier = ? AND matricule != "" LIMIT 1', { identifier }) or ''
    matCache[identifier] = { mat = mat, t = now }
    return mat
end

--- Contexte de l'agent : { identifier, name, job, grade, duty, label }.
function Mdt.Ctx(src)
    local job = Bridge.GetJob(src) or {}
    local identifier = Bridge.GetIdentifier(src)
    local name = Bridge.GetName(src) or GetPlayerName(src) or ''
    local duty = PopPolice and PopPolice.GetDuty(src) or nil
    return {
        identifier = identifier, name = name, job = job.name, grade = job.grade, gradeLabel = job.gradeLabel,
        duty = duty, label = Mdt.Label(name, Mdt.Matricule(identifier, src)),
    }
end

--- Indicatif affichable : patrouille, sinon indicatif F10, sinon #matricule.
--- NOTE: l'indicatif F10 par défaut vaut « #<id serveur> » : il n'est jamais renvoyé à la page.
function Mdt.Callsign(d, s)
    if not d then return '' end
    if d.patrolCallsign and d.patrolCallsign ~= '' then return d.patrolCallsign end
    if d.callsign and d.callsign ~= '' and d.callsign ~= ('#' .. tostring(s)) then return d.callsign end
    if d.matricule and d.matricule ~= '' then return '#' .. d.matricule end
    return ''
end

--- Source d'un agent en service à partir de son identifier, ou nil.
function Mdt.DutySrcOf(identifier)
    if not PopPolice or type(identifier) ~= 'string' then return nil end
    for _, s in ipairs(PopPolice.DutySources()) do
        local d = PopPolice.GetDuty(s)
        if d and d.identifier == identifier then return s end
    end
    return nil
end

------------------------------------------------------------------------
-- Limites
------------------------------------------------------------------------
local hits = {} -- [src][key] = { t0, n } (fenêtre glissante simple)

--- n appels max par fenêtre de windowMs pour (src, key).
function Mdt.Limit(src, key, n, windowMs)
    local now = GetGameTimer()
    hits[src] = hits[src] or {}
    local h = hits[src][key]
    if not h or now - h.t0 >= windowMs then
        hits[src][key] = { t0 = now, n = 1 }
        return true
    end
    if h.n >= n then return false end
    h.n = h.n + 1
    return true
end

--- Écriture : 1 / 1,5 s (règle writeOk d'origine).
function Mdt.WriteOk(src)
    return Mdt.Limit(src, '_write', 1, 1500)
end

------------------------------------------------------------------------
-- Tablette : textes, push, notifications
------------------------------------------------------------------------
local LANGS = { 'fr', 'en', 'es', 'de', 'ar' }
Mdt.LANGS = LANGS

local function tabletOn()
    return GetResourceState('pop_tablet') == 'started'
end

--- { fr = { cle = texte }, ... } pour les clés données (passé à RegisterApp / Notify).
function Mdt.Texts(keys)
    local out = {}
    for _, lang in ipairs(LANGS) do
        local t, src = {}, Locales[lang] or {}
        for _, k in ipairs(keys) do
            local v = src[k] or (Locales.en and Locales.en[k])
            if type(v) == 'string' then t[k] = v end
        end
        out[lang] = t
    end
    return out
end

--- Texte d'une langue donnée (repli en, puis clé).
function Mdt.LText(lang, key, ...)
    local v = (Locales[lang] and Locales[lang][key]) or (Locales.en and Locales.en[key])
    if type(v) ~= 'string' then return key end
    if select('#', ...) == 0 then return v end
    local ok, s = pcall(string.format, v, ...)
    return ok and s or v
end

--- Événement vers la page de chaque agent en service (ignoré si l'appli n'est pas au premier plan).
function Mdt.Push(name, data)
    if not tabletOn() or not PopPolice then return end
    for _, s in ipairs(PopPolice.DutySources()) do
        pcall(function() exports.pop_tablet:AppEvent(s, APP_ID, name, data or {}) end)
    end
end

function Mdt.PushTo(src, name, data)
    if not tabletOn() then return end
    pcall(function() exports.pop_tablet:AppEvent(src, APP_ID, name, data or {}) end)
end

--- Notification tablette (repli : notification du jeu gérée par pop_tablet).
function Mdt.TabletNotify(src, n)
    if not tabletOn() then return false end
    n.app = APP_ID
    local ok, res = pcall(function() return exports.pop_tablet:Notify(src, n) end)
    return ok and res == true
end

------------------------------------------------------------------------
-- Actions et routeur
------------------------------------------------------------------------
local actions = {} -- [name] = { opts, fn }

--- opts = { duty = bool, right = 'cle' | nil, write = bool }. fn(src, data, ctx).
function Mdt.Action(name, opts, fn)
    actions[name] = { opts = opts or {}, fn = fn }
end

function Mdt.OnCall(src, _, action, data)
    src = tonumber(src)
    if not src or not Mdt.IsOfficer(src) then return { err = 'pas_droit' } end
    local a = type(action) == 'string' and actions[action]
    if not a then return { err = 'introuvable' } end
    if a.opts.duty and not Mdt.OnDuty(src) then return { err = 'hors_service' } end
    if a.opts.right and not Mdt.Can(src, a.opts.right) then return { err = 'pas_droit' } end
    if a.opts.write then
        if not Mdt.WriteOk(src) then return { err = 'trop_vite' } end
    elseif not Mdt.Limit(src, '_read', 15, 10000) then
        return { err = 'trop_vite' }
    end
    local ok, res = pcall(function()
        return a.fn(src, type(data) == 'table' and data or {}, Mdt.Ctx(src))
    end)
    if not ok then
        print(('[%s] mdt %s : %s'):format(RES, action, tostring(res)))
        return { err = 'serveur' }
    end
    return res
end

------------------------------------------------------------------------
-- Hooks (appelés par server.lua)
------------------------------------------------------------------------
function Mdt.OnDutyChange(src, on)
    if not on and Mdt.CameraCut then Mdt.CameraCut(src) end
    Mdt.PushTo(src, 'duty', { onDuty = on == true })
    Mdt.Log('duty %s : %s', src, tostring(on))
end

function Mdt.OnJobChange(src)
    if not Mdt.IsOfficer(src) then
        if Mdt.CameraCut then Mdt.CameraCut(src) end
        refs[src], rev[src] = nil, nil
    end
end

local function forget(src)
    refs[src], rev[src], hits[src] = nil, nil, nil
    if Mdt.CameraCut then Mdt.CameraCut(src, true) end
end
AddEventHandler('playerDropped', function() forget(source) end)
Bridge.OnPlayerUnloaded(function(src) forget(src) end)

------------------------------------------------------------------------
-- Actions communes v2 : i18n, me, dutySet, statusSet, units
------------------------------------------------------------------------
local i18nCache = {} -- [lang] = { parts = { {..}, {..} }, rtl }
local CHUNK = 12000

local function buildI18n(lang)
    local texts = {}
    for k, v in pairs(Locales.en or {}) do
        if type(k) == 'string' and k:sub(1, 4) == 'mdt_' and type(v) == 'string' then texts[k] = v end
    end
    for k, v in pairs(Locales[lang] or {}) do
        if type(k) == 'string' and k:sub(1, 4) == 'mdt_' and type(v) == 'string' then texts[k] = v end
    end
    local keys = {}
    for k in pairs(texts) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts, cur, size = {}, {}, 0
    for _, k in ipairs(keys) do
        local cost = #k + #texts[k] * 2 + 8 -- marge pour l'échappement JSON
        if size + cost > CHUNK and next(cur) then
            parts[#parts + 1] = cur
            cur, size = {}, 0
        end
        cur[k] = texts[k]
        size = size + cost
    end
    parts[#parts + 1] = cur
    return { parts = parts, rtl = Locales[lang] ~= nil and Locales[lang]._rtl == true }
end

Mdt.Action('i18n', { duty = false }, function(_, data)
    local lang = type(data.lang) == 'string' and data.lang:lower():sub(1, 5) or ''
    if not Locales[lang] then lang = Config.Locale end
    if not Locales[lang] then lang = 'en' end
    local c = i18nCache[lang]
    if not c then
        c = buildI18n(lang)
        i18nCache[lang] = c
    end
    local part = math.floor(tonumber(data.part) or 1)
    if part < 1 or part > #c.parts then part = 1 end
    return { texts = c.parts[part], part = part, parts = #c.parts, rtl = c.rtl, reportMax = Config.Mdt.Reports.BodyMax or 3500 }
end)

local function statusList()
    local out = {}
    for i, s in ipairs(Config.Mdt.Status) do out[i] = { code = s.code, key = s.key } end
    return out
end

local function callTypeIds()
    local out = {}
    for i, t in ipairs(Config.Mdt.Calls.Types) do out[i] = t.id end
    return out
end

Mdt.Action('me', { duty = false }, function(src, _, ctx)
    local d = ctx.duty
    local mat = Mdt.Matricule(ctx.identifier, src)
    local dept = Config.DeptNames[ctx.job or ''] or Config.DeptNames.default or ''
    return {
        name = ctx.name, grade = ctx.gradeLabel or '', dept = dept, matricule = mat,
        callsign = Mdt.Callsign(d, src),
        onDuty = d ~= nil, status = d and d.situation or nil,
        rights = Mdt.Rights(src),
        newCalls = MdtCalls and MdtCalls.NewCount() or 0,
        cameras = Mdt.Can(src, 'cameras') and #Config.Mdt.Cameras > 0,
        statusList = statusList(), callTypes = callTypeIds(), reportTypes = Config.Mdt.Reports.Types,
        imageDomains = Config.Mdt.Evidence.AllowedDomains, maxImages = Config.Mdt.Evidence.MaxImages,
        maxLinks = Config.Mdt.Reports.MaxLinks, reportMax = Config.Mdt.Reports.BodyMax or 3500,
    }
end)

Mdt.Action('dutySet', { duty = false, write = true }, function(src, data)
    if not PopPolice then return { err = 'serveur' } end
    local on = PopPolice.SetDuty(src, data.on == true)
    return { ok = true, onDuty = on == true }
end)

local STATUS = {}
for _, s in ipairs(Config.Mdt.Status) do STATUS[s.code] = true end

Mdt.Action('statusSet', { duty = true }, function(src, data)
    if type(data.code) ~= 'string' or not STATUS[data.code] then return { err = 'champ_requis' } end
    if not Mdt.Limit(src, 'status', 10, 10000) then return { err = 'trop_vite' } end
    PopPolice.SetSituation(src, data.code)
    return { ok = true, status = data.code }
end)

--- Agents en service : { ref, name, matricule, grade, callsign, patrol, status }, triés par patrouille puis matricule.
function Mdt.Units(src)
    local list = {}
    if not PopPolice then return list end
    for _, s in ipairs(PopPolice.DutySources()) do
        local d = PopPolice.GetDuty(s)
        if d and d.identifier then
            list[#list + 1] = {
                ref = Mdt.Ref(src, d.identifier), name = d.name, matricule = d.matricule or '', grade = d.grade or '',
                callsign = Mdt.Callsign(d, s), patrol = d.patrolCallsign, status = d.situation,
            }
        end
    end
    table.sort(list, function(a, b)
        local pa, pb = a.patrol or '\255', b.patrol or '\255'
        if pa ~= pb then return pa < pb end
        return (a.matricule or '') < (b.matricule or '')
    end)
    return list
end

Mdt.Action('units', { duty = true }, function(src)
    return { list = Mdt.Units(src) }
end)
