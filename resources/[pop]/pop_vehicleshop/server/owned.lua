-- pop_vehicleshop : serveur, table Owned. SEUL fichier spécifique aux tables des frameworks
-- (SQL + natives uniquement, aucun appel ESX / QBCore / Qbox).
--
-- Schémas pris en charge (Config.RegisterOwned = 'auto') :
--   owned_vehicles (ESX Legacy et ancien)
--     obligatoires : owner = identifier, plate, vehicle = props JSON
--     si présentes : type = 'car', stored = 0 (véhicule sorti)
--   player_vehicles (QBCore / Qbox)
--     obligatoires : citizenid = identifier, plate, vehicle = nom du modèle, mods = props JSON
--     si présentes : license = license Rockstar, hash = tostring(GetHashKey(model)), state = 0 (sorti)
-- props = { model = hash, plate, color1, color2 }.
-- Les noms de tables et de colonnes viennent UNIQUEMENT de la liste fixe SCHEMAS ci-dessous.

Owned = { Table = nil }

local SCHEMAS = {
    owned_vehicles = {
        required = { 'owner', 'plate', 'vehicle' },
        optional = { 'type', 'stored' },
    },
    player_vehicles = {
        required = { 'citizenid', 'plate', 'vehicle', 'mods' },
        optional = { 'license', 'hash', 'state' },
    },
}

local BY_FRAMEWORK = { esx = 'owned_vehicles', qbcore = 'player_vehicles', qbox = 'player_vehicles' }

local present = {} -- [colonne] = true pour la table retenue

--- Détecte la table du framework et ses colonnes (une seule fois, au démarrage).
function Owned.Init()
    Owned.Table = nil
    if Config.RegisterOwned ~= 'auto' then return nil end
    local tbl = BY_FRAMEWORK[Bridge.Framework]
    if not tbl then return nil end

    local ok, rows = pcall(MySQL.query.await,
        'SELECT COLUMN_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?', { tbl })
    if not ok or type(rows) ~= 'table' or #rows == 0 then
        VS.Warn('table %s not found: purchases are only saved in pop_vehicleshop_sales', tbl)
        return nil
    end

    local cols = {}
    for _, r in ipairs(rows) do
        local n = r.COLUMN_NAME or r.column_name
        if n then cols[n:lower()] = true end
    end
    for _, c in ipairs(SCHEMAS[tbl].required) do
        if not cols[c] then
            VS.Warn('table %s has no column "%s": purchases are only saved in pop_vehicleshop_sales', tbl, c)
            return nil
        end
    end

    present = cols
    Owned.Table = tbl
    VS.Debug('owned table: %s', tbl)
    return tbl
end

--- Vrai si la plaque existe déjà dans la table du framework (plaque formatée ou sans espace).
function Owned.PlateExists(plate, norm)
    if not Owned.Table then return false end
    local ok, found = pcall(MySQL.scalar.await,
        'SELECT 1 FROM `' .. Owned.Table .. '` WHERE plate = ? OR plate = ? LIMIT 1', { plate, norm })
    -- NOTE: erreur SQL = plaque considérée comme prise (option la plus sûre).
    return not ok or found ~= nil
end

--- Insère le véhicule dans la table du framework. Renvoie true si inséré.
function Owned.Register(src, identifier, model, plate, colorIndex)
    local tbl = Owned.Table
    if not tbl then return false end
    local c = Config.Colors[colorIndex] or Config.Colors[1] or { primary = 0, secondary = 0 }
    local props = json.encode({ model = GetHashKey(model), plate = plate, color1 = c.primary, color2 = c.secondary })

    local values
    if tbl == 'owned_vehicles' then
        values = { owner = identifier, plate = plate, vehicle = props, type = 'car', stored = 0 }
    else
        local license
        if present.license then
            local ok, lic = pcall(GetPlayerIdentifierByType, src, 'license')
            license = ok and lic or nil
        end
        values = { citizenid = identifier, plate = plate, vehicle = model, mods = props,
                   license = license, hash = tostring(GetHashKey(model)), state = 0 }
    end

    -- Colonnes : obligatoires, puis facultatives présentes dans la table (liste fixe).
    local cols, marks, params = {}, {}, {}
    local function add(col)
        if values[col] == nil then return end
        cols[#cols + 1] = '`' .. col .. '`'
        marks[#marks + 1] = '?'
        params[#params + 1] = values[col]
    end
    for _, col in ipairs(SCHEMAS[tbl].required) do add(col) end
    for _, col in ipairs(SCHEMAS[tbl].optional) do
        if present[col] then add(col) end
    end

    local query = ('INSERT INTO `%s` (%s) VALUES (%s)'):format(tbl, table.concat(cols, ', '), table.concat(marks, ', '))
    local ok, res = pcall(MySQL.insert.await, query, params)
    -- insert.await renvoie l'id inséré (0 sans AUTO_INCREMENT) ou nil en cas d'échec.
    if not ok or res == nil then
        VS.Debug('Owned.Register failed for %s (%s): %s', plate, tbl, tostring(res))
        return false
    end
    return true
end

--- Remet le véhicule « rangé » (stored / state = 1) : acheteur parti avant d'être au volant.
function Owned.MarkStored(plate)
    local tbl = Owned.Table
    if not tbl or type(plate) ~= 'string' then return false end
    local col = (tbl == 'owned_vehicles' and present.stored and 'stored') or (tbl == 'player_vehicles' and present.state and 'state')
    if not col then return false end
    local norm = (plate:upper():gsub('%s', ''))
    local ok, res = pcall(MySQL.update.await,
        ('UPDATE `%s` SET `%s` = 1 WHERE plate = ? OR plate = ?'):format(tbl, col), { plate, norm })
    return ok and res ~= nil
end
