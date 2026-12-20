-- pop_admin : rôles du staff (hiérarchie par niveau) et permissions.
-- Règles : on ne modifie / n'attribue que des rôles de niveau strictement inférieur au sien,
-- et on ne donne pas une permission qu'on n'a pas. L'accès total (console, ACE, propriétaires) passe tout.
-- luacheck: globals Roles Discord FW

Roles = {}
local byId, list = {}, {}       -- rôles en mémoire
local members = {}              -- [identifier] = roleId
local PERMS = {}
for _, p in ipairs(Config.Permissions) do PERMS[p[1]] = true end

local owners = {}
local function addOwner(id) id = tostring(id or ''):lower():gsub('%s', '') if id ~= '' then owners[id] = true end end
for _, id in ipairs(Config.AdminIdentifiers or {}) do addOwner(id) end
for id in GetConvar('pop_admin_owners', ''):gmatch('[^,]+') do addOwner(id) end

-- Identifiant du personnage (identifier ESX, citizenid qb-core/Qbox, license en standalone).
local function identifier(src)
    return Bridge.GetIdentifier(src)
end

function Roles.IsFull(src)
    if src == 0 then return true end
    if IsPlayerAceAllowed(src, Config.FullAccessAce) then return true end
    for _, ace in ipairs(Config.AcePermissions or {}) do if IsPlayerAceAllowed(src, ace) then return true end end
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        if owners[id:lower()] then return true end
    end
    return false
end

-- Rôle d'un joueur : celui attribué dans le menu, sinon celui de son groupe (framework ou ACE group.*).
function Roles.Of(src)
    local id = identifier(src)
    local rid = id and members[id]
    if rid and byId[rid] then return byId[rid] end
    local key = Bridge.GetPlayer(src) and Config.GroupRoles[FW.GetGroup(src)]
    if key then
        for _, r in ipairs(list) do if r.key == key then return r end end
    end
    return nil
end

function Roles.Level(src)
    if Roles.IsFull(src) then return 1000 end
    local r = Roles.Of(src)
    return r and r.level or 0
end

function Roles.Has(src, perm)
    if Roles.IsFull(src) then return true end
    local r = Roles.Of(src)
    return r ~= nil and r.perms[perm] == true
end

function Roles.PermList(src)
    local out = {}
    for _, p in ipairs(Config.Permissions) do if Roles.Has(src, p[1]) then out[p[1]] = true end end
    return out
end

------------------------------------------------------------------------
-- Base de données
------------------------------------------------------------------------
local function decodePerms(s)
    local ok, t = pcall(json.decode, s or '[]')
    local set = {}
    if ok and type(t) == 'table' then for _, k in ipairs(t) do if PERMS[k] then set[k] = true end end end
    return set
end
local function encodePerms(set)
    local arr = {}
    for _, p in ipairs(Config.Permissions) do if set[p[1]] then arr[#arr + 1] = p[1] end end
    return json.encode(arr)
end

local function reload()
    local rows = MySQL.query.await('SELECT id, rkey, label, level, perms FROM pop_admin_roles ORDER BY level DESC') or {}
    byId, list = {}, {}
    for _, r in ipairs(rows) do
        local role = { id = r.id, key = r.rkey, label = r.label, level = r.level, perms = decodePerms(r.perms) }
        byId[r.id] = role
        list[#list + 1] = role
    end
    members = {}
    for _, m in ipairs(MySQL.query.await('SELECT identifier, role_id FROM pop_admin_members') or {}) do members[m.identifier] = m.role_id end
end

-- Les 24 permissions de la v1 : référence pour la migration des rôles déjà en base.
local V1_PERMS = {
    'menu', 'self', 'noclip', 'players.view', 'players.info', 'players.teleport', 'players.spectate',
    'players.freeze', 'players.heal', 'players.kill', 'players.kick', 'players.ban', 'players.money',
    'players.items', 'players.job', 'vehicles', 'world', 'jobs.manage', 'chars', 'logs', 'tools',
    'roles.view', 'roles.assign', 'roles.manage',
}
local KNOWN_KVP = 'pop_admin_perms_known'

-- Ajoute les nouvelles permissions aux rôles par défaut déjà en base (rkey connue) qui les
-- contiennent dans Config.DefaultRoles. Les rôles créés en jeu (sans rkey) ne reçoivent rien.
local function migratePerms(freshInstall)
    local known = {}
    local raw = GetResourceKvpString(KNOWN_KVP)
    local ok, saved = pcall(json.decode, raw or '')
    if raw and ok and type(saved) == 'table' then
        for _, k in ipairs(saved) do known[k] = true end
    elseif freshInstall then
        for k in pairs(PERMS) do known[k] = true end
    else
        for _, k in ipairs(V1_PERMS) do known[k] = true end
    end

    local added = {}
    for _, p in ipairs(Config.Permissions) do
        if not known[p[1]] then added[#added + 1] = p[1] end
    end

    if #added > 0 then
        local defaults = {}
        for _, r in ipairs(Config.DefaultRoles) do
            local set = {}
            if r.perms == '*' then for k in pairs(PERMS) do set[k] = true end
            else for _, k in ipairs(r.perms) do set[k] = true end end
            defaults[r.key] = set
        end
        local rows = MySQL.query.await('SELECT id, rkey, perms FROM pop_admin_roles WHERE rkey IS NOT NULL') or {}
        for _, row in ipairs(rows) do
            local def = defaults[row.rkey]
            if def then
                local set, changed = decodePerms(row.perms), false
                for _, k in ipairs(added) do
                    if def[k] and not set[k] then set[k] = true changed = true end
                end
                if changed then
                    MySQL.update.await('UPDATE pop_admin_roles SET perms = ? WHERE id = ?', { encodePerms(set), row.id })
                end
            end
        end
        print(('[pop_admin] %d nouvelle(s) permission(s) ajoutée(s) aux rôles par défaut'):format(#added))
    end

    local all = {}
    for _, p in ipairs(Config.Permissions) do all[#all + 1] = p[1] end
    SetResourceKvp(KNOWN_KVP, json.encode(all))
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_admin_roles (
        id INT AUTO_INCREMENT PRIMARY KEY, rkey VARCHAR(40) NULL, label VARCHAR(40) NOT NULL,
        level INT NOT NULL DEFAULT 0, perms TEXT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_admin_members (
        identifier VARCHAR(64) PRIMARY KEY, role_id INT NOT NULL, name VARCHAR(80) NULL,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP)]])
    local fresh = (MySQL.scalar.await('SELECT COUNT(*) FROM pop_admin_roles') or 0) == 0
    if fresh then
        for _, r in ipairs(Config.DefaultRoles) do
            local set = {}
            if r.perms == '*' then for k in pairs(PERMS) do set[k] = true end
            else for _, k in ipairs(r.perms) do set[k] = true end end
            MySQL.insert.await('INSERT INTO pop_admin_roles (rkey, label, level, perms) VALUES (?, ?, ?, ?)', { r.key, r.label, r.level, encodePerms(set) })
        end
    end
    migratePerms(fresh)
    reload()
end)

------------------------------------------------------------------------
-- Échanges avec le menu
------------------------------------------------------------------------
local function counts()
    local c = {}
    for _, rid in pairs(members) do c[rid] = (c[rid] or 0) + 1 end
    return c
end

local function snapshot(src)
    local my = Roles.Level(src)
    local c = counts()
    local out = {}
    for _, r in ipairs(list) do
        local perms, n = {}, 0
        for k in pairs(r.perms) do perms[#perms + 1] = k n = n + 1 end
        out[#out + 1] = { id = r.id, label = r.label, level = r.level, perms = perms, count = n, members = c[r.id] or 0, editable = r.level < my }
    end
    local labels = {}
    -- Libellé traduit (clé perm_<permission>, points remplacés par _), sinon celui de Config.Permissions.
    for i, p in ipairs(Config.Permissions) do
        local lk = 'perm_' .. p[1]:gsub('%.', '_')
        local tr = L(lk)
        labels[i] = { key = p[1], label = tr ~= lk and tr or p[2] }
    end
    return { roles = out, permissions = labels, myLevel = my, mine = Roles.PermList(src),
        canManage = Roles.Has(src, 'roles.manage'), canAssign = Roles.Has(src, 'roles.assign') }
end

local function send(src) TriggerClientEvent('pop_admin:roles:data', src, snapshot(src)) end
local function sendAll()
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        TriggerClientEvent('pop_admin:setAccess', s, Roles.Has(s, 'menu'), false, Roles.PermList(s))
    end
end

local function clean(s, max)
    s = tostring(s or ''):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    return s:sub(1, max)
end

RegisterNetEvent('pop_admin:roles:request', function()
    local src = source
    if not Roles.Has(src, 'roles.view') then return end
    send(src)
end)

-- Création / modification : libellé, niveau (< au sien), permissions (seulement celles qu'on a).
RegisterNetEvent('pop_admin:roles:save', function(data)
    local src = source
    if not Roles.Has(src, 'roles.manage') or type(data) ~= 'table' then return end
    local my = Roles.Level(src)
    local label = clean(data.label, 40)
    local level = math.floor(tonumber(data.level) or 0)
    if label == '' or level < 0 or level >= my then
        return TriggerClientEvent('pop_admin:notify', src, L('role_invalid'), 'error')
    end
    local set = {}
    if type(data.perms) == 'table' then
        for _, k in ipairs(data.perms) do if PERMS[k] and Roles.Has(src, k) then set[k] = true end end
    end
    local rid = tonumber(data.id)
    if rid then
        local r = byId[rid]
        if not r or r.level >= my then return TriggerClientEvent('pop_admin:notify', src, L('role_above_level'), 'error') end
        -- Les permissions que l'on n'a pas soi-même restent comme elles étaient.
        for k in pairs(r.perms) do if not Roles.Has(src, k) then set[k] = true end end
        MySQL.update.await('UPDATE pop_admin_roles SET label = ?, level = ?, perms = ? WHERE id = ?', { label, level, encodePerms(set), rid })
    else
        MySQL.insert.await('INSERT INTO pop_admin_roles (label, level, perms) VALUES (?, ?, ?)', { label, level, encodePerms(set) })
    end
    Discord.Log('roles', L('dlog_role_save'), {
        { name = L('dlog_f_staff'), value = Discord.Who(src) },
        { name = L('dlog_f_role'), value = label, inline = true },
        { name = L('dlog_f_level'), value = tostring(level), inline = true },
    })
    reload()
    send(src)
    sendAll()
end)

RegisterNetEvent('pop_admin:roles:delete', function(rid)
    local src = source
    if not Roles.Has(src, 'roles.manage') then return end
    local r = byId[tonumber(rid) or 0]
    if not r or r.level >= Roles.Level(src) then return end
    MySQL.update.await('DELETE FROM pop_admin_members WHERE role_id = ?', { r.id })
    MySQL.update.await('DELETE FROM pop_admin_roles WHERE id = ?', { r.id })
    Discord.Log('roles', L('dlog_role_delete'), {
        { name = L('dlog_f_staff'), value = Discord.Who(src) },
        { name = L('dlog_f_role'), value = r.label, inline = true },
        { name = L('dlog_f_level'), value = tostring(r.level), inline = true },
    })
    reload()
    send(src)
    sendAll()
end)

RegisterNetEvent('pop_admin:roles:members', function(rid)
    local src = source
    if not Roles.Has(src, 'roles.view') then return end
    rid = tonumber(rid) or 0
    local rows = MySQL.query.await('SELECT identifier, name FROM pop_admin_members WHERE role_id = ? ORDER BY name', { rid }) or {}
    local online = {}
    for _, s in ipairs(Bridge.GetPlayers()) do
        local idf = Bridge.GetIdentifier(s)
        if idf then online[idf] = s end
    end
    local out = {}
    for _, m in ipairs(rows) do out[#out + 1] = { name = m.name or m.identifier, online = online[m.identifier], ident = m.identifier } end
    TriggerClientEvent('pop_admin:roles:members', src, rid, out)
end)

-- Attribution : joueur en ligne (id serveur) ou retrait (roleId = 0) ; rôle et cible sous son niveau.
RegisterNetEvent('pop_admin:roles:assign', function(target, rid, ident)
    local src = source
    if not Roles.Has(src, 'roles.assign') then return end
    local my = Roles.Level(src)
    local idf, name
    local t = tonumber(target)
    if t then
        if not Bridge.GetPlayer(t) then return end
        idf, name = Bridge.GetIdentifier(t), Bridge.GetName(t)
        if not idf then return end
        if t ~= src and Roles.Level(t) >= my then return TriggerClientEvent('pop_admin:notify', src, L('role_target_above'), 'error') end
    elseif type(ident) == 'string' and members[ident] then
        idf = ident
        local cur = byId[members[ident]]
        if cur and cur.level >= my then return end
    end
    if not idf then return end
    rid = tonumber(rid) or 0
    if rid == 0 then
        MySQL.update.await('DELETE FROM pop_admin_members WHERE identifier = ?', { idf })
    else
        local r = byId[rid]
        if not r or r.level >= my then return TriggerClientEvent('pop_admin:notify', src, L('role_assign_above'), 'error') end
        MySQL.insert.await('INSERT INTO pop_admin_members (identifier, role_id, name) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE role_id = VALUES(role_id), name = COALESCE(VALUES(name), name)', { idf, rid, name })
    end
    local role = byId[rid]
    Discord.Log('roles', L('dlog_role_assign'), {
        { name = L('dlog_f_staff'), value = Discord.Who(src) },
        { name = L('dlog_f_player'), value = t and Discord.Who(t) or idf },
        { name = L('dlog_f_role'), value = role and role.label or '-', inline = true },
        { name = L('dlog_f_level'), value = role and tostring(role.level) or '0', inline = true },
    })
    reload()
    send(src)
    sendAll()
    TriggerClientEvent('pop_admin:notify', src, L('role_updated'), 'success')
end)

exports('HasPermission', function(src, perm) return Roles.Has(tonumber(src), perm) end)
exports('GetLevel', function(src) return Roles.Level(tonumber(src)) end)
