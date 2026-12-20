-- pop_admin : sanctions (avertissements, expulsions, bans) en base, cache des bans en mémoire,
-- contrôle à la connexion, historique, levée de ban et import unique de l'ancien bans.json.
-- Identité : license Rockstar (indépendante du framework et du personnage).
-- luacheck: globals Sanctions FW Discord Roles Need Staff

Sanctions = {}

local resName = GetCurrentResourceName()
local ready = false

-- Cache des bans actifs. NOTE: deux tables au lieu d'une seule (`banIndex[ident] = { id, reason, expiresAt }`
-- dans la SPEC) : un identifiant peut être couvert par plusieurs bans, lever l'un ne doit pas effacer l'autre.
local bansById = {}   -- [id] = { id, reason, expiresAt, idents = { ... } }
local banIndex = {}   -- [identifiant en minuscules] = { [id] = true }

local today = { day = os.date('%Y-%m-%d'), count = 0 }

local TYPES = { warn = true, kick = true, ban = true }
local TITLES = { warn = 'Avertissement', kick = 'Expulsion', ban = 'Bannissement' }

------------------------------------------------------------------------
-- Outils
------------------------------------------------------------------------
-- Durée lisible (clés dur_*).
function Sanctions.Duration(minutes)
    minutes = math.floor(tonumber(minutes) or 0)
    if minutes <= 0 then return 'Permanent' end
    if minutes % 1440 == 0 then return ('%s j'):format(minutes // 1440) end
    if minutes % 60 == 0 then return ('%s h'):format(minutes // 60) end
    return ('%s min'):format(minutes)
end

-- Texte de l'écran de connexion refusée (clé ban_screen).
function Sanctions.BanScreen(reason, expiresAt, id)
    local fin = expiresAt and os.date('%d/%m/%Y %H:%M', expiresAt) or 'jamais (permanent)'
    return ('Tu es banni de ce serveur.\nMotif : %s\nFin : %s\nRéférence : #%s'):format(reason or '', fin, tostring(id))
end

local function rollDay()
    local d = os.date('%Y-%m-%d')
    if d ~= today.day then
        today.day = d
        today.count = 0
    end
end

function Sanctions.TodayCount()
    rollDay()
    return today.count
end

local function midnight()
    local t = os.date('*t')
    return os.time({ year = t.year, month = t.month, day = t.day, hour = 0, min = 0, sec = 0 })
end

local function isTrue(v) return v == true or v == 1 end

------------------------------------------------------------------------
-- Cache des bans
------------------------------------------------------------------------
local function cacheBan(id, reason, expiresAt, idents)
    local b = { id = id, reason = reason, expiresAt = expiresAt, idents = idents }
    bansById[id] = b
    for _, raw in ipairs(idents) do
        local ident = tostring(raw):lower()
        banIndex[ident] = banIndex[ident] or {}
        banIndex[ident][id] = true
    end
end

local function uncacheBan(id)
    local b = bansById[id]
    if not b then return end
    bansById[id] = nil
    for _, raw in ipairs(b.idents) do
        local ident = tostring(raw):lower()
        local set = banIndex[ident]
        if set then
            set[id] = nil
            if next(set) == nil then banIndex[ident] = nil end
        end
    end
end

-- Premier ban actif couvrant l'un des identifiants (les bans expirés sont retirés du cache).
local function findBan(idents)
    local now = os.time()
    for _, ident in ipairs(idents) do
        local set = banIndex[tostring(ident):lower()]
        if set then
            for id in pairs(set) do
                local b = bansById[id]
                if b and b.expiresAt and b.expiresAt <= now then
                    uncacheBan(id)
                elseif b then
                    return b
                end
            end
        end
    end
    return nil
end

-- Ban actif d'une license (ou nil).
function Sanctions.ActiveBan(license)
    if not license then return nil end
    return findBan({ license })
end

------------------------------------------------------------------------
-- Enregistrement d'une sanction
------------------------------------------------------------------------
-- Insère la sanction, met à jour le cache, le compteur du jour et le log Discord. Retourne l'id ou nil.
-- N'exécute pas l'action (voir Sanctions.Apply). Pas de contrôle de hiérarchie ici.
function Sanctions.Add(targetSrc, kind, reason, minutes, authorSrc)
    targetSrc = tonumber(targetSrc)
    if not TYPES[kind] or not FW.Online(targetSrc) then return nil end
    local idents = FW.Identifiers(targetSrc)
    local license = FW.License(targetSrc) or idents[1]
    if not license then return nil end

    reason = FW.Clean(reason, 120)
    if reason == '' then
        reason = kind == 'warn' and 'Avertissement du staff' or kind == 'kick' and 'Expulsé par le staff' or 'Banni par le staff'
    end

    authorSrc = tonumber(authorSrc) or 0
    local authorName, authorLicense, authorLevel
    if authorSrc <= 0 then
        authorName, authorLicense, authorLevel = 'Console', '', 1000
    else
        authorName, authorLicense, authorLevel = FW.PlayerName(authorSrc), FW.License(authorSrc) or '', Roles.Level(authorSrc)
    end

    local now = os.time()
    local mins, expiresAt = -1, nil       -- -1 => NULL en base (warn / kick)
    if kind == 'ban' then
        mins = math.max(0, math.floor(tonumber(minutes) or 0))
        expiresAt = mins > 0 and (now + mins * 60) or nil
    end

    -- NULLIF : oxmysql ne gère pas les nil au milieu d'un tableau de paramètres.
    local ok, id = pcall(MySQL.insert.await, [[INSERT INTO pop_admin_sanctions
        (type, target_license, target_name, target_char, target_idents, reason, minutes, expires_at,
         author_license, author_name, author_level, created_at)
        VALUES (?, ?, ?, NULLIF(?, ''), NULLIF(?, ''), ?, NULLIF(?, -1), NULLIF(?, 0), NULLIF(?, ''), ?, ?, ?)]], {
        kind, license, FW.PlayerName(targetSrc), FW.Name(targetSrc) or '',
        kind == 'ban' and json.encode(idents) or '', reason, mins, expiresAt or 0,
        authorLicense, authorName, authorLevel, now,
    })
    if not ok or not id then
        print(('[pop_admin] Sanction non enregistrée (%s) : %s'):format(kind, tostring(id)))
        return nil
    end

    if kind == 'ban' then cacheBan(id, reason, expiresAt, idents) end
    rollDay()
    today.count = today.count + 1

    local fields = {
        { name = 'Staff', value = Discord.Who(authorSrc) },
        { name = 'Joueur', value = Discord.Who(targetSrc) },
        { name = 'Motif', value = reason },
    }
    if kind == 'ban' then fields[#fields + 1] = { name = 'Durée', value = Sanctions.Duration(mins), inline = true } end
    fields[#fields + 1] = { name = 'Référence', value = '#' .. id, inline = true }
    Discord.Log('sanctions', TITLES[kind], fields)
    return id
end

-- Exécute l'action d'une sanction déjà enregistrée (message d'avertissement ou DropPlayer).
function Sanctions.Apply(targetSrc, kind, reason, id)
    if kind == 'warn' then
        TriggerClientEvent('pop_admin:warned', targetSrc, reason)
    elseif kind == 'kick' then
        DropPlayer(tostring(targetSrc), ('Tu as été expulsé : %s'):format(reason))
    elseif kind == 'ban' then
        local b = id and bansById[id]
        DropPlayer(tostring(targetSrc), Sanctions.BanScreen(reason, b and b.expiresAt, id or '?'))
    end
end

------------------------------------------------------------------------
-- Démarrage : table, import de bans.json, cache, compteur du jour
------------------------------------------------------------------------
local function importBansJson()
    local raw = LoadResourceFile(resName, 'bans.json')
    if not raw or raw == '' then return end
    local okDecode, old = pcall(json.decode, raw)
    if not okDecode or type(old) ~= 'table' or next(old) == nil then return end

    -- Aujourd'hui une entrée par identifiant : on regroupe par (name, date, by).
    local groups, order = {}, {}
    local now = os.time()
    for ident, b in pairs(old) do
        if type(ident) == 'string' and type(b) == 'table' then
            local expires = tonumber(b.expires) or 0
            if expires == 0 or expires > now then
                local key = ('%s|%s|%s'):format(tostring(b.name), tostring(b.date), tostring(b.by))
                local g = groups[key]
                if not g then
                    g = { name = b.name, date = tonumber(b.date) or now, by = b.by, reason = b.reason, expires = expires, idents = {} }
                    groups[key] = g
                    order[#order + 1] = key
                end
                g.idents[#g.idents + 1] = ident:lower()
            end
        end
    end

    local count, failed = 0, false
    for _, key in ipairs(order) do
        local g = groups[key]
        table.sort(g.idents)
        local license = g.idents[1]
        for _, ident in ipairs(g.idents) do
            if ident:sub(1, 8) == 'license:' then license = ident break end
        end
        local minutes = g.expires == 0 and 0 or math.max(1, math.floor((g.expires - g.date) / 60 + 0.5))
        -- NOTE: l'ancien champ `name` venait d'ESX getName() (nom du personnage) : copié dans target_name et target_char.
        local name = FW.Clean(g.name, 80)
        local reason = FW.Clean(g.reason, 120)
        if reason == '' then reason = 'Banni par le staff' end
        local ok, id = pcall(MySQL.insert.await, [[INSERT INTO pop_admin_sanctions
            (type, target_license, target_name, target_char, target_idents, reason, minutes, expires_at,
             author_name, author_level, created_at)
            VALUES ('ban', ?, NULLIF(?, ''), NULLIF(?, ''), ?, ?, ?, NULLIF(?, 0), ?, 1000, ?)]], {
            license, name, name, json.encode(g.idents), reason, minutes, g.expires,
            FW.Clean(g.by, 80) ~= '' and FW.Clean(g.by, 80) or 'Console', g.date,
        })
        if ok and id then count = count + 1 else failed = true end
    end

    -- Fichier vidé seulement si tout est passé (sinon nouvel essai au prochain démarrage).
    if not failed then
        SaveResourceFile(resName, 'bans.json', '{}', -1)
        print(('[pop_admin] %d ban(s) importé(s) depuis bans.json'):format(count))
    else
        print('[pop_admin] Import de bans.json incomplet : fichier conservé')
    end
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_admin_sanctions (
        id             INT AUTO_INCREMENT PRIMARY KEY,
        type           VARCHAR(8)   NOT NULL,
        target_license VARCHAR(64)  NOT NULL,
        target_name    VARCHAR(80)  NULL,
        target_char    VARCHAR(80)  NULL,
        target_idents  TEXT         NULL,
        reason         VARCHAR(120) NOT NULL,
        minutes        INT          NULL,
        expires_at     INT          NULL,
        author_license VARCHAR(64)  NULL,
        author_name    VARCHAR(80)  NOT NULL,
        author_level   INT          NOT NULL DEFAULT 0,
        created_at     INT          NOT NULL,
        revoked        TINYINT(1)   NOT NULL DEFAULT 0,
        revoked_by     VARCHAR(80)  NULL,
        revoked_at     INT          NULL,
        INDEX idx_target (target_license),
        INDEX idx_created (created_at),
        INDEX idx_active_bans (type, revoked)
    )]])

    importBansJson()

    local rows = MySQL.query.await([[SELECT id, target_idents, reason, expires_at FROM pop_admin_sanctions
        WHERE type = 'ban' AND revoked = 0 AND (expires_at IS NULL OR expires_at > ?)]], { os.time() }) or {}
    for _, r in ipairs(rows) do
        local okIds, idents = pcall(json.decode, r.target_idents or '[]')
        if okIds and type(idents) == 'table' then
            cacheBan(r.id, r.reason, tonumber(r.expires_at), idents)
        end
    end

    rollDay()
    today.count = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM pop_admin_sanctions WHERE created_at >= ?', { midnight() })) or 0
    ready = true
end)

------------------------------------------------------------------------
-- Connexion : lecture du cache uniquement (aucune requête SQL)
------------------------------------------------------------------------
AddEventHandler('playerConnecting', function(_, _, deferrals)
    local src = source
    deferrals.defer()
    Wait(0)
    if not ready then
        deferrals.update('Vérification de ton compte…')
        local tries = 0
        while not ready and tries < 600 do
            Wait(100)
            tries = tries + 1
        end
        -- NOTE: base toujours indisponible après 60 s : on refuse (option la plus sûre, un banni ne passe pas).
        if not ready then
            deferrals.done('Vérification de ton compte…')
            return
        end
    end
    local b = findBan(GetPlayerIdentifiers(src) or {})
    if b then
        deferrals.done(Sanctions.BanScreen(b.reason, b.expiresAt, b.id))
        return
    end
    deferrals.done()
end)

-- Log Discord des arrivées.
AddEventHandler('playerJoining', function()
    local src = source
    Discord.Log('connections', 'Connexion', {
        { name = 'Joueur', value = FW.PlayerName(src) },
        { name = 'Identifiants', value = Discord.Ids(src) },
    })
end)

------------------------------------------------------------------------
-- Consultation
------------------------------------------------------------------------
local function escapeLike(s)
    return (s:gsub('[\\%%_]', '\\%0'))
end

RegisterNetEvent('pop_admin:sanctions:search', function(query)
    local src = source
    if not Need(src, 'sanctions.view') then return end
    if not Staff.Throttle(src, 'sanctionsSearch', 1000) then return end
    query = FW.Clean(type(query) == 'string' and query or '', 32)
    local qlen = FW.Len(query)
    if qlen == 1 then
        TriggerClientEvent('pop_admin:sanctions:found', src, query, {})
        return
    end

    local base = [[SELECT target_license, MAX(target_name) AS name, MAX(target_char) AS chr,
        SUM(type = 'warn') AS warns, SUM(type = 'kick') AS kicks, SUM(type = 'ban') AS bans,
        MAX(created_at) AS lastAt FROM pop_admin_sanctions ]]
    local tail = ' GROUP BY target_license ORDER BY lastAt DESC LIMIT 30'
    local rows
    if qlen == 0 then
        rows = MySQL.query.await(base .. tail)
    else
        local like = '%' .. escapeLike(query) .. '%'
        rows = MySQL.query.await(base .. [[WHERE target_name LIKE ? ESCAPE '\\' OR target_char LIKE ? ESCAPE '\\' OR target_license = ?]] .. tail,
            { like, like, query:lower() })
    end

    local list = {}
    for _, r in ipairs(rows or {}) do
        list[#list + 1] = {
            license = r.target_license, name = r.name, char = r.chr,
            warns = tonumber(r.warns) or 0, kicks = tonumber(r.kicks) or 0, bans = tonumber(r.bans) or 0,
            banned = Sanctions.ActiveBan(r.target_license) ~= nil,
            lastAt = tonumber(r.lastAt),
        }
    end
    TriggerClientEvent('pop_admin:sanctions:found', src, query, list)
end)

-- Fiche d'un joueur (license), envoyée à `src`. Jamais target_idents ni IP.
local function sendHistory(src, license, online)
    local rows = MySQL.query.await([[SELECT id, type, target_name, target_char, reason, minutes, expires_at,
        author_name, author_level, created_at, revoked, revoked_by, revoked_at
        FROM pop_admin_sanctions WHERE target_license = ? ORDER BY id DESC LIMIT 100]], { license }) or {}
    local countRows = MySQL.query.await('SELECT type, COUNT(*) AS n FROM pop_admin_sanctions WHERE target_license = ? GROUP BY type', { license }) or {}

    local counts = { warn = 0, kick = 0, ban = 0 }
    for _, c in ipairs(countRows) do
        if counts[c.type] then counts[c.type] = tonumber(c.n) or 0 end
    end

    local now = os.time()
    local myLevel = Roles.Level(src)
    local canUnbanPerm = Roles.Has(src, 'sanctions.unban')
    local list, bannedId = {}, nil
    for _, r in ipairs(rows) do
        local revoked = isTrue(r.revoked)
        local expiresAt = tonumber(r.expires_at)
        local active = r.type == 'ban' and not revoked and (expiresAt == nil or expiresAt > now)
        if active and not bannedId then bannedId = r.id end
        list[#list + 1] = {
            id = r.id, type = r.type, reason = r.reason,
            minutes = r.type == 'ban' and (tonumber(r.minutes) or 0) or nil,
            expiresAt = expiresAt, author = r.author_name, createdAt = tonumber(r.created_at),
            revoked = revoked, revokedBy = r.revoked_by, revokedAt = tonumber(r.revoked_at),
            active = active, canUnban = active and canUnbanPerm and (tonumber(r.author_level) or 0) <= myLevel,
        }
    end
    if not bannedId then
        local b = Sanctions.ActiveBan(license)
        bannedId = b and b.id or nil
    end

    local name, char
    if online then
        name, char = FW.PlayerName(online), FW.Name(online)
    elseif rows[1] then
        name, char = rows[1].target_name, rows[1].target_char
    end

    TriggerClientEvent('pop_admin:sanctions:history', src, {
        license = license, name = name, char = char, online = online,
        banned = bannedId, counts = counts, list = list,
    })
end

RegisterNetEvent('pop_admin:sanctions:player', function(target)
    local src = source
    if not Need(src, 'sanctions.view') then return end
    if not Staff.Throttle(src, 'sanctionsPlayer', 300) then return end
    local license, online
    if type(target) == 'number' then
        online = math.floor(target)
        if not FW.Online(online) then
            TriggerClientEvent('pop_admin:notify', src, 'Joueur introuvable', 'error')
            return
        end
        license = FW.License(online)
    elseif type(target) == 'string' and #target <= 64 then
        license = target:lower()
        if not (license:match('^license:%x+$') or license:match('^license2:%x+$')) then return end
        online = FW.FindByLicense(license)
    end
    if not license then return end
    sendHistory(src, license, online)
end)

RegisterNetEvent('pop_admin:sanctions:unban', function(id)
    local src = source
    if not Need(src, 'sanctions.unban') then return end
    id = tonumber(id)
    if not id then return end
    if not Staff.Throttle(src, 'unban', 1000) then return end

    local r = MySQL.single.await([[SELECT id, type, target_license, target_name, target_char, reason, expires_at,
        author_level, revoked FROM pop_admin_sanctions WHERE id = ?]], { id })
    local expiresAt = r and tonumber(r.expires_at)
    if not r or r.type ~= 'ban' or isTrue(r.revoked) or (expiresAt and expiresAt <= os.time()) then
        TriggerClientEvent('pop_admin:notify', src, "Ce bannissement n'est plus actif", 'error')
        return
    end
    if (tonumber(r.author_level) or 0) > Roles.Level(src) then
        TriggerClientEvent('pop_admin:notify', src, "Ce bannissement vient d'un rang supérieur", 'error')
        return
    end

    local by = src == 0 and 'Console' or FW.PlayerName(src)
    local affected = MySQL.update.await('UPDATE pop_admin_sanctions SET revoked = 1, revoked_by = ?, revoked_at = ? WHERE id = ? AND revoked = 0',
        { by, os.time(), id })
    if not affected or affected < 1 then
        TriggerClientEvent('pop_admin:notify', src, "Ce bannissement n'est plus actif", 'error')
        return
    end
    uncacheBan(id)

    Discord.Log('sanctions', 'Bannissement levé', {
        { name = 'Staff', value = Discord.Who(src) },
        { name = 'Joueur', value = ('%s\n%s'):format(r.target_char or r.target_name or '?', r.target_license) },
        { name = 'Motif', value = r.reason },
        { name = 'Référence', value = '#' .. id, inline = true },
    })
    TriggerClientEvent('pop_admin:notify', src, ('Bannissement #%s levé'):format(id), 'success')
    sendHistory(src, r.target_license, FW.FindByLicense(r.target_license))
end)
