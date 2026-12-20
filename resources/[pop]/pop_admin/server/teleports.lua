-- pop_admin : téléportations partagées par le staff (en base, cache mémoire).
-- La position enregistrée est lue par le serveur (ped du staff), jamais envoyée par le client,
-- sauf l'import unique des anciennes positions locales, borné et contrôlé.
-- luacheck: globals FW Staff Need Roles

local MAX = tonumber(Config.Teleports and Config.Teleports.Max) or 100
local list = {}   -- { { id, label, x, y, z, h, by, at } } trié par libellé
local ready = false

local function round(n, d)
    local m = 10 ^ (d or 2)
    return math.floor(n * m + 0.5) / m
end

local function sortList()
    table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)
end

local function find(id)
    for i, t in ipairs(list) do
        if t.id == id then return t, i end
    end
    return nil
end

local function sendList(src)
    TriggerClientEvent('pop_admin:tp:list', src, list, Roles.Has(src, 'teleports.manage'))
end

local function finite(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

-- Insère une position et l'ajoute au cache. Retourne l'entrée ou nil.
local function insert(src, label, x, y, z, h)
    local by, lic, now = FW.PlayerName(src), FW.License(src) or '', os.time()
    x, y, z, h = round(x), round(y), round(z), round(h % 360, 1)
    local id = MySQL.insert.await([[INSERT INTO pop_admin_teleports (label, x, y, z, h, created_by, created_lic, created_at)
        VALUES (?, ?, ?, ?, ?, ?, NULLIF(?, ''), ?)]], { label, x, y, z, h, by, lic, now })
    if not id then return nil end
    local t = { id = id, label = label, x = x, y = y, z = z, h = h, by = by, at = now }
    list[#list + 1] = t
    return t
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS pop_admin_teleports (
        id          INT AUTO_INCREMENT PRIMARY KEY,
        label       VARCHAR(40)  NOT NULL,
        x           FLOAT        NOT NULL,
        y           FLOAT        NOT NULL,
        z           FLOAT        NOT NULL,
        h           FLOAT        NOT NULL DEFAULT 0,
        created_by  VARCHAR(80)  NULL,
        created_lic VARCHAR(64)  NULL,
        created_at  INT          NOT NULL
    )]])
    local rows = MySQL.query.await('SELECT id, label, x, y, z, h, created_by, created_at FROM pop_admin_teleports') or {}
    for _, r in ipairs(rows) do
        list[#list + 1] = {
            id = r.id, label = r.label, x = round(tonumber(r.x) or 0), y = round(tonumber(r.y) or 0),
            z = round(tonumber(r.z) or 0), h = round(tonumber(r.h) or 0, 1), by = r.created_by, at = tonumber(r.created_at),
        }
    end
    sortList()
    ready = true
end)

RegisterNetEvent('pop_admin:tp:request', function()
    local src = source
    if not Need(src, 'teleports.use') then return end
    sendList(src)
end)

RegisterNetEvent('pop_admin:tp:save', function(label)
    local src = source
    if not Need(src, 'teleports.manage') then return end
    if not ready or not Staff.Throttle(src, 'tpSave', 1000) then return end
    label = FW.Clean(type(label) == 'string' and label or '', 40)
    if label == '' then
        TriggerClientEvent('pop_admin:notify', src, 'Donne un nom à la position', 'error')
        return
    end
    if #list >= MAX then
        TriggerClientEvent('pop_admin:notify', src, ('Limite de %s positions atteinte'):format(MAX), 'error')
        return
    end
    -- Position lue côté serveur uniquement.
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local c = GetEntityCoords(ped)
    if not c or (c.x == 0.0 and c.y == 0.0 and c.z == 0.0) then return end
    local t = insert(src, label, c.x, c.y, c.z, GetEntityHeading(ped) or 0.0)
    if not t then return end
    sortList()
    TriggerClientEvent('pop_admin:notify', src, ('Position « %s » enregistrée'):format(label), 'success')
    sendList(src)
end)

RegisterNetEvent('pop_admin:tp:import', function(items)
    local src = source
    if not Need(src, 'teleports.manage') then return end
    if not ready or type(items) ~= 'table' or #items > 50 then return end
    if not Staff.Throttle(src, 'tpImport', 10000) then return end
    local count = 0
    for i = 1, #items do
        if #list >= MAX then break end
        local e = items[i]
        if type(e) == 'table' then
            local label = FW.Clean(type(e.label) == 'string' and e.label or '', 40)
            local x, y, z, h = tonumber(e.x), tonumber(e.y), tonumber(e.z), tonumber(e.h) or 0.0
            if label ~= '' and finite(x) and finite(y) and finite(z) and finite(h)
                and math.abs(x) <= 10000 and math.abs(y) <= 10000 and z >= -200 and z <= 3000 then
                if insert(src, label, x, y, z, h) then count = count + 1 end
            end
        end
    end
    sortList()
    if count > 0 then
        print(('[pop_admin] %s a importé %d téléportation(s)'):format(FW.PlayerName(src), count))
    end
    TriggerClientEvent('pop_admin:notify', src, ('%s position(s) importée(s)'):format(count), 'success')
    if #list >= MAX then
        TriggerClientEvent('pop_admin:notify', src, ('Limite de %s positions atteinte'):format(MAX), 'error')
    end
    sendList(src)
end)

RegisterNetEvent('pop_admin:tp:delete', function(id)
    local src = source
    if not Need(src, 'teleports.manage') then return end
    id = tonumber(id)
    if not id then return end
    local _, idx = find(id)
    if not idx then return end
    table.remove(list, idx)
    MySQL.update('DELETE FROM pop_admin_teleports WHERE id = ?', { id })
    TriggerClientEvent('pop_admin:notify', src, 'Position supprimée', 'success')
    sendList(src)
end)

RegisterNetEvent('pop_admin:tp:go', function(id)
    local src = source
    if not Need(src, 'teleports.use') then return end
    local t = find(tonumber(id))
    if not t then return end
    -- Coordonnées venant de la base uniquement.
    TriggerClientEvent('pop_admin:tp:apply', src, { x = t.x, y = t.y, z = t.z, h = t.h, label = t.label })
end)
